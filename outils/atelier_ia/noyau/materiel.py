"""Matériel du PC : mémoire de la carte graphique (nvidia-smi), et réglage automatique qui en découle.

Profils :
  « grande »  (20 Go et plus) : modèles d'image entièrement sur la carte (plus rapide) ;
  « moyenne » (11 à 20 Go)    : déchargement vers la mémoire vive pour les gros modèles (réglage actuel, 12 Go) ;
  « petite »  (moins de 11 Go): pareil, et les modèles du registre qui demandent plus que la carte sont signalés.
Le profil est transmis aux programmes lancés par l'Atelier par la variable d'environnement ATELIER_PROFIL_VRAM."""
import os
import subprocess

_cache = {}


def vram_go():
    if "vram" not in _cache:
        try:
            out = subprocess.run(["nvidia-smi", "--query-gpu=memory.total", "--format=csv,noheader,nounits"],
                                 capture_output=True, text=True, timeout=15, creationflags=0x08000000).stdout
            _cache["vram"] = round(int(out.strip().splitlines()[0]) / 1024, 1)
        except Exception:
            _cache["vram"] = None
    return _cache["vram"]


def profil():
    v = vram_go()
    if v is None:
        return "inconnue"
    return "grande" if v >= 20 else "moyenne" if v >= 11 else "petite"


def poser_environnement():
    """Appelé au démarrage du serveur : les sous-processus héritent du profil."""
    os.environ["ATELIER_PROFIL_VRAM"] = profil()
    if vram_go():
        os.environ["ATELIER_VRAM_GO"] = str(vram_go())


def tient(vram_modele):
    """Vrai si un modèle demandant vram_modele Go tient sur la carte (marge de 0,5 Go)."""
    v = vram_go()
    return v is None or vram_modele is None or vram_modele <= v + 0.5
