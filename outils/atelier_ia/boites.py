"""Blender : boîte englobante réelle (maillages en pose de repos, squelette appliqué) de chaque GLB/GLTF de la liste,
en coordonnées glTF (Y vers le haut). La galerie s'en sert pour cadrer (la boîte vue par model-viewer inclut les os).
Usage : blender -b --factory-startup -P boites.py -- liste.json sortie.json"""
import bpy, sys, json
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
liste = json.load(open(argv[0], encoding="utf-8"))
sortie = {}
for f in liste:
    try:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=f)
        for a in [o for o in bpy.data.objects if o.type == "ARMATURE"]:
            a.data.pose_position = "REST"
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        pts = []
        for o in bpy.data.objects:
            if o.type != "MESH":
                continue
            ev = o.evaluated_get(dg)
            m = ev.to_mesh()
            pts += [ev.matrix_world @ v.co for v in m.vertices]
            ev.to_mesh_clear()
        if not pts:
            continue
        mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        c, t = (mn + mx) / 2, mx - mn
        # Blender (x, y, z) -> glTF (x, z, -y)
        sortie[f] = [round(c.x, 4), round(c.z, 4), round(-c.y, 4), round(t.x, 4), round(t.z, 4), round(t.y, 4)]
    except Exception as e:
        print("ECHEC", f, e)
json.dump(sortie, open(argv[1], "w", encoding="utf-8"))
print("BOITES OK", len(sortie))
