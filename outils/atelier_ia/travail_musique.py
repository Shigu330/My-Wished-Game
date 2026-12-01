"""Musique avec ACE-Step v1 3.5B (Apache 2.0), instrumentale.
Usage (venv_acestep) : travail_musique.py demande.json   — {"prompt", "duree", "bouclable", "sortie", "graine"}
Bouclable : on génère 4 s de plus, puis la fin est fondue dans le début (fondu enchaîné de 3 s) pour que la boucle
ne s'entende pas. Écrit « MUSIQUE OK chemin durée crête » à la fin."""
import json, os, sys, time, tempfile
import numpy as np
import soundfile as sf
import torch

# Dépôt ACE-Step : chemin donné par l'Atelier (config.json) ; à défaut, à côté du dossier de l'Atelier (local\ace-step).
with open(sys.argv[1], encoding="utf-8") as _f:
    d = json.load(_f)
DEPOT = d.get("depot") or os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "ace-step")
sys.path.insert(0, DEPOT)
import torchaudio


def _sauver(chemin, wav, sample_rate=48000, format=None, **_):
    """torchaudio 2.11 enregistre via torchcodec (qui demande FFmpeg) : on écrit le WAV avec soundfile."""
    x = wav.detach().float().cpu().numpy()
    sf.write(str(chemin), x.T if x.ndim == 2 else x, sample_rate, subtype="PCM_16")


torchaudio.save = _sauver
from acestep.pipeline_ace_step import ACEStepPipeline  # noqa: E402

duree = float(min(max(d.get("duree", 60), 10), 240))
boucle = bool(d.get("bouclable", True))
t0 = time.time()
pipe = ACEStepPipeline(checkpoint_dir=os.path.join(DEPOT, "checkpoints"), dtype="bfloat16",
                       cpu_offload=True, overlapped_decode=True)
tmp = os.path.join(tempfile.mkdtemp(), "brut.wav")
t = time.time()
pipe(format="wav", audio_duration=duree + (4.0 if boucle else 0.0), prompt=d["prompt"], lyrics="[instrumental]",
     infer_step=60, guidance_scale=15.0, manual_seeds=[int(d.get("graine", 0))], save_path=tmp)
fichiers = [os.path.join(os.path.dirname(tmp), f) for f in os.listdir(os.path.dirname(tmp)) if f.endswith(".wav")]
x, sr = sf.read(fichiers[0], always_2d=True)
if boucle:
    n = int(3.0 * sr)
    corps, queue = x[:-n], x[-n:]
    rampe = np.linspace(0, 1, n)[:, None]
    corps[:n] = corps[:n] * rampe + queue * (1 - rampe)  # la fin se fond dans le début : boucle sans couture
    x = corps
else:
    f = int(1.5 * sr)
    x[-f:] *= np.linspace(1, 0, f)[:, None]
crete = float(np.abs(x).max())
if crete > 10 ** (-1 / 20):
    x = x * (10 ** (-1 / 20) / crete)
sf.write(d["sortie"], x, sr, subtype="PCM_16")
print(f"MUSIQUE OK {d['sortie']} {len(x) / sr:.1f} s, crête d'origine {20 * np.log10(max(crete, 1e-9)):.1f} dBFS, "
      f"chargement {t - t0:.0f} s + génération {time.time() - t:.0f} s, "
      f"VRAM max {torch.cuda.max_memory_reserved() / 2**30:.1f} Go", flush=True)
