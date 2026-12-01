"""Axe « avant » de chaque modèle 3D de la Galerie : la rotation (tangage, lacet, en degrés, ordre de model-viewer :
d'abord autour de X, puis autour de Y) qui le fait regarder vers +Z, comme dans le jeu (faune.gd :
rotation.y = atan2(dir.x, dir.z), donc un modèle regarde +Z).

Sources, dans l'ordre :
  1. « manuel »    : corrigé à la main dans la Galerie (boutons ↺ / ↻), nuit_3d\\orientations_manuelles.json ;
  2. « jeu »       : modèle actuel du jeu -> rotation_x / rotation_y de son entrée dans modeles.json ;
  3. « image »     : l'avant mesuré par le script du dos quand il existe (--avant : plan de symétrie du modèle, du
                     côté de la caméra de l'image ; « par » : « symétrie ») ; sinon
                     la silhouette du modèle est calée sur l'image de référence (vue 3/4 avant, comme
                     projeter_texture.py) ; l'avant est le bout de l'axe long tourné vers la caméra de l'image
                     (ou, pour un modèle trapu, la direction de la caméra elle-même, arrondie à 45°) ;
  4. « squelette » : os Head / Neck contre os Tail / Back / Body, faute d'image (le rig automatique s'est
                     parfois posé à l'envers, d'où l'image d'abord) ;
  5. « défaut »    : lacet 0.
Résultat mis en cache dans nuit_3d\\orientations.json ({chemin: {tangage, lacet, source}}).
Usage (venv essais_ia) : orientations.py [--tout]   (--tout : recalcule même ce qui est en cache)"""
import os, sys, json, glob
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from noyau.config import C  # noqa: E402  (chemins de config.json : aucun chemin en dur ici)
from noyau.stockage import ecrire_json  # noqa: E402  (écriture d'un coup : la Galerie lit ces fichiers en même temps)

NUIT = C["nuit"]
JEU = os.path.join(NUIT, "jeu_galerie")
CACHE = os.path.join(NUIT, "orientations.json")
MANUEL = os.path.join(NUIT, "orientations_manuelles.json")


def _lire(f, d):
    try:
        with open(f, encoding="utf-8-sig") as fic:
            return json.load(fic)
    except Exception:
        return d


def _noter(f, valeur):
    """Range UNE orientation dans le cache en relisant le fichier juste avant : deux calculs lancés en même temps
    (un nouveau modèle de l'Atelier pendant le calcul de fond de la Galerie) ne s'effacent pas l'un l'autre."""
    cache = _lire(CACHE, {})
    if valeur is None:
        cache.pop(f, None)
    else:
        cache[f] = valeur
    ecrire_json(CACHE, cache, indent=0)
    return cache


def depuis_jeu():
    """{chemin disque: (tangage, lacet)} d'après modeles.json (premier modèle qui utilise le fichier)."""
    out = {}
    for k, v in _lire(os.path.join(JEU, "donnees", "modeles.json"), {}).get("modeles", {}).items():
        if not isinstance(v, dict):
            continue
        for f in v.get("fichiers", []):
            c = os.path.join(JEU, f.replace("res://", "").replace("/", os.sep))
            out.setdefault(c, (float(v.get("rotation_x", 0)), float(v.get("rotation_y", 0))))
    return out


def _lacet_vers(d):
    """Lacet (degrés) qui amène la direction horizontale d=(x, z) sur +Z."""
    return float(np.degrees(-np.arctan2(d[0], d[1])))


def par_squelette(scene):
    pos = {}
    for n in scene.graph.nodes:
        try:
            pos[str(n)] = scene.graph.get(n)[0][:3, 3]
        except Exception:
            pass
    def cherche(*noms):
        for nom in noms:
            for k, p in pos.items():
                if k.lower() == nom:
                    return p
        return None
    tete = cherche("head", "head_end", "neck3", "neck2", "neck1", "neck")
    arriere = cherche("tail1", "tail", "back", "hips", "pelvis", "body")
    if tete is None or arriere is None:
        return None
    d = (tete - arriere)[[0, 2]]
    if np.linalg.norm(d) < 1e-6:
        return None
    return _lacet_vers(d)


def _rot(lacet, tangage):
    cy, sy, cp, sp = np.cos(lacet), np.sin(lacet), np.cos(tangage), np.sin(tangage)
    return np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]]) @ np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])


def par_image(mesh, image, G=160):
    """Cale la silhouette sur l'image (comme projeter_texture.py), puis déduit l'avant."""
    import trimesh
    from PIL import Image
    im = Image.open(image)
    if im.mode == "RGBA":
        A = np.asarray(im)[..., 3] > 127
    else:  # fond blanc
        A = np.asarray(im.convert("RGB")).min(axis=2) < 235
    ys, xs = np.nonzero(A)
    if len(xs) < 50:
        return None
    masque = np.asarray(Image.fromarray(A[ys.min():ys.max() + 1, xs.min():xs.max() + 1].astype(np.uint8) * 255)
                        .resize((G, G))) > 127
    pts, _ = trimesh.sample.sample_surface(mesh, 20000, seed=0)
    pts = pts - (pts.max(0) + pts.min(0)) / 2

    def sil(P):
        u = (P[:, 0] - P[:, 0].min()) / max(np.ptp(P[:, 0]), 1e-6)
        v = (P[:, 1].max() - P[:, 1]) / max(np.ptp(P[:, 1]), 1e-6)
        s = np.zeros((G, G), bool)
        s[np.clip((v * (G - 1)).astype(int), 0, G - 1), np.clip((u * (G - 1)).astype(int), 0, G - 1)] = True
        return s | np.roll(s, 1, 0) | np.roll(s, -1, 0) | np.roll(s, 1, 1) | np.roll(s, -1, 1)
    best = None
    for tg in np.radians([-20, 0, 20]):
        for lc in np.radians(np.arange(0, 360, 7.5)):
            s = sil(pts @ _rot(lc, tg).T)
            iou = (s & masque).sum() / max((s | masque).sum(), 1)
            if best is None or iou > best[0]:
                best = (iou, lc)
    # Caméra de l'image, dans le repère du modèle : la vue regarde -Z après rotation, donc la caméra est en
    # R^T · (0, 0, 1) (horizontalement).
    cam = _rot(best[1], 0).T @ np.array([0, 0, 1.0])
    cam = cam[[0, 2]] / np.linalg.norm(cam[[0, 2]])
    # Axe long horizontal (ACP sur x, z).
    h = pts[:, [0, 2]]
    val, vec = np.linalg.eigh(np.cov(h.T))
    axe = vec[:, 1]
    if val[1] > 1.4 * val[0]:
        avant = axe if axe @ cam > 0 else -axe
        return _lacet_vers(avant), float(best[0])
    l = _lacet_vers(cam)
    return float(round(l / 45.0) * 45.0), float(best[0])


_IMAGES_FORCEES = {}
_AVANTS = {}  # {fichier: lacet} donné avec --avant : l'avant mesuré par le script du dos (plan de symétrie et caméra)


def image_de(f):
    """Image de référence (de préférence détourée) d'un modèle produit (nuit, comparatif, Atelier)."""
    if f in _IMAGES_FORCEES:
        return _IMAGES_FORCEES[f]
    nom = os.path.basename(f)[:-4]
    d = os.path.dirname(f)
    cands = []
    if os.path.basename(d) == "modeles" and os.path.dirname(d) == NUIT:
        cands += [os.path.join(NUIT, "3d", nom, "mesh.glb.rgba.png"),
                  os.path.join(NUIT, "images", "creature", nom + ".png"), os.path.join(NUIT, "images", "decor", nom + ".png")]
    if os.path.basename(d) == "comparatif_3d":
        s = nom.rsplit("_", 1)[0]
        cands += [os.path.join(NUIT, "3d", s, "mesh.glb.rgba.png"), os.path.join(NUIT, "images", "creature", s + ".png")]
    if nom.startswith("atelier_"):
        a = os.path.join(NUIT, "atelier", "modeles", nom)
        cands += [os.path.join(a, "forme.glb.rgba.png"), os.path.join(a, "reference.png")]
    cands += [os.path.join(d, "forme.glb.rgba.png"), os.path.join(d, "reference_rgba.png"), os.path.join(d, "reference.png"),
              os.path.join(os.path.dirname(d), "reference.png")]
    return next((c for c in cands if os.path.exists(c)), None)


def estimer(f, jeu):
    if f in jeu:
        t, l = jeu[f]
        return {"tangage": t, "lacet": l, "source": "jeu"}
    if f in _AVANTS:  # mesuré sur le modèle lui-même, avec la caméra de l'image : plus sûr que la silhouette seule
        return {"tangage": 0.0, "lacet": round(_AVANTS[f], 1), "source": "image", "par": "symétrie"}
    import trimesh
    scene = trimesh.load(f, force="scene")
    # L'image passe avant le squelette : le rig automatique a parfois posé le squelette à l'envers sur le maillage
    # (tête du squelette côté queue : renard, cerf, biche), alors que la silhouette suit le maillage lui-même.
    img = image_de(f)
    if img:
        m = scene.to_geometry() if hasattr(scene, "to_geometry") else scene.dump(concatenate=True)
        r = par_image(m, img)
        if r:
            return {"tangage": 0.0, "lacet": round(r[0], 1), "source": "image", "iou": round(r[1], 2)}
    l = par_squelette(scene)
    if l is not None:
        return {"tangage": 0.0, "lacet": round(l, 1), "source": "squelette"}
    return {"tangage": 0.0, "lacet": 0.0, "source": "défaut"}


def calculer(fichiers, tout=False):
    cache = {} if tout else _lire(CACHE, {})
    jeu = depuis_jeu()
    for f in fichiers:
        if f in cache or not os.path.exists(f):
            continue
        try:
            cache[f] = estimer(f, jeu)
        except Exception as e:
            cache[f] = {"tangage": 0.0, "lacet": 0.0, "source": "défaut", "erreur": str(e)[:200]}
        print(os.path.basename(f), cache[f], flush=True)
        if tout:
            ecrire_json(CACHE, cache, indent=0)
        else:
            cache = _noter(f, cache[f])
    return cache


def toutes():
    """Orientation finale de chaque fichier : correction manuelle si elle existe, sinon le cache."""
    o = _lire(CACHE, {})
    for f, v in _lire(MANUEL, {}).items():
        o[f] = dict(v, source="manuel")
    return o


if __name__ == "__main__":
    if "--fichier" in sys.argv:  # un seul modèle (nouveau modèle de l'Atelier) : orientations.py --fichier x.glb [--image ref.png]
        f = sys.argv[sys.argv.index("--fichier") + 1]
        if "--image" in sys.argv:
            _IMAGES_FORCEES[f] = sys.argv[sys.argv.index("--image") + 1]
        if "--avant" in sys.argv:
            _AVANTS[f] = float(sys.argv[sys.argv.index("--avant") + 1])
        _noter(f, None)
        print(calculer([f]).get(f))
        sys.exit(0)
    fichiers = (glob.glob(os.path.join(NUIT, "modeles", "*.glb")) + glob.glob(os.path.join(NUIT, "comparatif_3d", "*.glb"))
                + glob.glob(os.path.join(NUIT, "atelier", "modeles", "*", "modele*.glb")) + list(depuis_jeu()))
    calculer(sorted(set(fichiers)), "--tout" in sys.argv)
    # Le catalogue des modèles n'est plus réécrit ici : ce script tourne à part, sans le verrou de l'Atelier, et
    # pouvait effacer un modèle ajouté pendant le calcul. La Galerie lit orientations.json directement.
