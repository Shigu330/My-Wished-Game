"""Petits modèles d'essai pour les tests de la chaîne 3D (SUIVI P-121), fabriqués par Blender lui-même : aucun
fichier binaire dans le dépôt. Se lance comme les scripts de l'Atelier :
    blender -b --factory-startup --python-exit-code 1 -P blender_essais.py -- <commande> ...
ou avec le module « bpy » de Python :
    python blender_essais.py -- <commande> ...

Commandes :
  animal sortie.glb [--lacet 0] [--maillages 1] [--finesse 1] [--finesse-corps 1] [--pattes 0.40] [--queue-au-sol]
                    [--trapu] [--tete-tournee 0]
                    [--yeux sombres|masque|clairs|aucun] [--eclairage dessus|cote]
                    [--parties] [--normales]
      Un quadrupède de boules et de cylindres, texturé (pelage brun, yeux, truffe, sabots). Son avant regarde −Y de
      Blender (+Z glTF, comme dans le jeu) puis il est tourné de −lacet : donner ce « lacet » à un script le remet de
      face. Ses oreilles sont son point le plus haut (repère de la tête pour les mesures).
        --maillages n : n objets au lieu d'un seul (sorties hybrides, modèles par parties)
        --finesse n   : n fois plus de facettes partout ; --finesse-corps n : sur le corps seulement
        --yeux masque : bandeau sombre sur les yeux (blaireau) ; clairs : yeux clairs, bouche sombre
        --eclairage   : éclairage « cuit » dans la texture (dessus : ventre sombre ; cote : un flanc sombre)
        --parties     : un matériau par partie (corps, yeux, sabots), comme après la découpe
        --pattes h    : hauteur des pattes (0,40 par défaut ; 0,12 : un animal bas sur pattes, comme le blaireau)
        --trapu       : corps presque aussi large que long (vu de dessus, pas d'axe long à suivre)
        --tete-tournee d : la tête (et ses oreilles) tourne de d degrés sur le cou, vers la gauche si d > 0
        --queue-au-sol : la queue descend jusqu'au sol, dans l'axe du corps (elle ne doit pas être prise pour des pieds)
        --normales    : le matériau porte aussi une carte de normales (pour vérifier qu'elle n'est pas repeinte)
        --tordu       : grosse queue levée de côté (un vrai modèle n'est pas symétrique)
        --motif       : pelage à bandes sombres sur les flancs et tache claire sur la croupe (visible de dos seulement)
        --dos-delave l,t : tout ce qui tourne le dos à une caméra placée au lacet l et au tangage t (degrés) est
                        délavé et rosé, comme le dos inventé par un moteur 3D à partir d'une seule image
        --dos-couleur r,v,b : avec --dos-delave, la couleur vers laquelle le dos est tiré (au lieu du rose pâle)
        --pale        : toute la texture est plus claire et plus terne que le vrai pelage (comme les textures SPAR3D
                        de la série du 02/12, pâles partout, côté vu compris)
        --faces-retournees : les triangles sont tournés vers l'intérieur (maillage à l'envers)
  squelette sortie.glb [--tete -y|+y] [--doubles] [--pieds] [--pattes] [--jarret] [--repos 0.30]
      Un squelette de quadrupède bâti comme ceux de Quaternius : armature à l'échelle 100 et tournée, maillage
      d'origine attaché, deux animations dont une avec des translations.
        --doubles : chaque animation existe deux fois (« Idle » et « AnimalArmature|Idle »), comme dans le jeu
        --pieds   : comme le renard et le loup de Quaternius, les pieds sont des os à part (sans parent), animés par
                    des déplacements : « Walk » lève le pied avant gauche de 0,30. Deux animations de plus :
                    « Attack » (une seule patte a des clés) et « Couche » (corps et pied droit déplacés tout du long)
        --pattes  : le maillage d'origine a quatre pattes (sans cela, c'est une boule : ni pieds ni ventre à lire,
                    et le script du squelette garde l'ancienne façon de poser le modèle). Avec --pieds, deux
                    animations de plus : « Accroupi » (le corps descend de 0,40, pieds en place), « Plane » (tout
                    l'animal reste 0,30 au-dessus du sol), « Jump » (comme « Plane », sous un nom de saut) et
                    « Queue » (seule la queue descend, de 2,5 : très loin sous le sol ; --queue-dz 0.025 pour
                    choisir de combien)
        --jarret  : le bas des pattes arrière part de 0,30 derrière le pied (jarret du cerf, derrière ses sabots)
        --repos d : la pose de repos est d au-dessus du zéro du fichier (comme le raton de Quaternius) ; « Idle » y
                    reste, « Couche » descend dessous
  photo fichier.glb sortie.png [--lacet 35] [--tangage 12] [--taille 512] [--transparent]
      Image du modèle vu par une caméra qui tourne autour de lui (lacet 0 : face à la tête de l'animal d'essai),
      sans éclairage : les couleurs de la texture, sur fond blanc (ou transparent). Sert d'image de référence.
  comparer a.glb b.glb rapport.json [--lacet 35] [--tangage 12]
      Écart moyen de couleur entre les textures de deux modèles de même dépliage, par côté : « avant » (tourné vers
      la caméra), « dos » (qui lui tourne le dos), « croupe » (la tache claire de --motif).
  mesurer fichier.glb rapport.json
      Mesures d'un GLB : objets, matériaux, os (au repos), place de chaque os au milieu de chaque animation
      (« poses » : un os sans clé y vaut sa pose de repos, comme dans le jeu), sommets sans poids, sommets qui ne
      suivent pas le squelette quand on le déplace, textures (luminance des pixels utilisés), point le plus haut."""
import json
import math
import sys

import bpy  # en premier : avec le module « bpy » de Python, bmesh et mathutils n'existent qu'après lui
import bmesh
import numpy as np
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
COMMANDE = argv[0]


def option(nom, defaut=None):
    if nom not in argv:
        return defaut
    if defaut is None or isinstance(defaut, bool):
        return True
    return type(defaut)(argv[argv.index(nom) + 1])


# ---------------------------------------------------------------- peinture d'une texture, triangle par triangle
def remplir_triangles(taille, uvs, valeurs):
    """Image (taille, taille, n) où chaque triangle UV reçoit sa valeur ; rend (image, masque des pixels couverts)."""
    n = len(valeurs[0])
    img = np.zeros((taille, taille, n), np.float32)
    masque = np.zeros((taille, taille), bool)
    for tri, val in zip(uvs, valeurs):
        p = np.array(tri, np.float64) * taille
        x0, y0 = np.floor(p.min(0)).astype(int) - 1
        x1, y1 = np.ceil(p.max(0)).astype(int) + 1
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, taille - 1), min(y1, taille - 1)
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        (ax, ay), (bx, by), (cx, cy) = p
        d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(d) < 1e-12:
            continue
        u = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / d
        v = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / d
        dedans = (u >= -0.02) & (v >= -0.02) & (u + v <= 1.02)
        img[y0:y1 + 1, x0:x1 + 1][dedans] = val
        masque[y0:y1 + 1, x0:x1 + 1] |= dedans
    return img, masque


def etaler(img, masque, passes=3):
    """Marge autour des îlots UV (comme les textures cuites) : les pixels vides voisins prennent la couleur d'à côté."""
    for _ in range(passes):
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            src = np.roll(masque, (dy, dx), (0, 1))
            cible = src & ~masque
            img[cible] = np.roll(img, (dy, dx), (0, 1))[cible]
            masque = masque | cible
    return img, masque


def triangles_uv(objets):
    """[(objet, [3 uv], centre monde, normale monde, indice de matériau)] pour chaque triangle."""
    res = []
    for o in objets:
        if not o.data.uv_layers:
            continue
        m = o.data
        m.calc_loop_triangles()
        uv = m.uv_layers.active.data
        rot = o.matrix_world.to_3x3()
        for t in m.loop_triangles:
            res.append((o, [tuple(uv[i].uv) for i in t.loops], o.matrix_world @ t.center, (rot @ t.normal).normalized(),
                        t.material_index))
    return res


def image_du_materiau(mat, entree="Base Color"):
    """Image branchée (directement ou par un nœud de normales) sur une entrée du Principled BSDF."""
    if mat is None or not mat.node_tree:
        return None
    bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None or not bsdf.inputs[entree].links:
        return None
    n = bsdf.inputs[entree].links[0].from_node
    if n.type == "NORMAL_MAP" and n.inputs["Color"].links:
        n = n.inputs["Color"].links[0].from_node
    return n.image if n.type == "TEX_IMAGE" else None


def nouveau_materiau(nom, image=None, couleur=None, normales=None):
    m = bpy.data.materials.new(nom)
    try:
        m.use_nodes = True
    except Exception:
        pass
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.9
    if image is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = image
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if couleur is not None:
        bsdf.inputs["Base Color"].default_value = (*couleur, 1.0)
    if normales is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = normales
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tex.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return m


# ---------------------------------------------------------------- l'animal d'essai
PELAGE, SOMBRE, CLAIR, SABOT = (0.62, 0.40, 0.22), (0.03, 0.03, 0.03), (0.85, 0.80, 0.70), (0.08, 0.07, 0.06)
YEUX = (Vector((0.093, -0.698, 0.745)), Vector((-0.093, -0.698, 0.745)))  # sur la surface de la tête
RAYON_OEIL = 0.036


BANDE, DELAVE = (0.25, 0.15, 0.08), (0.93, 0.80, 0.84)


def sur_la_croupe(c):
    """La tache claire de --motif : à l'arrière du corps, tournée vers l'arrière."""
    return c.y > 0.40 and 0.36 < c.z < 0.62 and abs(c.x) < 0.14


def camera_vers(lacet, tangage):
    """Repère d'une caméra qui tourne autour du modèle (comme externes/dos/peindre_dos.py) : droite, haut, vers elle."""
    cl, sl, ct, st = math.cos(lacet), math.sin(lacet), math.cos(tangage), math.sin(tangage)
    return np.array([[cl, sl, 0.0], [-sl * st, cl * st, ct], [sl * ct, -cl * ct, st]])


def couleur_face(c, n, yeux, eclairage, motif=False):
    """Couleur d'un triangle d'après sa place sur l'animal (repère : avant = −Y, pieds à z = 0)."""
    tete = c.y < -0.44 and c.z > 0.44
    coul = PELAGE
    if motif and not tete and c.z > 0.30:
        if sur_la_croupe(c):
            coul = CLAIR
        elif math.sin(c.y * 22.0) > 0.35:
            coul = BANDE
    if c.z < 0.07:
        coul = SABOT
    elif tete and c.y < -0.785:  # truffe, au bout du museau
        coul = SOMBRE
    elif tete and yeux == "masque" and 0.66 < c.z < 0.80 and c.y < -0.62:
        coul = SOMBRE  # bandeau du blaireau : les yeux sont dedans, on ne les distingue pas
    elif tete and yeux in ("sombres", "clairs") and min((c - y).length for y in YEUX) < RAYON_OEIL:
        coul = SOMBRE if yeux == "sombres" else CLAIR
    elif tete and yeux == "clairs" and abs(c.x) < 0.05 and -0.785 <= c.y < -0.74 and c.z < 0.60:
        coul = SOMBRE  # bouche, au milieu sous la truffe : sombre, mais ce n'est pas un œil
    if eclairage:  # éclairage « cuit » : du dessus (ventre sombre) ou de côté (un flanc sombre)
        ombre = 0.7 + 0.3 * (n.x if eclairage == "cote" else n.z)
        coul = tuple(x * ombre for x in coul)
    return coul


def animal(sortie):
    lacet, n_maillages, finesse = option("--lacet", 0.0), option("--maillages", 1), option("--finesse", 1)
    finesse_corps = option("--finesse-corps", 0) or finesse
    yeux, eclairage = option("--yeux", "sombres"), option("--eclairage", "")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = bmesh.new()
    comp = bm.faces.layers.int.new("composant")
    numero = [0]

    def marquer():
        numero[0] += 1
        for f in bm.faces:
            if f[comp] == 0:
                f[comp] = numero[0]

    def boule(centre, rayons, u=24, v=16, f=None):
        bmesh.ops.create_uvsphere(bm, u_segments=u * (f or finesse), v_segments=v * (f or finesse), radius=1.0,
                                  matrix=Matrix.Translation(centre) @ Matrix.Diagonal((*rayons, 1.0)))
        marquer()

    def cylindre(a, b, r1, r2, segments=12):
        a, b = Vector(a), Vector(b)
        axe = b - a
        rot = Vector((0, 0, 1)).rotation_difference(axe.normalized()).to_matrix().to_4x4()
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=True, segments=segments * finesse, radius1=r1, radius2=r2,
                              depth=axe.length, matrix=Matrix.Translation((a + b) / 2) @ rot)
        marquer()

    # --pattes h : hauteur des pattes (0,40 par défaut). Plus courtes, tout le corps descend d'autant (blaireau).
    bas = option("--pattes", 0.40) - 0.40
    trapu = option("--trapu", False)  # corps presque aussi large que long : pas d'axe long à lire vu de dessus
    boule((0, 0, 0.47 + bas), (0.46 if trapu else 0.24, 0.50, 0.23), f=finesse_corps)      # 1 corps
    tordu = option("--tordu", False)  # grosse queue levée de côté : le modèle n'est plus symétrique
    boule((0, -0.62, 0.64 + bas), (0.16, 0.19, 0.15), 32, 22)           # 2 tête (museau vers −Y)
    if tordu:
        cylindre((0, 0.44, 0.50 + bas), (-0.45, 0.80, 0.75 + bas), 0.10, 0.06)  # 3 grosse queue levée de côté
    elif option("--queue-au-sol", False):
        cylindre((0, 0.46, 0.50 + bas), (0, 0.95, 0.03), 0.05, 0.03)    # 3 queue qui traîne au sol, dans l'axe
    else:
        cylindre((0, 0.46, 0.50 + bas), (0, 0.86, 0.44 + bas), 0.05, 0.02)  # 3 queue
    ecart_pattes = 0.32 if trapu else 0.14
    for x, y in ((ecart_pattes, -0.30), (-ecart_pattes, -0.30), (ecart_pattes, 0.30), (-ecart_pattes, 0.30)):
        cylindre((x, y, 0.0), (x, y, 0.40 + bas), 0.055, 0.065)         # 4 à 7 pattes
    for x in (0.09, -0.09):
        dx = 0.0
        cylindre((x + dx, -0.56, 0.75 + bas), (x * 1.2 + dx, -0.55, 0.90 + bas), 0.04, 0.0, 8)  # 8 et 9 oreilles (le plus haut)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new("animal")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("animal", mesh)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")

    taille = 512
    tris = triangles_uv([obj])
    couleurs = [couleur_face(c, n, yeux, eclairage, option("--motif", False)) for _, _, c, n, _ in tris]
    delave = option("--dos-delave", "")
    if delave:  # le côté que la caméra ne voit pas : couleurs tirées vers un rose pâle (ou vers --dos-couleur)
        l, t = (math.radians(float(x)) for x in delave.split(","))
        vers = Vector(camera_vers(l, t)[2])
        vers_quoi = tuple(float(x) for x in option("--dos-couleur", "").split(",")) if option("--dos-couleur", "") else DELAVE
        couleurs = [tuple(0.25 * x + 0.75 * d for x, d in zip(coul, vers_quoi)) if n.dot(vers) < 0.05 else coul
                    for coul, (_, _, _, n, _) in zip(couleurs, tris)]
    if option("--pale", False):  # tout le modèle : plus clair, les tons sombres remontés (même loi pour tous les points)
        couleurs = [tuple(min(1.0, 0.8 * x + 0.22) for x in coul) for coul in couleurs]
    img, masque = remplir_triangles(taille, [t[1] for t in tris], couleurs)
    img, _ = etaler(img, masque)
    image = bpy.data.images.new("couleur", taille, taille, alpha=False)
    image.pixels.foreach_set(np.concatenate([img, np.ones((taille, taille, 1), np.float32)], axis=2).ravel())
    image.pack()
    normales = None
    if option("--normales", False):  # carte de normales à relief marqué (bandes), pour voir si on la repeint
        normales = bpy.data.images.new("relief_origine", 64, 64, alpha=False)
        normales.colorspace_settings.name = "Non-Color"
        px = np.zeros((64, 64, 4), np.float32)
        px[..., :] = (0.5, 0.5, 1.0, 1.0)
        px[::8, :, 0] = 0.9
        normales.pixels.foreach_set(px.ravel())
        normales.pack()
    mesh.materials.append(nouveau_materiau("pelage", image, normales=normales))

    tournee = option("--tete-tournee", 0.0)
    if tournee:  # la tête et les oreilles tournent sur le cou (texture comprise), le corps ne bouge pas
        pivot = Vector((0.0, -0.45, 0.64 + bas))
        rot = Matrix.Rotation(math.radians(tournee), 3, "Z")
        attr = mesh.attributes["composant"].data
        for p in mesh.polygons:
            if attr[p.index].value in (2, 8, 9):
                for i in p.vertices:
                    mesh.vertices[i].co = pivot + rot @ (mesh.vertices[i].co - pivot)
        mesh.update()
    if option("--parties", False):  # comme après parties_blender.py : yeux et sabots ont leur matériau uni
        mesh.materials.append(nouveau_materiau("yeux", couleur=SOMBRE))
        mesh.materials.append(nouveau_materiau("sabots", couleur=SABOT))
        for p in mesh.polygons:
            c = p.center
            if c.z < 0.07:
                p.material_index = 2
            elif min((c - y).length for y in YEUX) < RAYON_OEIL:
                p.material_index = 1
    if n_maillages > 1:  # corps + pattes | tête + oreilles | queue ...
        groupes = {2: (2, 8, 9), 3: (3,), 4: (4, 5), 5: (6, 7)}
        for k in range(2, n_maillages + 1):
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_mode(type="FACE")
            bpy.ops.mesh.select_all(action="DESELECT")
            bpy.ops.object.mode_set(mode="OBJECT")
            attr = mesh.attributes["composant"].data
            for p in mesh.polygons:
                p.select = attr[p.index].value in groupes.get(k, ())
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.separate(type="SELECTED")
            bpy.ops.object.mode_set(mode="OBJECT")
            for o in bpy.context.selected_objects:
                if o != obj:
                    o.name = f"morceau_{k}"
                    o.select_set(False)
    for o in bpy.data.objects:
        o.matrix_world = Matrix.Rotation(math.radians(-lacet), 4, "Z") @ o.matrix_world
    if option("--faces-retournees", False):
        for o in bpy.data.objects:
            if o.type == "MESH":
                o.data.flip_normals()
    bpy.ops.export_scene.gltf(filepath=sortie, export_format="GLB", export_yup=True)
    print("ANIMAL OK", sortie)


# ---------------------------------------------------------------- le squelette d'essai
def squelette(sortie):
    sens = -1.0 if option("--tete", "-y") == "-y" else 1.0  # de quel côté est la tête du squelette
    bpy.ops.wm.read_factory_settings(use_empty=True)
    OS = [  # nom, parent, tête, bout (repère monde, tête de l'animal vers −Y)
        ("Body", None, (0, 0.55, 1.00), (0, 0.10, 1.02)),
        ("Back", "Body", (0, 0.10, 1.02), (0, -0.45, 1.05)),
        ("Neck", "Back", (0, -0.45, 1.05), (0, -0.80, 1.28)),
        ("Head", "Neck", (0, -0.80, 1.28), (0, -1.10, 1.32)),
        ("Tail1", "Body", (0, 0.60, 1.05), (0, 0.90, 1.00)),
        ("Tail2", "Tail1", (0, 0.90, 1.00), (0, 1.20, 0.95)),
        ("Tail3", "Tail2", (0, 1.20, 0.95), (0, 1.50, 0.90)),
    ]
    for cote, x in ((".L", 0.2), (".R", -0.2)):
        OS += [("FrontUpperLeg" + cote, "Back", (x, -0.45, 0.95), (x, -0.45, 0.48)),
               ("FrontLowerLeg" + cote, "FrontUpperLeg" + cote, (x, -0.45, 0.48), (x, -0.45, 0.0)),
               ("BackUpperLeg" + cote, "Body", (x, 0.45, 0.95), (x, 0.45, 0.48)),
               ("BackLowerLeg" + cote, "BackUpperLeg" + cote,
                (x, 0.75 if option("--jarret", False) else 0.45, 0.48), (x, 0.45, 0.0))]
        if option("--pieds", False):  # os à part, comme les « IKFrontLeg » de Quaternius
            OS += [("FrontFoot" + cote, None, (x, -0.45, 0.10), (x, -0.60, 0.02))]

    repos = option("--repos", 0.0)  # pose de repos au-dessus du zéro du fichier

    def monde(p):
        return Vector((p[0], p[1] * -sens, p[2] + repos))
    arm_d = bpy.data.armatures.new("AnimalArmature")
    arm = bpy.data.objects.new("AnimalArmature", arm_d)
    bpy.context.scene.collection.objects.link(arm)
    # Comme chez Quaternius : l'armature est à l'échelle 100 et tournée ; ses os sont écrits en centièmes.
    arm.matrix_world = Matrix.Rotation(math.radians(90), 4, "X") @ Matrix.Diagonal((100, 100, 100, 1))
    bpy.context.view_layer.update()
    inv = arm.matrix_world.inverted()
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for nom, parent, tete, bout in OS:
        b = arm_d.edit_bones.new(nom)
        b.head, b.tail = inv @ monde(tete), inv @ monde(bout)
        if parent:
            b.parent = arm_d.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")

    # Maillage d'origine de l'animal : une boîte arrondie du museau à la racine de la queue, poids = os le plus proche.
    bm = bmesh.new()
    if option("--pattes", False):  # un corps porté par quatre pattes hautes, une tête, une queue
        bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=12, radius=1.0,
                                  matrix=Matrix.Translation(monde((0, 0.0, 1.00))) @ Matrix.Diagonal((0.28, 0.70, 0.22, 1.0)))
        bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=1.0,
                                  matrix=Matrix.Translation(monde((0, -0.85, 1.25))) @ Matrix.Diagonal((0.16, 0.28, 0.15, 1.0)))
        bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=6, radius=1.0,
                                  matrix=Matrix.Translation(monde((0, 1.05, 0.98))) @ Matrix.Diagonal((0.05, 0.48, 0.05, 1.0)))
        for x in (0.2, -0.2):
            for y in (-0.45, 0.45):
                bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=True, segments=10, radius1=0.07, radius2=0.08,
                                      depth=0.95, matrix=Matrix.Translation(monde((x, y, 0.475))))
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
    else:
        bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=12, radius=1.0,
                                  matrix=Matrix.Translation(monde((0, -0.25, 0.70))) @ Matrix.Diagonal((0.30, 0.90, 0.70, 1.0)))
    mesh = bpy.data.meshes.new("Animal")
    bm.to_mesh(mesh)
    bm.free()
    corps = bpy.data.objects.new("Animal", mesh)
    bpy.context.scene.collection.objects.link(corps)
    mesh.materials.append(nouveau_materiau("Main", couleur=(0.6, 0.5, 0.4)))
    segments = [(nom, monde(t), monde(b)) for nom, _, t, b in OS]
    for nom, _, _ in segments:
        corps.vertex_groups.new(name=nom)
    for v in mesh.vertices:
        def distance(seg):
            a, b = seg[1], seg[2]
            t = max(0.0, min(1.0, (v.co - a).dot(b - a) / max((b - a).length_squared, 1e-9)))
            return (v.co - (a + (b - a) * t)).length
        corps.vertex_groups[min(segments, key=distance)[0]].add([v.index], 1.0, "REPLACE")
    corps.parent = arm
    corps.matrix_parent_inverse = arm.matrix_world.inverted()
    corps.modifiers.new("Armature", "ARMATURE").object = arm

    # Deux animations ; « Walk » déplace aussi le corps (translation, en unités locales des os).
    arm.animation_data_create()
    for nom, avec_translation in (("Idle", False), ("Walk", True)):
        action = bpy.data.actions.new(nom)
        arm.animation_data.action = action
        for image_, angle, dz in ((1, 0.0, 0.0), (10, 0.35, 0.0006), (20, 0.0, 0.0)):
            pb = arm.pose.bones["FrontUpperLeg.L"]
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = Matrix.Rotation(angle, 3, "X").to_quaternion()
            pb.keyframe_insert("rotation_quaternion", frame=image_)
            if avec_translation:
                corps_os = arm.pose.bones["Body"]
                corps_os.location = (0.0, dz, 0.0)
                corps_os.keyframe_insert("location", frame=image_)
            if avec_translation and option("--pieds", False):
                pied = arm.pose.bones["FrontFoot.L"]  # 0,30 dans le monde = 0,003 dans l'armature à l'échelle 100
                pied.location = (0.0, 0.0, 0.0) if image_ != 10 else tuple(
                    pied.bone.matrix_local.to_3x3().inverted() @ Vector((0.0, 0.003, 0.0)))
                pied.keyframe_insert("location", frame=image_)
        piste = arm.animation_data.nla_tracks.new()
        piste.name = nom
        piste.strips.new(nom, 1, action)
        arm.animation_data.action = None
        for pb in arm.pose.bones:
            pb.location = (0, 0, 0)
            pb.rotation_quaternion = (1, 0, 0, 0)
    if option("--pieds", False):
        # « Attack » : une seule patte a des clés. « Couche » : le corps et le pied droit sont déplacés tout du long.
        for nom in ("Attack", "Couche"):
            action = bpy.data.actions.new(nom)
            arm.animation_data.action = action
            for image_ in (1, 10, 20):
                if nom == "Attack":
                    pb = arm.pose.bones["FrontUpperLeg.R"]
                    pb.rotation_mode = "QUATERNION"
                    pb.rotation_quaternion = Matrix.Rotation(0.4 if image_ == 10 else 0.0, 3, "X").to_quaternion()
                    pb.keyframe_insert("rotation_quaternion", frame=image_)
                else:
                    for os_nom in ("Body", "FrontFoot.R"):
                        pb = arm.pose.bones[os_nom]
                        pb.location = tuple(pb.bone.matrix_local.to_3x3().inverted() @ Vector((0.0, -0.004, 0.0)))
                        pb.keyframe_insert("location", frame=image_)
            piste = arm.animation_data.nla_tracks.new()
            piste.name = nom
            piste.strips.new(nom, 1, action)
            arm.animation_data.action = None
            for pb in arm.pose.bones:
                pb.location = (0, 0, 0)
                pb.rotation_quaternion = (1, 0, 0, 0)
    if option("--pieds", False) and option("--pattes", False):
        # « Accroupi » : le corps descend de 0,40 au milieu, les pieds ne bougent pas (l'animal haut sur pattes ne
        # touche pas le sol). « Plane » : tout l'animal est 0,30 au-dessus du sol du début à la fin. « Jump » : le
        # même mouvement sous un nom de saut.
        # « Queue » : seule la queue descend (de 2,5 au milieu) ; le corps et les pattes ne bougent pas.
        for nom in ("Accroupi", "Plane", "Jump", "Queue"):
            action = bpy.data.actions.new(nom)
            arm.animation_data.action = action
            for image_ in (1, 10, 20):
                for os_nom in {"Accroupi": ("Body",), "Queue": ("Tail1",)}.get(nom, ("Body", "FrontFoot.L", "FrontFoot.R")):
                    dz = {"Accroupi": 0.004, "Queue": float(option("--queue-dz", 0.025))}[nom] * (image_ == 10) \
                        if nom in ("Accroupi", "Queue") else -0.003
                    pb = arm.pose.bones[os_nom]
                    pb.location = tuple(pb.bone.matrix_local.to_3x3().inverted() @ Vector((0.0, -dz, 0.0)))
                    pb.keyframe_insert("location", frame=image_)
            piste = arm.animation_data.nla_tracks.new()
            piste.name = nom
            piste.strips.new(nom, 1, action)
            arm.animation_data.action = None
            for pb in arm.pose.bones:
                pb.location = (0, 0, 0)
                pb.rotation_quaternion = (1, 0, 0, 0)
    if option("--doubles", False):  # comme fox.glb et wolf.glb du jeu : chaque animation en double, avec un préfixe
        for action in list(bpy.data.actions):
            copie = action.copy()
            copie.name = "AnimalArmature|" + action.name
            piste = arm.animation_data.nla_tracks.new()
            piste.name = copie.name
            piste.strips.new(copie.name, 1, copie)
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_quaternion = (1, 0, 0, 0)
    bpy.ops.export_scene.gltf(filepath=sortie, export_format="GLB", export_animations=True,
                              export_animation_mode="ACTIONS", export_skins=True, export_yup=True)
    print("SQUELETTE OK", sortie)


# ---------------------------------------------------------------- mesures d'un GLB
def mesurer(fichier, rapport):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=fichier)
    armatures = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    for a in armatures:
        a.data.pose_position = "REST"
    bpy.context.view_layer.update()
    maillages = [o for o in bpy.data.objects if o.type == "MESH" and o.visible_get()]
    r = {"fichier": fichier, "objets": [], "os": {}, "animations": sorted(a.name for a in bpy.data.actions),
         "materiaux": {}, "images": []}
    tous = []
    for o in maillages:
        pts = [o.matrix_world @ v.co for v in o.data.vertices]
        tous += pts
        o.data.calc_loop_triangles()
        sans = sum(1 for v in o.data.vertices if not any(g.weight > 0.001 for g in v.groups))
        r["objets"].append({
            "nom": o.name, "sommets": len(pts), "triangles": len(o.data.loop_triangles),
            "materiaux": [m.name if m else None for m in o.data.materials], "groupes": len(o.vertex_groups),
            "sans_poids": sans if o.vertex_groups else None,
            "influences_max": max((sum(1 for g in v.groups if g.weight > 0.001) for v in o.data.vertices), default=0),
            "armature": any(m.type == "ARMATURE" and m.object for m in o.modifiers),
            "boite": [[min(p[k] for p in pts) for k in range(3)], [max(p[k] for p in pts) for k in range(3)]]})
    if tous:
        r["boite"] = [[min(p[k] for p in tous) for k in range(3)], [max(p[k] for p in tous) for k in range(3)]]
        r["haut"] = list(max(tous, key=lambda p: p.z))
    r["triangles"] = sum(o["triangles"] for o in r["objets"])
    for a in armatures:
        for b in a.data.bones:
            r["os"][b.name] = list(a.matrix_world @ b.head_local)
    # Place de chaque os au milieu de chaque animation (un os sans clé y vaut sa pose de repos, comme dans le jeu).
    r["poses"] = {}
    for a in armatures[:1]:
        a.data.pose_position = "POSE"
        if a.animation_data is None:
            a.animation_data_create()
        for action in sorted(bpy.data.actions, key=lambda x: x.name):
            for pb in a.pose.bones:
                pb.location, pb.scale, pb.rotation_quaternion = (0, 0, 0), (1, 1, 1), (1, 0, 0, 0)
            a.animation_data.action = action
            if getattr(action, "slots", None) and len(action.slots):
                a.animation_data.action_slot = action.slots[0]
            debut, fin = action.frame_range
            bpy.context.scene.frame_set(int(round((debut + fin) / 2)))
            r["poses"][action.name] = {pb.name: list(a.matrix_world @ pb.head) for pb in a.pose.bones}
        for pb in a.pose.bones:
            pb.location, pb.scale, pb.rotation_quaternion = (0, 0, 0), (1, 1, 1), (1, 0, 0, 0)
        a.animation_data.action = None
        a.data.pose_position = "REST"
    bpy.context.view_layer.update()

    # Par matériau : nombre de triangles, centre, boîte, îlots (morceaux d'un seul tenant).
    for o, uvs, c, n, mi in triangles_uv(maillages) or []:
        nom = o.data.materials[mi].name if mi < len(o.data.materials) and o.data.materials[mi] else "?"
        m = r["materiaux"].setdefault(nom, {"triangles": 0, "_pts": []})
        m["triangles"] += 1
        m["_pts"].append(c)
    for o in maillages:  # les maillages sans UV comptent aussi
        if o.data.uv_layers:
            continue
        for t in o.data.loop_triangles:
            mi = t.material_index
            nom = o.data.materials[mi].name if mi < len(o.data.materials) and o.data.materials[mi] else "?"
            m = r["materiaux"].setdefault(nom, {"triangles": 0, "_pts": []})
            m["triangles"] += 1
            m["_pts"].append(o.matrix_world @ t.center)
    for m in r["materiaux"].values():
        pts = m.pop("_pts")
        m["centre"] = list(sum(pts, Vector()) / len(pts))
        m["boite"] = [[min(p[k] for p in pts) for k in range(3)], [max(p[k] for p in pts) for k in range(3)]]

    # Sommets qui ne suivent pas : on déplace tout le squelette d'un bloc, chaque sommet doit bouger d'autant.
    r["decroches"] = None
    if armatures and maillages:
        dg = bpy.context.evaluated_depsgraph_get()

        def positions():
            dg.update()
            res = []
            for o in maillages:
                e = o.evaluated_get(dg)
                me = e.to_mesh()
                res.append(np.array([tuple(e.matrix_world @ v.co) for v in me.vertices]))
                e.to_mesh_clear()
            return res
        for a in armatures:
            a.data.pose_position = "POSE"
            a.animation_data_clear()
        bpy.context.view_layer.update()
        avant = positions()
        delta = Vector((0.37, 0.0, 0.0))
        for a in armatures:
            for pb in a.pose.bones:
                if pb.parent is None:
                    pb.matrix = Matrix.Translation(a.matrix_world.inverted().to_3x3() @ delta) @ pb.matrix
        bpy.context.view_layer.update()
        apres = positions()
        ecart = [np.linalg.norm((b - a) - np.array(delta), axis=1) for a, b in zip(avant, apres) if len(a) == len(b)]
        r["decroches"] = int(sum((e > 0.01 * delta.length).sum() for e in ecart))

    # Textures : usage, taille, et luminance des pixels réellement utilisés par les triangles.
    usages = {}
    for mat in bpy.data.materials:
        for entree, usage in (("Base Color", "couleur"), ("Normal", "normales"), ("Roughness", "rugosite")):
            im = image_du_materiau(mat, entree)
            if im is not None:
                usages.setdefault(im.name, set()).add(usage)
    tris = triangles_uv(maillages)
    for im in bpy.data.images:
        w, h = im.size
        if not w or not h:
            continue
        px = np.array(im.pixels[:], np.float32).reshape(h, w, 4)
        info = {"nom": im.name, "taille": [w, h], "usages": sorted(usages.get(im.name, []))}
        concernes = [t[1] for t in tris if t[4] < len(t[0].data.materials) and t[0].data.materials[t[4]]
                     and im in (image_du_materiau(t[0].data.materials[t[4]], "Base Color"),
                                image_du_materiau(t[0].data.materials[t[4]], "Normal"))]
        if concernes and w == h:
            _, masque = remplir_triangles(w, concernes, [(1.0,)] * len(concernes))
            lum = (px[..., :3] @ np.array([0.2126, 0.7152, 0.0722], np.float32))[masque]
            info.update(pixels=int(masque.sum()), lum_moyenne=float(lum.mean()), lum_ecart=float(lum.std()),
                        lum_p10=float(np.percentile(lum, 10)), lum_p90=float(np.percentile(lum, 90)),
                        lum_min=float(lum.min()), lum_max=float(lum.max()),
                        ecart_canaux=[float(px[..., k][masque].std()) for k in range(3)],
                        moyenne_canaux=[float(px[..., k][masque].mean()) for k in range(3)])
        r["images"].append(info)
    with open(rapport, "w", encoding="utf-8") as f:
        json.dump(r, f, ensure_ascii=False, indent=1)
    print("MESURES OK", rapport)


# ---------------------------------------------------------------- photo d'un modèle, écart entre deux textures
def texture_et_triangles():
    """Triangles du modèle chargé : sommets monde (n, 3, 3), UV (n, 3, 2), et la texture de couleur (h, w, 4)."""
    P, UV, image = [], [], None
    for o in bpy.data.objects:
        if o.type != "MESH" or not o.data.uv_layers:
            continue
        im = next((image_du_materiau(m) for m in o.data.materials if image_du_materiau(m)), None)
        if im is None:
            continue
        image = image or im
        me = o.data
        me.calc_loop_triangles()
        uv = me.uv_layers.active.data
        for t in me.loop_triangles:
            P.append([o.matrix_world @ me.vertices[i].co for i in t.vertices])
            UV.append([tuple(uv[i].uv) for i in t.loops])
    w, h = image.size
    return np.array(P, np.float64), np.array(UV, np.float64), np.array(image.pixels[:], np.float32).reshape(h, w, 4)


def photo(fichier, sortie):
    lacet, tangage = math.radians(option("--lacet", 35.0)), math.radians(option("--tangage", 12.0))
    T = option("--taille", 512)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=fichier)
    P, UV, tex = texture_et_triangles()
    R = camera_vers(lacet, tangage)
    Q = P.reshape(-1, 3) @ R.T
    lo, hi = Q.min(0), Q.max(0)
    echelle = (T * 0.80) / max(hi[0] - lo[0], hi[1] - lo[1])  # le sujet tient dans 80 % de l'image, centré
    Q = Q.reshape(-1, 3, 3)
    X = (Q[..., 0] - (lo[0] + hi[0]) / 2) * echelle + T / 2
    Y = (Q[..., 1] - (lo[1] + hi[1]) / 2) * echelle + T / 2
    Z = np.full((T, T), -np.inf)
    img = np.ones((T, T, 4), np.float32)
    if option("--transparent", False):
        # Sous la transparence, la couleur du pelage : une lecture qui oublierait la transparence ne trouverait
        # plus de fond à retirer, et le test qui s'en sert échouerait.
        img[..., :3] = PELAGE
        img[..., 3] = 0.0
    h, w = tex.shape[:2]
    for f in range(len(P)):
        x, y, z = X[f], Y[f], Q[f, :, 2]
        x0, x1 = max(int(math.floor(x.min())), 0), min(int(math.ceil(x.max())), T - 1)
        y0, y1 = max(int(math.floor(y.min())), 0), min(int(math.ceil(y.max())), T - 1)
        d = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
        if x1 < x0 or y1 < y0 or abs(d) < 1e-12:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        l1 = ((y[1] - y[2]) * (gx - x[2]) + (x[2] - x[1]) * (gy - y[2])) / d
        l2 = ((y[2] - y[0]) * (gx - x[2]) + (x[0] - x[2]) * (gy - y[2])) / d
        l3 = 1 - l1 - l2
        zz = l1 * z[0] + l2 * z[1] + l3 * z[2]
        bloc = Z[y0:y1 + 1, x0:x1 + 1]
        devant = (l1 >= -1e-6) & (l2 >= -1e-6) & (l3 >= -1e-6) & (zz > bloc)
        if not devant.any():
            continue
        u = l1 * UV[f, 0, 0] + l2 * UV[f, 1, 0] + l3 * UV[f, 2, 0]
        v = l1 * UV[f, 0, 1] + l2 * UV[f, 1, 1] + l3 * UV[f, 2, 1]
        coul = tex[np.clip((v * h).astype(int), 0, h - 1), np.clip((u * w).astype(int), 0, w - 1)]
        bloc[devant] = zz[devant]
        img[y0:y1 + 1, x0:x1 + 1][devant] = np.concatenate([coul[devant][:, :3], np.ones((int(devant.sum()), 1))], 1)
    image = bpy.data.images.new("photo", T, T, alpha=True)
    image.pixels.foreach_set(img.ravel())
    image.filepath_raw = sortie
    image.file_format = "PNG"
    image.save()
    print("PHOTO OK", sortie)


def comparer(fichier_a, fichier_b, rapport):
    lacet, tangage = math.radians(option("--lacet", 35.0)), math.radians(option("--tangage", 12.0))
    vers = camera_vers(lacet, tangage)[2]
    lus = []
    for f in (fichier_a, fichier_b):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=f)
        lus.append(texture_et_triangles())
    (Pa, UVa, ta), (Pb, UVb, tb) = lus

    def range_(P, UV):  # l'ordre des triangles d'un GLB change d'une écriture à l'autre : on les range par leur place
        c = np.round(P.mean(1), 5)
        o = np.lexsort((c[:, 2], c[:, 1], c[:, 0]))
        return P[o].mean(1), np.sort(UV[o].reshape(len(o), -1), 1)
    r = {"memes_triangles": False, "tailles": [list(ta.shape[:2]), list(tb.shape[:2])]}
    if Pa.shape == Pb.shape:
        (ca, ua), (cb, ub) = range_(Pa, UVa), range_(Pb, UVb)
        r["memes_triangles"] = bool(np.abs(ca - cb).max() < 1e-4 and np.abs(ua - ub).max() < 1e-4)
    if r["memes_triangles"] and ta.shape == tb.shape:
        n = np.cross(Pa[:, 1] - Pa[:, 0], Pa[:, 2] - Pa[:, 0])
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        centres = Pa.mean(1)
        face = n @ vers
        classe = np.where(face > 0.3, 1.0, np.where(face < -0.1, 2.0, 0.0))
        croupe = np.array([sur_la_croupe(Vector(c)) for c in centres])
        carte, masque = remplir_triangles(ta.shape[0], [list(map(tuple, t)) for t in UVa],
                                          [(c, 1.0 if k else 0.0) for c, k in zip(classe, croupe)])
        ecart = np.abs(ta[..., :3] - tb[..., :3]).mean(2)
        for nom, sel in (("avant", masque & (carte[..., 0] == 1)), ("dos", masque & (carte[..., 0] == 2)),
                         ("croupe", masque & (carte[..., 1] == 1))):
            r[nom] = {"pixels": int(sel.sum()), "ecart": float(ecart[sel].mean()) if sel.any() else None,
                      "couleur_a": [float(x) for x in ta[..., :3][sel].mean(0)] if sel.any() else None,
                      "couleur_b": [float(x) for x in tb[..., :3][sel].mean(0)] if sel.any() else None}
    with open(rapport, "w", encoding="utf-8") as f:
        json.dump(r, f, ensure_ascii=False, indent=1)
    print("COMPARAISON OK", rapport)


if COMMANDE == "animal":
    animal(argv[1])
elif COMMANDE == "photo":
    photo(argv[1], argv[2])
elif COMMANDE == "comparer":
    comparer(argv[1], argv[2], argv[3])
elif COMMANDE == "squelette":
    squelette(argv[1])
elif COMMANDE == "mesurer":
    mesurer(argv[1], argv[2])
else:
    raise SystemExit("commande inconnue : " + COMMANDE)
