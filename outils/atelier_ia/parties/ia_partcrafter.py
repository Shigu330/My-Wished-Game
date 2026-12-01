"""PartCrafter (MIT) : une image -> un modèle 3D déjà découpé en N parties.

Lancé par l'Atelier dans venv_partcrafter, jamais à la main pendant que
l'Atelier tourne (une seule tâche sur la carte).

Différences avec le script d'origine :
- pas de RMBG (licence non libre) : le fond blanc des images de l'Atelier est
  détouré par seuillage, puis l'image recadrée comme PartCrafter l'attend ;
- torch_cluster et diso sont remplacés par les cales de parties/cales ;
- chaque partie reçoit son propre matériau (partie_01, partie_02…), pour la
  vue « Par parties » de l'Atelier.

Sortie : <sortie>/parties.glb, <sortie>/partie_XX.glb, <sortie>/entree.png,
<sortie>/rapport.json.
"""
import argparse
import json
import os
import sys
import time

ICI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(ICI, "cales"))

COULEURS = [(0.85, 0.33, 0.31), (0.30, 0.60, 0.85), (0.40, 0.75, 0.40), (0.95, 0.75, 0.25),
            (0.65, 0.45, 0.80), (0.30, 0.80, 0.80), (0.90, 0.55, 0.75), (0.60, 0.60, 0.60),
            (0.55, 0.40, 0.25), (0.20, 0.35, 0.55), (0.75, 0.85, 0.35), (0.95, 0.60, 0.40),
            (0.45, 0.30, 0.55), (0.25, 0.55, 0.45), (0.85, 0.85, 0.85), (0.35, 0.35, 0.35)]


def detourer(chemin, sortie_png):
    """Image -> RGBA (alpha = sujet) : rembg u2net (Apache 2.0, sur le processeur, comme la chaîne TripoSG),
    puis grandes composantes seulement, trous bouchés. Un simple seuil sur le blanc ne suffit pas : fonds en
    dégradé gris, sol dessiné, sujets blancs (hermine)."""
    import numpy as np
    from PIL import Image
    from rembg import new_session, remove
    from scipy import ndimage
    img = Image.open(chemin).convert("RGBA")
    a = np.asarray(img).astype(np.float32)
    if a[..., 3].min() < 250:          # déjà détourée
        img.save(sortie_png)
        return sortie_png
    rgb = a[..., :3]
    alpha = np.asarray(remove(img.convert("RGB"), session=new_session("u2net", providers=["CPUExecutionProvider"])))[..., 3]
    u2 = alpha > 40
    # u2net rate parfois les formes fines et colorées (grands bois dorés) : on y ajoute les pixels nettement
    # colorés par rapport au fond (fond = plan ajusté sur les bords de l'image, pour suivre le dégradé), à
    # condition qu'ils touchent le sujet trouvé par u2net. Les ombres grises (peu saturées) restent dehors.
    h, w = rgb.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    bord = np.zeros((h, w), bool)
    bord[:8], bord[-8:], bord[:, :8], bord[:, -8:] = True, True, True, True
    X = np.stack([xx[bord], yy[bord], np.ones(bord.sum())], 1).astype(np.float32)
    fond = np.zeros_like(rgb)
    for c in range(3):
        coef = np.linalg.lstsq(X, rgb[..., c][bord], rcond=None)[0]
        fond[..., c] = coef[0] * xx + coef[1] * yy + coef[2]
    ecart = np.abs(rgb - fond).max(-1)
    chroma = rgb.max(-1) - rgb.min(-1)
    couleur = (ecart > 35) & ((chroma > 30) | (ecart > 90))
    union = u2 | couleur
    et_u, n_u = ndimage.label(union)
    touche = np.unique(et_u[u2])
    masque = np.isin(et_u, touche[touche > 0])
    masque = ndimage.binary_opening(masque, iterations=1)
    etiq, n = ndimage.label(masque)
    if n > 1:
        tailles = ndimage.sum(masque, etiq, range(1, n + 1))
        garde = [i + 1 for i, t in enumerate(tailles) if t >= 0.005 * tailles.max()]
        masque = np.isin(etiq, garde)
    trous = ndimage.binary_fill_holes(masque) & ~masque   # seulement les petits trous (pas le fond entre les bois)
    et_t, n_t = ndimage.label(trous)
    if n_t:
        tt = ndimage.sum(trous, et_t, range(1, n_t + 1))
        masque |= np.isin(et_t, [i + 1 for i, t in enumerate(tt) if t < 0.001 * h * w])
    out = np.dstack([rgb, masque.astype(np.float32) * 255.0]).astype(np.uint8)
    Image.fromarray(out, "RGBA").save(sortie_png)
    return sortie_png


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--image", required=True)
    p.add_argument("--parties", type=int, default=6)
    p.add_argument("--sortie", required=True)
    p.add_argument("--poids", required=True, help="dossier des poids wgsxm/PartCrafter")
    p.add_argument("--depot", required=True, help="dossier du code PartCrafter")
    p.add_argument("--graine", type=int, default=0)
    p.add_argument("--pas", type=int, default=50)
    p.add_argument("--guidage", type=float, default=7.0)
    p.add_argument("--jetons", type=int, default=1024)
    a = p.parse_args()
    assert 1 <= a.parties <= 16, "PartCrafter : 1 à 16 parties"

    sys.path.insert(0, a.depot)
    import numpy as np
    import torch
    import trimesh
    from huggingface_hub import snapshot_download
    from src.pipelines.pipeline_partcrafter import PartCrafterPipeline
    from src.utils.image_utils import prepare_image

    os.makedirs(a.sortie, exist_ok=True)
    if not os.path.isfile(os.path.join(a.poids, "model_index.json")):
        snapshot_download(repo_id="wgsxm/PartCrafter", local_dir=a.poids)

    t0 = time.time()
    rgba = detourer(a.image, os.path.join(a.sortie, "entree_rgba.png"))
    img = prepare_image(rgba, bg_color=np.array([1.0, 1.0, 1.0]), rmbg_net=None)
    img.save(os.path.join(a.sortie, "entree.png"))

    pipe = PartCrafterPipeline.from_pretrained(a.poids).to("cuda", torch.float16)
    t1 = time.time()
    with torch.no_grad():
        maillages = pipe(
            image=[img] * a.parties,
            attention_kwargs={"num_parts": a.parties},
            num_tokens=a.jetons,
            generator=torch.Generator(device="cuda").manual_seed(a.graine),
            num_inference_steps=a.pas,
            guidance_scale=a.guidage,
            max_num_expanded_coords=int(1e9),
            use_flash_decoder=False,
        ).meshes
    t2 = time.time()

    scene = trimesh.Scene()
    infos = []
    for i, m in enumerate(maillages):
        nom = f"partie_{i + 1:02d}"
        if m is None or len(m.faces) == 0:
            infos.append({"nom": nom, "vide": True})
            continue
        c = COULEURS[i % len(COULEURS)]
        m.visual = trimesh.visual.TextureVisuals(material=trimesh.visual.material.PBRMaterial(
            name=nom, baseColorFactor=[int(c[0] * 255), int(c[1] * 255), int(c[2] * 255), 255],
            metallicFactor=0.0, roughnessFactor=0.8))
        m.export(os.path.join(a.sortie, f"{nom}.glb"))
        scene.add_geometry(m, node_name=nom, geom_name=nom)
        lo, hi = m.bounds
        infos.append({"nom": nom, "faces": int(len(m.faces)), "centre": ((lo + hi) / 2).round(3).tolist(),
                      "taille": (hi - lo).round(3).tolist()})
    scene.export(os.path.join(a.sortie, "parties.glb"))
    rapport = {"outil": "PartCrafter", "image": a.image, "parties_demandees": a.parties, "graine": a.graine,
               "pas": a.pas, "parties": infos, "chargement_s": round(t1 - t0, 1), "generation_s": round(t2 - t1, 1),
               "vram_max_go": round(torch.cuda.max_memory_allocated() / 1e9, 2)}
    with open(os.path.join(a.sortie, "rapport.json"), "w", encoding="utf-8") as f:
        json.dump(rapport, f, ensure_ascii=False, indent=1)
    print(json.dumps({"ok": True, "glb": os.path.join(a.sortie, "parties.glb"), **rapport}, ensure_ascii=False))


if __name__ == "__main__":
    main()
