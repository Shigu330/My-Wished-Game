"""Travail « parties » : modèles par parties avec l'IA (PartCrafter, HoloPart), et « Régénérer avec un prompt ».

Trois moteurs (params.moteur) :
- partcrafter : une image (params.image) -> un modèle déjà découpé en N parties (params.nombre_parties, 2 à 16).
                Géométrie seule, une couleur par partie.
- holopart    : un modèle par parties (params.glb, par exemple la découpe Blender) -> chaque partie complétée,
                y compris ce qui était caché par le corps.
- regenerer   : sur un sujet Tout-en-un (params.ident), refait UNE partie (params.partie) d'après un prompt
                (params.prompt) : nouvelle image (prompt du sujet + prompt de la partie), PartCrafter, recalage sur
                l'ancien modèle, choix de la pièce qui tombe dans la partie visée, remplacement dans Blender
                (couleur params.couleur, poids du squelette recopiés). L'ancienne découpe reste dans les versions.

Une seule tâche sur la carte : ce travail passe par la file, comme les autres."""
import json
import os
import shutil

from noyau import file as _file, projets, registre
from noyau.config import C, python_venv

# Le type « parties » s'ajoute à la file depuis ce module (noyau/file.py reste tel quel).
if "parties" not in _file.TYPES:
    _file.TYPES = _file.TYPES + ("parties",)
    _file.TYPE_MODELE["parties"] = "parties"
from noyau.outils import IMAGES, horodate, lancer, lire_json
from . import image as travail_image

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PARTIES = os.path.join(ICI, "parties")


def _poids(nom):
    return os.path.join(C["local"], "poids_parties", nom)


def _dernier_json(sortie, marque):
    for ligne in reversed(sortie.splitlines()):
        if ligne.startswith(marque):
            return json.loads(ligne[len(marque):].strip() or "{}") if marque != "{" else json.loads(ligne)
    return None


def partcrafter(image, dossier, n, graine=0, pas=50):
    out = lancer([python_venv("venv_partcrafter"), os.path.join(PARTIES, "ia_partcrafter.py"), "--image", image,
                  "--parties", str(int(n)), "--sortie", dossier, "--poids", _poids("PartCrafter"),
                  "--depot", os.path.join(C["local"], "partcrafter"), "--graine", str(int(graine)), "--pas", str(pas)],
                 3600)
    glb = os.path.join(dossier, "parties.glb")
    if not os.path.exists(glb):
        raise RuntimeError("PartCrafter : " + out[-400:])
    return glb, lire_json(os.path.join(dossier, "rapport.json"), {})


def holopart(glb, dossier, seulement="", graine=42):
    out = lancer([python_venv("venv_holopart"), os.path.join(PARTIES, "ia_holopart.py"), "--glb", glb,
                  "--sortie", dossier, "--poids", _poids("HoloPart"), "--depot", os.path.join(C["local"], "holopart"),
                  "--graine", str(int(graine))] + (["--seulement", seulement] if seulement else []), 3600)
    res = os.path.join(dossier, "parties_completes.glb")
    if not os.path.exists(res):
        raise RuntimeError("HoloPart : " + out[-400:])
    return res, lire_json(os.path.join(dossier, "rapport.json"), {})


def vues(glb, png):
    lancer([C["blender"], "-b", "--factory-startup", "-P", os.path.join(PARTIES, "vues_parties.py"), "--", glb, png,
            "320"], 600)
    return png if os.path.exists(png) else ""


def regenerer(t, p, q, dossier):
    from noyau import file
    ident, partie = q["ident"], q["partie"]
    sujet = os.path.join(p["resultats"], "tout_en_un", ident)
    f = os.path.join(sujet, "resultat.json")
    res = lire_json(f, None)
    if res is None:
        raise RuntimeError("sujet Tout-en-un introuvable : " + ident)
    ancien = res["etapes"].get("parties", {}).get("glb")
    if not ancien or not os.path.exists(ancien):
        raise RuntimeError("pas encore de parties sur ce sujet : lance d'abord la brique « Parties »")
    n_anciennes = len(res["etapes"]["parties"].get("parties") or {}) or 3

    # 1. Image : prompt du sujet + ce que jonathan demande pour cette partie.
    file.progresser(t, "1/4 · image", 0.05)
    base = (res["etapes"].get("prompt") or {}).get("prompt") or res["plan"]["criteres"].get("description", "")
    ajout = q["prompt"].strip()
    prompt = f"{ajout}, {base}" if ajout else base
    pr = projets.prompts(p)
    m_img = registre.verifier("image", q.get("modele_image"))
    ref = os.path.join(dossier, "reference.png")
    travail_image.generer(m_img, prompt, pr.get("negatif_3d", ""), 1024, 1024, int(q.get("graine", 7))).save(ref)
    IMAGES.arreter()  # la carte est rendue à PartCrafter

    # 2. PartCrafter.
    file.progresser(t, "2/4 · PartCrafter", 0.3)
    n = int(q.get("nombre_parties") or min(8, max(4, n_anciennes + 2)))
    glb_n, rap = partcrafter(ref, os.path.join(dossier, "partcrafter"), n, q.get("graine", 0))

    # 3. Recalage et choix de la pièce.
    file.progresser(t, "3/4 · recalage", 0.8)
    piece, rap_al = os.path.join(dossier, "piece.glb"), os.path.join(dossier, "recalage.json")
    out = lancer([python_venv("venv_partcrafter"), os.path.join(PARTIES, "aligner_partie.py"), ancien, glb_n, partie,
                  piece, rap_al], 900)
    if not os.path.exists(piece):
        raise RuntimeError("recalage : " + out[-400:])

    # 4. Remplacement dans Blender ; l'ancienne découpe part dans les versions.
    file.progresser(t, "4/4 · remplacement", 0.9)
    nouveau = os.path.join(dossier, "modele_parties.glb")
    out = lancer([C["blender"], "-b", "--factory-startup", "-P", os.path.join(PARTIES, "remplacer_partie.py"), "--",
                  ancien, piece, partie, q.get("couleur") or "#808080", nouveau], 900)
    if "REMPLACE OK" not in out:
        raise RuntimeError("remplacement : " + out[-400:])
    res = lire_json(f, res)  # relu : la page a pu écrire entre-temps
    vs = res.setdefault("versions", {}).setdefault("parties", [])
    dv = os.path.join(sujet, "versions", f"parties_{len(vs) + 1}")
    os.makedirs(dv, exist_ok=True)
    garde = os.path.join(dv, os.path.basename(ancien))
    shutil.copy(ancien, garde)
    vs.append(dict(res["etapes"]["parties"], glb=garde, date=horodate()))
    shutil.copy(nouveau, ancien)
    et = res["etapes"]["parties"]
    et.setdefault("regenerations", []).append({"partie": partie, "prompt": ajout, "dossier": dossier,
                                               "date": horodate()})
    et["outil"] = "Blender (découpe par couleur) + PartCrafter (" + partie + ")"
    json.dump(res, open(f, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    return {"glb": ancien, "reference": ref, "partcrafter": glb_n, "piece": piece,
            "recalage": lire_json(rap_al, {}), "generation_s": rap.get("generation_s"),
            "vues": vues(ancien, os.path.join(dossier, "vues.png"))}


def faire(t, p):
    q = t["params"]
    moteur = q.get("moteur") or "partcrafter"
    dossier = os.path.join(p["resultats"], "parties_ia", f"{moteur}_{horodate()}")
    os.makedirs(dossier, exist_ok=True)
    if moteur == "partcrafter":
        if not q.get("image") or not os.path.exists(q["image"]):
            raise RuntimeError("PartCrafter : il faut une image (params.image)")
        glb, rap = partcrafter(q["image"], dossier, q.get("nombre_parties") or 6, q.get("graine", 0))
        r = {"glb": glb, "rapport": rap, "vues": vues(glb, os.path.join(dossier, "vues.png"))}
        msg = f"PartCrafter : {len(rap.get('parties', []))} parties en {rap.get('generation_s')} s"
    elif moteur == "holopart":
        if not q.get("glb") or not os.path.exists(q["glb"]):
            raise RuntimeError("HoloPart : il faut un modèle par parties (params.glb)")
        glb, rap = holopart(q["glb"], dossier, q.get("seulement", ""), q.get("graine", 42))
        r = {"glb": glb, "rapport": rap, "vues": vues(glb, os.path.join(dossier, "vues.png"))}
        msg = f"HoloPart : {len(rap.get('parties', []))} parties complétées en {rap.get('generation_s')} s"
    elif moteur == "regenerer":
        for k in ("ident", "partie"):
            if not q.get(k):
                raise RuntimeError(f"Régénérer une partie : il manque params.{k}")
        r = regenerer(t, p, q, dossier)
        msg = f"Partie « {q['partie']} » régénérée ({r['recalage'].get('mode', '')})"
    else:
        raise RuntimeError("moteur de parties inconnu : " + moteur)
    return r, msg
