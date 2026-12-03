"""Outils sur un fichier .glb, sans Blender ni carte graphique (trouvailles du 03/12, tirées des squelettes refaits
sur un autre outil : un modèle déjà rigué s'importait minuscule, et un socle plat suivait les jambes).

  maillage_seul : retire le squelette, les animations et les poids ; le modèle garde sa forme, ses matériaux et ses
                  textures, et retrouve sa vraie taille (`hauteur_m` le met à une hauteur voulue).
  sans_socle    : retire un morceau plat et isolé tout en bas du modèle.
  mesurer       : triangles, os, animations, morceaux, boîte et hauteur du modèle tel qu'il sera vu.

Un fichier compressé (Draco, meshopt) est refusé pour ce qui lit la géométrie : la raison est dite."""
import json
import struct

import numpy as np

_COMPOSANTES = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
_NOMBRE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
_COMPRESSIONS = ("KHR_draco_mesh_compression", "EXT_meshopt_compression")


def lire(fichier):
    """(json, binaire) d'un .glb."""
    with open(fichier, "rb") as f:
        tete = f.read(12)
        if len(tete) < 12 or tete[:4] != b"glTF":
            raise ValueError(f"ce fichier n'est pas un modèle .glb ({fichier})")
        g, binaire = None, bytearray()
        while True:
            t = f.read(8)
            if len(t) < 8:
                break
            taille, genre = struct.unpack("<II", t)
            bloc = f.read(taille)
            if genre == 0x4E4F534A:
                g = json.loads(bloc.decode("utf-8"))
            elif genre == 0x004E4942 and not binaire:
                binaire = bytearray(bloc)
    if g is None:
        raise ValueError(f"modèle .glb sans description ({fichier})")
    return g, binaire


def ecrire(fichier, g, binaire):
    texte = json.dumps(g, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    texte += b" " * (-len(texte) % 4)
    binaire = bytes(binaire) + b"\0" * (-len(binaire) % 4)
    if g.get("buffers"):
        g["buffers"][0]["byteLength"] = len(binaire)
        texte = json.dumps(g, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        texte += b" " * (-len(texte) % 4)
    total = 12 + 8 + len(texte) + (8 + len(binaire) if binaire else 0)
    with open(fichier, "wb") as f:
        f.write(b"glTF" + struct.pack("<II", 2, total) + struct.pack("<II", len(texte), 0x4E4F534A) + texte)
        if binaire:
            f.write(struct.pack("<II", len(binaire), 0x004E4942) + binaire)


def _compresse(g):
    return [x for x in _COMPRESSIONS if x in (g.get("extensionsRequired") or [])]


def _accesseur(g, binaire, i):
    """Tableau numpy (n, composantes) d'un accesseur ordinaire."""
    a = g["accessors"][i]
    if "bufferView" not in a or a.get("sparse"):
        raise ValueError("géométrie écrite d'une façon que cet outil ne lit pas (accesseur creux)")
    v = g["bufferViews"][a["bufferView"]]
    n, lettre = _NOMBRE[a["type"]], _COMPOSANTES[a["componentType"]]
    brut = np.dtype("<" + lettre)
    debut = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    pas = v.get("byteStride") or brut.itemsize * n
    if pas == brut.itemsize * n:
        return np.frombuffer(binaire, brut, a["count"] * n, debut).reshape(a["count"], n)
    lignes = np.frombuffer(binaire, np.uint8, (a["count"] - 1) * pas + brut.itemsize * n, debut)
    idx = (np.arange(a["count"])[:, None] * pas + np.arange(brut.itemsize * n)[None, :]).ravel()
    return lignes[idx].view(brut).reshape(a["count"], n)


def _matrice(n):
    if "matrix" in n:
        return np.array(n["matrix"], dtype=float).reshape(4, 4).T
    m = np.eye(4)
    x, y, z, w = n.get("rotation", [0, 0, 0, 1])
    r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    m[:3, :3] = r * np.array(n.get("scale", [1, 1, 1]), dtype=float)[None, :]
    m[:3, 3] = n.get("translation", [0, 0, 0])
    return m


def _maillages_places(g):
    """[(indice du maillage, matrice du monde)] en suivant la scène. Un maillage qui a un squelette n'est pas placé
    par ses nœuds (c'est le squelette qui le place) : sa matrice est l'identité."""
    noeuds = g.get("nodes", [])
    scenes = g.get("scenes") or [{"nodes": list(range(len(noeuds)))}]
    out = []

    def suivre(i, parent):
        n = noeuds[i]
        m = parent @ _matrice(n)
        if "mesh" in n:
            out.append((n["mesh"], np.eye(4) if "skin" in n else m))
        for e in n.get("children", []):
            suivre(e, m)
    for i in scenes[g.get("scene", 0) if g.get("scene", 0) < len(scenes) else 0].get("nodes", []):
        suivre(i, np.eye(4))
    return out


def _points_du_monde(g, binaire):
    """Par primitive : (maillage, primitive, positions du monde (n, 3), indices (t, 3))."""
    out = []
    for im, mat in _maillages_places(g):
        for ip, prim in enumerate(g["meshes"][im].get("primitives", [])):
            if prim.get("mode", 4) != 4 or "POSITION" not in prim.get("attributes", {}):
                continue
            p = _accesseur(g, binaire, prim["attributes"]["POSITION"]).astype(float)
            p = p @ mat[:3, :3].T + mat[:3, 3]
            ind = (_accesseur(g, binaire, prim["indices"]).astype(np.int64).ravel() if "indices" in prim
                   else np.arange(len(p), dtype=np.int64))
            out.append((im, ip, p, ind[:len(ind) // 3 * 3].reshape(-1, 3)))
    return out


def mesurer(fichier):
    """Ce que contient le modèle, et sa taille telle qu'il sera vu (l'axe Y est la hauteur, comme dans un .glb)."""
    g, binaire = lire(fichier)
    r = {"triangles": 0, "os": sum(len(s.get("joints", [])) for s in g.get("skins", [])),
         "animations": len(g.get("animations", [])), "materiaux": len(g.get("materials", [])),
         "textures": len(g.get("images", []))}
    if _compresse(g):
        return dict(r, compression=_compresse(g), lisible=False)
    prims = _points_du_monde(g, binaire)
    if not prims:
        return dict(r, lisible=True, hauteur_m=0.0, boite=None)
    # Seuls les points pris dans un triangle comptent : un point laissé sans triangle (socle retiré) ne se voit pas.
    tout = np.vstack([p[np.unique(t)] if len(t) else p[:0] for _, _, p, t in prims])
    if not len(tout):
        return dict(r, lisible=True, hauteur_m=0.0, boite=None)
    mini, maxi = tout.min(0), tout.max(0)
    r["triangles"] = int(sum(len(t) for _, _, _, t in prims))
    return dict(r, lisible=True, hauteur_m=round(float(maxi[1] - mini[1]), 4),
                boite={"min": [round(float(x), 4) for x in mini], "max": [round(float(x), 4) for x in maxi]})


def _morceaux(p, tri):
    """Étiquette de morceau par triangle : deux triangles sont du même morceau s'ils partagent un point (les points
    posés au même endroit comptent pour un seul, les modèles étant coupés aux coutures de texture)."""
    _, uniq = np.unique(np.round(p, 5), axis=0, return_inverse=True)
    t = uniq.ravel()[tri]
    parent = np.arange(int(t.max()) + 1 if len(t) else 0)

    def racine(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    for a, b, c in t:
        ra, rb, rc = racine(a), racine(b), racine(c)
        m = min(ra, rb, rc)
        parent[ra] = parent[rb] = parent[rc] = m
    return np.array([racine(a) for a in t[:, 0]]) if len(t) else np.zeros(0, dtype=np.int64)


def socles(g, binaire, hauteur_max=0.06, largeur_min=0.25, part_max=0.2):
    """Les morceaux qui ressemblent à un socle : plats (moins de `hauteur_max` de la hauteur du modèle), posés tout
    en bas, assez larges (au moins `largeur_min` de la largeur du modèle) et petits en triangles (au plus `part_max`
    du modèle : le corps n'est jamais pris). Rend [(maillage, primitive, masque des triangles, nombre)]."""
    prims = _points_du_monde(g, binaire)
    if not prims:
        return []
    tout = np.vstack([p[np.unique(t)] if len(t) else p[:0] for _, _, p, t in prims])
    if not len(tout):
        return []
    bas, haut = tout[:, 1].min(), tout[:, 1].max()
    h = max(haut - bas, 1e-9)
    largeur = max(np.ptp(tout[:, 0]), np.ptp(tout[:, 2]), 1e-9)
    total = sum(len(t) for _, _, _, t in prims)
    out = []
    for im, ip, p, tri in prims:
        if not len(tri):
            continue
        etiquettes = _morceaux(p, tri)
        masque = np.zeros(len(tri), dtype=bool)
        for e in np.unique(etiquettes):
            m = etiquettes == e
            pts = p[np.unique(tri[m])]
            if m.sum() == len(tri) and len(prims) == 1:
                continue  # le modèle n'a qu'un morceau : ce n'est pas un socle
            plat = np.ptp(pts[:, 1]) <= hauteur_max * h
            en_bas = pts[:, 1].max() <= bas + hauteur_max * h * 1.5
            large = max(np.ptp(pts[:, 0]), np.ptp(pts[:, 2])) >= largeur_min * largeur
            if plat and en_bas and large and m.sum() <= part_max * total:
                masque |= m
        if masque.any():
            out.append((im, ip, masque, int(masque.sum())))
    return out


def _ajouter_indices(g, binaire, indices):
    binaire.extend(b"\0" * (-len(binaire) % 4))
    donnees = np.asarray(indices, dtype="<u4").tobytes()
    g["bufferViews"].append({"buffer": 0, "byteOffset": len(binaire), "byteLength": len(donnees), "target": 34963})
    binaire.extend(donnees)
    g["accessors"].append({"bufferView": len(g["bufferViews"]) - 1, "componentType": 5125, "count": len(indices),
                           "type": "SCALAR"})
    return len(g["accessors"]) - 1


def traiter(source, sortie, maillage_seul=False, sans_socle=False, hauteur_m=0.0, seuils=None):
    """Écrit `sortie` à partir de `source` (jamais sur place) et rend le bilan : ce qui a été retiré, et les mesures
    avant et après."""
    if not (maillage_seul or sans_socle or hauteur_m):
        raise ValueError("rien à faire : maillage_seul, sans_socle ou hauteur_m")
    g, binaire = lire(source)
    avant = mesurer(source)
    bilan = {"source": source, "sortie": sortie, "avant": avant}
    if (sans_socle or hauteur_m) and _compresse(g):
        raise ValueError("modèle compressé (" + ", ".join(_compresse(g)) + ") : cet outil ne lit pas sa géométrie")
    if maillage_seul:
        retires = {"os": avant["os"], "animations": avant["animations"], "poids": 0}
        g.pop("skins", None)
        g.pop("animations", None)
        for n in g.get("nodes", []):
            n.pop("skin", None)
        for m in g.get("meshes", []):
            for prim in m.get("primitives", []):
                for cle in [k for k in prim.get("attributes", {}) if k.startswith(("JOINTS_", "WEIGHTS_"))]:
                    del prim["attributes"][cle]
                    retires["poids"] += 1
        bilan["retires"] = retires
    if sans_socle:
        n = 0
        for im, ip, masque, combien in socles(g, binaire, **(seuils or {})):
            prim = g["meshes"][im]["primitives"][ip]
            p_n = g["accessors"][prim["attributes"]["POSITION"]]["count"]
            tri = (_accesseur(g, binaire, prim["indices"]).astype(np.int64).ravel() if "indices" in prim
                   else np.arange(p_n, dtype=np.int64))
            tri = tri[:len(tri) // 3 * 3].reshape(-1, 3)
            prim["indices"] = _ajouter_indices(g, binaire, tri[~masque].ravel())
            n += combien
        bilan["socle_triangles_retires"] = n
    if hauteur_m:
        if not maillage_seul and avant["os"]:
            raise ValueError("hauteur_m : seulement avec maillage_seul pour un modèle qui a un squelette "
                             "(changer la taille d'un modèle animé déforme ses animations)")
        ecrire(sortie, g, binaire)
        actuelle = mesurer(sortie)["hauteur_m"]
        if actuelle > 0:
            g, binaire = lire(sortie)
            k = float(hauteur_m) / actuelle
            scenes = g.get("scenes") or []
            racines = scenes[g.get("scene", 0)]["nodes"] if scenes else list(range(len(g.get("nodes", []))))
            g.setdefault("nodes", []).append({"name": "taille", "scale": [k, k, k], "children": list(racines)})
            if scenes:
                scenes[g.get("scene", 0)]["nodes"] = [len(g["nodes"]) - 1]
            bilan["echelle"] = round(k, 5)
    ecrire(sortie, g, binaire)
    bilan["apres"] = mesurer(sortie)
    return bilan
