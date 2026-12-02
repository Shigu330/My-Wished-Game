"""Blender : découpe un modèle texturé (un seul maillage) en PARTIES, chacune avec son matériau, sans nouvel outil d'IA.

Parties cherchées (selon la catégorie) :
  - yeux    : DEUX petites taches sombres, compactes et placées en miroir de part et d'autre de la tête (avant du
              modèle) -> matériau noir brillant, ou sphères posées à leur place si --spheres. Une grande plaque
              sombre (bandeau du blaireau, pelage noir), une tache au milieu (truffe, bouche) ou une tache sans sa
              jumelle ne sont PAS des yeux : dans ce cas aucune partie « yeux » n'est faite, et le rapport le dit ;
  - sabots  : faces sombres tout en bas des pattes (sous 9 % de la hauteur) -> matériau sombre uni ;
  - bois / cornes : faces claires ou brunes au-dessus de la tête (plus haut que le haut du crâne) -> texture gardée,
              objet séparé (pour l'échanger ou l'animer à part) ;
  - corps   : le reste, avec sa texture.
La couleur de chaque face est lue dans la texture au centre UV de la face. L'avant du modèle vient de
nuit_3d\\orientations.json (lacet), pour savoir où est la tête.

Usage : blender -b --factory-startup -P parties_blender.py -- entree.glb sortie.glb rapport.json lacet [categorie]
        categorie : cerf (bois + sabots + yeux), quadrupede (sabots/pattes + yeux), oiseau (yeux + bec), autre (yeux)"""
import bpy
import bmesh
import json
import math
import sys
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
ENTREE, SORTIE, RAPPORT = argv[0], argv[1], argv[2]
LACET = float(argv[3]) if len(argv) > 3 else 0.0
CATEGORIE = argv[4] if len(argv) > 4 else "quadrupede"
SPHERES = "--spheres" in argv

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ENTREE)
# Seulement les maillages visibles (les formes d'os cachées du rig, comme « Icosphere », restent à part).
for o in [o for o in bpy.data.objects if o.type == "MESH" and not o.visible_get()]:
    bpy.data.objects.remove(o, do_unlink=True)
maillages = [o for o in bpy.data.objects if o.type == "MESH"]
if len(maillages) > 1:  # un seul objet pour travailler
    bpy.ops.object.select_all(action="DESELECT")
    for o in maillages:
        o.select_set(True)
    bpy.context.view_layer.objects.active = maillages[0]
    bpy.ops.object.join()
obj = [o for o in bpy.data.objects if o.type == "MESH"][0]
# On tourne le modèle pour que son avant regarde +Z glTF (= -Y Blender), comme dans le jeu.
obj.matrix_world = Matrix.Rotation(math.radians(LACET), 4, "Z") @ obj.matrix_world
bpy.context.view_layer.objects.active = obj
obj.select_set(True)
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
# Le lacet vient d'une comparaison de silhouettes : il peut être faux de quelques degrés, et les yeux se cherchent
# en miroir de part et d'autre du milieu. Comme pour le squelette, l'axe long du corps est plus précis : quand le
# modèle est allongé et que cet axe est à moins de 50 degrés de l'avant annoncé, on s'aligne sur lui.
import numpy as np
_xy = np.array([v.co[:2] for v in obj.data.vertices], np.float64)
_c = _xy - _xy.mean(0)
_w, _v = np.linalg.eigh(_c.T @ _c)
_axe = _v[:, int(np.argmax(_w))]
AFFINAGE = 0.0
if len(_xy) > 3 and _w.max() > 1.4 * max(_w.min(), 1e-12) and abs(_axe[1]) >= math.cos(math.radians(50)):
    if _axe[1] > 0:
        _axe = -_axe  # l'avant est vers −Y
    AFFINAGE = -math.pi / 2 - math.atan2(_axe[1], _axe[0])  # rotation qui amène l'axe long sur −Y
    obj.data.transform(Matrix.Rotation(AFFINAGE, 4, "Z"))
    obj.data.update()
    LACET += math.degrees(AFFINAGE)

mat0 = obj.active_material
image = None
if mat0 and mat0.use_nodes:
    image = next((n.image for n in mat0.node_tree.nodes if n.type == "TEX_IMAGE" and n.image), None)
if image is None:
    raise SystemExit("pas de texture : la découpe par couleur demande un modèle texturé")
W, H = image.size
px = np.empty(W * H * 4, np.float32)
image.pixels.foreach_get(px)  # d'un coup : la liste Python de 4 millions de nombres prenait des dizaines de secondes
px = px.reshape(H, W, 4)


def couleur(uv):
    x = min(max(int(uv.x % 1.0 * W), 0), W - 1)
    y = min(max(int(uv.y % 1.0 * H), 0), H - 1)
    return float(px[y, x, 0]), float(px[y, x, 1]), float(px[y, x, 2])


def lum(c):
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


bm = bmesh.new()
bm.from_mesh(obj.data)
bm.faces.ensure_lookup_table()
uvl = bm.loops.layers.uv.active
zs = [v.co.z for v in bm.verts]
ys = [v.co.y for v in bm.verts]
zmin, zmax = min(zs), max(zs)
ymin, ymax = min(ys), max(ys)  # avant = -Y
haut = zmax - zmin
info = {}
for f in bm.faces:
    uv = sum((l[uvl].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
    c = couleur(uv)
    info[f.index] = (c, lum(c), f.calc_center_median())

# --- tête : le quart avant du modèle, dans la moitié haute.
avant = [f for f in bm.faces if info[f.index][2].y < ymin + 0.28 * (ymax - ymin) and info[f.index][2].z > zmin + 0.45 * haut]
tete_z = max((info[f.index][2].z for f in avant), default=zmax)
lums = sorted(x[1] for x in info.values())
sombre = lums[int(len(lums) * 0.06)]  # seuil : les 6 % de faces les plus sombres
parties = {"yeux": set(), "sabots": set(), "bois": set()}

# Yeux : parmi les taches très sombres de la tête, la paire de petites taches compactes placées en miroir.
notes = []
yeux_tournes = []  # la paire trouvée par le second essai (tête tournée) : son angle, pour le rapport


def taches(faces):
    """Regroupe des faces en taches d'un seul tenant (faces qui partagent un sommet, à la position près : les
    coutures d'UV dédoublent les sommets)."""
    parent = {f.index: f.index for f in faces}

    def racine(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    vus = {}
    for f in faces:
        for v in f.verts:
            cle = tuple(round(x, 4) for x in v.co)
            if cle in vus:
                a, b = racine(vus[cle]), racine(f.index)
                if a != b:
                    parent[a] = b
            else:
                vus[cle] = f.index
    groupes = {}
    for f in faces:
        groupes.setdefault(racine(f.index), []).append(f)
    return list(groupes.values())


def trouver_yeux():
    if not avant:
        notes.append("yeux : tête non trouvée")
        return set()
    xs_t = [info[f.index][2].x for f in avant]
    ys_t = [info[f.index][2].y for f in avant]
    zs_t = [info[f.index][2].z for f in avant]
    largeur, milieu = max(max(xs_t) - min(xs_t), 1e-9), (max(xs_t) + min(xs_t)) / 2
    hauteur_t = max(max(zs_t) - min(zs_t), 1e-9)
    taille_t = (largeur * max(max(ys_t) - min(ys_t), 1e-9) * hauteur_t) ** (1 / 3)  # taille moyenne de la tête
    aire_tete = sum(f.calc_area() for f in avant)
    lum_tete = sorted(info[f.index][1] for f in avant)
    mediane = lum_tete[len(lum_tete) // 2]
    # Sombre = dans les 6 % les plus sombres du modèle ET nettement plus sombre que le pelage de la tête.
    seuil = min(sombre, 0.5 * mediane) if mediane > 0.08 else sombre
    # Seuil large, pour le second œil seulement : une texture projetée depuis une seule image est souvent délavée
    # du côté que l'image ne montrait pas.
    seuil_large = max(seuil, 0.8 * mediane) if mediane > 0.08 else seuil

    def petites_taches(limite):
        """Taches sombres qui ont la taille, la forme et la place d'un œil : (faces, aire, centre) ; et le nombre
        de grandes plaques sombres rencontrées."""
        res, plaques = [], 0
        for t in taches([f for f in avant if info[f.index][1] <= limite]):
            aire = sum(f.calc_area() for f in t)
            centre = sum((info[f.index][2] * f.calc_area() for f in t), Vector()) / max(aire, 1e-12)
            pts = [v.co for f in t for v in f.verts]
            etendue = max(max(p[k] for p in pts) - min(p[k] for p in pts) for k in range(3))
            if aire > 0.04 * aire_tete:
                plaques += aire > 0.08 * aire_tete  # plaque : bandeau, pelage noir, bois sombres
                continue
            if etendue > 0.35 * taille_t or aire < 0.15 * etendue ** 2:
                continue  # trop étendue ou trop fine pour un œil (trait de bouche, moustaches)
            if abs(centre.x - milieu) < 0.1 * largeur:
                continue  # sur l'axe de la tête : truffe, bouche
            res.append((t, aire, centre))
        return res, plaques
    nettes, plaques = petites_taches(seuil)
    larges = petites_taches(seuil_large)[0] if seuil_large > seuil else []
    meilleure = None
    for ta, aa, ca in nettes:
        for tb, ab, cb in nettes + larges:
            if tb is ta or (ca.x - milieu) * (cb.x - milieu) >= 0:
                continue  # la même, ou du même côté
            miroir = Vector((2 * milieu - cb.x, cb.y, cb.z))
            ecart = (ca - miroir).length / taille_t
            if ecart > 0.15 or max(aa, ab) > 4 * min(aa, ab):
                continue
            # À symétrie égale, on préfère la paire la plus haute sur la tête (les narines sont en bas).
            score = ecart - 0.2 * ((ca.z + cb.z) / 2 - min(zs_t)) / hauteur_t
            if meilleure is None or score < meilleure[0]:
                meilleure = (score, ta, tb)
    if meilleure is None:
        meilleure = paire_tournee(nettes, larges, largeur, taille_t, hauteur_t, min(zs_t))
    if meilleure is None:
        uniques = {id(t): c for t, _, c in nettes + larges}
        cotes = {(c.x - milieu) > 0 for c in uniques.values()}
        notes.append("yeux non trouvés : " + (
            "la zone sombre de la tête est trop grande (bandeau, pelage noir)" if plaques and not nettes
            else "une seule petite tache sombre, sans sa jumelle de l'autre côté de la tête"
            if len(nettes) == 1 and len(cotes) == 1
            else f"{len(uniques)} petites taches sombres, mais aucune paire en miroir de part et d'autre de la "
                 "tête (tête tournée, ou sens du modèle faux)" if nettes
            else "pas de petites taches sombres sur la tête"))
        return set()
    return {f.index for f in meilleure[1] + meilleure[2]}


def paire_tournee(nettes, larges, largeur, taille_t, hauteur_t, z_bas):
    """Deuxième essai, quand aucune paire n'est en miroir par rapport au plan du corps : la tête peut être tournée
    sur le cou, ou le sens du modèle faux de plus que l'axe long ne rattrape (modèle trapu). Deux yeux restent à la
    même hauteur, de même taille, et le plan qui les sépare en deux passe par le milieu de la tête (P-131)."""
    centre_t = sum((info[f.index][2] for f in avant), Vector()) / max(len(avant), 1)
    meilleure = None
    for ta, aa, ca in nettes:
        for tb, ab, cb in nettes + larges:
            if tb is ta or max(aa, ab) > 4 * min(aa, ab):
                continue
            d = Vector((cb.x - ca.x, cb.y - ca.y, 0.0))
            if not 0.15 * largeur < d.length < 1.1 * largeur or abs(ca.z - cb.z) > 0.12 * hauteur_t:
                continue
            u = d.normalized()
            milieu_ab = (ca + cb) / 2
            hors_plan = abs((Vector((milieu_ab.x - centre_t.x, milieu_ab.y - centre_t.y, 0.0))).dot(u)) / taille_t
            if hors_plan > 0.15:
                continue
            score = hors_plan - 0.2 * ((ca.z + cb.z) / 2 - z_bas) / hauteur_t
            if meilleure is None or score < meilleure[0]:
                meilleure = (score, ta, tb, math.degrees(math.atan2(u.y, u.x)))
    if meilleure is not None:
        rotation = meilleure[3] if abs(meilleure[3]) <= 90 else meilleure[3] - math.copysign(180, meilleure[3])
        yeux_tournes.append(round(rotation, 1))
    return meilleure


parties["yeux"] = trouver_yeux()
# Sabots : faces sombres tout en bas.
if CATEGORIE in ("cerf", "quadrupede"):
    for f in bm.faces:
        c, l, p = info[f.index]
        if p.z < zmin + 0.09 * haut and l <= lums[int(len(lums) * 0.35)]:
            parties["sabots"].add(f.index)
# Bois / cornes : au-dessus de la tête, dans la moitié avant.
if CATEGORIE == "cerf":
    crane = sorted(info[f.index][2].z for f in avant)
    seuil = crane[int(len(crane) * 0.55)] if crane else zmax
    for f in bm.faces:
        c, l, p = info[f.index]
        if p.z > seuil and p.y < ymin + 0.6 * (ymax - ymin):
            parties["bois"].add(f.index)
    parties["bois"] -= parties["yeux"]  # deux petites taches sombres en miroir sont des yeux, pas des bois


def separer(nom, faces, couleur_unie=None, brillant=False):
    """Sépare les faces en un objet à part, avec son propre matériau (uni, ou la texture d'origine)."""
    if not faces:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for i in faces:
        obj.data.polygons[i].select = True
    deja = set(bpy.data.objects)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")
    crees = [o for o in bpy.data.objects if o not in deja]  # l'objet né de la séparation, sans se fier à la sélection
    if not crees:
        return None
    nouveau = crees[0]
    nouveau.name = nom
    if couleur_unie is not None:
        m = bpy.data.materials.new(nom)
        m.use_nodes = True
        b = m.node_tree.nodes.get("Principled BSDF")
        b.inputs["Base Color"].default_value = (*couleur_unie, 1.0)
        b.inputs["Roughness"].default_value = 0.12 if brillant else 0.8
        nouveau.data.materials.clear()
        nouveau.data.materials.append(m)
    else:
        m = mat0.copy()
        m.name = nom
        nouveau.data.materials.clear()
        nouveau.data.materials.append(m)
    return nouveau


# Les indices de faces changent après chaque séparation : on sépare dans l'ordre et on recalcule par position.
centres = {i: info[i][2].copy() for i in info}
rapport = {"entree": ENTREE, "categorie": CATEGORIE, "lacet": round(LACET, 2), "parties": {},
           "lacet_affine": round(math.degrees(AFFINAGE), 2)}
for nom, uni, brillant in (("bois", None, False), ("sabots", (0.07, 0.06, 0.05), False), ("yeux", (0.02, 0.02, 0.02), True)):
    cibles = {tuple(round(x, 5) for x in centres[i]) for i in parties[nom]}
    if not cibles:
        continue
    cherche = {p.index for p in obj.data.polygons if tuple(round(x, 5) for x in p.center) in cibles}
    if separer(nom, cherche, uni, brillant) is not None:
        rapport["parties"][nom] = len(cherche)
obj.name = "corps"
obj.active_material.name = "corps"
rapport["parties"]["corps"] = len(obj.data.polygons)
rapport["notes"] = notes
if yeux_tournes:  # pas un défaut : les yeux ont été trouvés, sur une tête tournée de tant de degrés
    rapport["yeux_tete_tournee"] = yeux_tournes[0]

if SPHERES and "yeux" in rapport["parties"]:
    # Option : deux sphères à la place des taches (centre de chaque moitié gauche/droite des faces « yeux »).
    yeux = bpy.data.objects.get("yeux")
    pts = [yeux.matrix_world @ v.co for v in yeux.data.vertices]
    x_mil = sum(p.x for p in pts) / len(pts)
    for cote, filtre in (("g", lambda p: p.x > x_mil), ("d", lambda p: p.x <= x_mil)):
        g = [p for p in pts if filtre(p)]
        if g:
            c = sum(g, Vector()) / len(g)
            r = max(max((p - c).length for p in g), haut * 0.008)
            bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=c, segments=16, ring_count=8)
            bpy.context.active_object.name = "oeil_" + cote
            bpy.context.active_object.data.materials.append(yeux.active_material)

# On remet l'orientation d'origine (le jeu et la Galerie appliquent eux-mêmes l'axe avant).
for o in [o for o in bpy.data.objects if o.type == "MESH"]:
    o.matrix_world = Matrix.Rotation(math.radians(-LACET), 4, "Z") @ o.matrix_world
bpy.ops.export_scene.gltf(filepath=SORTIE, export_format="GLB")
json.dump(rapport, open(RAPPORT, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("PARTIES OK", json.dumps(rapport["parties"], ensure_ascii=False))
