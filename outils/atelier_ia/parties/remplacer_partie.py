"""Blender : remplace une partie d'un modèle par parties par une nouvelle pièce (déjà recalée, même repère glTF).

L'ancienne partie (objet ou faces de ce matériau) est retirée ; la pièce prend un matériau uni de la couleur
donnée et le nom de la partie. Si le modèle a un squelette, la pièce suit les os : poids recopiés depuis le
maillage le plus proche (transfert de données), puis modificateur Armature.

Usage : blender -b --factory-startup -P remplacer_partie.py -- modele.glb piece.glb nom_partie #rrggbb sortie.glb"""
import bmesh
import bpy
import sys

argv = sys.argv[sys.argv.index("--") + 1:]
MODELE, PIECE, NOM, COUL, SORTIE = argv[:5]
c = COUL.lstrip("#")
r, v, b = (int(c[i:i + 2], 16) / 255 for i in (0, 2, 4))

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=MODELE)
anciens = set(bpy.data.objects)
armature = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
maillages = [o for o in bpy.data.objects if o.type == "MESH" and o.visible_get()]


def est_cible(nom):
    return nom == NOM or nom.startswith(NOM + ".")


# 1. Retirer l'ancienne partie.
retire = 0
for o in list(maillages):
    if est_cible(o.name):
        maillages.remove(o)
        bpy.data.objects.remove(o, do_unlink=True)
        retire += 1
        continue
    idx = [i for i, m in enumerate(o.data.materials) if m and est_cible(m.name)]
    if not idx:
        continue
    bm = bmesh.new()
    bm.from_mesh(o.data)
    faces = [f for f in bm.faces if f.material_index in idx]
    retire += len(faces)
    bmesh.ops.delete(bm, geom=faces, context="FACES")
    bm.to_mesh(o.data)
    bm.free()
if not retire:
    raise SystemExit("partie introuvable : " + NOM)

# 2. Poser la pièce.
bpy.ops.import_scene.gltf(filepath=PIECE)
nouveaux = [o for o in bpy.data.objects if o not in anciens and o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in nouveaux:
    o.select_set(True)
bpy.context.view_layer.objects.active = nouveaux[0]
if len(nouveaux) > 1:
    bpy.ops.object.join()
piece = bpy.context.view_layer.objects.active
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for o in [o for o in bpy.data.objects if o not in anciens and o.type == "EMPTY"]:
    bpy.data.objects.remove(o, do_unlink=True)
piece.name = NOM
mat = bpy.data.materials.new(NOM)
mat.use_nodes = True
bsdf = mat.node_tree.nodes.get("Principled BSDF")
bsdf.inputs["Base Color"].default_value = (r ** 2.2, v ** 2.2, b ** 2.2, 1.0)
bsdf.inputs["Roughness"].default_value = 0.15 if NOM.startswith(("yeux", "oeil")) else 0.7
piece.data.materials.clear()
piece.data.materials.append(mat)
bpy.ops.object.shade_smooth()

# 3. Suivre le squelette.
if armature is not None and maillages:
    source = max(maillages, key=lambda o: len(o.data.vertices))
    for g in source.vertex_groups:
        piece.vertex_groups.new(name=g.name)
    dt = piece.modifiers.new("poids", "DATA_TRANSFER")
    dt.object = source
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "POLYINTERP_NEAREST"
    dt.layers_vgroup_select_src = "ALL"
    dt.layers_vgroup_select_dst = "NAME"
    bpy.context.view_layer.objects.active = piece
    bpy.ops.object.modifier_apply(modifier=dt.name)
    piece.parent = armature
    piece.matrix_parent_inverse = armature.matrix_world.inverted()
    am = piece.modifiers.new("Armature", "ARMATURE")
    am.object = armature

bpy.ops.export_scene.gltf(filepath=SORTIE, export_format="GLB")
print("REMPLACE OK", NOM, retire, len(piece.data.polygons))
