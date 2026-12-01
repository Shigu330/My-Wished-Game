"""Mesure les animations d'un modèle animé (GLB) : le corps passe-t-il sous le sol, flotte-t-il, s'étire-t-il ?
Usage : blender -b --factory-startup --python-exit-code 1 -P animations.py -- modele.glb rapport.json
            [--reference animal.glb] [--images 8]

Le sol est le bas du modèle au repos : c'est là que le jeu le pose (il prend la boîte des maillages au repos), même
quand la pose de repos est au-dessus du zéro du fichier (raton : « repos_sol »). Pour chaque animation, sur N images :
  sol     : enfoncement le plus fort sous le sol, en part de la hauteur du modèle au repos, sans ce que la queue
            fait toute seule (chaque sommet est pris à sa place la plus haute, queue animée ou os « Tail… » au
            repos) : c'est ce que font le corps et les pattes ;
  queue   : enfoncement le plus fort de la vraie pose, queue comprise (plus grand que « sol » : c'est la queue) ;
  flotte  : écart au sol le plus petit (un modèle qui ne touche jamais le sol pendant toute l'animation) ;
  decolle : écart au sol le plus grand (hauteur d'un saut : une information, pas un défaut) ;
  etire   : part des arêtes étirées de plus de 3 fois leur longueur au repos, à la pire image ;
  image_sol, image_etire : les images où c'est le pire (pour aller voir).
Avec --reference (l'animal d'origine du squelette), les mêmes mesures sont prises sur lui : un défaut que l'animal
d'origine a déjà (un corps couché qui passe un peu sous le sol dans « Death ») n'est pas un défaut du modèle.

Un os sans clé dans une animation vaut sa pose de repos, comme dans le jeu. Les animations en double (« Walk » et
« AnimalArmature|Walk ») ne sont mesurées qu'une fois, sous leur nom court.
Finit par « ANIMATIONS OK » ; sans ce mot, le rapport ne vaut rien."""
import bpy, sys, json
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:]
source, fichier_rapport = argv[0], argv[1]
reference = argv[argv.index("--reference") + 1] if "--reference" in argv else None
N = int(argv[argv.index("--images") + 1]) if "--images" in argv else 8


def mesurer(fichier):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=fichier)
    arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    objs = [o for o in bpy.data.objects if o.type == "MESH" and len(o.data.vertices)
            and any(m.type == "ARMATURE" for m in o.modifiers)]
    if arm is None or not objs:
        return {"erreur": "pas de squelette ou pas de maillage animé", "animations": {}}
    scene = bpy.context.scene

    def points():
        graphe = bpy.context.evaluated_depsgraph_get()
        tout = []
        for o in objs:
            e = o.evaluated_get(graphe)
            me = e.to_mesh()
            co = np.empty(len(me.vertices) * 3, np.float32)
            me.vertices.foreach_get("co", co)
            M = np.array(e.matrix_world)
            tout.append(co.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3])
            e.to_mesh_clear()
        return np.concatenate(tout)

    def pose_de_repos():
        for pb in arm.pose.bones:
            pb.location, pb.scale = (0, 0, 0), (1, 1, 1)
            pb.rotation_quaternion, pb.rotation_euler = (1, 0, 0, 0), (0, 0, 0)

    aretes, decal = [], 0
    for o in objs:
        e = np.empty(len(o.data.edges) * 2, np.int32)
        o.data.edges.foreach_get("vertices", e)
        aretes.append(e.reshape(-1, 2) + decal)
        decal += len(o.data.vertices)
    aretes = np.concatenate(aretes)
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    repos = points()
    haut = float(repos[:, 2].max() - repos[:, 2].min()) or 1.0
    sol = float(repos[:, 2].min())
    os_queue = [pb for pb in arm.pose.bones if pb.name.startswith("Tail")]
    long_repos = np.linalg.norm(repos[aretes[:, 0]] - repos[aretes[:, 1]], axis=1) + 1e-9
    arm.data.pose_position = "POSE"
    if not arm.animation_data:
        arm.animation_data_create()
    res = {"hauteur": round(haut, 4), "sommets": int(len(repos)), "repos_sol": round(float(repos[:, 2].min()) / haut, 4),
           "animations": {}}
    # Une seule action par nom court : la moins préfixée d'abord (c'est celle que le squelette garde).
    for act in sorted(bpy.data.actions, key=lambda a: (a.name.count("|"), a.name)):
        court = act.name.rsplit("|", 1)[-1]
        if court in res["animations"]:
            continue
        pose_de_repos()
        arm.animation_data.action = act
        if getattr(act, "slots", None) and len(act.slots):
            arm.animation_data.action_slot = act.slots[0]
        debut, fin = act.frame_range
        m = {"sol": 0.0, "queue": 0.0, "flotte": None, "decolle": 0.0, "etire": 0.0, "image_sol": int(debut),
             "image_etire": int(debut)}
        for k in range(N):
            image = int(round(debut + (fin - debut) * k / max(N - 1, 1)))
            scene.frame_set(image)
            p = points()
            rapport = np.linalg.norm(p[aretes[:, 0]] - p[aretes[:, 1]], axis=1) / long_repos
            etire = float((rapport > 3).mean())
            m["queue"] = max(m["queue"], -(float(p[:, 2].min()) - sol) / haut)
            z = p[:, 2]
            if os_queue:  # chaque sommet à sa place la plus haute, queue animée ou queue au repos : le corps
                for pb in os_queue:
                    pb.location, pb.scale = (0, 0, 0), (1, 1, 1)
                    pb.rotation_quaternion, pb.rotation_euler = (1, 0, 0, 0), (0, 0, 0)
                bpy.context.view_layer.update()
                z = np.maximum(z, points()[:, 2])
            bas = (float(z.min()) - sol) / haut
            if -bas > m["sol"]:
                m["sol"], m["image_sol"] = -bas, image
            m["flotte"] = max(0.0, bas) if m["flotte"] is None else min(m["flotte"], max(0.0, bas))
            m["decolle"] = max(m["decolle"], bas)
            if etire > m["etire"]:
                m["etire"], m["image_etire"] = etire, image
        res["animations"][court] = {c: (round(v, 4) if isinstance(v, float) else v) for c, v in m.items()}
    return res


rapport = mesurer(source)
if reference:
    rapport["reference"] = mesurer(reference)
with open(fichier_rapport, "w", encoding="utf-8") as f:
    json.dump(rapport, f, ensure_ascii=False, indent=1)
for nom, m in rapport["animations"].items():
    print(f"{nom:22s} sous le sol {m['sol'] * 100:5.1f} %  queue {m['queue'] * 100:5.1f} %  flotte {m['flotte'] * 100:5.1f} %  décolle "
          f"{m['decolle'] * 100:5.1f} %  arêtes étirées {m['etire'] * 100:5.2f} %")
if rapport.get("erreur"):
    raise SystemExit("ERREUR ANIMATIONS : " + rapport["erreur"])
print("ANIMATIONS OK")
