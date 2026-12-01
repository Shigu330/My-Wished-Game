"""Lance spar3d/run.py avec les poids locaux (spar3d\\pretrained), affiche le temps et la VRAM maximale.
Usage (venv_spar3d) : lancer_spar3d.py image1.png [image2.png …] --output-dir dossier [autres options de run.py]"""
import os, runpy, sys, time
import torch

ICI = os.path.dirname(os.path.abspath(__file__))
os.chdir(os.path.join(ICI, "spar3d"))
# Le dossier du dépôt s'appelle aussi « spar3d » (avec un __init__ pour ComfyUI) : on retire le dossier parent du
# chemin pour que « import spar3d » trouve le paquet intérieur.
sys.path = [p for p in sys.path if os.path.abspath(p or ".") != ICI]
sys.path.insert(0, os.getcwd())
# texture_baker n'a pu être compilé que pour le processeur (sa partie CUDA bute sur torch 2.11 + nvcc sous Windows) :
# la cuisson de texture passe donc par le processeur, le reste de SPAR3D reste sur la carte.
import texture_baker


def _sur_cpu(meth):
    def f(self, *args, **kw):
        dev = next((a.device for a in args if hasattr(a, "device")), None)
        args = [a.cpu() if hasattr(a, "cpu") else a for a in args]
        r = meth(self, *args, **kw)
        return r.to(dev) if dev is not None and hasattr(r, "to") else r
    return f


for _m in ("rasterize", "get_mask", "interpolate"):
    if hasattr(texture_baker.TextureBaker, _m):
        setattr(texture_baker.TextureBaker, _m, _sur_cpu(getattr(texture_baker.TextureBaker, _m)))
sys.argv = ["run.py"] + sys.argv[1:] + ["--pretrained-model", os.path.join(os.getcwd(), "pretrained")]
t = time.time()
runpy.run_path("run.py", run_name="__main__")
print(f"TEMPS_TOTAL {time.time() - t:.1f} s")
print(f"VRAM_MAX {torch.cuda.max_memory_allocated() / 2**30:.2f} Go (alloué), {torch.cuda.max_memory_reserved() / 2**30:.2f} Go (réservé)")
