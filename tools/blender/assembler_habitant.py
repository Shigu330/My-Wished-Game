"""Assemble un habitant (PNJ) Quaternius en un seul GLB : corps « Universal Base Character » (Superhero),
tenue « Modular Character Outfits – Fantasy », coupe de cheveux « Rigged to Head Bone », et les
animations Idle, Walk, Run prises dans la Universal Animation Library 1 (même squelette de 65 os).

Le corps est découpé sous les vêtements : on supprime les sommets dont le poids dominant (> 50 %) va
à un os couvert par la tenue, pour que la peau ne traverse pas. Tête, cou et mains sont gardés.

Lancer (Blender 5.x, sans interface) :
  blender -b --factory-startup -P tools/blender/assembler_habitant.py -- <recette.json> <id> <sortie.glb>

La recette (tools/blender/habitants.json) donne, pour chaque id : sexe, peau (Light/Dark), tenue,
cheveux (liste), pieds_couverts, elargir (% d'agrandissement de la tenue sur les épaules et hanches).
Les chemins des packs sont dans « sources » de la recette (dossiers d'extraction sur le PC).
"""
import json
import os
import sys

import bpy

args = sys.argv[sys.argv.index("--") + 1:]
RECETTE, ID, SORTIE = args[0], args[1], args[2]
with open(RECETTE, encoding="utf-8") as f:
    R = json.load(f)
S = R["sources"]
H = R["habitants"][ID]

# Os couverts par une tenue complète (corps, bras, jambes). Les pieds s'ajoutent si la tenue a Feet/Boots.
OS_COUVERTS = ["pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r",
               "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r",
               "thigh_l", "thigh_r", "calf_l", "calf_r"]
OS_PIEDS = ["foot_l", "foot_r", "ball_l", "ball_r", "ball_leaf_l", "ball_leaf_r"]
ANIMS = {"Idle": "Idle_Loop", "Walk": "Walk_Loop", "Run": "Jog_Fwd_Loop"}


def vider():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def importer(chemin):
    avant = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=chemin)
    return [o for o in bpy.data.objects if o not in avant]


def armature_de(objs):
    return next(o for o in objs if o.type == "ARMATURE")


def rattacher(objs, arm):
    """Met les maillages importés sur l'armature du corps, puis supprime leur armature d'origine."""
    # Les maillages sans modificateur Armature (ex. « Icosphere », forme d'os du rig) ne sont pas des vêtements.
    maillages = [o for o in objs if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers)]
    autres = [o for o in objs if o not in maillages]
    for o in maillages:
        mat = o.matrix_world.copy()
        o.parent = arm
        o.matrix_world = mat
        for m in o.modifiers:
            if m.type == "ARMATURE":
                m.object = arm
    for o in autres:
        bpy.data.objects.remove(o, do_unlink=True)
    return maillages


def decouper_corps(corps, os_couverts):
    """Supprime les sommets dont le poids dominant (> 0,5) va à un os couvert."""
    noms = {g.index: g.name for g in corps.vertex_groups}
    a_suppr = []
    for v in corps.data.vertices:
        meilleur, poids = None, 0.0
        for g in v.groups:
            if g.weight > poids:
                meilleur, poids = noms.get(g.group), g.weight
        if meilleur in os_couverts and poids > 0.5:
            a_suppr.append(v.index)
    bpy.context.view_layer.objects.active = corps
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for i in a_suppr:
        corps.data.vertices[i].select = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete(type="VERT")
    bpy.ops.object.mode_set(mode="OBJECT")
    return len(a_suppr)


def peau(corps_objs, sexe, teinte):
    """Remplace la texture de peau du corps par la variante Light ou Dark."""
    fichier = S["peaux"][sexe][teinte]
    img = bpy.data.images.load(fichier, check_existing=True)
    for o in corps_objs:
        for slot in o.material_slots:
            m = slot.material
            if m is None or not m.use_nodes or "Superhero" not in m.name:
                continue
            for n in m.node_tree.nodes:
                if n.type != "TEX_IMAGE" or n.image is None:
                    continue
                nom = n.image.name
                if nom.startswith("T_Superhero_") and ("Dark" in nom or "Ligh" in nom):
                    n.image = img


def teindre_cheveux(couleur):
    """Les textures de cheveux (et sourcils) du pack sont presque blanches, prévues pour être teintées :
    on multiplie une copie de leur image par la couleur voulue."""
    if not couleur:
        return
    import numpy as np
    fait = {}
    for m in bpy.data.materials:
        if not m.use_nodes or "Hair" not in m.name:
            continue
        for n in m.node_tree.nodes:
            if n.type != "TEX_IMAGE" or n.image is None or "BaseColor" not in n.image.name:
                continue
            src = n.image
            if src.name not in fait:
                copie = src.copy()
                copie.name = src.name.replace(".png", "") + "_teint"
                px = np.empty(len(copie.pixels), dtype=np.float32)
                copie.pixels.foreach_get(px)
                px = px.reshape(-1, 4)
                px[:, 0] *= couleur[0]
                px[:, 1] *= couleur[1]
                px[:, 2] *= couleur[2]
                copie.pixels.foreach_set(px.ravel())
                copie.update()
                copie.pack()
                fait[src.name] = copie
            n.image = fait[src.name]
    print("CHEVEUX teints", couleur, list(fait.keys()))


def elargir_tenue(tenue_objs, arm, pourcent):
    """Agrandit légèrement la tenue autour des os des épaules et des hanches (déformation par poids)."""
    if pourcent <= 0:
        return
    cibles = {"clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "spine_03", "pelvis", "thigh_l", "thigh_r"}
    f = pourcent / 100.0
    for o in tenue_objs:
        noms = {g.index: g.name for g in o.vertex_groups}
        for v in o.data.vertices:
            w = sum(g.weight for g in v.groups if noms.get(g.group) in cibles)
            if w <= 0:
                continue
            co = v.co
            # Écarte de l'axe vertical du personnage (x, et un peu y) proportionnellement au poids.
            co.x *= 1.0 + f * w
            co.y *= 1.0 + f * w * 0.5


def animations(arm):
    """Copie Idle, Walk, Run depuis UAL1 sur l'armature, en pistes NLA nommées."""
    objs = importer(S["animations"])
    actions = {a.name: a for a in bpy.data.actions}
    arm.animation_data_create()
    for nom, source in ANIMS.items():
        a = next((x for n, x in actions.items() if n == source or n.startswith(source)), None)
        if a is None:
            print("ANIM manquante :", source)
            continue
        copie = a.copy()
        copie.name = nom
        # Seules les rotations (et la position du bassin) : les proportions du corps restent les siennes.
        for fc in list(_courbes(copie)):
            chemin = fc.data_path
            if (chemin.endswith(".location") and '"pelvis"' not in chemin and '"root"' not in chemin) or chemin.endswith(".scale"):
                _retirer_courbe(copie, fc)
        piste = arm.animation_data.nla_tracks.new()
        piste.name = nom
        piste.strips.new(nom, 1, copie)
        print("ANIM", nom, "<-", a.name, "images", tuple(copie.frame_range))
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)


def _courbes(action):
    # Blender 4.4+ : actions en couches (layers/strips/channelbags) ; avant : action.fcurves.
    if hasattr(action, "layers") and len(action.layers) > 0:
        for couche in action.layers:
            for bande in couche.strips:
                for sac in bande.channelbags:
                    for fc in sac.fcurves:
                        yield fc
    elif hasattr(action, "fcurves"):
        for fc in action.fcurves:
            yield fc


def _retirer_courbe(action, fc):
    if hasattr(action, "layers") and len(action.layers) > 0:
        for couche in action.layers:
            for bande in couche.strips:
                for sac in bande.channelbags:
                    if fc in list(sac.fcurves):
                        sac.fcurves.remove(fc)
                        return
    else:
        action.fcurves.remove(fc)


def main():
    vider()
    sexe = H["sexe"]
    corps_objs = importer(S["corps"][sexe])
    arm = armature_de(corps_objs)
    arm.name = "Armature"
    corps = [o for o in corps_objs if o.type == "MESH"]
    couverts = OS_COUVERTS + (OS_PIEDS if H.get("pieds_couverts", True) else [])
    principal = max(corps, key=lambda o: len(o.data.vertices))
    n = decouper_corps(principal, couverts)
    print("CORPS", principal.name, ":", n, "sommets retirés,", len(principal.data.vertices), "gardés")
    peau(corps, sexe, H["peau"])
    tenue = rattacher(importer(os.path.join(S["tenues"], H["tenue"] + ".gltf")), arm)
    elargir_tenue(tenue, arm, float(H.get("elargir", 0.0)))
    print("TENUE", H["tenue"], ":", [o.name for o in tenue])
    for c in H.get("cheveux", []):
        mc = rattacher(importer(os.path.join(S["cheveux"], c + ".gltf")), arm)
        print("CHEVEUX", c, ":", [o.name for o in mc])
    teindre_cheveux(H.get("couleur_cheveux"))
    animations(arm)
    # Maillages du corps sans armature (formes d'os) : retirés aussi.
    for o in list(bpy.data.objects):
        if o.type == "MESH" and not any(m.type == "ARMATURE" for m in o.modifiers):
            print("RETIRÉ (sans armature) :", o.name)
            bpy.data.objects.remove(o, do_unlink=True)
    # Textures ramenées à TAILLE_MAX px (PNJ vus de loin ; le GLB reste léger).
    taille = int(R.get("taille_max_textures", 1024))
    for img in bpy.data.images:
        if img.size[0] > taille or img.size[1] > taille:
            fx = taille / max(img.size[0], img.size[1])
            img.scale(max(1, int(img.size[0] * fx)), max(1, int(img.size[1] * fx)))
    os.makedirs(os.path.dirname(SORTIE), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=SORTIE, export_format="GLB", export_animation_mode="NLA_TRACKS",
                              export_apply=False, export_yup=True)
    print("EXPORT", SORTIE, os.path.getsize(SORTIE), "octets")


main()
