"""Blender : rend 4 vues (face, dos, profil, dessus) d'un GLB, fond blanc, couleurs de texture sans éclairage cuit.
Usage : blender -b --factory-startup -P miniature.py -- modele.glb dossier_sortie [--lacet deg] [--sans-rendu]
Écrit aussi dossier_sortie/vues.json : pour chaque vue, la direction (repère de Blender) d'où le modèle est regardé.
--sans-rendu : seulement vues.json (les tests tournent sur des machines sans carte graphique).
--lacet : sens du modèle à la façon d'orientations.py (la rotation qui amène son avant vers +Z du glTF). Sans lui,
l'avant est supposé en +Z (vrai pour un modèle animé par l'Atelier, pas pour un modèle brut de SPAR3D)."""
import bpy, sys, math, json, os
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
src, sortie = argv[0], argv[1]
LACET = float(argv[argv.index("--lacet") + 1]) if "--lacet" in argv else 0.0
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
for a in [o for o in bpy.data.objects if o.type == "ARMATURE"]:
    a.data.pose_position = "REST"  # pose de repos : boîte englobante juste
bpy.context.view_layer.update()
objs = [o for o in bpy.data.objects if o.type == "MESH"]
pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
centre = (mn + mx) / 2
taille = max((mx - mn).x, (mx - mn).y, (mx - mn).z)
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "FLAT"
sc.display.shading.color_type = "TEXTURE"
sc.display.shading.show_object_outline = True
sc.render.resolution_x = sc.render.resolution_y = 320
sc.render.film_transparent = False
sc.world = bpy.data.worlds.new("fond")
sc.world.color = (1, 1, 1)
sc.view_settings.view_transform = "Standard"
cam_d = bpy.data.cameras.new("cam")
cam_d.type = "ORTHO"
cam_d.ortho_scale = taille * 1.15
cam = bpy.data.objects.new("cam", cam_d)
sc.collection.objects.link(cam)
sc.camera = cam
# glTF : l'avant du modèle est +Z glTF = -Y Blender.
VUES = {"face": Vector((0, -1, 0.15)), "dos": Vector((0, 1, 0.15)), "profil": Vector((1, 0, 0.15)),
        "dessus": Vector((0.001, -0.3, 1))}
TOURNER = Matrix.Rotation(math.radians(-LACET), 3, "Z")  # l'avant du modèle : Rz(−lacet)·(0, −1)
VUES = {nom: (TOURNER @ d).normalized() for nom, d in VUES.items()}
os.makedirs(sortie, exist_ok=True)
with open(os.path.join(sortie, "vues.json"), "w", encoding="utf-8") as f:
    json.dump({"lacet": LACET, "vues": {nom: [round(x, 4) for x in d] for nom, d in VUES.items()}}, f)
if "--sans-rendu" in argv:
    print("MINIATURE OK (sans rendu)")
    sys.exit(0)
for nom, d in VUES.items():
    cam.location = centre + d.normalized() * taille * 3
    cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = f"{sortie}/{nom}.png"
    bpy.ops.render.render(write_still=True)
print("MINIATURE OK")
