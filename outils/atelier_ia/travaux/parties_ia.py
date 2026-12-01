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

Comme les autres travaux, celui-ci est « découpé » : la carte graphique n'est tenue (file.carte) que pendant
PartCrafter ou HoloPart ; le recalage et Blender passent sous file.processeur ; chaque étape (file.etape) n'est faite
qu'une fois par demande, pour reprendre où on en était après un arrêt de l'Atelier."""
import os
import re
import shutil

from noyau import file, projets, registre, simulation
from noyau.config import C, python_venv
from noyau.outils import horodate, lancer, lire_json
from noyau.stockage import modifier_json

from . import image as travail_image

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PARTIES = os.path.join(ICI, "parties")
MOTEURS = ("partcrafter", "holopart", "regenerer")
NOMBRE_PARTIES = (2, 16)


def verifier(q, p):
    """Ce qu'une demande « parties » doit contenir, vérifié AVANT d'entrer dans la file (ValueError sinon).
    Rend le modèle du registre qui fera le travail."""
    moteur = str(q.get("moteur") or "partcrafter")
    if moteur not in MOTEURS:
        raise ValueError(f"moteur de parties inconnu : {moteur} (moteurs : {', '.join(MOTEURS)})")
    if q.get("nombre_parties") not in (None, ""):
        try:
            n = int(float(q["nombre_parties"]))
        except (TypeError, ValueError):
            raise ValueError(f"nombre_parties doit être un nombre (reçu : {q['nombre_parties']!r})")
        if not NOMBRE_PARTIES[0] <= n <= NOMBRE_PARTIES[1]:
            raise ValueError(f"nombre_parties doit être entre {NOMBRE_PARTIES[0]} et {NOMBRE_PARTIES[1]} (reçu : {n})")
        q["nombre_parties"] = n
    if moteur == "partcrafter" and not q.get("image"):
        raise ValueError("PartCrafter : il faut une image (params.image)")
    if moteur == "holopart" and not q.get("glb"):
        raise ValueError("HoloPart : il faut un modèle par parties (params.glb)")
    if moteur == "regenerer":
        for k in ("ident", "partie", "prompt"):
            if not str(q.get(k) or "").strip():
                raise ValueError(f"régénérer une partie : il manque params.{k}")
        if not re.fullmatch(r"[\w .-]{1,60}", str(q["partie"])):
            raise ValueError("partie : lettres, chiffres, espaces, « _ », « - » et « . » seulement")
        if q.get("couleur") and not re.fullmatch(r"#?[0-9a-fA-F]{6}", str(q["couleur"])):
            raise ValueError("couleur : #rrggbb")
        q["prompt"] = str(q["prompt"]).strip()[:300]
        res = lire_json(os.path.join(p["resultats"], "tout_en_un", str(q["ident"]), "resultat.json"), None)
        if res is None:
            raise ValueError(f"sujet Tout-en-un introuvable dans le projet {p['id']} : {q['ident']}")
        if not (res.get("etapes", {}).get("parties") or {}).get("glb"):
            raise ValueError("pas encore de parties sur ce sujet : lance d'abord la brique « Parties »")
    q["moteur"] = moteur
    return "holopart" if moteur == "holopart" else "partcrafter"


def _poids(nom):
    return os.path.join(C["local"], "poids_parties", nom)


def partcrafter(image, dossier, n, graine=0, pas=50):
    """Image -> modèle en n parties. Tient la carte le temps de la génération."""
    glb, rapport = os.path.join(dossier, "parties.glb"), os.path.join(dossier, "rapport.json")
    os.makedirs(dossier, exist_ok=True)
    with file.carte("3d:partcrafter"):
        if simulation.active():
            simulation.parties_ia("partcrafter", glb, rapport, [f"partie_{k + 1}" for k in range(int(n) - 1)])
            out = ""
        else:
            out = lancer([python_venv("venv_partcrafter"), os.path.join(PARTIES, "ia_partcrafter.py"), "--image", image,
                          "--parties", str(int(n)), "--sortie", dossier, "--poids", _poids("PartCrafter"),
                          "--depot", os.path.join(C["local"], "partcrafter"), "--graine", str(int(graine)),
                          "--pas", str(pas)], 3600)
    if not os.path.exists(glb):
        raise RuntimeError("PartCrafter : " + out[-400:])
    return glb, lire_json(rapport, {})


def holopart(glb, dossier, seulement="", graine=42):
    """Modèle par parties -> chaque partie complétée. Tient la carte le temps de la génération."""
    res, rapport = os.path.join(dossier, "parties_completes.glb"), os.path.join(dossier, "rapport.json")
    os.makedirs(dossier, exist_ok=True)
    with file.carte("3d:holopart"):
        if simulation.active():
            from noyau.controle import lire_glb
            noms = [m.get("name") for m in lire_glb(glb).get("materials", []) if m.get("name") not in (None, "corps")]
            simulation.parties_ia("holopart", res, rapport, noms)
            out = ""
        else:
            out = lancer([python_venv("venv_holopart"), os.path.join(PARTIES, "ia_holopart.py"), "--glb", glb,
                          "--sortie", dossier, "--poids", _poids("HoloPart"),
                          "--depot", os.path.join(C["local"], "holopart"), "--graine", str(int(graine))]
                         + (["--seulement", seulement] if seulement else []), 3600)
    if not os.path.exists(res):
        raise RuntimeError("HoloPart : " + out[-400:])
    return res, lire_json(rapport, {})


def vues(glb, png):
    """Planche de contrôle (une couleur par partie, 4 angles) : Blender, sur le processeur."""
    with file.processeur():
        if simulation.active():
            return simulation.planche(png)
        lancer([C["blender"], "-b", "--factory-startup", "-P", os.path.join(PARTIES, "vues_parties.py"), "--", glb, png,
                "320"], 600)
    return png if os.path.exists(png) else ""


def regenerer(t, p, q, dossier):
    from . import tout_en_un
    ident, partie = q["ident"], q["partie"]
    sujet = os.path.join(p["resultats"], "tout_en_un", ident)
    f = os.path.join(sujet, "resultat.json")
    res = lire_json(f, None)
    if res is None:
        raise RuntimeError("sujet Tout-en-un introuvable : " + ident)
    ancien = (res.get("etapes", {}).get("parties") or {}).get("glb")
    if not ancien or not os.path.exists(ancien):
        raise RuntimeError("pas encore de parties sur ce sujet : lance d'abord la brique « Parties »")
    n_anciennes = len(res["etapes"]["parties"].get("parties") or {}) or 3
    ajout = str(q.get("prompt") or "").strip()

    # 1. Image : prompt du sujet + ce que jonathan demande pour cette partie.
    def image():
        base = (res["etapes"].get("prompt") or {}).get("prompt") or res["plan"]["criteres"].get("description", "")
        m_img = registre.verifier("image", q.get("modele_image"))
        ref = os.path.join(dossier, "reference.png")
        travail_image.generer(m_img, f"{ajout}, {base}" if ajout else base, projets.prompts(p).get("negatif_3d", ""),
                              1024, 1024, int(q.get("graine", 7))).save(ref)
        return ref
    file.progresser(t, "1/4 · image", 0.05)
    ref = file.etape(t, "image", image)

    # 2. PartCrafter (la file lui donne la carte ; le moteur d'images la rend).
    file.progresser(t, "2/4 · PartCrafter", 0.3)
    n = int(q.get("nombre_parties") or min(8, max(4, n_anciennes + 2)))
    glb_n, rap = file.etape(t, "partcrafter",
                            lambda: partcrafter(ref, os.path.join(dossier, "partcrafter"), n, q.get("graine", 0)))

    # 3. Recalage sur l'ancien modèle et choix de la pièce (processeur).
    piece, rap_al = os.path.join(dossier, "piece.glb"), os.path.join(dossier, "recalage.json")
    nouveau = os.path.join(dossier, "modele_parties.glb")

    def recaler():
        with file.processeur():
            if simulation.active():
                shutil.copy(glb_n, piece)
                return True
            out = lancer([python_venv("venv_partcrafter"), os.path.join(PARTIES, "aligner_partie.py"), ancien, glb_n,
                          partie, piece, rap_al], 900)
        if not os.path.exists(piece):
            raise RuntimeError("recalage : " + out[-400:])
        return True
    file.progresser(t, "3/4 · recalage", 0.8)
    file.etape(t, "recalage", recaler)

    # 4. Remplacement dans Blender (processeur), puis l'ancienne découpe part dans les versions du sujet.
    def remplacer():
        with file.processeur():
            if simulation.active():
                simulation.remplacer_partie(ancien, partie, q.get("couleur") or "#808080", nouveau)
                return True
            out = lancer([C["blender"], "-b", "--factory-startup", "-P", os.path.join(PARTIES, "remplacer_partie.py"),
                          "--", ancien, piece, partie, q.get("couleur") or "#808080", nouveau], 900)
        if "REMPLACE OK" not in out:
            raise RuntimeError("remplacement : " + out[-400:])
        return True
    file.progresser(t, "4/4 · remplacement", 0.9)
    file.etape(t, "remplacement", remplacer)

    def ranger():
        """Sous le verrou de resultat.json (la page peut y écrire en même temps) : l'ancienne découpe est archivée
        avec son fichier, la nouvelle prend sa place, et ce qui était bâti sur l'ancienne est marqué périmé."""
        def changer(r):
            brique = r["etapes"]["parties"]
            vs = r.setdefault("versions", {}).setdefault("parties", [])
            vs.append(tout_en_un._archiver(sujet, "parties", len(vs) + 1, brique, horodate()))
            shutil.copy(nouveau, ancien)
            brique.setdefault("regenerations", []).append({"partie": partie, "prompt": ajout, "dossier": dossier,
                                                           "date": horodate()})
            brique["outil"] = "Blender (découpe par couleur) + PartCrafter (" + partie + ")"
            brique.pop("perime", None)
            tout_en_un.marquer_perimes(r, ["parties"])
        modifier_json(f, res, changer)
        return True
    file.etape(t, "rangement", ranger)
    return {"glb": ancien, "reference": ref, "partcrafter": glb_n, "piece": piece,
            "recalage": lire_json(rap_al, {}), "generation_s": rap.get("generation_s"),
            "vues": vues(ancien, os.path.join(dossier, "vues.png")),
            "page": f"/tout_en_un/{ident}?projet={p['id']}", "cle": "3d:" + ident}


def faire(t, p):
    q = t["params"]
    moteur = q.get("moteur") or "partcrafter"
    dossier = file.etape(t, "dossier", lambda: os.path.join(p["resultats"], "parties_ia", f"{moteur}_{horodate()}"))
    os.makedirs(dossier, exist_ok=True)
    if moteur == "partcrafter":
        if not q.get("image") or not os.path.exists(q["image"]):
            raise RuntimeError("PartCrafter : il faut une image (params.image)")
        file.progresser(t, "PartCrafter", 0.1)
        glb, rap = file.etape(t, "partcrafter", lambda: partcrafter(q["image"], dossier, q.get("nombre_parties") or 6,
                                                                    q.get("graine", 0)))
        file.progresser(t, "planche de contrôle", 0.9)
        r = {"glb": glb, "rapport": rap, "vues": vues(glb, os.path.join(dossier, "vues.png"))}
        msg = f"PartCrafter : {len(rap.get('parties', []))} parties en {rap.get('generation_s')} s"
    elif moteur == "holopart":
        if not q.get("glb") or not os.path.exists(q["glb"]):
            raise RuntimeError("HoloPart : il faut un modèle par parties (params.glb)")
        file.progresser(t, "HoloPart", 0.1)
        glb, rap = file.etape(t, "holopart", lambda: holopart(q["glb"], dossier, q.get("seulement", ""),
                                                              q.get("graine", 42)))
        file.progresser(t, "planche de contrôle", 0.9)
        r = {"glb": glb, "rapport": rap, "vues": vues(glb, os.path.join(dossier, "vues.png"))}
        msg = f"HoloPart : {len(rap.get('parties', []))} parties complétées en {rap.get('generation_s')} s"
    elif moteur == "regenerer":
        for k in ("ident", "partie"):
            if not q.get(k):
                raise RuntimeError(f"régénérer une partie : il manque params.{k}")
        r = regenerer(t, p, q, dossier)
        msg = f"Partie « {q['partie']} » régénérée ({r['recalage'].get('mode', 'recalée sur le modèle')})"
    else:
        raise RuntimeError("moteur de parties inconnu : " + moteur)
    return r, msg
