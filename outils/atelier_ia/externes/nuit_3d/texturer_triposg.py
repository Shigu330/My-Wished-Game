"""Donne une texture à un maillage TripoSG (forme seule) en la reprenant d'un modèle SF3D fait de la même image :
1) les deux maillages sont recentrés et mis à la même taille ;
2) le SF3D est calé sur le TripoSG (ICP, essayé depuis les 24 orientations d'un cube, la meilleure gagne) ;
3) le TripoSG est déplié (xatlas) et sa texture est cuite depuis le SF3D calé (pymeshlab, point le plus proche).
Usage (venv essais_ia) : texturer_triposg.py sf3d.glb triposg.glb sortie.glb [triangles=20000] [taille=2048]"""
import os, sys, tempfile, itertools
import numpy as np
import trimesh, pymeshlab, xatlas
from PIL import Image

src_sf3d, src_tri, dst = sys.argv[1], sys.argv[2], sys.argv[3]
cible = int(sys.argv[4]) if len(sys.argv) > 4 else 20000
taille = int(sys.argv[5]) if len(sys.argv) > 5 else 2048
d = tempfile.mkdtemp()


def charger(p):
    s = trimesh.load(p, force="scene")
    return s.to_geometry() if hasattr(s, "to_geometry") else s.dump(concatenate=True)


sf = charger(src_sf3d)
tri = charger(src_tri)


def normaliser(m):
    lo, hi = m.bounds
    c = (lo + hi) / 2
    e = float(np.max(hi - lo))
    return c, e


c_sf, e_sf = normaliser(sf)
c_tr, e_tr = normaliser(tri)
v_sf = (np.asarray(sf.vertices) - c_sf) / e_sf
tri_n = trimesh.Trimesh((np.asarray(tri.vertices) - c_tr) / e_tr, tri.faces, process=False)

# Les 24 rotations du cube (matrices de permutation signées, déterminant +1).
rotations = []
for perm in itertools.permutations(range(3)):
    for signes in itertools.product([1, -1], repeat=3):
        R = np.zeros((3, 3))
        for i in range(3):
            R[i, perm[i]] = signes[i]
        if np.linalg.det(R) > 0:
            rotations.append(R)
pts = trimesh.Trimesh(v_sf, sf.faces, process=False).sample(2000)
nuage = tri_n.sample(6000)


def plus_proches(a, b):
    """Indice et distance² du point de b le plus proche de chaque point de a (par paquets, numpy seul)."""
    idx = np.empty(len(a), int)
    d2 = np.empty(len(a))
    for k in range(0, len(a), 500):
        bloc = a[k:k + 500]
        dist = (bloc ** 2).sum(1)[:, None] - 2 * bloc @ b.T + (b ** 2).sum(1)[None, :]
        idx[k:k + 500] = dist.argmin(1)
        d2[k:k + 500] = dist[np.arange(len(bloc)), idx[k:k + 500]]
    return idx, d2


def similitude(a, b):
    """Rotation, échelle et translation qui envoient a sur b au mieux (Umeyama)."""
    ma, mb = a.mean(0), b.mean(0)
    A, B = a - ma, b - mb
    U, S, Vt = np.linalg.svd(B.T @ A / len(a))
    D = np.eye(3)
    if np.linalg.det(U @ Vt) < 0:
        D[2, 2] = -1
    R = U @ D @ Vt
    s = np.trace(np.diag(S) @ D) / ((A ** 2).sum() / len(a))
    T = np.eye(4)
    T[:3, :3] = s * R
    T[:3, 3] = mb - s * R @ ma
    return T


def icp(a, b, init, iterations=30):
    T = init.copy()
    for _ in range(iterations):
        at = a @ T[:3, :3].T + T[:3, 3]
        idx, _ = plus_proches(at, b)
        T = similitude(a, b[idx])
    at = a @ T[:3, :3].T + T[:3, 3]
    _, d1 = plus_proches(at, b)
    _, d2 = plus_proches(b, at)
    return T, float(np.sqrt(d1).mean() + np.sqrt(d2).mean())  # distance de Chamfer (dans les deux sens)


meilleur = None
for R in rotations:
    init = np.eye(4)
    init[:3, :3] = R
    T, cout = icp(pts, nuage, init)
    if meilleur is None or cout < meilleur[1]:
        meilleur = (T, cout)
M, cout = meilleur
print(f"calage : coût {cout:.4f}")
v_cale = trimesh.transform_points(v_sf, M) * e_tr + c_tr

# Source : le SF3D calé, avec ses UV et sa texture.
mat = sf.visual.material
tex = getattr(mat, "baseColorTexture", None) or getattr(mat, "image", None)
tex.convert("RGB").save(os.path.join(d, "orig.png"))
ms = pymeshlab.MeshSet()
ms.add_mesh(pymeshlab.Mesh(vertex_matrix=v_cale.astype(np.float64), face_matrix=np.asarray(sf.faces, np.int32),
                           v_tex_coords_matrix=np.asarray(sf.visual.uv, np.float64)), "sf3d")
ms.compute_texcoord_transfer_vertex_to_wedge()
ms.set_texture_per_mesh(textname=os.path.join(d, "orig.png"))
# Cible : la forme TripoSG, réduite puis dépliée.
ms.add_mesh(pymeshlab.Mesh(np.asarray(tri.vertices, np.float64), np.asarray(tri.faces, np.int32)), "forme")
ms.meshing_merge_close_vertices()
if ms.current_mesh().face_number() > cible:
    ms.meshing_decimation_quadric_edge_collapse(targetfacenum=cible, preservenormal=True, optimalplacement=True,
                                                planarquadric=True, qualitythr=0.3)
ms.meshing_remove_unreferenced_vertices()
cm = ms.current_mesh()
v, f = cm.vertex_matrix(), cm.face_matrix()
vmap, idx, uvs = xatlas.parametrize(v.astype(np.float32), f.astype(np.uint32))
v2 = v[vmap]
ms.add_mesh(pymeshlab.Mesh(vertex_matrix=v2.astype(np.float64), face_matrix=idx.astype(np.int32),
                           v_tex_coords_matrix=uvs.astype(np.float64)), "deplie")
ms.compute_texcoord_transfer_vertex_to_wedge()
ms.transfer_attributes_to_texture_per_vertex(sourcemesh=0, targetmesh=ms.current_mesh_id(), attributeenum="Texture Color",
                                             upperbound=pymeshlab.PercentageValue(8), textname="cuit.png",
                                             textw=taille, texth=taille, overwrite=False, pullpush=True)
ms.save_current_mesh(os.path.join(d, "cuit.obj"))
cuit = os.path.join(d, "cuit.png")
if not os.path.exists(cuit):
    cuit = next(os.path.join(d, x) for x in os.listdir(d) if x.endswith(".png") and x != "orig.png")
img = Image.open(cuit).convert("RGB")
r = trimesh.Trimesh(vertices=v2, faces=idx, process=False)
r.visual = trimesh.visual.TextureVisuals(uv=uvs, material=trimesh.visual.material.PBRMaterial(
    baseColorTexture=img, metallicFactor=0.0, roughnessFactor=1.0))
r.export(dst)
print(f"TEXTURE OK {len(r.faces)} triangles, coût de calage {cout:.4f}")
