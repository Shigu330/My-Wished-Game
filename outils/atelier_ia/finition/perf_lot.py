"""Blender : rapport de performance de plusieurs modèles d'un coup (pour les badges de la Galerie).
Usage : blender -b --factory-startup -P perf_lot.py -- liste.json sortie.json
liste.json : [[fichier, categorie], ...] ; sortie : {fichier: {triangles, sommets, materiaux, textures, os,
memoire_mo, budget_triangles, categorie, badge}}"""
import bpy
import json
import sys

argv = sys.argv[sys.argv.index("--") + 1:]
liste = json.load(open(argv[0], encoding="utf-8"))
BUDGETS = {"creature": (8000, 12000), "boss": (25000, 40000), "legendaire": (25000, 40000), "decor": (2000, 6000),
           "objet": (1000, 3000)}
MEMOIRE = {"boss": 64, "legendaire": 64}  # Mo au-delà desquels le badge n'est plus vert (24 sinon)
sortie = {}
for f, cat in liste:
    try:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=f)
        dg = bpy.context.evaluated_depsgraph_get()
        tris = sommets = 0
        for o in bpy.data.objects:
            if o.type == "MESH" and o.visible_get():
                m = o.evaluated_get(dg).to_mesh()
                tris += sum(len(p.vertices) - 2 for p in m.polygons)
                sommets += len(m.vertices)
                o.evaluated_get(dg).to_mesh_clear()
        textures = [list(i.size) for i in bpy.data.images if i.size[0] > 0]
        os_ = sum(len(o.data.bones) for o in bpy.data.objects if o.type == "ARMATURE")
        mo = (sum(w * h * 4 * 1.33 for w, h in textures) + sommets * (48 + (16 if os_ else 0)) + tris * 12) / 2**20
        cible, maxi = BUDGETS.get(cat, BUDGETS["creature"])
        badge = "vert" if tris <= maxi and mo <= MEMOIRE.get(cat, 24) else "orange" if tris <= maxi * 2 else "rouge"
        sortie[f] = {"triangles": tris, "sommets": sommets, "materiaux": len([m for m in bpy.data.materials if m.users]),
                     "textures": textures, "os": os_, "memoire_mo": round(mo, 1), "budget_triangles": [cible, maxi],
                     "categorie": cat, "badge": badge}
    except Exception as e:
        print("ECHEC", f, e)
json.dump(sortie, open(argv[1], "w", encoding="utf-8"))
print("PERF OK", len(sortie))
