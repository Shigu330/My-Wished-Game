"""Matériel du PC : mémoire de la carte graphique (nvidia-smi), mémoire vive, et réglage automatique qui en découle.

Profils :
  « grande »  (20 Go et plus) : modèles d'image entièrement sur la carte (plus rapide) ;
  « moyenne » (11 à 20 Go)    : déchargement vers la mémoire vive pour les gros modèles (réglage actuel, 12 Go) ;
  « petite »  (moins de 11 Go): pareil, et les modèles du registre qui demandent plus que la carte sont signalés.
Le profil est transmis aux programmes lancés par l'Atelier par la variable d'environnement ATELIER_PROFIL_VRAM.

La sonde mesure le taux d'utilisation réel de la carte (nvidia-smi) pendant que la file travaille : c'est la preuve
du critère « la carte graphique travaille au moins 85 % du temps pendant un lot »."""
import os
import subprocess
import threading
import time

_cache = {}
_SANS_FENETRE = 0x08000000 if os.name == "nt" else 0


def _simulation():
    from .config import C
    return os.environ.get("ATELIER_SIMULATION", "") in ("1", "true", "oui") or bool(C.get("simulation"))


def _nvidia(champ):
    out = subprocess.run(["nvidia-smi", f"--query-gpu={champ}", "--format=csv,noheader,nounits"],
                         capture_output=True, text=True, timeout=15, creationflags=_SANS_FENETRE).stdout
    return out.strip().splitlines()[0].strip()


def vram_go():
    if "vram" not in _cache:
        if _simulation():
            _cache["vram"] = float(os.environ.get("ATELIER_SIMULATION_VRAM", "12"))
        else:
            try:
                _cache["vram"] = round(int(_nvidia("memory.total")) / 1024, 1)
            except Exception:
                _cache["vram"] = None
    return _cache["vram"]


def nom_carte():
    if "nom" not in _cache:
        if _simulation():
            _cache["nom"] = "carte simulée"
        else:
            try:
                _cache["nom"] = _nvidia("name")
            except Exception:
                _cache["nom"] = None
    return _cache["nom"]


def memoire_vive_go():
    """Mémoire vive totale du PC, en Go (None si on ne sait pas la lire)."""
    if "ram" not in _cache:
        try:
            if os.name == "nt":
                import ctypes

                class Etat(ctypes.Structure):
                    _fields_ = [("taille", ctypes.c_ulong), ("charge", ctypes.c_ulong),
                                ("total", ctypes.c_ulonglong), ("libre", ctypes.c_ulonglong),
                                ("f1", ctypes.c_ulonglong), ("f2", ctypes.c_ulonglong), ("f3", ctypes.c_ulonglong),
                                ("f4", ctypes.c_ulonglong), ("f5", ctypes.c_ulonglong)]
                e = Etat()
                e.taille = ctypes.sizeof(Etat)
                ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(e))
                _cache["ram"] = round(e.total / 2**30, 1)
            else:
                _cache["ram"] = round(os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES") / 2**30, 1)
        except Exception:
            _cache["ram"] = None
    return _cache["ram"]


def profil():
    v = vram_go()
    if v is None:
        return "inconnue"
    return "grande" if v >= 20 else "moyenne" if v >= 11 else "petite"


# Ce que chaque profil règle (lu par les programmes lancés, et montré par GET /api/materiel). Une carte plus
# puissante n'a rien à régler à la main : le profil suit la mémoire lue sur la carte au démarrage.
PROFILS = {
    "petite": {"carte": "moins de 11 Go", "images": "gros modèles déchargés vers la mémoire vive (plus lent)",
               "moteurs": "ceux qui demandent plus que la carte sont grisés et refusés"},
    "moyenne": {"carte": "11 à 20 Go (réglage actuel, 12 Go)", "images": "gros modèles déchargés vers la mémoire vive",
                "moteurs": "à partir de 16 Go : SkinTokens (squelette et poids de peau pour toute forme de corps)"},
    "grande": {"carte": "20 Go et plus (par exemple 24 Go)", "images": "modèles d'image entièrement sur la carte (plus rapide)",
               "moteurs": "à 24 Go : Direct3D-S2 (forme en 1024) ; à 32 Go : Step1X-3D"},
}


def etapes_processeur():
    """Nombre d'étapes Blender menées de front : 1 avec 32 Go (les modèles d'image prennent déjà ~22 Go de mémoire
    vive), 2 à partir de 48 Go, 3 à partir de 96 Go."""
    r = memoire_vive_go() or 0
    return 3 if r >= 90 else 2 if r >= 46 else 1


def poser_environnement():
    """Appelé au démarrage du serveur : les sous-processus héritent du profil."""
    os.environ["ATELIER_PROFIL_VRAM"] = profil()
    if vram_go():
        os.environ["ATELIER_VRAM_GO"] = str(vram_go())


def tient(vram_modele):
    """Vrai si un modèle demandant vram_modele Go tient sur la carte (marge de 0,5 Go)."""
    v = vram_go()
    return v is None or vram_modele is None or vram_modele <= v + 0.5


class Sonde:
    """Relève l'utilisation de la carte toutes les `pas` secondes tant que `active()` est vrai (la file a du
    travail). Rend la moyenne depuis le démarrage et sur la dernière période d'activité."""

    def __init__(self, active, pas=5.0):
        self.active, self.pas = active, pas
        self.total = {"n": 0, "somme": 0.0}
        self.periode = {"n": 0, "somme": 0.0, "debut": None}
        self._verrou = threading.Lock()

    def demarrer(self):
        if _simulation():
            return
        threading.Thread(target=self._boucle, daemon=True, name="sonde-carte").start()

    def _boucle(self):
        etait_active = False
        while True:
            time.sleep(self.pas)
            try:
                if not self.active():
                    etait_active = False
                    continue
                u = float(_nvidia("utilization.gpu"))
            except Exception:
                continue
            with self._verrou:
                if not etait_active:
                    self.periode = {"n": 0, "somme": 0.0, "debut": time.time()}
                    etait_active = True
                for d in (self.total, self.periode):
                    d["n"] += 1
                    d["somme"] += u

    def mesures(self):
        with self._verrou:
            moy = lambda d: round(d["somme"] / d["n"] / 100.0, 3) if d["n"] else None  # noqa: E731
            return {"utilisation_moyenne": moy(self.total), "utilisation_periode": moy(self.periode),
                    "releves": self.total["n"], "periode_depuis": self.periode.get("debut")}
