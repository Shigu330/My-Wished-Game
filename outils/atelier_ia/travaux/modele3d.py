"""Travaux « modele3d » (image de référence -> forme 3D texturée, squelette en option) et « squelette »."""
import os
import re
import shutil

from PIL import Image

from noyau import controle, file, projets, registre, simulation, vision
from noyau.config import C, python_venv
from noyau.outils import ecrire_infos, horodate, lancer, lire_json
from noyau.stockage import ecrire_json, modifier_json
from . import image as travail_image

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Scripts Blender du squelette et des miniatures : ceux de l'Atelier (dossier externes), mis à jour avec lui. Les
# squelettes eux-mêmes (<id>_copie.glb, copies des animaux du jeu) restent dans le dossier « rig » du PC.
RIGGER = os.path.join(ICI, "externes", "rig", "rigger.py")
MINIATURE = os.path.join(ICI, "externes", "nuit_3d", "miniature.py")
ETIREMENT_MAX = 1.6  # au-delà (ou en dessous de 1 / 1,6), le squelette choisi déforme nettement le modèle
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


def blender(script, *args, delai=1800):
    """Lance un script Blender sans fenêtre et rend sa sortie. Blender finit avec le code 0 même quand le script
    plante : chaque script écrit « … OK » à la fin, et c'est ce mot que l'appelant vérifie."""
    return lancer([C["blender"], "-b", "--factory-startup", "--python-exit-code", "1", "-P", script, "--"]
                  + [str(a) for a in args], delai)


def lacet_connu(glb, image="", origine=""):
    """Sens du modèle : (lacet en degrés, d'où il vient), ou (None, "") si rien ne le dit. Convention
    d'orientations.py : la rotation autour de la verticale qui amène l'avant du modèle vers +Z.
    Dans l'ordre : correction faite à la main dans la Galerie sur le modèle d'origine, modèle du jeu, puis silhouette
    du modèle calée sur son image de référence. Un sens déduit d'un ancien squelette ne compte pas (il a pu être
    posé à l'envers), le lacet 0 « par défaut » non plus."""
    if simulation.active():
        return simulation.lacet(origine or glb, image)
    for fichier in dict.fromkeys(f for f in (origine, glb) if f):
        manuel = lire_json(os.path.join(C["nuit"], "orientations_manuelles.json"), {}).get(fichier)
        if isinstance(manuel, dict) and "lacet" in manuel:
            return float(manuel["lacet"]), "manuel"
        cache = os.path.join(C["nuit"], "orientations.json")
        connu = lire_json(cache, {}).get(fichier) or {}
        perime = bool(connu) and os.path.exists(fichier) and os.path.getmtime(fichier) > os.path.getmtime(cache)
        if (image and os.path.exists(image)) or not connu or perime:
            # recalculé avec l'image : elle a pu changer depuis le dernier calcul. Sans image, on garde ce qui est
            # déjà connu (un recalcul à l'aveugle remplacerait un sens lu sur l'image par le lacet 0 par défaut),
            # sauf si le modèle a été remplacé depuis : le sens connu était celui de l'ancien.
            orienter(fichier, image)
        o = lire_json(os.path.join(C["nuit"], "orientations.json"), {}).get(fichier) or {}
        if o.get("source") in ("jeu", "image") and "lacet" in o:
            return float(o["lacet"]), o["source"]
    return None, ""


def riguer(glb, squelette, sortie, moteur="quaternius", lacet=None, retourner=False):
    """Pose un squelette. Quaternius = Blender (processeur) ; UniRig = modèle d'IA (carte graphique).
    `lacet` : sens du modèle (voir lacet_connu) ; sans lui, le sens tête / queue n'est que supposé et le rapport le
    dit. `retourner` : demi-tour demandé (l'animal marchait à reculons). Rend le rapport du rig : {sens, etirement,
    poids, materiaux, os, animations} ({} pour UniRig)."""
    if os.path.abspath(glb) == os.path.abspath(sortie):
        raise ValueError("squelette : le fichier de sortie est le modèle lu (il serait écrasé par son propre rig)")
    rapport = sortie[:-4] + "_rig.json"
    source = os.path.join(C["rig"], f"{squelette}_copie.glb")
    if moteur != "unirig" and not simulation.active() and not os.path.isfile(source):
        # vérifié avant d'effacer quoi que ce soit : un squelette absent ne coûte pas l'ancien résultat
        raise RuntimeError(f"squelette « {squelette} » introuvable sur ce PC (attendu : {source})")
    _effacer(sortie, rapport)
    if simulation.active():
        with file.processeur():
            simulation.riguer(glb, squelette, sortie, rapport, lacet, retourner)
        return lire_json(rapport, {})
    if moteur == "unirig":
        script = os.path.join(C["local"], "lancer_unirig.py")
        if not os.path.exists(script):
            raise RuntimeError("UniRig n'est pas encore installé : choisis un squelette Quaternius.")
        with file.carte("3d:unirig"):
            out = lancer([python_venv("venv_unirig"), script, glb, sortie], 3600)
        if not os.path.exists(sortie):
            raise RuntimeError("squelette : " + out[-300:])
        return {}
    with file.processeur():
        out = blender(RIGGER, source, glb, sortie, "0", "auto", "1", "longue" if squelette == "fox" else "courte",
                      "--rapport", rapport, *(["--lacet", lacet] if lacet is not None else []),
                      *(["--retourner"] if retourner else []))
    if "RIG OK" not in out or not os.path.exists(sortie):
        erreur = re.findall(r"ERREUR RIG : (.+)", out)
        _effacer(sortie, sauf=glb)  # un fichier écrit avant une erreur ne passe pas pour un squelette réussi
        raise RuntimeError("squelette : " + (erreur[-1].strip() if erreur else out[-300:]))
    return lire_json(rapport, {})


def alertes_rig(rapport):
    """Ce que le rapport du squelette donne à vérifier à l'œil : des phrases pour la demande et la page du sujet."""
    alertes = []
    sens = rapport.get("sens") or {}
    if sens and not sens.get("verifie"):
        alertes.append("squelette : sens tête / queue non vérifié (aucune image de référence ne le dit) : regarde "
                       "l'animation de marche, et retourne le squelette s'il marche à reculons")
    e = rapport.get("etirement")
    if isinstance(e, (int, float)) and e > 0 and not 1 / ETIREMENT_MAX <= e <= ETIREMENT_MAX:
        alertes.append(f"squelette : modèle {'étiré' if e > 1 else 'tassé'} en longueur (× {e:.2f}) pour tenir sur ce "
                       "squelette : essaie un squelette d'une autre taille")
    methode = str((rapport.get("poids") or {}).get("methode") or "")
    if "repli" in methode or "os le plus proche" in methode:
        alertes.append(f"squelette : poids automatiques en échec, remplacés ({methode}) : les déformations sont à "
                       "regarder de près")
    return alertes


def miniature(glb, dossier):
    _effacer(*(os.path.join(dossier, f"{v}.png") for v in ("face", "dos", "profil", "dessus", "miniature")))
    with file.processeur():
        if simulation.active():
            simulation.miniature(glb, dossier)
        else:
            blender(MINIATURE, glb, dossier, delai=900)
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


def finir(glb, categorie="creature", etage="", options=(), lacet=None):
    """« Finition jeu » (Blender, processeur) : réduction au budget, normales cuites, délighting, harmonisation,
    texture à la bonne taille, LOD à côté. Rend (glb_jeu, rapport) ; le modèle d'origine reste à côté.
    `lacet` (voir lacet_connu) : pour un modèle SANS squelette, il dit où est la tête, dont les détails sont gardés
    (un modèle animé a ses os de tête, le lacet ne lui sert pas)."""
    sortie = glb[:-4] + "_jeu.glb"
    rapport = glb[:-4] + "_jeu_rapport.json"
    # Tout ce que la finition écrit à côté : une finition ratée ne laisse ni vieille carte de normales ni vieux LOD.
    voisins = [glb[:-4] + suffixe for suffixe in ("_jeu_normales.png", "_jeu_lod1.glb", "_jeu_lod2.glb")]
    _effacer(sortie, rapport, *voisins)
    with file.processeur():
        if simulation.active():
            simulation.finir(glb, sortie, rapport, categorie)
        else:
            out = blender(os.path.join(ICI, "finition", "finition_jeu.py"), glb, sortie, rapport, categorie,
                          *(["--etage", etage] if str(etage).isdigit() else []),
                          *(["--lacet", lacet] if lacet is not None else []), *options)
            if "FINITION OK" not in out or not os.path.exists(sortie):
                _effacer(sortie, rapport, *voisins)
                erreurs = [l.split("ERREUR FINITION :", 1)[1].strip() for l in out.splitlines() if "ERREUR FINITION :" in l]
                raise RuntimeError("finition jeu : " + (erreurs[-1] if erreurs else out[-300:]))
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
    connu, source = lacet_connu(glb, reference)
    lacet = connu if connu is not None else 0.0
    sortie, rapport = os.path.join(d, "modele_parties.glb"), os.path.join(d, "parties.json")
    _effacer(sortie, rapport, sauf=glb)
    with file.processeur():
        if simulation.active():
            simulation.decouper(glb, sortie, rapport, cat)
        else:
            out = blender(os.path.join(ICI, "parties", "parties_blender.py"), glb, sortie, rapport, lacet, cat,
                          delai=900)
            if "PARTIES OK" not in out or not os.path.exists(sortie):
                _effacer(sortie, rapport, sauf=glb)
                raise RuntimeError("découpe en parties : " + out[-300:])
    r = lire_json(rapport, {})
    notes = [str(n) for n in r.get("notes") or []]
    if connu is None:
        notes.append("sens du modèle inconnu (pas d'image de référence lisible) : la tête a été cherchée du côté "
                     "supposé, les yeux peuvent manquer")
    return {"glb": sortie, "parties": r.get("parties", {}), "lacet": lacet, "sens": source or "inconnu",
            "categorie": cat, "outil": "Blender (découpe par couleur)", "notes": notes}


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


def au_catalogue_sans_modele(p, ident, tout_en_un, raison, prompt="", plan=None):
    """Sujet Tout-en-un qui n'a pas (encore) de modèle 3D, par exemple parce que son image de référence est refusée :
    il a quand même sa fiche au catalogue, pour que la Galerie le montre avec son image et la raison. Un sujet qui a
    déjà un modèle garde sa fiche."""
    plan = plan or {}

    def poser(c):
        ancien = c.get(ident)
        if isinstance(ancien, dict) and not ancien.get("sans_modele"):
            return
        c[ident] = {"fichier": "", "sans_modele": str(raison), "categorie": plan.get("categorie") or "creature",
                    "outil": "Atelier : Tout-en-un", "actuel": "", "hauteur": float(plan.get("hauteur", 1.0)),
                    "anime": False, "comparer": plan.get("comparer", ""), "version_de": "", "prompt": prompt,
                    "graine": plan.get("graine"), "chaine": plan.get("modele_3d") or "", "projet": p["id"],
                    "tout_en_un": tout_en_un}
    modifier_json(p["catalogue_3d"], {}, poser)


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
    # Le sens du modèle (où est la tête) se lit sur l'image qui a servi à le faire, détourée si elle existe.
    image_sens = next((x for x in (os.path.join(d, "forme.glb.rgba.png"), ref) if os.path.exists(x)), "")
    # Bords de l'image de référence (P-128) : un cadre, un décor ou un sol finissent dans le modèle. Ici, seulement
    # une alerte ; la reprise automatique de l'image est dans le Tout-en-un (travaux/boucle.py).
    alertes = [a.replace("bords : ", "bords de l'image de référence : ", 1) for a in controle.bords(ref)["alertes"]]
    if avec_rig:
        annoncer("squelette")

        def poser_squelette():
            rig = os.path.join(d, "modele_anime.glb")
            m_rig = registre.verifier("squelette", q.get("modele_squelette"))
            lacet, _ = lacet_connu(final, image_sens)
            rapport = riguer(final, q["squelette"], rig, registre.entree(m_rig)["moteur"], lacet, bool(q.get("retourner")))
            return rig, " + UniRig" if m_rig == "unirig" else " + rig Quaternius", alertes_rig(rapport)
        pose = list(file.etape(t, "squelette", poser_squelette))
        final, suffixe = pose[0], pose[1]
        alertes += pose[2] if len(pose) > 2 else []
        nom += suffixe
    if avec_finition:  # étapes « finition jeu », activées par défaut
        annoncer("finition jeu")

        def finition():
            lacet = None if avec_rig else lacet_connu(final, image_sens)[0]
            return finir(final, categorie_finition(q), q.get("etage", ""), lacet=lacet)[0]
        final = file.etape(t, "finition", finition)
        nom += " + finition jeu"
    annoncer("miniatures et Galerie")
    mini = miniature(final, os.path.join(d, "vues"))
    ecrire_infos(os.path.join(d, "description"), {"Description": q.get("description", ""), "Chaine": nom,
                                                  "Modele_id": t["modele"], "Squelette": q.get("squelette", ""),
                                                  "Graine": q.get("graine"), "Prompt": prompt or q.get("description", ""),
                                                  "Version_de": q.get("version_de", ""), "Projet": p["id"],
                                                  "Comparaison": t.get("comparaison") or ""})
    galerie = au_catalogue(p, ident, final, dict(q, prompt_brut=prompt or q.get("prompt_brut", "")), nom, t["modele"],
                           avec_rig, image_sens)
    return {"glb": final, "reference": ref, "miniature": mini, "galerie": galerie, "cle": "3d:" + ident,
            "prompt": prompt or q.get("prompt_brut", ""), "alertes": alertes}, nom


def faire_squelette(t, p):
    q = t["params"]
    ident = file.etape(t, "ident", lambda: f"rig_{horodate()}")
    d = os.path.join(p["resultats"], "squelettes", ident)
    os.makedirs(d, exist_ok=True)
    src = os.path.join(d, "entree.glb")
    shutil.copy(q["glb"], src)
    sortie = os.path.join(d, "anime.glb")

    def poser():
        # Le sens : donné avec la demande (params.lacet), sinon celui que la Galerie connaît pour ce modèle.
        if q.get("lacet") not in (None, ""):
            lacet = float(q["lacet"])
        else:
            lacet, _ = lacet_connu(src, "", origine=q["glb"])
        return riguer(src, q["squelette"], sortie, registre.entree(t["modele"])["moteur"], lacet, bool(q.get("retourner")))
    rapport = file.etape(t, "squelette", poser)
    mini = miniature(sortie, os.path.join(d, "vues"))
    return {"glb": sortie, "miniature": mini, "rig": rapport, "alertes": alertes_rig(rapport)}, "squelette " + q["squelette"]


def squelette_sans_carte(t):
    """Vrai si ce travail « squelette » n'utilise pas la carte (Quaternius = Blender) : il peut démarrer même quand
    elle est prise."""
    return registre.entree(t.get("modele") or "quaternius")["moteur"] != "unirig"
