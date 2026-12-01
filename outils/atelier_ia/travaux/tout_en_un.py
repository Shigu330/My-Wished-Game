"""Travail « tout_en_un » : un sujet complet à partir de quelques critères.

1) choisir(criteres) propose un PLAN (étapes, squelette, sons, prompts) que la page montre et laisse modifier ;
2) faire(t, p) exécute le plan dans la file (une seule demande, plusieurs étapes, avancement visible) :
   prompt -> image de référence -> 3D (meilleure chaîne du registre) -> squelette et animations -> sons
   -> icône -> carte (nom et description proposés) ;
3) le résultat est UN sujet de la Galerie (catalogue 3D du projet, clé 3d:<ident>) avec sa page /tout_en_un/<ident>.
« Refaire seulement cette étape » = une nouvelle demande tout_en_un avec params {reprendre: <ident>, etapes: [...]}."""
import json
import os
import shutil

from noyau import file, projets, registre
from noyau.outils import IMAGES, horodate, lire_json
from . import audio, image as travail_image, modele3d

NATURES = {"humain": "humain / humanoïde", "animal": "animal / créature", "elementaire": "élémentaire / magique",
           "plante": "plante", "objet": "objet / décor"}
MOUVEMENTS = {"bipede": "bipède", "quadrupede": "quadrupède", "volant": "volant", "nageur": "nageur",
              "rampant": "rampant", "immobile": "immobile"}
TAILLES = {"petit": ("petit", 0.4), "moyen": ("moyen", 1.0), "grand": ("grand", 1.9), "gigantesque": ("gigantesque", 3.5)}
ELEMENTS = {"": "aucun", "feu": "feu", "eau": "eau", "terre": "terre", "vent": "vent", "foudre": "foudre",
            "flore": "flore", "faune": "faune", "glace": "glace", "ombre": "ombre", "lumiere": "lumière"}
ELEMENTS_EN = {"feu": "fire, embers and flames", "eau": "water, flowing droplets", "terre": "earth, stone and moss",
               "vent": "wind, swirling air", "foudre": "lightning, crackling sparks", "flore": "leaves, vines and flowers",
               "faune": "wild fur and feathers", "glace": "ice and frost", "ombre": "shadow and dark mist",
               "lumiere": "radiant light"}
ETAPES = ("prompt", "image", "3d", "squelette", "finition", "sons", "icone", "carte")
NOMS_ETAPES = {"prompt": "Prompt", "image": "Image de référence", "3d": "Modèle 3D texturé",
               "squelette": "Squelette et animations", "finition": "Finition jeu (polygones, LOD, textures)", "sons": "Sons", "icone": "Icône", "carte": "Carte (nom et texte)"}


def _squelette(nature, mouvement, taille):
    """Squelette Quaternius selon la nature, le déplacement et la taille ; '' = aucun (avec la raison)."""
    if nature in ("animal", "elementaire") and mouvement == "quadrupede":
        return {"petit": "fox", "moyen": "wolf", "grand": "stag", "gigantesque": "bull"}.get(taille, "wolf"), \
            "quadrupède : squelette Quaternius de sa taille"
    if mouvement == "volant":
        return "", "volant : pas encore de squelette oiseau ou dragon (UniRig indisponible) — modèle statique"
    if nature == "humain" or mouvement == "bipede":
        return "", "bipède : pas encore de squelette humanoïde (UniRig indisponible) — modèle statique"
    if nature in ("objet", "plante") or mouvement == "immobile":
        return "", "objet ou plante : pas de squelette"
    return "", "ce déplacement n'a pas encore de squelette — modèle statique"


def _sons(nature, mouvement, element, description):
    el = ELEMENTS_EN.get(element, "")
    if nature == "humain":
        return [{"nom": "voix", "prompt": f"short non-verbal human vocal sound, effort grunt and breath, no words, "
                                          f"game character, {description}", "duree": 1.5}]
    if nature == "animal":
        return [{"nom": "cri", "prompt": f"animal call of {description}, natural creature vocalization", "duree": 2.0},
                {"nom": "cri_attaque", "prompt": f"aggressive attack roar of {description}, short and fierce", "duree": 1.5}]
    if nature == "objet":
        return [{"nom": "effet", "prompt": f"sound effect of {description} being used or moved, foley", "duree": 2.0}]
    return [{"nom": "ambiance", "prompt": f"magical ambience of {el or description}, soft elemental hum, loopable",
             "duree": 6.0}]


def choisir(criteres):
    """Plan proposé (modifiable avant le lancement) à partir des critères du formulaire."""
    nature = criteres.get("nature", "animal")
    mouvement = criteres.get("mouvement", "quadrupede")
    taille = criteres.get("taille", "moyen")
    element = criteres.get("element", "")
    desc = (criteres.get("description") or "").strip()
    sq, raison = _squelette(nature, mouvement, taille)
    etapes = ["prompt", "image", "3d"] + (["squelette"] if sq else []) + ["finition", "sons", "icone", "carte"]
    categorie = "decor" if nature in ("objet", "plante") else "creature"
    return {"criteres": {"nature": nature, "mouvement": mouvement, "taille": taille, "element": element,
                         "etage": criteres.get("etage", ""), "description": desc},
            "etapes": etapes, "squelette": sq, "raison_squelette": raison, "animations": bool(sq),
            "sons": _sons(nature, mouvement, element, desc), "categorie": categorie,
            "hauteur": TAILLES.get(taille, ("", 1.0))[1],
            "modele_image": registre.recommande("image"), "modele_3d": registre.recommande("modele3d"),
            "modele_squelette": registre.recommande("squelette"), "modele_son": registre.recommande("bruitage"),
            "modele_icone": registre.recommande("image"), "comparer": criteres.get("comparer", ""), "estimation_s": estimer(etapes, 1)}


def estimer(etapes, n_sons=1):
    m = registre.tous()
    t = {"prompt": 1, "image": m.get(registre.recommande("image"), {}).get("temps_moyen_s") or 70,
         "3d": m.get(registre.recommande("modele3d"), {}).get("temps_moyen_s") or 120, "squelette": 60,
         "sons": (m.get("stable_audio_open", {}).get("temps_moyen_s") or 80) * max(n_sons, 1), "finition": 40,
         "icone": 40, "carte": 1}
    return round(sum(t.get(e, 30) for e in etapes) + 90)  # + miniatures et chargements


def prompt_de(plan, p):
    c = plan["criteres"]
    pr = projets.prompts(p)
    el = ELEMENTS_EN.get(c.get("element", ""), "")
    taille = {"petit": "small", "moyen": "", "grand": "large", "gigantesque": "huge towering"}.get(c.get("taille"), "")
    corps = ", ".join(x for x in (c["description"], taille, (el + " elemental details") if el else "") if x)
    return corps + ", " + pr.get(plan["categorie"], pr.get("creature", ""))


def _carte(plan, ident):
    """Nom et texte proposés à partir des critères (sans modèle de langue : à retoucher dans la Galerie)."""
    c = plan["criteres"]
    d = c["description"].strip().rstrip(".")
    nom = d[:1].upper() + d[1:]
    for coupe in (" aux ", " avec ", " qui ", ", "):
        if coupe in nom:
            nom = nom.split(coupe)[0]
    for art in ("Un ", "Une ", "Le ", "La ", "Les ", "L'"):
        if nom.startswith(art):
            nom = nom[len(art):]
            nom = nom[:1].upper() + nom[1:]
    morceaux = [f"{NATURES.get(c['nature'], c['nature']).split(' /')[0].capitalize()} {MOUVEMENTS.get(c['mouvement'], '')}",
                {"petit": "de petite taille", "moyen": "de taille moyenne", "grand": "de grande taille",
                 "gigantesque": "gigantesque"}.get(c["taille"], "")]
    if c.get("element"):
        morceaux.append(f"lié à l'élément {ELEMENTS.get(c['element'], c['element'])}")
    texte = " ".join(morceaux) + "."
    if c.get("etage"):
        texte += f" On le rencontre à l'étage {c['etage']}."
    texte += f" {d[:1].upper() + d[1:]}."
    return {"nom": nom, "texte": texte, "propose": True, "ident": ident}


def faire(t, p):
    q = t["params"]
    reprise = q.get("reprendre")
    if reprise:  # « Refaire seulement cette étape » : on repart du sujet existant
        d = os.path.join(p["resultats"], "tout_en_un", reprise)
        res = lire_json(os.path.join(d, "resultat.json"), None)
        if res is None:
            raise ValueError(f"sujet Tout-en-un introuvable : {reprise}")
        plan = res["plan"]
        plan.update({k: v for k, v in q.get("plan_modifie", {}).items()})
        # Refaire une étape refait aussi celles qui en dépendent (nouvelle image -> nouvelle 3D -> nouveau rig).
        suite = {"prompt": ["image", "3d", "squelette", "finition"], "image": ["3d", "squelette", "finition"],
                 "3d": ["squelette", "finition"], "squelette": ["finition"]}
        voulues = set(q.get("etapes") or [])
        for e in list(voulues):
            voulues |= set(suite.get(e, []))
        etapes = [e for e in ETAPES if e in voulues and (e != "squelette" or plan.get("squelette"))]
        ident = reprise
    else:
        plan = q["plan"]
        etapes, ident = plan["etapes"], q.get("ident") or f"tout_{horodate()}"
        d = os.path.join(p["resultats"], "tout_en_un", ident)
        os.makedirs(d, exist_ok=True)
        res = {"ident": ident, "plan": plan, "etapes": {}, "projet": p["id"]}
    res.setdefault("etapes", {})
    n = len(etapes)

    def fait(e, quoi):
        res["etapes"][e] = quoi
        json.dump(res, open(os.path.join(d, "resultat.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)

    for k, e in enumerate(etapes):
        file.progresser(t, f"{k + 1}/{n} · {NOMS_ETAPES.get(e, e)}", k / max(n, 1))
        if e == "prompt":
            fait(e, {"prompt": plan.get("prompt") or prompt_de(plan, p)})
        elif e == "image":
            pr = res["etapes"].get("prompt", {}).get("prompt") or prompt_de(plan, p)
            img = travail_image.generer(plan["modele_image"], pr, projets.prompts(p).get("negatif_3d", ""), 1024, 1024,
                                        int(q.get("graine", plan.get("graine", 7))))
            img.save(os.path.join(d, "reference.png"))
            fait(e, {"reference": os.path.join(d, "reference.png"), "modele": plan["modele_image"]})
        elif e == "3d":
            IMAGES.arreter()
            moteur = registre.entree(registre.verifier("modele3d", plan["modele_3d"]))["moteur"]
            glb, nom = modele3d.forme(moteur, os.path.join(d, "reference.png"), d)
            fait(e, {"glb": glb, "chaine": nom, "modele": plan["modele_3d"]})
        elif e == "squelette":
            if not plan.get("squelette"):
                fait(e, {"saute": plan.get("raison_squelette", "pas de squelette")})
                continue
            rig = os.path.join(d, "modele_anime.glb")
            modele3d.riguer(res["etapes"]["3d"]["glb"], plan["squelette"], rig,
                            registre.entree(plan.get("modele_squelette") or "quaternius")["moteur"])
            fait(e, {"glb": rig, "squelette": plan["squelette"]})
        elif e == "finition":
            src = res["etapes"].get("squelette", {}).get("glb") or res["etapes"]["3d"]["glb"]
            cat = "decor" if plan["categorie"] == "decor" else ("boss" if plan["criteres"].get("taille") == "gigantesque"
                                                               else "creature")
            glb_jeu, rapport = modele3d.finir(src, cat, plan["criteres"].get("etage", ""))
            fait(e, {"glb": glb_jeu, "hd": src, "rapport": rapport.get("apres", {}),
                     "avant": rapport.get("avant", {}).get("triangles")})
        elif e == "sons":
            IMAGES.arreter()
            sons = []
            for s in plan.get("sons", []):
                tt = {"params": {"description": s["prompt"], "prompt_brut": s["prompt"], "duree": s.get("duree", 2),
                                 "graine": 7}, "modele": plan.get("modele_son") or "stable_audio_open"}
                r, _ = audio.faire_bruitage(tt, p)
                dst = os.path.join(d, f"son_{s['nom']}.wav")
                shutil.copy(r["son"], dst)
                sons.append({"nom": s["nom"], "fichier": dst, "prompt": s["prompt"]})
            fait(e, {"sons": sons})
        elif e == "icone":
            c = plan["criteres"]
            pr = plan.get("prompt_icone") or (
                f"game inventory icon of {c['description']}, {ELEMENTS_EN.get(c.get('element', ''), '')}, "
                + (projets.prompts(p).get("icone") or "single subject centered, plain flat background, no text"))
            img = travail_image.generer(plan.get("modele_icone") or registre.recommande("image"), pr, "", 1024, 1024, 7)
            img.save(os.path.join(d, "icone_grande.png"))
            img.resize((256, 256)).save(os.path.join(d, "icone.png"))
            fait(e, {"icone": os.path.join(d, "icone.png"), "prompt": pr})
        elif e == "carte":
            fait(e, _carte(plan, ident))
    # Sujet de la Galerie : le .glb final (animé s'il y a un squelette) au catalogue 3D du projet.
    glb = (res["etapes"].get("finition", {}).get("glb") or res["etapes"].get("squelette", {}).get("glb")
           or res["etapes"].get("3d", {}).get("glb"))
    if glb and os.path.exists(glb):
        mini = modele3d.miniature(glb, os.path.join(d, "vues"))
        c = plan["criteres"]
        modele3d.au_catalogue(p, ident, glb, {"categorie": plan["categorie"], "hauteur": plan.get("hauteur", 1.0),
                                              "description": c["description"], "comparer": plan.get("comparer", ""),
                                              "prompt_brut": res["etapes"].get("prompt", {}).get("prompt", ""),
                                              "squelette": plan.get("squelette", ""), "graine": 7},
                              res["etapes"].get("3d", {}).get("chaine", "") + " (Tout-en-un)",
                              plan.get("modele_3d"), bool(plan.get("squelette")), os.path.join(d, "reference.png"))
        cat = lire_json(p["catalogue_3d"], {})
        if ident in cat:
            cat[ident]["tout_en_un"] = os.path.join(d, "resultat.json")
            json.dump(cat, open(p["catalogue_3d"], "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        res["miniature"] = mini
    res["fini"] = True
    json.dump(res, open(os.path.join(d, "resultat.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    return {"dossier": d, "resultat": os.path.join(d, "resultat.json"), "page": f"/tout_en_un/{ident}?projet={p['id']}",
            "cle": "3d:" + ident, "glb": glb}, f"{n} étape(s) : " + ", ".join(NOMS_ETAPES.get(e, e) for e in etapes)
