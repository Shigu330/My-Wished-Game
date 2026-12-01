"""TripoSG en série : le modèle (et rembg) n'est chargé qu'une fois pour toute la liste.
Usage (venv_triposg) : lancer_triposg_lot.py lot.json   — lot = [{"id", "image", "sortie"}]
Écrit « TRIPOSG OK id … » ou « TRIPOSG ECHEC id : … » par sujet. Ne pose pas de verrou (l'appelant le fait)."""
import os, sys, json, time, traceback
import numpy as np

ICI = os.path.join(os.path.dirname(os.path.abspath(__file__)), "triposg")
sys.path.insert(0, ICI)
sys.path.insert(0, os.path.join(ICI, "scripts"))
import torch, trimesh, pymeshlab
from PIL import Image
from rembg import remove, new_session
from triposg.pipelines.pipeline_triposg import TripoSGPipeline
from image_process import prepare_image

lot = json.load(open(sys.argv[1], encoding="utf-8"))
faces = 60000
t0 = time.time()
session = new_session("u2net")
pipe = TripoSGPipeline.from_pretrained(os.path.join(ICI, "pretrained_weights", "TripoSG")).to("cuda", torch.float16)
print(f"CHARGEMENT {time.time() - t0:.0f} s", flush=True)
for s in lot:
    try:
        t = time.time()
        rgba = remove(Image.open(s["image"]).convert("RGB"), session=session)
        tmp = s["sortie"] + ".rgba.png"
        os.makedirs(os.path.dirname(tmp), exist_ok=True)
        rgba.save(tmp)
        entree = prepare_image(tmp, bg_color=np.array([1.0, 1.0, 1.0]), rmbg_net=None)
        out = pipe(image=entree, generator=torch.Generator(device=pipe.device).manual_seed(42),
                   num_inference_steps=50, guidance_scale=7.0, use_flash_decoder=False).samples[0]
        m = trimesh.Trimesh(out[0].astype(np.float32), np.ascontiguousarray(out[1]))
        if len(m.faces) > faces:
            ms = pymeshlab.MeshSet()
            ms.add_mesh(pymeshlab.Mesh(vertex_matrix=m.vertices, face_matrix=m.faces))
            ms.meshing_merge_close_vertices()
            ms.meshing_decimation_quadric_edge_collapse(targetfacenum=faces)
            r = ms.current_mesh()
            m = trimesh.Trimesh(r.vertex_matrix(), r.face_matrix())
        m.export(s["sortie"])
        print(f"TRIPOSG OK {s['id']} {len(m.faces)} faces, {time.time() - t:.0f} s, "
              f"VRAM max {torch.cuda.max_memory_reserved() / 2**30:.1f} Go", flush=True)
    except Exception as e:
        traceback.print_exc()
        print(f"TRIPOSG ECHEC {s['id']} : {type(e).__name__} {e}", flush=True)
