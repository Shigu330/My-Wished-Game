"""Blender : planche de contrôle d'un modèle par parties, une couleur franche par partie, plusieurs angles.

Usage : blender -b --factory-startup -P vues_parties.py -- modele.glb sortie.png [taille=320] [azimuts=30,90,180,270] [lacet=0]
Moteur Workbench (processeur suffit), lumière studio, contour noir : chaque partie se lit d'un coup d'œil.
Les parties sont les matériaux (ou, à défaut, les objets) du fichier."""
import bpy
import math
import os
import sys
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
ENTREE, SORTIE = argv[0], argv[1]
T = int(argv[2]) if len(argv) > 2 else 320
AZ = [float(a) for a in argv[3].split(",")] if len(argv) > 3 else [30.0, 90.0, 180.0, 270.0]
LACET = float(argv[4]) if len(argv) > 4 else 0.0
PALETTE = [(0.85, 0.33, 0.31), (0.30, 0.60, 0.85), (0.40, 0.75, 0.40), (0.95, 0.75, 0.25), (0.65, 0.45, 0.80),
           (0.30, 0.80, 0.80), (0.90, 0.55, 0.75), (0.60, 0.60, 0.60), (0.55, 0.40, 0.25), (0.20, 0.35, 0.55),
           (0.75, 0.85, 0.35), (0.95, 0.60, 0.40), (0.45, 0.30, 0.55), (0.25, 0.55, 0.45), (0.85, 0.85, 0.85),
           (0.35, 0.35, 0.35)]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ENTREE)
for a in [o for o in bpy.data.objects if o.type == "ARMATURE"]:
    a.data.pose_position = "REST"
for o in [o for o in bpy.data.objects if o.type == "MESH" and not o.visible_get()]:
    bpy.data.objects.remove(o, do_unlink=True)
racines = [o for o in bpy.data.objects if o.parent is None]
R = Matrix.Rotation(math.radians(LACET), 4, "Z")
for o in racines:
    o.matrix_world = R @ o.matrix_world
bpy.context.view_layer.update()

maillages = [o for o in bpy.data.objects if o.type == "MESH"]
mats = []
for o in maillages:
    if not o.data.materials:
        m = bpy.data.materials.new(o.name)
        o.data.materials.append(m)
    for m in o.data.materials:
        if m and m not in mats:
            mats.append(m)
for i, m in enumerate(mats):
    c = PALETTE[i % len(PALETTE)]
    m.diffuse_color = (c[0], c[1], c[2], 1.0)

dg = bpy.context.evaluated_depsgraph_get()
pts = []
for o in maillages:
    e = o.evaluated_get(dg)
    pts += [e.matrix_world @ v.co for v in e.data.vertices]
lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
centre, rayon = (lo + hi) / 2, (hi - lo).length / 2

sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "STUDIO"
sc.display.shading.color_type = "MATERIAL"
sc.display.shading.show_object_outline = True
sc.display.shading.show_cavity = True
sc.render.film_transparent = False
sc.world = bpy.data.worlds.new("fond")
sc.world.color = (1, 1, 1)
sc.render.resolution_x = sc.render.resolution_y = T
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.lens = 50
dist = rayon / math.tan(cam.data.angle / 2) * 1.08

dossier = os.path.splitext(SORTIE)[0] + "_vues"
os.makedirs(dossier, exist_ok=True)
images = []
for az in AZ:
    # az = 0 : face (avant du modèle vers -Y Blender) ; 90 : profil ; 180 : dos.
    a, el = math.radians(az), math.radians(15)
    pos = centre + Vector((math.sin(a) * math.cos(el), -math.cos(a) * math.cos(el), math.sin(el))) * dist
    cam.location = pos
    cam.rotation_euler = (centre - pos).to_track_quat("-Z", "Y").to_euler()
    f = os.path.join(dossier, f"az{int(az):03d}.png")
    sc.render.filepath = f
    bpy.ops.render.render(write_still=True)
    images.append(f)

# Planche : les vues côte à côte.
planche = bpy.data.images.new("planche", T * len(images), T)
pix = [1.0] * (T * len(images) * T * 4)
for k, f in enumerate(images):
    im = bpy.data.images.load(f)
    src = list(im.pixels[:])
    for y in range(T):
        d0 = (y * T * len(images) + k * T) * 4
        pix[d0:d0 + T * 4] = src[y * T * 4:(y + 1) * T * 4]
planche.pixels[:] = pix
planche.filepath_raw = SORTIE
planche.file_format = "PNG"
planche.save()
print("VUES OK", SORTIE, len(mats), "parties")
