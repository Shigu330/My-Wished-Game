"""Texture d'un maillage TripoSG par projection de l'image de référence, AU TEXEL (version 2).
La v1 donnait une couleur par sommet puis la cuisait : sur 20 000 triangles, les petits détails (yeux, truffe, bouche,
sabots) bavaient sur leurs voisins. Ici :
1) orientation trouvée comme en v1 (silhouette rendue contre le masque de l'image) ;
2) tampon de profondeur du maillage vu par la caméra de l'image (rastérisation numpy, triangle par triangle) ;
3) dépliage xatlas, puis pour CHAQUE texel : point 3D, projection dans l'image, test de visibilité, couleur lue
   directement dans l'image (bilinéaire) : net, sans flou ; les faces rasantes se mélangent doucement au remplissage ;
4) texels cachés : couleur de remplissage de la v1 (symétrie gauche/droite puis diffusion), mais jamais par-dessus
   un texel vu de face ; marges d'îlots étendues pour éviter les coutures.
Usage (venv essais_ia) : projeter_texture_v2.py forme.glb image_rgba.png sortie.glb [triangles=20000] [taille=2048]"""
import os, sys, time
import numpy as np
import trimesh, pymeshlab, xatlas
from PIL import Image

src, src_img, dst = sys.argv[1], sys.argv[2], sys.argv[3]
cible = int(sys.argv[4]) if len(sys.argv) > 4 else 20000
T = int(sys.argv[5]) if len(sys.argv) > 5 else 2048
G = 192
t0 = time.time()

s = trimesh.load(src, force="scene")
m = s.to_geometry() if hasattr(s, "to_geometry") else s.dump(concatenate=True)
ms = pymeshlab.MeshSet()
ms.add_mesh(pymeshlab.Mesh(np.asarray(m.vertices, np.float64), np.asarray(m.faces, np.int32)))
ms.meshing_merge_close_vertices()
if ms.current_mesh().face_number() > cible:
    ms.meshing_decimation_quadric_edge_collapse(targetfacenum=cible, preservenormal=True, optimalplacement=True,
                                                planarquadric=True, qualitythr=0.3)
ms.meshing_remove_connected_component_by_diameter(mincomponentdiag=pymeshlab.PercentageValue(4))
ms.meshing_remove_unreferenced_vertices()
V = ms.current_mesh().vertex_matrix()
F = ms.current_mesh().face_matrix()
mesh = trimesh.Trimesh(V, F, process=False)
c = (V.max(0) + V.min(0)) / 2
Vc = V - c

img = Image.open(src_img).convert("RGBA")
A = np.asarray(img)[..., 3] > 127
H, W = A.shape
ys, xs = np.nonzero(A)
y0, y1, x0, x1 = ys.min(), ys.max(), xs.min(), xs.max()
RGB = np.asarray(img.convert("RGB"), np.float32)
# La silhouette de l'image, posée au milieu d'un carré sans être étirée : ses proportions servent à trouver la caméra.
cote = max(y1 - y0, x1 - x0) + 1
carre = np.zeros((cote, cote), np.uint8)
oy, ox = (cote - (y1 - y0 + 1)) // 2, (cote - (x1 - x0 + 1)) // 2
carre[oy:oy + y1 - y0 + 1, ox:ox + x1 - x0 + 1] = A[y0:y1 + 1, x0:x1 + 1] * 255
masque = np.asarray(Image.fromarray(carre).resize((G, G))) > 127
pts, _ = trimesh.sample.sample_surface(mesh, 40000, seed=0)
pts = pts - c


def rot(lacet, tangage):
    cy, sy, cp, sp = np.cos(lacet), np.sin(lacet), np.cos(tangage), np.sin(tangage)
    return np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]]) @ np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])


def silhouette(P):
    """Silhouette des points vus de face, au milieu d'un carré, à la même échelle en largeur et en hauteur. Avant le
    02/12, largeur et hauteur étaient étirées chacune sur tout le carré : un modèle vu trop de profil, donc trop
    long, se calait aussi bien que vu sous le bon angle (pangolin du PC : caméra à 20 degrés de la vraie, la couleur
    du museau étalée sur le dessus de la tête)."""
    x, y = P[:, 0], P[:, 1]
    e = max(np.ptp(x), np.ptp(y), 1e-6)
    u = (x - (x.max() + x.min()) / 2) / e + 0.5
    v = ((y.max() + y.min()) / 2 - y) / e + 0.5
    sil = np.zeros((G, G), bool)
    sil[np.clip((v * (G - 1)).astype(int), 0, G - 1), np.clip((u * (G - 1)).astype(int), 0, G - 1)] = True
    return sil


# Un animal symétrique a la même silhouette vu de trois quarts avant par au-dessus et de trois quarts arrière par en
# dessous. Une image de référence regarde son sujet de face ou d'un peu au-dessus : une caméra placée sous le sujet
# (tangage négatif) ne gagne que si elle fait nettement mieux. Vu sur le PC le 02/12 : un pangolin calé par en dessous
# pour 0,008 de mieux ; l'image était peinte sur l'autre flanc, et le sens du modèle, lu du côté de la caméra, en
# sortait à l'envers (la queue prise pour la tête, le squelette posé tête-bêche).
SOUS_HORIZON = 0.05
# De même, un sujet symétrique (bipède, oiseau vu de face) a la même silhouette de face et de dos. TripoSG sort la
# forme tournée vers la caméra de l'image (lacet 0) : une caméra placée DERRIÈRE le sujet (lacet à plus de 90° de 0)
# ne gagne que si elle fait nettement mieux. Vu sur le PC le 02/12 : Le Mur calé à 157,5°, l'aigle à 142,5° ; l'image
# était peinte sur le dos et l'avant recevait le remplissage flou. Le pangolin (315°) et le loup (330°) restent devant.
DERRIERE = 0.05
cands = []
for tangage in np.radians([-25, -12, 0, 6, 12, 18, 25]):
    for lacet in np.radians(np.arange(0, 360, 7.5)):
        sil = silhouette(pts @ rot(lacet, tangage).T)
        s2 = sil | np.roll(sil, 1, 0) | np.roll(sil, -1, 0) | np.roll(sil, 1, 1) | np.roll(sil, -1, 1)
        iou = (s2 & masque).sum() / max((s2 | masque).sum(), 1)
        cands.append((iou, lacet, tangage))


def meilleure(garder):
    vus = [c for c in cands if garder(c)]
    return max(vus, key=lambda c: c[0]) if vus else None


meilleur = meilleure(lambda c: True)
devant = meilleure(lambda c: np.cos(c[1]) >= -1e-6)
if np.cos(meilleur[1]) < -1e-6 and devant is not None and meilleur[0] - devant[0] < DERRIERE:
    meilleur = devant
cote = (lambda c: np.cos(c[1]) >= -1e-6) if np.cos(meilleur[1]) >= -1e-6 else (lambda c: True)
dessus = meilleure(lambda c: c[2] >= 0 and cote(c))
if meilleur[2] < 0 and dessus is not None and meilleur[0] - dessus[0] < SOUS_HORIZON:
    meilleur = dessus
iou, lacet, tangage = meilleur
R = rot(lacet, tangage)
Pp = pts @ R.T
xmn, xmx, ymn, ymx = Pp[:, 0].min(), Pp[:, 0].max(), Pp[:, 1].min(), Pp[:, 1].max()


def vers_image(P):
    """Points (repère tourné) -> (px, py) dans l'image de référence, et profondeur (grand = devant)."""
    return (x0 + (P[:, 0] - xmn) / (xmx - xmn) * (x1 - x0), y0 + (ymx - P[:, 1]) / (ymx - ymn) * (y1 - y0), P[:, 2])


P = Vc @ R.T
px, py, pz = vers_image(P)

# --- 2) tampon de profondeur (résolution de l'image / 2)
K = 2
Z = np.full((H // K + 2, W // K + 2), -np.inf, np.float32)
sx, sy = px / K, py / K
tri = F
for f in range(len(tri)):
    i, j, k = tri[f]
    xa, xb, xc, ya, yb, yc = sx[i], sx[j], sx[k], sy[i], sy[j], sy[k]
    bx0, bx1 = int(max(min(xa, xb, xc), 0)), int(min(max(xa, xb, xc), Z.shape[1] - 1)) + 1
    by0, by1 = int(max(min(ya, yb, yc), 0)), int(min(max(ya, yb, yc), Z.shape[0] - 1)) + 1
    if bx1 <= bx0 or by1 <= by0:
        continue
    gx, gy = np.meshgrid(np.arange(bx0, bx1) + 0.5, np.arange(by0, by1) + 0.5)
    den = (yb - yc) * (xa - xc) + (xc - xb) * (ya - yc)
    if abs(den) < 1e-9:
        continue
    l1 = ((yb - yc) * (gx - xc) + (xc - xb) * (gy - yc)) / den
    l2 = ((yc - ya) * (gx - xc) + (xa - xc) * (gy - yc)) / den
    l3 = 1 - l1 - l2
    dedans = (l1 >= -0.01) & (l2 >= -0.01) & (l3 >= -0.01)
    if not dedans.any():
        continue
    z = l1 * pz[i] + l2 * pz[j] + l3 * pz[k]
    bloc = Z[by0:by1, bx0:bx1]
    np.maximum(bloc, np.where(dedans, z, -np.inf), out=bloc)
etendue = float(np.ptp(pz))

# --- remplissage par sommet (v1) pour les parties cachées
vis_s = pz >= Z[(py / K).astype(int).clip(0, Z.shape[0] - 1), (px / K).astype(int).clip(0, Z.shape[1] - 1)] - 0.02 * etendue
vis_s &= A[py.astype(int).clip(0, H - 1), px.astype(int).clip(0, W - 1)]
coul_s = np.zeros((len(V), 3), np.float32)
coul_s[vis_s] = RGB[py[vis_s].astype(int).clip(0, H - 1), px[vis_s].astype(int).clip(0, W - 1)]
connu = vis_s.copy()
err_min, axe_sym = np.inf, 0
sel = np.random.default_rng(0).choice(len(Vc), min(3000, len(Vc)), replace=False)
for axe in range(3):
    mir = Vc.copy()
    mir[:, axe] *= -1
    e = ((mir[sel][:, None, :] - Vc[None, ::7, :]) ** 2).sum(-1).min(1).mean()
    if e < err_min:
        err_min, axe_sym = e, axe
mir = Vc.copy()
mir[:, axe_sym] *= -1
iv = np.nonzero(vis_s)[0]
inc = np.nonzero(~vis_s)[0]
for k in range(0, len(inc), 2000):
    b = inc[k:k + 2000]
    dist = ((mir[b][:, None, :] - Vc[iv][None, :, :]) ** 2).sum(-1)
    j = dist.argmin(1)
    ok = dist[np.arange(len(b)), j] < (0.02 * float(np.max(np.ptp(Vc, 0)))) ** 2
    coul_s[b[ok]] = coul_s[iv[j[ok]]]
    connu[b[ok]] = True
voisins = mesh.vertex_neighbors
for _ in range(200):
    reste = np.nonzero(~connu)[0]
    if len(reste) == 0:
        break
    nouveaux = []
    for i in reste:
        nv = [n for n in voisins[i] if connu[n]]
        if nv:
            coul_s[i] = coul_s[nv].mean(0)
            nouveaux.append(i)
    if not nouveaux:
        break
    connu[nouveaux] = True

# --- 3) dépliage et projection au texel
vmap, idx, uvs = xatlas.parametrize(V.astype(np.float32), F.astype(np.uint32))
V2 = V[vmap]
P2 = (V2 - c) @ R.T
qx, qy, qz = vers_image(P2)
cs = coul_s[vmap]
tex = np.zeros((T, T, 3), np.float32)
poids = np.zeros((T, T), np.float32)
U = uvs[:, 0] * T
Vv = (1 - uvs[:, 1]) * T
nor = np.cross(P2[idx[:, 1]] - P2[idx[:, 0]], P2[idx[:, 2]] - P2[idx[:, 0]])
nor /= np.linalg.norm(nor, axis=1, keepdims=True) + 1e-12
face_cam = nor[:, 2]  # la caméra regarde le long de -Z : une face tournée vers elle a une normale vers +Z


def echantillon(x, y):
    x = np.clip(x, 0, W - 1.001)
    y = np.clip(y, 0, H - 1.001)
    xi, yi = x.astype(int), y.astype(int)
    fx, fy = (x - xi)[:, None], (y - yi)[:, None]
    return (RGB[yi, xi] * (1 - fx) * (1 - fy) + RGB[yi, xi + 1] * fx * (1 - fy) + RGB[yi + 1, xi] * (1 - fx) * fy
            + RGB[yi + 1, xi + 1] * fx * fy)


for f in range(len(idx)):
    i, j, k = idx[f]
    ua, ub, uc, va, vb, vc = U[i], U[j], U[k], Vv[i], Vv[j], Vv[k]
    bx0, bx1 = int(max(min(ua, ub, uc) - 1, 0)), int(min(max(ua, ub, uc) + 1, T - 1)) + 1
    by0, by1 = int(max(min(va, vb, vc) - 1, 0)), int(min(max(va, vb, vc) + 1, T - 1)) + 1
    den = (vb - vc) * (ua - uc) + (uc - ub) * (va - vc)
    if abs(den) < 1e-12 or bx1 <= bx0 or by1 <= by0:
        continue
    gx, gy = np.meshgrid(np.arange(bx0, bx1) + 0.5, np.arange(by0, by1) + 0.5)
    l1 = ((vb - vc) * (gx - uc) + (uc - ub) * (gy - vc)) / den
    l2 = ((vc - va) * (gx - uc) + (ua - uc) * (gy - vc)) / den
    l3 = 1 - l1 - l2
    dedans = (l1 >= -0.02) & (l2 >= -0.02) & (l3 >= -0.02)
    if not dedans.any():
        continue
    l1, l2, l3 = l1[dedans], l2[dedans], l3[dedans]
    X = l1 * qx[i] + l2 * qx[j] + l3 * qx[k]
    Y = l1 * qy[i] + l2 * qy[j] + l3 * qy[k]
    Zt = l1 * qz[i] + l2 * qz[j] + l3 * qz[k]
    remp = l1[:, None] * cs[i] + l2[:, None] * cs[j] + l3[:, None] * cs[k]
    zb = Z[(Y / K).astype(int).clip(0, Z.shape[0] - 1), (X / K).astype(int).clip(0, Z.shape[1] - 1)]
    vu = (Zt >= zb - 0.015 * etendue) & A[Y.astype(int).clip(0, H - 1), X.astype(int).clip(0, W - 1)]
    # Poids de la vue directe : 1 de face, fondu vers 0 pour les faces rasantes (où l'image s'étire).
    w = np.where(vu, np.clip((face_cam[f] - 0.15) / 0.35, 0, 1), 0.0)[:, None]
    col = remp * (1 - w)
    if w.any():
        col = col + echantillon(X, Y) * w
    yy, xx = gy[dedans].astype(int), gx[dedans].astype(int)
    tex[yy, xx] = col
    poids[yy, xx] = 1

# --- 4) marges des îlots (8 px) pour éviter les coutures au filtrage
plein = poids > 0
for _ in range(8):
    vide = ~plein
    somme = np.zeros_like(tex)
    nb = np.zeros((T, T), np.float32)
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        somme += np.roll(np.roll(tex * plein[..., None], dy, 0), dx, 1)
        nb += np.roll(np.roll(plein.astype(np.float32), dy, 0), dx, 1)
    ajout = vide & (nb > 0)
    tex[ajout] = somme[ajout] / nb[ajout][:, None]
    plein |= ajout
image = Image.fromarray(np.clip(tex, 0, 255).astype(np.uint8))
r = trimesh.Trimesh(vertices=V2, faces=idx, process=False)
r.visual = trimesh.visual.TextureVisuals(uv=uvs, material=trimesh.visual.material.PBRMaterial(
    baseColorTexture=image, metallicFactor=0.0, roughnessFactor=1.0))
r.export(dst)
print(f"PROJECTION OK {len(r.faces)} triangles, IoU {iou:.2f}, caméra {np.degrees(lacet):.1f} / {np.degrees(tangage):.0f}, "
      f"texture {T}², {time.time() - t0:.0f} s")
