"""Petits outils partagés par les travaux : lancer un programme (sortie écrite en direct dans le journal de la
demande, arrêt possible), horodater, écrire une description, et le « travailleur d'images » (le modèle d'image
reste chargé entre deux images, dans son propre processus)."""
import datetime
import itertools
import os
import secrets
import signal
import subprocess
import sys
import threading
import time
from multiprocessing.connection import Listener

from . import journal
from .config import C, python_venv
from .stockage import ecrire_json, lire_json as _lire_json

WINDOWS = os.name == "nt"
SANS_FENETRE = 0x08000000 if WINDOWS else 0  # Windows : pas de console qui s'ouvre


class Annule(Exception):
    """La demande a été annulée pendant son exécution (bouton Annuler, API, arrêt de l'Atelier)."""


class Interrompu(Exception):
    """L'Atelier s'arrête : le travail est rendu à la file et reprendra au prochain démarrage."""


class EnPause(Exception):
    """La file est mise en pause tout de suite (bouton « Pause ») : le travail retourne dans la file, sans compter
    comme une reprise, et reprend où il en était quand la file repart (ses étapes déjà faites sont gardées)."""


class Cede(Exception):
    """Une tâche de fond (contrôle par vision local) rend la carte à une demande plus prioritaire : elle retourne
    dans la file, sans compter comme une reprise, et repassera quand la file sera de nouveau calme (P-119)."""


# ------------------------------------------------------------------ programmes lancés (pour pouvoir les arrêter)
_processus = {}  # identifiant de demande -> ensemble des processus en cours pour elle
_annulees = {}  # identifiant de demande -> exception à lever (Annule ou Interrompu)
_verrou = threading.Lock()


def _tuer(proc):
    """Arrête un programme ET ses enfants (Blender, python lancé par un .bat…)."""
    if proc.poll() is not None:
        return
    try:
        if WINDOWS:
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], capture_output=True, timeout=20,
                           creationflags=SANS_FENETRE)
        else:
            os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
    except Exception:
        try:
            proc.kill()
        except Exception:
            pass


def interrompre(ident, raison=Annule):
    """Demande l'arrêt de tout ce qui tourne pour cette demande ; ses prochains points de contrôle lèvent `raison`."""
    with _verrou:
        _annulees[ident] = raison
        procs = list(_processus.get(ident, ()))
    for p in procs:
        _tuer(p)
    if IMAGES.demande == ident:
        IMAGES.tuer()


def oublier(ident):
    """La demande est terminée : on oublie son éventuelle annulation."""
    with _verrou:
        _annulees.pop(ident, None)
        _processus.pop(ident, None)


def point_de_controle():
    """À appeler entre deux étapes d'un travail : lève Annule (ou Interrompu) si l'arrêt a été demandé."""
    ident = journal.courant()
    if ident is None:
        return
    with _verrou:
        raison = _annulees.get(ident)
    if raison is not None:
        raise raison("arrêt demandé")


def lancer(cmd, delai=3600, cwd=None, env=None):
    """Lance un programme et rend sa sortie (stdout + stderr mêlés), sans jamais planter sur l'encodage.
    La sortie est écrite ligne à ligne dans le journal de la demande en cours ; le programme est arrêté si la
    demande est annulée ou si `delai` secondes sont dépassées (RuntimeError)."""
    ident = journal.courant()
    point_de_controle()
    journal.noter("$ " + " ".join(f'"{c}"' if " " in str(c) else str(c) for c in cmd))
    environnement = dict(os.environ, PYTHONIOENCODING="utf-8", PYTHONUNBUFFERED="1")
    environnement.update(env or {})
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8",
                            errors="replace", cwd=cwd, env=environnement, creationflags=SANS_FENETRE,
                            start_new_session=not WINDOWS)
    with _verrou:
        _processus.setdefault(ident, set()).add(proc)
    depasse = threading.Event()

    def trop_long():
        depasse.set()
        _tuer(proc)
    minuterie = threading.Timer(delai, trop_long)
    minuterie.daemon = True
    minuterie.start()
    sortie = []
    try:
        for ligne in proc.stdout:
            sortie.append(ligne)
            journal.ecrire(ident, ligne)
        proc.wait()
    finally:
        minuterie.cancel()
        _tuer(proc)
        with _verrou:
            _processus.get(ident, set()).discard(proc)
    point_de_controle()
    if depasse.is_set():
        raise RuntimeError(f"délai dépassé ({delai} s) : {os.path.basename(str(cmd[0]))} arrêté")
    journal.noter(f"(code de sortie {proc.returncode})")
    return "".join(sortie)


# ------------------------------------------------------------------ divers
_compteur = itertools.count()
_dernier = {"s": ""}
_verrou_horodate = threading.Lock()


def horodate():
    """Date et heure à la seconde, UNIQUE dans ce processus (deux travaux dans la même seconde : suffixe _2, _3…)."""
    with _verrou_horodate:
        s = f"{datetime.datetime.now():%Y-%m-%d_%H-%M-%S}"
        if s == _dernier["s"]:
            _dernier["n"] = _dernier.get("n", 1) + 1
            return f"{s}_{_dernier['n']}"
        _dernier["s"], _dernier["n"] = s, 1
        return s


def ecrire_infos(base, infos):
    ecrire_json(base + ".json", infos)


def lire_json(f, defaut):
    return _lire_json(f, defaut)


def dans(chemin, *racines):
    """Vrai si `chemin` (résolu, sans « .. » ni lien) est à l'intérieur d'une des racines : garde contre les chemins
    qui sortent des dossiers servis."""
    if not chemin:
        return False

    def dedans(c, r):
        return c == r or c.startswith(r.rstrip(os.sep) + os.sep)
    racines = [r for r in racines if r]
    # 1) Sans toucher au disque : un chemin réseau (\\\\serveur\\partage, qui ferait parler Windows à ce serveur) ou
    #    un chemin hors des racines est refusé avant toute lecture.
    ecrit = os.path.normcase(os.path.abspath(str(chemin)))
    if not any(dedans(ecrit, os.path.normcase(os.path.abspath(r))) for r in racines):
        return False
    # 2) Liens résolus : un lien placé dans un dossier servi ne fait pas sortir non plus.
    c = os.path.normcase(os.path.realpath(chemin))
    return any(dedans(c, os.path.normcase(os.path.realpath(r))) for r in racines)


# ------------------------------------------------------------------ travailleur d'images
class TravailleurImages:
    """Un seul modèle d'image chargé à la fois, dans un processus du venv d'images (travailleur_images.py)."""

    def __init__(self):
        self.modele, self.proc, self.conn = None, None, None
        self.demande = None  # demande servie en ce moment (pour l'annulation)
        self._en_charge = None  # processus qui charge son modèle (pas encore prêt) : la pause doit pouvoir le tuer
        self._verrou = threading.RLock()

    def arreter(self):
        with self._verrou:
            proc, conn = self.proc, self.conn
            self.modele, self.proc, self.conn = None, None, None
        if conn is not None:
            try:
                conn.send(None)
            except Exception:
                pass
            try:
                conn.close()
            except Exception:
                pass
        if proc is not None:
            try:
                proc.wait(timeout=30)
            except subprocess.TimeoutExpired:
                _tuer(proc)

    def tuer(self):
        """Arrêt immédiat (annulation ou pause pendant une génération ou un chargement) : le processus est tué, la
        mémoire de la carte est rendue."""
        with self._verrou:
            procs = [p for p in (self.proc, self._en_charge) if p is not None]
        for proc in procs:
            _tuer(proc)

    def pret(self, moteur, venv="venv_flux", delai=1200):
        with self._verrou:
            if self.modele == moteur and self.proc is not None and self.proc.poll() is None:
                return
        self.arreter()
        journal.noter(f"chargement du modèle d'image « {moteur} »…")
        t0 = time.time()
        cle = secrets.token_bytes(16)
        with Listener(("127.0.0.1", 0), authkey=cle) as ecoute:
            proc = subprocess.Popen([python_venv(venv), os.path.join(C["local"], "travailleur_images.py"), moteur,
                                     str(ecoute.address[1]), cle.hex()], cwd=C["local"], creationflags=SANS_FENETRE)
            with self._verrou:
                self._en_charge = proc
            try:
                # accept() bloquerait pour toujours si le processus meurt avant de se connecter : on surveille.
                ecoute._listener._socket.settimeout(2.0)
                conn = None
                while conn is None:
                    try:
                        conn = ecoute.accept()
                    except OSError:  # délai de 2 s écoulé
                        if proc.poll() is not None:
                            point_de_controle()  # tué par une pause ou une annulation : on le dit comme tel
                            raise RuntimeError(f"le travailleur d'images s'est arrêté au démarrage (code {proc.returncode})")
                        if time.time() - t0 > delai:
                            _tuer(proc)
                            raise RuntimeError("le travailleur d'images ne répond pas")
            except BaseException:
                with self._verrou:
                    self._en_charge = None
                raise
        try:
            # Attente du modèle par tranches de 2 s : une pause ou une annulation pendant le chargement (plus d'une
            # minute) coupe tout de suite, au lieu d'attendre la fin du chargement puis de l'image (vu le 02/12).
            while not conn.poll(2.0):
                point_de_controle()
                if proc.poll() is not None:
                    raise EOFError("processus arrêté")
                if time.time() - t0 > delai:
                    raise RuntimeError("chargement du modèle d'image trop long")
            quoi, info = conn.recv()
        except (Annule, Interrompu, EnPause, Cede):
            _tuer(proc)
            raise
        except (EOFError, OSError, RuntimeError) as e:
            _tuer(proc)
            point_de_controle()
            raise RuntimeError(f"chargement du modèle d'image : {e or 'processus arrêté'}")
        finally:
            with self._verrou:
                self._en_charge = None
        if quoi != "pret":
            _tuer(proc)
            raise RuntimeError(f"chargement du modèle d'image : {info}")
        journal.noter(f"modèle d'image prêt en {time.time() - t0:.0f} s")
        with self._verrou:
            self.modele, self.proc, self.conn = moteur, proc, conn

    def generer(self, moteur, prompt, negatif, w, h, graine, venv="venv_flux", delai=1800, retouche=None):
        """`retouche` (Qwen seulement) : {image, force, masque} pour l'image-à-image ou la retouche d'une zone."""
        point_de_controle()
        # La demande est notée AVANT le chargement : une pause ou une annulation pendant le chargement tue aussi
        # le travailleur (interrompre() regarde IMAGES.demande).
        self.demande = journal.courant()
        try:
            self.pret(moteur, venv)
            point_de_controle()
            self.conn.send((prompt, negatif, w, h, graine) + ((retouche,) if retouche else ()))
            if not self.conn.poll(delai):
                self.tuer()
                raise RuntimeError(f"image : délai dépassé ({delai} s)")
            quoi, info = self.conn.recv()
        except (EOFError, OSError, BrokenPipeError):
            # Le processus est mort (annulation, mémoire insuffisante…) : on repart d'un état propre.
            self.arreter()
            point_de_controle()
            raise RuntimeError("le travailleur d'images s'est arrêté pendant la génération (mémoire insuffisante ?)")
        finally:
            self.demande = None
        if quoi != "image":
            raise RuntimeError(info)
        return info


IMAGES = TravailleurImages()

if __name__ == "__main__":  # pragma: no cover
    print(horodate(), sys.version)
