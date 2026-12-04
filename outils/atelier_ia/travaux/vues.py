"""Travail « vues » (02/12) : d'autres vues d'un sujet (dos, côtés, trois-quarts arrière), faites depuis son image de
référence par Qwen-Image-Edit 2511 avec la LoRA « Multiple-Angles » (installateurs\\qwen_edit\\vues_dos_rapide.py,
venv_qwen_edit). Elles servent à peindre le côté du modèle 3D que l'image de référence ne montre pas
(externes/dos/peindre_dos.py, --vue-dos), à la place du flanc vu en miroir ou de la texture inventée par le moteur 3D.

Les vues sont rangées avec les images du projet (la Galerie les montre) et, si on donne le dossier d'un sujet
(`sujet`), copiées dans son `vues_dos\\` : la prochaine peinture du dos de ce sujet s'en sert toute seule. Le contrôle
par vision ne part pas tout seul sur chaque vue (cinq appels payés pour des images de travail)."""
import json
import os
import shutil

from PIL import Image
from PIL.PngImagePlugin import PngInfo

from noyau import file, simulation
from noyau.config import C, python_venv
from noyau.outils import ecrire_infos, horodate, lancer

VUES = ("dos", "cote_gauche", "cote_droit", "trois_quarts_arriere_gauche", "trois_quarts_arriere_droit")
SCRIPT = os.path.join("installateurs", "qwen_edit", "vues_dos_rapide.py")
MODELE = "Qwen-Image-Edit 2511 + LoRA Multiple-Angles (Apache 2.0)"
VERROU = os.path.join(os.path.dirname(C["local"]), "generation_en_cours.lock")  # celui de vues_dos.py
# Durée mesurée le 02/12 : environ 24 min par vue en 1024 px (le modèle déborde de la carte de 12 Go).


def faire_vues(t, p):
    q = t["params"]
    image = str(q.get("image") or "")
    if not os.path.isfile(image):
        raise ValueError(f"vues : image de référence introuvable ({image or 'rien donné'})")
    vues = [v for v in (q.get("vues") or VUES) if v in VUES]
    if not vues:
        raise ValueError(f"vues : aucune vue connue demandée (vues : {', '.join(VUES)})")
    graine = int(q.get("graine", 7))
    d = file.etape(t, "dossier", lambda: os.path.join(p["resultats"], "vues", f"{horodate()}_{graine}"))
    os.makedirs(d, exist_ok=True)

    def generer():
        with file.carte("vues:qwen_edit"):
            if simulation.active():
                for v in vues:
                    simulation.image(f"vue {v}", 1024, 1024, graine).save(os.path.join(d, v + ".png"))
                return "simulation"
            try:
                return lancer([python_venv("venv_qwen_edit"), os.path.join(C["local"], SCRIPT), image, d, str(graine)],
                              3 * 3600, env={"VUES_SEULES": ",".join(vues)})[-2000:]
            finally:
                # Le script pose le verrou des vieux scripts (la file attend tant qu'il existe) ; tué par une
                # annulation, il ne l'enlève pas (vu le 02/12 : la file est restée bloquée derrière).
                if os.path.isfile(VERROU):
                    os.remove(VERROU)
    file.etape(t, "generation", generer)
    faites = [os.path.join(d, v + ".png") for v in vues if os.path.isfile(os.path.join(d, v + ".png"))]
    if not faites:
        raise RuntimeError("vues : le modèle n'a rendu aucune vue (voir le journal de la demande)")
    mesures = {}
    if os.path.isfile(os.path.join(d, "mesures.json")):
        with open(os.path.join(d, "mesures.json"), encoding="utf-8") as f:
            mesures = json.load(f)
    rangees = []
    images = os.path.join(p["resultats"], "images")
    os.makedirs(images, exist_ok=True)
    for f in faites:
        nom = f"{os.path.basename(d)}_vue_{os.path.splitext(os.path.basename(f))[0]}"
        infos = {"Description": f"Vue « {os.path.splitext(os.path.basename(f))[0]} » de {os.path.basename(image)}",
                 "Prompt": ((mesures.get("vues") or {}).get(os.path.splitext(os.path.basename(f))[0]) or {}).get(
                     "consigne", ""), "Modele": MODELE, "Modele_id": "qwen_edit_angles", "Projet": p["id"],
                 "Graine": str(graine), "Source": image}
        meta = PngInfo()
        for k, v in infos.items():
            meta.add_itxt(k, str(v))
        with Image.open(f) as im:
            im.save(os.path.join(images, nom + ".png"), pnginfo=meta)
        ecrire_infos(os.path.join(images, nom), infos)
        rangees.append(os.path.join(images, nom + ".png"))
    sujet = str(q.get("sujet") or "")
    if sujet and os.path.isdir(sujet):
        os.makedirs(os.path.join(sujet, "vues_dos"), exist_ok=True)
        for f in faites:
            shutil.copy(f, os.path.join(sujet, "vues_dos", os.path.basename(f)))
    secondes = [x.get("secondes") for x in (mesures.get("vues") or {}).values() if x.get("secondes")]
    r = {"vues": faites, "galerie": rangees, "dossier": d, "mesures": mesures}
    return r, f"{len(faites)} vue(s)" + (f", {sum(secondes) / len(secondes):.0f} s par vue" if secondes else "")
