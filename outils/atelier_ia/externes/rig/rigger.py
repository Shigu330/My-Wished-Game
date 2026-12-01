"""Cale un modèle (GLB) sur le squelette d'un animal Quaternius (GLB, copie) et exporte un GLB animé.
Usage : blender -b --factory-startup --python-exit-code 1 -P rigger.py -- squelette.glb modele.glb sortie.glb
            rot_z_deg mode [ech_translations] [queue] [--lacet deg] [--retourner] [--rapport fichier.json] [--nom nom]
  ech_translations = auto (l'échelle de l'armature lue dans le fichier : c'est la bonne) ou un nombre (essais)
  queue = courte | moyenne | longue (jusqu'où la queue du modèle IA s'étend le long des os de queue), ou auto :
          celle des trois qui déforme le moins le modèle en longueur (un blaireau posé sur le squelette du renard
          n'a pas sa longue queue : étiré jusqu'au bout, son arrière-train suivait les pattes arrière)
  mode  = auto (poids automatiques de Blender) ou transfert (poids copiés depuis le maillage d'origine de l'animal)
  --lacet deg  : sens du modèle, tel que le calcule orientations.py (rotation autour de la verticale qui amène son
                 avant vers +Z glTF = −Y Blender). Sans lui, le sens tête / queue est seulement supposé (la tête du
                 côté +Y de l'axe du corps) et le rapport le dit : « sens non vérifié ».
  --retourner  : demi-tour du modèle (quand on a vu l'animal marcher à reculons)
  --rapport    : mesures écrites en JSON (sens, étirement, poids, maillages réunis, matériaux)

Le modèle peut avoir plusieurs maillages et plusieurs matériaux (modèle découpé en parties) : ils sont réunis en un
seul maillage, chaque partie garde son matériau. Aucun sommet ne sort sans poids : ceux que les poids automatiques
laissent de côté prennent les poids du sommet pesé le plus proche. S'il en reste, le script s'arrête en erreur.

Les animations doivent rester celles de l'animal d'origine : la place de chaque os est relevée avant et après la mise
à l'échelle du squelette, pour chaque animation. Un écart arrête le script (« animations infidèles »). Cas vu le
01/12 (SUIVI P-124) : les translations passées à l'échelle 1 au lieu de 100 laissaient les pieds (os à part, animés
par des déplacements) presque immobiles pendant que les pattes tournaient."""
import bpy, sys, math, json, os
from mathutils import Vector, Matrix, kdtree

argv = sys.argv[sys.argv.index("--") + 1:]
positionnels = []
for a in argv:
    if a.startswith("--"):
        break
    positionnels.append(a)
nommes = argv[len(positionnels):]


def option(nom, defaut=None):
    """Valeur d'une option nommée (« --lacet 30 ») ; pour un drapeau (« --retourner »), rend True s'il est là."""
    if nom not in nommes:
        return defaut
    i = nommes.index(nom)
    return nommes[i + 1] if i + 1 < len(nommes) and not nommes[i + 1].startswith("--") else True


src_squelette, src_modele, sortie = positionnels[0], positionnels[1], positionnels[2]
rot_z = float(positionnels[3]) if len(positionnels) > 3 else 180.0
mode = positionnels[4] if len(positionnels) > 4 else "auto"
lacet = option("--lacet")
lacet = float(lacet) if lacet not in (None, True) else None
retourner = bool(option("--retourner", False))
fichier_rapport = option("--rapport")
nom_modele = option("--nom", "Modele")
rapport = {"squelette": src_squelette, "modele": src_modele, "mode": mode}

bpy.ops.wm.read_factory_settings(use_empty=True)

def boite_monde(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx

# 1) Squelette + animations de l'animal.
bpy.ops.import_scene.gltf(filepath=src_squelette)
arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
if arm is None:
    raise SystemExit("ERREUR RIG : pas de squelette dans " + src_squelette)
arm.data.pose_position = "REST"
# L'armature Quaternius a une échelle x100 et une rotation : on les applique (échelle 1, sans rotation)
# pour que le maillage du modèle IA soit dans le même espace que le squelette.
ech_arm = arm.matrix_world.to_scale()[0]
ech_txt = positionnels[5] if len(positionnels) > 5 else "auto"
ech_loc = ech_arm if ech_txt in ("", "auto") else float(ech_txt)


def pose_de_repos(armature):
    """Un os sans clé dans une animation vaut sa pose de repos (comme dans le jeu), pas la pose laissée par une autre."""
    for pb in armature.pose.bones:
        pb.location, pb.scale = (0, 0, 0), (1, 1, 1)
        pb.rotation_quaternion, pb.rotation_euler = (1, 0, 0, 0), (0, 0, 0)


def places_des_os(armature):
    """{animation: [place de chaque os dans le monde, sur 4 images]} : ce que le squelette fait vraiment."""
    if armature.animation_data is None:
        armature.animation_data_create()
    ancienne, pose = armature.animation_data.action, armature.data.pose_position
    armature.data.pose_position = "POSE"
    places = {}
    for act in bpy.data.actions:
        pose_de_repos(armature)
        armature.animation_data.action = act
        if getattr(act, "slots", None) and len(act.slots):
            armature.animation_data.action_slot = act.slots[0]
        debut, fin = act.frame_range
        images = []
        for k in range(4):
            bpy.context.scene.frame_set(int(round(debut + (fin - debut) * k / 3)))
            images.append({pb.name: (armature.matrix_world @ pb.head).copy() for pb in armature.pose.bones})
        places[act.name] = images
    pose_de_repos(armature)
    armature.animation_data.action = ancienne
    armature.data.pose_position = pose
    bpy.context.view_layer.update()
    return places


def ecart_des_os(avant, apres, noms=None):
    """(écart le plus grand en part de la taille du squelette, « animation / os ») entre deux relevés. `noms` :
    {animation du second relevé: animation du premier}."""
    premier = next(iter(avant.values()))[0] if avant else {}
    pts = list(premier.values())
    taille = max((max(p[k] for p in pts) - min(p[k] for p in pts) for k in range(3)), default=0.0) if pts else 0.0
    ecart, pire = 0.0, ""
    for nom, images in apres.items():
        for a_, b_ in zip(avant.get((noms or {}).get(nom, nom), []), images):
            for os_nom, p in b_.items():
                if os_nom in a_ and (p - a_[os_nom]).length > ecart:
                    ecart, pire = (p - a_[os_nom]).length, f"{nom} / {os_nom}"
    return ecart / max(taille, 1e-9), pire


places_avant = places_des_os(arm)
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
# Vérification : chaque os est-il, dans chaque animation, là où il était avant la mise à l'échelle ?
ecart_rel, pire = ecart_des_os(places_avant, places_des_os(arm))
rapport["fidelite"] = {"ecart": round(ecart_rel, 4), "pire": pire, "echelle_armature": round(ech_arm, 4),
                       "echelle_translations": round(ech_loc, 4)}
print("fidélité des animations : écart", round(ecart_rel, 4), pire)
for o in enfants:
    if o.type == "MESH":
        o.parent = arm
        o.matrix_parent_inverse = arm.matrix_world.inverted()
bpy.context.view_layer.update()
corps_anim = [o for o in bpy.data.objects if o.type == "MESH" and o.parent == arm]
autres = [o for o in bpy.data.objects if o.type == "MESH" and o.parent != arm]
bpy.context.view_layer.update()
a_mn, a_mx = boite_monde(corps_anim) if corps_anim else boite_monde([arm])
print("boite animal", a_mn, a_mx)
# Os qui déforment vraiment l'animal d'origine (les os d'aide, cibles d'IK par exemple, n'ont pas de sommets).
os_utiles = set()
for o in corps_anim:
    utilises = {g.group for v in o.data.vertices for g in v.groups if g.weight > 0.001}
    os_utiles |= {g.name for g in o.vertex_groups if g.index in utilises}
os_utiles &= {b.name for b in arm.data.bones}

# 2) Modèle IA : un seul maillage (les parties gardent leur matériau), transformations appliquées.
deja_la = set(bpy.data.objects)
actions_du_squelette = set(bpy.data.actions)
bpy.ops.import_scene.gltf(filepath=src_modele)
nouveaux = [o for o in bpy.data.objects if o not in deja_la]
# Un modèle déjà animé arrive avec les animations de son ANCIEN squelette : elles ne valent rien sur le nouveau
# (os absents ou placés ailleurs) et le jeu, qui prend la première action du bon nom, jouait celles-là.
anciennes = [a for a in bpy.data.actions if a not in actions_du_squelette]
rapport["animations_retirees"] = sorted(a.name for a in anciennes)
for a in anciennes:
    bpy.data.actions.remove(a)
# Un modèle déjà animé arrive aussi avec les formes de ses os (« Icosphere », cachée) : ce ne sont pas des parties.
formes = {pb.custom_shape for o in nouveaux if o.type == "ARMATURE" for pb in o.pose.bones if pb.custom_shape}
maillages = [o for o in nouveaux if o.type == "MESH" and len(o.data.polygons) and o not in formes and o.visible_get()]
if not maillages:
    raise SystemExit("ERREUR RIG : aucun maillage dans " + src_modele)
# Les noms d'abord : une fois les maillages réunis, les objets absorbés n'existent plus (les lire plante).
a_retirer = [o.name for o in nouveaux if o not in maillages]
bpy.ops.object.select_all(action="DESELECT")
for o in maillages:
    o.select_set(True)
bpy.context.view_layer.objects.active = maillages[0]
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
for o in maillages:  # un modèle déjà animé : son ancien squelette ne doit pas déformer ni laisser ses poids
    for m in [m for m in o.modifiers if m.type == "ARMATURE"]:
        o.modifiers.remove(m)
    o.vertex_groups.clear()
rapport["maillages_reunis"] = len(maillages)
if len(maillages) > 1:
    bpy.ops.object.join()
modele = bpy.context.view_layer.objects.active
modele.name = nom_modele
for nom in a_retirer:
    o = bpy.data.objects.get(nom)
    if o is not None and o != modele:
        bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.object.select_all(action="DESELECT")
modele.select_set(True)
bpy.context.view_layer.objects.active = modele
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
rapport["materiaux"] = [m.name for m in modele.data.materials if m]

# Orientation : même sens que l'animal. L'axe du corps vient d'une analyse en composantes principales dans le plan
# horizontal ; son SENS (où est la tête) vient du lacet donné (image de référence), jamais d'une habitude.
import numpy as np
P = np.array([v.co[:] for v in modele.data.vertices])
c = P[:, :2] - P[:, :2].mean(0)
w, vecs = np.linalg.eigh(c.T @ c)
ax = vecs[:, np.argmax(w)]
allonge = bool(w.max() > 1.4 * max(w.min(), 1e-12))
if lacet is not None:
    # Avant du modèle dans son propre repère : le lacet l'amène sur −Y de Blender, donc avant = Rz(−lacet)·(0, −1).
    l = math.radians(lacet)
    devant = np.array([-math.sin(l), -math.cos(l)])
    if allonge and abs(float(ax @ devant)) >= math.cos(math.radians(50)):
        tete = ax if float(ax @ devant) > 0 else -ax  # l'axe long est plus précis que le lacet ; le lacet donne le sens
    else:
        tete = devant  # modèle trapu, ou plus large que long (ailes ouvertes) : l'axe long n'est pas celui du corps
    rapport["sens"] = {"source": "lacet", "lacet": lacet, "verifie": True}
else:
    tete = ax if ax[1] >= 0 else -ax  # supposition : la tête du côté +Y (vrai pour certaines sorties seulement)
    rapport["sens"] = {"source": "supposition", "verifie": False}
theta = -math.pi / 2 - math.atan2(tete[1], tete[0]) + math.radians(rot_z) + (math.pi if retourner else 0.0)
rapport["sens"]["retourne"] = retourner
rapport["sens"]["axe_long"] = allonge
print("axe du corps", ax, "tête vers", tete, "rotation appliquée (deg)", math.degrees(theta))
modele.data.transform(Matrix.Rotation(theta, 4, "Z"))
modele.data.update()
bpy.context.view_layer.update()
m_mn, m_mx = boite_monde([modele])
# Calage : hauteur et largeur à l'échelle de la hauteur de l'animal ; longueur du museau (−Y)
# jusqu'à un peu derrière la racine de la queue (le blaireau a une queue courte).
os_ = {b.name: arm.matrix_world @ b.head_local for b in arm.data.bones}
os_bout = {b.name: arm.matrix_world @ b.tail_local for b in arm.data.bones}
# Sens de l'animal : la tête (ou le haut du cou) est-elle vers −Y ou +Y ?
os_tete = next((os_[n] for n in ("Head", "Neck3", "Neck2", "Neck1", "Neck") if n in os_), None)
centre_y = (a_mn.y + a_mx.y) / 2
avant = -1 if (os_tete is None or os_tete.y < centre_y) else 1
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
queue = positionnels[6] if len(positionnels) > 6 else "courte"
FRACTIONS = {"courte": 0.2, "moyenne": 0.55, "longue": 1.0}
nez = a_mn.y if avant < 0 else a_mx.y
pieds_z = a_mn.z
haut = a_mx.z - pieds_z
s = haut / max(m_mx.z - m_mn.z, 1e-9)


def echelle_longueur(q):
    fin = racine_q.y + FRACTIONS[q] * (bout_q.y - racine_q.y)
    return abs(fin - nez) / max(m_mx.y - m_mn.y, 1e-9)


if queue not in FRACTIONS:  # auto : la queue qui garde le mieux les proportions du modèle
    queue = min(FRACTIONS, key=lambda q: abs(math.log(max(echelle_longueur(q), 1e-9) / s)))
rapport["queue"] = queue
# Ce que chaque étendue ferait au modèle (1 = proportions gardées) : pour essayer les autres si les animations clochent.
rapport["queues"] = {q: round(echelle_longueur(q) / s, 3) for q in FRACTIONS}
s_y = echelle_longueur(queue)
cx = (m_mn.x + m_mx.x) / 2
rapport["etirement"] = round(s_y / s, 3)  # 1 = proportions gardées ; loin de 1 = le modèle a été déformé en longueur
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
def sans_poids():
    return [v.index for v in modele.data.vertices if not any(g.weight > 0.001 for g in v.groups)]


def transferer():
    """Poids copiés depuis le maillage d'origine de l'animal (au plus près)."""
    source = max(corps_anim, key=lambda o: len(o.data.vertices))
    if not any(m.type == "ARMATURE" for m in modele.modifiers):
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


def os_le_plus_proche(manquants):
    """Dernier recours (aucun sommet pesé) : chaque sommet suit l'os qui déforme le plus proche de lui."""
    segments = [(b.name, arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local) for b in arm.data.bones
                if (b.name in os_utiles if os_utiles else b.use_deform)]
    for i in manquants:
        p = modele.matrix_world @ modele.data.vertices[i].co

        def distance(seg):
            a, b = seg[1], seg[2]
            t = max(0.0, min(1.0, (p - a).dot(b - a) / max((b - a).length_squared, 1e-12)))
            return (p - (a + (b - a) * t)).length
        nom = min(segments, key=distance)[0]
        (modele.vertex_groups.get(nom) or modele.vertex_groups.new(name=nom)).add([i], 1.0, "REPLACE")


def voisins(manquants):
    """Les sommets sans poids prennent ceux du sommet pesé le plus proche (petits morceaux isolés, intérieurs…)."""
    manquants = set(manquants)
    peses = [v for v in modele.data.vertices if v.index not in manquants]
    arbre = kdtree.KDTree(len(peses))
    for k, v in enumerate(peses):
        arbre.insert(v.co, k)
    arbre.balance()
    for i in manquants:
        _, k, _ = arbre.find(modele.data.vertices[i].co)
        for g in peses[k].groups:
            if g.weight > 0.001:
                modele.vertex_groups[g.group].add([i], g.weight, "REPLACE")


methode = []
if mode == "transfert" and corps_anim:
    transferer()
    methode.append("transfert")
else:
    bpy.ops.object.select_all(action="DESELECT")
    modele.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    try:
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    except RuntimeError as e:
        print("poids automatiques refusés :", e)
    methode.append("automatique")
# Tests seulement (tests/test_blender.py) : « vides » fait comme si les poids automatiques n'avaient rien donné,
# « sans_transfert » ferme en plus le premier repli, « trous » retire les poids d'un sommet sur sept (morceaux que
# Blender ne sait pas peser). Sans cette variable, rien ne change.
ESSAI_POIDS = os.environ.get("ATELIER_ESSAI_POIDS", "")
if "vides" in ESSAI_POIDS or "trous" in ESSAI_POIDS:  # les groupes des os existent, des sommets n'y sont plus
    pas = 1 if "vides" in ESSAI_POIDS else 7
    for g in modele.vertex_groups:
        g.remove([v.index for v in modele.data.vertices if v.index % pas == 0])
if not any(m.type == "ARMATURE" for m in modele.modifiers):
    modele.parent = arm
    modele.matrix_parent_inverse = arm.matrix_world.inverted()
    modele.modifiers.new("Armature", "ARMATURE").object = arm
n_sommets = len(modele.data.vertices)
manquants = sans_poids()
rapport["poids"] = {"sommets": n_sommets, "sans_poids_avant": len(manquants)}
if (len(manquants) > 0.5 * n_sommets and "transfert" not in methode and "sans_transfert" not in ESSAI_POIDS
        and any(len(o.vertex_groups) for o in corps_anim)):
    # Les poids automatiques ont échoué (maillage en plusieurs coques, faces intérieures) : poids de l'animal d'origine.
    transferer()
    methode.append("transfert (repli)")
    manquants = sans_poids()
if manquants and len(manquants) == n_sommets:
    os_le_plus_proche(manquants)
    methode.append("os le plus proche")
    manquants = sans_poids()
if manquants:
    voisins(manquants)
    methode.append("voisins")
# Au plus 4 os par sommet (limite du format et du jeu), poids ramenés à un total de 1.
bpy.ops.object.select_all(action="DESELECT")
modele.select_set(True)
bpy.context.view_layer.objects.active = modele
if modele.vertex_groups:
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
restants = sans_poids()
rapport["poids"].update(methode=" + ".join(methode), sans_poids=len(restants), groupes=len(modele.vertex_groups))
if rapport["fidelite"]["ecart"] > 0.01:
    rapport["erreur"] = (f"animations infidèles : les os s'écartent de {rapport['fidelite']['ecart'] * 100:.0f} % de la "
                         f"taille du squelette ({rapport['fidelite']['pire']})")
print("RESULTAT groupes", len(modele.vertex_groups), "sommets sans poids", len(restants), "/", n_sommets,
      "méthode", rapport["poids"]["methode"])


def ecrire_rapport():
    if fichier_rapport and fichier_rapport is not True:
        with open(fichier_rapport, "w", encoding="utf-8") as f:
            json.dump(rapport, f, ensure_ascii=False, indent=1)


if rapport.get("erreur"):  # animations infidèles : rien n'est écrit, la demande dit pourquoi
    ecrire_rapport()
    raise SystemExit("ERREUR RIG : " + rapport["erreur"])
if restants:
    rapport["erreur"] = f"{len(restants)} sommets sans poids"
    ecrire_rapport()
    raise SystemExit(f"ERREUR RIG : {len(restants)} sommets sans poids sur {n_sommets}")

# 4) On retire l'animal d'origine et les objets parasites, on exporte avec toutes les animations.
for o in corps_anim + autres:
    bpy.data.objects.remove(o, do_unlink=True)
arm.data.pose_position = "POSE"
# Une seule action par nom : les packs gardent parfois deux copies (« Walk » et « AnimalArmature|Walk »). On garde
# la moins préfixée et on lui donne le nom nu, celui que le jeu cherche.
gardees, doublons, origine_de = {}, [], {}
for a in sorted(bpy.data.actions, key=lambda a: (a.name.count("|"), a.name)):
    court = a.name.rsplit("|", 1)[-1]
    if court in gardees:
        doublons.append(a)
    else:
        gardees[court] = a
        origine_de[court] = a.name
rapport["animations_en_double"] = len(doublons)
for a in doublons:
    bpy.data.actions.remove(a)
for court, a in gardees.items():
    a.name = court
# Pose de repos avant l'export : un os sans clé dans une animation doit y valoir sa pose de repos. Sans cela, la
# première animation exportée gardait, sur ces os, la pose laissée par la dernière animation lue (queue et pieds
# déplacés pendant « Attack » sur le renard).
if arm.animation_data:
    arm.animation_data.action = None
pose_de_repos(arm)
bpy.context.view_layer.update()
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=sortie, export_format="GLB", export_animations=True,
                          export_animation_mode="ACTIONS", export_skins=True, export_yup=True,
                          export_image_format="AUTO")
rapport["os"] = len(arm.data.bones)
rapport["animations"] = len(bpy.data.actions)
rapport["noms_animations"] = sorted(a.name for a in bpy.data.actions)
print("EXPORT", sortie)

# 5) Le fichier écrit est relu : ses os bougent-ils, dans chaque animation, comme ceux de l'animal d'origine ?
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
avant_relecture = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=sortie)
relu = next((o for o in bpy.data.objects if o not in avant_relecture and o.type == "ARMATURE"), None)
if relu is None:
    ecart_fichier, pire_fichier = 1.0, "pas de squelette dans le fichier écrit"
else:
    ecart_fichier, pire_fichier = ecart_des_os(places_avant, places_des_os(relu), origine_de)
rapport["fidelite"].update(ecart_fichier=round(ecart_fichier, 4), pire_fichier=pire_fichier)
print("fidélité du fichier écrit : écart", round(ecart_fichier, 4), pire_fichier)
if ecart_fichier > 0.01:
    rapport["erreur"] = (f"animations infidèles dans le fichier écrit : les os s'écartent de {ecart_fichier * 100:.0f} % "
                         f"de la taille du squelette ({pire_fichier})")
    ecrire_rapport()
    os.remove(sortie)
    raise SystemExit("ERREUR RIG : " + rapport["erreur"])
ecrire_rapport()
print("RIG OK", json.dumps(rapport, ensure_ascii=False))
