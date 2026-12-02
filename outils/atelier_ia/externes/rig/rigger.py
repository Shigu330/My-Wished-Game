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
  --rapport    : mesures écrites en JSON (sens, ajustement, étirement, poids, recalage au sol, fidélité)
  --sans-ajustement : le squelette garde ses proportions et le modèle est déformé pour tenir dans sa boîte (l'ancienne
                 façon ; elle reste le repli quand les pattes ne se lisent pas sur le modèle)
  --sans-recalage   : les animations ne sont pas recalées au sol

Le modèle peut avoir plusieurs maillages et plusieurs matériaux (modèle découpé en parties) : ils sont réunis en un
seul maillage, chaque partie garde son matériau. Aucun sommet ne sort sans poids : ceux que les poids automatiques
laissent de côté prennent les poids du sommet pesé le plus proche. S'il en reste, le script s'arrête en erreur.

Les animations doivent rester celles de l'animal d'origine : la place de chaque os est relevée avant et après la mise
à l'échelle du squelette, pour chaque animation. Un écart arrête le script (« animations infidèles »). Cas vu le
01/12 (SUIVI P-124) : les translations passées à l'échelle 1 au lieu de 100 laissaient les pieds (os à part, animés
par des déplacements) presque immobiles pendant que les pattes tournaient.

Le squelette est ajusté au modèle, pas l'inverse (SUIVI P-124, étape 2). Le modèle garde ses proportions. Des repères
sont lus de la même façon sur la surface de l'animal d'origine et sur celle du modèle : les pieds avant et arrière
(points bas, en deux paquets le long du corps), le ventre entre les pattes, le dessous et le dessus du corps le long
de l'axe. Chaque os va à la même place entre ces repères : même place le long du corps, même place entre le dessous
et le dessus du corps, et sous le corps à l'échelle des pattes. Les os ne tournent pas (les rotations des animations
gardent leur sens) ; les déplacements des animations sont mis à l'échelle des pattes ; les pieds à part restent soudés
au bas de leur patte comme dans l'animal d'origine. Si les repères ne se lisent pas (corps au ras du sol, pattes non
séparées), le script revient à l'ancienne façon (« boîte ») et le rapport dit pourquoi.

Enfin les animations sont recalées au sol : chaque racine du squelette est remontée, image par image, de ce dont ses
sommets passent sous le sol (un animal trapu couché sur le flanc ne s'enfonce plus), et une animation qui ne touche
jamais le sol est redescendue d'un bloc. Le sol est le bas du modèle au repos, là où le jeu le pose : le raton, dont
la pose de repos est au-dessus du zéro du fichier, marchait et mourait un quart de sa hauteur sous ce sol. Un saut
(nom contenant « jump ») garde sa hauteur. Une queue qui plonge toute seule ne soulève pas l'animal : pour le
corps, chaque sommet compte à sa place la plus haute, queue animée ou queue au repos. Ce dont la queue passe sous le
sol est noté à part (« queue_sous_le_sol »)."""
import bpy, sys, math, json, os, re
import numpy as np
from mathutils import Vector, Matrix, Quaternion, kdtree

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


def nuage(objs, n=60000):
    """Points tirés sur la surface des maillages (au prorata de l'aire), dans le monde, au repos. Toujours les mêmes
    pour un même maillage (tirage à graine fixe)."""
    hasard = np.random.default_rng(0)
    tris = []
    for o in objs:
        me = o.data
        me.calc_loop_triangles()
        co = np.empty(len(me.vertices) * 3, np.float64)
        me.vertices.foreach_get("co", co)
        M = np.array(o.matrix_world)
        co = co.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]
        t = np.empty(len(me.loop_triangles) * 3, np.int32)
        me.loop_triangles.foreach_get("vertices", t)
        tris.append(co[t.reshape(-1, 3)])
    T = np.concatenate(tris)
    aire = 0.5 * np.linalg.norm(np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]), axis=1)
    if aire.sum() <= 0:
        return T.reshape(-1, 3)
    t = T[hasard.choice(len(T), size=n, p=aire / aire.sum())]
    u, v = hasard.random(n), hasard.random(n)
    hors = u + v > 1
    u[hors], v[hors] = 1 - u[hors], 1 - v[hors]
    return t[:, 0] + u[:, None] * (t[:, 1] - t[:, 0]) + v[:, None] * (t[:, 2] - t[:, 0])


TRANCHES = 32


def reperes(P):
    """Repères d'un quadrupède debout, lus sur sa surface. u = place le long du corps (0 = museau, 1 = arrière),
    h = hauteur au-dessus des pieds, en part de la hauteur. Rend (repères, "") ou (None, raison)."""
    mn, mx = P.min(0), P.max(0)
    H, L, W = mx[2] - mn[2], mx[1] - mn[1], mx[0] - mn[0]
    if min(H, L, W) <= 0:
        return None, "maillage plat"
    y0, y1 = (mn[1], mx[1]) if avant < 0 else (mx[1], mn[1])
    u = (P[:, 1] - y0) / (y1 - y0)
    h = (P[:, 2] - mn[2]) / H
    cx = (mn[0] + mx[0]) / 2
    axe = np.abs(P[:, 0] - cx) < 0.12 * W
    # Un pied a une patte et un corps au-dessus de lui. Ce qui touche le sol sans rien au-dessus (une queue qui traîne,
    # une tête baissée) n'en est pas un : pris pour une paire de pieds, il envoyait les pattes du squelette dans la
    # queue. On ne garde donc que les tranches du corps assez hautes (la moitié de la hauteur courante du corps).
    tr = np.clip((u * TRANCHES).astype(int), 0, TRANCHES - 1)
    haut_tr = np.array([np.percentile(h[tr == i], 98) if (tr == i).sum() >= 12 else np.nan for i in range(TRANCHES)])
    sous_un_corps = (np.nan_to_num(haut_tr, nan=0.0) >= 0.5 * np.nanpercentile(haut_tr, 60))[tr]
    for seuil in (0.06, 0.03):
        bas = (h < seuil) & sous_un_corps
        if bas.sum() < 60:
            return None, "pas de pieds trouvés"
        ub = u[bas]
        c = np.percentile(ub, [15, 85])
        for _ in range(30):
            g = np.abs(ub[:, None] - c[None]).argmin(1)
            c = np.array([ub[g == i].mean() if (g == i).any() else c[i] for i in (0, 1)])
        parts = [(g == i).mean() for i in (0, 1)]
        zone = axe & (u > c[0] + 0.3 * (c[1] - c[0])) & (u < c[0] + 0.7 * (c[1] - c[0]))
        if zone.sum() < 30:
            return None, "pas de ventre trouvé entre les pattes"
        ventre, dos = np.percentile(h[zone], 2), np.percentile(h[zone], 98)
        if ventre >= 2.5 * seuil:
            break
    else:
        return None, "corps au ras du sol"
    if min(parts) < 0.15 or c[1] - c[0] < 0.15:
        return None, "pattes avant et arrière non séparées"
    if not 0.08 <= ventre <= 0.75 or dos - ventre < 0.1:
        return None, "ventre ou dos introuvable"
    # Dessous et dessus du corps le long de l'axe (entre les pattes, on voit le poitrail et le ventre).
    dessous, dessus = np.full(TRANCHES, np.nan), np.full(TRANCHES, np.nan)
    k = np.clip((u * TRANCHES).astype(int), 0, TRANCHES - 1)
    for i in range(TRANCHES):
        z = h[axe & (k == i)]
        if len(z) >= 12:
            dessus[i] = np.percentile(z, 97)
            # Une tranche où posent des pieds ne montre pas le dessous du corps (les pattes le cachent).
            if (bas & (k == i)).sum() < 0.02 * bas.sum():
                dessous[i] = np.percentile(z, 3)
    connus = ~np.isnan(dessous)
    vus = ~np.isnan(dessus)
    if vus.sum() < TRANCHES // 2:
        return None, "profil du corps incomplet"
    centres = (np.arange(TRANCHES) + 0.5) / TRANCHES
    tronc = connus & (centres > c[0]) & (centres < c[1])
    if not tronc.any():
        return None, "pas de ventre trouvé entre les pattes"
    dessus = np.interp(centres, centres[vus], dessus[vus])
    # Aux pattes, le dessous du corps est celui du tronc tout proche (pas celui du cou ou de la queue), et d'une patte
    # à l'autre il reste près de la hauteur du ventre (une patte lue comme un dessous de corps ne compte pas).
    for i in np.where(~connus)[0]:
        if centres[tronc].min() - 0.2 <= centres[i] <= centres[tronc].max() + 0.2:
            j = np.where(tronc)[0][np.abs(centres[tronc] - centres[i]).argmin()]
            dessous[i] = dessous[j]
    connus = ~np.isnan(dessous)
    dessous = np.interp(centres, centres[connus], dessous[connus])
    entre = (centres > c[0] - 0.08) & (centres < c[1] + 0.08)
    dessous[entre] = np.clip(dessous[entre], 0.7 * ventre, 1.6 * ventre)
    dessus = np.maximum(dessus, dessous + 0.05)
    return {"y0": float(y0), "y1": float(y1), "z0": float(mn[2]), "H": float(H), "cx": float(cx),
            "pieds": [float(c[0]), float(c[1])], "ventre": float(ventre), "dos": float(dos),
            "pieds_x": float(np.median(np.abs(P[bas, 0] - cx))),
            "dessous": dessous, "dessus": dessus, "centres": centres}, ""


def temps_de(act):
    """Les instants des clés d'une animation (les courbes d'une animation cuite ont toutes les mêmes)."""
    return sorted({round(k.co.x, 4) for fc in courbes(act) for k in fc.keyframe_points})


def jouer(act):
    pose_de_repos(arm)
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = act
    if getattr(act, "slots", None) and len(act.slots):
        arm.animation_data.action_slot = act.slots[0]


def aller(t):
    bpy.context.scene.frame_set(int(math.floor(t)), subframe=t - math.floor(t))


def courbe(act, chemin, i):
    for fc in courbes(act):
        if fc.data_path == chemin and fc.array_index == i:
            return fc
    if hasattr(act, "fcurve_ensure_for_datablock"):
        return act.fcurve_ensure_for_datablock(arm, chemin, index=i)
    return act.fcurves.new(chemin, index=i)


def ecrire_deplacements(act, os_nom, temps, monde, ajouter=False):
    """Écrit les déplacements d'un os racine (donnés dans le monde, par rapport à sa pose de repos) à chaque instant.
    `ajouter` : en plus de ce que l'os fait déjà."""
    vers_os = arm.data.bones[os_nom].matrix_local.to_3x3().inverted()
    locaux = [vers_os @ d for d in monde]
    for i in range(3):
        fc = courbe(act, f'pose.bones["{os_nom}"].location', i)
        base = [fc.evaluate(t) for t in temps] if ajouter else [0.0] * len(temps)
        while len(fc.keyframe_points):
            fc.keyframe_points.remove(fc.keyframe_points[-1], fast=True)
        fc.keyframe_points.add(len(temps))
        for k, t in enumerate(temps):
            p = fc.keyframe_points[k]
            p.co = (t, base[k] + locaux[k][i])
            p.interpolation = "LINEAR"
        fc.update()


def racines_des_os():
    racine = {}
    for b_ in arm.data.bones:
        r = b_
        while r.parent is not None:
            r = r.parent
        racine[b_.name] = r.name
    return racine


# Les pieds à part (racines qui déforment, hors du corps) : chacun est attaché à l'os du bout de patte le plus
# proche (un os du corps sans enfant qui déforme), et on relève de combien il s'en écarte dans l'animal d'origine.
racine_a = racines_des_os()
tailles = {}
for nom, r in racine_a.items():
    tailles[r] = tailles.get(r, 0) + 1
principale = max(tailles, key=tailles.get)
deforme = (lambda n: n in os_utiles) if os_utiles else (lambda n: arm.data.bones[n].use_deform)
bouts_de_patte = [b_ for b_ in arm.data.bones if racine_a[b_.name] == principale and deforme(b_.name)
                  and not any(deforme(e.name) for e in b_.children_recursive)]
attache = {}
for r in tailles:
    if r == principale or not any(deforme(n) for n, rr in racine_a.items() if rr == r) or not bouts_de_patte:
        continue
    tete = arm.data.bones[r].head_local
    d, nom = min(((b_.head_local - tete).length, b_.name) for b_ in bouts_de_patte)
    if d < 0.5 * haut:
        attache[r] = nom
print("pieds à part", attache)

rep_a, raison_a = reperes(nuage(corps_anim)) if corps_anim else (None, "pas de maillage d'origine")
ajuste = False
if rep_a is not None and option("--sans-ajustement", False) is not True:
    # Le modèle garde ses proportions : mis à la hauteur de l'animal, pieds au même niveau, puis lu.
    cx = (m_mn.x + m_mx.x) / 2
    for v in modele.data.vertices:
        p = v.co
        if avant < 0:
            y = (p.y - m_mn.y) * s + nez
        else:
            y = nez - (m_mx.y - p.y) * s
        v.co = Vector(((p.x - cx) * s, y, (p.z - m_mn.z) * s + pieds_z))
    modele.data.update()
    bpy.context.view_layer.update()
    rep_m, raison_m = reperes(nuage([modele]))
    if rep_m is None:  # pattes illisibles sur le modèle : l'ancienne façon, sur le modèle tel qu'il vient d'être posé
        rapport["ajustement"] = {"methode": "boite", "raison": "modèle : " + raison_m}
    else:
        ajuste = True
else:
    rapport["ajustement"] = {"methode": "boite", "raison": "squelette : " + (raison_a or "ajustement non demandé")}

if ajuste:
    def profil(rep, u, quoi):
        return float(np.interp(u, rep["centres"], rep[quoi]))

    ua = [0.0, rep_a["pieds"][0], rep_a["pieds"][1], 1.0]
    um = [0.0, rep_m["pieds"][0], rep_m["pieds"][1], 1.0]
    kx = max(0.5, min(2.0, rep_m["pieds_x"] / max(rep_a["pieds_x"], 1e-9)))

    def deplacer(p):
        """Un point du squelette de l'animal -> sa place dans le modèle (même place le long du corps entre les
        repères, même place entre le dessous et le dessus du corps ; sous le corps : à l'échelle des pattes)."""
        u = (p.y - rep_a["y0"]) / (rep_a["y1"] - rep_a["y0"])
        if 0 <= u <= 1:
            v = float(np.interp(u, ua, um))
        elif u < 0:  # devant le museau ou derrière l'arrière (os d'aide) : on prolonge la dernière pente
            v = u * um[1] / ua[1]
        else:
            v = 1 + (u - 1) * (1 - um[2]) / (1 - ua[2])
        h = (p.z - rep_a["z0"]) / rep_a["H"]
        ba, ha = profil(rep_a, min(max(u, 0), 1), "dessous"), profil(rep_a, min(max(u, 0), 1), "dessus")
        bm, hm = profil(rep_m, min(max(v, 0), 1), "dessous"), profil(rep_m, min(max(v, 0), 1), "dessus")
        # Un os de patte (sur le côté, plus bas que le ventre au-dessus de son pied) se place par rapport à son
        # pied, à l'échelle de sa patte : la patte garde sa forme. Sans cela, le jarret du cerf, derrière ses pieds
        # arrière, partait dans la croupe du modèle avec l'arrière du corps, et un genou suivait l'allongement du
        # ventre d'un modèle au corps long.
        i = 1 if abs(u - ua[1]) <= abs(u - ua[2]) else 2
        if abs(p.x - rep_a["cx"]) > 0.4 * rep_a["pieds_x"] and h < profil(rep_a, ua[i], "dessous"):
            k = k_pattes[i - 1]
            v = um[i] + (u - ua[i]) * k * (rep_a["y1"] - rep_a["y0"]) / (rep_m["y1"] - rep_m["y0"])
            h2 = h * k * rep_a["H"] / rep_m["H"]
        elif h >= ba:
            h2 = bm + (h - ba) / (ha - ba) * (hm - bm)
        else:
            h2 = h * bm / max(ba, 1e-6)
        return Vector((rep_m["cx"] + (p.x - rep_a["cx"]) * kx,
                       rep_m["y0"] + v * (rep_m["y1"] - rep_m["y0"]),
                       rep_m["z0"] + h2 * rep_m["H"]))

    def echelle_pattes(p):
        """De combien les déplacements d'un os sont réduits : la longueur des pattes du modèle sur celles de l'animal,
        à la place de l'os le long du corps."""
        u = min(max((p.y - rep_a["y0"]) / (rep_a["y1"] - rep_a["y0"]), 0), 1)
        v = float(np.interp(u, ua, um))
        return profil(rep_m, v, "dessous") * rep_m["H"] / max(profil(rep_a, u, "dessous") * rep_a["H"], 1e-6)

    k_pattes = [echelle_pattes(Vector((0, rep_a["y0"] + ua[i] * (rep_a["y1"] - rep_a["y0"]), 0))) for i in (1, 2)]
    k_corps = sum(k_pattes) / 2

    def suivi(r):
        """Où serait le pied `r` s'il était soudé à l'os de sa patte (dans la pose en cours)."""
        b_ = attache[r]
        return arm.pose.bones[b_].matrix @ arm.data.bones[b_].matrix_local.inverted() @ arm.data.bones[r].head_local
    # Avant de toucher aux os : de combien chaque pied à part s'écarte de sa patte, dans l'animal d'origine.
    arm.data.pose_position = "POSE"
    releve = {}
    for act in bpy.data.actions:
        jouer(act)
        temps = temps_de(act)
        lignes = []
        for t in temps:
            aller(t)
            lignes.append({r: arm.pose.bones[r].head.copy() - suivi(r) for r in attache})
        releve[act.name] = (temps, lignes)
    pose_de_repos(arm)
    arm.animation_data.action = None
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    # Les os vont à leur place dans le modèle. Chacun garde sa direction et son roulis : seules sa place et sa
    # longueur changent, donc les rotations des animations veulent dire la même chose qu'avant.
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    orientation_avant = {b.name: b.matrix.to_3x3().copy() for b in arm.data.edit_bones}
    k_os = {}
    plan = {}
    for b in arm.data.edit_bones:
        tete, bout = deplacer(b.head), deplacer(b.tail)
        d = b.tail - b.head
        plan[b.name] = (tete, d * max((bout - tete).length / max(d.length, 1e-9), 0.05), b.roll)
        h = (b.head.z - rep_a["z0"]) / rep_a["H"]
        u = min(max((b.head.y - rep_a["y0"]) / (rep_a["y1"] - rep_a["y0"]), 0), 1)
        sous_le_corps = h < profil(rep_a, u, "dessous")
        k_os[b.name] = echelle_pattes(b.head) if (sous_le_corps and b.parent is None) else None
    for b in arm.data.edit_bones:
        b.use_connect = False
    for b in arm.data.edit_bones:
        tete, d, roll = plan[b.name]
        b.head, b.tail = tete, tete + d
        b.roll = roll
    tourne = max((orientation_avant[b.name].inverted() @ b.matrix.to_3x3()).to_quaternion().angle
                 for b in arm.data.edit_bones)
    racine_de = {}
    for b in arm.data.edit_bones:
        r = b
        while r.parent is not None:
            r = r.parent
        racine_de[b.name] = r.name
    bpy.ops.object.mode_set(mode="OBJECT")
    # Les déplacements des animations à l'échelle des pattes : un os garde l'échelle de sa racine (pied, corps).
    for nom in list(k_os):
        k_os[nom] = k_os[racine_de[nom]] if k_os[racine_de[nom]] is not None else k_corps
    for act in bpy.data.actions:
        for fc in courbes(act):
            if fc.data_path.endswith(".location"):
                m = re.match(r'pose\.bones\["(.+)"\]\.location', fc.data_path)
                k_ = k_os.get(m.group(1), k_corps) if m else k_corps
                for k in fc.keyframe_points:
                    k.co.y *= k_
                    k.handle_left.y *= k_
                    k.handle_right.y *= k_
    # Les pieds à part suivent le bas de leur patte, comme dans l'animal d'origine (écart mis à l'échelle des pattes).
    arm.data.pose_position = "POSE"
    ecart_pieds = 0.0
    for act in bpy.data.actions:
        temps, lignes = releve[act.name]
        if len(temps) < 2 or not attache:
            continue
        jouer(act)
        places = []
        for t in temps:
            aller(t)
            places.append({r: suivi(r) for r in attache})
        for r in attache:
            repos_r = arm.data.bones[r].head_local
            ecart_pieds = max(ecart_pieds, max(l[r].length for l in lignes))
            ecrire_deplacements(act, r, temps,
                                [places[i][r] + lignes[i][r] * k_os[r] - repos_r for i in range(len(temps))])
    print("écart pied / patte dans l'animal d'origine (part de la hauteur)", round(ecart_pieds / haut, 3))
    pose_de_repos(arm)
    arm.animation_data.action = None
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    # L'animal d'origine suit son squelette (il sert de repli pour les poids).
    for o in corps_anim:
        Mi = o.matrix_world.inverted()
        for v in o.data.vertices:
            v.co = Mi @ deplacer(o.matrix_world @ v.co)
        o.data.update()
    bpy.context.view_layer.update()
    def lus(rep):
        return {"pieds": [round(x, 3) for x in rep["pieds"]], "ventre": round(rep["ventre"], 3), "dos": round(rep["dos"], 3)}
    # pattes : longueur des pattes du modèle sur celles de l'animal (avant, arrière) ; os_tournes : en degrés (0).
    rapport["ajustement"] = {"methode": "pattes", "pattes": [round(k, 3) for k in k_pattes], "largeur": round(kx, 3),
                             "pieds_a_part": dict(attache), "animal": lus(rep_a), "modele": lus(rep_m),
                             "os_tournes": round(math.degrees(tourne), 3)}
    rapport["queue"], rapport["etirement"] = "ajustée", 1.0
    bpy.ops.object.select_all(action="DESELECT")
    modele.select_set(True)
    bpy.context.view_layer.objects.active = modele
    print("ajustement", rapport["ajustement"])
else:
    m_mn, m_mx = boite_monde([modele])
    s = haut / max(m_mx.z - m_mn.z, 1e-9)
    if queue not in FRACTIONS:  # auto : la queue qui garde le mieux les proportions du modèle
        queue = min(FRACTIONS, key=lambda q: abs(math.log(max(echelle_longueur(q), 1e-9) / s)))
    rapport["queue"] = queue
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


# Une queue qui passe sous le sol n'est notée (« queue_sous_le_sol ») que si elle y passe nettement : au moins deux fois
# la tolérance du recalage. Au ras de la tolérance (2 % environ), la mesure image par image la voit à peine (P-131).
QUEUE_NETTE = 0.03


ANGLES_QUEUE = [math.radians(a) for a in range(3, 91, 3)]


def lever_queue(act, temps, os_q, de_queue, points_modele, sol, tolerance, H):
    """Tourne `os_q` (premier os de queue), à chaque clé où la queue passe sous le sol, du plus petit angle (autour de
    son axe X local, dans un sens puis dans l'autre) qui la remet au-dessus du sol à la tolérance près ; si aucun n'y
    suffit, l'angle qui l'en rapproche le plus. Rend ce qui reste de plus bas sous le sol (hauteur absolue)."""
    scene = bpy.context.scene
    reste = 0.0
    if os_q.rotation_mode != "QUATERNION":
        os_q.rotation_mode = "QUATERNION"

    def bas_queue():
        bpy.context.view_layer.update()
        return -float((points_modele()[:, 2] - sol)[de_queue].min())

    for t in temps:
        scene.frame_set(int(math.floor(t)), subframe=t - math.floor(t))
        manque = bas_queue()
        if manque <= tolerance * H:
            continue
        base = os_q.rotation_quaternion.copy()
        choix, meilleur = None, manque
        for a in ANGLES_QUEUE:
            for signe in (1.0, -1.0):
                os_q.rotation_quaternion = base @ Quaternion((1.0, 0.0, 0.0), signe * a)
                m = bas_queue()
                if m < meilleur - 1e-6:
                    choix, meilleur = os_q.rotation_quaternion.copy(), m
            if meilleur <= tolerance * H:
                break
        os_q.rotation_quaternion = choix if choix is not None else base
        os_q.keyframe_insert("rotation_quaternion", frame=t)
        reste = max(reste, meilleur)
    return reste


def recaler_au_sol(tolerance=0.015):
    """Chaque racine du squelette (corps, pieds à part) est remontée, clé par clé, de ce dont ses sommets passent
    sous le sol (au-delà de la tolérance : 1,5 % de la hauteur, pour que la mesure faite ensuite image par image,
    entre les clés aussi, reste à 2 % environ) ; une animation qui ne touche jamais le sol est redescendue d'un bloc
    (sauf les sauts). Le sol est le bas du modèle au repos : c'est là que le jeu le pose (boîte des maillages au
    repos), même quand la pose de repos du squelette est au-dessus du zéro du fichier (raton). Une queue qui
    plonge toute seule ne soulève pas l'animal.
    Rend ({animation: {racine: correction la plus forte}}, {animation: queue sous le sol}), en part de la hauteur."""
    graphe_objet = modele
    racine = {}
    for b in arm.data.bones:
        r = b
        while r.parent is not None:
            r = r.parent
        racine[b.name] = r.name
    noms = sorted(set(racine.values()))
    compte = {}
    for r in racine.values():
        compte[r] = compte.get(r, 0) + 1
    principale_sol = max(compte, key=compte.get)
    attache_sol = set(attache)
    de_sommet = np.zeros(len(modele.data.vertices), np.int32)
    de_queue = np.zeros(len(modele.data.vertices), bool)
    for v in modele.data.vertices:
        if v.groups:
            g = max(v.groups, key=lambda g: g.weight)
            nom_os = modele.vertex_groups[g.group].name
            de_sommet[v.index] = noms.index(racine.get(nom_os, noms[0]))
            de_queue[v.index] = nom_os in noms_queue
    indices = {r: np.where(de_sommet == i)[0] for i, r in enumerate(noms)}
    indices = {r: idx for r, idx in indices.items() if len(idx)}
    os_queue = [arm.pose.bones[n] for n in noms_queue if n in arm.pose.bones] if de_queue.any() else []

    def points_modele():
        e = graphe_objet.evaluated_get(bpy.context.evaluated_depsgraph_get())
        me = e.to_mesh()
        co = np.empty(len(me.vertices) * 3, np.float64)
        me.vertices.foreach_get("co", co)
        M = np.array(e.matrix_world)
        e.to_mesh_clear()
        return co.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    repos = points_modele()
    if len(repos) != len(de_sommet):
        return {"non_fait": "le maillage évalué n'a pas les sommets du maillage"}
    H = float(repos[:, 2].max() - repos[:, 2].min()) or 1.0
    sol = float(repos[:, 2].min())
    arm.data.pose_position = "POSE"
    bilan, bilan_queue = {}, {}
    scene = bpy.context.scene
    for act in bpy.data.actions:
        pose_de_repos(arm)
        arm.animation_data.action = act
        if getattr(act, "slots", None) and len(act.slots):
            arm.animation_data.action_slot = act.slots[0]
        temps = temps_de(act)
        if len(temps) < 2:
            continue
        bas = {r: [] for r in indices}
        tout, vraie = [], []
        for t in temps:
            scene.frame_set(int(math.floor(t)), subframe=t - math.floor(t))
            z = points_modele()[:, 2] - sol
            if os_queue:
                # La vraie pose dit jusqu'où va la queue. Pour le corps, chaque sommet compte à sa place la plus
                # haute entre la vraie pose et la pose où la queue est au repos : une queue qui plonge toute seule
                # ne soulève pas l'animal, une croupe qui s'enfonce avec le corps, si.
                vraie.append(float(z[de_queue].min()))
                for pb in os_queue:
                    pb.location, pb.scale = (0, 0, 0), (1, 1, 1)
                    pb.rotation_quaternion, pb.rotation_euler = (1, 0, 0, 0), (0, 0, 0)
                bpy.context.view_layer.update()
                z = np.maximum(z, points_modele()[:, 2] - sol)
            tout.append(float(z.min()))
            for r, idx in indices.items():
                bas[r].append(float(z[idx].min()))
        # Une animation qui ne touche jamais le sol est redescendue ; un saut garde sa hauteur.
        descente = min(tout) if (min(tout) > 0.01 * H and "jump" not in act.name.lower()) else 0.0
        fait = {}
        corps = [0.0] * len(temps)
        # Le corps d'abord. Un pied à part attaché à une patte reçoit la correction du corps, puis ce qui lui manque
        # encore. Une racine qui ne porte le poids le plus fort d'aucun sommet (pied à part sur un modèle trapu,
        # deuxième racine du raton) suit simplement le corps : les sommets qu'elle pèse un peu ne restent pas en arrière.
        for r in sorted(noms, key=lambda r: r != principale_sol):
            if r == principale_sol or (r in indices and r not in attache_sol):
                corr = [-descente + max(0.0, -(z - descente) - tolerance * H) for z in bas.get(r) or [descente] * len(temps)]
            elif r in indices:
                corr = [c_ + max(0.0, -(z + c_) - tolerance * H) for z, c_ in zip(bas[r], corps)]
            else:
                corr = list(corps)
            if r == principale_sol:
                corps = corr
            if max(abs(x) for x in corr) < 1e-4 * H:
                continue
            ecrire_deplacements(act, r, temps, [Vector((0.0, 0.0, x)) for x in corr], ajouter=True)
            fait[r] = round(max(corr, key=abs) / H, 3)
        if fait:
            bilan[act.name] = fait
        sous = max([0.0] + [-(z + c_) for z, c_ in zip(vraie, corps)])
        if os_queue and sous > tolerance * H:
            # La queue relevée (P-125, vu le 02/12 sur le pangolin : sa queue, plus basse que les os de queue du
            # renard, passait 38 % de sa hauteur sous le sol au galop). Clé par clé, le premier os de queue est
            # tourné du plus petit angle qui ramène le bas de la queue au sol (le corps n'est pas soulevé).
            sous = max(0.0, lever_queue(act, temps, os_queue[0], de_queue, points_modele, sol, tolerance, H))
        if sous > QUEUE_NETTE * H:  # au ras de la tolérance, ce n'est pas à signaler (P-131)
            bilan_queue[act.name] = round(sous / H, 3)
    pose_de_repos(arm)
    arm.animation_data.action = None
    bpy.context.view_layer.update()
    return bilan, bilan_queue


if option("--sans-recalage", False) is not True:
    recale = recaler_au_sol()
    if isinstance(recale, tuple):
        rapport["sol"], rapport["queue_sous_le_sol"] = recale
    else:
        rapport["sol"] = recale
    print("recalage au sol", rapport["sol"], "queue sous le sol", rapport.get("queue_sous_le_sol"))
if ajuste or rapport.get("sol"):  # squelette ajusté ou recalé : le fichier écrit est comparé à ce squelette-là
    places_avant = {court: v for court, v in places_des_os(arm).items()}
    origine_de = {court: court for court in gardees}
    pose_de_repos(arm)
    arm.animation_data.action = None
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
