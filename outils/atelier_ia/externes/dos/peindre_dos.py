"""Blender (processeur seulement) : le dos d'un modèle 3D est mesuré, puis repeint s'il n'est pas cohérent avec l'avant.

Un modèle fait depuis UNE image a un côté que l'image ne montre pas : le moteur l'invente, souvent délavé ou d'une
autre teinte (SUIVI P-125). Ce script garde la forme, le dépliage et tout ce que l'image montre, et ne repeint que
le reste :

  1. la caméra de l'image de référence est retrouvée (silhouette du modèle calée sur celle de l'image ; entre deux
     vues qui se valent, celle où la texture du modèle ressemble le plus à l'image) ;
  2. chaque pixel de la texture sait s'il est vu par cette caméra (tampon de profondeur) ;
  3. MESURE, sans IA : les couleurs du côté caché sont comparées à celles du côté vu (teintes absentes de l'avant,
     clarté, saturation) et, là où le modèle est symétrique, au flanc vu en miroir ;
  4. PEINTURE du côté caché, dans l'ordre : une vraie vue si on en donne (--vue), le flanc vu en miroir (lu au
     pixel dans l'image, donc net), sinon la continuité des couleurs voisines sur la surface. Les couleurs lues
     dans l'image sont d'abord accordées à la texture du moteur (même clarté, même teinte qu'à l'avant) ;
  5. la mesure est refaite. Le rapport garde les deux.

Ce que l'image ne montre nulle part (ni en face, ni en miroir, ni sur une autre vue) reste sans détail : des
couleurs justes, lisses. Les vraies vues de dos (étape 2b de P-125) entrent par --vue.

Usage : blender -b --factory-startup --python-exit-code 1 -P peindre_dos.py -- modele.glb image.png sortie.glb
            rapport.json [--mode auto|toujours|mesure] [--vue image.png:lacet:tangage ...]
  --mode auto     : repeint seulement si la mesure dit « incohérent » (par défaut)
  --mode toujours : repeint dans tous les cas ; --mode mesure : mesure seulement, n'écrit pas de modèle
  --vue f:l:t     : une autre vue du même sujet, prise en tournant de l degrés autour de lui depuis la caméra de
                    l'image de référence (180 : de dos), à t degrés au-dessus de l'horizon
Écrit « DOS OK » et le rapport ; en cas d'échec « ERREUR DOS : … » et aucun modèle."""
import json
import math
import os
import sys
import time

import bpy
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:]
ENTREE, IMAGE, SORTIE, RAPPORT = argv[0], argv[1], argv[2], argv[3]
MODE = argv[argv.index("--mode") + 1] if "--mode" in argv else "auto"
VUES_EN_PLUS = [argv[i + 1] for i, a in enumerate(argv) if a == "--vue"]

# Seuils de la mesure (parts de 0 à 1 ; couleurs de 0 à 1). Calés sur les animaux d'essai, à revoir sur de vrais cas.
HORS_TEINTE_MAX = 0.35   # part du côté caché dont la teinte n'existe pas du côté vu
CLARTE_MAX = 0.20        # écart de clarté moyenne entre le côté caché et le côté vu
SATURATION_MIN = 0.55    # saturation du côté caché, en part de celle du côté vu (si l'avant est coloré)
MIROIR_MAX = 0.10        # écart moyen de couleur avec le flanc vu en miroir…
MIROIR_RAPPORT = 2.0     # … quand il dépasse ce multiple de l'écart du côté vu avec l'image
IOU_MIN = 0.55           # silhouette trop différente de l'image : on ne repeint pas
SYMETRIE_MIN = 0.90      # part de la surface qui retombe sur le modèle une fois passée dans le miroir

t0 = time.time()
rapport = {"fait": False, "repeint": False, "modele": ENTREE, "image": IMAGE, "mode": MODE}


def finir(erreur=None):
    rapport["duree_s"] = round(time.time() - t0, 1)
    if erreur:
        rapport["non_fait"] = erreur
    os.makedirs(os.path.dirname(os.path.abspath(RAPPORT)), exist_ok=True)
    with open(RAPPORT, "w", encoding="utf-8") as f:
        json.dump(rapport, f, ensure_ascii=False, indent=1)
    if erreur:
        print("ERREUR DOS :", erreur)
        sys.exit(1)
    print("DOS OK", json.dumps({k: rapport.get(k) for k in ("repeint", "dos_avant", "dos_apres", "parts")},
                                ensure_ascii=False))
    sys.exit(0)


# ---------------------------------------------------------------- images
def pixels_de(im):
    """Pixels d'une image de Blender : (hauteur, largeur, 4), ligne 0 en bas, valeurs du fichier (sRGB)."""
    w, h = im.size
    px = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(px)
    return px.reshape(h, w, 4)


def charger_image(chemin):
    im = bpy.data.images.load(os.path.abspath(chemin), check_existing=False)
    px = pixels_de(im)
    if px.shape[0] < 8 or px.shape[1] < 8:
        raise ValueError(f"image illisible : {chemin}")
    return px


def masque_du_sujet(px, pas_max=0.035, ecart_max=0.30):
    """Le sujet d'une image : sa transparence si elle en a une (détourage du moteur 3D : le plus sûr). Sinon, tout ce
    que le fond n'atteint pas depuis les bords : le fond est clair et neutre, il peut être en dégradé ou porter une
    ombre douce (on avance de proche en proche tant que la couleur change peu). Un pelage blanc sur fond blanc peut
    être pris pour du fond : Vue le rattrape avec la silhouette du modèle. Rend (masque, précis ou non)."""
    alpha = px[..., 3]
    if alpha.min() < 0.5:
        return alpha > 0.5, True
    rgb = px[..., :3]
    h, w = rgb.shape[:2]
    pas = max(1, max(h, w) // 256)
    hh, ww = h // pas * pas, w // pas * pas
    c = rgb[:hh, :ww].reshape(hh // pas, pas, ww // pas, pas, 3).mean((1, 3))
    fond = np.median(np.concatenate([c[0], c[-1], c[:, 0], c[:, -1]]), 0)
    proche = np.abs(c - fond).max(2) < ecart_max
    proche &= (c.max(2) - c.min(2)) < 0.12 + (fond.max() - fond.min())  # le fond est neutre, pas une couleur vive
    atteint = np.zeros(c.shape[:2], bool)
    atteint[0, :], atteint[-1, :], atteint[:, 0], atteint[:, -1] = True, True, True, True
    atteint &= proche
    for _ in range(4 * (c.shape[0] + c.shape[1])):
        n = atteint.copy()
        for axe, sens in ((0, 1), (0, -1), (1, 1), (1, -1)):
            voisin = np.roll(atteint, sens, axe)
            if axe == 0:
                voisin[0 if sens == 1 else -1] = False
            else:
                voisin[:, 0 if sens == 1 else -1] = False
            n |= voisin & proche & (np.abs(c - np.roll(c, sens, axe)).max(2) < pas_max)
        if (n == atteint).all():
            break
        atteint = n
    grand = np.ones((h, w), bool)
    g = np.repeat(np.repeat(atteint, pas, 0), pas, 1)
    grand[:g.shape[0], :g.shape[1]] = g
    return ~grand, False


def eroder(m, n=1):
    for _ in range(n):
        e = m.copy()
        e[1:, :] &= m[:-1, :]
        e[:-1, :] &= m[1:, :]
        e[:, 1:] &= m[:, :-1]
        e[:, :-1] &= m[:, 1:]
        m = e
    return m


def lire(img, x, y):
    """Couleur lue dans une image (ligne 0 en bas), entre les pixels."""
    h, w = img.shape[:2]
    x = np.clip(x - 0.5, 0, w - 1.001)
    y = np.clip(y - 0.5, 0, h - 1.001)
    xi, yi = x.astype(int), y.astype(int)
    fx, fy = (x - xi)[:, None], (y - yi)[:, None]
    return (img[yi, xi] * (1 - fx) * (1 - fy) + img[yi, xi + 1] * fx * (1 - fy) + img[yi + 1, xi] * (1 - fx) * fy
            + img[yi + 1, xi + 1] * fx * fy)


# ---------------------------------------------------------------- le modèle
def image_de(mat):
    """Image branchée sur la couleur du matériau, directement ou à travers quelques nœuds (comme finition_jeu.py)."""
    if mat is None or not mat.node_tree:
        return None
    bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        return None
    a_voir = [(l.from_node, 0) for l in bsdf.inputs["Base Color"].links]
    while a_voir:
        n, prof = a_voir.pop(0)
        if n.type == "TEX_IMAGE":
            return n.image
        if prof < 4:
            a_voir += [(l.from_node, prof + 1) for e in n.inputs for l in e.links]
    return None


def lire_modele():
    """Triangles de tous les maillages texturés : sommets monde (n, 3, 3), UV (n, 3, 2), image de chacun."""
    P, UV, IM = [], [], []
    images = []
    for o in bpy.data.objects:
        if o.type != "MESH" or not o.data.uv_layers or not len(o.data.polygons):
            continue
        par_mat = [image_de(s.material) for s in o.material_slots]
        if not any(par_mat):
            continue
        me = o.data
        me.calc_loop_triangles()
        nt = len(me.loop_triangles)
        co = np.empty(len(me.vertices) * 3, np.float64)
        me.vertices.foreach_get("co", co)
        M = np.array(o.matrix_world)
        co = co.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]
        tv = np.empty(nt * 3, np.int32)
        tl = np.empty(nt * 3, np.int32)
        tm = np.empty(nt, np.int32)
        me.loop_triangles.foreach_get("vertices", tv)
        me.loop_triangles.foreach_get("loops", tl)
        me.loop_triangles.foreach_get("material_index", tm)
        uv = np.empty(len(me.loops) * 2, np.float64)
        me.uv_layers.active.data.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2)
        for k, im in enumerate(par_mat):
            if im is None:
                continue
            sel = tm == k
            if not sel.any():
                continue
            if im not in images:
                images.append(im)
            P.append(co[tv.reshape(-1, 3)[sel]])
            UV.append(uv[tl.reshape(-1, 3)[sel]])
            IM.append(np.full(int(sel.sum()), images.index(im), np.int32))
    if not P:
        return None
    return np.concatenate(P), np.concatenate(UV), np.concatenate(IM), images


def rotation(lacet, tangage):
    """Repère d'une caméra qui tourne autour du modèle (Z en haut) : lignes = droite, haut, vers la caméra."""
    cl, sl, ct, st = math.cos(lacet), math.sin(lacet), math.cos(tangage), math.sin(tangage)
    return np.array([[cl, sl, 0.0], [-sl * st, cl * st, ct], [sl * ct, -cl * ct, st]])


def echantillons(P, n, graine=0):
    """n points au hasard sur la surface (à surface égale), avec leur triangle et leurs poids."""
    aire = np.linalg.norm(np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]), axis=1) / 2
    rng = np.random.default_rng(graine)
    tri = rng.choice(len(P), n, p=aire / aire.sum())
    a, b = rng.random(n), rng.random(n)
    inv = a + b > 1
    a[inv], b[inv] = 1 - a[inv], 1 - b[inv]
    poids = np.stack([1 - a - b, a, b], 1)
    return (P[tri] * poids[:, :, None]).sum(1), tri, poids


def silhouette(Q, G):
    """Silhouette (G, G) des points Q (repère caméra), cadrée sur leur boîte ; ligne 0 en bas."""
    u = (Q[:, 0] - Q[:, 0].min()) / max(np.ptp(Q[:, 0]), 1e-9)
    v = (Q[:, 1] - Q[:, 1].min()) / max(np.ptp(Q[:, 1]), 1e-9)
    s = np.zeros((G, G), bool)
    s[np.clip((v * (G - 1)).astype(int), 0, G - 1), np.clip((u * (G - 1)).astype(int), 0, G - 1)] = True
    return s | np.roll(s, 1, 0) | np.roll(s, -1, 0) | np.roll(s, 1, 1) | np.roll(s, -1, 1)


def reduire_masque(m, G):
    """Le masque du sujet, cadré sur sa boîte et ramené à (G, G)."""
    ys, xs = np.nonzero(m)
    y0, y1, x0, x1 = ys.min(), ys.max(), xs.min(), xs.max()
    c = m[y0:y1 + 1, x0:x1 + 1]
    iy = np.clip((np.arange(G) + 0.5) / G * c.shape[0], 0, c.shape[0] - 1).astype(int)
    ix = np.clip((np.arange(G) + 0.5) / G * c.shape[1], 0, c.shape[1] - 1).astype(int)
    return c[iy][:, ix], (x0, x1 + 1, y0, y1 + 1)


class Vue:
    """Une image du sujet et sa caméra : projection des points du modèle, visibilité, couleur."""

    def __init__(self, px, R, pts_denses, centre, couleurs_denses=None):
        self.rgb = px[..., :3]
        self.couleurs_denses = couleurs_denses
        self.masque, self.precis = masque_du_sujet(px)
        if self.masque.sum() < 50:
            raise ValueError("aucun sujet trouvé dans l'image")
        self.sur = eroder(self.masque, 2)  # deux pixels en dedans : le fond ne bave pas sur le bord du modèle
        ys, xs = np.nonzero(self.masque)
        self.boite = (xs.min(), xs.max() + 1, ys.min(), ys.max() + 1)
        self.centre = centre
        self.caler(R, pts_denses)

    def caler(self, R, pts_denses):
        self.R = R
        Q = (pts_denses - self.centre) @ R.T
        self.q0, self.q1 = Q.min(0), Q.max(0)
        self.etendue = float(self.q1[2] - self.q0[2]) or 1.0
        h, w = self.masque.shape
        self.K = max(1, max(h, w) // 512)
        x, y, z = self.vers_image(Q)
        Z = np.full((h // self.K + 2, w // self.K + 2), -np.inf, np.float32)
        ix = np.clip((x / self.K).astype(int), 0, Z.shape[1] - 1)
        iy = np.clip((y / self.K).astype(int), 0, Z.shape[0] - 1)
        np.maximum.at(Z, (iy, ix), z.astype(np.float32))
        D = Z.copy()  # un pixel sans point prend la profondeur de ses voisins : pas de trou entre les points
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            D = np.maximum(D, np.roll(np.roll(Z, dy, 0), dx, 1))
        self.Z = D
        # Sans détourage sûr, un pelage blanc sur fond blanc manque au masque : ce qui est bien à l'intérieur de la
        # silhouette du modèle (à 3 % du bord) compte comme le sujet.
        self.coeur = None if self.precis else eroder(np.isfinite(D), max(2, int(0.03 * max(D.shape))))
        # Ce que le modèle montre à cette caméra, avec sa propre texture : sert à écarter une couleur lue dans
        # l'image là où l'image et le modèle ne se superposent pas (fond entre deux pattes, ombre au sol).
        self.E = None
        if self.couleurs_denses is not None:
            ordre = np.argsort(z)
            E = np.zeros(Z.shape + (3,), np.float32)
            E[iy[ordre], ix[ordre]] = self.couleurs_denses[ordre]  # le point le plus proche de la caméra écrit en dernier
            vide = ~np.isfinite(Z)
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                src = np.roll(np.roll(~vide, dy, 0), dx, 1) & vide
                E[src] = np.roll(np.roll(E, dy, 0), dx, 1)[src]
            self.E = E

    def vers_image(self, Q):
        x0, x1, y0, y1 = self.boite
        x = x0 + (Q[:, 0] - self.q0[0]) / max(self.q1[0] - self.q0[0], 1e-9) * (x1 - x0)
        y = y0 + (Q[:, 1] - self.q0[1]) / max(self.q1[1] - self.q0[1], 1e-9) * (y1 - y0)
        return x, y, Q[:, 2]

    def voir(self, P, N, tolerance=0.02, pres=None, coeur=False, fidele=False):
        """Pour des points P de normales N : (poids de la vue de 0 à 1, x, y). Un point compte s'il est tourné vers
        la caméra, dans le sujet, et devant (pas caché par une autre partie). « pres » : le point doit en plus être
        à cette distance de la surface vue (un point passé dans le miroir n'est pas toujours sur le modèle).
        « coeur » : l'intérieur de la silhouette du modèle compte comme le sujet (voir caler) ; à ne demander que
        pour savoir ce qui est vu, jamais pour y lire une couleur : ce peut être du fond.
        « fidele » : le poids tombe à 0 là où l'image ne ressemble pas à ce que le modèle montre au même pixel."""
        Q = (P - self.centre) @ self.R.T
        x, y, z = self.vers_image(Q)
        h, w = self.masque.shape
        dedans = (x >= 0) & (x < w) & (y >= 0) & (y < h)
        xi, yi = np.clip(x.astype(int), 0, w - 1), np.clip(y.astype(int), 0, h - 1)
        zb = self.Z[np.clip((y / self.K).astype(int), 0, self.Z.shape[0] - 1),
                    np.clip((x / self.K).astype(int), 0, self.Z.shape[1] - 1)]
        sujet = self.sur[yi, xi]
        if coeur and self.coeur is not None:
            sujet = sujet | self.coeur[np.clip((y / self.K).astype(int), 0, self.Z.shape[0] - 1),
                                       np.clip((x / self.K).astype(int), 0, self.Z.shape[1] - 1)]
        vu = dedans & sujet & (z >= zb - tolerance * self.etendue)
        if pres is not None:
            vu &= z <= zb + pres * self.etendue
        face = N @ self.R[2]
        poids = np.where(vu, np.clip((face - 0.10) / 0.30, 0.0, 1.0), 0.0)
        if fidele and self.E is not None:
            modele = self.E[np.clip((y / self.K).astype(int), 0, self.Z.shape[0] - 1),
                            np.clip((x / self.K).astype(int), 0, self.Z.shape[1] - 1)]
            ecart = np.abs(lire(self.rgb, x, y) - modele).mean(1)
            poids = poids * np.clip((0.30 - ecart) / 0.15, 0.0, 1.0)
        return poids, x, y, np.where(vu, face, -1.0)


def caler_camera(pts, masque, autour=None):
    """Lacet et tangage (radians) de la caméra dont la silhouette du modèle ressemble le plus au masque.
    Rend la liste des meilleures vues [(ressemblance, lacet, tangage)], la meilleure d'abord, une par quart de tour."""
    G = 128
    cible, (x0, x1, y0, y1) = reduire_masque(masque, G)
    forme_cible = (x1 - x0) / max(y1 - y0, 1)

    def ressemblance(lc, tg):
        """Part commune des deux silhouettes, chacune cadrée sur sa boîte, fois l'accord de leurs proportions
        (largeur sur hauteur) : un modèle vu de face ne passe pas pour le même vu de profil."""
        Q = pts @ rotation(lc, tg).T
        s = silhouette(Q, G)
        forme = np.ptp(Q[:, 0]) / max(np.ptp(Q[:, 1]), 1e-9)
        return (s & cible).sum() / max((s | cible).sum(), 1) * min(forme / forme_cible, forme_cible / forme)
    essais = []
    if autour is None:
        lacets, tangages = np.radians(np.arange(0, 360, 7.5)), np.radians([-24, -12, 0, 12, 24])
    else:
        lacets = autour[0] + np.radians(np.arange(-18, 18.1, 3))
        tangages = autour[1] + np.radians(np.arange(-12, 12.1, 4))
    for tg in tangages:
        for lc in lacets:
            essais.append((ressemblance(lc, tg), lc, tg))
    essais.sort(key=lambda e: -e[0])
    gardes = []
    for e in essais:
        if all(abs((e[1] - g[1] + math.pi) % (2 * math.pi) - math.pi) > math.radians(40) for g in gardes):
            gardes.append(e)
    affines = []
    for iou, lc, tg in gardes[:4] if autour is None else gardes[:1]:
        meilleur = (iou, lc, tg)
        for dt in np.radians([-6, -3, 0, 3, 6]):
            for dl in np.radians(np.arange(-6, 6.1, 1.5)):
                v = ressemblance(lc + dl, tg + dt)
                if v > meilleur[0]:
                    meilleur = (v, lc + dl, tg + dt)
        affines.append(meilleur)
    affines.sort(key=lambda e: -e[0])
    return affines


# ---------------------------------------------------------------- la texture, pixel par pixel
def carte_des_triangles(UV, sel, h, w):
    """Pour chaque pixel de la texture : son triangle (−1 : aucun) et ses trois poids dans ce triangle."""
    tri = np.full((h, w), -1, np.int32)
    poids = np.zeros((h, w, 3), np.float32)
    for f in np.nonzero(sel)[0]:
        p = UV[f] * (w, h)
        x0, y0 = np.floor(p.min(0)).astype(int) - 1
        x1, y1 = np.ceil(p.max(0)).astype(int) + 1
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, w - 1), min(y1, h - 1)
        if x1 < x0 or y1 < y0:
            continue
        (ax, ay), (bx, by), (cx, cy) = p
        d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(d) < 1e-12:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        l1 = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / d
        l2 = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / d
        l3 = 1 - l1 - l2
        # Un pixel de marge autour du triangle : la couture entre deux îlots ne garde pas l'ancienne couleur.
        marge = 1.5 / max(math.sqrt(abs(d)), 1.0)
        dedans = (l1 >= -marge) & (l2 >= -marge) & (l3 >= -marge)
        strict = (l1 >= 0) & (l2 >= 0) & (l3 >= 0)
        bloc_t = tri[y0:y1 + 1, x0:x1 + 1]
        bloc_p = poids[y0:y1 + 1, x0:x1 + 1]
        ecrit = strict | (dedans & (bloc_t < 0))
        bloc_t[ecrit] = f
        bloc_p[ecrit] = np.stack([l1, l2, l3], -1)[ecrit]
    return tri, poids


def teinte_clarte(c):
    """(clarté, deux axes de teinte) d'une couleur : la clarté à part, pour comparer des teintes sans elle."""
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    return (r + g + b) / 3, r - g, (r + g) / 2 - b


def mesurer(couleur, vu, cache, aire, miroir=None, image_vue=None):
    """Le côté caché ressemble-t-il au côté vu ? Tout est pondéré par la surface réelle des pixels de texture."""
    m = {"part_cachee": round(float(aire[cache].sum() / max(aire[vu | cache].sum(), 1e-12)), 3)}
    if vu.sum() < 50 or cache.sum() < 50:
        return dict(m, incoherent=False, raisons=[], note="côté vu ou côté caché trop petit pour être mesuré")
    la, ta1, ta2 = teinte_clarte(couleur[vu])
    lb, tb1, tb2 = teinte_clarte(couleur[cache])
    wa, wb = aire[vu] / aire[vu].sum(), aire[cache] / aire[cache].sum()
    B = 24
    ia = (np.clip(((ta1 + 1) / 2 * B).astype(int), 0, B - 1), np.clip(((ta2 + 1) / 2 * B).astype(int), 0, B - 1))
    ib = (np.clip(((tb1 + 1) / 2 * B).astype(int), 0, B - 1), np.clip(((tb2 + 1) / 2 * B).astype(int), 0, B - 1))
    ha = np.zeros((B, B))
    np.add.at(ha, ia, wa)
    connu = ha > 0.002
    large = connu.copy()
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        large |= np.roll(np.roll(connu, dy, 0), dx, 1)
    m["hors_teinte"] = round(float(wb[~large[ib]].sum()), 3)
    m["clarte"] = round(float((lb * wb).sum() - (la * wa).sum()), 3)
    sa, sb = float((np.hypot(ta1, ta2) * wa).sum()), float((np.hypot(tb1, tb2) * wb).sum())
    m["saturation"] = round(sb / sa, 3) if sa > 0.03 else None
    raisons = []
    if m["hors_teinte"] > HORS_TEINTE_MAX:
        raisons.append("teintes absentes de l'avant")
    if abs(m["clarte"]) > CLARTE_MAX:
        raisons.append("dos plus clair que l'avant" if m["clarte"] > 0 else "dos plus sombre que l'avant")
    if m["saturation"] is not None and m["saturation"] < SATURATION_MIN:
        raisons.append("dos délavé")
    if miroir is not None and miroir[0].sum() > 50 and image_vue is not None:
        ou, attendu = miroir
        w = aire[ou] / aire[ou].sum()
        m["ecart_miroir"] = round(float((np.abs(couleur[ou] - attendu[ou]).mean(1) * w).sum()), 3)
        m["ecart_avant"] = round(float((np.abs(couleur[vu] - image_vue[vu]).mean(1) * wa).sum()), 3)
        if m["ecart_miroir"] > MIROIR_MAX and m["ecart_miroir"] > MIROIR_RAPPORT * m["ecart_avant"]:
            raisons.append("flanc caché différent du flanc vu")
    return dict(m, incoherent=bool(raisons), raisons=raisons)


def plan_de_symetrie(pts, denses):
    """Plan vertical de symétrie du modèle : (normale, décalage, part de la surface qui retombe sur le modèle)."""
    lo, hi = denses.min(0), denses.max(0)
    taille = float((hi - lo).max())
    G = 40
    pas = taille / G * 1.02
    orig = (lo + hi) / 2 - pas * G / 2
    occ = np.zeros((G + 2, G + 2, G + 2), bool)
    i = np.clip(((denses - orig) / pas).astype(int) + 1, 0, G + 1)
    occ[i[:, 0], i[:, 1], i[:, 2]] = True
    centre = denses.mean(0)
    meilleur = (0.0, None, 0.0)
    for phi in np.radians(np.arange(0, 180, 3)):
        n = np.array([math.cos(phi), math.sin(phi), 0.0])
        d0 = (pts - centre) @ n
        for dec in np.arange(-0.05, 0.051, 0.0125) * taille:
            mir = pts - 2 * (d0 - dec)[:, None] * n
            j = ((mir - orig) / pas).astype(int) + 1
            ok = ((j >= 0) & (j <= G + 1)).all(1)
            j = np.clip(j, 0, G + 1)
            part = float((occ[j[:, 0], j[:, 1], j[:, 2]] & ok).mean())
            if part > meilleur[0]:
                meilleur = (part, n, float(centre @ n + dec))
    return meilleur


def accorder(source, cible, gain_max=1.8):
    """Gain et décalage par canal qui donnent aux couleurs « source » l'étendue et le milieu des couleurs « cible ».
    On compare des répartitions (5 %, 50 %, 95 %), pas des pixels un à un : un petit décalage entre l'image et le
    modèle ne fausse rien."""
    g, o = np.ones(3), np.zeros(3)
    if len(source) < 200 or len(cible) < 200:
        return g, o
    for c in range(3):
        s5, s50, s95 = np.quantile(source[:, c], (0.05, 0.5, 0.95))
        c5, c50, c95 = np.quantile(cible[:, c], (0.05, 0.5, 0.95))
        gain = float(np.clip((c95 - c5) / (s95 - s5), 1 / gain_max, gain_max)) if s95 - s5 > 0.02 else 1.0
        g[c], o[c] = gain, c50 - gain * s50
    return g, o


class Palette:
    """Les couleurs du côté vu : une couleur du côté caché est « plausible » si le côté vu en a une voisine."""
    B = 12

    def __init__(self, couleurs, aires):
        h = np.zeros((self.B,) * 3)
        i = self.cases(couleurs)
        np.add.at(h, (i[:, 0], i[:, 1], i[:, 2]), aires / max(aires.sum(), 1e-12))
        connu = h > 0.0005
        self.large = connu.copy()
        for axe in range(3):
            for sens in (1, -1):
                d = np.roll(connu, sens, axe)
                d[tuple(slice(None) if a != axe else (0 if sens == 1 else -1) for a in range(3))] = False
                self.large |= d

    def cases(self, c):
        return np.clip((c * self.B).astype(int), 0, self.B - 1)

    def plausible(self, c):
        i = self.cases(c)
        return self.large[i[:, 0], i[:, 1], i[:, 2]]


def diffuser(P, couleurs_tri, connus_tri):
    """Couleur de chaque sommet (réunis par place) : connue là où le modèle est vu, sinon gagnée de proche en proche
    par les arêtes, puis lissée. Rend les couleurs par triangle et par coin (n, 3, 3)."""
    plat = P.reshape(-1, 3)
    taille = float(np.ptp(plat, 0).max()) or 1.0
    cle = np.round(plat / (taille * 1e-5)).astype(np.int64)
    _, inv = np.unique(cle, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    n = int(inv.max()) + 1
    somme = np.zeros((n, 3))
    nb = np.zeros(n)
    cplat, kplat = couleurs_tri.reshape(-1, 3), connus_tri.reshape(-1).astype(float)
    np.add.at(somme, inv, cplat * kplat[:, None])
    np.add.at(nb, inv, kplat)
    connu = nb > 0
    coul = np.where(connu[:, None], somme / np.maximum(nb, 1e-9)[:, None], 0.0)
    t = inv.reshape(-1, 3)
    a = np.concatenate([t[:, 0], t[:, 1], t[:, 2], t[:, 1], t[:, 2], t[:, 0]])
    b = np.concatenate([t[:, 1], t[:, 2], t[:, 0], t[:, 0], t[:, 1], t[:, 2]])
    fixe = connu.copy()
    for _ in range(4000):
        if connu.all():
            break
        s = np.zeros((n, 3))
        k = np.zeros(n)
        ok = connu[b]
        np.add.at(s, a[ok], coul[b[ok]])
        np.add.at(k, a[ok], 1.0)
        gagne = ~connu & (k > 0)
        if not gagne.any():
            break
        coul[gagne] = s[gagne] / k[gagne][:, None]
        connu |= gagne
    coul[~connu] = coul[connu].mean(0) if connu.any() else 0.5
    libre = ~fixe
    for _ in range(40):  # lissage du côté rempli seulement : pas de marches entre deux vagues de remplissage
        s = np.zeros((n, 3))
        k = np.zeros(n)
        np.add.at(s, a, coul[b])
        np.add.at(k, a, 1.0)
        coul[libre] = (s[libre] / np.maximum(k[libre], 1)[:, None])
    return coul[t]


def etaler(img, plein, passes=6):
    for _ in range(passes):
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            src = np.roll(np.roll(plein, dy, 0), dx, 1)
            cible = src & ~plein
            img[cible] = np.roll(np.roll(img, dy, 0), dx, 1)[cible]
            plein = plein | cible
    return img


def lisser(valeurs, dans, passes=4):
    """Moyenne de voisinage dans la texture, entre pixels du modèle seulement."""
    v = np.zeros(dans.shape)
    v[dans] = valeurs
    m = dans.astype(np.float64)
    for _ in range(passes):
        s, k = v.copy(), m.copy()
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            s += np.roll(np.roll(v, dy, 0), dx, 1)
            k += np.roll(np.roll(m, dy, 0), dx, 1)
        v = np.where(dans, s / np.maximum(k, 1.0), 0.0)
    return v[dans]


# ---------------------------------------------------------------- le travail
try:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(ENTREE))
    lu = lire_modele()
    if lu is None:
        finir("le modèle n'a pas de texture de couleur dépliée")
    P, UV, IM, images = lu
    centre = (P.reshape(-1, 3).max(0) + P.reshape(-1, 3).min(0)) / 2
    N = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
    aire_tri = np.linalg.norm(N, axis=1) / 2
    N = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)
    pts, _, _ = echantillons(P, 20000, 0)
    denses, tri_d, poids_d = echantillons(P, 600000, 1)
    textures = [pixels_de(im) for im in images]

    def couleur_du_modele(tri, poids):
        """Couleur de la texture du modèle en des points de sa surface."""
        out = np.zeros((len(tri), 3), np.float32)
        uv = (UV[tri] * poids[:, :, None]).sum(1)
        for k, tex in enumerate(textures):
            s = IM[tri] == k
            if s.any():
                h, w = tex.shape[:2]
                out[s] = tex[np.clip((uv[s, 1] * h).astype(int), 0, h - 1), np.clip((uv[s, 0] * w).astype(int), 0, w - 1), :3]
        return out

    # 1) La caméra de l'image de référence.
    ref_px = charger_image(IMAGE)
    masque_ref, _ = masque_du_sujet(ref_px)
    if masque_ref.sum() < 50:
        finir("aucun sujet trouvé dans l'image de référence")
    candidats = caler_camera(pts - centre, masque_ref)
    essais = []
    sous = slice(0, 60000)
    coul_denses = couleur_du_modele(tri_d, poids_d)
    coul_d = coul_denses[sous]
    for iou, lc, tg in candidats:
        if iou < candidats[0][0] - 0.06:
            continue
        v = Vue(ref_px, rotation(lc, tg), denses, centre, coul_denses)
        w, x, y, _ = v.voir(denses[sous], N[tri_d[sous]])
        ok = w > 0.5
        ecart = float(np.abs(lire(v.rgb, x[ok], y[ok]) - coul_d[ok]).mean()) if ok.sum() > 200 else 1.0
        essais.append((ecart, iou, lc, tg, v))
    essais.sort(key=lambda e: e[0])
    ecart_cam, iou, lacet, tangage, vue0 = essais[0]
    rapport["camera"] = {"lacet": round(math.degrees(lacet) % 360, 1), "tangage": round(math.degrees(tangage), 1),
                         "silhouette": round(float(iou), 3), "ecart_couleur": round(ecart_cam, 3),
                         "vues_essayees": len(essais)}
    if iou < IOU_MIN:
        finir(f"la silhouette du modèle ne ressemble pas à l'image de référence ({iou:.2f})")

    # Les autres vues (--vue image:lacet:tangage), calées autour de l'angle annoncé.
    vues = []
    for texte in VUES_EN_PLUS:
        morceaux = texte.rsplit(":", 2)
        if len(morceaux) != 3:
            finir(f"--vue attend image:lacet:tangage (reçu : {texte})")
        px = charger_image(morceaux[0])
        vise = (lacet + math.radians(float(morceaux[1])), math.radians(float(morceaux[2])))
        v_iou, v_lc, v_tg = caler_camera(pts - centre, masque_du_sujet(px)[0], autour=vise)[0]
        vues.append(Vue(px, rotation(v_lc, v_tg), denses, centre))
        rapport.setdefault("vues", []).append({"image": morceaux[0], "silhouette": round(float(v_iou), 3),
                                               "lacet": round(math.degrees(v_lc - lacet) % 360, 1),
                                               "tangage": round(math.degrees(v_tg), 1)})
        if v_iou < IOU_MIN:
            finir(f"la silhouette du modèle ne ressemble pas à la vue {morceaux[0]} ({v_iou:.2f})")

    # 2) Le miroir : plan de symétrie du modèle.
    part_sym, n_sym, d_sym = plan_de_symetrie(pts[:6000], denses)
    symetrique = part_sym >= SYMETRIE_MIN
    rapport["symetrie"] = {"part": round(part_sym, 3), "utilisee": bool(symetrique)}

    # 3) Chaque pixel de chaque texture.
    cartes = []
    for k, tex in enumerate(textures):
        h, w = tex.shape[:2]
        tri, poids = carte_des_triangles(UV, IM == k, h, w)
        dans = tri >= 0
        t = tri[dans]
        b = poids[dans].astype(np.float64)
        pos = (P[t] * b[:, :, None]).sum(1)
        nor = N[t]
        nb = np.bincount(t, minlength=len(P)).astype(np.float64)
        aire = aire_tri[t] / np.maximum(nb[t], 1)
        coul = tex[dans][:, :3].astype(np.float64)
        w0, x0, y0, face0 = vue0.voir(pos, nor, coeur=True)   # ce que l'image montre (on y garde le moteur)
        ws, xs, ys, _ = vue0.voir(pos, nor)                   # … et là où on peut y lire une couleur sûre
        c = {"dans": dans, "t": t, "b": b, "pos": pos, "nor": nor, "aire": aire, "coul": coul, "w0": w0,
             "face0": face0, "image0": lire(vue0.rgb, xs, ys), "w_sur": ws, "h": h, "w": w}
        if symetrique:
            pm = pos - 2 * ((pos @ n_sym) - d_sym)[:, None] * n_sym
            nm = nor - 2 * (nor @ n_sym)[:, None] * n_sym
            wm, xm, ym, _ = vue0.voir(pm, nm, tolerance=0.03, pres=0.03, fidele=True)
            c["wm"], c["image_m"] = wm, lire(vue0.rgb, xm, ym)
        else:
            c["wm"], c["image_m"] = np.zeros(len(t)), np.zeros((len(t), 3))
        cartes.append(c)

    def tout(cle):
        return np.concatenate([c[cle] for c in cartes])

    # Les couleurs lues dans l'image sont accordées à la texture du moteur (là où les deux se voient bien).
    bien_vu = tout("w_sur") > 0.8
    gain, decal = accorder(tout("image0")[bien_vu], tout("coul")[bien_vu])
    rapport["accord"] = {"gain": [round(float(x), 3) for x in gain], "decalage": [round(float(x), 3) for x in decal]}

    def accorde(c):
        return np.clip(c * gain + decal, 0.0, 1.0)

    vu_tout, cache_tout = tout("w0") > 0.6, tout("face0") < 0.0  # caché : dos à la caméra, ou derrière une partie
    miroir_tout = cache_tout & (tout("wm") > 0.6)

    def mesure_de(couleurs):
        """Mesure sur toutes les textures à la fois."""
        return mesurer(np.concatenate(couleurs), vu_tout, cache_tout, tout("aire"),
                       (miroir_tout, accorde(tout("image_m"))) if symetrique else None, accorde(tout("image0")))

    rapport["dos_avant"] = mesure_de([c["coul"] for c in cartes])
    ecart_image = float(np.abs(accorde(tout("image0")) - tout("coul"))[bien_vu].mean()) if bien_vu.sum() > 200 else 1.0
    # Écart de couleur entre l'image (accordée) et le modèle, là où l'image le montre : noté pour caler la mesure sur
    # de vrais modèles. Il ne refuse rien : deux sujets de couleurs voisines ne se distinguent pas ainsi.
    rapport["camera"]["ecart_image"] = round(ecart_image, 3)
    rapport["fait"] = True
    if MODE == "mesure" or (MODE == "auto" and not rapport["dos_avant"]["incoherent"]):
        rapport["dos_apres"] = rapport["dos_avant"]
        finir()

    # 4) Peinture du côté caché.
    # a) La texture du moteur, « ravivée » : si le côté caché est délavé, on lui rend l'étendue et le milieu des
    #    couleurs attendues (le flanc vu en miroir s'il y en a assez, sinon le côté vu). Ses détails sont gardés.
    coul_tout = tout("coul")
    if miroir_tout.sum() >= 500:
        g_dos, o_dos = accorder(coul_tout[miroir_tout], accorde(tout("image_m"))[miroir_tout], gain_max=3.0)
        source_ravivage = "miroir"
    else:
        g_dos, o_dos = accorder(coul_tout[cache_tout], coul_tout[vu_tout], gain_max=3.0)
        source_ravivage = "côté vu"
    rapport["ravivage"] = {"gain": [round(float(x), 3) for x in g_dos], "decalage": [round(float(x), 3) for x in o_dos],
                           "d_apres": source_ravivage}
    palette = Palette(coul_tout[vu_tout], tout("aire")[vu_tout])

    # b) La continuité : couleurs connues par coin de triangle (le moteur là où l'image voit le modèle, une autre vue
    #    ou le flanc vu en miroir ailleurs), gagnées de proche en proche sur le reste.
    coins = P.reshape(-1, 3)
    nor_coins = np.repeat(N, 3, axis=0)
    w0c, _, _, _ = vue0.voir(coins, nor_coins, coeur=True)
    uvc = UV.reshape(-1, 2)
    coul_c = np.zeros((len(coins), 3))
    for k, tex in enumerate(textures):
        sel = np.repeat(IM == k, 3)
        h, w = tex.shape[:2]
        coul_c[sel] = tex[np.clip((uvc[sel, 1] * h).astype(int), 0, h - 1),
                          np.clip((uvc[sel, 0] * w).astype(int), 0, w - 1), :3]
    connu_c = w0c > 0.3
    for v in vues:
        wv, xv, yv, _ = v.voir(coins, nor_coins)
        prend = ~connu_c & (wv > 0.3)
        coul_c[prend] = accorde(lire(v.rgb, xv[prend], yv[prend]))
        connu_c |= prend
    if symetrique:
        pm = coins - 2 * ((coins @ n_sym) - d_sym)[:, None] * n_sym
        nm = nor_coins - 2 * (nor_coins @ n_sym)[:, None] * n_sym
        wmc, xmc, ymc, _ = vue0.voir(pm, nm, tolerance=0.03, pres=0.03, fidele=True)
        prend = ~connu_c & (wmc > 0.3)
        coul_c[prend] = accorde(lire(vue0.rgb, xmc[prend], ymc[prend]))
        connu_c |= prend
    lisse = diffuser(P, coul_c.reshape(-1, 3, 3), connu_c.reshape(-1, 3))

    # c) Pixel par pixel. Ce que l'image montre : le moteur, tel quel. Le reste, dans l'ordre : une autre vue ; le
    #    flanc vu en miroir ; la texture du moteur (ravivée si elle était délavée) quand sa couleur existe du côté
    #    vu ; sinon la continuité.
    parts = {"vue": 0.0, "vues": 0.0, "miroir": 0.0, "moteur": 0.0, "continuite": 0.0}
    nouvelles = []
    for k, c in enumerate(cartes):
        n = len(c["t"])
        garde = np.where(c["face0"] > -1.0, np.clip(c["face0"] / 0.20, 0.0, 1.0), 0.0)  # vu, même de biais
        # Un pixel « vu » tout seul au milieu du côté caché (bord de silhouette, grain du tampon de profondeur)
        # resterait un point de l'ancienne couleur : il ne garde que ce que son voisinage garde.
        garde = np.minimum(garde, lisser(garde, c["dans"]))
        fond = (lisse[c["t"]] * c["b"][:, :, None]).sum(1)
        # Moteur tel quel ou ravivé : celui des deux qui ressemble le plus à la couleur attendue à cet endroit (un
        # pixel caché qui n'était pas délavé reste donc comme il est).
        ravive = np.clip(c["coul"] * g_dos + o_dos, 0.0, 1.0)
        d_brut, d_ravive = np.abs(c["coul"] - fond).mean(1), np.abs(ravive - fond).mean(1)
        a = np.clip((d_brut - d_ravive) / 0.06 + 0.5, 0.0, 1.0)[:, None]
        moteur = c["coul"] * (1 - a) + ravive * a
        bon = palette.plausible(moteur).astype(float)
        base = moteur * bon[:, None] + fond * (1 - bon)[:, None]
        somme, poids_vues, plus_fort = np.zeros((n, 3)), np.zeros(n), np.zeros(n)
        for v in vues:
            wv, xv, yv, _ = v.voir(c["pos"], c["nor"])
            somme += accorde(lire(v.rgb, xv, yv)) * wv[:, None]
            poids_vues += wv
            plus_fort = np.maximum(plus_fort, wv)
        wm = c["wm"] * (1 - plus_fort)
        wb = np.maximum(1 - np.maximum(plus_fort, c["wm"]), 0.02)
        total = poids_vues + wm + wb
        cache = (somme + accorde(c["image_m"]) * wm[:, None] + base * wb[:, None]) / total[:, None]
        nouvelles.append(c["coul"] * garde[:, None] + cache * (1 - garde)[:, None])
        reste = c["aire"] * (1 - garde)
        parts["vue"] += float((c["aire"] * garde).sum())
        parts["vues"] += float((reste * poids_vues / total).sum())
        parts["miroir"] += float((reste * wm / total).sum())
        parts["moteur"] += float((reste * wb / total * bon).sum())
        parts["continuite"] += float((reste * wb / total * (1 - bon)).sum())
    somme_parts = sum(parts.values()) or 1.0
    rapport["parts"] = {cle: round(v / somme_parts, 3) for cle, v in parts.items()}
    rapport["dos_apres"] = mesure_de(nouvelles)

    # 5) Les textures sont réécrites (mêmes tailles, même dépliage), le reste du modèle ne change pas.
    for k, (c, tex, im) in enumerate(zip(cartes, textures, images)):
        neuf = tex.copy()
        rgb = neuf[..., :3]
        rgb[c["dans"]] = nouvelles[k].astype(np.float32)
        neuf[..., :3] = etaler(rgb, c["dans"].copy())
        im.pixels.foreach_set(neuf.ravel())
        im.update()
        im.pack()
    rapport["repeint"] = True
    rapport["textures"] = [[int(t.shape[1]), int(t.shape[0])] for t in textures]
    a_un_squelette = any(o.type == "ARMATURE" for o in bpy.data.objects)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(SORTIE), export_format="GLB", export_yup=True,
                              export_animations=a_un_squelette, export_image_format="AUTO",
                              **({"export_animation_mode": "ACTIONS", "export_skins": True} if a_un_squelette else {}))
    if not os.path.exists(SORTIE):
        finir("le modèle repeint n'a pas été écrit")
    finir()
except SystemExit:
    raise
except Exception as e:  # une erreur inattendue ne doit pas laisser un demi-modèle
    import traceback
    traceback.print_exc()
    if os.path.exists(SORTIE):
        os.remove(SORTIE)
    finir(f"{type(e).__name__} : {e}")
