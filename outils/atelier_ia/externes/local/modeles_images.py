"""Modèles d'images locaux, chargés de la même façon partout (lot_images.py…).
charger(nom) -> gen(prompt, negatif, largeur, hauteur, graine) -> PIL.Image
Noms : qwen_lightning (défaut : Qwen-Image GGUF Q5_K_M + LoRA Lightning 8 étapes), qwen (30 étapes),
flux (FLUX.1-schnell GGUF Q5_K_S, 4 étapes), zimage (Z-Image-Turbo GGUF Q8_0, 9 étapes).
Tous sous licence Apache 2.0. Le prompt négatif n'est utilisé que par Qwen (FLUX et Z-Image turbo l'ignorent)."""
import os, re
import torch
from huggingface_hub import hf_hub_download, snapshot_download

CACHE = r"C:\MyGame\essais_ia\local\modeles_hf"
JETON = r"C:\MyGame\essais_ia\hf_token.txt"
MODELES = ("qwen_lightning", "qwen", "flux", "zimage")
NOMS = {
    "qwen_lightning": "Qwen-Image GGUF Q5_K_M + LoRA Lightning 8 étapes (Apache 2.0)",
    "qwen": "Qwen-Image GGUF Q5_K_M, 30 étapes (Apache 2.0)",
    "flux": "FLUX.1-schnell GGUF Q5_K_S (Apache 2.0)",
    "zimage": "Z-Image-Turbo GGUF Q8_0 (Apache 2.0)",
}
# Qwen-Image prend « icon » au pied de la lettre (cadre d'appli arrondi, silhouette de personnage) :
# pour lui, les styles d'icônes perdent ce mot, gagnent un fond uni explicite et un prompt négatif.
QWEN_ICONE_AJOUT = "flat plain background, no frame, no border, no character"
QWEN_ICONE_NEGATIF = ("frame, border, rounded square, app icon, button, UI frame, badge, character, person, "
                      "silhouette, face, hands, text, letters, watermark")
# Illustrations : pas de prompt négatif (il double le temps ; « no text, no logo, no frame » est déjà dans les styles).
QWEN_ILLUSTRATION_NEGATIF = ""


def _jeton():
    return open(JETON, encoding="utf-8-sig").read().strip() if os.path.exists(JETON) else None


def adapter_prompt(modele, prompt):
    """Prompt et prompt négatif adaptés au modèle (seul Qwen est modifié)."""
    if not modele.startswith("qwen"):
        return prompt, ""
    if re.search(r"\bicons?\b", prompt, re.I):
        p = re.sub(r"\s*\bicons?\b", "", prompt, flags=re.I)
        # « skill » et « silhouette » lui font dessiner un personnage en ombre chinoise derrière le motif.
        p = re.sub(r"\bskill\b", "magic symbol", p, flags=re.I)
        p = re.sub(r"(clean )?readable silhouette", "clean readable shape", p, flags=re.I)
        p = re.sub(r"\s+,", ",", p).strip(" ,")
        return p + ", " + QWEN_ICONE_AJOUT, QWEN_ICONE_NEGATIF
    return prompt, QWEN_ILLUSTRATION_NEGATIF


def charger(modele="qwen_lightning"):
    if modele not in MODELES:
        raise ValueError(f"Modèle inconnu : {modele} (choix : {', '.join(MODELES)})")
    if modele == "flux":
        return _flux()
    if modele == "zimage":
        return _zimage()
    return _qwen(lightning=(modele == "qwen_lightning"))


def _placer(p):
    """Réglage automatique selon la carte (variable ATELIER_PROFIL_VRAM posée par l'Atelier, noyau/materiel.py) :
    « grande » (20 Go et plus) = tout sur la carte, plus rapide ; sinon déchargement vers la mémoire vive."""
    if os.environ.get("ATELIER_PROFIL_VRAM") == "grande":
        p.to("cuda")
    else:
        p.enable_model_cpu_offload()


def _flux():
    from diffusers import FluxPipeline, FluxTransformer2DModel, GGUFQuantizationConfig
    tok = _jeton()
    tr = FluxTransformer2DModel.from_single_file(
        hf_hub_download("city96/FLUX.1-schnell-gguf", "flux1-schnell-Q5_K_S.gguf", cache_dir=CACHE, token=tok),
        quantization_config=GGUFQuantizationConfig(compute_dtype=torch.bfloat16),
        config="black-forest-labs/FLUX.1-schnell", subfolder="transformer", torch_dtype=torch.bfloat16, token=tok)
    p = FluxPipeline.from_pretrained("black-forest-labs/FLUX.1-schnell", transformer=tr,
                                     torch_dtype=torch.bfloat16, cache_dir=CACHE, token=tok)
    _placer(p)
    return lambda pr, neg, w, h, g: p(pr, num_inference_steps=4, guidance_scale=0.0, height=h, width=w,
                                      max_sequence_length=256, generator=torch.Generator("cpu").manual_seed(g)).images[0]


def _zimage():
    from diffusers import ZImagePipeline, ZImageTransformer2DModel, GGUFQuantizationConfig
    dossier = snapshot_download("Tongyi-MAI/Z-Image-Turbo", cache_dir=CACHE, local_files_only=True,
                                ignore_patterns=["transformer/*.safetensors", "assets/*", "*.pdf"])
    gguf = hf_hub_download("unsloth/Z-Image-Turbo-GGUF", "z-image-turbo-Q8_0.gguf", cache_dir=CACHE,
                           local_files_only=True)
    tr = ZImageTransformer2DModel.from_single_file(
        gguf, quantization_config=GGUFQuantizationConfig(compute_dtype=torch.bfloat16),
        config=dossier, subfolder="transformer", torch_dtype=torch.bfloat16)
    p = ZImagePipeline.from_pretrained(dossier, transformer=tr, torch_dtype=torch.bfloat16)
    _placer(p)
    return lambda pr, neg, w, h, g: p(prompt=pr, num_inference_steps=9, guidance_scale=0.0, height=h, width=w,
                                      generator=torch.Generator("cpu").manual_seed(g)).images[0]


def _qwen(lightning):
    """Transformer 20 B (GGUF ~14 Go) passé sur la carte bloc par bloc ; encodeur de texte Qwen2.5-VL 7B gardé en
    float8 (~8 Go de RAM) et monté sur la carte seulement le temps de lire un prompt (résultats mis en cache)."""
    from diffusers import QwenImagePipeline, QwenImageTransformer2DModel, GGUFQuantizationConfig
    from diffusers.hooks import apply_layerwise_casting
    dossier = snapshot_download("Qwen/Qwen-Image", cache_dir=CACHE, local_files_only=True,
                                ignore_patterns=["transformer/*.safetensors", "assets/*", "*.png", "*.jpg"])
    gguf = hf_hub_download("city96/Qwen-Image-gguf", "qwen-image-Q5_K_M.gguf", cache_dir=CACHE, local_files_only=True)
    p = QwenImagePipeline.from_pretrained(dossier, transformer=None, torch_dtype=torch.bfloat16)
    apply_layerwise_casting(p.text_encoder, storage_dtype=torch.float8_e4m3fn, compute_dtype=torch.bfloat16,
                            skip_modules_pattern=("norm", "embed", "visual", "lm_head", "rotary"))
    tr = QwenImageTransformer2DModel.from_single_file(
        gguf, quantization_config=GGUFQuantizationConfig(compute_dtype=torch.bfloat16),
        config=dossier, subfolder="transformer", torch_dtype=torch.bfloat16)
    p.register_modules(transformer=tr)
    if lightning:
        p.load_lora_weights(hf_hub_download("lightx2v/Qwen-Image-Lightning",
                                            "Qwen-Image-Lightning-8steps-V2.0-bf16.safetensors",
                                            cache_dir=CACHE, local_files_only=True))
    # Copies vers la carte en parallèle du calcul (use_stream) : mesuré le 02/12, la carte attendait ses poids la
    # moitié du temps (50 % d'utilisation). Réglables pour la mesure (installateursitesseench_qwen.py).
    tr.enable_group_offload(onload_device=torch.device("cuda"), offload_device=torch.device("cpu"),
                            offload_type="block_level",
                            num_blocks_per_group=int(os.environ.get("QWEN_BLOCS_GROUPE", "1")),
                            use_stream=os.environ.get("QWEN_FLUX_PARALLELE", "0") == "1")
    p.vae.to("cuda")
    cache = {}

    def encoder(texte):
        if texte not in cache:
            p.text_encoder.to("cuda")
            try:
                with torch.no_grad():
                    e, m = p.encode_prompt(prompt=texte, device="cuda")
                cache[texte] = (e.cpu(), m.cpu() if m is not None else None)
            finally:
                p.text_encoder.to("cpu")
                torch.cuda.empty_cache()
        return cache[texte]

    pas, cfg_negatif = (8, 2.5) if lightning else (30, 4.0)

    retouches = {}

    def retoucheur(masque):
        """Image-à-image (sans masque) ou retouche d'une zone (avec masque), sur les MÊMES modules que le pipeline
        principal, déjà chargés. Pas de from_pipe : il finit par `.to(dtype=float32)` sur tous les modules (essai du
        02/12 : 26 Go demandés à une carte de 12 Go, l'encodeur float8 et le transformer GGUF repassés en float32)."""
        from diffusers import QwenImageImg2ImgPipeline, QwenImageInpaintPipeline
        cls = QwenImageInpaintPipeline if masque else QwenImageImg2ImgPipeline
        if cls not in retouches:
            retouches[cls] = cls(scheduler=p.scheduler, vae=p.vae, text_encoder=p.text_encoder, tokenizer=p.tokenizer,
                                 transformer=p.transformer)
        return retouches[cls]

    def encodage_en_boucle(pipe):
        """Pendant une image-à-image « en rouleau », l'image source est encodée entourée d'elle-même (64 px pris du
        bord opposé, de chaque côté), puis le bord de l'encodage est retiré. Sans cela, les bords de l'encodage (le
        VAE les calcule contre du vide) passaient au milieu de l'image en tournant : fines lignes en grille sur les
        textures CC0 repeintes du 02/12."""
        brut = type(pipe)._encode_vae_image

        def encoder_vae(image, generator):
            m = 64
            image = torch.cat([image[..., -m:], image, image[..., :m]], dim=-1)
            image = torch.cat([image[..., -m:, :], image, image[..., :m, :]], dim=-2)
            q = m // 8
            return brut(pipe, image, generator)[..., q:-q, q:-q]
        return encoder_vae

    def rouleau(w, h, g):
        """Texture répétable dès la génération (02/12) : après chaque pas, l'image latente est décalée d'un bout pris
        au hasard, en la faisant tourner sur elle-même (ce qui sort d'un côté rentre de l'autre). La couture entre
        le bord droit et le bord gauche passe ainsi chaque fois ailleurs, au milieu de l'image, où le modèle la
        répare comme le reste : à la fin, l'image se raccorde d'un bord à l'autre sans fondu ni retouche."""
        gh, gw = h // 16, w // 16  # grille des jetons (latent 8×, jetons de 2×2)
        hasard = torch.Generator("cpu").manual_seed(int(g) + 1)

        def pas(pipe, i, t, kw):
            lat = kw["latents"]
            b, n, c = lat.shape
            dy = int(torch.randint(0, gh, (1,), generator=hasard))
            dx = int(torch.randint(0, gw, (1,), generator=hasard))
            kw["latents"] = lat.view(b, gh, gw, c).roll((dy, dx), (1, 2)).reshape(b, n, c)
            return kw
        return pas

    def gen(pr, neg, w, h, g, retouche=None):
        """`retouche` : {image (PIL), force (0-1), masque (PIL, blanc = à refaire ; facultatif), repetable (bool :
        texture qui se raccorde d'un bord à l'autre, voir rouleau)}."""
        e, m = encoder(pr)
        kw = dict(prompt_embeds=e.cuda(), prompt_embeds_mask=m.cuda() if m is not None else None,
                  num_inference_steps=pas, true_cfg_scale=1.0, height=h, width=w,
                  generator=torch.Generator("cpu").manual_seed(g))
        if neg:
            ne, nm = encoder(neg)
            kw.update(true_cfg_scale=cfg_negatif, negative_prompt_embeds=ne.cuda(),
                      negative_prompt_embeds_mask=nm.cuda() if nm is not None else None)
        if retouche and retouche.get("repetable"):
            kw.update(callback_on_step_end=rouleau(w, h, g), callback_on_step_end_tensor_inputs=["latents"])
        if retouche and retouche.get("image") is not None:
            masque = retouche.get("masque")
            kw.update(image=retouche["image"].convert("RGB").resize((w, h)), strength=float(retouche.get("force", 0.6)))
            if masque is not None:
                kw["mask_image"] = masque.convert("L").resize((w, h))
            r = retoucheur(masque is not None)
            if retouche.get("repetable") and masque is None:
                r._encode_vae_image = encodage_en_boucle(r)
            try:
                with torch.no_grad():
                    return r(**kw).images[0]
            finally:
                r.__dict__.pop("_encode_vae_image", None)
        return p(**kw).images[0]
    return gen
