"""Blender : « retexturer seule » une partie d'un modèle par parties — son matériau devient une couleur unie nette.
Usage : blender -b --factory-startup -P recolorer_partie.py -- entree.glb sortie.glb nom_partie #rrggbb"""
import bpy
import sys

argv = sys.argv[sys.argv.index("--") + 1:]
entree, sortie, nom, couleur = argv[0], argv[1], argv[2], argv[3].lstrip("#")
r, v, b = (int(couleur[i:i + 2], 16) / 255 for i in (0, 2, 4))
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=entree)
cibles = [o for o in bpy.data.objects if o.type == "MESH" and (o.name == nom or o.name.startswith(nom + ".")
                                                                 or any(m and m.name.startswith(nom) for m in o.data.materials))]
if not cibles:
    raise SystemExit("partie introuvable : " + nom)
m = bpy.data.materials.new(nom)
m.use_nodes = True
bsdf = m.node_tree.nodes.get("Principled BSDF")
bsdf.inputs["Base Color"].default_value = (r ** 2.2, v ** 2.2, b ** 2.2, 1.0)  # sRGB -> linéaire
bsdf.inputs["Roughness"].default_value = 0.15 if nom.startswith("yeux") or nom.startswith("oeil") else 0.7
for o in cibles:
    o.data.materials.clear()
    o.data.materials.append(m)
bpy.ops.export_scene.gltf(filepath=sortie, export_format="GLB")
print("RECOLORE OK", nom, len(cibles))
