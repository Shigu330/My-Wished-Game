"""Bruitage avec Stable Audio Open 1.0 (Stability AI, Stability Community License), format diffusers.
Usage (venv_stableaudio) : travail_bruitage.py demande.json   — {"prompt", "duree", "sortie", "graine", "poids"}
Nettoie le résultat : silence retiré au début et à la fin, fondu court, crête ramenée à -1 dBFS.
Écrit « BRUITAGE OK chemin durée crête » à la fin."""
import json, os, sys, time
import numpy as np
import torch, soundfile as sf
from diffusers import StableAudioPipeline

d = json.load(open(sys.argv[1], encoding="utf-8"))
t0 = time.time()
# Poids : chemin donné par l'Atelier (config.json) ; à défaut, à côté du dossier de l'Atelier (local\poids_stableaudio).
POIDS = d.get("poids") or os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "poids_stableaudio")
pipe = StableAudioPipeline.from_pretrained(POIDS, torch_dtype=torch.float16).to("cuda")
print(f"CHARGEMENT {time.time() - t0:.0f} s", flush=True)
t = time.time()
duree = float(min(max(d.get("duree", 2.0), 0.5), 30.0))
audio = pipe(d["prompt"], negative_prompt="low quality, noise, distortion, music", num_inference_steps=100,
             audio_end_in_s=duree + 0.5, num_waveforms_per_prompt=1,
             generator=torch.Generator("cuda").manual_seed(int(d.get("graine", 0)))).audios[0]
x = audio.T.float().cpu().numpy()  # (échantillons, canaux)
sr = pipe.vae.sampling_rate
# Silence au début et à la fin (seuil -50 dBFS).
niveau = np.abs(x).max(axis=1)
fort = np.nonzero(niveau > 10 ** (-50 / 20))[0]
if len(fort):
    x = x[max(0, fort[0] - int(0.01 * sr)): min(len(x), fort[-1] + int(0.05 * sr))]
x = x[: int(duree * sr)]
f = min(int(0.01 * sr), len(x) // 4)
if f > 0:
    x[:f] *= np.linspace(0, 1, f)[:, None]
    x[-f:] *= np.linspace(1, 0, f)[:, None]
crete = float(np.abs(x).max()) if len(x) else 0.0
if crete > 0:
    x = x * (10 ** (-1 / 20) / crete)
sf.write(d["sortie"], x, sr, subtype="PCM_16")
print(f"BRUITAGE OK {d['sortie']} {len(x) / sr:.2f} s, crête d'origine {20 * np.log10(max(crete, 1e-9)):.1f} dBFS, "
      f"{time.time() - t:.0f} s, VRAM max {torch.cuda.max_memory_reserved() / 2**30:.1f} Go", flush=True)
