"""Blender : découpe un modèle texturé (un seul maillage) en PARTIES, chacune avec son matériau, sans nouvel outil d'IA.

Parties cherchées (selon la catégorie) :
  - yeux    : petites taches sombres et compactes dans le haut de la tête (avant du modèle) -> matériau noir brillant
              (et un petit reflet), ou sphères posées à leur place si --spheres ;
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

mat0 = obj.active_material
image = None
if mat0 and mat0.use_nodes:
    image = next((n.image for n in mat0.node_tree.nodes if n.type == "TEX_IMAGE" and n.image), None)
if image is None:
    raise SystemExit("pas de texture : la découpe par couleur demande un modèle texturé")
W, H = image.size
px = list(image.pixels[:])


def couleur(uv):
    x = min(max(int(uv.x % 1.0 * W), 0), W - 1)
    y = min(max(int(uv.y % 1.0 * H), 0), H - 1)
    i = (y * W + x) * 4
    return px[i], px[i + 1], px[i + 2]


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

# Yeux : faces très sombres de la tête, hors du bout du museau (la truffe est aussi sombre).
for f in avant:
    c, l, p = info[f.index]
    if l <= sombre and p.y > ymin + 0.04 * (ymax - ymin):
        parties["yeux"].add(f.index)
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
    parties["yeux"] -= parties["bois"]


def separer(nom, faces, couleur_unie=None, brillant=False):
    """Sépare les faces en un objet à part, avec son propre matériau (uni, ou la texture d'origine)."""
    if not faces:
        return None
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for i in faces:
        obj.data.polygons[i].select = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")
    nouveau = [o for o in bpy.context.selected_objects if o != obj][-1]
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
rapport = {"entree": ENTREE, "categorie": CATEGORIE, "lacet": LACET, "parties": {}}
for nom, uni, brillant in (("bois", None, False), ("sabots", (0.07, 0.06, 0.05), False), ("yeux", (0.02, 0.02, 0.02), True)):
    cibles = {tuple(round(x, 5) for x in centres[i]) for i in parties[nom]}
    if not cibles:
        continue
    cherche = {p.index for p in obj.data.polygons if tuple(round(x, 5) for x in p.center) in cibles}
    o = separer(nom, cherche, uni, brillant)
    rapport["parties"][nom] = len(cherche)
obj.name = "corps"
obj.active_material.name = "corps"
rapport["parties"]["corps"] = len(obj.data.polygons)

if SPHERES and "yeux" in rapport["parties"]:
    # Option : deux sphères à la place des taches (centre de chaque moitié gauche/droite des faces « yeux »).
    yeux = bpy.data.objects.get("yeux")
    pts = [yeux.matrix_world @ v.co for v in yeux.data.vertices]
    for cote, filtre in (("g", lambda p: p.x > 0), ("d", lambda p: p.x <= 0)):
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
