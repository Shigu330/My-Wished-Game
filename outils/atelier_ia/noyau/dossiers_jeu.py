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
EXTENSIONS = (".glb", ".gltf")   # ce que la visionneuse de la Galerie sait montrer
# Ce qu'un .gltf va chercher à côté de lui (tampons et textures) : servi aussi, dans les mêmes dossiers seulement.
LIES = (".bin", ".png", ".jpg", ".jpeg", ".webp", ".ktx2")
TYPES_MIME = {".glb": "model/gltf-binary", ".gltf": "model/gltf+json", ".bin": "application/octet-stream",
              ".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp", ".ktx2": "image/ktx2"}
IMAGES = (".png", ".jpg", ".jpeg", ".webp")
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


def miniatures():
    """Les dossiers où chercher la vignette d'un modèle du jeu (réglage « miniatures », vide au départ). Les modèles
    du jeu ne passent pas par Blender ici : leurs vignettes sont faites ailleurs, une fois, et la Galerie les
    retrouve par le nom du modèle."""
    r = lire_json(FICHIER, None)
    if isinstance(r, dict) and isinstance(r.get("miniatures"), list):
        return [str(x) for x in r["miniatures"]]
    return [str(x) for x in C.get("miniatures_jeu", [])] if isinstance(C.get("miniatures_jeu"), list) else []


def _cles_de_nom(rel):
    """Les noms sous lesquels la miniature d'un modèle peut être rangée, du plus précis au plus vague : son chemin
    (« monstres/loup.glb » -> « monstres/loup », « monstres_loup », « monstres__loup », « monstres-loup »), puis
    son nom seul (« loup »)."""
    sans = os.path.splitext(rel.replace("\\", "/"))[0].lower()
    return [sans, sans.replace("/", "_"), sans.replace("/", "__"), sans.replace("/", "-"), sans.rsplit("/", 1)[-1]]


def _index_miniatures():
    """{nom en minuscules sans extension: fichier} pour chaque image des dossiers de miniatures (gardé 30 s). Une
    image est inscrite sous son chemin relatif et sous son nom seul ; un nom seul porté par deux images ne sert pas
    (on ne montre pas la vignette d'un autre modèle)."""
    liste = miniatures()
    cle = "|".join(liste)
    vu = _cache.get("miniatures")
    if vu and vu[0] == cle and time.time() - vu[1] < DUREE_CACHE:
        return vu[2]
    index, seuls = {}, {}
    for racine in liste:
        if not os.path.isdir(racine):
            continue
        for d, sous, fichiers in os.walk(racine):
            sous[:] = sorted(x for x in sous if not x.startswith("."))
            for f in sorted(fichiers):
                if not f.lower().endswith(IMAGES):
                    continue
                c = os.path.join(d, f)
                rel = os.path.splitext(os.path.relpath(c, racine).replace("\\", "/"))[0].lower()
                index.setdefault(rel, c)
                seuls.setdefault(rel.rsplit("/", 1)[-1], []).append(c)
            if len(index) >= 4 * MAXI:
                break
    for nom, fichiers in seuls.items():
        if len(fichiers) == 1:
            index.setdefault(nom, fichiers[0])
    _cache["miniatures"] = (cle, time.time(), index)
    return index


def miniature(rel):
    """La vignette du modèle `rel` (chemin relatif dans son dossier du jeu), ou ''."""
    index = _index_miniatures()
    if not index:
        return ""
    for nom in _cles_de_nom(rel):
        if nom in index:
            return index[nom]
    return ""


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
            "miniatures": [{"chemin": d, "existe": os.path.isdir(d)} for d in miniatures()],
            "avec_vignette": sum(1 for m in tous if miniature(m["rel"])),
            "lecture_seule": True, "maximum": MAXI}


def _dossiers_propres(liste, quoi):
    if not isinstance(liste, list):
        raise ValueError(f"{quoi} : il faut une liste de chemins de dossiers")
    propres = []
    for d in liste:
        d = os.path.abspath(str(d or "").strip().strip('"'))
        if not os.path.isabs(str(d)) or not os.path.isdir(d):
            raise ValueError(f"dossier introuvable sur ce PC : {d}")
        if os.path.dirname(d) == d:
            raise ValueError(f"un disque entier ne se règle pas ici : choisis un dossier ({d})")
        if not any(os.path.normcase(d) == os.path.normcase(x) for x in propres):
            propres.append(d)
    return propres


PAREIL = object()


def regler(liste=PAREIL, miniatures_=PAREIL):
    """Remplace la liste des dossiers du jeu, celle des dossiers de miniatures, ou les deux (ce qui n'est pas donné
    ne change pas). Chacun doit être un chemin complet d'un dossier qui existe ; `regler(None)` remet le réglage
    de départ. Rien n'est créé ni modifié dans ces dossiers."""
    if liste is None:
        try:
            os.remove(FICHIER)
        except OSError:
            pass
        return etat()
    nouveau = {}
    if liste is not PAREIL:
        nouveau["dossiers"] = _dossiers_propres(liste, "dossiers")
    if miniatures_ is not PAREIL:
        nouveau["miniatures"] = _dossiers_propres(miniatures_ or [], "miniatures")

    def ecrire(d):
        d = d if isinstance(d, dict) else {}
        d.setdefault("dossiers", dossiers())  # régler seulement les miniatures ne perd pas les dossiers en place
        d.update(nouveau)
        return d
    modifier_json(FICHIER, {}, ecrire)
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
    """Adresse -> fichier, seulement à l'intérieur du dossier réglé et d'un type montrable ('' sinon) : un modèle,
    ou ce qu'un .gltf va chercher à côté de lui (tampon .bin, textures)."""
    liste = dossiers()
    try:
        racine = os.path.abspath(liste[int(rang)])
    except (ValueError, IndexError):
        return ""
    c = os.path.abspath(os.path.join(racine, str(rel or "").replace("/", os.sep)))
    if not dans(c, racine) or not c.lower().endswith(EXTENSIONS + LIES) or not os.path.isfile(c):
        return ""
    if any(m.startswith(".") for m in os.path.relpath(c, racine).replace("\\", "/").split("/")):
        return ""
    return c
