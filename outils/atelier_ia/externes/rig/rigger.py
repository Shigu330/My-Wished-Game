"""Cale un modèle (GLB) sur le squelette d'un animal Quaternius (GLB, copie) et exporte un GLB animé.
Usage : blender -b --factory-startup -P rigger.py -- squelette.glb modele.glb sortie.glb rot_z_deg mode [ech_translations] [queue]
  queue = courte | moyenne | longue (jusqu'où la queue du modèle IA s'étend le long des os de queue)
  mode = auto (poids automatiques de Blender) ou transfert (poids copiés depuis le maillage d'origine de l'animal)."""
import bpy, sys, math
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
src_squelette, src_modele, sortie = argv[0], argv[1], argv[2]
rot_z = float(argv[3]) if len(argv) > 3 else 180.0
mode = argv[4] if len(argv) > 4 else "auto"

bpy.ops.wm.read_factory_settings(use_empty=True)

def boite_monde(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx

# 1) Squelette + animations de l'animal.
bpy.ops.import_scene.gltf(filepath=src_squelette)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
arm.data.pose_position = "REST"
# L'armature Quaternius a une échelle x100 et une rotation : on les applique (échelle 1, sans rotation)
# pour que le maillage du modèle IA soit dans le même espace que le squelette.
ech_arm = arm.matrix_world.to_scale()[0]
ech_loc = float(argv[5]) if len(argv) > 5 else ech_arm
enfants = [o for o in bpy.data.objects if o.parent == arm]
bpy.ops.object.select_all(action="DESELECT")
arm.select_set(True)
for o in enfants:
    o.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
# Les translations des animations sont en unités locales des os : on les remet à l'échelle.
def courbes(action):
    if hasattr(action, "fcurves") and len(action.fcurves):
        return list(action.fcurves)
    res = []
    for couche in getattr(action, "layers", []):
        for bande in couche.strips:
            for sac in getattr(bande, "channelbags", []):
                res.extend(sac.fcurves)
    return res
n_loc = 0
for act in bpy.data.actions:
    for fc in courbes(act):
        if fc.data_path.endswith(".location"):
            for k in fc.keyframe_points:
                k.co.y *= ech_loc
                k.handle_left.y *= ech_loc
                k.handle_right.y *= ech_loc
            n_loc += 1
print("echelle armature appliquee", ech_arm, "courbes de translation corrigees", n_loc)
for o in enfants:
    if o.type == "MESH":
        o.parent = arm
        o.matrix_parent_inverse = arm.matrix_world.inverted()
bpy.context.view_layer.update()
corps_anim = [o for o in bpy.data.objects if o.type == "MESH" and o.parent == arm]
autres = [o for o in bpy.data.objects if o.type == "MESH" and o.parent != arm]
bpy.context.view_layer.update()
a_mn, a_mx = boite_monde(corps_anim)
print("boite animal", a_mn, a_mx)

# 2) Modèle IA : un seul maillage, transformations appliquées.
avant = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=src_modele)
nouveaux = [o for o in bpy.data.objects if o not in avant]
maillages = [o for o in nouveaux if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in maillages:
    o.select_set(True)
bpy.context.view_layer.objects.active = maillages[0]
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
if len(maillages) > 1:
    bpy.ops.object.join()
modele = bpy.context.view_layer.objects.active
modele.name = "Blaireau"
for o in nouveaux:
    if o != modele and o.name in bpy.data.objects:
        bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
# Orientation : même sens que l'animal.
# Axe du corps : analyse en composantes principales dans le plan horizontal.
import numpy as np
P = np.array([v.co[:] for v in modele.data.vertices])
c = P[:, :2] - P[:, :2].mean(0)
w, vecs = np.linalg.eigh(c.T @ c)
ax = vecs[:, np.argmax(w)]
if ax[1] < 0:  # la tête du modèle SF3D regarde vers +Y de Blender (−Z glTF)
    ax = -ax
theta = -math.pi / 2 - math.atan2(ax[1], ax[0]) + math.radians(rot_z)
print("axe du corps", ax, "rotation appliquée (deg)", math.degrees(theta))
modele.data.transform(Matrix.Rotation(theta, 4, "Z"))
modele.data.update()
bpy.context.view_layer.update()
m_mn, m_mx = boite_monde([modele])
# Calage : hauteur et largeur à l'échelle de la hauteur de l'animal ; longueur du museau (−Y)
# jusqu'à un peu derrière la racine de la queue (le blaireau a une queue courte).
os_ = {b.name: arm.matrix_world @ b.head_local for b in arm.data.bones}
os_bout = {b.name: arm.matrix_world @ b.tail_local for b in arm.data.bones}
# Sens de l'animal : la tête (ou le haut du cou) est-elle vers −Y ou +Y ?
tete = next((os_[n] for n in ("Head", "Neck3", "Neck2") if n in os_), None)
centre_y = (a_mn.y + a_mx.y) / 2
avant = -1 if (tete is None or tete.y < centre_y) else 1
if avant > 0:  # le modèle IA a la tête vers −Y : on le retourne
    modele.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
    modele.data.update()
    bpy.context.view_layer.update()
    m_mn, m_mx = boite_monde([modele])
# Queue : racine « Tail » ou « Tail1 », bout = extrémité du dernier os de queue.
noms_queue = sorted([n for n in os_ if n.startswith("Tail") and not n.endswith("_end_end")],
                    key=lambda n: (len(n), n))
racine_q = os_[noms_queue[0]] if noms_queue else Vector((0, centre_y, 0))
bout_q = os_bout[noms_queue[-1]] if noms_queue else racine_q
queue = argv[6] if len(argv) > 6 else "courte"
frac = {"courte": 0.2, "moyenne": 0.55, "longue": 1.0}.get(queue, 0.2)
arriere = racine_q.y + frac * (bout_q.y - racine_q.y)
nez = a_mn.y if avant < 0 else a_mx.y
pieds_z = a_mn.z
haut = a_mx.z - pieds_z
s = haut / (m_mx.z - m_mn.z)
s_y = abs(arriere - nez) / (m_mx.y - m_mn.y)
cx = (m_mn.x + m_mx.x) / 2
print("sens", avant, "queue", queue, "echelle hauteur/largeur", s, "echelle longueur", s_y, "etirement", s_y / s)
for v in modele.data.vertices:
    p = v.co
    if avant < 0:
        y = (p.y - m_mn.y) * s_y + nez
    else:
        y = nez - (m_mx.y - p.y) * s_y
    v.co = Vector(((p.x - cx) * s, y, (p.z - m_mn.z) * s + pieds_z))
taille_a = a_mx - a_mn
# Souder les sommets dédoublés aux coutures d'UV (sinon fissures quand ça bouge).
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.0001 * max(taille_a))
bpy.ops.object.mode_set(mode="OBJECT")
# Ombrage lisse : normales continues (moins de sommets exportés, contour du shader sans fissures).
bpy.ops.object.shade_smooth()

# 3) Poids.
if mode == "transfert":
    source = corps_anim[0]
    bpy.ops.object.select_all(action="DESELECT")
    modele.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_NAME")
    dt = modele.modifiers.new("transfert", "DATA_TRANSFER")
    dt.object = source
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "POLYINTERP_NEAREST"
    dt.layers_vgroup_select_src = "ALL"
    dt.layers_vgroup_select_dst = "NAME"
    bpy.ops.object.select_all(action="DESELECT")
    modele.select_set(True)
    bpy.context.view_layer.objects.active = modele
    bpy.ops.object.modifier_move_to_index(modifier="transfert", index=0)
    bpy.ops.object.modifier_apply(modifier="transfert")
else:
    bpy.ops.object.select_all(action="DESELECT")
    modele.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

sans_poids = sum(1 for v in modele.data.vertices if not any(g.weight > 0.001 for g in v.groups))
print("RESULTAT groupes", len(modele.vertex_groups), "sommets sans poids", sans_poids, "/", len(modele.data.vertices))

# 4) On retire l'animal d'origine et les objets parasites, on exporte avec toutes les animations.
for o in corps_anim + autres:
    bpy.data.objects.remove(o, do_unlink=True)
arm.data.pose_position = "POSE"
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=sortie, export_format="GLB", export_animations=True,
                          export_animation_mode="ACTIONS", export_skins=True, export_yup=True,
                          export_image_format="AUTO")
print("EXPORT", sortie)
