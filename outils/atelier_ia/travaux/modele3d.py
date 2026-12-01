"""Travaux « modele3d » (image de référence -> forme 3D texturée, squelette en option) et « squelette »."""
import os
import shutil

from PIL import Image

from noyau import file, projets, registre, simulation, vision
from noyau.config import C, python_venv
from noyau.outils import ecrire_infos, horodate, lancer, lire_json
from noyau.stockage import ecrire_json, modifier_json
from . import image as travail_image

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Squelettes Quaternius (fichiers <rig>\<id>_copie.glb) : libellé -> identifiant.
SQUELETTES = {"Aucun (statique)": "", "Renard (petit quadrupède, longue queue)": "fox", "Loup": "wolf",
              "Cerf (bois)": "stag", "Biche / chèvre": "deer", "Raton / blaireau (petit, trapu)": "raccoon",
              "Taureau / ours (lourd)": "bull"}


def reference(t, p, d):
    """Image de référence : déposée, ou dessinée avec le modèle d'image choisi (le recommandé par défaut)."""
    q = t["params"]
    ref = os.path.join(d, "reference.png")
    if q.get("image"):
        with Image.open(q["image"]) as im:
            im.convert("RGB").save(ref)
        return ref, ""
    pr = projets.prompts(p)
    cat = q.get("categorie", "creature")
    prompt = vision.prompt_traduit(q, q.get("prompt_brut") or (q["description"] + ", " + pr.get(cat, pr.get(
        "creature", ""))).strip(", "))
    m_img = registre.verifier("image", q.get("modele_image"))
    img = travail_image.generer(m_img, prompt, pr.get("negatif_3d", ""), 1024, 1024, int(q.get("graine", 7)))
    img.save(ref)
    return ref, prompt


def forme(moteur, ref, d):
    """Lance la chaîne 3D ; rend (chemin du .glb texturé, nom lisible). La carte graphique est tenue pendant toute
    la chaîne (forme et texture), puis rendue : la suite (squelette, finition, miniatures) est du processeur."""
    with file.carte("3d:" + moteur):
        if simulation.active():
            return simulation.forme(moteur, ref, d)
        return _forme(moteur, ref, d)


def _effacer(*fichiers, sauf=""):
    """Retire les sorties d'un essai précédent AVANT de lancer un programme : si le programme échoue sans rien écrire,
    un vieux fichier ne passe pas pour le nouveau résultat."""
    for f in fichiers:
        if f and os.path.abspath(f) != os.path.abspath(sauf or os.devnull) and os.path.isfile(f):
            os.remove(f)


def _forme(moteur, ref, d):
    final = os.path.join(d, "modele.glb")
    brut = os.path.join(d, "forme.glb")
    _effacer(final, brut, brut + ".rgba.png", os.path.join(d, "spar3d", "0", "mesh.glb"))
    if moteur in ("triposg", "hybride"):
        lot = os.path.join(d, "lot.json")
        ecrire_json(lot, [{"id": os.path.basename(d), "image": ref, "sortie": brut}])
        out = lancer([python_venv("venv_triposg"), os.path.join(C["local"], "lancer_triposg_lot.py"), lot], 1800)
        if not os.path.exists(brut):
            raise RuntimeError("TripoSG : " + out[-300:])
    if moteur == "triposg":
        out = lancer([C["python_outils"], "-I", os.path.join(C["nuit"], "projeter_texture.py"), brut,
                      brut + ".rgba.png", final, "20000", "2048"], 1800)
        nom = "TripoSG + texture projetée"
    elif moteur in ("spar3d", "hybride"):
        out = lancer([python_venv("venv_spar3d"), os.path.join(C["local"], "lancer_spar3d.py"), ref, "--output-dir",
                      os.path.join(d, "spar3d"), "--texture-resolution", "1024"], 1800)
        src = os.path.join(d, "spar3d", "0", "mesh.glb")
        if not os.path.exists(src):
            raise RuntimeError("SPAR3D : " + out[-300:])
        if moteur == "spar3d":
            shutil.copy(src, final)
            nom = "SPAR3D"
        else:
            out = lancer([C["python_outils"], "-I", os.path.join(C["nuit"], "texturer_triposg.py"), src, brut, final],
                         1800)
            nom = "hybride (forme TripoSG + texture SPAR3D)"
    elif moteur == "trellis2":
        script = os.path.join(C["local"], "lancer_trellis2.py")
        if not os.path.exists(script):
            raise RuntimeError("TRELLIS.2 n'est pas encore installé.")
        out = lancer([python_venv("venv_trellis2"), script, ref, final], 3600)
        nom = "TRELLIS.2"
    else:
        raise ValueError(f"moteur 3D inconnu : {moteur}")
    if not os.path.exists(final):
        raise RuntimeError(f"{nom} : " + out[-300:])
    return final, nom


def riguer(glb, squelette, sortie, moteur="quaternius"):
    """Pose un squelette. Quaternius = Blender (processeur) ; UniRig = modèle d'IA (carte graphique)."""
    if simulation.active():
        with file.processeur():
            return simulation.riguer(glb, squelette, sortie)
    _effacer(sortie, sauf=glb)
    if moteur == "unirig":
        script = os.path.join(C["local"], "lancer_unirig.py")
        if not os.path.exists(script):
            raise RuntimeError("UniRig n'est pas encore installé : choisis un squelette Quaternius.")
        with file.carte("3d:unirig"):
            out = lancer([python_venv("venv_unirig"), script, glb, sortie], 3600)
    else:
        with file.processeur():
            out = lancer([C["blender"], "-b", "--factory-startup", "-P", os.path.join(C["rig"], "rigger.py"), "--",
                          os.path.join(C["rig"], f"{squelette}_copie.glb"), glb, sortie, "0", "auto", "1",
                          "longue" if squelette == "fox" else "courte"], 1800)
    if not os.path.exists(sortie):
        raise RuntimeError("squelette : " + out[-300:])


def miniature(glb, dossier):
    _effacer(*(os.path.join(dossier, f"{v}.png") for v in ("face", "dos", "profil", "dessus", "miniature")))
    with file.processeur():
        if simulation.active():
            simulation.miniature(glb, dossier)
        else:
            lancer([C["blender"], "-b", "--factory-startup", "-P", os.path.join(C["nuit"], "miniature.py"), "--", glb,
                    dossier], 900)
    vues = [os.path.join(dossier, f"{v}.png") for v in ("face", "dos", "profil", "dessus")]
    if not all(os.path.exists(v) for v in vues):
        return None
    planche = Image.new("RGB", (640, 640), "white")
    for k, v in enumerate(vues):
        with Image.open(v) as im:
            planche.paste(im.convert("RGB"), ((k % 2) * 320, (k // 2) * 320))
    sortie = os.path.join(dossier, "miniature.png")
    planche.save(sortie)
    return sortie


def finir(glb, categorie="creature", etage="", options=()):
    """« Finition jeu » (Blender, processeur) : réduction au budget, normales cuites, délighting, harmonisation,
    texture à la bonne taille, LOD à côté. Rend (glb_jeu, rapport) ; le modèle d'origine reste à côté."""
    sortie = glb[:-4] + "_jeu.glb"
    rapport = glb[:-4] + "_jeu_rapport.json"
    _effacer(sortie, rapport)
    with file.processeur():
        if simulation.active():
            simulation.finir(glb, sortie, rapport, categorie)
        else:
            cmd = [C["blender"], "-b", "--factory-startup", "-P", os.path.join(ICI, "finition", "finition_jeu.py"), "--",
                   glb, sortie, rapport, categorie] + (["--etage", str(etage)] if str(etage).isdigit() else []) \
                + list(options)
            out = lancer(cmd, 1800)
            if not os.path.exists(sortie):
                raise RuntimeError("finition jeu : " + out[-300:])
    return sortie, lire_json(rapport, {})


def decouper(glb, d, plan, reference=""):
    """Découpe en parties (voie Blender, sans IA ; les parties par IA sont dans travaux/parties_ia.py) : yeux, sabots,
    bois ou cornes séparés, chacun avec son matériau. Rend {glb, parties, lacet, outil}."""
    c = plan.get("criteres", {})
    desc = (c.get("description") or "").lower()
    if c.get("mouvement") == "volant":
        cat = "oiseau"
    elif any(m in desc for m in ("cerf", "bois", "corne", "bouc", "taureau", "antler", "horn")):
        cat = "cerf"
    elif c.get("mouvement") == "quadrupede":
        cat = "quadrupede"
    else:
        cat = "autre"
    orienter(glb, reference)
    lacet = lire_json(os.path.join(C["nuit"], "orientations.json"), {}).get(glb, {}).get("lacet", 0.0)
    sortie, rapport = os.path.join(d, "modele_parties.glb"), os.path.join(d, "parties.json")
    _effacer(sortie, rapport, sauf=glb)
    with file.processeur():
        out = simulation.decouper(glb, sortie, rapport, cat) or "" if simulation.active() else \
            lancer([C["blender"], "-b", "--factory-startup", "-P", os.path.join(ICI, "parties", "parties_blender.py"),
                    "--", glb, sortie, rapport, str(lacet), cat], 900)
    if not os.path.exists(sortie):
        raise RuntimeError("découpe en parties : " + out[-300:])
    r = lire_json(rapport, {})
    return {"glb": sortie, "parties": r.get("parties", {}), "lacet": lacet, "categorie": cat,
            "outil": "Blender (découpe par couleur)"}


def orienter(glb, image=""):
    """Axe avant du nouveau modèle (orientations.py), tout de suite, pour que la Galerie le montre de face."""
    if simulation.active():
        return
    with file.processeur():
        lancer([C["python_outils"], os.path.join(ICI, "orientations.py"), "--fichier", glb]
               + (["--image", image] if image and os.path.exists(image) else []), 600)


def au_catalogue(p, ident, glb, q, nom_chaine, moteur, anime, image="", **plus):
    """Copie le modèle final dans la galerie du projet et écrit (ou remplace) sa fiche du catalogue 3D."""
    os.makedirs(p["galerie_modeles"], exist_ok=True)
    dst = os.path.join(p["galerie_modeles"], ident + ".glb")
    shutil.copy(glb, dst)
    fiche = {"fichier": dst, "categorie": q.get("categorie") or ("creature" if q.get("squelette") else "decor"),
             "outil": "Atelier : " + nom_chaine, "actuel": "", "hauteur": float(q.get("hauteur", 1.0)),
             "anime": anime, "comparer": q.get("comparer", ""), "version_de": q.get("version_de", ""),
             "prompt": q.get("prompt_brut") or q.get("description", ""), "graine": q.get("graine"), "chaine": moteur,
             "projet": p["id"]}
    fiche.update(plus)

    def poser(c):
        c[ident] = fiche
    modifier_json(p["catalogue_3d"], {}, poser)
    orienter(dst, image)
    return dst


def categorie_finition(q):
    return {"decor": "decor", "objet": "objet", "boss": "boss", "legendaire": "legendaire"}.get(q.get("categorie"), "creature")


def faire_modele3d(t, p, progression=None):
    q = t["params"]
    ident = file.etape(t, "ident", lambda: q.get("ident") or f"atelier_{horodate()}")
    d = os.path.join(p["resultats"], "modeles", ident)
    os.makedirs(d, exist_ok=True)
    avec_rig, avec_finition = bool(q.get("squelette")), bool(q.get("finition", True))
    total = 3 + avec_rig + avec_finition
    pas = iter(range(total))

    def annoncer(nom):
        file.progresser(t, nom, next(pas) / total)

    annoncer("image de référence")
    ref, prompt = file.etape(t, "reference", lambda: reference(t, p, d))
    moteur = registre.entree(t["modele"])["moteur"]
    annoncer("forme 3D et texture")
    final, nom = file.etape(t, "forme", lambda: forme(moteur, ref, d))
    if avec_rig:
        annoncer("squelette")

        def poser_squelette():
            rig = os.path.join(d, "modele_anime.glb")
            m_rig = registre.verifier("squelette", q.get("modele_squelette"))
            riguer(final, q["squelette"], rig, registre.entree(m_rig)["moteur"])
            return rig, " + UniRig" if m_rig == "unirig" else " + rig Quaternius"
        final, suffixe = file.etape(t, "squelette", poser_squelette)
        nom += suffixe
    if avec_finition:  # étapes « finition jeu », activées par défaut
        annoncer("finition jeu")
        final = file.etape(t, "finition", lambda: finir(final, categorie_finition(q), q.get("etage", ""))[0])
        nom += " + finition jeu"
    annoncer("miniatures et Galerie")
    mini = miniature(final, os.path.join(d, "vues"))
    ecrire_infos(os.path.join(d, "description"), {"Description": q.get("description", ""), "Chaine": nom,
                                                  "Modele_id": t["modele"], "Squelette": q.get("squelette", ""),
                                                  "Graine": q.get("graine"), "Prompt": prompt or q.get("description", ""),
                                                  "Version_de": q.get("version_de", ""), "Projet": p["id"],
                                                  "Comparaison": t.get("comparaison") or ""})
    galerie = au_catalogue(p, ident, final, dict(q, prompt_brut=prompt or q.get("prompt_brut", "")), nom, t["modele"],
                           avec_rig,
                           next((x for x in (os.path.join(d, "forme.glb.rgba.png"), ref) if os.path.exists(x)), ""))
    return {"glb": final, "reference": ref, "miniature": mini, "galerie": galerie, "cle": "3d:" + ident,
            "prompt": prompt or q.get("prompt_brut", "")}, nom


def faire_squelette(t, p):
    q = t["params"]
    ident = file.etape(t, "ident", lambda: f"rig_{horodate()}")
    d = os.path.join(p["resultats"], "squelettes", ident)
    os.makedirs(d, exist_ok=True)
    src = os.path.join(d, "entree.glb")
    shutil.copy(q["glb"], src)
    sortie = os.path.join(d, "anime.glb")
    riguer(src, q["squelette"], sortie, registre.entree(t["modele"])["moteur"])
    mini = miniature(sortie, os.path.join(d, "vues"))
    return {"glb": sortie, "miniature": mini}, "squelette " + q["squelette"]


def squelette_sans_carte(t):
    """Vrai si ce travail « squelette » n'utilise pas la carte (Quaternius = Blender) : il peut démarrer même quand
    elle est prise."""
    return registre.entree(t.get("modele") or "quaternius")["moteur"] != "unirig"
