"""Blender : « finition jeu » d'un modèle (processeur seulement, pas de carte graphique), pour garder le jeu fluide.

Étapes (toutes activées par défaut, chacune désactivable) :
  1. réduction : decimate (collapse) jusqu'au budget de triangles de la catégorie. Les sommets posés au même
     endroit sont d'abord réunis (un GLB coupe le maillage à chaque couture de texture : réduit tel quel, il
     s'ouvre en trous le long des coutures). À la fin, les trous sont comptés (bords ouverts) : une finition qui
     en a ouvert s'arrête en erreur et ne laisse aucun fichier ;
     les DÉTAILS PROTÉGÉS gardent leurs triangles (jusqu'à 30 % du budget) : la tête (os Head, Ear… d'un modèle
     animé, ou le quart avant haut d'une créature si on donne --lacet) et les petites parties (yeux, sabots : tout matériau
     qui n'est pas le corps) ;
  2. cuisson haute -> basse : carte de normales tirée du modèle d'origine, appliquée au modèle léger (Cycles CPU).
     Tous les maillages cuisent dans la même carte (une partie n'efface pas l'autre) ;
  3. LOD : LOD1 (40 %) et LOD2 (15 %) exportés À CÔTÉ (nom_lod1.glb, nom_lod2.glb). Godot 4 génère aussi ses LOD
     à l'import (option « Generate LODs » des maillages, active par défaut) : nos fichiers servent aux
     « visibility ranges » si on veut des paliers fixes ;
  4. délighting : atténue l'éclairage cuit dans la texture de COULEUR. L'éclairage est estimé là où il se voit :
     la luminosité suit l'orientation de la surface (un côté plus clair que l'autre, le dessus plus clair que le
     dessous). On retire cette pente, sans toucher aux motifs du pelage. Un flanc plus clair que l'autre est
     retiré presque en entier (un animal est symétrique). Le haut / bas n'est corrigé qu'à moitié et de 25 % au
     plus (beaucoup d'animaux ont vraiment le ventre plus clair ou plus sombre) ;
  5. harmonisation : rapproche légèrement teinte et saturation de la palette de l'étage (force réglable) ;
  6. taille de texture : 512 (objet), 1024 (créature, décor), 2048 (boss / légendaire).
Les étapes 4 et 5 ne touchent que les images branchées sur la couleur : une carte de normales ou de rugosité
déjà présente n'est jamais repeinte.
Et un RAPPORT (triangles, matériaux, textures, mémoire estimée, os, badge vert / orange / rouge selon le budget).

Usage : blender -b --factory-startup --python-exit-code 1 -P finition_jeu.py -- entree.glb sortie.glb rapport.json
            categorie [options]
  categorie : creature, boss, legendaire, decor, objet
  options   : --sans-reduction --sans-cuisson --sans-lod --sans-delighting --sans-harmonisation --sans-protection
              --etage N --force 0.25 --lacet deg --rapport-seul
              --triangles N (nombre de triangles visé, à la place du budget de la catégorie ; maximum : N + 25 %)
              --texture N (côté des textures en pixels, à la place de la taille de la catégorie)"""
import bpy
import bmesh
import json
import math
import os
import re
import sys
import time

import numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
ENTREE, SORTIE, RAPPORT, CAT = argv[0], argv[1], argv[2], (argv[3] if len(argv) > 3 else "creature")
OPT = set(a for a in argv[4:] if a.startswith("--"))


def opt_val(nom, defaut):
    return type(defaut)(argv[argv.index(nom) + 1]) if nom in argv else defaut


BUDGETS = {"creature": (8000, 12000), "boss": (25000, 40000), "legendaire": (25000, 40000), "decor": (2000, 6000),
           "objet": (1000, 3000)}  # (cible, maximum) en triangles
TEXTURES = {"creature": 1024, "boss": 2048, "legendaire": 2048, "decor": 1024, "objet": 512}
# Palette par étage (charte visuelle, docs/conception/09) : teinte moyenne visée (0-1) et saturation.
PALETTES = {1: (0.20, 0.45), 2: (0.48, 0.40), 3: (0.55, 0.30), 4: (0.03, 0.50), 5: (0.30, 0.25), 6: (0.08, 0.35),
            7: (0.13, 0.50)}
# Os de la tête, d'après leur nom (« Head », « Ear1.L », « LeftEye »…) sans prendre « Forearm » ni « Bear ».
OS_TETE = re.compile(r"(?:Head|Ear|Jaw|Eye|Nose|Snout|Muzzle|Horn|Antler|Beak)"
                     r"|(?<![A-Za-z])(?:head|ear|jaw|eye|nose|snout|muzzle|horn|antler|beak)")
cible, maxi = BUDGETS.get(CAT, BUDGETS["creature"])
if "--triangles" in argv:  # réglage du Studio (« polygones visés ») : il passe avant le budget de la catégorie
    cible = max(200, opt_val("--triangles", cible))
    maxi = int(cible * 1.25)
TAILLE_TEXTURE = opt_val("--texture", TEXTURES.get(CAT, 1024))
t0 = time.time()


def charger(f):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f)


def modele():
    """Les maillages du modèle : visibles et non vides (les formes d'os cachées d'un rig restent à part)."""
    return [o for o in bpy.data.objects if o.type == "MESH" and o.visible_get() and len(o.data.polygons)
            and not o.name.endswith("_haute")]


def _soude(o, monde=False):
    """Copie de travail (bmesh) du maillage, les sommets posés au même endroit réunis."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    if monde:
        bm.transform(o.matrix_world)
    if bm.verts:
        coins = [min(v.co[k] for v in bm.verts) for k in range(3)], [max(v.co[k] for v in bm.verts) for k in range(3)]
        taille = max(coins[1][k] - coins[0][k] for k in range(3))
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=max(taille, 1e-9) * 1e-5)
    return bm


def souder(objets):
    """Réunit pour de bon les sommets posés au même endroit. Un GLB coupe le maillage à chaque couture de texture
    (un sommet par couple position + UV) : réduit tel quel, chaque îlot de texture bouge de son côté et le modèle
    s'ouvre en trous le long de toutes les coutures. Les UV, portés par les coins des faces, ne bougent pas.
    Rend le nombre de sommets réunis."""
    n = 0
    for o in objets:
        bm = _soude(o)
        n += len(o.data.vertices) - len(bm.verts)
        bm.to_mesh(o.data)
        bm.free()
        o.data.update()
    return n


def bords_ouverts(objets=None):
    """Les trous du modèle : (nombre d'arêtes qui ne touchent qu'une face, leur longueur totale rapportée à la
    taille du modèle), mesurés sommets réunis (les coutures de texture d'un GLB ne sont pas des trous)."""
    objets = modele() if objets is None else objets
    n, longueur, pts = 0, 0.0, []
    for o in objets:
        bm = _soude(o, monde=True)
        bords = [e for e in bm.edges if len(e.link_faces) == 1]
        n += len(bords)
        longueur += sum(e.calc_length() for e in bords)
        pts += [o.matrix_world @ Vector(c) for c in o.bound_box]
        bm.free()
    taille = max((max(p[k] for p in pts) - min(p[k] for p in pts) for k in range(3)), default=0.0)
    return n, (longueur / taille if taille > 0 else 0.0)


def triangles(objets=None):
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()
    n = 0
    for o in (modele() if objets is None else objets):
        m = o.evaluated_get(dg).to_mesh()
        n += sum(len(p.vertices) - 2 for p in m.polygons)
        o.evaluated_get(dg).to_mesh_clear()
    return n


def image_de(mat, entree="Base Color"):
    """Image branchée sur une entrée du Principled BSDF, directement ou à travers quelques nœuds (carte de
    normales, mélange avec une couleur ou avec les couleurs de sommets)."""
    if mat is None or not mat.node_tree:
        return None
    bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        return None
    a_voir = [(l.from_node, 0) for l in bsdf.inputs[entree].links]
    while a_voir:
        n, prof = a_voir.pop(0)
        if n.type == "TEX_IMAGE":
            return n.image
        if prof < 4:
            a_voir += [(l.from_node, prof + 1) for e in n.inputs for l in e.links]
    return None


def usages_images():
    """{nom d'image: {« couleur », « normales », « autre »}} d'après ce sur quoi chaque image est branchée."""
    u = {}
    for mat in bpy.data.materials:
        if not mat.node_tree:
            continue
        couleur, normales = image_de(mat, "Base Color"), image_de(mat, "Normal")
        for n in mat.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.image is not None and n.outputs["Color"].links:
                u.setdefault(n.image.name, set()).add(
                    "couleur" if n.image == couleur else "normales" if n.image == normales else "autre")
    return u


def rapport_perf():
    """Mesures du modèle chargé : triangles, sommets, matériaux, textures, os, mémoire estimée."""
    tris = triangles()
    sommets = sum(len(o.data.vertices) for o in modele())
    u = usages_images()
    textures = [{"nom": i.name, "taille": list(i.size), "usages": sorted(u.get(i.name, []))}
                for i in bpy.data.images if i.size[0] > 0]
    os_ = sum(len(o.data.bones) for o in bpy.data.objects if o.type == "ARMATURE")
    # Mémoire GPU approximative : textures RGBA8 + mipmaps (x 1,33) ; sommets ~ 48 octets (position, normale, UV,
    # tangente) + 16 octets de poids s'il y a un squelette ; index 4 octets x 3 par triangle.
    mem_tex = sum(t["taille"][0] * t["taille"][1] * 4 * 1.33 for t in textures)
    mem_geo = sommets * (48 + (16 if os_ else 0)) + tris * 12
    mo = (mem_tex + mem_geo) / 2**20
    plafond_mo = 64 if CAT in ("boss", "legendaire") else 24
    badge = "vert" if tris <= maxi and mo <= plafond_mo else \
        "orange" if tris <= maxi * 2 and mo <= plafond_mo * 2 else "rouge"
    n_bords, l_bords = bords_ouverts()
    return {"triangles": tris, "sommets": sommets, "materiaux": len([m for m in bpy.data.materials if m.users]),
            "textures": textures, "os": os_, "memoire_mo": round(mo, 1), "budget_triangles": [cible, maxi],
            "budget_memoire_mo": plafond_mo, "categorie": CAT, "badge": badge,
            "bords_ouverts": n_bords, "bords_longueur": round(l_bords, 2)}


# ---------------------------------------------------------------- outils de texture (numpy seulement)
def remplir_triangles(h, w, uvs, valeurs):
    """Peint chaque triangle UV dans une image (h, w, n) en interpolant ses 3 valeurs ; rend (image, masque)."""
    n = len(valeurs[0][0])
    img = np.zeros((h, w, n), np.float32)
    masque = np.zeros((h, w), bool)
    echelle = np.array([w, h], np.float64)
    for tri, val in zip(uvs, valeurs):
        p = np.array(tri, np.float64)
        p = (p - np.floor(p.min(0))) * echelle  # UV hors de [0, 1] (texture répétée) : ramenés dans l'image
        x0, y0 = np.floor(p.min(0)).astype(int) - 1
        x1, y1 = np.ceil(p.max(0)).astype(int) + 1
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, w - 1), min(y1, h - 1)
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        (ax, ay), (bx, by), (cx, cy) = p
        d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(d) < 1e-12:
            continue
        u = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / d
        v = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / d
        dedans = (u >= -0.02) & (v >= -0.02) & (u + v <= 1.02)
        val = np.array(val, np.float32)
        interp = u[..., None] * val[0] + v[..., None] * val[1] + (1 - u - v)[..., None] * val[2]
        img[y0:y1 + 1, x0:x1 + 1][dedans] = interp[dedans]
        masque[y0:y1 + 1, x0:x1 + 1] |= dedans
    return img, masque


def etaler(img, masque, passes=8):
    """Les pixels vides au bord des îlots UV prennent la valeur d'à côté (pas de liseré aux coutures)."""
    img, masque = img.copy(), masque.copy()
    for _ in range(passes):
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            src = np.roll(masque, (dy, dx), (0, 1))
            cible_ = src & ~masque
            img[cible_] = np.roll(img, (dy, dx), (0, 1))[cible_]
            masque = masque | cible_
    return img, masque


def normales_en_uv(im, objets, lacet=None):
    """Carte (h, w, 3) de l'orientation de la surface (normale, repère du monde) pour les triangles qui portent
    l'image `im` en couleur ; et le masque des pixels utilisés. Avec `lacet`, les normales sont remises « de face »
    (avant du modèle vers −Y) : l'axe X est alors vraiment le flanc de l'animal, quel que soit le sens du fichier."""
    face = np.eye(3)
    if lacet is not None:
        c, s_ = math.cos(math.radians(lacet)), math.sin(math.radians(lacet))
        face = np.array([[c, -s_, 0.0], [s_, c, 0.0], [0.0, 0.0, 1.0]])
    w, h = im.size
    uvs, vals = [], []
    for o in objets:
        me = o.data
        if not me.uv_layers:
            continue
        me.calc_loop_triangles()
        uv = me.uv_layers.active.data
        rot = face @ np.array(o.matrix_world.to_3x3())
        avec = [k for k, m in enumerate(me.materials) if image_de(m, "Base Color") == im]
        if not avec:
            continue
        for t in me.loop_triangles:
            if t.material_index not in avec:
                continue
            uvs.append([tuple(uv[i].uv) for i in t.loops])
            ns = np.array(t.split_normals) @ rot.T
            vals.append(ns / np.maximum(np.linalg.norm(ns, axis=1, keepdims=True), 1e-9))
    if not uvs:
        return None, None
    return remplir_triangles(h, w, uvs, vals)


def delighter(rgb, normales, masque, force=0.8, flanc_connu=True):
    """Retire la part de luminosité qui suit l'orientation de la surface. Rend (rgb corrigé, mesures).
    `flanc_connu` faux (modèle sans squelette dont on ne connaît pas le sens) : on ne sait pas quel axe est le
    flanc, les deux axes horizontaux sont alors traités avec prudence (à moitié, et peu)."""
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    utiles = masque & (lum > 0.02)
    if utiles.sum() < 200:
        return rgb, {"saute": "trop peu de pixels utilisés"}
    # Les motifs très sombres ou très clairs (yeux, sabots, taches) ne doivent pas tirer l'estimation.
    bas, haut_ = np.percentile(lum[utiles], [10, 90])
    calmes = utiles & (lum >= bas) & (lum <= haut_)
    if calmes.sum() < 200:
        calmes = utiles
    n = normales[calmes].astype(np.float64)
    y = np.log(lum[calmes].astype(np.float64))
    A = np.concatenate([np.ones((len(n), 1)), n], axis=1)
    coef, *_ = np.linalg.lstsq(A, y, rcond=None)
    pente = coef[1:].copy()  # (x, y, z) Blender : gauche-droite, avant-arrière, bas-haut
    # Gauche / droite : un animal est symétrique, une différence est de l'éclairage -> retirée presque en entier.
    # Avant / arrière et haut / bas : peut être le vrai pelage (ventre clair, masque) -> à moitié, et peu ;
    # un dessous plus clair que le dessus n'est pas un éclairage : on n'y touche pas.
    pente[1] *= 0.5
    pente[2] = 0.5 * max(pente[2], 0.0)
    nrm = normales.astype(np.float64)
    if flanc_connu:
        log_cote = -(nrm[..., 0] * pente[0])
        log_reste = -(nrm[..., 1] * pente[1] + nrm[..., 2] * pente[2])
    else:
        pente[0] *= 0.5
        log_cote = np.zeros(nrm.shape[:2])
        log_reste = -(nrm[..., 0] * pente[0] + nrm[..., 1] * pente[1] + nrm[..., 2] * pente[2])
    gain = np.clip(np.exp(log_cote - log_cote[utiles].mean()), 0.6, 1.6) \
        * np.clip(np.exp(log_reste - log_reste[utiles].mean()), 0.8, 1.25)
    gain = gain.astype(np.float32)
    gain, marge = etaler(gain[..., None], masque)  # même gain dans la marge des îlots : pas de liseré aux coutures
    gain = np.where(marge[..., None], gain, 1.0)
    rgb = np.clip(rgb * (1 + (gain - 1) * force), 0, 1)
    return rgb, {"lumiere": [round(float(x), 3) for x in coef[1:]], "retire": [round(float(x), 3) for x in pente],
                 "gain_min": round(float(gain[masque].min()), 3), "gain_max": round(float(gain[masque].max()), 3)}


# ---------------------------------------------------------------- détails protégés
AVEC_TETE = ("creature", "boss", "legendaire")  # un décor ou un objet n'a pas de tête à chercher du côté de l'avant


def proteger(objets, lacet):
    """Trois groupes de sommets sur chaque maillage (poids 1 = dedans) : « _parties » (les petites parties : yeux,
    sabots, tout matériau qui n'est pas le corps), « _tete » (la tête, sans les parties) et « _proteger » (les deux).
    Rend le nombre de sommets protégés."""
    total_tris = sum(len(o.data.polygons) for o in objets)
    par_materiau = {}
    for o in objets:
        for p in o.data.polygons:
            m = o.data.materials[p.material_index] if p.material_index < len(o.data.materials) else None
            par_materiau[m.name if m else ""] = par_materiau.get(m.name if m else "", 0) + 1
    principal = max(par_materiau, key=par_materiau.get) if par_materiau else ""
    petites = {m for m, n in par_materiau.items() if m != principal and n <= 0.1 * total_tris}
    pts = [o.matrix_world @ v.co for o in objets for v in o.data.vertices]
    if not pts:
        return 0
    zmin, zmax = min(p.z for p in pts), max(p.z for p in pts)
    n_proteges = 0
    devant = None
    if lacet is not None:  # avant du modèle dans son repère : Rz(−lacet)·(0, −1)
        l = math.radians(lacet)
        devant = (-math.sin(l), -math.cos(l))
        av = [p.x * devant[0] + p.y * devant[1] for p in pts]
        av_min, av_max = min(av), max(av)
    for o in objets:
        tete, parties = set(), set()
        os_tete = {vg.index for vg in o.vertex_groups if OS_TETE.search(vg.name)}
        if os_tete:
            tete |= {v.index for v in o.data.vertices
                     if sum(e.weight for e in v.groups if e.group in os_tete) > 0.3}
        elif devant is not None and CAT in AVEC_TETE:
            for v in o.data.vertices:
                p = o.matrix_world @ v.co
                a = p.x * devant[0] + p.y * devant[1]
                if a > av_max - 0.28 * (av_max - av_min) and p.z > zmin + 0.45 * (zmax - zmin):
                    tete.add(v.index)
        for p in o.data.polygons:
            m = o.data.materials[p.material_index] if p.material_index < len(o.data.materials) else None
            if (m.name if m else "") in petites:
                parties |= set(p.vertices)
        for nom, sommets in (("_parties", parties), ("_tete", tete - parties), ("_proteger", tete | parties)):
            if sommets:
                g = o.vertex_groups.get(nom) or o.vertex_groups.new(name=nom)
                g.add(sorted(sommets), 1.0, "REPLACE")
        n_proteges += len(tete | parties)
    return n_proteges


def zones(o):
    """(triangles des petites parties, triangles de la tête seule, triangles du reste) d'un maillage. Un triangle
    à cheval sur deux zones compte dans la moins protégée."""
    def dans(nom):
        g = o.vertex_groups.get(nom)
        return set() if g is None else {v.index for v in o.data.vertices
                                        if any(e.group == g.index and e.weight > 0.5 for e in v.groups)}
    parties, proteges = dans("_parties"), dans("_proteger")
    o.data.calc_loop_triangles()
    n_p = n_t = 0
    for t in o.data.loop_triangles:
        if all(v in parties for v in t.vertices):
            n_p += 1
        elif all(v in proteges for v in t.vertices):
            n_t += 1
    return n_p, n_t, len(o.data.loop_triangles) - n_p - n_t


def decimer(o, taux, groupe=None, inverse=False):
    if taux >= 0.999:
        return
    m = o.modifiers.new("reduction", "DECIMATE")
    m.decimate_type = "COLLAPSE"
    m.use_collapse_triangulate = True
    m.delimit = {"UV", "SEAM", "SHARP"}  # garde les coutures UV et les arêtes vives (bords)
    m.ratio = max(taux, 0.001)
    if groupe and o.vertex_groups.get(groupe):
        # Avec un groupe, Blender réduit d'abord une zone puis l'autre : « inversé » = le reste d'abord.
        m.vertex_group = groupe
        m.invert_vertex_group = inverse
        m.vertex_group_factor = 100.0
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="reduction")


PART_PROTEGEE = 0.3  # part du budget de triangles que les détails protégés peuvent prendre


def reduire(objets, objectif, protection):
    """Réduit tous les maillages à `objectif` triangles en tout. Avec protection : les petites parties (yeux,
    sabots) ne sont jamais réduites tant qu'elles tiennent dans 30 % du budget (une réduction les ferait
    disparaître : ce sont les plus petits triangles, les premiers fusionnés) ; la tête garde ses triangles s'il
    reste de la place dans ces 30 %, sinon elle est ramenée à cette place (ou à ce qu'une réduction ordinaire lui
    aurait laissé, si c'est plus) ; le reste du corps prend la réduction. Rend les mesures de la réduction."""
    par_objet = {o.name: zones(o) for o in objets}
    n_p = sum(z[0] for z in par_objet.values())
    n_t = sum(z[1] for z in par_objet.values())
    n_r = sum(z[2] for z in par_objet.values())
    total = n_p + n_t + n_r
    r0 = objectif / max(total, 1)

    def ordinaire():
        for o in objets:
            decimer(o, r0)
        return {"ratio": round(r0, 3), "protection": False}
    if not protection or n_p + n_t == 0 or n_r == 0:
        return ordinaire()
    place = PART_PROTEGEE * objectif
    garde_p = n_p if n_p <= place else max(place, n_p * r0)
    garde_t = min(n_t, max(place - garde_p, n_t * r0))
    r_p, r_t = garde_p / max(n_p, 1), garde_t / max(n_t, 1)
    r_r = max((objectif - garde_p - garde_t) / n_r, 0.001)
    if (n_p == 0 or r_p <= r_r * 1.05) and (n_t == 0 or r_t <= r_r * 1.05):
        return ordinaire()  # les détails sont déjà les mieux servis
    for o in objets:
        p_o, t_o, r_o = par_objet[o.name]
        if p_o + t_o + r_o == 0:
            continue
        # 1) le reste seulement (les zones protégées attendent) ;
        decimer(o, (p_o + t_o + r_o * r_r) / (p_o + t_o + r_o), "_proteger", inverse=True)
        # 2) la tête seule, s'il le faut (les parties et le reste déjà réduit passent après elle). Le taux se calcule
        # sur ce qui reste VRAIMENT après le 1) : les triangles à cheval entre la tête et le corps n'ont pas tous été
        # réduits comme prévu, et la tête en recevait jusqu'à 10 % de plus (P-131).
        if t_o and r_t < 0.999:
            p1, t1, r1 = zones(o)
            if t1 > t_o * r_t:
                decimer(o, (p1 + t_o * r_t + r1) / max(p1 + t1 + r1, 1), "_tete", inverse=False)
        # 3) les petites parties, seulement si elles débordent à elles seules de la place protégée.
        if p_o and r_p < 0.999:
            o.data.calc_loop_triangles()
            decimer(o, (p_o * r_p + t_o * r_t + r_o * r_r) / max(len(o.data.loop_triangles), 1), "_parties", inverse=False)
    apres = [zones(o) for o in objets]
    return {"ratio": round(r0, 3), "protection": True, "triangles_parties_avant": n_p, "triangles_tete_avant": n_t,
            "taux_parties": round(r_p, 3), "taux_tete": round(r_t, 3), "taux_reste": round(r_r, 3),
            # Ce que la tête devait garder, et ce qu'elle a vraiment gardé (mesuré après la réduction ; P-131).
            "triangles_tete_prevus": round(garde_t), "triangles_tete_apres": sum(z[1] for z in apres)}


charger(ENTREE)
avant = rapport_perf()
if "--rapport-seul" in OPT:
    json.dump({"avant": avant}, open(RAPPORT, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("RAPPORT OK", json.dumps(avant, ensure_ascii=False))
    sys.exit(0)

maillages = modele()
if not maillages:
    raise SystemExit("ERREUR FINITION : aucun maillage dans " + ENTREE)
haute = None
etapes = {}
LACET = opt_val("--lacet", 0.0) if "--lacet" in argv else None

# ---- 1. réduction
if "--sans-reduction" not in OPT and avant["triangles"] > maxi:
    if "--sans-cuisson" not in OPT:  # on garde une copie haute définition pour la cuisson des normales
        haute = []
        for o in maillages:
            c = o.copy()
            c.data = o.data.copy()
            c.name = o.name + "_haute"
            bpy.context.scene.collection.objects.link(c)
            c.hide_render = True
            haute.append(c)
    # Avant toute réduction : sinon le modèle s'ouvre le long des coutures de texture. (« --sans-soudure » ne sert
    # qu'à le montrer : le contrôle des trous, à la fin, refuse alors le résultat.)
    n_soudes = souder(maillages) if "--sans-soudure" not in OPT else 0
    n_proteges = proteger(maillages, LACET) if "--sans-protection" not in OPT else 0
    mesures = reduire(maillages, cible, bool(n_proteges))
    mesures["sommets_reunis"] = n_soudes
    if triangles(maillages) > maxi:  # garde-fou : le budget passe avant la protection (les parties en dernier)
        taux = cible / triangles(maillages)
        for o in maillages:
            decimer(o, taux, "_parties", inverse=True)
        mesures["rattrapage"] = round(taux, 3)
    for o in maillages:  # les groupes de travail ne partent pas dans le fichier du jeu
        for nom in ("_parties", "_tete", "_proteger"):
            g = o.vertex_groups.get(nom)
            if g:
                o.vertex_groups.remove(g)
    etapes["reduction"] = dict(mesures, triangles=triangles(maillages), sommets_proteges=n_proteges)

# ---- 2. cuisson haute -> basse (carte de normales)
if haute and "--sans-cuisson" not in OPT:
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 1
    taille = TAILLE_TEXTURE
    img = bpy.data.images.new("normales", taille, taille, alpha=False, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    img.generated_color = (0.5, 0.5, 1.0, 1.0)  # normale « à plat » là où rien n'est cuit
    noeuds = {}  # un seul nœud de cuisson par matériau, même partagé entre plusieurs maillages
    cuits = []
    for o in maillages:
        for mat in o.data.materials:
            if mat is None or not mat.node_tree:
                continue
            if mat.name not in noeuds:
                noeuds[mat.name] = mat.node_tree.nodes.new("ShaderNodeTexImage")
                noeuds[mat.name].image = img
            mat.node_tree.nodes.active = noeuds[mat.name]
        h = next((x for x in haute if x.name == o.name + "_haute"), None)
        if h is None or not o.data.uv_layers:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        h.hide_render = False
        o.hide_render = False
        h.select_set(True)
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        diag = max(o.dimensions)
        try:  # un objet caché ou annexe (icosphère d'aide du rig…) n'empêche pas les autres
            bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=diag * 0.01,
                                max_ray_distance=diag * 0.03, normal_space="TANGENT", use_clear=not cuits,
                                margin=8)
        except RuntimeError as e:
            print("cuisson sautée pour", o.name, ":", e)
            continue
        finally:
            h.hide_render = True
        cuits.append(o.name)
    for o in maillages if cuits else []:
        if o.name not in cuits:
            continue
        for mat in o.data.materials:  # la carte cuite devient la normale du matériau
            if mat is None or mat.name not in noeuds:
                continue
            nt = mat.node_tree
            bsdf = next((x for x in nt.nodes if x.type == "BSDF_PRINCIPLED"), None)
            if bsdf is None or any(l.from_node.type == "NORMAL_MAP" and l.from_node.inputs["Color"].links
                                   and l.from_node.inputs["Color"].links[0].from_node == noeuds[mat.name]
                                   for l in bsdf.inputs["Normal"].links):
                continue
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nt.links.new(noeuds[mat.name].outputs["Color"], nm.inputs["Color"])
            nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    for mat in bpy.data.materials:  # nœuds de cuisson restés sans emploi
        n = noeuds.get(mat.name)
        if n is not None and not n.outputs["Color"].links:
            mat.node_tree.nodes.remove(n)
    if cuits:
        img.filepath_raw = os.path.splitext(SORTIE)[0] + "_normales.png"
        img.file_format = "PNG"
        img.save()
        etapes["cuisson"] = {"normales": img.filepath_raw, "taille": taille, "maillages": cuits}
    else:
        bpy.data.images.remove(img)
        etapes["cuisson"] = {"saute": "aucun maillage n'a pu être cuit"}
if haute:
    for h in haute:
        bpy.data.objects.remove(h, do_unlink=True)

# ---- 4-6. textures : délighting et harmonisation (couleur seulement), taille (toutes)
taille = TAILLE_TEXTURE
etage = opt_val("--etage", 0)
force = opt_val("--force", 0.25)
usages = usages_images()
etapes["delighting"], traitees = {}, []
for im in [i for i in bpy.data.images if i.size[0] > 0]:
    w, h = im.size
    if usages.get(im.name) == {"couleur"}:
        a = np.empty(w * h * 4, np.float32)
        im.pixels.foreach_get(a)
        a = a.reshape(h, w, 4)
        rgb = a[..., :3]
        if "--sans-delighting" not in OPT:
            # Un modèle animé est déjà face à l'avant (le squelette l'y a mis) : son lacet d'origine ne compte plus.
            normales, masque = normales_en_uv(im, maillages, None if avant["os"] > 0 else LACET)
            if normales is None:
                etapes["delighting"][im.name] = {"saute": "image sans triangles"}
            else:
                rgb, mesures = delighter(rgb, normales, masque, flanc_connu=LACET is not None or avant["os"] > 0)
                etapes["delighting"][im.name] = mesures
        if "--sans-harmonisation" not in OPT and etage in PALETTES:
            import colorsys
            hv, sv = PALETTES[etage]
            mx, mn = rgb.max(-1), rgb.min(-1)
            s = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
            # saturation rapprochée de celle de l'étage, puis léger mélange vers la teinte de l'étage
            cible_rgb = np.array(colorsys.hsv_to_rgb(hv, 1.0, 1.0), np.float32)
            gris = mx[..., None]
            s_new = s + (sv - s) * force * 0.5
            rgb = gris - (gris - rgb) * (s_new / np.maximum(s, 1e-3))[..., None].clip(0, 2)
            rgb = np.clip(rgb * (1 - force * 0.15) + cible_rgb * gris * force * 0.15, 0, 1)
            etapes["harmonisation"] = {"etage": etage, "force": force}
        a[..., :3] = rgb
        im.pixels.foreach_set(a.ravel())
        traitees.append(im.name)
    if max(w, h) > taille:
        im.scale(taille, taille)
    im.update()
    im.pack()
etapes["textures"] = {"taille": taille, "couleur": traitees,
                      "laissees": sorted(n for n, u in usages.items() if u != {"couleur"})}

bpy.ops.export_scene.gltf(filepath=SORTIE, export_format="GLB", export_image_format="AUTO")
apres_ = None

# ---- 3. LOD à côté
if "--sans-lod" not in OPT:
    base_tris = triangles()
    lods = {}
    for nom, r in (("lod1", 0.40), ("lod2", 0.15)):
        charger(SORTIE)
        if "--sans-soudure" not in OPT:
            souder(modele())
        for o in modele():
            m = o.modifiers.new("lod", "DECIMATE")
            m.ratio = r
            m.delimit = {"UV", "SEAM"}
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier="lod")
        f = os.path.splitext(SORTIE)[0] + f"_{nom}.glb"
        bpy.ops.export_scene.gltf(filepath=f, export_format="GLB")
        lods[nom] = {"fichier": f, "triangles": triangles()}
    etapes["lod"] = lods
charger(SORTIE)
apres = rapport_perf()
# Contrôle des trous : la finition ne doit pas en ouvrir. Un modèle troué n'est jamais rendu comme un résultat.
TROUS_TOLERES = 0.5  # longueur de bords ouverts en plus, en tailles du modèle
if apres["bords_longueur"] > avant["bords_longueur"] * 1.25 + TROUS_TOLERES:
    for f in [SORTIE, os.path.splitext(SORTIE)[0] + "_normales.png"] + [l["fichier"] for l in etapes.get("lod", {}).values()]:
        if os.path.isfile(f):
            os.remove(f)
    raise SystemExit(f"ERREUR FINITION : le modèle allégé a des trous ({apres['bords_ouverts']} bords ouverts, "
                     f"{avant['bords_ouverts']} avant la finition)")
json.dump({"avant": avant, "apres": apres, "etapes": etapes, "secondes": round(time.time() - t0, 1)},
          open(RAPPORT, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("FINITION OK", json.dumps({"avant": avant["triangles"], "apres": apres["triangles"],
                                 "memoire_avant": avant["memoire_mo"], "memoire_apres": apres["memoire_mo"],
                                 "badge": apres["badge"]}, ensure_ascii=False))
