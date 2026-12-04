"""Blender (processeur seulement) : le dos d'un modèle 3D est mesuré, puis repeint s'il n'est pas cohérent avec l'avant.

Un modèle fait depuis UNE image a un côté que l'image ne montre pas : le moteur l'invente, souvent délavé ou d'une
autre teinte (SUIVI P-125). Ce script garde la forme, le dépliage et tout ce que l'image montre, et ne repeint que
le reste :

  1. la caméra de l'image de référence est retrouvée (silhouette du modèle calée sur celle de l'image ; entre deux
     vues qui se valent, celle où la texture du modèle ressemble le plus à l'image) ;
  2. chaque pixel de la texture sait s'il est vu par cette caméra (tampon de profondeur) ;
  3. MESURE, sans IA : les couleurs du côté caché sont comparées à celles du côté vu (teintes absentes de l'avant,
     clarté, saturation, plein dos éclairci qui a perdu ses tons sombres) et, là où le modèle est symétrique, au
     flanc vu en miroir ;
  4. PEINTURE du côté caché, dans l'ordre : une vraie vue si on en donne (--vue), le flanc vu en miroir quand le
     modèle est symétrique (lu au pixel dans l'image, donc net), sinon la texture du moteur recolorée : son « fond »
     (la couleur sans les détails) est remplacé par celui du côté vu le plus proche en suivant la surface, et ses
     détails sont gardés, avec le contraste du côté vu. Les couleurs lues dans l'image sont d'abord accordées à la
     texture du moteur (même clarté, même teinte qu'à l'avant) ;
  5. la mesure est refaite. Le rapport garde les deux.

Ce que l'image ne montre nulle part (ni en face, ni en miroir, ni sur une autre vue) garde les détails que le
moteur a inventés : la couleur est juste, le dessin ne l'est pas forcément. Les vraies vues de dos (étape 2b de
P-125) entrent par --vue-dos : une seule suffit, celle qui regarde le sujet de dos.

Usage : blender -b --factory-startup --python-exit-code 1 -P peindre_dos.py -- modele.glb image.png sortie.glb
            rapport.json [--mode auto|toujours|mesure] [--vue image.png:lacet:tangage ...] [--vue-dos image.png ...]
            [--couleurs image|moteur] [--symetrie-min 0.90] [--masque masque.png]
            [--vue-ajoutee image:lacet:tangage ...]
  --mode auto     : repeint seulement si la mesure dit « incohérent » (par défaut)
  --mode toujours : repeint dans tous les cas ; --mode mesure : mesure seulement, n'écrit pas de modèle
  --vue f:l:t     : une autre vue du même sujet, prise en tournant de l degrés autour de lui depuis la caméra de
                    l'image de référence (180 : de dos), à t degrés au-dessus de l'horizon
  --vue-dos f     : une vue de l'arrière du sujet dont on ne sait pas l'angle (vue fabriquée par un modèle d'images :
                    il ne suit sa consigne d'angle qu'à 45 degrés près). Son angle réel est cherché du côté de
                    l'arrière du modèle, par la silhouette puis par la couleur, et écrit dans le rapport. Une vue qui
                    ne se cale pas est écartée (le rapport dit pourquoi), sans arrêter le travail : fond pas blanc,
                    silhouette trop différente, ou vue qui se cale aussi bien devant le modèle que derrière
  --couleurs image : toute la texture est ramenée aux couleurs de l'image de référence quand le moteur l'a rendue
                    plus pâle ou plus terne (par défaut ; le modèle est alors écrit même si le dos n'est pas repeint,
                    et le rapport porte « ecrit ») ; --couleurs moteur : la texture garde les couleurs du moteur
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
# --vue-ajoutee image:lacet:tangage : une vue REDESSINÉE (rendu du modèle repassé en image-à-image, 02/12). Elle ne
# remplace que ce qu'aucune vraie vue ne montre (ni l'image, ni le miroir, ni --vue / --vue-dos), et seulement là où
# elle voit la surface franchement (Le Mur v3 : une vue du dessus redessinée avait sali le haut des bras).
VUES_AJOUTEES = [argv[i + 1] for i, a in enumerate(argv) if a == "--vue-ajoutee"]
AJOUTEE_FACE = (0.62, 0.78)  # cosinus : rien sous 0,62 (plus de ~52° de biais), en plein au-dessus de 0,78 (~39°)
VUES_DE_DOS = [argv[i + 1] for i, a in enumerate(argv) if a == "--vue-dos"]
COULEURS = argv[argv.index("--couleurs") + 1] if "--couleurs" in argv else "image"

# Seuils de la mesure (parts de 0 à 1 ; couleurs de 0 à 1). Calés sur les animaux d'essai, à revoir sur de vrais cas.
HORS_TEINTE_MAX = 0.35   # part du côté caché dont la teinte n'existe pas du côté vu
AVANT_ANGLE_MAX = 70.0   # au-delà de cet angle entre l'avant trouvé et la caméra, l'image est un profil : sens pas sûr
PART_CACHEE_MAX = 0.95   # une image montre au moins le vingtième de la surface, sinon elle n'est pas celle du modèle
CLARTE_MAX = 0.20        # écart de clarté moyenne entre le côté caché et le côté vu
CLARTE_RAPPORT = 0.60    # … ou côté caché sous cette part de la clarté du côté vu (un pelage sombre ne peut pas
                         # perdre 0,20 de clarté : son dos noirci ne passait pas le seuil d'au-dessus)
SATURATION_MIN = 0.80    # saturation du côté caché, en part de celle du côté vu (si l'avant est coloré ; 0,55 avant le 02/12 :
                         # pangolin TripoSG 0,78, écureuil 0,62, aigle 0,73, gris et pâles d'après le contrôle par vision)
DELAVE_CLARTE = 0.10     # plein dos plus clair que le côté vu de plus que cela…
DELAVE_SOMBRES = 0.08    # … et dont les tons sombres (10 % les plus sombres) sont remontés d'autant : délavé (0,10 avant le
                         # 02/12 : le nouveau pangolin du PC, pâle partout d'après l'API, passait à 0,088)
DETAIL_MIN = 0.80        # détail du plein dos en part de celui du côté vu : en dessous, « dos sans détail » (02/12, sur 21
                         # modèles du PC : pangolin TripoSG 0,79, Ondoire 0,65, martinet 0,70 ; dos justes 0,83 à 1,20)
MIROIR_MAX = 0.10        # écart moyen de couleur avec le flanc vu en miroir…
MIROIR_RAPPORT = 2.0     # … quand il dépasse ce multiple de l'écart du côté vu avec l'image
COULEURS_PAREILLES = 0.03  # --couleurs image : sous cet écart moyen entre la texture et l'image, là où l'image montre
                           # le modèle, la texture a déjà les couleurs de l'image et n'est pas touchée (une texture
                           # projetée depuis l'image : 0,00 à 0,01 ; les modèles SPAR3D du PC : 0,05 à 0,12)
IOU_MIN = 0.55           # silhouette trop différente de l'image : on ne repeint pas
IOU_VUE_DOS = 0.70       # --vue-dos : silhouette exigée d'une vue de dos (plus que pour l'image de référence : rien d'autre ne la vérifie)
MARGE_DEVANT = 0.08      # --vue-dos : elle se cale derrière le modèle mieux que devant d'au moins cela (modèle non symétrique)
FOND_BLANC_MIN = 0.70    # --vue-dos : part du bord de l'image qui est claire et neutre (sinon : ciel, décor, pas de détourage sûr)
ARRIERE_FACE = 0.15      # --vue-dos : elle peint ce dont la normale est à moins de cela vers l'avant (fondu jusqu'à −0,15)
ARRIERE_MIN = 75.0       # --vue-dos : la caméra est à plus de cet angle de l'avant du modèle (quand l'avant est sûr)
SOUS_HORIZON = 0.08      # une caméra placée sous l'horizon doit faire mieux que les autres d'au moins cela pour être crue
CANDIDATS = 12           # vues essayées pour retrouver la caméra (les meilleures par la silhouette)
POIDS_COULEUR = 3.0      # choix de la caméra : silhouette moins tant de fois l'écart de couleur avec l'image
SYMETRIE_MIN = 0.75      # (0,90 avant le 02/12 : le loup, 0,85, perdait son miroir) part de la surface qui retombe sur le modèle une fois passée dans le miroir
# Le miroir sert dès 0,75, mais un modèle n'a la même silhouette de face et de dos qu'au-dessus de 0,90 : en dessous,
# une vue donnée pour le dos qui se cale aussi bien devant reste écartée (« vue de l'avant », chouette du PC).
SYMETRIE_SILHOUETTE = 0.90
MOITIE_LOIN_ANGLE = 20.0  # image à au moins tant de degrés de l'avant : un point éloigné peut prendre son jumeau
JUMEAU_ECART = 0.08       # … s'il en diffère de plus que cela (couleurs de 0 à 1), pleinement au double
# --symetrie-min : seuil choisi à l'appel (essai « miroir recalé » du 02/12 : le loup, 0,85, était juste sous le
# seuil ; chaque point lu en miroir est de toute façon vérifié un à un : tolérance, voisin proche, même face).
MASQUE_IMAGE = argv[argv.index("--masque") + 1] if "--masque" in argv else ""
APLATS = "--aplats" in argv
APLATS_K = int(argv[argv.index("--aplats-k") + 1]) if "--aplats-k" in argv else 5
APLATS_PETITE = 0.04
APLATS_VOISINS = 60
# --carte fichier.npz : part de chaque texel peinte par une VRAIE vue (image, miroir, --vue, --vue-dos), de 0 à 1, par
# texture et dans l'ordre des pixels de Blender. Sert à garder, au pixel près, ce qu'une version de référence tient
# de vraies vues (outils de fusion et de contrôle des versions, 02/12).
CARTE = argv[argv.index("--carte") + 1] if "--carte" in argv else ""
if "--symetrie-min" in argv:
    SYMETRIE_MIN = float(argv[argv.index("--symetrie-min") + 1])
GARDE_FACE = 0.10        # ce qui est tourné vers la caméra de plus que cela (0 : de profil, 1 : de face) est gardé tel quel
GRILLE = 32              # couleur de fond : cases par côté de la grille autour du modèle…
GRILLE_PASSES = 4        # … et passes d'adoucissement (le fond ne garde pas les détails)
GRILLE_LISSAGE = 12      # passes de lissage du fond porté le long de la surface, là où rien n'est connu
FOND_PAREIL = 0.03       # écart entre le fond du côté caché et le fond attendu : en dessous, on ne touche à rien…
FOND_AUTRE = 0.09        # … au-dessus, le fond du côté caché est remplacé en entier
DELAVE_PEU = 0.30        # un point parti de moins que cela du fond attendu vers le fond délavé n'est pas corrigé…
DELAVE_TOUT = 0.70       # … parti de plus que cela, il l'est en entier
CONTRASTE_MAX = 2.0      # le détail d'un dos délavé est renforcé au plus de tant

t0 = time.time()
rapport = {"fait": False, "repeint": False, "ecrit": False, "modele": ENTREE, "image": IMAGE, "mode": MODE}


def finir(erreur=None):
    rapport["duree_s"] = round(time.time() - t0, 1)
    if erreur:
        rapport["non_fait"] = erreur
        rapport["repeint"] = rapport["ecrit"] = False
    # Pas de modèle écrit cette fois : celui d'un passage d'avant ne doit pas rester à sa place.
    if not rapport["ecrit"] and os.path.exists(SORTIE) and os.path.abspath(SORTIE) != os.path.abspath(ENTREE):
        os.remove(SORTIE)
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
    if im.is_float:
        # Une image à plus de 8 bits par couche (PNG 16 bits) est rendue en linéaire par Blender, les textures et
        # les images 8 bits en sRGB : on la ramène en sRGB pour comparer les mêmes valeurs.
        c = np.clip(px[..., :3], 0.0, 1.0)
        px[..., :3] = np.where(c <= 0.0031308, 12.92 * c, 1.055 * np.power(c, 1 / 2.4) - 0.055)
    return px


def part_de_fond_blanc(px):
    """Part du bord d'une image qui est claire et neutre (1 pour une image détourée). Une vue fabriquée avec un ciel
    ou un sol ne se détoure pas sûrement : son sujet ne peut pas être calé sur le modèle."""
    if px[..., 3].min() < 0.5:
        return 1.0
    rgb = px[..., :3]
    e = max(2, min(rgb.shape[:2]) // 50)
    bord = np.concatenate([rgb[:e].reshape(-1, 3), rgb[-e:].reshape(-1, 3), rgb[:, :e].reshape(-1, 3),
                           rgb[:, -e:].reshape(-1, 3)])
    return float(((bord.min(1) > 0.80) & (bord.max(1) - bord.min(1) < 0.10)).mean())


def masque_du_sujet(px, pas_max=0.035, ecart_max=0.30):
    """Le sujet d'une image : sa transparence si elle en a une (détourage du moteur 3D : le plus sûr). Sinon, tout ce
    que le fond n'atteint pas depuis les bords : le fond est clair et neutre, il peut être en dégradé ou porter une
    ombre douce (on avance de proche en proche tant que la couleur change peu). Un pelage blanc sur fond blanc peut
    être pris pour du fond : Vue le rattrape avec la silhouette du modèle. Rend (masque, précis ou non)."""
    alpha = px[..., 3]
    if alpha.min() < 0.5:
        return sans_miettes(alpha > 0.5), True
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
    return sans_miettes(~grand), False


def sans_miettes(m, part=0.03):
    """Le masque sans ses miettes : seuls restent le plus gros morceau et ceux qui font au moins `part` de sa surface.
    Deux pixels oubliés par un détourage ou une tache dans un coin déplaceraient la boîte du sujet, donc toute la
    lecture de l'image. Les morceaux sont comptés sur une grille réduite (256 cases au plus par côté) : ce qui est à
    moins d'une case du sujet (moustaches, poils) lui reste attaché."""
    h, w = m.shape
    pas = max(1, -(-max(h, w) // 256))
    hh, ww = -(-h // pas), -(-w // pas)
    plein = np.zeros((hh * pas, ww * pas), bool)
    plein[:h, :w] = m
    g = plein.reshape(hh, pas, ww, pas).any((1, 3))
    if not g.any():
        return m
    num = np.where(g, np.arange(1, hh * ww + 1).reshape(hh, ww), 0)
    while True:  # chaque case prend le plus grand numéro de son morceau, de proche en proche
        n = num.copy()
        n[1:] = np.maximum(n[1:], num[:-1])
        n[:-1] = np.maximum(n[:-1], num[1:])
        n[:, 1:] = np.maximum(n[:, 1:], num[:, :-1])
        n[:, :-1] = np.maximum(n[:, :-1], num[:, 1:])
        n[1:, 1:] = np.maximum(n[1:, 1:], num[:-1, :-1])
        n[:-1, :-1] = np.maximum(n[:-1, :-1], num[1:, 1:])
        n[1:, :-1] = np.maximum(n[1:, :-1], num[:-1, 1:])
        n[:-1, 1:] = np.maximum(n[:-1, 1:], num[1:, :-1])
        n[~g] = 0
        if (n == num).all():
            break
        num = n
    tailles = np.bincount(num.ravel())
    tailles[0] = 0
    garde = (tailles >= part * tailles.max())[num] & g
    return m & np.repeat(np.repeat(garde, pas, 0), pas, 1)[:h, :w]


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
        # Le tampon de profondeur a toujours environ 512 cases de côté : avec une petite image, une case par pixel
        # couvrirait plus de profondeur que la tolérance, et une surface vue de biais serait prise pour cachée.
        self.K = max(h, w) / 512
        x, y, z = self.vers_image(Q)
        Z = np.full((int(h / self.K) + 2, int(w / self.K) + 2), -np.inf, np.float32)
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
        # Pour savoir ce qui est vu (coeur), le masque entier ; pour y lire une couleur, le masque érodé.
        sujet = self.masque[yi, xi] if coeur else self.sur[yi, xi]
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


def caler_camera(pts, masque, autour=None, garder=None):
    """Lacet et tangage (radians) de la caméra dont la silhouette du modèle ressemble le plus au masque.
    Rend la liste des meilleures vues [(ressemblance, lacet, tangage)], la meilleure d'abord, espacées d'au moins
    14 degrés de lacet : la silhouette seule ne suffit pas à choisir (un animal de profil et le même de trois quarts
    se ressemblent), c'est la couleur qui tranche ensuite.
    `autour` (lacet, tangage) : la recherche se fait à 18 degrés de cet angle, et ne rend que la meilleure vue.
    `garder(lacet, tangage)` : seules les vues pour lesquelles elle dit vrai sont essayées."""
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
            if garder is None or garder(lc, tg):
                essais.append((ressemblance(lc, tg), lc, tg))
    essais.sort(key=lambda e: -e[0])
    gardes = []
    for e in essais:
        if all(abs((e[1] - g[1] + math.pi) % (2 * math.pi) - math.pi) > math.radians(14) for g in gardes):
            gardes.append(e)
        if len(gardes) >= CANDIDATS:
            break
    affines = []
    for iou, lc, tg in gardes[:CANDIDATS] if autour is None else gardes[:1]:
        meilleur = (iou, lc, tg)
        for dt in np.radians([-6, -3, 0, 3, 6]):
            for dl in np.radians(np.arange(-6, 6.1, 1.5)):
                if garder is not None and not garder(lc + dl, tg + dt):
                    continue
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


def quantile(valeurs, poids, q):
    """Quantile pondéré (q de 0 à 1)."""
    ordre = np.argsort(valeurs)
    cumul = np.cumsum(poids[ordre])
    return float(valeurs[ordre][min(int(np.searchsorted(cumul, q * cumul[-1])), len(ordre) - 1)])


def mesurer(couleur, vu, cache, aire, miroir=None, image_vue=None, loin=None):
    """Le côté caché ressemble-t-il au côté vu ? Tout est pondéré par la surface réelle des pixels de texture.
    `loin` : la part du côté caché qui tourne le dos à la caméra (le « plein dos »), là où un moteur délave."""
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
    clair_vu = float((la * wa).sum())
    if abs(m["clarte"]) > CLARTE_MAX:
        raisons.append("dos plus clair que l'avant" if m["clarte"] > 0 else "dos plus sombre que l'avant")
    elif clair_vu > 0.10 and clair_vu + m["clarte"] < CLARTE_RAPPORT * clair_vu:
        raisons.append("dos plus sombre que l'avant")
    if m["saturation"] is not None and m["saturation"] < SATURATION_MIN:
        raisons.append("dos délavé")
    if loin is not None and loin.sum() > 50:
        # Dos délavé, tel qu'on le voit sur les modèles SPAR3D du PC (01/12) : le plein dos est plus clair que
        # l'avant ET il a perdu ses tons sombres (écureuil : clarté +0,16, sombres +0,17 ; pangolin : +0,15 et
        # +0,20 ; chouette et blaireau, dont le dos est juste : +0,04 et −0,09).
        ll = teinte_clarte(couleur[loin])[0]
        wl = aire[loin] / aire[loin].sum()
        m["clarte_dos"] = round(float((ll * wl).sum() - (la * wa).sum()), 3)
        m["sombres_dos"] = round(quantile(ll, wl, 0.10) - quantile(la, wa, 0.10), 3)
        if m["clarte_dos"] > DELAVE_CLARTE and m["sombres_dos"] > DELAVE_SOMBRES and "dos délavé" not in raisons:
            raisons.append("dos délavé")
        # Dos en aplat (TripoSG + texture projetée, 02/12 : le dos du pangolin est une masse grise sans écailles,
        # que la clarté et les teintes ne voient pas) : le détail (écart type de la clarté) du plein dos, en part de
        # celui du côté vu.
        def detail(l, w):
            moy = float((l * w).sum())
            return float(np.sqrt(((l - moy) ** 2 * w).sum()))
        d_vu = detail(la, wa)
        m["detail_dos"] = round(detail(ll, wl) / d_vu, 3) if d_vu > 0.02 else None
        if m["detail_dos"] is not None and m["detail_dos"] < DETAIL_MIN and "dos sans détail" not in raisons:
            raisons.append("dos sans détail")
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


def voisins(a):
    """Somme des six voisins de chaque case d'une grille (rien au-delà du bord)."""
    s = np.zeros_like(a)
    s[1:] += a[:-1]
    s[:-1] += a[1:]
    s[:, 1:] += a[:, :-1]
    s[:, :-1] += a[:, 1:]
    s[:, :, 1:] += a[:, :, :-1]
    s[:, :, :-1] += a[:, :, 1:]
    return s


def cases_de(pos, bas, taille, cases):
    """Case de chaque point dans une grille de `cases` de côté autour du modèle : (indices, origine, pas)."""
    pas = taille * 1.04 / cases
    orig = bas - taille * 0.02
    return np.clip(((pos - orig) / pas).astype(int), 0, cases - 1), orig, pas


class Grille:
    """Couleur « de fond » autour du modèle : la moyenne des couleurs qu'on lui donne, case par case, adoucie, puis
    portée de proche en proche dans les cases vides, d'abord le long de la surface du modèle (`coque` : les cases
    qu'elle traverse), ensuite partout. Elle répond donc en tout point de la surface par la couleur connue la plus
    proche en suivant la surface : le dessus du dos reçoit la couleur du haut des flancs, pas celle du ventre qui est
    juste de l'autre côté du corps. Deux morceaux du modèle qui ne se touchent pas se passent quand même la couleur."""

    def __init__(self, pos, coul, poids, bas, taille, coque=None, cases=GRILLE, passes=GRILLE_PASSES):
        self.G = cases
        i, self.orig, self.pas = cases_de(pos, bas, taille, cases)
        plat = (i[:, 0] * cases + i[:, 1]) * cases + i[:, 2]
        k = np.bincount(plat, poids, cases ** 3).reshape((cases,) * 3)
        s = np.stack([np.bincount(plat, poids * coul[:, c], cases ** 3) for c in range(3)], -1).reshape((cases,) * 3 + (3,))
        plein = k > 1e-9 * max(float(k.max()), 1e-30)
        for _ in range(passes):  # adoucie entre cases connues seulement : rien ne passe à travers le corps
            s, k = (s + voisins(s)) * plein[..., None], (k + voisins(k)) * plein
        c = np.where(plein[..., None], s / np.maximum(k, 1e-300)[..., None], 0.0)
        self.vide = not plein.any()
        self.connu = connu = plein.copy()

        def porter(plein, ou):
            """Les cases vides de `ou` prennent, de proche en proche, la couleur des cases pleines voisines."""
            while True:
                n = voisins(plein.astype(np.float64))
                gagne = ~plein & (n > 0) & ou
                if not gagne.any():
                    return plein
                c[gagne] = voisins(c * plein[..., None])[gagne] / n[gagne][:, None]
                plein = plein | gagne

        def lisser_les_gagnees(libre, avec):
            """Les cases gagnées sont lissées entre elles (seules les cases `avec` comptent, les autres ne bougent
            pas) : une tache de couleur au bord du côté vu ne laisse pas une traînée sur tout le dos."""
            m = avec.astype(np.float64)
            for _ in range(GRILLE_LISSAGE):
                c[libre] = ((c + voisins(c * m[..., None])) / (1 + voisins(m))[..., None])[libre]

        tout_ = np.ones((cases,) * 3, bool)
        if coque is not None and not self.vide:
            plein = porter(plein, coque)
            lisser_les_gagnees(plein & ~connu, plein)
        if not self.vide:
            porter(plein, tout_)
        un = voisins(np.ones((cases,) * 3))
        for _ in range(2):       # les vagues de remplissage ne laissent pas de marches
            c = (c + voisins(c)) / (1 + un)[..., None]
        self.c = c

    def lire(self, pos):
        """Couleur de fond en des points, entre les centres des cases."""
        f = np.clip((pos - self.orig) / self.pas - 0.5, 0.0, self.G - 1.001)
        i = f.astype(int)
        d = f - i
        out = np.zeros((len(pos), 3))
        for dx in (0, 1):
            for dy in (0, 1):
                for dz in (0, 1):
                    w = ((d[:, 0] if dx else 1 - d[:, 0]) * (d[:, 1] if dy else 1 - d[:, 1])
                         * (d[:, 2] if dz else 1 - d[:, 2]))
                    out += self.c[i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz] * w[:, None]
        return out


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
    if MODE not in ("auto", "toujours", "mesure"):
        finir(f"--mode : auto, toujours ou mesure (reçu : {MODE})")
    if COULEURS not in ("image", "moteur"):
        finir(f"--couleurs : image ou moteur (reçu : {COULEURS})")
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
    sous = slice(0, 60000)
    coul_denses = couleur_du_modele(tri_d, poids_d)
    coul_d = coul_denses[sous]

    def essayer(iou, lc, tg):
        """Une vue candidate : (note, écart de couleur, silhouette, lacet, tangage, vue). La note est la silhouette
        moins l'écart de couleur entre l'image et la texture du modèle là où cette vue le montre : la texture du
        moteur vient de l'image, elle ne lui ressemble que sous la bonne caméra."""
        v = Vue(ref_px, rotation(lc, tg), denses, centre, coul_denses)
        w, x, y, _ = v.voir(denses[sous], N[tri_d[sous]])
        ok = w > 0.5
        ecart = float(np.abs(lire(v.rgb, x[ok], y[ok]) - coul_d[ok]).mean()) if ok.sum() > 200 else 1.0
        return (iou - POIDS_COULEUR * ecart, ecart, iou, lc, tg, v)

    P0 = pts - centre
    G = 128
    cible, (bx0, bx1, by0, by1) = reduire_masque(masque_ref, G)
    forme_cible = (bx1 - bx0) / max(by1 - by0, 1)

    def essayer_vue(lc, tg):
        """Comme essayer, pour une vue dont la silhouette n'a pas encore été comparée à celle de l'image."""
        Q = P0 @ rotation(lc, tg).T
        sil = silhouette(Q, G)
        forme = np.ptp(Q[:, 0]) / max(np.ptp(Q[:, 1]), 1e-9)
        iou = (sil & cible).sum() / max((sil | cible).sum(), 1) * min(forme / forme_cible, forme_cible / forme)
        return essayer(float(iou), lc, tg)

    def choisir(essais):
        """La meilleure vue. Une image de référence montre son sujet à hauteur d'yeux ou d'un peu au-dessus, presque
        jamais d'en dessous : une caméra sous l'horizon ne gagne que si elle fait nettement mieux. Vu sur le PC
        (02/12) : un pangolin et une tortue SPAR3D calés à −12 et −18 degrés, 60 à 90 degrés à côté de la vraie
        caméra, pour 0,02 à 0,05 de mieux ; le sens du modèle, lu du côté de la caméra, en sortait faux."""
        essais.sort(key=lambda e: -e[0])
        dessus = [e for e in essais if e[4] > -1e-6]
        if dessus and essais[0][4] < -1e-6 and essais[0][0] - dessus[0][0] < SOUS_HORIZON:
            return dessus[0]
        return essais[0]

    essais = [essayer(*c) for c in candidats]
    essais.sort(key=lambda e: -e[0])
    # La jumelle : un modèle symétrique vu de l'autre côté de son plan de symétrie, la caméra passée de l'autre côté
    # de l'horizon, a exactement la même silhouette (un animal de profil vu d'un peu au-dessus, et le même vu de
    # l'autre flanc d'un peu au-dessous). Seule la couleur les départage : on essaie la jumelle des deux meilleures.
    n_plan = plan_de_symetrie(pts[:6000], denses)[1]
    if n_plan is not None:
        for e in essais[:2]:
            axe = rotation(e[3], e[4])[2]
            jumelle = -(axe - 2 * float(axe @ n_plan) * n_plan)
            essais.append(essayer_vue(math.atan2(jumelle[0], -jumelle[1]),
                                      math.asin(float(np.clip(jumelle[2], -1.0, 1.0)))))
    meilleur = choisir(essais)
    # Affinage autour de la meilleure, sur la même note (silhouette et couleur).
    for dt in np.radians([-6.0, 0.0, 6.0]):
        for dl in np.radians([-6.0, -3.0, 3.0, 6.0] if dt == 0 else [-4.0, 0.0, 4.0]):
            essais.append(essayer_vue(meilleur[3] + dl, meilleur[4] + dt))
    _, ecart_cam, iou, lacet, tangage, vue0 = choisir(essais)
    masque = charger_image(MASQUE_IMAGE)[..., :3] if MASQUE_IMAGE else None
    rapport["camera"] = {"lacet": round(math.degrees(lacet) % 360, 1), "tangage": round(math.degrees(tangage), 1),
                         "silhouette": round(float(iou), 3), "ecart_couleur": round(ecart_cam, 3),
                         "vues_essayees": len(essais)}
    if iou < IOU_MIN:
        finir(f"la silhouette du modèle ne ressemble pas à l'image de référence ({iou:.2f})")
    if ecart_cam >= 1.0:
        finir("l'image ne montre presque rien du modèle (faces du maillage retournées ?)")

    # 2) Le miroir : plan de symétrie du modèle.
    part_sym, n_sym, d_sym = plan_de_symetrie(pts[:6000], denses)  # (refait : le même qu'au choix de la caméra)
    symetrique = part_sym >= SYMETRIE_MIN
    # L'avant du modèle : la direction horizontale de son plan de symétrie, du côté de la caméra de l'image (une
    # image de référence montre le sujet de trois quarts avant). Plus sûr que l'axe long du corps, qui n'est pas
    # celui d'un animal debout (écureuil) ou aux ailes ouvertes (chouette). Lacet à la façon d'orientations.py : la
    # rotation autour de la verticale qui amène l'avant vers +Z du glTF (−Y de Blender).
    l_cam = math.radians(rapport["camera"]["lacet"])
    vers_camera = np.array([math.sin(l_cam), -math.cos(l_cam), 0.0])
    devant = np.array([-n_sym[1], n_sym[0], 0.0])
    if devant @ vers_camera < 0:
        devant = -devant
    angle = float(np.degrees(np.arccos(np.clip(devant @ vers_camera, -1.0, 1.0))))
    rapport["avant"] = {"lacet": round(float(np.degrees(-np.arctan2(devant[0], -devant[1]))), 1),
                        "symetrie": round(float(part_sym), 3), "angle_camera": round(angle, 1),
                        # Une image de plein profil ne dit pas de quel côté est la tête.
                        "sur": bool(angle <= AVANT_ANGLE_MAX)}
    rapport["symetrie"] = {"part": round(part_sym, 3), "utilisee": bool(symetrique)}

    # Les autres vues (--vue image:lacet:tangage), calées autour de l'angle annoncé.
    vues = []
    for texte in VUES_EN_PLUS + VUES_AJOUTEES:
        morceaux = texte.rsplit(":", 2)
        if len(morceaux) != 3:
            finir(f"--vue attend image:lacet:tangage (reçu : {texte})")
        px = charger_image(morceaux[0])
        vise = (lacet + math.radians(float(morceaux[1])), math.radians(float(morceaux[2])))
        v_iou, v_lc, v_tg = caler_camera(pts - centre, masque_du_sujet(px)[0], autour=vise)[0]
        vues.append(Vue(px, rotation(v_lc, v_tg), denses, centre))
        vues[-1].ajoutee = texte in VUES_AJOUTEES
        rapport.setdefault("vues", []).append({"image": morceaux[0], "silhouette": round(float(v_iou), 3),
                                               "lacet": round(math.degrees(v_lc - lacet) % 360, 1),
                                               "tangage": round(math.degrees(v_tg), 1)})
        if v_iou < IOU_MIN:
            finir(f"la silhouette du modèle ne ressemble pas à la vue {morceaux[0]} ({v_iou:.2f})")

    # Les vues de l'arrière dont l'angle n'est pas connu (--vue-dos) : cherchées du côté de l'arrière du modèle.
    # Une vue de trois quarts arrière et la même de trois quarts avant ont la même silhouette sur un modèle
    # symétrique : quand l'avant est sûr, seules les caméras placées derrière sont essayées. Entre celles qui
    # restent, la couleur tranche, là où l'image de référence a montré le modèle (ailleurs, la texture est celle
    # que le moteur a inventée : elle ne prouve rien, et compte comme un accord moyen).
    vu_ref = vue0.voir(denses[sous], N[tri_d[sous]])[0] > 0.5
    derriere = None
    if rapport["avant"]["sur"]:
        derriere = lambda lc, tg: float(rotation(lc, 0.0)[2] @ devant) < math.cos(math.radians(ARRIERE_MIN))
    for chemin in VUES_DE_DOS:
        fiche = {"image": chemin, "cherchee": "derrière" if derriere else "partout"}
        rapport.setdefault("vues", []).append(fiche)
        try:
            px = charger_image(chemin)
            fiche["fond_blanc"] = round(part_de_fond_blanc(px), 3)
            masque_vue = masque_du_sujet(px)[0]
            if masque_vue.sum() < 50:
                raise ValueError("aucun sujet trouvé dans l'image")
        except Exception as e:
            fiche["ecartee"] = f"image illisible ({e})"
            continue
        if fiche["fond_blanc"] < FOND_BLANC_MIN:
            fiche["ecartee"] = "son fond n'est pas blanc (ciel, sol, décor) : le sujet ne peut pas être détouré"
            continue
        essais_vue = []
        for c_iou, c_lc, c_tg in caler_camera(pts - centre, masque_vue, garder=derriere)[:8]:
            v = Vue(px, rotation(c_lc, c_tg), denses, centre)
            w, x, y, _ = v.voir(denses[sous], N[tri_d[sous]])
            ok = w > 0.5
            connu = ok & vu_ref
            e_connu = float(np.abs(lire(v.rgb, x[connu], y[connu]) - coul_d[connu]).mean()) if connu.sum() else 0.0
            n0 = 0.1 * max(int(ok.sum()), 1)
            ecart = (connu.sum() * e_connu + n0 * ecart_cam) / (connu.sum() + n0)
            essais_vue.append((c_iou - POIDS_COULEUR * ecart, c_iou, c_lc, c_tg, v,
                               float(connu.sum()) / max(int(ok.sum()), 1), e_connu))
        if not essais_vue:
            fiche["ecartee"] = "aucune caméra possible derrière le modèle"
            continue
        essais_vue.sort(key=lambda e: -e[0])
        _, v_iou, v_lc, v_tg, v, part_connue, e_connu = essais_vue[0]
        iou_devant = 0.0
        if derriere:
            # La même vue calée devant le modèle. Un vrai modèle n'est pas symétrique (queue, tête tournée) : une
            # vraie vue de dos se pose nettement mieux derrière que devant (0,13 à 0,16 de mieux sur l'écureuil et le
            # pangolin du PC), une vue de l'avant ou de côté non (0,02 à 0,04 : chouette vue de face, écureuil de
            # trois quarts avant). Sur un modèle symétrique, les deux silhouettes se valent : rien à en tirer.
            devant_vue = caler_camera(pts - centre, masque_vue, garder=lambda lc, tg: not derriere(lc, tg))
            iou_devant = float(devant_vue[0][0]) if devant_vue else 0.0
            fiche["silhouette_devant"] = round(iou_devant, 3)
        fiche.update(silhouette=round(float(v_iou), 3), lacet=round(math.degrees(v_lc - lacet) % 360, 1),
                     tangage=round(math.degrees(v_tg), 1), part_connue=round(part_connue, 3),
                     ecart_connu=round(e_connu, 3))
        if derriere and part_sym < SYMETRIE_SILHOUETTE and iou_devant > v_iou - MARGE_DEVANT:
            fiche["ecartee"] = ("elle se cale aussi bien devant le modèle que derrière "
                                f"({iou_devant:.2f} devant, {v_iou:.2f} derrière) : rien ne dit que c'est une vue de dos")
        elif v_iou < IOU_VUE_DOS:
            fiche["ecartee"] = f"sa silhouette ne ressemble pas à celle du modèle ({v_iou:.2f})"
        elif part_connue > 0.5 and e_connu > ecart_cam + 0.08:
            fiche["ecartee"] = "elle montre surtout l'avant, et ses couleurs n'y sont pas celles de l'image de référence"
        else:
            v.de_dos = True
            v.loin_du_dos = abs((math.degrees(v_lc - lacet) + 180.0) % 360.0 - 180.0 - 180.0) % 360.0
            v.loin_du_dos = min(v.loin_du_dos, 360.0 - v.loin_du_dos)  # écart à la caméra opposée à celle de l'image
            fiche["ecart_au_dos"] = round(v.loin_du_dos, 1)
            vues.append(v)
    # Les vues à l'angle donné d'abord, dans l'ordre reçu ; puis les vues de dos, la plus proche du plein dos (la
    # caméra opposée à celle de l'image de référence) en premier : c'est elle qui montre le plus de côté caché.
    vues.sort(key=lambda v: getattr(v, "loin_du_dos", -1.0))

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
             "dot": nor @ rotation(lacet, tangage)[2],
             "face0": face0, "image0": lire(vue0.rgb, xs, ys), "w_sur": ws, "h": h, "w": w}
        if symetrique:
            pm = pos - 2 * ((pos @ n_sym) - d_sym)[:, None] * n_sym
            nm = nor - 2 * (nor @ n_sym)[:, None] * n_sym
            wm, xm, ym, _ = vue0.voir(pm, nm, tolerance=0.03, pres=0.03, fidele=True)
            c["wm"], c["image_m"] = wm, lire(vue0.rgb, xm, ym)
        else:
            c["wm"], c["image_m"] = np.zeros(len(t)), np.zeros((len(t), 3))
        c["masque0"] = np.zeros(len(t))
        if masque is not None:
            # --masque : ce que l'image montre là ne se pose jamais sur le modèle (l'œil éloigné d'une vue de trois
            # quarts), ni tel quel, ni en miroir : le point prend le miroir de l'autre côté, ou le fond.
            def dans_masque(x, y):
                h_i, w_i = vue0.rgb.shape[:2]
                return lire(masque, x * masque.shape[1] / w_i, y * masque.shape[0] / h_i)[:, 0]
            c["masque0"] = np.clip(dans_masque(xs, ys) * 2.0, 0.0, 1.0)
            if symetrique:
                c["wm"] = c["wm"] * (1.0 - np.clip(dans_masque(xm, ym) * 2.0, 0.0, 1.0))
        cartes.append(c)

    def tout(cle):
        return np.concatenate([c[cle] for c in cartes])

    # Les couleurs lues dans l'image sont accordées à la texture du moteur (là où les deux se voient bien).
    bien_vu = tout("w_sur") > 0.8
    gain, decal = accorder(tout("image0")[bien_vu], tout("coul")[bien_vu])
    rapport["accord"] = {"gain": [round(float(x), 3) for x in gain], "decalage": [round(float(x), 3) for x in decal]}

    def accorde(c):
        return np.clip(c * gain + decal, 0.0, 1.0)

    def rendre(c):
        """Le chemin inverse : une couleur de la texture du moteur, ramenée aux couleurs de l'image."""
        return np.clip((c - decal) / gain, 0.0, 1.0)

    # Le moteur rend souvent toute la texture plus pâle que l'image (les 19 modèles de la série du 02/12 : « couleurs
    # délavées » partout, côté vu compris). Tout le travail qui suit se fait dans les couleurs du moteur, comme
    # avant ; c'est à l'écriture que la texture entière est ramenée aux couleurs de l'image. Le dessin du moteur ne
    # change pas : même gain et même décalage pour tous les points.
    ecart_couleurs = (float(np.abs(rendre(tout("coul")) - tout("coul"))[bien_vu].mean()) if bien_vu.sum() >= 200
                      else 0.0)
    ramener = COULEURS == "image" and ecart_couleurs > COULEURS_PAREILLES
    rapport["couleurs"] = {"ecart": round(ecart_couleurs, 3), "ramenees": False}

    def ecrire(couleurs):
        """5) Les textures sont réécrites (mêmes tailles, même dépliage), le reste du modèle ne change pas."""
        for c, tex, im, coul in zip(cartes, textures, images, couleurs):
            neuf = tex.copy()
            rgb = neuf[..., :3]
            rgb[c["dans"]] = (rendre(coul) if ramener else coul).astype(np.float32)
            neuf[..., :3] = etaler(rgb, c["dans"].copy())
            im.pixels.foreach_set(neuf.ravel())
            im.update()
            im.pack()
        rapport["textures"] = [[int(t.shape[1]), int(t.shape[0])] for t in textures]
        a_un_squelette = any(o.type == "ARMATURE" for o in bpy.data.objects)
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.export_scene.gltf(filepath=os.path.abspath(SORTIE), export_format="GLB", export_yup=True,
                                  export_animations=a_un_squelette, export_image_format="AUTO",
                                  **({"export_animation_mode": "ACTIONS", "export_skins": True}
                                     if a_un_squelette else {}))
        if not os.path.exists(SORTIE):
            finir("le modèle n'a pas été écrit")
        rapport["ecrit"] = True
        rapport["couleurs"]["ramenees"] = bool(ramener)

    vu_tout, cache_tout = tout("w0") > 0.6, tout("face0") < 0.0  # caché : dos à la caméra, ou derrière une partie
    miroir_tout = cache_tout & (tout("wm") > 0.6)
    loin_tout = cache_tout & (tout("dot") < -0.3)

    def mesure_de(couleurs):
        """Mesure sur toutes les textures à la fois."""
        return mesurer(np.concatenate(couleurs), vu_tout, cache_tout, tout("aire"),
                       (miroir_tout, accorde(tout("image_m"))) if symetrique else None, accorde(tout("image0")),
                       loin_tout)

    rapport["dos_avant"] = mesure_de([c["coul"] for c in cartes])
    if rapport["dos_avant"]["part_cachee"] > PART_CACHEE_MAX:
        finir("l'image ne montre presque rien du modèle (faces du maillage retournées ?)")
    ecart_image = float(np.abs(accorde(tout("image0")) - tout("coul"))[bien_vu].mean()) if bien_vu.sum() > 200 else 1.0
    # Écart de couleur entre l'image (accordée) et le modèle, là où l'image le montre : noté pour caler la mesure sur
    # de vrais modèles. Il ne refuse rien : deux sujets de couleurs voisines ne se distinguent pas ainsi.
    rapport["camera"]["ecart_image"] = round(ecart_image, 3)
    rapport["fait"] = True
    if MODE == "mesure" or (MODE == "auto" and not rapport["dos_avant"]["incoherent"]):
        rapport["dos_apres"] = rapport["dos_avant"]
        if MODE == "auto" and ramener:  # dos cohérent, mais pâle comme tout le reste : les couleurs seulement
            ecrire([c["coul"] for c in cartes])
        finir()

    # 4) Peinture du côté caché.
    for c in cartes:
        garde = np.where(c["face0"] > -1.0, np.clip(c["face0"] / GARDE_FACE, 0.0, 1.0), 0.0)  # vu, même de biais
        # Un pixel « vu » tout seul au milieu du côté caché (bord de silhouette, grain du tampon de profondeur)
        # resterait un point de l'ancienne couleur : il ne garde que ce que son voisinage garde. Le bord d'une
        # vraie plage vue, lui, n'est pas rogné : ce que l'image montre ne change pas.
        autour = lisser(garde, c["dans"])
        c["garde"] = np.where(autour < 0.3, np.minimum(garde, autour), garde) * (1.0 - c["masque0"])
        if symetrique and rapport["avant"]["angle_camera"] >= MOITIE_LOIN_ANGLE:
            # Image de trois quarts d'un sujet symétrique (02/12, « 3e œil » du loup sur le chanfrein) : l'œil du côté
            # éloigné, que l'image montre au bord du museau, tombait sur le haut du museau du modèle (sa forme n'est
            # pas exactement celle de l'image). Un point vu dont le jumeau en miroir est PLUS PRÈS de la caméra, et
            # dont la couleur lue dans l'image ne ressemble pas à celle de ce jumeau, prend la couleur du jumeau : la
            # vue de près l'emporte. Là où les deux se ressemblent (le pelage du chanfrein), rien ne change.
            pm = c["pos"] - 2 * ((c["pos"] @ n_sym) - d_sym)[:, None] * n_sym
            loin = ((pm - c["pos"]) @ vers_camera > 0).astype(float)
            ecart = np.abs(c["image0"] - c["image_m"]).mean(1)
            different = np.clip((ecart - JUMEAU_ECART) / JUMEAU_ECART, 0.0, 1.0)
            c["garde"] = c["garde"] * (1.0 - loin * different * c["wm"])
        somme, poids_vues, plus_fort = np.zeros((len(c["t"]), 3)), np.zeros(len(c["t"])), np.zeros(len(c["t"]))
        poids, couleurs, faces = [], [], []
        somme_aj, poids_aj = np.zeros((len(c["t"]), 3)), np.zeros(len(c["t"]))
        for v in [v for v in vues if getattr(v, "ajoutee", False)]:
            wv, xv, yv, _ = v.voir(c["pos"], c["nor"])
            franc = np.clip((c["nor"] @ v.R[2] - AJOUTEE_FACE[0]) / (AJOUTEE_FACE[1] - AJOUTEE_FACE[0]), 0.0, 1.0)
            wv = wv * franc * (1.0 - poids_aj)
            somme_aj += accorde(lire(v.rgb, xv, yv)) * wv[:, None]
            poids_aj += wv
        c["aj_couleur"], c["aj_poids"] = somme_aj / np.maximum(poids_aj, 1e-9)[:, None], poids_aj
        vraies = [v for v in vues if not getattr(v, "ajoutee", False)]
        for v in vraies:
            wv, xv, yv, _ = v.voir(c["pos"], c["nor"])
            if getattr(v, "de_dos", False) and rapport["avant"]["sur"]:
                # Une vue de dos ne peint que ce qui regarde vers l'arrière du sujet : sa tête n'a pas la même pose
                # que celle du modèle, et son œil, posé sur la joue cachée, ferait un deuxième œil à côté du vrai.
                wv = wv * np.clip((ARRIERE_FACE - c["nor"] @ devant) / (2 * ARRIERE_FACE), 0.0, 1.0)
            poids.append(wv)
            couleurs.append(accorde(lire(v.rgb, xv, yv)))
            faces.append(np.where(wv > 0, c["nor"] @ v.R[2], -2.0))
        # Deux vues d'un sujet fabriquées à part n'ont pas tout à fait la même pose : leur moyenne dédoublerait les
        # détails (vu sur l'écureuil : une guirlande devenait trois guirlandes). Les vues sont donc posées l'une après
        # l'autre : en chaque point, celle qui le voit le plus de face d'abord (02/12, Le Mur v3 : une vue du dessus,
        # donnée avant la vue de dos, peignait le haut du dos qu'elle voyait de biais), et une vue ne peint que ce que
        # les précédentes ont laissé.
        if vraies:
            ordre = np.argsort(-np.stack(faces), axis=0)
            W, Cs = np.stack(poids), np.stack(couleurs)
            idx = np.arange(len(c["t"]))
            for rang in range(len(vraies)):
                k = ordre[rang]
                wv = W[k, idx]
                reste_a_peindre = 1.0 - poids_vues
                somme += Cs[k, idx] * (wv * reste_a_peindre)[:, None]
                poids_vues += wv * reste_a_peindre
                plus_fort = np.maximum(plus_fort, wv)
        if symetrique:
            # Puis chaque vue lue en miroir (02/12, Le Mur peint depuis sa planche : la planche ne montre qu'un
            # profil, et l'autre flanc restait en bandes baveuses). Elle ne peint que ce que les vues directes ont
            # laissé, avec les mêmes garde-fous que le miroir de l'image de référence.
            pm = c["pos"] - 2 * ((c["pos"] @ n_sym) - d_sym)[:, None] * n_sym
            nm = c["nor"] - 2 * (c["nor"] @ n_sym)[:, None] * n_sym
            for v in vraies:
                if getattr(v, "de_dos", False):
                    continue
                wv, xv, yv, _ = v.voir(pm, nm, tolerance=0.03, pres=0.03, fidele=True)
                reste_a_peindre = 1.0 - poids_vues
                somme += accorde(lire(v.rgb, xv, yv)) * (wv * reste_a_peindre)[:, None]
                poids_vues += wv * reste_a_peindre
                plus_fort = np.maximum(plus_fort, wv)
        c["somme_vues"], c["poids_vues"], c["plus_fort"] = somme, poids_vues, plus_fort

    # a) Le fond attendu : en chaque point, la couleur connue la plus proche dans l'espace, sans ses détails. Est
    #    connu ce que l'image montre (texture du moteur), ce qu'une autre vue montre, et le flanc vu en miroir.
    pos_tout, coul_tout, aire_tout = tout("pos"), tout("coul"), tout("aire")
    bas = pos_tout.min(0)
    taille = float(np.ptp(pos_tout, 0).max()) or 1.0
    sources = [(vu_tout, coul_tout, aire_tout)]
    if vues:
        par_vue = tout("plus_fort") > 0.6
        sources.append((par_vue, tout("somme_vues") / np.maximum(tout("poids_vues"), 1e-9)[:, None], aire_tout))
    if symetrique:
        sources.append((miroir_tout, accorde(tout("image_m")), aire_tout))
    # b) Le fond du côté caché, tel que le moteur l'a fait (même grille, même adoucissement).
    libre = 1 - tout("garde")
    moteur_cache = Grille(pos_tout, coul_tout, aire_tout * libre, bas, taille)
    ic, _, _ = cases_de(pos_tout, bas, taille, GRILLE)
    coque = np.zeros((GRILLE,) * 3, bool)
    coque[ic[:, 0], ic[:, 1], ic[:, 2]] = True
    attendu = Grille(np.concatenate([pos_tout[m] for m, _, _ in sources]),
                     np.concatenate([co[m] for m, co, _ in sources]),
                     np.concatenate([ai[m] for m, _, ai in sources]), bas, taille, coque)
    if attendu.vide or moteur_cache.vide:
        finir("rien à repeindre : l'image montre tout le modèle, ou n'en montre rien")
    # Le même fond du côté caché, de plus près (deux fois plus de cases, à peine adouci) : il dit, point par point,
    # si la texture du moteur est délavée à cet endroit.
    moteur_fin = Grille(pos_tout, coul_tout, aire_tout * libre, bas, taille, cases=2 * GRILLE, passes=1)
    def a_changer(c):
        """Part de la correction à faire en chaque point (0 à 1), d'après c["fond_moteur"]."""
        ecart = c["fond_moteur"] - c["fond"]
        # Là où les deux fonds se ressemblent, le moteur a vu juste : on n'y touche pas.
        change = np.clip((np.abs(ecart).mean(1) - FOND_PAREIL) / (FOND_AUTRE - FOND_PAREIL), 0.0, 1.0)
        # Le fond du moteur est une moyenne large : près d'un endroit délavé, il l'est un peu lui aussi, même là où
        # la texture est juste. On ne corrige donc un point que s'il est lui-même parti du fond attendu vers le
        # fond délavé : 0 s'il est resté au fond attendu, 1 s'il est aussi loin que le fond du moteur.
        parti = ((c["fin"] - c["fond"]) * ecart).sum(1) / np.maximum((ecart ** 2).sum(1), 1e-9)
        change = change * np.clip((parti - DELAVE_PEU) / (DELAVE_TOUT - DELAVE_PEU), 0.0, 1.0)
        # Ce qui est tourné vers la caméra mais caché derrière une autre partie (le corps derrière la tête, une
        # patte derrière l'autre) n'est pas recoloré : au bord de ce qui le cache, c'est encore ce que l'image montre.
        return change * np.clip(1.0 - c["dot"] / GARDE_FACE, 0.0, 1.0)

    for c in cartes:
        c["fond"], c["fond_moteur"], c["fin"] = (attendu.lire(c["pos"]), moteur_cache.lire(c["pos"]),
                                                 moteur_fin.lire(c["pos"]))
        c["change"] = a_changer(c)
    # Deuxième passage : le fond du moteur est refait avec les seuls points à corriger. Mêlé à ce qui est juste à
    # côté, il était moins délavé qu'eux, et la correction restait trop courte (un dos encore un peu clair).
    moteur_delave = Grille(pos_tout, coul_tout, aire_tout * libre * tout("change"), bas, taille)
    if not moteur_delave.vide:
        for c in cartes:
            c["fond_moteur"] = moteur_delave.lire(c["pos"])
            c["change"] = a_changer(c)
    # c) Le détail du moteur est gardé. Un dos délavé a aussi perdu du contraste : on lui rend celui du côté vu.
    # La force du détail est son écart médian au fond (pas sa moyenne : la marche entre ce qui est délavé et ce qui
    # ne l'est pas ferait croire à un détail fort).
    pese = aire_tout * libre * tout("change")
    assez = pese > 0.5 * aire_tout
    contraste = 1.0
    if assez.sum() > 200 and vu_tout.sum() > 200:
        fort_vu = quantile(np.abs(coul_tout - tout("fond"))[vu_tout].mean(1), aire_tout[vu_tout], 0.5)
        fort_cache = quantile(np.abs(coul_tout - tout("fond_moteur"))[assez].mean(1), aire_tout[assez], 0.5)
        if fort_cache > 1e-4:
            contraste = float(np.clip(fort_vu / fort_cache, 1.0, CONTRASTE_MAX))
    rapport["contraste"] = round(contraste, 3)

    # d) Pixel par pixel. Ce que l'image montre : le moteur, tel quel. Le reste, dans l'ordre : une autre vue ; le
    #    flanc vu en miroir ; sinon la texture du moteur, dont le fond est remplacé par le fond attendu là où ils
    #    diffèrent.
    def peindre(aplats=None):
        parts = {"vue": 0.0, "vues": 0.0, "miroir": 0.0, "moteur": 0.0, "recolore": 0.0, "redessine": 0.0}
        nouvelles = []
        for k, c in enumerate(cartes):
            garde, ch = c["garde"], c["change"][:, None]
            detail = c["coul"] - c["fond_moteur"]
            base = np.clip(c["coul"] + ch * (c["fond"] - c["fond_moteur"]) + ch * (contraste - 1) * detail, 0.0, 1.0)
            if aplats:
                base = c["aplat"]
            # Ce qui reste du moteur (ni l'image, ni une vraie vue, ni le miroir) prend la vue redessinée, s'il y en a.
            aj = c.get("aj_poids", np.zeros(len(base)))[:, None]
            base = base * (1 - aj) + c.get("aj_couleur", base) * aj
            # Le flanc vu en miroir passe AVANT les autres vues (02/12, loup v3 : une vue du dessus redessinée, qui voyait
            # la joue de biais, recouvrait l'œil peint en miroir) : il vient de l'image de référence, au pixel.
            wm = c["wm"]
            pv = c["poids_vues"] * (1 - wm)
            wb = np.maximum(1 - np.maximum(c["plus_fort"] * (1 - wm), wm), 0.02)
            total = pv + wm + wb
            cache = (c["somme_vues"] * (1 - wm)[:, None] + accorde(c["image_m"]) * wm[:, None]
                     + base * wb[:, None]) / total[:, None]
            nouvelles.append(c["coul"] * garde[:, None] + cache * (1 - garde)[:, None])
            c["couverture"] = garde + (1 - garde) * (pv + wm) / total
            reste = c["aire"] * (1 - garde)
            parts["vue"] += float((c["aire"] * garde).sum())
            parts["vues"] += float((reste * pv / total).sum())
            parts["miroir"] += float((reste * wm / total).sum())
            parts["moteur"] += float((reste * wb / total * (1 - c["change"])).sum())
            parts["recolore"] += float((reste * wb / total * c["change"]).sum())
            parts["redessine"] += float((reste * wb / total * aj[:, 0]).sum())

        return parts, nouvelles
    parts, nouvelles = peindre()
    if APLATS:
        # --aplats (02/12, d'après la comparaison de jonathan) : ce qu'aucune vraie vue ne couvre n'est plus la texture
        # du moteur recolorée (taches, griffes étalées), mais la couleur DOMINANTE de la zone voisine, en aplat. Les
        # zones viennent d'une palette de l'image (k-moyennes) ; les petites zones (griffes, marques, yeux : moins de
        # APLATS_PETITE de ce qui est couvert) ne s'étendent jamais.
        import mathutils
        couv = tout("couverture")
        coul_finale = np.concatenate(nouvelles)
        sur = couv >= 0.5
        px = vue0.rgb[vue0.masque][:, :3]
        rng = np.random.default_rng(0)
        px = accorde(px[rng.choice(len(px), min(20000, len(px)), replace=False)])
        centres = px[rng.choice(len(px), APLATS_K, replace=False)]
        for _ in range(30):
            lab = ((px[:, None] - centres[None]) ** 2).sum(-1).argmin(1)
            centres = np.array([px[lab == q].mean(0) if (lab == q).any() else centres[q] for q in range(APLATS_K)])
        etiq = ((coul_finale[:, None] - centres[None]) ** 2).sum(-1).argmin(1)
        aire = tout("aire")
        part = np.array([aire[sur & (etiq == q)].sum() for q in range(APLATS_K)]) / max(aire[sur].sum(), 1e-9)
        grandes = part >= APLATS_PETITE
        dominante = np.array([np.median(coul_finale[sur & (etiq == q)], 0) if (sur & (etiq == q)).any() else centres[q]
                              for q in range(APLATS_K)])
        sources = np.nonzero(sur & grandes[etiq])[0]
        pos = tout("pos")
        arbre = mathutils.kdtree.KDTree(len(sources))
        for n_, q in enumerate(sources):
            arbre.insert(pos[q], n_)
        arbre.balance()
        cibles = np.nonzero(~sur)[0]
        # Une requête par case d'une grille fine (les points voisins d'une même case ont la même zone voisine).
        cle_case = np.floor((pos[cibles] - pos.min(0)) / (np.ptp(pos, 0).max() / 512 + 1e-9)).astype(np.int64)
        cases, inverse = np.unique(cle_case, axis=0, return_inverse=True)
        reponse = np.empty(len(cases), np.int64)
        premiers = np.zeros(len(cases), np.int64)
        premiers[inverse] = cibles
        etiq_sources = etiq[sources]
        for n_ in range(len(cases)):
            # La zone la plus présente parmi les APLATS_VOISINS points couverts les plus proches (pas le seul plus
            # proche : une mosaïque de petites plages, vu sur le dos du héron au premier essai).
            voisins = [v[1] for v in arbre.find_n(pos[premiers[n_]], APLATS_VOISINS)]
            reponse[n_] = np.bincount(etiq_sources[voisins], minlength=APLATS_K).argmax()
        aplat = coul_finale.copy()
        aplat[cibles] = dominante[reponse[inverse.ravel()]]
        debut = 0
        for c in cartes:
            c["aplat"] = aplat[debut:debut + len(c["t"])]
            debut += len(c["t"])
        rapport["aplats"] = {"couleurs": [[round(float(x), 3) for x in col] for col in dominante],
                             "parts": [round(float(x), 3) for x in part], "points_peints": int(len(cibles))}
        parts, nouvelles = peindre(aplats=True)
    somme_parts = sum(parts.values()) or 1.0
    rapport["parts"] = {cle: round(v / somme_parts, 3) for cle, v in parts.items()}
    rapport["dos_apres"] = mesure_de(nouvelles)

    ecrire(nouvelles)
    if CARTE:
        cartes_np = {}
        for k, (c, tex) in enumerate(zip(cartes, textures)):
            m = np.full(tex.shape[:2], -1.0, np.float32)  # -1 : hors des îlots (marge de filtrage)
            m[c["dans"]] = c["couverture"]
            cartes_np[f"t{k}"] = m
        np.savez_compressed(CARTE, **cartes_np)
        rapport["carte"] = CARTE
    rapport["repeint"] = True
    finir()
except SystemExit:
    raise
except Exception as e:  # une erreur inattendue ne doit pas laisser un demi-modèle
    import traceback
    traceback.print_exc()
    finir(f"{type(e).__name__} : {e}")
