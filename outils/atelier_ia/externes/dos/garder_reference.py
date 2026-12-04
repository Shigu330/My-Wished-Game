"""Blender (processeur) : garde, au pixel près, ce qu'une version de référence d'un modèle tient de vraies vues.

Demande du 02/12 (Le Mur : la v2, jugée 9/10 par jonathan, s'abîmait dans les versions suivantes). Une nouvelle version
n'a le droit de changer que les texels que la référence laissait au moteur 3D (aucune vraie vue : ni l'image de
référence, ni le miroir, ni une autre vue vraie). La carte de couverture de la référence (peindre_dos.py --carte)
dit lesquels. Ce script :
  1. prend la texture de la nouvelle version, et y recopie la référence partout où la référence est couverte (plus
     une marge de quelques texels autour, pour le filtrage) ;
  2. CONTRÔLE : sur ces texels-là, la différence avec la référence doit être nulle ; sinon le modèle est refusé
     (« GARDE REFUSÉ », rien n'est écrit).
Les deux modèles doivent avoir le même dépliage (même modèle de départ, peint deux fois).

Usage : blender -b --factory-startup -P garder_reference.py -- nouveau.glb reference.glb carte.npz sortie.glb
            rapport.json [--seuil 0.5] [--marge 4]
Écrit « GARDE OK » et le rapport : part gardée de la référence, part prise de la nouvelle version, écart maximal."""
import json
import os
import sys

import bpy
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:]
NOUVEAU, REFERENCE, CARTE, SORTIE, RAPPORT = argv[:5]
SEUIL = float(argv[argv.index("--seuil") + 1]) if "--seuil" in argv else 0.5
MARGE = int(argv[argv.index("--marge") + 1]) if "--marge" in argv else 4
rapport = {"nouveau": NOUVEAU, "reference": REFERENCE, "carte": CARTE, "seuil": SEUIL}


def finir(raison=""):
    if raison:
        rapport["refuse"] = raison
        print("GARDE REFUSÉ : " + raison)
    with open(RAPPORT, "w", encoding="utf-8") as f:
        json.dump(rapport, f, ensure_ascii=False, indent=1)
    sys.exit(0)


def textures_de(fichier):
    """Les images utilisées par les matériaux d'un GLB importé, la plus grande d'abord (ordre stable)."""
    avant = set(bpy.data.images)
    bpy.ops.import_scene.gltf(filepath=fichier)
    ims = [im for im in bpy.data.images if im not in avant and im.size[0] > 0]
    return sorted(ims, key=lambda im: (-im.size[0] * im.size[1], im.name))


def pixels(im):
    a = np.empty(im.size[0] * im.size[1] * 4, np.float32)
    im.pixels.foreach_get(a)
    return a.reshape(im.size[1], im.size[0], 4)


bpy.ops.wm.read_factory_settings(use_empty=True)
ref_ims = textures_de(REFERENCE)
ref = [pixels(im) for im in ref_ims]
for o in list(bpy.data.objects):  # la référence ne sert que pour ses pixels
    bpy.data.objects.remove(o)
neuf_ims = textures_de(NOUVEAU)
cartes = np.load(CARTE)
if len(neuf_ims) != len(ref) or len(cartes.files) < len(ref):
    finir(f"textures différentes : {len(neuf_ims)} dans la nouvelle version, {len(ref)} dans la référence, "
          f"{len(cartes.files)} cartes")
rapport["textures"] = []
for k, (im, r) in enumerate(zip(neuf_ims, ref)):
    n = pixels(im)
    c = cartes[f"t{k}"]
    if n.shape != r.shape or c.shape != r.shape[:2]:
        finir(f"texture {k} : tailles différentes ({n.shape}, {r.shape}, carte {c.shape})")
    garde = c >= SEUIL
    for _ in range(MARGE):  # la marge autour des îlots couverts (le filtrage de la texture la lit aussi)
        g = garde.copy()
        g[1:] |= garde[:-1]; g[:-1] |= garde[1:]; g[:, 1:] |= garde[:, :-1]; g[:, :-1] |= garde[:, 1:]
        garde = g | garde
        garde &= (c >= SEUIL) | (c < 0)  # la marge hors des îlots seulement (-1), jamais un texel laissé au moteur
    n[garde] = r[garde]
    ecart = float(np.abs(n[garde] - r[garde]).max()) if garde.any() else 0.0
    rapport["textures"].append({"taille": list(r.shape[:2]), "gardee": round(float(garde.mean()), 4),
                                "nouvelle": round(float((~garde).mean()), 4), "ecart_max_gardee": ecart})
    if ecart != 0.0:
        finir(f"texture {k} : la référence n'est pas gardée au pixel près (écart {ecart})")
    im.pixels.foreach_set(n.ravel())
    im.update()
    im.pack()
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=os.path.abspath(SORTIE), export_format="GLB", export_yup=True,
                          export_animations=False, export_image_format="AUTO")
if not os.path.exists(SORTIE):
    finir("le modèle n'a pas été écrit")
print("GARDE OK " + json.dumps(rapport["textures"]))
finir()
