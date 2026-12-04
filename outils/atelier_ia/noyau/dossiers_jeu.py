"""Les modèles 3D du jeu dans la Galerie (jonathan, 04/12 : « ajoute aussi tous les autres modèles utilisés dans le
jeu, comme ça on a tout au même endroit »).

L'Atelier MONTRE ces fichiers là où ils sont : rien n'est copié, déplacé ni modifié (lecture seule). Les dossiers
regardés se règlent (GET / PUT /api/galerie/dossiers, « atelier.py dossiers-jeu ») ; au départ : le dossier
« assets » du dépôt du jeu (config.json, « depot_jeu »). Le réglage de ce PC est dans <projets>\\dossiers_jeu.json."""
import os
import time

from .config import C
from .outils import dans
from .stockage import lire_json, modifier_json

FICHIER = os.path.join(C["projets"], "dossiers_jeu.json")
EXTENSIONS = (".glb",)   # ce que la visionneuse de la Galerie sait montrer
MAXI = 5000              # garde-fou : un dossier réglé par erreur sur tout un disque ne bloque pas la Galerie
DUREE_CACHE = 30
_cache = {}


def defaut():
    """Les dossiers de départ : « dossiers_jeu » de config.json s'il y est (une liste de chemins), sinon le dossier
    « assets » du dépôt du jeu."""
    if isinstance(C.get("dossiers_jeu"), list):
        return [str(x) for x in C["dossiers_jeu"]]
    d = os.path.join(C.get("depot_jeu") or "", "assets")
    return [d] if C.get("depot_jeu") and os.path.isdir(d) else []


def dossiers():
    """Les dossiers regardés, dans l'ordre (leur rang sert d'adresse : /externe/<rang>/…)."""
    r = lire_json(FICHIER, None)
    if isinstance(r, dict) and isinstance(r.get("dossiers"), list):
        return [str(x) for x in r["dossiers"]]
    return defaut()


def _pointeur_lfs(f):
    """Un fichier Git LFS pas encore téléchargé n'est qu'un petit texte : ce n'est pas un modèle à montrer."""
    try:
        if os.path.getsize(f) > 1024:
            return False
        with open(f, "rb") as fic:
            return fic.read(7) == b"version"
    except OSError:
        return True


def modeles():
    """[{rang, dossier, rel, chemin, date_s, octets}] : chaque modèle des dossiers regardés (gardé 30 s)."""
    liste = dossiers()
    cle = "|".join(liste)
    vu = _cache.get("modeles")
    if vu and vu[0] == cle and time.time() - vu[1] < DUREE_CACHE:
        return vu[2]
    out = []
    for rang, racine in enumerate(liste):
        if not os.path.isdir(racine):
            continue
        for d, sous, fichiers in os.walk(racine):
            sous[:] = sorted(x for x in sous if not x.startswith("."))
            for f in sorted(fichiers):
                c = os.path.join(d, f)
                if not f.lower().endswith(EXTENSIONS) or _pointeur_lfs(c):
                    continue
                try:
                    out.append({"rang": rang, "dossier": racine, "rel": os.path.relpath(c, racine).replace("\\", "/"),
                                "chemin": c, "date_s": os.path.getmtime(c), "octets": os.path.getsize(c)})
                except OSError:
                    continue
                if len(out) >= MAXI:
                    break
            if len(out) >= MAXI:
                break
    _cache["modeles"] = (cle, time.time(), out)
    return out


def etat():
    """Ce que montre la page des réglages : chaque dossier, s'il existe, et combien de modèles il donne."""
    _cache.clear()
    tous = modeles()
    liste = dossiers()
    return {"dossiers": [{"chemin": d, "existe": os.path.isdir(d), "modeles": sum(1 for m in tous if m["rang"] == i)}
                         for i, d in enumerate(liste)],
            "defaut": defaut(), "regle_ici": lire_json(FICHIER, None) is not None, "modeles": len(tous),
            "lecture_seule": True, "maximum": MAXI}


def regler(liste):
    """Remplace la liste des dossiers. Chacun doit être un chemin complet d'un dossier qui existe ; `None` remet le
    réglage de départ. Rien n'est créé ni modifié dans ces dossiers."""
    if liste is None:
        try:
            os.remove(FICHIER)
        except OSError:
            pass
        return etat()
    if not isinstance(liste, list):
        raise ValueError("dossiers : il faut une liste de chemins de dossiers")
    propres = []
    for d in liste:
        d = os.path.abspath(str(d or "").strip().strip('"'))
        if not os.path.isabs(str(d)) or not os.path.isdir(d):
            raise ValueError(f"dossier introuvable sur ce PC : {d}")
        if os.path.dirname(d) == d:
            raise ValueError(f"un disque entier ne se règle pas ici : choisis un dossier ({d})")
        if not any(os.path.normcase(d) == os.path.normcase(x) for x in propres):
            propres.append(d)
    modifier_json(FICHIER, {}, lambda _: {"dossiers": propres})
    return etat()


def url(chemin):
    """Chemin disque d'un modèle du jeu -> adresse servie (/externe/<rang>/<chemin relatif>), ou ''."""
    from urllib.parse import quote
    c = os.path.abspath(chemin or "")
    for rang, racine in enumerate(dossiers()):
        if dans(c, os.path.abspath(racine)):
            return f"/externe/{rang}/" + quote(os.path.relpath(c, racine).replace("\\", "/"))
    return ""


def chemin(rang, rel):
    """Adresse -> fichier, seulement à l'intérieur du dossier réglé et d'un type montrable ('' sinon)."""
    liste = dossiers()
    try:
        racine = os.path.abspath(liste[int(rang)])
    except (ValueError, IndexError):
        return ""
    c = os.path.abspath(os.path.join(racine, str(rel or "").replace("/", os.sep)))
    if not dans(c, racine) or not c.lower().endswith(EXTENSIONS) or not os.path.isfile(c):
        return ""
    if any(m.startswith(".") for m in os.path.relpath(c, racine).replace("\\", "/").split("/")):
        return ""
    return c
