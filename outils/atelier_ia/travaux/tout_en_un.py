"""Travail « tout_en_un » : un sujet complet à partir de quelques critères.

1) choisir(criteres) propose un PLAN (étapes, squelette, sons, prompts) que la page montre et laisse modifier ;
2) faire(t, p) exécute le plan dans la file (une seule demande, plusieurs étapes, avancement visible) :
   prompt -> image de référence -> 3D (meilleure chaîne du registre) -> squelette et animations -> sons
   -> icône -> carte (nom et description proposés) ;
3) le résultat est UN sujet de la Galerie (catalogue 3D du projet, clé 3d:<ident>) avec sa page /tout_en_un/<ident>.
« Refaire seulement cette étape » = une nouvelle demande tout_en_un avec params {reprendre: <ident>, etapes: [...]}."""
import os
import re
import shutil
import time

from noyau import file, projets, registre, vision
from noyau.config import C
from noyau.outils import dans, horodate, lire_json
from noyau.stockage import ecrire_json, modifier_json
from . import audio, boucle, image as travail_image, modele3d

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
FEMININ = ("forgeronne", "naine", "guerrière", "reine", "prêtresse", "fille", "femme", "sorcière", "chasseuse",
           "marchande", "gardienne", "paysanne", "soldate", "archère", "magicienne", "herboriste âgée", "vieille")


def est_feminin(description):
    """Vrai si la description parle d'une femme : son article en tête (« une … ») ou un mot féminin entier.
    Un « une » au milieu de la phrase (« un forgeron avec une hache ») ne compte pas."""
    d = (description or "").lower().strip()
    return d.startswith("une ") or bool(re.search(r"\b(" + "|".join(FEMININ) + r")s?\b", d))
ETAPES = ("prompt", "image", "3d", "parties", "squelette", "finition", "sons", "icone", "carte")
BRIQUES_3D = ("3d", "parties", "squelette", "finition")  # ce qui se bâtit sur l'image de référence
NOMS_ETAPES = {"prompt": "Prompt", "image": "Image de référence", "3d": "Modèle 3D texturé",
               "parties": "Parties (yeux, sabots, bois…)",
               "squelette": "Squelette et animations", "finition": "Finition jeu (polygones, LOD, textures)", "sons": "Sons", "icone": "Icône", "carte": "Carte (nom et texte)"}


def message_fin(etapes, laissees=()):
    """Le message de fin d'un travail : les étapes vraiment faites, puis celles que le contrôle a laissées de côté (vu
    sur le PC le 02/12 : « 5 étape(s) : …, Modèle 3D, Squelette, Finition » pour une image refusée, sans aucune 3D)."""
    faites = [e for e in etapes if e not in laissees]
    non = [e for e in etapes if e in laissees]
    return f"{len(faites)} étape(s) : " + ", ".join(NOMS_ETAPES.get(e, e) for e in faites) + (
        " · pas lancée(s) : " + ", ".join(NOMS_ETAPES.get(e, e) for e in non) if non else "")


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
        femme = est_feminin(description)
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
    # La fiche du sujet (visage, cheveux, tenue…), les détails des parties et l'alignement suivent le plan : sans
    # eux, un Tout-en-un perdait tout ce que la demande précisait en dehors de la description.
    plus = {k: str(criteres[k]).strip() for k in FICHE_CLES + ("details", "alignement")
            if str(criteres.get(k) or "").strip()}
    return {"criteres": {"nature": nature, "mouvement": mouvement, "taille": taille, "element": element,
                         "etage": criteres.get("etage", ""), "description": desc, **plus},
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
    """Modèle de prompt selon les critères : humain, objet, décor (ce qui ne bouge pas), puis la pose du mouvement :
    volant, nageur, rampant, ou créature (quadrupède par défaut). Une plante qui bouge est une créature : elle prend
    la pose de son mouvement, pas celle d'un décor."""
    if c.get("nature") == "humain":
        return "humain"
    if c.get("nature") in ("objet",):
        # « Objet ou décor » : une stèle, un soufflet de forge ou un mur est un élément de décor (« stylized JRPG 3D
        # game prop »), pas un petit objet d'inventaire ; la description le dit (voir MOTS_CATEGORIE).
        # Un grand objet aussi (un « grand » coffre de la forge n'est pas un objet d'inventaire).
        return "decor" if (deviner_categorie(c.get("description")) == "decor"
                           or c.get("taille") in ("grand", "gigantesque")) else "objet"
    if c.get("mouvement") == "immobile" or (c.get("nature") == "plante" and not c.get("mouvement")):
        return "decor"
    if c.get("mouvement") in ("volant", "nageur", "rampant"):
        return c["mouvement"]
    # Amphibien (jonathan, 02/12 : une rainette recevait « queue, fourrure, griffes ou sabots » du modèle des animaux).
    if c.get("nature") in ("animal", "", None):
        description = (c.get("description") or "").lower()
        # Amphibien à longue queue (salamandre, triton, axolotl) : corps et queue étirés, donc la pose « rampant »
        # (peau nue aussi, sans fourrure), jamais la pose de la grenouille (règle des poses, 03/12).
        if re.search(AMPHIBIENS_A_QUEUE, description):
            return "rampant"
        if re.search(AMPHIBIENS, description):
            return "amphibien"
    return "creature"


AMPHIBIENS = r"\b(grenouilles?|rainettes?|crapauds?|frogs?|toads?)\b"
AMPHIBIENS_A_QUEUE = r"\b(salamandres?|tritons?|axolotls?|salamanders?|newts?)\b"


# Mots qui disent ce qu'est le sujet d'une « Image seule » ou d'un « Modèle 3D seul » quand personne n'a choisi de
# catégorie (essai du PC du 04/12 : « une auberge de pierre » recevait la pose d'un quadrupède). Sans accents.
MOTS_CATEGORIE = (
    ("portrait", r"portraits?|bustes?"),
    ("concept", r"villages?|villes?|paysages?|forets?|cavernes?|grottes?|salles?|panoramas?|interieurs?|scenes?|"
                r"rues?|vallees?|landscapes?|sceneries|scenery|towns?|caves?"),
    ("decor", r"auberges?|maisons?|tours?|murs?|ponts?|portes?|portails?|batiments?|temples?|ruines?|forges?|moulins?|"
              r"puits|fontaines?|statues?|steles?|arbres?|rochers?|cabanes?|tentes?|escaliers?|colonnes?|piliers?|"
              r"palissades?|autels?|soufflets?|huttes?|granges?|chateaux?|echoppes?|etals?|feux? de camp|barrieres?|clotures?|"
              r"houses?|inns?|towers?|walls?|bridges?|gates?|buildings?|trees?|rocks?|pillars?"),
    ("objet", r"epees?|armes?|boucliers?|coffres?|potions?|cles?|clefs?|lanternes?|tonneaux?|caisses?|livres?|anneaux?|"
              r"casques?|haches?|arcs?|batons?|sacs?|gemmes?|cristaux|cristal|outils?|marteaux?|enclumes?|"
              r"torches?|bougies?|meubles?|tables?|chaises?|lits?|dagues?|lances?|armures?|bottes?|amulettes?|"
              r"swords?|shields?|chests?|barrels?|crates?|keys?|lanterns?|books?|rings?|helmets?|axes?"),
    ("humain", r"hommes?|femmes?|guerriers?|guerrieres?|mages?|gardes?|soldats?|marchands?|marchandes?|heros|heroines?|"
               r"filles?|garcons?|villageois|villageoises?|forgerons?|chevaliers?|pretres?|pretresses?|archers?|"
               r"archeres?|voleurs?|voleuses?|sergents?|personnages?|humains?|humaines?|aubergistes?|paysans?|"
               r"paysannes?|man|woman|warriors?|knights?|merchants?|soldiers?"),
    ("volant", r"oiseaux?|aigles?|milans?|chouettes?|hiboux?|corbeaux?|chauves?-souris|herons?|martinets?|faucons?|"
               r"birds?|eagles?|owls?|bats?"),
    ("nageur", r"poissons?|anguilles?|requins?|carpes?|truites?|silures?|brochets?|fish|eels?|sharks?"),
    ("rampant", r"serpents?|limaces?|lezards?|mille-pattes|chenilles?|viperes?|couleuvres?|snakes?|worms?|"
                r"lizards?|" + AMPHIBIENS_A_QUEUE[3:-3]),
    ("amphibien", AMPHIBIENS[3:-3]),
    ("creature", r"loups?|ours|renards?|chiens?|chats?|cerfs?|sangliers?|loutres?|rats?|souris|betes?|monstres?|"
                 r"creatures?|dragons?|lions?|tigres?|chevaux|cheval|vaches?|moutons?|chevres?|lapins?|blaireaux?|"
                 r"belettes?|taupes?|animal|animaux|wolf|wolves|bears?|fox|foxes|dogs?|cats?|beasts?|monsters?"),
)


def deviner_categorie(description):
    """La catégorie de prompt que dit la description, ou "" si aucun mot connu n'y est. Le premier mot reconnu
    l'emporte : « un garde devant une auberge » est un humain, « une auberge gardée par un loup » un décor."""
    import unicodedata
    texte = unicodedata.normalize("NFD", str(description or "").lower())
    texte = "".join(c for c in texte if unicodedata.category(c) != "Mn")
    trouve = ""
    debut = len(texte) + 1
    for categorie, mots in MOTS_CATEGORIE:
        m = re.search(rf"\b(?:{mots})\b", texte)
        if m and m.start() < debut:
            trouve, debut = categorie, m.start()
    return trouve


def prompt_de(plan, p, traduire=False):
    """Prompt de l'image de base d'un Tout-en-un (voir assembler)."""
    return assembler(p, plan["criteres"], traduire=traduire)


# Ce qui n'est pas un animal (SUIVI P-142) : un être de pierre, de métal, d'énergie ou de bois. Le modèle de prompt
# des animaux lui donnait un museau, de la fourrure et des griffes (série du PC du 02/12 : Le Mur en ours-blaireau,
# l'Éboulis vivant en bête à fourrure, la Racine vive en lézard).
NON_ANIMAL = ("elementaire", "plante")
POSES = {"bipede": "pose_bipede", "quadrupede": "pose_quadrupede", "volant": "pose_volant", "nageur": "pose_nageur",
         "rampant": "pose_rampant", "immobile": "pose_objet"}
_NEGATION = re.compile(r"\b(?:sans|without|pas\s+d[e']|aucune?|jamais|no|not)\b", re.IGNORECASE)
_NI = re.compile(r"^\s*(?:ni|nor)\b", re.IGNORECASE)
_RESTE = re.compile(r"(?:\s*\b(?:qui|et|mais|ou|and|but|with)\b)?(?:\s*\b(?:n'\w+|ne\s+\w+))?\s*$", re.IGNORECASE)
_TETE = re.compile(r"^\s*(?:sans|without|pas\s+d[e']|aucune?|jamais|no|not|ni|nor)\b\s*(?:aucune?\s+|any\s+|d[e']\s*)?",
                   re.IGNORECASE)


def sans_negations(description):
    """Une description dite en positif : (texte sans ses négations, ce qu'elles nommaient).
    Un modèle d'images ne comprend pas « sans fourrure » : il lit « fourrure » et en dessine. Avec les modèles
    rapides (Lightning, guidage à 1), le prompt négatif n'arrive pas non plus. Vu sur le PC le 02/12 : « sans aucune
    tache bleue » donnait une loutre à taches bleues, « sans fourrure, sans visage d'animal » un colosse à fourrure
    et à museau. Chaque morceau de phrase est coupé à sa première négation : ce qui suit est retiré, et rendu à part
    pour le prompt négatif des modèles qui en ont un. « pelage brun uni sans aucune tache bleue » devient « pelage
    brun uni » ; « sans queue » disparaît."""
    gardes, retires = [], []
    for morceau in re.split(r"\s*[,;]\s*", description or ""):
        m = _NEGATION.search(morceau) or _NI.search(morceau)
        if not m:
            if morceau.strip():
                gardes.append(morceau.strip())
            continue
        avant = _RESTE.sub("", morceau[:m.start()]).strip()
        if avant and not avant.endswith(":"):
            gardes.append(avant)
        elif avant:  # « Le Mur : sans visage » : le nom du sujet reste
            gardes.append(avant.rstrip(": ").strip())
        nomme = _TETE.sub("", morceau[m.start():]).strip()
        retires += [x for x in (_TETE.sub("", y).strip() for y in re.split(r"\s+(?:ni|ou|et|nor|or|and)\s+", nomme)) if x]
    return ", ".join(gardes), retires


NEGATIF_PAS_ACCROUPI = ("sitting pose", "crouching", "tucked legs")
NEGATIF_AMPHIBIEN = ("jumping", "leaping", "mid-air", "legs hidden under the belly", "flattened on the ground")


# Ce que le négatif commun interdit pour les corps (pose repliée, membres, armes et socles des personnages) : un objet
# ou un décor ne le reçoit pas. « pedestal, base, stand » refusait le socle d'une stèle, « weapon, sword, shield »
# l'objet lui-même quand c'en est un.
NEGATIF_CORPS = ("extra limbs", "extra legs", "extra fingers", "missing limbs", "deformed anatomy",
                 "fur color bleeding into the eyes", "merged eyes", "two tails", "duplicated body parts",
                 "second character", "child", "oversized head", "fused fingers", "weapon", "sword", "shield", "cape",
                 "cloak", "pedestal", "base", "stand", "turned head", "twisted body", "coiled body", "curled up body",
                 "spiral body", "sitting pose", "crouching", "folded wings", "tucked legs", "crossed limbs",
                 "limbs touching the body", "curled tail", "overlapping body parts", "cropped body")
OBJETS = ("objet", "decor")


def genre_du_sujet(c, categorie=None):
    """« objet » (objet ou décor : ni pose ni anatomie), « amphibien », ou "" (les autres corps)."""
    cat = categorie or categorie_prompt(c or {})
    return "objet" if cat in OBJETS else ("amphibien" if cat == "amphibien" else "")


def negatif_de(p, c, cle="negatif_3d", categorie=None):
    """Le prompt négatif d'un sujet : celui du projet, plus ce que sa description disait en négatif. `categorie` :
    celle du prompt, quand elle n'est pas celle des critères (image ou modèle 3D seul)."""
    from noyau.config import C
    negatif = projets.prompts(p).get(cle, "")
    if genre_du_sujet(c, categorie) == "objet":
        negatif = ", ".join(m for m in (x.strip() for x in negatif.split(",")) if m and m not in NEGATIF_CORPS)
    elif genre_du_sujet(c, categorie) == "amphibien":
        # Grenouille, rainette, crapaud (jonathan, 04/12) : la pose demandée est légèrement accroupie, donc le
        # négatif commun ne doit plus l'interdire ; c'est le saut qu'on écarte.
        mots = [m.strip() for m in negatif.split(",")]
        negatif = ", ".join([m for m in mots if m and m not in NEGATIF_PAS_ACCROUPI] + list(NEGATIF_AMPHIBIEN))
    if C.get("prompt_negations") == "garder":
        return negatif
    return ", ".join(x for x in [negatif] + sans_negations((c or {}).get("description", ""))[1] if x)


def _modele_de(pr, c, cat, choisie=False):
    """Le modèle de prompt d'un sujet : celui de sa catégorie, ou celui de sa nature s'il n'est pas un animal et que
    le projet en a un (« elementaire », « plante »). {pose} y devient la pose de son mouvement. Un animal bipède
    garde le modèle « creature », avec la pose debout à la place de celle du quadrupède."""
    blocs = pr.get("blocs") if isinstance(pr.get("blocs"), dict) else {}

    def bloc(nom):
        return projets.resoudre_blocs(blocs.get(nom, ""), blocs)
    # Une catégorie que le projet n'a pas (anciens prompts sans « nageur ») prend le modèle « creature ».
    modele = pr.get(cat) or pr.get("creature", "")
    nature, mouvement = c.get("nature"), c.get("mouvement")
    if not choisie and nature in NON_ANIMAL and cat != "decor" and isinstance(pr.get(nature), str):
        modele = pr[nature]
    elif (not choisie and cat == "creature" and mouvement == "bipede" and bloc("pose_bipede")
          and bloc("pose_quadrupede") and bloc("pose_quadrupede") in modele):
        modele = modele.replace(bloc("pose_quadrupede"), bloc("pose_bipede"))
    return modele.replace("{pose}", bloc(POSES.get(mouvement, "")) or bloc("pose_quadrupede"))


# La FICHE d'un sujet (jonathan, 03/12 : des prompts complets et précis, sur le modèle de celui de Kael) : chaque
# section est un critère à part, que le site, l'API et la ligne de commande acceptent. Dans le prompt, une section
# s'écrit « face: … », « hair: … », « outfit: … » : le modèle d'image garde ainsi chaque détail à sa place.
FICHE = (("age", "age"), ("carrure", "build"), ("visage", "face"), ("cheveux", "hair"), ("tenue", "outfit"),
         ("matieres", "materials"), ("couleurs", "colors"), ("signes", "distinctive features"))
FICHE_CLES = tuple(k for k, _ in FICHE)
FICHE_NOMS = {"age": "Âge", "carrure": "Carrure", "visage": "Visage", "cheveux": "Cheveux", "tenue": "Tenue",
              "matieres": "Matières", "couleurs": "Couleurs", "signes": "Signes distinctifs"}
AGE_ADULTE = 18


def age_de(c):
    """L'âge donné dans la fiche, en années (None s'il n'y en a pas ou s'il n'est pas un nombre : « la trentaine »)."""
    m = re.search(r"\d{1,3}", str((c or {}).get("age") or ""))
    return int(m.group()) if m else None


def fiche_de(c, negations=True):
    """Les sections de la fiche prêtes pour le prompt : ["face: …", "hair: …"]. L'âge n'y est pas : il est dit avec
    le bloc « adulte » (voir assembler). Les négations sont retirées comme dans la description."""
    out = []
    for cle, nom in FICHE:
        v = str((c or {}).get(cle) or "").strip().rstrip(".")
        if not v or cle == "age":
            continue
        if negations:
            v = sans_negations(v)[0]
        if v:
            out.append(f"{nom}: {v}")
    return out


# Ce qu'un humain ne porte pas à la génération (règles de jonathan : arme sur un os, cape à part, jamais de planche).
_ACCESSOIRES = re.compile(r"\b(épées?|epees?|sabres?|lances?|arcs?|haches?|dagues?|boucliers?|capes?|bâtons?|batons?"
                          r"|swords?|spears?|bows?|axes?|daggers?|shields?|capes?|cloaks?|staffs?|weapons?)\b", re.I)
_PLANCHE = re.compile(r"(planche|plusieurs vues|face,? (profil|côté|cote) et dos|turnaround|character sheet"
                      r"|model sheet|multiple views|front,? side and back)", re.I)
# Longueur au-delà de laquelle on prévient (réglage `prompt_mots_max`). Le sujet et la fiche sont écrits en premier :
# si un moteur coupe la fin, il perd du style, pas le personnage. FLUX.1-schnell lit 256 jetons (environ 190 mots) ;
# Qwen-Image lit plus long (sa réécriture officielle conseille moins de 200 mots pour la seule description).
MOTS_MAX = 300


def avis_prompt(c, categorie="", prompt=""):
    """Ce qu'il faut savoir d'un prompt AVANT de le lancer (rien n'est bloqué) : fiche incomplète pour un humain,
    arme ou cape dans la description, planche à plusieurs vues, âge d'enfant, prompt trop long. Rend une liste de
    {niveau: "grave" | "conseil", texte}."""
    c = c or {}
    avis = []
    humain = c.get("nature") == "humain" or categorie == "humain"
    texte = " ".join(str(c.get(k) or "") for k in ("description", "details") + FICHE_CLES)
    positif = " ".join(sans_negations(str(c.get(k) or ""))[0] for k in ("description", "details") + FICHE_CLES)
    if _PLANCHE.search(texte):
        avis.append({"niveau": "grave", "texte": "planche à plusieurs vues demandée : une image = UN seul personnage, "
                                                 "vu une seule fois (la 3D prendrait chaque vue pour un corps)"})
    if humain:
        manque = [FICHE_NOMS[k] for k in ("visage", "cheveux", "tenue") if not str(c.get(k) or "").strip()]
        if manque:
            avis.append({"niveau": "conseil", "texte": "fiche incomplète : " + ", ".join(manque).lower()
                         + " (sans eux, le modèle d'image invente)"})
        m = _ACCESSOIRES.search(positif)
        if m:
            avis.append({"niveau": "grave", "texte": f"« {m.group(0)} » : un humain se génère sans arme, sans cape "
                                                     "et sans bouclier (ils sont faits à part et accrochés en jeu)"})
        age = age_de(c)
        if age is not None and age < AGE_ADULTE:
            avis.append({"niveau": "conseil", "texte": f"âge de {age} ans : les héros ont 20 à 30 ans et doivent "
                                                       "paraître adultes"})
    from noyau.config import C
    mots, maxi = len((prompt or "").split()), int(C.get("prompt_mots_max") or MOTS_MAX)
    if mots > maxi:
        avis.append({"niveau": "conseil", "texte": f"prompt de {mots} mots : au-delà de {maxi}, la fin est mal "
                                                   "lue (raccourcir la description ou la fiche)"})
    return avis


def assembler(p, c, categorie=None, traduire=False):
    """LE prompt assemblé (site, API, CLI, Claude) : description (+ précision anglaise), détails des parties, taille,
    élément, alignement, puis le modèle de la catégorie (pose, détails, style, fond et lumière, tous en blocs).
    Ordre conseillé par les guides des modèles : le sujet d'abord, le style ensuite. La description part sans ses
    négations (voir sans_negations ; réglage `prompt_negations: "garder"` pour la laisser telle quelle)."""
    from noyau.config import C
    pr = projets.prompts(p)
    desc = c["description"].strip()
    if C.get("prompt_negations") != "garder":
        desc = sans_negations(desc)[0] or desc
    indices = []
    if c.get("nature") == "humain" and est_feminin(desc):
        indices.append("female character, a woman")  # Qwen comprend mal le féminin en français
    taille = {"petit": "small", "moyen": "", "grand": "large", "gigantesque": "huge towering"}.get(c.get("taille"), "")
    # Les effets d'élément d'un être de pierre ou de bois ne parlent ni de fourrure ni de plumes.
    matiere = pr.get("elements_matiere") if c.get("nature") in NON_ANIMAL + ("objet",) else None
    if c.get("nature") == "humain":  # un humain porte son élément sur sa tenue, jamais en fourrure ni en marques
        matiere = pr.get("elements_humain") or matiere
    el = ((matiere if isinstance(matiere, dict) else {}).get(c.get("element", ""))
          or (pr.get("elements") or {}).get(c.get("element", ""))
          or ((ELEMENTS_EN.get(c.get("element", "")) or "") and
              ELEMENTS_EN[c["element"]] + (" colored accents on the outfit only" if c.get("nature") == "humain"
                                          else " elemental markings on the body only")))
    ali = (pr.get("alignements") or {}).get(c.get("alignement", ""), "")
    parties = (c.get("details") or "").strip()  # détails des parties : « yeux ambre, museau noir, … »
    # Réglage « prompts » (P-108) : le sujet en anglais. `traduire` = on lance vraiment (appel permis) ; sinon aperçu :
    # seule une traduction déjà faite est reprise. Réglage éteint (défaut) : la description telle quelle.
    sujet = vision.sujet_anglais(desc, categorie or categorie_prompt(c), appeler=traduire)
    fiche = fiche_de(c, C.get("prompt_negations") != "garder")
    corps = ", ".join(x for x in [sujet] + indices + fiche + [parties, taille, el, ali] if x)
    modele = _modele_de(pr, c, categorie or categorie_prompt(c), choisie=bool(categorie))
    if "{base}" in modele:  # « eveil » : la forme éveillée garde la pose du mouvement du sujet
        modele = modele.replace("{base}", _modele_de(pr, c, categorie_prompt(c)))
    # L'âge de la fiche remplace le bloc « adulte » du modèle (« adult in their twenties ») : « 24-year-old adult ».
    # Un âge d'enfant retire le bloc (un enfant du hameau ne doit pas recevoir un corps d'adulte).
    age, adulte = age_de(c), (pr.get("blocs") or {}).get("adulte", "") if isinstance(pr.get("blocs"), dict) else ""
    if age is not None and (c.get("nature") == "humain" or categorie == "humain"):
        dit = f"{age}-year-old adult" if age >= AGE_ADULTE else f"{age} years old"
        if adulte and adulte in modele:
            suite = adulte.split(",", 1)[1].strip() if "," in adulte and age >= AGE_ADULTE else ""
            modele = modele.replace(adulte, ", ".join(x for x in (dit, suite) if x))
        else:
            corps += ", " + dit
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
    if glb and os.path.exists(glb):  # sans modèle 3D (image seule, ou rien) : la 3D se fera dans la reprise
        dst = os.path.join(d, "modele_anime.glb" if anime else "modele.glb")
        shutil.copy(glb, dst)
        etapes["3d"] = {"glb": dst, "chaine": "existant (" + (source or os.path.basename(glb)) + ")", "garde": True}
    else:
        anime = False
    if anime:
        etapes["squelette"] = {"glb": dst, "squelette": "existant", "garde": True}
        plan["squelette"] = plan.get("squelette") or "existant"
    plan["comparer"] = element.get("comparer") or element.get("actuel_nom", "")
    res = {"ident": ident, "plan": plan, "etapes": etapes, "projet": p["id"], "source": source or element.get("cle", "")}
    ecrire_json(os.path.join(d, "resultat.json"), res)
    return ident, plan, list(etapes)


def glb_final(etapes):
    """Le modèle à montrer d'un sujet : fini pour le jeu, sinon animé, sinon découpé en parties, sinon la forme."""
    for e in ("finition", "squelette", "parties", "3d"):
        brique = etapes.get(e) or {}
        if brique.get("glb") and not brique.get("perime"):
            return brique["glb"]
    return etapes.get("3d", {}).get("glb")


def forme_a_jour(etapes):
    """(modèle, brique) sur lequel poser le squelette ou faire la finition d'un modèle sans squelette : le modèle
    découpé en parties s'il est à jour (les parties ne sont pas perdues en route), sinon la forme 3D."""
    parties = etapes.get("parties") or {}
    if parties.get("glb") and not parties.get("perime") and os.path.exists(parties["glb"]):
        return parties["glb"], "parties"
    return etapes["3d"]["glb"], "3d"


def est_anime(etapes):
    """Vrai si le modèle final porte un squelette à jour (une finition à jour est bâtie dessus)."""
    sq = etapes.get("squelette") or {}
    return bool(sq.get("glb")) and not sq.get("perime")


# Ce qui dépend de quoi : refaire une brique rend « périmées » celles bâties dessus (nouvelle image -> nouvelle 3D
# -> nouveau squelette -> nouvelle finition).
SUITE = {"prompt": ["image", "3d", "parties", "squelette", "finition", "icone"],
         "image": ["3d", "parties", "squelette", "finition", "icone"],
         "3d": ["parties", "squelette", "finition"], "parties": ["squelette", "finition"], "squelette": ["finition"]}


def etapes_de_reprise(res, plan, q, modif):
    """Les briques qu'une reprise (« Refaire cette étape ») va refaire, dans l'ordre, et si le squelette est retiré.
    `plan` (celui du sujet, déjà mis à jour par `modif`) est modifié comme la reprise le veut. Sert au travail et à
    l'API, qui annonce ces briques dans sa réponse avant de lancer quoi que ce soit (P-131).

    « Avec la suite » ajoute les briques qui dépendent de celles demandées, mais seulement parmi celles que le sujet a
    (faites, ou prévues par son plan) ; si la demande donne elle-même les étapes du plan (`plan_modifie.etapes`),
    seulement parmi celles-là (V37 sur le PC : la finition était refaite alors que le plan demandé ne l'avait pas)."""
    suite = SUITE
    voulues = set(q.get("etapes") or [])
    if "prompt" in voulues and (modif.get("prompt") or "").strip():
        voulues.add("image")  # un prompt récrit sert à refaire l'image : « l'image seule » = prompt + image
    # Les briques d'avant qui MANQUENT sont ajoutées (jonathan, 02/12 : « il faut surtout permettre de travailler le
    # sujet même si on n'a fait que l'image et le modèle 3D, ou même juste l'image »). Un sujet du premier jet (image
    # + 3D) lance sa finition seule ; un sujet qui n'a que l'image lance sa 3D d'abord. Rien de ce qui existe n'est
    # refait : une image ou une 3D déjà là est reprise telle quelle. Une 3D ajoutée ainsi (absente ou rangée aux
    # archives) entraîne sa suite comme si on l'avait demandée : ses parties, son squelette et sa finition sont refaits.
    faites = res.get("etapes", {})
    a_3d = bool((faites.get("3d") or {}).get("glb")) and not (faites.get("3d") or {}).get("archivee")
    a_image = bool((faites.get("image") or {}).get("reference"))
    # Sauf sur une image refusée : elle ne part jamais seule en 3D (la reprise est refusée avec la raison, voir faire ;
    # « Lancer la 3D quand même » nomme la brique « 3d »).
    image_refusee = bool((faites.get("image") or {}).get("refusee"))
    if voulues & {"parties", "squelette", "finition"} and not a_3d and not image_refusee:
        voulues.add("3d")
    if q.get("suite", True):
        permises = set(modif["etapes"]) if isinstance(modif.get("etapes"), list) else \
            set(res.get("etapes", {})) | set(plan.get("etapes") or [])
        for e in list(voulues):
            voulues |= set(suite.get(e, [])) & permises
    if "3d" in voulues and not a_image:
        voulues |= {"prompt", "image"}
    forme_refaite = "3d" in voulues and not q.get("dos_seul")  # « Repeindre le dos » garde la forme
    if forme_refaite and "retourner" not in modif:
        plan.pop("retourner", None)  # le demi-tour valait pour l'ancienne forme
    if forme_refaite and plan.get("squelette") == "existant":
        # Le squelette d'origine était posé sur l'ancienne forme : il ne va pas sur la nouvelle.
        plan["squelette"] = ""
        plan["raison_squelette"] = ("squelette d'origine retiré : la forme 3D a été refaite ; choisis un squelette "
                                    "pour l'animer")
        voulues.add("squelette")
    if "parties" in voulues and not ("parties" in res.get("etapes", {}) or "parties" in (q.get("etapes") or [])):
        voulues.discard("parties")  # les parties ne se font que si on les a demandées une fois
    retirer_squelette = "squelette" in voulues and not plan.get("squelette")
    etapes = [e for e in ETAPES if e in voulues and (e != "squelette" or plan.get("squelette"))]
    if retirer_squelette and "squelette" in res.get("etapes", {}) and "finition" in res.get("etapes", {}) \
            and "finition" not in etapes:
        etapes = [e for e in ETAPES if e in etapes or e == "finition"]  # la finition repart du modèle sans os
    return etapes, retirer_squelette


def etat_etapes(p, ident):
    """Où en est un sujet, brique par brique (mode « étape par étape » du Studio, jonathan 04/12) : pour chaque
    étape son état (« faite », « à faire », « à refaire », « facultative », « impossible »), la raison, sa durée
    estimée ; `suivante` est la prochaine à lancer, avec la commande et la demande d'API qui la lancent."""
    from web import galerie
    d = os.path.join(p["resultats"], "tout_en_un", ident)
    res = lire_json(os.path.join(d, "resultat.json"), None)
    if not isinstance(res, dict):
        raise ValueError(f"sujet Tout-en-un introuvable dans le projet {p['id']} : {ident}")
    plan, faites = res.get("plan") or {}, res.get("etapes") or {}
    out = []
    for e in ETAPES:
        b = faites.get(e)
        b = b if isinstance(b, dict) else ({} if not b else {"fait": True})
        etat, raison = "à faire", ""
        if b.get("saute"):
            etat, raison = "impossible", str(b["saute"])
        elif b.get("perime"):
            etat, raison = "à refaire", str(b["perime"])
        elif e == "3d" and b and (b.get("archivee") or not b.get("glb")):
            etat, raison = "à faire", "modèle rangé ou pas encore fait"
        elif b:
            etat = "faite"
            if e == "image" and b.get("refusee"):
                raison = "image refusée par le contrôle : " + str(b["refusee"])
        elif e == "squelette" and not plan.get("squelette"):
            etat, raison = "impossible", str(plan.get("raison_squelette") or "pas de squelette pour ce sujet")
        elif e == "parties":
            etat, raison = "facultative", "découpe en parties : seulement si tu la demandes"
        out.append({"etape": e, "nom": NOMS_ETAPES[e], "etat": etat, "raison": raison,
                    **({"genre": MOTEURS_DU_PLAN[e][1],
                        "moteur": plan.get(MOTEURS_DU_PLAN[e][0]) or registre.recommande(MOTEURS_DU_PLAN[e][1])}
                       if e in MOTEURS_DU_PLAN else {}),
                    "duree_s": max(1, estimer([e], len(plan.get("sons") or []) or 1) - 90)})
    suivante = next((x["etape"] for x in out if x["etat"] in ("à faire", "à refaire")), None)
    reste = [x["etape"] for x in out if x["etat"] in ("à faire", "à refaire")]
    ref = os.path.join(d, "reference.png")
    glb = glb_final(faites) if faites else ""
    r = {"sujet": ident, "projet": p["id"], "titre": (plan.get("criteres") or {}).get("description", ident),
         "etapes": out, "suivante": suivante, "reste": reste, "cle": "3d:" + ident,
         "image": galerie.url(ref) if os.path.exists(ref) else "",
         "glb": galerie.url(glb) if glb and os.path.exists(glb) else "",
         "page": f"/tout_en_un/{ident}?projet={p['id']}", "essais_image": essais_image(d, faites.get("image")),
         "taille": (plan.get("criteres") or {}).get("taille", "moyen"), "hauteur": plan.get("hauteur", 1.0),
         "squelette": plan.get("squelette") or ""}
    if suivante:
        r["demande"] = {"type": "tout_en_un", "projet": p["id"], "reprendre": ident, "etapes": [suivante],
                        "suite": False}
        r["commande"] = (f"python atelier.py demande tout-en-un --reprendre {ident} --etapes {suivante} "
                         f"--projet {p['id']}")
    return r


def essais_image(d, brique):
    """Tous les essais d'image de référence d'un sujet, gardés ou refusés par le contrôle (jonathan, 04/12 : « il
    faudrait que je puisse voir les images échouées au contrôle : si elle était bonne, je reprends celle-là ») :
    [{essai, image, ok, note, defauts, gardee}]. Un essai dont le fichier est là mais pas encore jugé (la boucle
    tourne) est donné aussi, avec `en_cours`."""
    from web import galerie
    brique = brique if isinstance(brique, dict) else {}
    connus = {int(e.get("essai") or 0): e for e in brique.get("essais") or [] if isinstance(e, dict)}
    out = []
    dossier = os.path.join(d, "essais_image")
    numeros = sorted({n for n in connus if n} | {int(m.group(1)) for f in (os.listdir(dossier) if os.path.isdir(dossier) else [])
                                                 for m in [re.fullmatch(r"essai_(\d+)\.png", f)] if m})
    for n in numeros:
        fichier = os.path.join(dossier, f"essai_{n}.png")
        if not os.path.isfile(fichier):
            continue
        e = connus.get(n)
        graves = [x for x in (e or {}).get("defauts") or [] if x not in ((e or {}).get("mineurs") or ())]
        out.append({"essai": n, "image": galerie.url(fichier) + f"?v={int(os.path.getmtime(fichier))}",
                    **({"ok": bool(e.get("ok")), "note": e.get("note"), "defauts": list(e.get("defauts") or []),
                        "raison": "" if e.get("ok") else (" ; ".join(graves or e.get("defauts") or [])
                                                          or (f"note {e.get('note')}/10" if e.get("note") is not None
                                                              else "refusé par le contrôle")),
                        "gardee": brique.get("garde") == n,
                        # « Affiner en qualité max » : proposé sur un essai jugé, pas sur un essai déjà affiné.
                        "affine": e.get("modele") == AFFINAGE_IMAGE, "affine_depuis": e.get("affine_depuis")}
                     if e else {"en_cours": True, "gardee": False})})
    return out


def choisir_image(p, ident, essai, auteur="jonathan"):
    """jonathan reprend un essai d'image, même refusé par le contrôle : il devient l'image de référence du sujet.
    Le refus du contrôle est gardé pour mémoire (`refus_du_controle`) mais ne bloque plus la 3D ; ce qui était bâti
    sur l'ancienne image est marqué « à refaire ». Rien n'est lancé. Rend l'état des étapes du sujet."""
    d = os.path.join(p["resultats"], "tout_en_un", ident)
    fichier = os.path.join(d, "resultat.json")
    if not isinstance(lire_json(fichier, None), dict):
        raise ValueError(f"sujet Tout-en-un introuvable dans le projet {p['id']} : {ident}")
    try:
        essai = int(essai)
    except (TypeError, ValueError):
        raise ValueError("il faut le numéro de l'essai (essai), tel que le donne GET /api/tout_en_un/etapes")
    source = os.path.join(d, "essais_image", f"essai_{essai}.png")
    if not os.path.isfile(source):
        raise ValueError(f"l'essai d'image n° {essai} n'existe pas pour ce sujet")

    def maj(r):
        etapes = r.setdefault("etapes", {})
        b = etapes.get("image") if isinstance(etapes.get("image"), dict) else {}
        fiche = next((e for e in b.get("essais") or [] if isinstance(e, dict) and e.get("essai") == essai), None)
        if fiche is None:
            raise ValueError(f"l'essai n° {essai} n'est pas encore jugé : attends la fin de l'étape en cours")
        meme = b.get("garde") == essai
        if b.get("refusee"):
            b["refus_du_controle"] = b.pop("refusee")
        b.update(garde=essai, graine=fiche.get("graine", b.get("graine")), reference=os.path.join(d, "reference.png"),
                 choisie={"par": auteur, "essai": essai, "date": time.strftime("%Y-%m-%d %H:%M"),
                          "acceptee_par_le_controle": bool(fiche.get("ok"))})
        etapes["image"] = b
        if not meme:
            marquer_perimes(r, ["image"])
        r.pop("attente", None)  # la 3D n'attend plus l'avis de jonathan : il vient de le donner
        return r
    modifier_json(fichier, {}, maj)
    shutil.copy(source, os.path.join(d, "reference.png"))
    return etat_etapes(p, ident)


def essai_a_affiner(p, ident, essai):
    """(dossier du sujet, fiche de l'essai) d'un essai d'image qu'on veut affiner ; refuse ce qui ne peut pas l'être
    (sujet ou essai inconnu, essai pas encore jugé, essai déjà fait avec le moteur lent)."""
    d = os.path.join(p["resultats"], "tout_en_un", str(ident))
    res = lire_json(os.path.join(d, "resultat.json"), None)
    if not isinstance(res, dict):
        raise ValueError(f"sujet Tout-en-un introuvable dans le projet {p['id']} : {ident}")
    try:
        essai = int(essai)
    except (TypeError, ValueError):
        raise ValueError("il faut le numéro de l'essai (essai), tel que le donne GET /api/tout_en_un/etapes")
    if not os.path.isfile(os.path.join(d, "essais_image", f"essai_{essai}.png")):
        raise ValueError(f"l'essai d'image n° {essai} n'existe pas pour ce sujet")
    b = (res.get("etapes") or {}).get("image")
    fiche = next((x for x in (b.get("essais") or []) if isinstance(x, dict) and x.get("essai") == essai), None) \
        if isinstance(b, dict) else None
    if fiche is None:
        raise ValueError(f"l'essai n° {essai} n'est pas encore jugé : attends la fin de l'étape en cours")
    if fiche.get("modele") == AFFINAGE_IMAGE:
        raise ValueError(f"l'essai n° {essai} est déjà fait avec le moteur le plus fin : rien à affiner")
    return d, res, fiche


def affiner_image(t, p, q):
    """« Affiner en qualité max » (décision du 04/12) : refait un essai d'image avec le moteur lent (AFFINAGE_IMAGE,
    30 étapes), même prompt et même graine. Le résultat est un essai de plus, jugé par le contrôle comme les autres
    (critères inchangés) ; l'image du sujet ne change pas : jonathan le garde ou non (« Utiliser cette image »)."""
    ident = q["reprendre"]
    d, res, fiche = essai_a_affiner(p, ident, q["affiner"])
    modele = registre.verifier("image", AFFINAGE_IMAGE)
    plan = res.get("plan") or {}
    n = int(fiche["essai"])
    pr = (res.get("etapes", {}).get("prompt") or {}).get("prompt") or prompt_de(plan, p)
    texte, neg = (fiche["prompt"], fiche.get("negatif", "")) if fiche.get("prompt") else \
        texte_essai(plan, p, pr, n, fiche.get("consignes") or [], negatif_de(p, plan.get("criteres") or {}))
    graine = int(fiche.get("graine") if fiche.get("graine") is not None else graine_essai(int(plan.get("graine", 7)), n))
    fichier_res = os.path.join(d, "resultat.json")

    def fabriquer():
        dossier = os.path.join(d, "essais_image")
        pris = [int(m.group(1)) for f in os.listdir(dossier) for m in [re.fullmatch(r"essai_(\d+)\.png", f)] if m]
        nouveau = max(pris + [x.get("essai") or 0 for x in res["etapes"]["image"].get("essais") or []]) + 1
        file.progresser(t, f"1/1 · Affiner l'essai {n} en qualité max", 0.1)
        img = travail_image.generer(modele, texte, neg, 1024, 1024, graine)
        sortie = os.path.join(dossier, f"essai_{nouveau}.png")
        img.save(sortie)
        file.progresser(t, f"1/1 · Affiner l'essai {n} : contrôle de l'image", 0.8)
        juge = dict(boucle.juger_image(p, f"3d:{ident}#image", sortie, (plan.get("criteres") or {}).get("description", ""),
                                       nouveau, t["id"], genre_du_sujet(plan.get("criteres"))),
                    essai=nouveau, graine=graine, fichier=sortie, consignes=list(fiche.get("consignes") or []),
                    prompt=texte, negatif=neg, modele=modele, affine_depuis=n)

        def noter(r):
            b = r.setdefault("etapes", {}).setdefault("image", {})
            b["essais"] = [x for x in b.get("essais") or [] if x.get("essai") != nouveau] + [juge]
            return r
        modifier_json(fichier_res, {}, noter)
        return juge
    juge = file.etape(t, "affiner", fabriquer)
    verdict = "accepté par le contrôle" if juge.get("ok") else "refusé par le contrôle"
    return ({"dossier": d, "resultat": fichier_res, "page": f"/tout_en_un/{ident}?projet={p['id']}",
             "cle": "3d:" + ident, "image": juge["fichier"], "essai": juge["essai"], "alertes": []},
            f"essai {n} affiné en qualité max : essai {juge['essai']}, {verdict}. Clique sur « Utiliser cette image » "
            "pour le garder.")


# Le moteur de chaque étape qui en a un : étape -> (clé du plan, genre de moteur du registre). jonathan, 04/12 :
# « on doit pouvoir changer de modèle à toutes les étapes ».
MOTEURS_DU_PLAN = {"image": ("modele_image", "image"), "3d": ("modele_3d", "modele3d"),
                   "squelette": ("modele_squelette", "squelette"), "sons": ("modele_son", "bruitage"),
                   "icone": ("modele_icone", "image")}


def changer_taille(p, ident, taille):
    """Change la taille d'un sujet déjà commencé (jonathan, 04/12 : une rainette restée en « moyen » allait recevoir
    le squelette du loup). Le plan suit : hauteur, squelette de cette taille (toujours de la même famille : un
    quadrupède reste un quadrupède), sons. Un squelette déjà posé avec un autre animal est marqué « à refaire ».
    Rien n'est lancé. Rend l'état des étapes du sujet."""
    if taille not in TAILLES:
        raise ValueError(f"taille inconnue : {taille} (tailles : {', '.join(TAILLES)})")
    fichier = os.path.join(p["resultats"], "tout_en_un", ident, "resultat.json")
    if not isinstance(lire_json(fichier, None), dict):
        raise ValueError(f"sujet Tout-en-un introuvable dans le projet {p['id']} : {ident}")

    def maj(r):
        plan = r.setdefault("plan", {})
        crit = plan.setdefault("criteres", {})
        crit["taille"] = taille
        nouveau = choisir(crit)
        ancien = plan.get("squelette")
        for k in ("sons", "squelette", "raison_squelette", "hauteur"):
            if not (k == "squelette" and ancien == "existant"):
                plan[k] = nouveau[k]
        pose = (r.get("etapes") or {}).get("squelette")
        if isinstance(pose, dict) and not pose.get("saute") and ancien != "existant" and ancien != plan.get("squelette"):
            pose["perime"] = "posé avant le changement de taille, avec un autre squelette : à refaire"
            marquer_perimes(r, ["squelette"])
        return r
    modifier_json(fichier, {}, maj)
    return etat_etapes(p, ident)


def marquer_perimes(r, refaites):
    """Dans resultat.json : les briques qui dépendent d'une brique refaite, et qui n'ont pas été refaites avec elle,
    sont marquées « périmées » (la page le montre, et le modèle final ne les prend plus)."""
    refaites = list(refaites)
    for e in refaites:
        for suivante in SUITE.get(e, []):
            brique = r.get("etapes", {}).get(suivante)
            if suivante not in refaites and isinstance(brique, dict) and not brique.get("saute"):
                brique["perime"] = f"bâtie sur l'ancienne version de « {NOMS_ETAPES.get(e, e)} » : à refaire"


def _archiver(d, e, numero, brique, date):
    """Copie les fichiers d'une brique dans versions\\<brique>_<n>\\ et rend sa fiche d'archive (chemins des copies,
    et où chaque fichier était, pour pouvoir le remettre en place)."""
    dv = os.path.join(d, "versions", f"{e}_{numero}")
    os.makedirs(dv, exist_ok=True)
    origines = {}

    def copier(x):
        if isinstance(x, str) and os.path.isfile(x) and dans(x, d):
            dst = os.path.join(dv, os.path.basename(x))
            if os.path.abspath(x) != os.path.abspath(dst):
                shutil.copy(x, dst)
            if not dans(x, os.path.join(d, "versions")):
                origines[os.path.basename(x)] = os.path.relpath(x, d)
            return dst
        if isinstance(x, dict):
            return {k: copier(v) for k, v in x.items()}
        if isinstance(x, list):
            return [copier(v) for v in x]
        return x
    fiche = copier({k: v for k, v in brique.items() if k not in ("date", "_origines", "perime")})
    return dict(fiche, date=date, _origines=dict(brique.get("_origines") or {}, **origines))


def remettre_version(d, r, e, n):
    """Remet la version n d'une brique : ses fichiers reprennent leur place (c'est là que les briques suivantes les
    lisent), et la version qu'elle remplace est archivée avec ses fichiers. À appeler dans modifier_json."""
    vs = r.get("versions", {}).get(e, [])
    if not 1 <= n <= len(vs):
        raise ValueError("version inconnue")
    choisie = vs[n - 1]
    if choisie.get("archivee"):
        raise ValueError("cette version est rangée aux archives (son modèle n'est plus là) : refais la brique, ou "
                         "remets les archives en place avec « atelier.py archiver-3d … --remettre »")
    actuelle = r.setdefault("etapes", {}).get(e)
    if actuelle:
        vs.append(_archiver(d, e, len(vs) + 1, actuelle, "remplacée " + horodate()))
    origines = choisie.get("_origines") or {}

    def replacer(x):
        if isinstance(x, str) and os.path.isfile(x) and dans(x, os.path.join(d, "versions")):
            dst = os.path.join(d, origines.get(os.path.basename(x), os.path.basename(x)))
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copy(x, dst)
            return dst
        if isinstance(x, dict):
            return {k: replacer(v) for k, v in x.items()}
        if isinstance(x, list):
            return [replacer(v) for v in x]
        return x
    r["etapes"][e] = replacer({k: v for k, v in choisie.items() if k not in ("date", "_origines")})
    marquer_perimes(r, [e])


# Premier jet (jonathan, 02/12 : « fais en priorité ce qui fonctionne, il faut rapidement un premier jet de
# modèles ») : image puis UNE 3D, un seul essai de chaque, le contrôle note sans rien bloquer. C'est le réglage par
# défaut des séries (demandes d'un lot ou de la nuit, réglage `series_premier_jet`) ; « premier_jet »: false dans la
# demande ou le plan rend la chaîne complète. Le sujet se complète ensuite brique par brique (squelette, finition…).
PREMIER_JET = ("prompt", "image", "3d")

# Réessais d'image après un refus (voir fabriquer) : le moteur de l'étape (Lightning par défaut, environ 3 minutes),
# l'angle changé, le prompt reformulé et un négatif contre les défauts vus. Décision du 04/12 (11 h 40), qui remplace
# la règle du 02/12 « réessai en moteur lent » : comme les outils du même genre, on produit vite plusieurs essais,
# puis on affine celui qu'on choisit (« Affiner en qualité max », voir affiner_image) avec le moteur lent.
AFFINAGE_IMAGE = "qwen_normal"
ANGLES_REESSAI = ("side view, full profile", "front view, facing the viewer")
NEGATIF_REESSAI = ("extra limbs, extra wings, four wings, duplicated wings, extra legs, extra heads, two heads, "
                   "extra tails, ground, shadow, rocks, sand")


def graine_essai(graine, essai):
    """Un nouvel essai change de graine (sinon la même image reviendrait)."""
    return graine if essai == 1 else (graine + 7919 * (essai - 1)) % 2 ** 31


def texte_essai(plan, p, pr, essai, ajout, negatif):
    """(prompt, négatif) de l'essai d'image n° `essai` d'un sujet. Le premier essai : le prompt de l'étape et les
    consignes. Un réessai après un refus : les consignes tirées du défaut EN TÊTE, l'angle de vue qui change d'un
    essai à l'autre, et le négatif contre les défauts vus (lu par le moteur lent seulement). Lightning redonnait
    presque la même image d'une graine à l'autre : c'est l'angle et le prompt reformulé qui font la différence."""
    if essai == 1:
        return ", ".join([pr] + list(ajout)), negatif
    vue = ANGLES_REESSAI[(essai - 2) % len(ANGLES_REESSAI)]
    # Le réessai repart de la description TRADUITE (nom anglais exact de l'espèce et ses traits) quand le sujet n'a
    # pas de prompt imposé : les sujets lancés avant la traduction (02/12, lot de la phase 1) gardaient leur prompt en
    # français et rataient l'espèce (rainette dessinée en félin).
    base = pr if plan.get("prompt") else (prompt_de(plan, p, traduire=True) or pr)
    texte = ", ".join(list(ajout) + [base.replace("three-quarter front view from slightly above", vue)])
    return texte, ", ".join(x for x in (negatif, NEGATIF_REESSAI) if x)


def premier_jet(t, q, plan):
    """Vrai si cette demande est un premier jet (voir PREMIER_JET)."""
    for v in (q.get("premier_jet"), (q.get("plan_modifie") or {}).get("premier_jet"), plan.get("premier_jet")):
        if v is not None:
            return bool(v)
    return t.get("origine") in ("lot", "nuit") and bool(C.get("series_premier_jet", True))


def faire(t, p):
    q = t["params"]
    reprise = q.get("reprendre")
    if reprise and q.get("affiner"):  # « Affiner en qualité max » : un essai de plus, rien d'autre ne change
        return affiner_image(t, p, q)
    if reprise:  # « Refaire seulement cette étape » : on repart du sujet existant
        d = os.path.join(p["resultats"], "tout_en_un", reprise)
        res = lire_json(os.path.join(d, "resultat.json"), None)
        if res is None:
            raise ValueError(f"sujet Tout-en-un introuvable : {reprise}")
        plan = res["plan"]
        if q.get("dos_seul"):
            # « Repeindre le dos » garde la forme : refusé ici, avant de toucher au plan ou aux archives du sujet.
            ancien = res.get("etapes", {}).get("3d") or {}
            if ancien.get("garde"):
                raise ValueError("ce sujet part d'un modèle existant : son dos n'est pas repeint ici")
            if ancien.get("archivee") or not os.path.isfile(str(ancien.get("glb") or "")):
                raise ValueError("pas de modèle 3D dont repeindre le dos : lance d'abord la brique « Modèle 3D »")
            if ancien.get("perime"):
                raise ValueError("le modèle 3D est bâti sur l'ancienne image de référence : son dos ne se repeint "
                                 "pas depuis la nouvelle, refais la brique « Modèle 3D »")
        modif = q.get("plan_modifie", {})
        plan.update({k: v for k, v in modif.items()})
        if "criteres" in modif and "prompt" not in modif:
            plan.pop("prompt", None)  # critères changés : le prompt est réassemblé, l'ancien texte ne prime plus
        etapes, retirer_squelette = etapes_de_reprise(res, plan, q, modif)
        if (res.get("etapes", {}).get("3d") or {}).get("archivee") and "3d" not in etapes \
                and {"parties", "squelette", "finition"} & set(etapes):
            raise ValueError("le modèle 3D de ce sujet est rangé aux archives : refais d'abord la brique « Modèle 3D » "
                             "(elle repart de l'image de référence), la suite se refait avec elle")
        if not (res.get("etapes", {}).get("3d") or {}).get("glb") and "3d" not in etapes \
                and {"parties", "squelette", "finition"} & set(etapes):
            refus = (res.get("etapes", {}).get("image") or {}).get("refusee")
            raise ValueError("ce sujet n'a pas encore de modèle 3D" + (f" ({refus})" if refus else "")
                             + " : refais l'image, ou lance d'abord la brique « Modèle 3D »")
        ident = reprise
    else:
        retirer_squelette = False
        plan = q["plan"]
        etapes = [e for e in ETAPES if e in plan["etapes"]]  # toujours dans l'ordre des briques
        ident = file.etape(t, "ident", lambda: q.get("ident") or f"tout_{horodate()}")
        d = os.path.join(p["resultats"], "tout_en_un", ident)
        os.makedirs(d, exist_ok=True)
        # Reprise après un arrêt de l'Atelier : les étapes déjà faites sont dans resultat.json, on les garde.
        res = (lire_json(os.path.join(d, "resultat.json"), None) if t.get("reprises") else None) or \
            {"ident": ident, "plan": plan, "etapes": {}, "projet": p["id"]}
    res.setdefault("etapes", {})
    premier = premier_jet(t, q, plan)
    if premier and not reprise:
        etapes = [e for e in etapes if e in PREMIER_JET]
    # Premier jet : un seul moteur 3D, mais l'image garde ses 3 essais (règle de jonathan, 02/12 : une image refusée
    # est refaite avec une image neuve, jamais passée à la 3D).
    sans_boucle = premier or plan.get("boucle") is False  # un seul moteur 3D
    une_image = plan.get("boucle") is False  # un seul essai d'image (boucle coupée à la main)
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
            vs.append(_archiver(d, e, len(vs) + 1, ancien, horodate()))
        ecrire(ranger)

    if retirer_squelette and "squelette" in res["etapes"]:
        # Squelette retiré : sa brique est archivée puis enlevée, pour que la finition et la Galerie ne reprennent
        # pas l'ancien modèle animé.
        def retirer():
            archiver("squelette")
            ecrire(lambda r: r["etapes"].__setitem__("squelette", {"saute": plan.get("raison_squelette") or "squelette retiré"}))
            return True
        file.etape(t, "retrait:squelette", retirer)

    # Une seule graine pour tout le sujet (image, sons, icône) : celle de la demande, sinon celle du plan, sinon 7.
    graine = plan["graine"] = int(q.get("graine", plan.get("graine", 7)))
    ecrire(lambda r: r.update(plan=plan))  # le plan (retouché ou nouveau) est noté avant de commencer

    # La 3D demandée en toutes lettres (« Lancer la 3D quand même », ou `forcer_3d`) part même d'une image refusée ;
    # celle qui ne fait que suivre une image (sujet neuf, « refaire l'image et la suite ») attend l'avis de jonathan.
    # Une reprise qui nomme l'image et la 3D ensemble refait l'image : sa 3D suit la nouvelle image, elle n'est pas
    # demandée « quand même » (vu sur le PC le 02/12 : la 3D partait après trois images refusées, comme avec
    # `forcer_3d`, sans que personne l'ait demandé).
    nommees = q.get("etapes") or []
    expres = bool(q.get("forcer_3d") or (reprise and "3d" in nommees and "image" not in nommees))

    # La suite demandée en toutes lettres sur une forme déjà là (« Lancer la suite quand même », « Refaire le
    # squelette », « Repeindre le dos ») part même si le contrôle a refusé cette forme ; celle qui ne fait que suivre
    # une forme neuve attend l'avis de jonathan.
    suite_expres = bool(reprise and ("3d" not in etapes or q.get("dos_seul")))

    def laisser(e):
        """Pas de 3D sur une image refusée (P-128, P-129), ni de squelette ou de finition sur une forme 3D refusée
        (P-129, étape 2b) : la brique, et celles bâties dessus, sont laissées telles quelles (ni archivées ni
        refaites), et le sujet note ce qui attend l'avis de jonathan."""
        if e not in BRIQUES_3D:
            return False
        refus = (res["etapes"].get("image") or {}).get("refusee")
        attente = res.get("attente") or {}
        suivie = attente.get("demande") == t["id"]  # une brique d'avant est déjà laissée par cette demande
        forme = res["etapes"].get("3d") or {}
        refus_forme = e != "3d" and not suite_expres and not forme.get("perime") and forme.get("refusee")
        if not ((e == "3d" and refus and not expres) or (e != "3d" and (suivie or refus_forme))):
            return False
        raison = attente.get("raison") if suivie else (refus_forme or refus)
        ecrire(lambda r: r.update(attente={"demande": t["id"], "raison": raison,
                                           "briques": list(dict.fromkeys((attente.get("briques", []) if suivie else [])
                                                                         + [e]))}))
        return True

    def attente_faite(r, e):
        """Une brique qui attendait l'avis de jonathan vient d'être faite : elle n'attend plus."""
        attente = r.get("attente") or {}
        if e in attente.get("briques", []):
            attente["briques"] = [b for b in attente["briques"] if b != e]
            if not attente["briques"]:
                r.pop("attente", None)

    def oublier_attente(r):
        r.pop("attente", None)  # rien n'est rendu : `modifier_json` prendrait la valeur rendue pour le fichier entier

    def executer(e):
        if e == "prompt":
            fait(e, {"prompt": plan.get("prompt") or prompt_de(plan, p, traduire=True)})
        elif e == "image":
            pr = res["etapes"].get("prompt", {}).get("prompt") or prompt_de(plan, p)
            modele = registre.verifier("image", plan.get("modele_image"))
            negatif = negatif_de(p, plan["criteres"])

            textes = {}

            def fabriquer(essai, ajout):
                # Tous les essais avec le moteur de l'étape (décision du 04/12, voir AFFINAGE_IMAGE) ; le prompt et
                # le négatif de chaque essai sont notés, pour qu'« Affiner en qualité max » le refasse à l'identique.
                g = graine_essai(graine, essai)
                texte, neg = texte_essai(plan, p, pr, essai, ajout, negatif)
                textes[essai] = {"prompt": texte, "negatif": neg, "modele": modele}
                return travail_image.generer(modele, texte, neg, 1024, 1024, g), g
            rang = etapes.index(e)
            fiche = boucle.image_de_reference(
                fabriquer, d, ref, p, f"3d:{ident}#image", plan["criteres"].get("description", ""), t["id"],
                essais_max=1 if une_image else None, genre=genre_du_sujet(plan.get("criteres")),
                annoncer=lambda texte: file.progresser(t, f"{rang + 1}/{n} · {NOMS_ETAPES[e]} : {texte}", rang / max(n, 1)))
            for x in fiche.get("essais") or []:
                x.update(textes.get(x.get("essai"), {}))
            fait(e, dict(fiche, reference=ref, modele=modele))
            if not fiche.get("refusee"):
                ecrire(oublier_attente)
        elif e == "3d":
            if not os.path.exists(ref):
                raise RuntimeError("pas d'image de référence : lance d'abord la brique « Image de référence »")
            ancien = res["etapes"].get("3d") or {}
            reglage_dos, sujet = q.get("dos") or plan.get("dos"), (plan.get("criteres") or {}).get("description", "")
            if q.get("dos_seul"):
                # « Repeindre le dos » : la forme est gardée (pas de carte graphique), seul le dos est repris. Les
                # refus (modèle existant, archivé, bâti sur l'ancienne image) sont faits à l'entrée de la reprise.
                glb, nom, modele = ancien["glb"], ancien.get("chaine", ""), ancien.get("modele")
                if not (ancien.get("dos") or {}).get("avant"):
                    # Un « modèle du moteur » resté d'une autre version de la brique (version remise en place) n'est
                    # pas celui de ce modèle : il ne doit pas reprendre sa place.
                    modele3d._effacer(glb[:-4] + "_avant_dos.glb")
                # Dos cohérent (P-125) : mesuré, repeint s'il jure avec l'avant (processeur ; la carte est rendue).
                # Le réglage de la demande (« Repeindre le dos » : toujours) vaut pour elle seule ; sinon celui du plan.
                dos = modele3d.resume_dos(modele3d.peindre_dos(glb, modele3d.image_lue(d, ref), reglage_dos, sujet=sujet))
                # La forme n'a pas changé : son jugement (essais, refus) reste celui de la brique.
                # Le jugement de la peinture, lui, ne vaut plus : elle vient de changer.
                garder = [k for k in ("essais", "essai_garde", "refusee", "a_revoir") if k in ancien
                          and not (k == "a_revoir" and not str(ancien[k]).startswith("forme"))]
                fait(e, dict({k: ancien[k] for k in garder}, glb=glb, chaine=nom, modele=modele, dos=dos,
                             alertes=dos["alertes"] + ([ancien["a_revoir"]] if "a_revoir" in garder else [])))
            else:
                # La forme est jugée avant que rien ne se bâtisse dessus (P-129, étape 2b) : mauvaise, elle est
                # refaite avec un autre moteur 3D ; le meilleur essai est gardé.
                def fabriquer(modele):
                    glb, nom = modele3d.forme(registre.entree(modele)["moteur"], ref, d)
                    return glb, nom, modele3d.resume_dos(modele3d.peindre_dos(glb, modele3d.image_lue(d, ref),
                                                                              reglage_dos, sujet=sujet))

                def vues(glb, dossier):
                    modele3d.miniature(glb, dossier, modele3d.avant_du_dos(glb))
                    return [ref] + [os.path.join(dossier, v + ".png") for v in vision.VUES
                                    if os.path.isfile(os.path.join(dossier, v + ".png"))]
                rang = etapes.index(e)
                fait(e, boucle.forme_3d(
                    boucle.moteurs_3d(registre.verifier("modele3d", plan.get("modele_3d")), not sans_boucle),
                    fabriquer, vues, modele3d.fichiers_de_la_forme, d, p, f"3d:{ident}#forme", sujet, t["id"],
                    annoncer=lambda texte: file.progresser(t, f"{rang + 1}/{n} · {NOMS_ETAPES[e]} : {texte}", rang / max(n, 1))))
            ecrire(oublier_attente)
        elif e == "parties":
            fait(e, modele3d.decouper(res["etapes"]["3d"]["glb"], d, plan, ref))
        elif e == "squelette":
            if plan.get("squelette") == "existant":
                fait(e, dict(res["etapes"].get("squelette", {}),
                             note="squelette d'origine gardé : choisis un squelette pour le refaire"))
            elif not plan.get("squelette"):
                fait(e, {"saute": plan.get("raison_squelette", "pas de squelette")})
            else:
                source, brique = forme_a_jour(res["etapes"])
                rig = os.path.join(d, "modele_anime.glb")
                if os.path.abspath(rig) in (os.path.abspath(source), os.path.abspath(res["etapes"]["3d"]["glb"])):
                    # Sujet bâti sur un modèle déjà animé (copié sous ce nom) : le nouveau squelette ne s'écrit ni
                    # sur le modèle qu'il lit (l'ancien et le nouveau rig se mélangeraient à chaque passage), ni
                    # sur le modèle d'origine du sujet quand il part des parties (le sujet perdrait son modèle).
                    rig = os.path.join(d, "modele_squelette.glb")
                # Le sens (où est la tête) se lit sur l'image de référence ; les parties sont dans le même repère.
                lacet, d_ou = modele3d.lacet_connu(res["etapes"]["3d"]["glb"], ref)
                rapport = modele3d.riguer(source, plan["squelette"], rig,
                                          registre.entree(plan.get("modele_squelette") or "quaternius")["moteur"],
                                          lacet, bool(plan.get("retourner")),
                                          ajuster=modele3d.voulu(plan.get("ajuster")))
                fait(e, {"glb": rig, "squelette": plan["squelette"], "source": brique,
                         "sens": dict(rapport.get("sens") or {}, origine=d_ou), "etirement": rapport.get("etirement"),
                         "ajustement": rapport.get("ajustement"),
                         "poids": rapport.get("poids") or {}, "materiaux": rapport.get("materiaux") or [],
                         "alertes": modele3d.alertes_rig(rapport)})
        elif e == "finition":
            if est_anime(res["etapes"]):
                src, brique, lacet = res["etapes"]["squelette"]["glb"], "squelette", None
            else:  # sans squelette : le lacet dit où est la tête, dont la finition garde les détails
                src, brique = forme_a_jour(res["etapes"])
                lacet = modele3d.lacet_connu(res["etapes"]["3d"]["glb"], ref)[0]
            cat = "decor" if plan.get("categorie") == "decor" else ("boss" if plan["criteres"].get("taille") == "gigantesque"
                                                                    else "creature")
            glb_jeu, rapport = modele3d.finir(src, cat, plan["criteres"].get("etage", ""), lacet=lacet,
                                              **modele3d.reglages_finition(plan))
            fait(e, {"glb": glb_jeu, "hd": src, "source": brique, "rapport": rapport.get("apres", {}),
                     "avant": rapport.get("avant", {}).get("triangles"), "lacet": lacet})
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
            img = travail_image.generer(registre.verifier("image", plan.get("modele_icone"), pour_icone=True), pr, "", 1024, 1024, graine)
            img.save(os.path.join(d, "icone_grande.png"))
            img.resize((256, 256)).save(os.path.join(d, "icone.png"))
            fait(e, {"icone": os.path.join(d, "icone.png"), "prompt": pr, "graine": graine})
        elif e == "carte":
            fait(e, _carte(plan, ident))
        if e in BRIQUES_3D:
            ecrire(lambda r: attente_faite(r, e))
        return True

    try:
        for k, e in enumerate(etapes):
            file.progresser(t, f"{k + 1}/{n} · {NOMS_ETAPES.get(e, e)}", k / max(n, 1))
            if file.etape(t, "attente:" + e, lambda e=e: laisser(e)):
                continue
            if reprise:
                file.etape(t, "archive:" + e, lambda e=e: archiver(e) or True)
            file.etape(t, "brique:" + e, lambda e=e: executer(e))
    except Exception as erreur:
        # Panne en cours de route : ce qui est déjà fait reste trouvable (page du sujet), et « atelier.py relancer »
        # reprendra à la brique en panne.
        erreur.resultat = {"dossier": d, "resultat": fichier, "page": f"/tout_en_un/{ident}?projet={p['id']}",
                           "partiel": True}
        raise
    # Briques laissées de côté par cette demande (3D non lancée sur une image refusée) : elles ne sont pas « refaites ».
    attente = res.get("attente") if (res.get("attente") or {}).get("demande") == t["id"] else None
    laissees = set(attente["briques"]) if attente else set()
    if reprise:
        ecrire(lambda r: marquer_perimes(r, [e for e in etapes if e not in laissees]))
    # Sujet de la Galerie : le .glb final (animé s'il y a un squelette) au catalogue 3D du projet.
    file.progresser(t, "miniatures et Galerie", 0.97)
    glb = glb_final(res["etapes"])
    if glb and os.path.exists(glb):
        # Sans squelette, le modèle garde le sens que le moteur 3D lui a donné : les vues de contrôle le suivent.
        avant = None if est_anime(res["etapes"]) else modele3d.avant_du_dos(res["etapes"].get("3d", {}).get("glb") or "")
        forme = res["etapes"].get("3d") or {}
        mini = modele3d.miniature(glb, os.path.join(d, "vues"), avant)
        c = plan["criteres"]
        modele3d.au_catalogue(p, ident, glb, {"categorie": plan.get("categorie"), "hauteur": plan.get("hauteur", 1.0),
                                              "description": c["description"], "comparer": plan.get("comparer", ""),
                                              "prompt_brut": res["etapes"].get("prompt", {}).get("prompt", ""),
                                              "squelette": plan.get("squelette", ""), "graine": graine},
                              res["etapes"].get("3d", {}).get("chaine", "") + " (Tout-en-un)",
                              # le moteur du sujet, ou celui de l'essai gardé quand la boucle en a pris un autre
                              forme.get("modele") if (forme.get("essai_garde") or 1) > 1 else plan.get("modele_3d"),
                              est_anime(res["etapes"]), ref, avant=avant, tout_en_un=fichier)
        ecrire(lambda r: r.update(miniature=mini))
    elif os.path.exists(ref):
        # Pas (encore) de modèle : le sujet est quand même dans la Galerie, avec son image et la raison.
        raison = (res["etapes"].get("image") or {}).get("refusee") or "pas encore de modèle 3D"
        modele3d.au_catalogue_sans_modele(p, ident, fichier, raison, res["etapes"].get("prompt", {}).get("prompt", ""),
                                          plan)
    ecrire(lambda r: r.update(fini=True))
    # Un sujet déjà validé dont on refait des briques n'est plus celui que jonathan a validé : il repasse « à juger »
    # (son historique garde l'ancien avis). Une seule fois par demande, même après une reprise.
    cle = "3d:" + ident
    if reprise and etapes and projets.validation(p).get(cle, {}).get("statut") == "validé":
        file.etape(t, "rejuger", lambda: projets.valider(
            p, cle, "à juger", "refait après validation (" + ", ".join(NOMS_ETAPES.get(e, e) for e in etapes)
            + ") : à rejuger", "Atelier") and True)
    # Ce que les briques à jour demandent de regarder (sens du squelette non vérifié, yeux non trouvés…).
    alertes = []
    refus = (res["etapes"].get("image") or {}).get("refusee")
    if refus:
        alertes.append(refus + (" : la 3D n'a pas été lancée (regarde l'image : « Refaire l'image », ou « Lancer la 3D "
                                "quand même »)" if "3d" in laissees else " : la 3D a été faite quand même, à ta demande"
                                if "3d" in etapes else ""))
    forme = res["etapes"].get("3d") or {}
    if forme.get("refusee") and not forme.get("perime"):
        suite = [NOMS_ETAPES[e].lower() for e in ("parties", "squelette", "finition") if e in laissees]
        alertes.append(forme["refusee"] + (f" : la suite ({', '.join(suite)}) n'a pas été lancée (regarde le modèle : "
                                           "« Refaire la 3D », ou « Lancer la suite quand même »)" if suite else
                                           " : la suite a été faite quand même, à ta demande"
                                           if set(etapes) & {"parties", "squelette", "finition"} else ""))
    for e in ("3d", "parties", "squelette"):
        brique = res["etapes"].get(e) or {}
        if not brique.get("perime"):
            alertes += [f"parties : {n}" for n in brique.get("notes") or []] if e == "parties" else \
                list(brique.get("alertes") or [])
    return {"dossier": d, "resultat": fichier, "page": f"/tout_en_un/{ident}?projet={p['id']}", "alertes": alertes,
            "cle": "3d:" + ident, "glb": glb, "reference": ref if os.path.exists(ref) else "",
            "sons": [s["fichier"] for s in res["etapes"].get("sons", {}).get("sons", [])],
            "icone": res["etapes"].get("icone", {}).get("icone", "")}, \
        message_fin(etapes, laissees)
