"""Petits outils partagés par les travaux : lancer un programme, horodater, écrire une description, et le
« travailleur d'images » (le modèle d'image reste chargé entre deux images, dans son propre processus)."""
import datetime
import json
import os
import secrets
import subprocess
from multiprocessing.connection import Listener

from .config import C, python_venv

SANS_FENETRE = 0x08000000  # Windows : pas de console qui s'ouvre


def lancer(cmd, delai=3600, cwd=None):
    """Lance un programme et rend sa sortie (stdout + stderr), sans jamais planter sur l'encodage."""
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=delai,
                       creationflags=SANS_FENETRE, cwd=cwd)
    return (r.stdout or "") + (r.stderr or "")


def horodate():
    return f"{datetime.datetime.now():%Y-%m-%d_%H-%M-%S}"


def ecrire_infos(base, infos):
    json.dump(infos, open(base + ".json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)


def lire_json(f, defaut):
    try:
        return json.load(open(f, encoding="utf-8"))
    except Exception:
        return defaut


class TravailleurImages:
    """Un seul modèle d'image chargé à la fois, dans un processus du venv d'images (travailleur_images.py)."""

    def __init__(self):
        self.modele, self.proc, self.conn = None, None, None

    def arreter(self):
        proc, conn = self.proc, self.conn
        self.modele, self.proc, self.conn = None, None, None
        if conn is not None:
            try:
                conn.send(None)
            except Exception:
                pass
        if proc is not None:
            try:
                proc.wait(timeout=30)
            except subprocess.TimeoutExpired:
                proc.terminate()

    def pret(self, moteur, venv="venv_flux"):
        if self.modele == moteur and self.proc is not None and self.proc.poll() is None:
            return
        self.arreter()
        cle = secrets.token_bytes(16)
        with Listener(("127.0.0.1", 0), authkey=cle) as ecoute:
            proc = subprocess.Popen([python_venv(venv), os.path.join(C["local"], "travailleur_images.py"), moteur,
                                     str(ecoute.address[1]), cle.hex()], cwd=C["local"], creationflags=SANS_FENETRE)
            conn = ecoute.accept()
        quoi, info = conn.recv()
        if quoi != "pret":
            proc.terminate()
            raise RuntimeError(f"chargement du modèle d'image : {info}")
        self.modele, self.proc, self.conn = moteur, proc, conn

    def generer(self, moteur, prompt, negatif, w, h, graine, venv="venv_flux"):
        self.pret(moteur, venv)
        self.conn.send((prompt, negatif, w, h, graine))
        quoi, info = self.conn.recv()
        if quoi != "image":
            raise RuntimeError(info)
        return info


IMAGES = TravailleurImages()
