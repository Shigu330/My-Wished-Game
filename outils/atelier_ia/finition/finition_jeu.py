"""Blender : « finition jeu » d'un modèle (processeur seulement, pas de carte graphique), pour garder le jeu fluide.

Étapes (toutes activées par défaut, chacune désactivable) :
  1. réduction : decimate (collapse) jusqu'au budget de triangles de la catégorie, en gardant UV et bords ;
  2. cuisson haute -> basse : carte de normales tirée du modèle d'origine, appliquée au modèle léger (Cycles CPU) ;
  3. LOD : LOD1 (40 %) et LOD2 (15 %) exportés À CÔTÉ (nom_lod1.glb, nom_lod2.glb). Godot 4 génère aussi ses LOD
     à l'import (option « Generate LODs » des maillages, active par défaut) : nos fichiers servent aux
     « visibility ranges » si on veut des paliers fixes ;
  4. délighting : retire l'éclairage cuit de la texture (on divise la luminance par sa version très floue, puis on
     remet la luminance moyenne) : seul l'éclairage toon du jeu éclaire ;
  5. harmonisation : rapproche légèrement teinte et saturation de la palette de l'étage (force réglable) ;
  6. taille de texture : 512 (objet), 1024 (créature, décor), 2048 (boss / légendaire).
Et un RAPPORT (triangles, matériaux, textures, mémoire estimée, os, badge vert / orange / rouge selon le budget).

Usage : blender -b --factory-startup -P finition_jeu.py -- entree.glb sortie.glb rapport.json categorie [options]
  categorie : creature, boss, legendaire, decor, objet
  options   : --sans-reduction --sans-cuisson --sans-lod --sans-delighting --sans-harmonisation
              --etage N --force 0.25 --rapport-seul"""
import bpy
import json
import math
import os
import sys
import time

import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:]
ENTREE, SORTIE, RAPPORT, CAT = argv[0], argv[1], argv[2], (argv[3] if len(argv) > 3 else "creature")
OPT = set(a for a in argv[4:] if a.startswith("--"))


def opt_val(nom, defaut):
    return type(defaut)(argv[argv.index(nom) + 1]) if nom in argv else defaut


BUDGETS = {"creature": (8000, 12000), "boss": (25000, 40000), "legendaire": (25000, 40000), "decor": (2000, 6000),
           "objet": (1000, 3000)}  # (cible, maximum) en triangles
TEXTURES = {"creature": 1024, "boss": 2048, "legendaire": 2048, "decor": 1024, "objet": 512}
# Palette par étage (charte visuelle, docs/conception/09) : teinte moyenne visée (0-1) et saturation.
PALETTES = {1: (0.20, 0.45), 2: (0.48, 0.40), 3: (0.55, 0.30), 4: (0.03, 0.50), 5: (0.30, 0.25), 6: (0.08, 0.35),
            7: (0.13, 0.50)}
cible, maxi = BUDGETS.get(CAT, BUDGETS["creature"])
t0 = time.time()


def charger(f):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f)


def triangles():
    dg = bpy.context.evaluated_depsgraph_get()
    n = 0
    for o in bpy.data.objects:
        if o.type == "MESH":
            m = o.evaluated_get(dg).to_mesh()
            n += sum(len(p.vertices) - 2 for p in m.polygons)
            o.evaluated_get(dg).to_mesh_clear()
    return n


def rapport_perf():
    """Mesures du modèle chargé : triangles, sommets, matériaux, textures, os, mémoire estimée."""
    tris = triangles()
    sommets = sum(len(o.data.vertices) for o in bpy.data.objects if o.type == "MESH")
    textures = [{"nom": i.name, "taille": list(i.size)} for i in bpy.data.images if i.size[0] > 0]
    os_ = sum(len(o.data.bones) for o in bpy.data.objects if o.type == "ARMATURE")
    # Mémoire GPU approximative : textures RGBA8 + mipmaps (x 1,33) ; sommets ~ 48 octets (position, normale, UV,
    # tangente) + 16 octets de poids s'il y a un squelette ; index 4 octets x 3 par triangle.
    mem_tex = sum(t["taille"][0] * t["taille"][1] * 4 * 1.33 for t in textures)
    mem_geo = sommets * (48 + (16 if os_ else 0)) + tris * 12
    mo = (mem_tex + mem_geo) / 2**20
    badge = "vert" if tris <= maxi and mo <= (64 if CAT in ("boss", "legendaire") else 24) else \
        "orange" if tris <= maxi * 2 else "rouge"
    return {"triangles": tris, "sommets": sommets, "materiaux": len([m for m in bpy.data.materials if m.users]),
            "textures": textures, "os": os_, "memoire_mo": round(mo, 1), "budget_triangles": [cible, maxi],
            "categorie": CAT, "badge": badge}


charger(ENTREE)
avant = rapport_perf()
if "--rapport-seul" in OPT:
    json.dump({"avant": avant}, open(RAPPORT, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("RAPPORT OK", json.dumps(avant, ensure_ascii=False))
    sys.exit(0)

maillages = [o for o in bpy.data.objects if o.type == "MESH"]
haute = None
etapes = {}

# ---- 1. réduction
if "--sans-reduction" not in OPT and avant["triangles"] > maxi:
    if "--sans-cuisson" not in OPT:  # on garde une copie haute définition pour la cuisson des normales
        haute = []
        for o in maillages:
            c = o.copy()
            c.data = o.data.copy()
            c.name = o.name + "_haute"
            bpy.context.scene.collection.objects.link(c)
            c.hide_render = True
            haute.append(c)
    ratio = cible / avant["triangles"]
    for o in maillages:
        m = o.modifiers.new("reduction", "DECIMATE")
        m.decimate_type = "COLLAPSE"
        m.ratio = ratio
        m.use_collapse_triangulate = True
        m.delimit = {"UV", "SEAM", "SHARP"}  # garde les coutures UV et les arêtes vives (bords)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier="reduction")
    etapes["reduction"] = {"ratio": round(ratio, 3), "triangles": triangles()}

# ---- 2. cuisson haute -> basse (carte de normales)
if haute and "--sans-cuisson" not in OPT:
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 1
    taille = TEXTURES.get(CAT, 1024)
    img = bpy.data.images.new("normales", taille, taille, alpha=False, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    for o in maillages:
        for mat in o.data.materials:
            if mat is None:
                continue
            n = mat.node_tree.nodes.new("ShaderNodeTexImage")
            n.image = img
            mat.node_tree.nodes.active = n
        h = next((x for x in haute if x.name == o.name + "_haute"), None)
        if h is None or not o.data.uv_layers:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        h.hide_render = False
        o.hide_render = False
        h.select_set(True)
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        diag = max(o.dimensions)
        try:  # un objet caché ou annexe (icosphère d'aide du rig…) n'empêche pas les autres
            bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=diag * 0.01,
                                max_ray_distance=diag * 0.03, normal_space="TANGENT")
        except RuntimeError as e:
            print("cuisson sautée pour", o.name, ":", e)
            continue
        for mat in o.data.materials:  # la carte cuite devient la normale du matériau
            if mat is None:
                continue
            nt = mat.node_tree
            bsdf = next((x for x in nt.nodes if x.type == "BSDF_PRINCIPLED"), None)
            tex = nt.nodes.active
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nt.links.new(tex.outputs["Color"], nm.inputs["Color"])
            if bsdf:
                nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    img.filepath_raw = os.path.splitext(SORTIE)[0] + "_normales.png"
    img.file_format = "PNG"
    img.save()
    for h in haute:
        bpy.data.objects.remove(h, do_unlink=True)
    etapes["cuisson"] = {"normales": img.filepath_raw, "taille": taille}

# ---- 4-6. textures : délighting, harmonisation, taille
taille = TEXTURES.get(CAT, 1024)
etage = opt_val("--etage", 0)
force = opt_val("--force", 0.25)
for im in [i for i in bpy.data.images if i.size[0] > 0 and i.name != "normales"]:
    w, h = im.size
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
    rgb = a[..., :3]
    if "--sans-delighting" not in OPT:
        lum = rgb @ np.array([0.2126, 0.7152, 0.0722], np.float32)
        # flou très large (boîte répétée sur une image réduite) = éclairage cuit à basse fréquence
        k = max(w // 64, 1)
        petit = lum[:h - h % k, :w - w % k].reshape(h // k, k, w // k, k).mean(axis=(1, 3))
        for _ in range(6):
            petit = (np.roll(petit, 1, 0) + np.roll(petit, -1, 0) + np.roll(petit, 1, 1) + np.roll(petit, -1, 1) + petit) / 5
        bas = np.kron(petit, np.ones((k, k), np.float32))
        bas = np.pad(bas, ((0, h - bas.shape[0]), (0, w - bas.shape[1])), mode="edge")
        gain = np.clip(lum.mean() / np.maximum(bas, 1e-3), 0.6, 1.6)[..., None]
        rgb = np.clip(rgb * (1 + (gain - 1) * 0.8), 0, 1)
        etapes["delighting"] = {"gain_min": float(gain.min()), "gain_max": float(gain.max())}
    if "--sans-harmonisation" not in OPT and etage in PALETTES:
        import colorsys
        hv, sv = PALETTES[etage]
        mx, mn = rgb.max(-1), rgb.min(-1)
        s = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
        # saturation rapprochée de celle de l'étage, puis léger mélange vers la teinte de l'étage
        cible_rgb = np.array(colorsys.hsv_to_rgb(hv, 1.0, 1.0), np.float32)
        gris = mx[..., None]
        s_new = s + (sv - s) * force * 0.5
        rgb = gris - (gris - rgb) * (s_new / np.maximum(s, 1e-3))[..., None].clip(0, 2)
        rgb = np.clip(rgb * (1 - force * 0.15) + cible_rgb * gris * force * 0.15, 0, 1)
        etapes["harmonisation"] = {"etage": etage, "force": force}
    a[..., :3] = rgb
    im.pixels[:] = a.ravel()
    if max(w, h) > taille:
        im.scale(taille, taille)
    im.update()
    im.pack()
etapes["textures"] = {"taille": taille}

bpy.ops.export_scene.gltf(filepath=SORTIE, export_format="GLB", export_image_format="AUTO")
apres_ = None

# ---- 3. LOD à côté
if "--sans-lod" not in OPT:
    base_tris = triangles()
    lods = {}
    for nom, r in (("lod1", 0.40), ("lod2", 0.15)):
        charger(SORTIE)
        for o in [o for o in bpy.data.objects if o.type == "MESH"]:
            m = o.modifiers.new("lod", "DECIMATE")
            m.ratio = r
            m.delimit = {"UV", "SEAM"}
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier="lod")
        f = os.path.splitext(SORTIE)[0] + f"_{nom}.glb"
        bpy.ops.export_scene.gltf(filepath=f, export_format="GLB")
        lods[nom] = {"fichier": f, "triangles": triangles()}
    etapes["lod"] = lods
charger(SORTIE)
apres = rapport_perf()
json.dump({"avant": avant, "apres": apres, "etapes": etapes, "secondes": round(time.time() - t0, 1)},
          open(RAPPORT, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("FINITION OK", json.dumps({"avant": avant["triangles"], "apres": apres["triangles"],
                                 "memoire_avant": avant["memoire_mo"], "memoire_apres": apres["memoire_mo"],
                                 "badge": apres["badge"]}, ensure_ascii=False))
