"""Travail « tout_en_un » : un sujet complet à partir de quelques critères.

1) choisir(criteres) propose un PLAN (étapes, squelette, sons, prompts) que la page montre et laisse modifier ;
2) faire(t, p) exécute le plan dans la file (une seule demande, plusieurs étapes, avancement visible) :
   prompt -> image de référence -> 3D (meilleure chaîne du registre) -> squelette et animations -> sons
   -> icône -> carte (nom et description proposés) ;
3) le résultat est UN sujet de la Galerie (catalogue 3D du projet, clé 3d:<ident>) avec sa page /tout_en_un/<ident>.
« Refaire seulement cette étape » = une nouvelle demande tout_en_un avec params {reprendre: <ident>, etapes: [...]}."""
import os
import shutil

from noyau import file, projets, registre
from noyau.outils import dans, horodate, lire_json
from noyau.stockage import ecrire_json, modifier_json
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
FEMININ = ("une ", "forgeronne", "naine", "guerrière", "reine", "prêtresse", "fille", "femme", "sorcière", "chasseuse",
           "marchande", "gardienne", "elfe ")
ETAPES = ("prompt", "image", "3d", "parties", "squelette", "finition", "sons", "icone", "carte")
NOMS_ETAPES = {"prompt": "Prompt", "image": "Image de référence", "3d": "Modèle 3D texturé",
               "parties": "Parties (yeux, sabots, bois…)",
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


def _sons(nature, mouvement, element, description, taille="moyen"):
    """Sons proposés selon la NATURE (règle de jonathan) : un humain a une VOIX (sons vocaux sans paroles), un animal
    ou une créature a un CRI (et un cri d'attaque), un objet inanimé a un BRUITAGE (SFX), une plante ou un
    élémentaire a une AMBIANCE. Prompts en anglais court, à la manière conseillée par Stable Audio Open
    (« The sound of … ») ; la description française reste entre parenthèses pour garder le sujet."""
    el = ELEMENTS_EN.get(element, "")
    gros = {"petit": "small", "moyen": "medium-sized", "grand": "large", "gigantesque": "huge"}.get(taille, "")
    sujet = f"({description})" if description else ""
    if nature == "humain":
        femme = any(m in description.lower() + " " for m in FEMININ)
        qui = "a woman" if femme else "a man"
        return [{"nom": "voix_effort", "prompt": f"The sound of {qui} making a short effort grunt and breath, "
                                                 f"non-verbal, no words, game character voice {sujet}", "duree": 1.5},
                {"nom": "voix_douleur", "prompt": f"The sound of {qui} making a short pained exclamation, non-verbal, "
                                                  f"no words {sujet}", "duree": 1.2}]
    if nature == "animal" or (nature == "elementaire" and mouvement != "immobile"):
        bete = "bird" if mouvement == "volant" else "creature"
        cri = "screech" if mouvement == "volant" else "call"
        attaque = "fierce screech" if mouvement == "volant" else "aggressive growl and roar"
        el_txt = f", with {el}" if el and nature == "elementaire" else ""
        return [{"nom": "cri", "prompt": f"The {cri} of a {gros} wild {bete}{el_txt}, natural animal vocalization {sujet}",
                 "duree": 2.0},
                {"nom": "cri_attaque", "prompt": f"The {attaque} of a {gros} wild {bete} attacking, short {sujet}",
                 "duree": 1.5}]
    if nature == "objet":
        return [{"nom": "bruitage", "prompt": f"The sound of an object being picked up, moved and set down, foley "
                                              f"sound effect {sujet}", "duree": 2.0}]
    return [{"nom": "ambiance", "prompt": f"Soft magical ambience of {el or 'rustling leaves and gentle wind'}, "
                                          f"calm elemental hum, loopable {sujet}", "duree": 6.0}]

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
            "sons": _sons(nature, mouvement, element, desc, taille), "categorie": categorie,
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




def categorie_prompt(c):
    """Modèle de prompt selon les critères : humain, volant, objet/décor, ou créature (quadrupède par défaut)."""
    if c.get("nature") == "humain":
        return "humain"
    if c.get("nature") in ("objet",):
        return "objet"
    if c.get("nature") == "plante" or c.get("mouvement") == "immobile":
        return "decor"
    if c.get("mouvement") == "volant":
        return "volant"
    return "creature"


def prompt_de(plan, p):
    """Prompt de l'image de base d'un Tout-en-un (voir assembler)."""
    return assembler(p, plan["criteres"])


def assembler(p, c, categorie=None):
    """LE prompt assemblé (site, API, CLI, Claude) : description (+ précision anglaise), détails des parties, taille,
    élément, alignement, puis le modèle de la catégorie (pose, détails, style, fond et lumière, tous en blocs).
    Ordre conseillé par les guides des modèles : le sujet d'abord, le style ensuite."""
    pr = projets.prompts(p)
    desc = c["description"].strip()
    indices = []
    if c.get("nature") == "humain" and any(m in desc.lower() + " " for m in FEMININ):
        indices.append("female character, a woman")  # Qwen comprend mal le féminin en français
    taille = {"petit": "small", "moyen": "", "grand": "large", "gigantesque": "huge towering"}.get(c.get("taille"), "")
    el = (pr.get("elements") or {}).get(c.get("element", "")) or ((ELEMENTS_EN.get(c.get("element", "")) or "") and
                                                                  ELEMENTS_EN[c["element"]] + " elemental details")
    ali = (pr.get("alignements") or {}).get(c.get("alignement", ""), "")
    parties = (c.get("details") or "").strip()  # détails des parties : « yeux ambre, museau noir, … »
    corps = ", ".join(x for x in [desc] + indices + [parties, taille, el, ali] if x)
    modele = pr.get(categorie or categorie_prompt(c)) or pr.get("creature", "")
    return corps + ", " + modele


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


OISEAUX = ("aigle", "milan", "martinet", "heron", "chouette", "haute_aile", "rafale")


def criteres_de(element):
    """Critères devinés pour un élément existant de la Galerie (modifiables avant le lancement)."""
    cle = element.get("cle", "")
    nom = cle.split(":", 1)[-1]
    type_ = element.get("type", "")
    objet = type_ in ("décor", "sol") or element.get("categorie") == "decor"
    vole = any(o in nom for o in OISEAUX)
    h = float(element.get("hauteur") or 1.0)
    elem = next((e for e in ELEMENTS if e and nom.endswith("_" + e)), "")
    return {"description": (element.get("titre") or nom).replace("_", " "),
            "nature": "objet" if objet else "animal", "taille": "petit" if h < 0.5 else "moyen" if h < 1.2 else
            "grand" if h < 2.5 else "gigantesque", "mouvement": "immobile" if objet else "volant" if vole else "quadrupede",
            "element": elem, "etage": str(element.get("etage") or "")}


def preparer_depuis(p, element, glb, reference="", prompt="", anime=False, source=""):
    """Prépare un sujet Tout-en-un à partir d'un modèle existant (Galerie ou jeu, toujours COPIÉ) : les étapes déjà
    faites sont notées « gardées » ; rend (ident, plan, faites). Les étapes à lancer passent ensuite par une reprise."""
    crit = criteres_de(element)
    plan = choisir(crit)
    ident = f"tout_{horodate()}"
    d = os.path.join(p["resultats"], "tout_en_un", ident)
    os.makedirs(d, exist_ok=True)
    etapes = {}
    if prompt:
        etapes["prompt"] = {"prompt": prompt, "garde": True}
    if reference and os.path.exists(reference):
        shutil.copy(reference, os.path.join(d, "reference.png"))
        etapes["image"] = {"reference": os.path.join(d, "reference.png"), "garde": True}
    dst = os.path.join(d, "modele_anime.glb" if anime else "modele.glb")
    shutil.copy(glb, dst)
    etapes["3d"] = {"glb": dst, "chaine": "existant (" + (source or os.path.basename(glb)) + ")", "garde": True}
    if anime:
        etapes["squelette"] = {"glb": dst, "squelette": "existant", "garde": True}
        plan["squelette"] = plan.get("squelette") or "existant"
    plan["comparer"] = element.get("comparer") or element.get("actuel_nom", "")
    res = {"ident": ident, "plan": plan, "etapes": etapes, "projet": p["id"], "source": source or element.get("cle", "")}
    ecrire_json(os.path.join(d, "resultat.json"), res)
    return ident, plan, list(etapes)


def glb_final(etapes):
    """Le modèle à montrer d'un sujet : fini pour le jeu, sinon animé, sinon la forme brute."""
    return (etapes.get("finition", {}).get("glb") or etapes.get("squelette", {}).get("glb")
            or etapes.get("3d", {}).get("glb"))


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
        # « refaire la suite » (par défaut) : aussi les briques qui dépendent de celle-ci ; sinon, la brique seule.
        suite = {"prompt": ["image", "3d", "parties", "squelette", "finition", "icone"],
                 "image": ["3d", "parties", "squelette", "finition", "icone"],
                 "3d": ["parties", "squelette", "finition"], "parties": ["finition"], "squelette": ["finition"]}
        voulues = set(q.get("etapes") or [])
        if q.get("suite", True):
            for e in list(voulues):
                voulues |= set(suite.get(e, []))
        if "parties" in voulues and not ("parties" in res.get("etapes", {}) or "parties" in (q.get("etapes") or [])):
            voulues.discard("parties")  # les parties ne se font que si on les a demandées une fois
        etapes = [e for e in ETAPES if e in voulues and (e != "squelette" or plan.get("squelette"))]
        ident = reprise
    else:
        plan = q["plan"]
        etapes = [e for e in plan["etapes"] if e in ETAPES]
        ident = file.etape(t, "ident", lambda: q.get("ident") or f"tout_{horodate()}")
        d = os.path.join(p["resultats"], "tout_en_un", ident)
        os.makedirs(d, exist_ok=True)
        # Reprise après un arrêt de l'Atelier : les étapes déjà faites sont dans resultat.json, on les garde.
        res = (lire_json(os.path.join(d, "resultat.json"), None) if t.get("reprises") else None) or \
            {"ident": ident, "plan": plan, "etapes": {}, "projet": p["id"]}
    res.setdefault("etapes", {})
    n = len(etapes)
    fichier = os.path.join(d, "resultat.json")
    ref = os.path.join(d, "reference.png")

    def ecrire(changer):
        """Change resultat.json en le relisant juste avant (la page peut y écrire pendant le travail : nom de la
        carte, version remise) ; `res` suit le fichier."""
        nouveau = modifier_json(fichier, res, changer)
        if nouveau is not res:
            res.clear()
            res.update(nouveau)
        res.setdefault("etapes", {})

    def fait(e, quoi):
        ecrire(lambda r: r.setdefault("etapes", {}).__setitem__(e, quoi))

    def archiver(e):
        """Avant de refaire une brique : sa version actuelle (fichiers compris) part dans versions\\<brique>_<n>\\."""
        def ranger(r):
            ancien = r.get("etapes", {}).get(e)
            if not ancien:
                return
            vs = r.setdefault("versions", {}).setdefault(e, [])
            dv = os.path.join(d, "versions", f"{e}_{len(vs) + 1}")
            os.makedirs(dv, exist_ok=True)

            def copier(x):
                if isinstance(x, str) and os.path.isfile(x) and dans(x, d):
                    dst = os.path.join(dv, os.path.basename(x))
                    shutil.copy(x, dst)
                    return dst
                if isinstance(x, dict):
                    return {k: copier(v) for k, v in x.items()}
                if isinstance(x, list):
                    return [copier(v) for v in x]
                return x
            vs.append(dict(copier(ancien), date=horodate()))
        ecrire(ranger)

    # Une seule graine pour tout le sujet (image, sons, icône) : celle de la demande, sinon celle du plan, sinon 7.
    graine = plan["graine"] = int(q.get("graine", plan.get("graine", 7)))
    ecrire(lambda r: r.update(plan=plan))  # le plan (retouché ou nouveau) est noté avant de commencer

    def executer(e):
        if e == "prompt":
            fait(e, {"prompt": plan.get("prompt") or prompt_de(plan, p)})
        elif e == "image":
            pr = res["etapes"].get("prompt", {}).get("prompt") or prompt_de(plan, p)
            modele = registre.verifier("image", plan.get("modele_image"))
            img = travail_image.generer(modele, pr, projets.prompts(p).get("negatif_3d", ""), 1024, 1024, graine)
            img.save(ref)
            fait(e, {"reference": ref, "modele": modele, "graine": graine})
        elif e == "3d":
            if not os.path.exists(ref):
                raise RuntimeError("pas d'image de référence : lance d'abord la brique « Image de référence »")
            modele = registre.verifier("modele3d", plan.get("modele_3d"))
            glb, nom = modele3d.forme(registre.entree(modele)["moteur"], ref, d)
            fait(e, {"glb": glb, "chaine": nom, "modele": modele})
        elif e == "parties":
            fait(e, modele3d.decouper(res["etapes"]["3d"]["glb"], d, plan, ref))
        elif e == "squelette":
            if plan.get("squelette") == "existant":
                fait(e, dict(res["etapes"].get("squelette", {}),
                             note="squelette d'origine gardé : choisis un squelette pour le refaire"))
            elif not plan.get("squelette"):
                fait(e, {"saute": plan.get("raison_squelette", "pas de squelette")})
            else:
                rig = os.path.join(d, "modele_anime.glb")
                modele3d.riguer(res["etapes"]["3d"]["glb"], plan["squelette"], rig,
                                registre.entree(plan.get("modele_squelette") or "quaternius")["moteur"])
                fait(e, {"glb": rig, "squelette": plan["squelette"]})
        elif e == "finition":
            src = res["etapes"].get("squelette", {}).get("glb") or res["etapes"]["3d"]["glb"]
            cat = "decor" if plan.get("categorie") == "decor" else ("boss" if plan["criteres"].get("taille") == "gigantesque"
                                                                    else "creature")
            glb_jeu, rapport = modele3d.finir(src, cat, plan["criteres"].get("etage", ""))
            fait(e, {"glb": glb_jeu, "hd": src, "rapport": rapport.get("apres", {}),
                     "avant": rapport.get("avant", {}).get("triangles")})
        elif e == "sons":
            seuls = set(q.get("sons_seuls") or [])  # refaire un seul son : les autres sont gardés
            anciens = {s["nom"]: s for s in res["etapes"].get("sons", {}).get("sons", [])}
            sons = []
            for rang, s in enumerate(plan.get("sons", [])):
                if seuls and s["nom"] not in seuls and s["nom"] in anciens:
                    sons.append(anciens[s["nom"]])
                    continue
                tt = {"params": {"description": s["prompt"], "prompt_brut": s["prompt"], "duree": s.get("duree", 2),
                                 "graine": graine + rang},
                      "modele": registre.verifier("bruitage", plan.get("modele_son"))}
                r, _ = audio.faire_bruitage(tt, p)
                dst = os.path.join(d, f"son_{s['nom']}.wav")
                shutil.copy(r["son"], dst)
                sons.append({"nom": s["nom"], "fichier": dst, "prompt": s["prompt"], "graine": graine + rang})
            fait(e, {"sons": sons})
        elif e == "icone":
            c = plan["criteres"]
            pr = plan.get("prompt_icone") or (
                f"game inventory icon of {c['description']}, {ELEMENTS_EN.get(c.get('element', ''), '')}, "
                + (projets.prompts(p).get("icone") or "single subject centered, plain flat background, no text"))
            img = travail_image.generer(registre.verifier("image", plan.get("modele_icone")), pr, "", 1024, 1024, graine)
            img.save(os.path.join(d, "icone_grande.png"))
            img.resize((256, 256)).save(os.path.join(d, "icone.png"))
            fait(e, {"icone": os.path.join(d, "icone.png"), "prompt": pr, "graine": graine})
        elif e == "carte":
            fait(e, _carte(plan, ident))
        return True

    for k, e in enumerate(etapes):
        file.progresser(t, f"{k + 1}/{n} · {NOMS_ETAPES.get(e, e)}", k / max(n, 1))
        if reprise:
            file.etape(t, "archive:" + e, lambda e=e: archiver(e) or True)
        file.etape(t, "brique:" + e, lambda e=e: executer(e))
    # Sujet de la Galerie : le .glb final (animé s'il y a un squelette) au catalogue 3D du projet.
    file.progresser(t, "miniatures et Galerie", 0.97)
    glb = glb_final(res["etapes"])
    if glb and os.path.exists(glb):
        mini = modele3d.miniature(glb, os.path.join(d, "vues"))
        c = plan["criteres"]
        modele3d.au_catalogue(p, ident, glb, {"categorie": plan.get("categorie"), "hauteur": plan.get("hauteur", 1.0),
                                              "description": c["description"], "comparer": plan.get("comparer", ""),
                                              "prompt_brut": res["etapes"].get("prompt", {}).get("prompt", ""),
                                              "squelette": plan.get("squelette", ""), "graine": graine},
                              res["etapes"].get("3d", {}).get("chaine", "") + " (Tout-en-un)",
                              plan.get("modele_3d"), bool(plan.get("squelette")), ref, tout_en_un=fichier)
        ecrire(lambda r: r.update(miniature=mini))
    ecrire(lambda r: r.update(fini=True))
    # Un sujet déjà validé dont on refait des briques n'est plus celui que jonathan a validé : il repasse « à juger »
    # (son historique garde l'ancien avis). Une seule fois par demande, même après une reprise.
    cle = "3d:" + ident
    if reprise and etapes and projets.validation(p).get(cle, {}).get("statut") == "validé":
        file.etape(t, "rejuger", lambda: projets.valider(
            p, cle, "à juger", "refait après validation (" + ", ".join(NOMS_ETAPES.get(e, e) for e in etapes)
            + ") : à rejuger", "Atelier") and True)
    return {"dossier": d, "resultat": fichier, "page": f"/tout_en_un/{ident}?projet={p['id']}",
            "cle": "3d:" + ident, "glb": glb, "reference": ref if os.path.exists(ref) else "",
            "sons": [s["fichier"] for s in res["etapes"].get("sons", {}).get("sons", [])],
            "icone": res["etapes"].get("icone", {}).get("icone", "")}, \
        f"{n} étape(s) : " + ", ".join(NOMS_ETAPES.get(e, e) for e in etapes)
