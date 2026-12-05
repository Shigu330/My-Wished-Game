"""Boucle « contrôler, corriger, recontrôler » (SUIVI P-129) : l'image de référence d'un sujet, puis sa forme 3D.

Demande de jonathan (01/12) : « on se sert bien des découpages et des contrôles auto pour revoir l'image et la 3D
avant de dire que c'est fini ? ». Avant, le contrôle signalait sans rien corriger. Ici, l'image de référence d'un
sujet Tout-en-un est regardée AVANT la 3D :
  1. ses bords, sans IA (noyau/controle.bords, P-128) : cadre, décor, sol, sujet coupé ;
  2. le contrôle par vision (API ou modèle local, selon le réglage ; rien si le contrôle est désactivé), qui dit
     aussi si le sujet est le bon (espèce) et classe chaque défaut : bloquant pour la 3D, ou mineur.
Si elle a un défaut bloquant (ou une note trop basse), une nouvelle image est faite avec une autre graine et des consignes tirées des défauts, trois
essais au plus. Le meilleur essai est gardé, tous restent visibles (page du sujet, Galerie). Une image encore
refusée après les essais ne part pas en 3D toute seule : c'est à jonathan de le dire.

Deuxième étape, la forme 3D (`forme_3d`) : elle est regardée AVANT le squelette et la finition, sans IA (modèle vide,
trous, dos mesuré par la brique) puis par le contrôle par vision sur ses quatre vues, à côté de l'image de référence.
Les moteurs 3D n'ont pas de graine : une forme refusée est refaite avec un AUTRE moteur installé, deux essais au plus.
Le meilleur essai reprend sa place, tous gardent leurs vues (`essais_3d\\`). Sur une forme encore refusée, le
squelette et la finition ne partent pas tout seuls.

Le contrôle ne valide rien : seul jonathan valide, depuis la Galerie."""
import os
import shutil

from noyau import controle, registre, simulation, vision
from noyau.config import C
from noyau.outils import Annule, Interrompu

ESSAIS_MAX = max(1, int(C.get("boucle_essais", 3)))
NOTE_MIN = int(C.get("boucle_note_min", 6))  # sous cette note du contrôle par vision, l'image est refaite
# … sauf si le contrôle n'a trouvé que des défauts mineurs : alors la note peut descendre jusqu'ici.
NOTE_MIN_MINEUR = int(C.get("boucle_note_min_mineur", 4))
ESSAIS_3D_MAX = max(1, int(C.get("boucle_essais_3d", 2)))  # formes 3D essayées, chacune avec un autre moteur
# Moteurs de secours, dans l'ordre, quand `boucle_moteurs_3d` ne dit rien. Essai du PC du 02/12 (V67, trois sujets) :
# TripoSG avec texture projetée est un peu meilleur secours de SPAR3D que l'hybride, jamais gagnant.
SECOURS_3D = ("triposg",)  # puis l'ordre du registre (le modèle recommandé d'abord)
# Ce qui retient la suite (parties, squelette, finition) derrière une forme : « mesures » (par défaut) : seulement
# ce qui est mesuré sans IA (modèle vide ou troué) ; « vision » : aussi un défaut de forme bloquant du contrôle par
# vision (réglage du lot 12). Essai du PC du 02/12 (V68) : les trois formes qu'il jugeait bonnes à l'œil étaient
# refusées par l'API (notes de 2 à 4), et toute série se serait arrêtée à la forme. Tant que le contrôle par vision
# n'est pas calé, son avis fait essayer un autre moteur et reste écrit (alerte, note, défauts), sans rien retenir.
FORME_BLOQUE = str(C.get("boucle_forme_bloque", "mesures"))

# Défauts bloquants et défauts mineurs (demande du fil du PC après V54, 01/12 : la boucle refusait 10 images sur 10
# pour des ailes ouvertes au lieu de repliées ou une ombre légère, alors que 8 étaient bonnes pour la 3D). Le
# contrôleur classe lui-même chaque défaut ; un défaut qu'il n'a pas classé l'est par ses mots, sinon par la note.
BLOQUANT, MINEUR, PEINTURE = "[BLOQUANT]", "[MINEUR]", "[PEINTURE]"
# Essais du PC du 02/12 (V59 à V66) : deux renards bons à l'œil refusés trois fois pour « ombre portée au sol », parce
# que la consigne rangeait l'ombre marquée dans les défauts bloquants. Une ombre n'empêche pas la 3D : le moteur
# détoure le sujet, et un vrai sol qui va jusqu'aux bords est vu par le contrôle des bords, sans IA.
GRAVITE = (
    "Regarde d'abord si l'image montre bien le sujet demandé (la bonne espèce d'animal, le bon objet) : sinon écris "
    "le défaut « mauvaise espèce » ou « mauvais sujet ». Commence chaque défaut par [BLOQUANT] ou par [MINEUR]. "
    "[BLOQUANT] : ce qui empêche de fabriquer un bon modèle 3D depuis cette image (cadre, décor ou paysage derrière "
    "le sujet ; sujet coupé ou pas entier ; plusieurs sujets ; texte ; membre en trop, en moins ou fondu dans un "
    "autre ; mauvaise espèce ou mauvais sujet). Un membre caché par le corps dans une vue de trois quarts n'est pas "
    "un membre en moins. Une pose repliée (voir la règle de pose plus bas) est [BLOQUANT] elle aussi. [MINEUR] : "
    "tout le reste (ombre portée sous le sujet, même marquée ; fond un peu gris ; pose un peu différente de la "
    "demande mais allongée, détail de forme ou de couleur, style).")
MOTS_BLOQUANTS = ("cadre", "décor", "decor", "paysage", "arrière-plan", "sol ", "coupé", "tronqu", "hors cadre",
                  "pas entier", "incomplet", "plusieurs", "en double", "deux sujets", "second sujet", "texte",
                  "filigrane", "logo", "en trop", "en moins", "manquant", "fondu", "mauvaise espèce", "mauvais sujet",
                  "pas le sujet", "n'est pas un", "au lieu d'un")


# La même consigne pour la forme 3D, regardée sur ses vues à côté de l'image de référence. Essais du PC du 02/12
# (V67, V68) : presque toutes les formes étaient refusées (notes de 2 à 4) pour leur peinture (« dos incohérent »,
# « texture baveuse »), pour la vue de dessus (« corps écrasé » : vu de dessus, un animal est toujours un ovale) ou
# pour l'image de référence elle-même. La peinture se refait sans refaire la forme : elle ne bloque plus la suite.
# 02/12 : jonathan a vu un « troisième œil » sur le chanfrein du loup (l'œil éloigné de l'image de trois quarts,
# posé sur le museau). Les vues entières de 320 px le cachaient : la vue « tete » montre trois gros plans de la tête.
YEUX = ("La vue « tete » montre la tête en gros plan (trois quarts gauche, face, trois quarts droit) : compte les "
        "yeux sur chacune. Une créature a deux yeux (sauf si la description en dit autrement), un de chaque côté de "
        "la tête. Un œil de plus, même petit, flou ou à moitié (sur le museau, le chanfrein, le front, la joue) est un "
        "défaut [BLOQUANT] : écris « œil en trop » et où il est.")
GRAVITE_3D = (
    "Compare le modèle 3D à l'image de référence. Ne juge pas l'image de référence elle-même (son ombre, son décor, "
    "sa pose). La vue de dessus aplatit toujours le sujet : ne signale pas une forme écrasée ou illisible d'après "
    "elle seule. Commence chaque défaut par [BLOQUANT], par [PEINTURE] ou par [MINEUR]. [BLOQUANT] : la forme est "
    "inutilisable (ce n'est pas le sujet de l'image de référence ; membre, tête, aile ou queue en trop, en moins ou "
    "fondu dans un autre ; forme écrasée, plate ou creuse vue de face ou de profil ; trou visible). [PEINTURE] : la "
    "forme est bonne mais pas ses couleurs (dos incohérent avec l'avant ; texture baveuse, étirée, floue ou délavée "
    "sur une grande partie du modèle ; couleurs loin de celles de la référence). [MINEUR] : tout le reste (petit "
    "détail de forme ou de couleur, léger flou, pose). " + YEUX)
MOTS_BLOQUANTS_3D = MOTS_BLOQUANTS + ("trou", "écras", "ecras", "aplati", "creuse", "déform", "deform", "dédoubl",
                                      "dedoubl")
MOTS_PEINTURE = ("texture", "baveu", "étiré", "etire", "incohérent", "incoherent", "couleur", "délav", "delav",
                 "teinte", "flou", "pâle", "pale ")
VUES_DE_COTE = ("face", "profil", " dos", "arrière", "l'avant")


def gravite(defaut, mots=MOTS_BLOQUANTS, forme=False):
    """(gravité, texte sans marque) d'un défaut du contrôle par vision : « bloquant », « mineur », « peinture » (forme
    3D seulement : ses couleurs, pas sa forme) ou « inconnu » (ni marque ni mot connu : c'est la note qui tranche,
    comme avant). Quatre règles passent avant la marque du contrôleur, parce qu'il l'a mal posée aux essais du PC :
    une ombre portée seule est mineure ; pour une forme 3D, un défaut de l'image de référence est mineur, un défaut
    vu sur la seule vue de dessus aussi, et un défaut qui ne parle que de peinture n'est pas un défaut de forme."""
    texte = str(defaut).strip()
    marque = ""
    for m, nom in ((BLOQUANT, "bloquant"), (MINEUR, "mineur"), (PEINTURE, "peinture")):
        if texte.upper().startswith(m):
            marque, texte = nom, texte[len(m):].lstrip(" :-·")
            break
    if not forme and controle.est_defaut_de_pose(texte):
        return "bloquant", texte  # règle de pose de jonathan (03/12) : même marqué mineur, un corps replié refuse
    if marque == "mineur":
        return marque, texte
    bas = texte.lower() + " "
    graves = [m for m in mots if m in bas]
    if "ombre" in bas and not [m for m in graves if m != "sol "]:
        return "mineur", texte  # une ombre, sur un sol ou non, et rien d'autre
    if forme and bas.startswith(("référence", "reference", "la référence", "la reference")):
        return "mineur", texte  # « Référence : un sol et une ombre… » : ce n'est pas la forme qu'on juge
    if forme and "dessus" in bas and not any(v in bas for v in VUES_DE_COTE):
        return "mineur", texte  # vu de dessus seulement
    if forme and any(m in bas for m in MOTS_PEINTURE) and not graves:
        return "peinture", texte  # la peinture seule, même marquée bloquante
    if marque == "peinture":
        return ("peinture" if forme else "mineur"), texte
    if marque:
        return marque, texte
    return ("bloquant" if graves else "inconnu"), texte


def _verdict(v, mots=MOTS_BLOQUANTS, forme=False):
    """Ce que la boucle retient d'un verdict du contrôle par vision : (bon, note, bloquants, inconnus, mineurs,
    peintures). Un défaut bloquant refuse ; des défauts mineurs seuls passent avec une note d'au moins
    NOTE_MIN_MINEUR, même si le contrôleur a dit « pas ok » ; sinon son verdict et sa note (NOTE_MIN) tranchent.
    Pas regardé : bon. `peintures` (forme 3D seulement) : les défauts de couleur, que juger_forme range à part."""
    if not v.get("fait"):
        return True, None, [], [], [], []
    note = v.get("note")
    classes = [gravite(d, mots, forme) for d in (v.get("defauts") or [])]
    bloquants = [d for g, d in classes if g == "bloquant"]
    inconnus = [d for g, d in classes if g == "inconnu"]
    mineurs = [d for g, d in classes if g == "mineur"]
    peintures = [d for g, d in classes if g == "peinture"]
    if bloquants:
        bon = False
    elif inconnus or not (mineurs or peintures):
        bon = v.get("ok") is not False and (note is None or note >= NOTE_MIN)
    else:
        bon = note is None or note >= NOTE_MIN_MINEUR
    return bon, note, bloquants, inconnus, mineurs, peintures

# Défaut trouvé (mots français du contrôle) -> consigne ajoutée au prompt de l'essai suivant. Les consignes sont des
# blocs fixes, comme le reste des prompts de l'Atelier : jamais le texte libre du contrôleur. Elles sont dites en
# positif (SUIVI P-142) : « no frame, no ground, no cast shadow » nommait le cadre, le sol et l'ombre à un modèle
# d'images qui ne lit pas les négations, et « paws » donnait des pattes d'animal à un colosse de pierre.
CORRECTIONS = (
    (("cadre", "bord", "décor", "decor", "sol", "ombre", "fond", "arrière-plan", "paysage"),
     "isolated on a plain pure white background, pure white all around and beneath the subject, soft even light"),
    (("coupé", "coupe", "tronqu", "hors cadre", "hors champ", "touche le bord", "pas entier", "incomplet"),
     "the whole subject fully inside the picture with a wide empty margin around it"),
    (("patte", "jambe", "bras", "main", "doigt", "membre", "anatomi", "tête", "tete", "queue", "œil", "oeil", "yeux",
      "oreille", "aile", "corne", "bois", "museau", "bec"),
     "correct anatomy, the right number of limbs, well-formed head and eyes"),
    (("flou", "bruit", "artefact", "pixel", "baveu", "brouill"), "sharp clean details, clean shapes"),
    (("texte", "lettre", "filigrane", "signature", "logo", "écrit"), "clean blank picture, plain unmarked surfaces"),
    (("plusieurs", "en double", "deux sujets", "second sujet", "autre animal", "autre personnage"),
     "one single subject alone"),
    ((controle.DEFAUT_POSE, "enroul", "lové", "en boule", "spirale", "replié", "repliée", "assis", "accroupi",
      "couché", "croisé"),
     "body stretched out to its full length, every limb held well apart from the body"),
)


# Consignes qui parlent d'un corps : un objet ou un décor ne les reçoit jamais (un défaut qui parle du « bois » d'un
# soufflet ou du « bras » d'une stèle donnait « correct anatomy, the right number of limbs » au réessai, et le modèle
# d'images en faisait une créature). La grenouille garde sa pose légèrement accroupie (règle de jonathan, 04/12).
CORPS = ("correct anatomy, the right number of limbs, well-formed head and eyes",
         "body stretched out to its full length, every limb held well apart from the body")
POSE_ACCROUPIE = "neutral slightly crouched pose, all four legs clearly separate and held away from the body"


def consignes(defauts, genre=""):
    """Consignes (blocs anglais fixes) à ajouter au prompt pour corriger ces défauts, sans doublon, dans l'ordre.
    `genre` : « objet » (objet ou décor : aucune consigne de corps) ou « amphibien » (pose légèrement accroupie à la
    place du corps étiré)."""
    texte = " ".join(str(d) for d in defauts).lower()
    blocs = [bloc for mots, bloc in CORRECTIONS if any(m in texte for m in mots)]
    if genre == "objet":
        return [b for b in blocs if b not in CORPS]
    if genre == "amphibien":
        return [POSE_ACCROUPIE if b == CORPS[1] else b for b in blocs]
    return blocs


def _local_direct(images, description, contexte):
    """Le modèle local regarde tout de suite (la boucle attend son verdict), au lieu d'une demande dans la file."""
    from . import controle_vision
    ident, fiche = vision.modele_local()
    if not ident:
        raise RuntimeError(str(fiche))
    return controle_vision.regarder_direct(fiche, images, description, contexte)


def juger_image(p, cle, image, description, essai, demande="", genre=""):
    """Un essai d'image de référence : bords (sans IA) puis contrôle par vision. Rend la fiche de l'essai :
    {ok, bords_ok, bords, note, defauts, mineurs, controle}. `note` vaut None quand la vision n'a pas regardé.
    `defauts` : tout ce qui est signalé, les bloquants d'abord ; `mineurs` : ceux qui n'empêchent pas la 3D.
    L'image est refusée pour ses bords, pour un défaut bloquant, ou pour une note trop basse (sous NOTE_MIN si un
    défaut n'est pas classé, sous NOTE_MIN_MINEUR s'il n'y a que des défauts mineurs)."""
    b = controle.bords(image)
    contexte = ("Résultat de l'Atelier IA : image de référence d'un sujet, qui servira à fabriquer son modèle 3D "
                f"(essai {essai} sur {ESSAIS_MAX}). Le sujet doit être seul, entier et bien détaché sur un fond blanc "
                "uni, sans sol dessiné, sans décor et sans cadre. " + GRAVITE + " "
                # La règle de pose parle des corps (créatures, personnages) : un objet ou un décor ne la reçoit pas.
                + vision.regles_du_projet(p, "image", [image], description=None if genre == "objet" else description)
                ).strip()
    reglage = vision.reglages()["controle"]
    if reglage == "desactive":
        v = {"fait": False, "raison": "contrôle par vision désactivé dans les réglages"}
    else:
        v = vision.controler(p, cle, [image], description, contexte, demande, reglage, force=True,
                             direct=_local_direct)
    vu = bool(v.get("fait"))
    bon, note, bloquants, inconnus, mineurs, _ = _verdict(v)
    # Règle de pose (jonathan, 03/12) : une pose repliée que le contrôleur décrit dans son résumé, même s'il l'a
    # trouvée « acceptable » (essai du PC du 04/12), refuse l'image.
    repliee = controle.pose_repliee_dans(v.get("resume"), description) if vu and genre != "objet" else ""
    if repliee and not any(controle.est_defaut_de_pose(d) for d in bloquants):
        bon, bloquants = False, bloquants + [repliee]
    return {"ok": bool(b["ok"] and bon), "bords_ok": bool(b["ok"]), "bords": b["mesures"], "note": note,
            "defauts": list(b["alertes"]) + bloquants + inconnus + mineurs, "mineurs": mineurs,
            "controle": (f"vision ({v.get('fournisseur') or reglage})" if vu
                         else "bords seulement : " + str(v.get("raison") or "vision indisponible"))}


def pourquoi_refuse(essai):
    """En quelques mots, ce qui a fait refuser un essai (affiché dans la file à côté de « essai 2 sur 3 »)."""
    graves = [x for x in essai.get("defauts") or [] if x not in (essai.get("mineurs") or ())]
    note = essai.get("note")
    return (essai.get("erreur") or " ; ".join(graves or essai.get("defauts") or [])
            or (f"note {note}/10" if note is not None else "refusé par le contrôle"))[:140]


def _rang(essai):
    """Le meilleur essai : accepté, puis bords propres, puis la meilleure note ; à égalité, le premier."""
    return (essai["ok"], essai["bords_ok"], essai["note"] if essai["note"] is not None else NOTE_MIN, -essai["essai"])


def image_de_reference(fabriquer, dossier, reference, p, cle, description, demande="", essais_max=None,
                       annoncer=None, genre=""):
    """Fabrique l'image de référence d'un sujet avec la boucle. `fabriquer(essai, consignes)` rend (image PIL,
    graine). Le meilleur essai est copié sous `reference` ; tous restent dans `dossier`\\essais_image\\.
    Rend la fiche de la brique : {graine, essais: [...], garde: n, refusee: raison (si aucun essai n'est accepté)}."""
    maxi = max(1, int(essais_max or ESSAIS_MAX))
    d = os.path.join(dossier, "essais_image")
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d, exist_ok=True)
    essais, ajout = [], []
    for n in range(1, maxi + 1):
        if annoncer:
            annoncer(f"essai {n} sur {maxi}" + (f" (essai {n - 1} refusé : {pourquoi_refuse(essais[-1])})" if essais else ""))
        img, graine = fabriquer(n, ajout)
        fichier = os.path.join(d, f"essai_{n}.png")
        img.save(fichier)
        essai = dict(juger_image(p, cle, fichier, description, n, demande, genre), essai=n, graine=graine, fichier=fichier,
                     consignes=list(ajout))
        essais.append(essai)
        if essai["ok"]:
            break
        # Les consignes s'ajoutent d'un essai à l'autre : un défaut corrigé ne doit pas revenir. Les défauts mineurs
        # n'en donnent pas : une consigne de plus pour une ombre légère ferait bouger ce qui était bon.
        graves = [x for x in essai["defauts"] if x not in essai.get("mineurs", ())]
        ajout = ajout + [c for c in consignes(graves, genre) if c not in ajout]
    garde = max(essais, key=_rang)
    shutil.copy(garde["fichier"], reference)
    fiche = {"graine": garde["graine"], "essais": essais, "garde": garde["essai"]}
    if not garde["ok"]:
        graves = [x for x in garde["defauts"] if x not in garde.get("mineurs", ())]
        fiche["refusee"] = (f"image de référence refusée après {len(essais)} essai{'s' if len(essais) > 1 else ''} ("
                            + ((" ; ".join(graves or garde["defauts"]) or f"note {garde['note']}/10")[:300]) + ")")
    return fiche


# ------------------------------------------------------------------ la forme 3D (P-129, étape 2b)
def moteurs_3d(choisi, boucle=True):
    """Les modèles 3D à essayer, dans l'ordre : celui du sujet, puis les autres modèles installés qui tiennent sur la
    carte (réglage `boucle_moteurs_3d` : leur ordre ; sinon SECOURS_3D puis le registre), ESSAIS_3D_MAX en tout."""
    autres = []
    for k in list(C.get("boucle_moteurs_3d") or SECOURS_3D) + list(registre.du_type("modele3d", True)):
        try:
            if k != choisi and k not in autres and registre.verifier("modele3d", k) == k:
                autres.append(k)
        except ValueError:  # inconnu, pas installé ou trop gros pour la carte
            continue
    return ([choisi] + autres)[:ESSAIS_3D_MAX if boucle else 1]


def juger_forme(p, cle, glb, images, dos, description, essai, maxi, demande=""):
    """Un essai de forme 3D : mesures sans IA (modèle vide ou troué), dos mesuré par la brique, puis contrôle par
    vision de `images` (l'image de référence puis les vues du modèle ; rien si le contrôle est désactivé ou si les
    vues manquent). Rend la fiche de l'essai : {ok, refuse, note, defauts, mineurs, controle, mesures}.
    `refuse` : rien ne se bâtit tout seul dessus : modèle vide ou troué, et, avec le réglage `boucle_forme_bloque`
    à « vision », forme jugée mauvaise par le contrôle par vision. `mauvaise` : ce jugement de la vision (défaut de
    forme bloquant, ou note trop basse sans défaut classé). `peinture` : ses défauts de couleur (dos incohérent,
    texture baveuse), qui ne jugent pas la forme. `ok` : ni refusé, ni forme mauvaise, ni peinture ou dos à revoir
    (tout cela fait essayer un autre moteur)."""
    m = controle.modele_avec_trous(glb)
    a_revoir = list((dos or {}).get("alertes") or [])
    noms = ", ".join(os.path.splitext(os.path.basename(f))[0] for f in images)
    contexte = ("Résultat de l'Atelier IA : forme 3D d'un sujet, avant son squelette et sa finition "
                f"(essai {essai} sur {maxi}). Images montrées : {noms}. La première est l'image de référence, les "
                "autres sont des vues du modèle 3D fait depuis elle. " + GRAVITE_3D + vision.consigne_dos(noms) + " "
                + vision.regles_du_projet(p, "tout_en_un", images)).strip()
    reglage = vision.reglages()["controle"]
    if reglage == "desactive":
        v = {"fait": False, "raison": "contrôle par vision désactivé dans les réglages"}
    elif len(images) < 2:
        v = {"fait": False, "raison": "vues du modèle non rendues"}
    else:
        v = vision.controler(p, cle, images, description, contexte, demande, reglage, force=True,
                             direct=_local_direct)
    vu = bool(v.get("fait"))
    bon, note, bloquants, inconnus, mineurs, peintures = _verdict(v, MOTS_BLOQUANTS_3D, forme=True)
    # La peinture (dos, texture, couleurs) se refait sans refaire la forme (« Repeindre le dos », vraie vue de dos) :
    # elle fait essayer un autre moteur, comme un dos qui jure, mais ne refuse pas la forme, quelle que soit la note
    # (une note basse est alors celle de la peinture).
    mauvaise = bool(bloquants) or (not peintures and not bon)  # la forme elle-même, d'après le contrôle par vision
    # Un œil en trop refuse la forme quel que soit le réglage : il se verrait sur chaque portrait du jeu (02/12).
    oeil = any(mot in str(d).lower() for d in bloquants + inconnus for mot in ("œil en trop", "oeil en trop"))
    refuse = bool(m["alertes"]) or oeil or (mauvaise and FORME_BLOQUE == "vision")
    a_revoir = a_revoir + peintures
    return {"ok": not refuse and not mauvaise and not a_revoir, "refuse": refuse, "note": note,
            "defauts": list(m["alertes"]) + bloquants + inconnus + a_revoir + mineurs, "mineurs": mineurs,
            "peinture": peintures, "mauvaise": mauvaise,
            "mesures": {k: m["mesures"].get(k) for k in ("triangles", "bords_ouverts", "bords_longueur")},
            "controle": (f"vision ({v.get('fournisseur') or reglage})" if vu
                         else "mesures seulement : " + str(v.get("raison") or "vision indisponible"))}


def _rang_forme(essai):
    """Le meilleur essai de forme : accepté, puis pas refusé, puis forme pas jugée mauvaise, puis la meilleure note ; à égalité, le premier (le
    moteur choisi pour le sujet). Un essai en panne passe après tous les autres."""
    return ("erreur" not in essai, essai.get("ok", False), not essai.get("refuse", True),
            not essai.get("mauvaise", False), essai["note"] if essai.get("note") is not None else NOTE_MIN, -essai["essai"])


def _copier(fichiers, de, vers):
    """Copie ceux de `fichiers` (chemins sous `de`) qui existent sous `vers`, au même endroit relatif. Rend ces
    endroits relatifs."""
    faits = []
    for f in fichiers:
        if os.path.isfile(f):
            faits.append(os.path.relpath(f, de))
            dst = os.path.join(vers, faits[-1])
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copy2(f, dst)
    return faits


def forme_3d(moteurs, fabriquer, vues, fichiers, dossier, p, cle, description, demande="", annoncer=None):
    """Fabrique la forme 3D d'un sujet avec la boucle. `moteurs` : les modèles 3D à essayer, dans l'ordre (voir
    moteurs_3d). `fabriquer(modele)` rend (glb, nom de la chaîne, résumé du dos) : le modèle est en place sous `glb`.
    `vues(glb, dossier_des_vues)` rend les images à montrer au contrôle (l'image de référence puis les vues).
    `fichiers(glb)` : tout ce qu'un essai pose dans `dossier` et que la suite relira (modèle, restes du dos, image
    lue par le moteur) ; ils sont gardés dans `essais_3d\\essai_<n>\\` dès qu'un autre essai est lancé, et ceux du
    meilleur essai reprennent leur place à la fin.
    Rend la fiche de la brique : {glb, chaine, modele, dos, alertes, essais, essai_garde, refusee (si la forme gardée est
    refusée)} ; « garde » est déjà pris, sur cette brique, par les sujets bâtis sur un modèle existant. Le premier
    essai en panne fait échouer la brique, comme avant ; un essai suivant en panne est noté,
    et le meilleur des précédents est gardé."""
    d = os.path.join(dossier, "essais_3d")
    shutil.rmtree(d, ignore_errors=True)
    essais, faits, ranges, en_place = [], {}, {}, None

    def ranger():
        """L'essai en place est mis de côté (une fois) : un autre essai, ou le meilleur, va prendre sa place."""
        if en_place is not None and en_place not in ranges:
            ranges[en_place] = _copier(fichiers(faits[en_place][0]), dossier, os.path.join(d, f"essai_{en_place}"))

    for n, modele in enumerate(moteurs, 1):
        ranger()
        if annoncer:
            annoncer(f"essai {n} sur {len(moteurs)} ({registre.entree(modele).get('nom') or modele})"
                     + (f", avec un autre moteur (essai {n - 1} refusé : {pourquoi_refuse(essais[-1])})" if essais else ""))
        en_place_avant, en_place = en_place, None  # le moteur efface le modèle en place dès qu'il a la carte
        try:
            glb, chaine, dos = fabriquer(modele)
        except (Annule, Interrompu):
            raise
        except Exception as e:
            if en_place_avant is None and not faits:
                raise
            essais.append({"essai": n, "modele": modele, "ok": False, "refuse": True, "note": None, "mineurs": [],
                           "erreur": f"{type(e).__name__} : {e}"[:300], "defauts": [], "controle": "essai en panne"})
            continue
        faits[n], en_place = (glb, chaine, dos), n
        d_vues = os.path.join(d, f"essai_{n}", "vues")
        images = [f for f in vues(glb, d_vues) if f and os.path.isfile(f)]
        planche = os.path.join(d_vues, "miniature.png")
        essais.append(dict(juger_forme(p, cle, glb, images, dos, description, n, len(moteurs), demande), essai=n,
                           modele=modele, chaine=chaine, vues=planche if os.path.isfile(planche) else ""))
        if essais[-1]["ok"]:
            break
    garde = max(essais, key=_rang_forme)
    if garde["essai"] != en_place:  # le meilleur n'est pas le dernier fabriqué : ses fichiers reprennent leur place
        ranger()
        for f in fichiers(faits[garde["essai"]][0]):
            if os.path.isfile(f):
                os.remove(f)
        garde_d = os.path.join(d, f"essai_{garde['essai']}")
        _copier([os.path.join(garde_d, r) for r in ranges[garde["essai"]]], garde_d, dossier)
    glb, chaine, dos = faits[garde["essai"]]
    fiche = {"glb": glb, "chaine": chaine, "modele": garde["modele"], "dos": dos,
             "alertes": list((dos or {}).get("alertes") or []), "essais": essais, "essai_garde": garde["essai"]}
    graves = [x for x in garde["defauts"] if x not in garde["mineurs"]]
    quoi = (" ; ".join(graves or garde["defauts"]) or f"note {garde['note']}/10")[:300]
    if garde["refuse"]:
        fiche["refusee"] = f"forme 3D refusée après {len(essais)} essai{'s' if len(essais) > 1 else ''} ({quoi})"
    elif garde.get("mauvaise") or garde.get("peinture"):
        # Rien n'est retenu, mais rien n'est caché : jonathan le lit sur la demande, la page du sujet et la Galerie.
        note = "" if garde.get("note") is None else f"{garde['note']}/10, "
        fiche["a_revoir"] = (("forme" if garde.get("mauvaise") else "peinture du modèle")
                             + f" à revoir d'après le contrôle par vision ({note}{len(essais)} essai"
                             + f"{'s' if len(essais) > 1 else ''} : {quoi})")
        fiche["alertes"].append(fiche["a_revoir"])
    return fiche


def resume(brique):
    """Une ligne pour la Galerie : « Image : 3 essais (4/10, bords, 8/10), essai 3 gardé »."""
    essais = (brique or {}).get("essais") or []
    if not essais:
        return ""
    notes = ", ".join(("bords" if not e.get("bords_ok", True) else f"{e['note']}/10" if e.get("note") is not None
                       else "non noté") for e in essais)
    texte = f"Image : {len(essais)} essai{'s' if len(essais) > 1 else ''} ({notes})"
    if len(essais) > 1:
        texte += f", essai {brique.get('garde')} gardé"
    return texte + (" · refusée" if brique.get("refusee") else "")


def resume_forme(brique):
    """La même ligne pour la forme 3D, seulement quand il y a quelque chose à dire (plusieurs essais, ou forme
    refusée) : « 3D : 2 essais (SPAR3D 3/10, Hybride 8/10), essai 2 gardé »."""
    essais = (brique or {}).get("essais") or []
    if not essais or (len(essais) == 1 and not brique.get("refusee") and not brique.get("a_revoir")):
        return ""
    def un(e):
        nom = str((registre.tous().get(e.get("modele")) or {}).get("nom") or e.get("modele") or "?").split(" (")[0]
        return nom + " " + ("en panne" if e.get("erreur") else f"{e['note']}/10" if e.get("note") is not None
                            else "refusé" if e.get("refuse") else "non noté")
    texte = f"3D : {len(essais)} essai{'s' if len(essais) > 1 else ''} ({', '.join(un(e) for e in essais)})"
    if len(essais) > 1:
        texte += f", essai {brique.get('essai_garde')} gardé"
    return texte + (" · refusée" if brique.get("refusee") else " · à revoir" if brique.get("a_revoir") else "")


def resume_sujet(etapes):
    """La ligne de la Galerie pour un sujet : l'image, puis la forme 3D si elle a été reprise ou refusée."""
    return " · ".join(x for x in (resume(etapes.get("image")), resume_forme(etapes.get("3d"))) if x)


# ------------------------------------------------------------------ les textures de sol (02/12)
# Essais du PC du 02/12 : Z-Image donnait des textures floues et ternes ; Qwen des scènes en vue isométrique, avec des
# dalles en losange, des arbres, des rochers posés et même des personnages. Chaque texture est donc regardée (mesures
# sans IA, puis contrôle par vision sur la texture et sa répétition 3 × 3) et refaite avec une autre graine et des
# consignes tirées de ses défauts, ESSAIS_MAX essais au plus. Le meilleur essai est gardé, tous restent visibles.
GRAVITE_SOL = (
    "C'est une TEXTURE de sol ou de mur, pas une créature : ignore les règles sur les membres, la pose et la tête. "
    "Une bonne texture est vue strictement du dessus (de face pour un mur), sans perspective ; une seule matière "
    "remplit toute l'image de façon régulière ; elle est nette, aux couleurs franches, dans un style peint à la main. "
    "Commence chaque défaut par [BLOQUANT] ou par [MINEUR]. [BLOQUANT] : perspective, vue isométrique, en biais ou "
    "en plongée, dalles en losange, horizon ; scène ou paysage ; objet posé (arbre, buisson, rocher isolé, "
    "personnage, bâtiment) ; ombre portée ; plusieurs matières qui se partagent l'image ; mauvaise matière ; image "
    "floue, délavée ou presque unie ; couture, bande floue ou dédoublement visible sur la répétition 3 × 3. "
    "[MINEUR] : tout le reste (motif un peu répétitif, nuance de couleur, détail).")
MOTS_BLOQUANTS_SOL = ("perspective", "isométri", "isometri", "en biais", "plongée", "losange", "horizon", "scène",
                      "scene", "paysage", "objet", "arbre", "buisson", "rocher isolé", "personnage", "bâtiment",
                      "ombre portée", "plusieurs matières", "mauvaise matière", "flou", "délav", "delav", "unie",
                      "couture", "dédoubl", "dedoubl")
CORRECTIONS_SOL = (
    # Sans « square grid layout » (02/12 : il changeait une herbe en dallage).
    (("perspective", "isométri", "isometri", "biais", "plongée", "losange", "horizon"),
     "strictly top-down orthographic view, flat surface parallel to the picture plane"),
    (("scène", "scene", "paysage", "objet", "arbre", "buisson", "rocher", "personnage", "bâtiment"),
     "only the surface material itself, uniform coverage edge to edge"),
    (("ombre",), "flat even lighting"),
    (("flou", "délav", "delav", "unie", "terne", "pâle"), "crisp sharp details, clear saturated colors, strong contrast"),
    (("plusieurs matières", "mauvaise matière"), "one single material over the whole picture"),
)


def juger_texture(p, cle, texture, apercu, description, essai, maxi, demande=""):
    """Un essai de texture : netteté et contraste mesurés (sans IA), puis contrôle par vision de la texture et de sa
    répétition 3 × 3. Rend {ok, note, defauts, mineurs, mesures, controle}."""
    m = controle.texture(texture)
    if simulation.active():
        # L'image simulée est un dégradé lisse avec un disque : toujours « floue ». En simulation, les mesures sont
        # notées sans refuser (tests/test_textures.py les vérifie sur de vraies images de test).
        m = dict(m, ok=True, alertes=[])
    contexte = (f"Résultat de l'Atelier IA : texture de sol répétable (essai {essai} sur {maxi}). Images montrées : "
                "la texture, puis la même répétée 3 × 3 pour chercher les coutures. " + GRAVITE_SOL + " "
                + vision.regles_du_projet(p, "sol", [texture])).strip()
    reglage = vision.reglages()["controle"]
    if reglage == "desactive":
        v = {"fait": False, "raison": "contrôle par vision désactivé dans les réglages"}
    else:
        v = vision.controler(p, cle, [texture, apercu], description, contexte, demande, reglage, force=True,
                             direct=_local_direct)
    bon, note, bloquants, inconnus, mineurs, _ = _verdict(v, MOTS_BLOQUANTS_SOL)
    return {"ok": bool(m["ok"] and bon), "note": note, "mesures": m["mesures"],
            "defauts": list(m["alertes"]) + bloquants + inconnus + mineurs, "mineurs": mineurs,
            "controle": (f"vision ({v.get('fournisseur') or reglage})" if v.get("fait")
                         else "mesures seulement : " + str(v.get("raison") or "vision indisponible"))}


def consignes_sol(defauts):
    texte = " ".join(str(d) for d in defauts).lower()
    return [bloc for mots, bloc in CORRECTIONS_SOL if any(m in texte for m in mots)]


def texture_de_sol(fabriquer, base, p, cle, description, demande="", essais_max=None, annoncer=None):
    """Fabrique une texture avec la boucle. `fabriquer(essai, consignes, base_essai)` pose `base_essai`.png (et sa
    normale, son aperçu 3 × 3, son image brute) et rend la graine. Le meilleur essai est copié sous `base` ; tous
    restent dans le sous-dossier « essais » (la Galerie ne liste que le dossier des textures : un essai n'y apparaît
    pas comme une texture de plus). Rend {graine, essais, garde, refusee (si aucun essai n'est accepté)}."""
    maxi = max(1, int(essais_max or ESSAIS_MAX))
    d = os.path.join(os.path.dirname(base), "essais")
    os.makedirs(d, exist_ok=True)
    essais, ajout = [], []
    for n in range(1, maxi + 1):
        if annoncer:
            annoncer(f"essai {n} sur {maxi}" + (f" (essai {n - 1} refusé : {pourquoi_refuse(essais[-1])})" if essais else ""))
        b = os.path.join(d, f"{os.path.basename(base)}_essai{n}")
        graine = fabriquer(n, list(ajout), b)
        essai = dict(juger_texture(p, cle, b + ".png", b + "_3x3.png", description, n, maxi, demande), essai=n,
                     graine=graine, fichier=b + ".png", consignes=list(ajout))
        essais.append(essai)
        if essai["ok"]:
            break
        graves = [x for x in essai["defauts"] if x not in essai.get("mineurs", ())]
        ajout = ajout + [c for c in consignes_sol(graves) if c not in ajout]
    garde = max(essais, key=_rang_texture)
    for suffixe in (".png", "_normale.png", "_3x3.png", "_brut.png"):
        src = os.path.splitext(garde["fichier"])[0] + suffixe
        if os.path.isfile(src):
            shutil.copy(src, base + suffixe)
    fiche = {"graine": garde["graine"], "essais": essais, "garde": garde["essai"]}
    if not garde["ok"]:
        graves = [x for x in garde["defauts"] if x not in garde.get("mineurs", ())]
        fiche["refusee"] = (f"texture refusée après {len(essais)} essai{'s' if len(essais) > 1 else ''} ("
                            + ((" ; ".join(graves or garde["defauts"]) or f"note {garde['note']}/10")[:300]) + ")")
    return fiche


def _rang_texture(essai):
    return (essai["ok"], essai["note"] if essai["note"] is not None else NOTE_MIN,
            (essai.get("mesures") or {}).get("nettete", 0), -essai["essai"])
