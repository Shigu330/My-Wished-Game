"""HoloPart (MIT) : complète chaque partie d'un modèle déjà découpé.

Entrée : un GLB dont chaque matériau (ou chaque objet) est une partie, par
exemple la découpe Blender de l'Atelier (yeux, sabots, bois…). HoloPart
redessine chaque partie en entier, y compris ce qui était caché par le reste
du corps (la base des bois sous le crâne, l'œil dans l'orbite…).

Lancé par l'Atelier dans venv_holopart. Extraction hiérarchique (scikit-image),
torch_cluster remplacé par les cales de parties/cales.

Sortie : <sortie>/parties_completes.glb (une partie = un matériau, même nom
que dans l'entrée), <sortie>/rapport.json.
"""
import argparse
import importlib.util
import json
import os
import sys
import time

ICI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(ICI, "cales"))


def charger_parties(chemin, ignorer):
    """GLB -> liste (nom, maillage en coordonnées monde), regroupés par matériau."""
    import trimesh
    scene = trimesh.load(chemin, force="scene")
    groupes = {}
    for nom_noeud in scene.graph.nodes_geometry:
        transfo, nom_geo = scene.graph[nom_noeud]
        g = scene.geometry[nom_geo].copy()
        if not isinstance(g, trimesh.Trimesh) or len(g.faces) == 0:
            continue
        g.apply_transform(transfo)
        mat = getattr(getattr(g.visual, "material", None), "name", None) or nom_geo
        groupes.setdefault(mat, []).append(g)
    parties = []
    for nom, liste in groupes.items():
        if nom in ignorer:
            continue
        m = trimesh.util.concatenate(liste)
        m = trimesh.Trimesh(m.vertices, m.faces, process=True)
        parties.append((nom, m))
    return parties


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--glb", required=True)
    p.add_argument("--sortie", required=True)
    p.add_argument("--poids", required=True, help="dossier des poids VAST-AI/HoloPart")
    p.add_argument("--depot", required=True, help="dossier du code HoloPart")
    p.add_argument("--graine", type=int, default=42)
    p.add_argument("--pas", type=int, default=50)
    p.add_argument("--guidage", type=float, default=3.5)
    p.add_argument("--lot", type=int, default=2, help="parties traitées ensemble sur la carte")
    p.add_argument("--seulement", default="", help="noms de parties à compléter, séparés par des virgules")
    p.add_argument("--ignorer", default="")
    a = p.parse_args()

    sys.path.insert(0, a.depot)
    import numpy as np
    import torch
    import trimesh
    from huggingface_hub import snapshot_download
    from holopart.pipelines.pipeline_holopart import HoloPartPipeline
    spec = importlib.util.spec_from_file_location("inference_holopart", os.path.join(a.depot, "scripts", "inference_holopart.py"))
    ih = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ih)
    # Le script d'origine passe final_octree_depth et post_smooth à l'extraction hiérarchique, qui ne les connaît
    # pas (seule la voie « flash », absente ici, était essayée). On ne garde que ses vrais arguments.
    _hier = ih.hierarchical_extract_geometry

    def _hier_compatible(f, device, bounds=(-1.05, -1.05, -1.05, 1.05, 1.05, 1.05), dense_octree_depth=8,
                         hierarchical_octree_depth=9, **_):
        return _hier(f, device, bounds=bounds, dense_octree_depth=dense_octree_depth,
                     hierarchical_octree_depth=hierarchical_octree_depth)
    ih.hierarchical_extract_geometry = _hier_compatible

    os.makedirs(a.sortie, exist_ok=True)
    if not os.path.isfile(os.path.join(a.poids, "model_index.json")):
        snapshot_download(repo_id="VAST-AI/HoloPart", local_dir=a.poids)

    t0 = time.time()
    ignorer = {x.strip() for x in a.ignorer.split(",") if x.strip()}
    parties = charger_parties(a.glb, ignorer)
    tout = trimesh.util.concatenate([m for _, m in parties])
    lo, hi = tout.bounds
    centre = (lo + hi) / 2
    echelle = (hi - lo).max() / 2 / 0.95      # le tout tient dans [-0.95, 0.95]
    normale = []
    for nom, m in parties:
        m = m.copy()
        m.apply_translation(-centre)
        m.apply_scale(1 / echelle)
        normale.append((nom, m))
    entree = os.path.join(a.sortie, "entree_normalisee.glb")
    sc = trimesh.Scene()
    for nom, m in normale:
        sc.add_geometry(m, node_name=nom, geom_name=nom)
    sc.export(entree)

    pipe = HoloPartPipeline.from_pretrained(a.poids).to("cuda", torch.float16)
    donnees = ih.prepare_data(entree, device="cuda")
    seulement = [x.strip() for x in a.seulement.split(",") if x.strip()]
    if seulement:
        garde = [i for i, n in enumerate(donnees["part_id_list"]) if n in seulement]
        for cle in ("whole_cond", "part_cond", "part_local_cond"):
            donnees[cle] = donnees[cle][garde]
        for cle in ("part_id_list", "part_center_list", "part_scale_list"):
            donnees[cle] = [donnees[cle][i] for i in garde]
    t1 = time.time()
    scene = ih.run_holopart(pipe, batch=donnees, batch_size=a.lot, seed=a.graine,
                            num_inference_steps=a.pas, guidance_scale=a.guidage, use_flash_decoder=False)
    t2 = time.time()

    sortie = trimesh.Scene()
    infos = []
    for nom_geo, g in scene.geometry.items():
        g = g.copy()
        g.apply_scale(echelle)
        g.apply_translation(centre)
        nom = g.metadata.get("name") or nom_geo
        g.visual = trimesh.visual.TextureVisuals(material=trimesh.visual.material.PBRMaterial(
            name=nom, baseColorFactor=[200, 200, 200, 255], metallicFactor=0.0, roughnessFactor=0.8))
        sortie.add_geometry(g, node_name=nom, geom_name=nom)
        infos.append({"nom": nom, "faces": int(len(g.faces))})
    sortie.export(os.path.join(a.sortie, "parties_completes.glb"))
    rapport = {"outil": "HoloPart", "entree": a.glb, "parties": infos, "chargement_s": round(t1 - t0, 1),
               "generation_s": round(t2 - t1, 1), "vram_max_go": round(torch.cuda.max_memory_allocated() / 1e9, 2)}
    with open(os.path.join(a.sortie, "rapport.json"), "w", encoding="utf-8") as f:
        json.dump(rapport, f, ensure_ascii=False, indent=1)
    print(json.dumps({"ok": True, "glb": os.path.join(a.sortie, "parties_completes.glb"), **rapport}, ensure_ascii=False))


if __name__ == "__main__":
    main()
