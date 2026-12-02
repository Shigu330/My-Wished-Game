"""Version accélérée de vues_dos.py (même modèle, mêmes LoRA, mêmes consignes) :
1) les 5 consignes (avec l'image) sont encodées d'abord, l'encodeur Qwen2.5-VL 7B passant couche par couche
   sur la carte (enable_sequential_cpu_offload : il ne tient pas entier dans 12 Go) ;
2) l'encodeur est ensuite libéré complètement ;
3) le transformer Q3_K_M et le VAE (en tuiles) restent entiers sur la carte, sans aller-retour ;
4) le pipeline est appelé avec prompt_embeds et prompt_embeds_mask.
Si la carte déborde en 1024 px, on recommence en 768 px.

Usage (venv_qwen_edit) : python vues_dos_rapide.py image_entree.png dossier_sortie [graine] [taille]"""
import gc, json, os, sys, time
import torch

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from vues_dos import BASE, QWEN_IMAGE, VERROU, VUES, SUFFIXE, sur_blanc


def main():
    entree, sortie = sys.argv[1], sys.argv[2]
    graine = int(sys.argv[3]) if len(sys.argv) > 3 else 7
    tailles = [int(sys.argv[4])] if len(sys.argv) > 4 else [1024, 768]
    seules = [v for v in os.environ.get("VUES_SEULES", "").split(",") if v]
    if seules:  # par exemple VUES_SEULES=dos : une seule vue
        for v in list(VUES):
            if v not in seules:
                del VUES[v]
    os.makedirs(sortie, exist_ok=True)
    from diffusers import QwenImageEditPlusPipeline, QwenImageTransformer2DModel, GGUFQuantizationConfig, AutoencoderKLQwenImage
    from transformers import Qwen2_5_VLForConditionalGeneration
    open(VERROU, "w").close()
    mesures = {"entree": entree, "graine": graine, "methode": "rapide (encodage d'abord, transformer entier sur la carte)",
               "vues": {}}
    try:
        t0 = time.time()
        text_encoder = Qwen2_5_VLForConditionalGeneration.from_pretrained(os.path.join(QWEN_IMAGE, "text_encoder"),
                                                                           torch_dtype=torch.bfloat16)
        vae = AutoencoderKLQwenImage.from_pretrained(os.path.join(QWEN_IMAGE, "vae"), torch_dtype=torch.bfloat16)
        pipe = QwenImageEditPlusPipeline.from_pretrained(os.path.join(BASE, "config"), transformer=None,
                                                         text_encoder=text_encoder, vae=vae, torch_dtype=torch.bfloat16)
        pipe.enable_sequential_cpu_offload()
        image_1024 = sur_blanc(entree, 1024)
        image_1024.save(os.path.join(sortie, "entree_1024.png"))
        embeds = {}
        torch.cuda.reset_peak_memory_stats()
        te = time.time()
        with torch.no_grad():
            for nom, consigne in VUES.items():
                pe, pm = pipe.encode_prompt(prompt=consigne + SUFFIXE, image=[image_1024], device="cuda",
                                            num_images_per_prompt=1)
                embeds[nom] = (pe.to("cpu"), pm.to("cpu") if pm is not None else None)
        mesures["encodage_s"] = round(time.time() - te, 1)
        mesures["encodage_vram_max_go"] = round(torch.cuda.max_memory_allocated() / 1e9, 2)
        # L'encodeur part complètement.
        pipe.remove_all_hooks()
        del pipe, text_encoder
        gc.collect()
        torch.cuda.empty_cache()
        transformer = QwenImageTransformer2DModel.from_single_file(
            os.path.join(BASE, "gguf", "qwen-image-edit-2511-Q3_K_M.gguf"),
            quantization_config=GGUFQuantizationConfig(compute_dtype=torch.bfloat16),
            config=os.path.join(BASE, "config"), subfolder="transformer", torch_dtype=torch.bfloat16)
        pipe = QwenImageEditPlusPipeline.from_pretrained(os.path.join(BASE, "config"), transformer=transformer,
                                                         text_encoder=None, vae=vae, torch_dtype=torch.bfloat16)
        pipe.load_lora_weights(os.path.join(BASE, "lora"), weight_name="Qwen-Image-Edit-2511-Lightning-4steps-V1.0-bf16.safetensors",
                               adapter_name="lightning")
        pipe.load_lora_weights(os.path.join(BASE, "lora"), weight_name="qwen-image-edit-2511-multiple-angles-lora.safetensors",
                               adapter_name="angles")
        pipe.set_adapters(["lightning", "angles"], adapter_weights=[1.0, 0.9])
        pipe.to("cuda")
        pipe.vae.enable_tiling()
        mesures["chargement_s"] = round(time.time() - t0, 1)
        for taille in tailles:
            image = sur_blanc(entree, taille)
            try:
                for nom in VUES:
                    pe, pm = embeds[nom]
                    torch.cuda.reset_peak_memory_stats()
                    t = time.time()
                    out = pipe(image=[image], prompt_embeds=pe.to("cuda"),
                               prompt_embeds_mask=pm.to("cuda") if pm is not None else None,
                               num_inference_steps=4, true_cfg_scale=1.0, height=taille, width=taille,
                               generator=torch.Generator("cpu").manual_seed(graine)).images[0]
                    out.save(os.path.join(sortie, nom + ".png"))
                    mesures["vues"][nom] = {"taille": taille, "consigne": VUES[nom] + SUFFIXE, "secondes": round(time.time() - t, 1),
                                            "vram_max_go": round(torch.cuda.max_memory_allocated() / 1e9, 2)}
                    print("VUE", nom, mesures["vues"][nom], flush=True)
                break
            except torch.cuda.OutOfMemoryError:
                mesures.setdefault("debordements", []).append(taille)
                print("DEBORDEMENT", taille, flush=True)
                mesures["vues"] = {}
                gc.collect()
                torch.cuda.empty_cache()
    finally:
        if os.path.exists(VERROU):
            os.remove(VERROU)
        json.dump(mesures, open(os.path.join(sortie, "mesures.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("FIN", json.dumps(mesures, ensure_ascii=False))


if __name__ == "__main__":
    main()
