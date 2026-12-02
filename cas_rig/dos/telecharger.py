"""Téléchargement (révisions figées) pour l'essai des vues de dos avec Qwen-Image-Edit 2511 :
- unsloth/Qwen-Image-Edit-2511-GGUF : Q3_K_M (9,92 Go) ;
- lightx2v/Qwen-Image-Edit-2511-Lightning : LoRA 4 pas (bf16, 0,85 Go) ;
- fal/Qwen-Image-Edit-2511-Multiple-Angles-LoRA (0,3 Go) ;
- Qwen/Qwen-Image-Edit-2511 : SEULEMENT les petits fichiers de configuration (pas de poids). L'encodeur de texte
  (Qwen2.5-VL 7B) et le VAE sont repris du Qwen/Qwen-Image déjà présent sur le PC.
Tout est sous licence Apache 2.0 (vérifié sur les fiches le 01/12)."""
from huggingface_hub import hf_hub_download, snapshot_download

BASE = r"C:\MyGame\essais_ia\local\poids_qwen_edit"
print(hf_hub_download("unsloth/Qwen-Image-Edit-2511-GGUF", "qwen-image-edit-2511-Q3_K_M.gguf",
                      revision="52838251db242ddd8e8d0118de36c71006d7c397", local_dir=BASE + r"\gguf"))
print(hf_hub_download("lightx2v/Qwen-Image-Edit-2511-Lightning", "Qwen-Image-Edit-2511-Lightning-4steps-V1.0-bf16.safetensors",
                      revision="107d238d68b8387e32843d0b4a2e24ceb0d3ad86", local_dir=BASE + r"\lora"))
print(hf_hub_download("fal/Qwen-Image-Edit-2511-Multiple-Angles-LoRA", "qwen-image-edit-2511-multiple-angles-lora.safetensors",
                      revision="e3066224ab74263f4a5b6179cd1a3b0a15577e44", local_dir=BASE + r"\lora"))
print(snapshot_download("Qwen/Qwen-Image-Edit-2511", revision="6f3ccc0b56e431dc6a0c2b2039706d7d26f22cb9",
                        local_dir=BASE + r"\config", allow_patterns=["*.json", "*.txt", "*.jinja", "LICENSE", "README.md"]))
print("FIN")
