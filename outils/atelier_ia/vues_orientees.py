"""Blender : vue 3/4 avant (comme la Galerie : 30° à droite de l'avant, un peu au-dessus) de chaque modèle, APRÈS
la rotation d'orientations.json. Sert à contrôler l'axe avant (la tête doit être devant, tournée vers la gauche).
Usage : blender -b --factory-startup -P vues_orientees.py -- liste.json dossier_sortie [taille=224] [azimuts=30]
liste.json : [[fichier, tangage, lacet], ...] ; sortie : <dossier>/<n°>.png (un azimut) ou <n°>_<azimut>.png"""
import bpy, sys, json, math, os
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
liste = json.load(open(argv[0], encoding="utf-8"))
dossier = argv[1]
T = int(argv[2]) if len(argv) > 2 else 224
AZ = [float(a) for a in argv[3].split(",")] if len(argv) > 3 else [30.0]  # 0 = face, 180 = dos, 90 = profil
os.makedirs(dossier, exist_ok=True)

for i, (f, tangage, lacet) in enumerate(liste):
    try:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=f)
        for a in [o for o in bpy.data.objects if o.type == "ARMATURE"]:
            a.data.pose_position = "REST"
        racines = [o for o in bpy.data.objects if o.parent is None]
        # glTF : d'abord autour de X (tangage), puis autour de Y (lacet) ; Y glTF = Z Blender.
        R = Matrix.Rotation(math.radians(lacet), 4, "Z") @ Matrix.Rotation(math.radians(tangage), 4, "X")
        for o in racines:
            o.matrix_world = R @ o.matrix_world
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        pts = []
        for o in bpy.data.objects:
            if o.type == "MESH":
                ev = o.evaluated_get(dg)
                m = ev.to_mesh()
                pts += [ev.matrix_world @ v.co for v in m.vertices]
                ev.to_mesh_clear()
        mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        c, r = (mn + mx) / 2, (mx - mn).length / 2
        sc = bpy.context.scene
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        sc.collection.objects.link(cam)
        sc.camera = cam
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = r * 2.05
        sc.render.engine = "BLENDER_WORKBENCH"
        sc.display.shading.light = "STUDIO"
        sc.display.shading.color_type = os.environ.get("VUES_COULEUR", "TEXTURE")  # RANDOM : une couleur par partie
        sc.render.resolution_x = sc.render.resolution_y = T
        cam.data.clip_end = r * 10
        sc.world = bpy.data.worlds.new("fond")
        sc.world.color = (0.62, 0.64, 0.6)
        for a in AZ:
            az, el = math.radians(a), math.radians(20)
            d = Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)))  # avant = -Y Blender
            cam.location = c + d * r * 4
            cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = os.path.join(dossier, f"{i}.png" if len(AZ) == 1 else f"{i}_{int(a)}.png")
            bpy.ops.render.render(write_still=True)
    except Exception as e:
        print("ECHEC", f, e)
print("VUES OK")
