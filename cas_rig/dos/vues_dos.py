"""Essai : 5 vues (dos, côtés, trois-quarts arrière) d'un animal, à partir de l'image lue par SPAR3D, avec
Qwen-Image-Edit 2511 (GGUF Q3_K_M, unsloth) + LoRA Lightning 4 pas + LoRA Multiple-Angles (force 0,9).
Encodeur de texte et VAE repris de Qwen/Qwen-Image déjà sur le PC. Déchargement sur le processeur
(enable_model_cpu_offload) : la carte ne garde que le morceau qui calcule.

Usage (venv_qwen_edit) : python vues_dos.py image_entree.png dossier_sortie [graine]
Sortie : <dossier>/<vue>.png (1024 px, fond blanc) et <dossier>/mesures.json (temps et mémoire par vue).
Pose le verrou de la carte (generation_en_cours.lock) pendant l'essai : la file de l'Atelier attend."""
import json, os, sys, time
import torch
from PIL import Image

BASE = r"C:\MyGame\essais_ia\local\poids_qwen_edit"
QWEN_IMAGE = r"C:\MyGame\essais_ia\local\modeles_hf\models--Qwen--Qwen-Image\snapshots\75e0b4be04f60ec59a75f475837eced720f823b6"
VERROU = r"C:\MyGame\essais_ia\generation_en_cours.lock"
VUES = {
    "dos": "<sks> back view eye-level shot medium shot",
    "cote_gauche": "<sks> left side view eye-level shot medium shot",
    "cote_droit": "<sks> right side view eye-level shot medium shot",
    "trois_quarts_arriere_gauche": "<sks> back-left quarter view eye-level shot medium shot",
    "trois_quarts_arriere_droit": "<sks> back-right quarter view eye-level shot medium shot",
}
SUFFIXE = ", same animal, same colors and markings, plain pure white background"


def sur_blanc(chemin, taille=1024):
    im = Image.open(chemin).convert("RGBA")
    fond = Image.new("RGBA", im.size, (255, 255, 255, 255))
    im = Image.alpha_composite(fond, im).convert("RGB")
    w, h = im.size
    c = max(w, h)
    carre = Image.new("RGB", (c, c), (255, 255, 255))
    carre.paste(im, ((c - w) // 2, (c - h) // 2))
    return carre.resize((taille, taille), Image.LANCZOS)


def main():
    entree, sortie = sys.argv[1], sys.argv[2]
    graine = int(sys.argv[3]) if len(sys.argv) > 3 else 7
    os.makedirs(sortie, exist_ok=True)
    from diffusers import QwenImageEditPlusPipeline, QwenImageTransformer2DModel, GGUFQuantizationConfig, AutoencoderKLQwenImage
    from transformers import Qwen2_5_VLForConditionalGeneration
    open(VERROU, "w").close()
    mesures = {"entree": entree, "graine": graine, "vues": {}}
    try:
        t0 = time.time()
        transformer = QwenImageTransformer2DModel.from_single_file(
            os.path.join(BASE, "gguf", "qwen-image-edit-2511-Q3_K_M.gguf"),
            quantization_config=GGUFQuantizationConfig(compute_dtype=torch.bfloat16),
            config=os.path.join(BASE, "config"), subfolder="transformer", torch_dtype=torch.bfloat16)
        text_encoder = Qwen2_5_VLForConditionalGeneration.from_pretrained(
            os.path.join(QWEN_IMAGE, "text_encoder"), torch_dtype=torch.bfloat16)
        vae = AutoencoderKLQwenImage.from_pretrained(os.path.join(QWEN_IMAGE, "vae"), torch_dtype=torch.bfloat16)
        pipe = QwenImageEditPlusPipeline.from_pretrained(os.path.join(BASE, "config"), transformer=transformer,
                                                         text_encoder=text_encoder, vae=vae, torch_dtype=torch.bfloat16)
        pipe.load_lora_weights(os.path.join(BASE, "lora"), weight_name="Qwen-Image-Edit-2511-Lightning-4steps-V1.0-bf16.safetensors",
                               adapter_name="lightning")
        pipe.load_lora_weights(os.path.join(BASE, "lora"), weight_name="qwen-image-edit-2511-multiple-angles-lora.safetensors",
                               adapter_name="angles")
        pipe.set_adapters(["lightning", "angles"], adapter_weights=[1.0, 0.9])
        pipe.enable_model_cpu_offload()
        mesures["chargement_s"] = round(time.time() - t0, 1)
        image = sur_blanc(entree)
        image.save(os.path.join(sortie, "entree_1024.png"))
        for nom, consigne in VUES.items():
            torch.cuda.reset_peak_memory_stats()
            t = time.time()
            out = pipe(image=[image], prompt=consigne + SUFFIXE, negative_prompt=" ", num_inference_steps=4,
                       true_cfg_scale=1.0, guidance_scale=1.0, height=1024, width=1024,
                       generator=torch.Generator("cpu").manual_seed(graine)).images[0]
            out.save(os.path.join(sortie, nom + ".png"))
            mesures["vues"][nom] = {"secondes": round(time.time() - t, 1),
                                    "vram_max_go": round(torch.cuda.max_memory_allocated() / 1e9, 2),
                                    "consigne": consigne + SUFFIXE}
            print("VUE", nom, mesures["vues"][nom], flush=True)
    finally:
        if os.path.exists(VERROU):
            os.remove(VERROU)
        json.dump(mesures, open(os.path.join(sortie, "mesures.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("FIN", json.dumps(mesures, ensure_ascii=False))


if __name__ == "__main__":
    main()

