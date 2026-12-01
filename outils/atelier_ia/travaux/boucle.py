"""Boucle « contrôler, corriger, recontrôler » (SUIVI P-129), première étape : l'image de référence d'un sujet.

Demande de jonathan (01/12) : « on se sert bien des découpages et des contrôles auto pour revoir l'image et la 3D
avant de dire que c'est fini ? ». Avant, le contrôle signalait sans rien corriger. Ici, l'image de référence d'un
sujet Tout-en-un est regardée AVANT la 3D :
  1. ses bords, sans IA (noyau/controle.bords, P-128) : cadre, décor, sol, sujet coupé ;
  2. le contrôle par vision (API ou modèle local, selon le réglage ; rien si le contrôle est désactivé), qui dit
     aussi si le sujet est le bon (espèce) et classe chaque défaut : bloquant pour la 3D, ou mineur.
Si elle a un défaut bloquant (ou une note trop basse), une nouvelle image est faite avec une autre graine et des consignes tirées des défauts, trois
essais au plus. Le meilleur essai est gardé, tous restent visibles (page du sujet, Galerie). Une image encore
refusée après les essais ne part pas en 3D toute seule : c'est à jonathan de le dire.

Le contrôle ne valide rien : seul jonathan valide, depuis la Galerie."""
import os
import shutil

from noyau import controle, vision
from noyau.config import C

ESSAIS_MAX = max(1, int(C.get("boucle_essais", 3)))
NOTE_MIN = int(C.get("boucle_note_min", 6))  # sous cette note du contrôle par vision, l'image est refaite
# … sauf si le contrôle n'a trouvé que des défauts mineurs : alors la note peut descendre jusqu'ici.
NOTE_MIN_MINEUR = int(C.get("boucle_note_min_mineur", 4))

# Défauts bloquants et défauts mineurs (demande du fil du PC après V54, 01/12 : la boucle refusait 10 images sur 10
# pour des ailes ouvertes au lieu de repliées ou une ombre légère, alors que 8 étaient bonnes pour la 3D). Le
# contrôleur classe lui-même chaque défaut ; un défaut qu'il n'a pas classé l'est par ses mots, sinon par la note.
BLOQUANT, MINEUR = "[BLOQUANT]", "[MINEUR]"
GRAVITE = (
    "Regarde d'abord si l'image montre bien le sujet demandé (la bonne espèce d'animal, le bon objet) : sinon écris "
    "le défaut « mauvaise espèce » ou « mauvais sujet ». Commence chaque défaut par [BLOQUANT] ou par [MINEUR]. "
    "[BLOQUANT] : ce qui empêche de fabriquer un bon modèle 3D depuis cette image (cadre, décor, sol ou ombre portée "
    "marquée ; sujet coupé ou pas entier ; plusieurs sujets ; texte ; membre en trop, en moins ou fondu dans un "
    "autre ; mauvaise espèce ou mauvais sujet). [MINEUR] : tout le reste (pose différente de la demande, ailes "
    "ouvertes au lieu de repliées, ombre légère, détail de forme ou de couleur, style).")
MOTS_BLOQUANTS = ("cadre", "décor", "decor", "paysage", "arrière-plan", "sol ", "coupé", "tronqu", "hors cadre",
                  "pas entier", "incomplet", "plusieurs", "en double", "deux sujets", "second sujet", "texte",
                  "filigrane", "logo", "en trop", "en moins", "manquant", "fondu", "mauvaise espèce", "mauvais sujet",
                  "pas le sujet", "n'est pas un", "au lieu d'un")


def gravite(defaut):
    """(gravité, texte sans marque) d'un défaut du contrôle par vision : « bloquant », « mineur » ou « inconnu »
    (ni marque ni mot connu : c'est la note qui tranche, comme avant)."""
    texte = str(defaut).strip()
    for marque, nom in ((BLOQUANT, "bloquant"), (MINEUR, "mineur")):
        if texte.upper().startswith(marque):
            return nom, texte[len(marque):].lstrip(" :-·")
    bas = texte.lower() + " "
    return ("bloquant" if any(m in bas for m in MOTS_BLOQUANTS) else "inconnu"), texte

# Défaut trouvé (mots français du contrôle) -> consigne ajoutée au prompt de l'essai suivant. Les consignes sont des
# blocs fixes, comme le reste des prompts de l'Atelier : jamais le texte libre du contrôleur.
CORRECTIONS = (
    (("cadre", "bord", "décor", "decor", "sol", "ombre", "fond", "arrière-plan", "paysage"),
     "isolated on a plain pure white background, no frame, no border, no scenery, no ground, no cast shadow"),
    (("coupé", "coupe", "tronqu", "hors cadre", "hors champ", "touche le bord", "pas entier", "incomplet"),
     "the whole subject fully inside the picture with a wide empty margin around it"),
    (("patte", "jambe", "bras", "main", "doigt", "membre", "anatomi", "tête", "tete", "queue", "œil", "oeil", "yeux",
      "oreille", "aile", "corne", "bois", "museau", "bec"),
     "correct anatomy, the right number of limbs, well-formed head, eyes and paws"),
    (("flou", "bruit", "artefact", "pixel", "baveu", "brouill"), "sharp clean details, clean shapes"),
    (("texte", "lettre", "filigrane", "signature", "logo", "écrit"), "no text, no letters, no watermark"),
    (("plusieurs", "en double", "deux sujets", "second sujet", "autre animal", "autre personnage"),
     "one single subject alone"),
)


def consignes(defauts):
    """Consignes (blocs anglais fixes) à ajouter au prompt pour corriger ces défauts, sans doublon, dans l'ordre."""
    texte = " ".join(str(d) for d in defauts).lower()
    return [bloc for mots, bloc in CORRECTIONS if any(m in texte for m in mots)]


def _local_direct(images, description, contexte):
    """Le modèle local regarde tout de suite (la boucle attend son verdict), au lieu d'une demande dans la file."""
    from . import controle_vision
    ident, fiche = vision.modele_local()
    if not ident:
        raise RuntimeError(str(fiche))
    return controle_vision.regarder_direct(fiche, images, description, contexte)


def juger_image(p, cle, image, description, essai, demande=""):
    """Un essai d'image de référence : bords (sans IA) puis contrôle par vision. Rend la fiche de l'essai :
    {ok, bords_ok, bords, note, defauts, mineurs, controle}. `note` vaut None quand la vision n'a pas regardé.
    `defauts` : tout ce qui est signalé, les bloquants d'abord ; `mineurs` : ceux qui n'empêchent pas la 3D.
    L'image est refusée pour ses bords, pour un défaut bloquant, ou pour une note trop basse (sous NOTE_MIN si un
    défaut n'est pas classé, sous NOTE_MIN_MINEUR s'il n'y a que des défauts mineurs)."""
    b = controle.bords(image)
    contexte = ("Résultat de l'Atelier IA : image de référence d'un sujet, qui servira à fabriquer son modèle 3D "
                f"(essai {essai} sur {ESSAIS_MAX}). Le sujet doit être seul, entier et bien détaché sur un fond blanc "
                "uni, sans sol, sans décor, sans cadre et sans ombre portée. " + GRAVITE + " "
                + vision.regles_du_projet(p, "image", [image])).strip()
    reglage = vision.reglages()["controle"]
    if reglage == "desactive":
        v = {"fait": False, "raison": "contrôle par vision désactivé dans les réglages"}
    else:
        v = vision.controler(p, cle, [image], description, contexte, demande, reglage, force=True,
                             direct=_local_direct)
    vu = bool(v.get("fait"))
    note = v.get("note") if vu else None
    classes = [gravite(d) for d in (v.get("defauts") or [])] if vu else []
    bloquants = [d for g, d in classes if g == "bloquant"]
    inconnus = [d for g, d in classes if g == "inconnu"]
    mineurs = [d for g, d in classes if g == "mineur"]
    if not vu:
        bon = True
    elif bloquants:
        bon = False
    elif inconnus or not mineurs:  # pas classé, ou aucun défaut : le verdict et la note du contrôleur, comme avant
        bon = v.get("ok") is not False and (note is None or note >= NOTE_MIN)
    else:  # seulement des défauts mineurs : ils n'empêchent pas la 3D, même si le contrôleur a dit « pas ok »
        bon = note is None or note >= NOTE_MIN_MINEUR
    return {"ok": bool(b["ok"] and bon), "bords_ok": bool(b["ok"]), "bords": b["mesures"], "note": note,
            "defauts": list(b["alertes"]) + bloquants + inconnus + mineurs, "mineurs": mineurs,
            "controle": (f"vision ({v.get('fournisseur') or reglage})" if vu
                         else "bords seulement : " + str(v.get("raison") or "vision indisponible"))}


def _rang(essai):
    """Le meilleur essai : accepté, puis bords propres, puis la meilleure note ; à égalité, le premier."""
    return (essai["ok"], essai["bords_ok"], essai["note"] if essai["note"] is not None else NOTE_MIN, -essai["essai"])


def image_de_reference(fabriquer, dossier, reference, p, cle, description, demande="", essais_max=None,
                       annoncer=None):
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
            annoncer(f"essai {n} sur {maxi}" + (" (corrigé d'après le contrôle)" if ajout else ""))
        img, graine = fabriquer(n, ajout)
        fichier = os.path.join(d, f"essai_{n}.png")
        img.save(fichier)
        essai = dict(juger_image(p, cle, fichier, description, n, demande), essai=n, graine=graine, fichier=fichier,
                     consignes=list(ajout))
        essais.append(essai)
        if essai["ok"]:
            break
        # Les consignes s'ajoutent d'un essai à l'autre : un défaut corrigé ne doit pas revenir. Les défauts mineurs
        # n'en donnent pas : une consigne de plus pour une ombre légère ferait bouger ce qui était bon.
        graves = [x for x in essai["defauts"] if x not in essai.get("mineurs", ())]
        ajout = ajout + [c for c in consignes(graves) if c not in ajout]
    garde = max(essais, key=_rang)
    shutil.copy(garde["fichier"], reference)
    fiche = {"graine": garde["graine"], "essais": essais, "garde": garde["essai"]}
    if not garde["ok"]:
        graves = [x for x in garde["defauts"] if x not in garde.get("mineurs", ())]
        fiche["refusee"] = (f"image de référence refusée après {len(essais)} essai{'s' if len(essais) > 1 else ''} ("
                            + ((" ; ".join(graves or garde["defauts"]) or f"note {garde['note']}/10")[:300]) + ")")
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
