"""Journal par demande : <projets>/journaux/<id>.log. Tout ce qu'une demande fait y est écrit avec l'heure : ses
étapes, les programmes lancés et leur sortie complète, les erreurs avec leur trace. C'est ce qu'on lit (page,
API /api/demandes/<id>/journal, CLI « atelier.py journal <id> ») quand un travail échoue, au lieu des 300 derniers
caractères gardés dans la file.

Le travail en cours d'un fil d'exécution est suivi par un « contexte » : les outils communs (lancer un programme,
noter une étape) écrivent dans le bon journal sans qu'on leur passe l'identifiant à chaque appel."""
import contextlib
import contextvars
import os
import re
import sys
import threading
import time

from .config import C

DOSSIER = os.path.join(C["projets"], "journaux")
GARDER = 400  # nombre de journaux gardés (les plus anciens sont effacés au démarrage)
_courant = contextvars.ContextVar("demande_courante", default=None)
_verrou = threading.Lock()


def chemin(ident):
    return os.path.join(DOSSIER, f"{ident}.log")


def ecrire(ident, texte):
    """Ajoute des lignes horodatées au journal de la demande (ne plante jamais : un journal ne doit rien casser)."""
    if not ident:
        return
    try:
        os.makedirs(DOSSIER, exist_ok=True)
        heure = time.strftime("%H:%M:%S")
        lignes = str(texte).rstrip("\n").splitlines() or [""]
        with _verrou, open(chemin(ident), "a", encoding="utf-8", errors="replace") as f:
            f.write("".join(f"[{heure}] {ligne}\n" for ligne in lignes))
    except OSError:
        pass


def noter(texte):
    """Écrit dans le journal de la demande en cours dans ce fil (rien si aucune)."""
    ecrire(_courant.get(), texte)


def courant():
    return _courant.get()


@contextlib.contextmanager
def demande(ident):
    """Tout ce qui s'exécute dans ce bloc (et dans ce fil) écrit dans le journal de la demande."""
    jeton = _courant.set(ident)
    try:
        yield
    finally:
        _courant.reset(jeton)


def lire(ident, depuis=0, maximum=200_000):
    """Texte du journal à partir de l'octet `depuis` ; rend (texte, position suivante). Sert au suivi en direct."""
    try:
        taille = os.path.getsize(chemin(ident))
        with open(chemin(ident), "rb") as f:
            f.seek(max(0, min(int(depuis), taille)))
            brut = f.read(maximum)
        return brut.decode("utf-8", "replace"), max(0, min(int(depuis), taille)) + len(brut)
    except OSError:
        return "", 0


def fin(ident, lignes=12):
    """Dernières lignes utiles du journal (pour le message d'échec)."""
    texte, _ = lire(ident, max(0, _taille(ident) - 6000))
    return "\n".join(texte.strip().splitlines()[-lignes:])


def _taille(ident):
    try:
        return os.path.getsize(chemin(ident))
    except OSError:
        return 0


def nettoyer():
    """Garde les GARDER journaux les plus récents (appelé au démarrage du serveur)."""
    try:
        fichiers = sorted((os.path.join(DOSSIER, f) for f in os.listdir(DOSSIER) if f.endswith(".log")),
                          key=os.path.getmtime)
    except OSError:
        return
    for f in fichiers[:-GARDER]:
        try:
            os.remove(f)
        except OSError:
            pass


# ------------------------------------------------------------------ journal du serveur
# Tout ce que le serveur écrit (avertissements, erreurs avec leur trace) va aussi dans <projets>/atelier_serveur.log,
# avec la date : l'Atelier peut tourner sans fenêtre, et ce journal se lit depuis le site (page « Journal »).
SERVEUR = os.path.join(C["projets"], "atelier_serveur.log")
TAILLE_MAX = 5_000_000  # au-delà, le journal est mis de côté (.1) au démarrage suivant
_verrou_serveur = threading.Lock()


class _Copie:
    """Remplace sys.stdout / sys.stderr : écrit dans la sortie d'origine (s'il y en a une) ET dans le journal."""
    encoding = "utf-8"

    def __init__(self, origine):
        self.origine, self.debut = origine, True

    def write(self, texte):
        texte = texte if isinstance(texte, str) else str(texte)
        if self.origine is not None:
            try:
                self.origine.write(texte)
            except Exception:
                pass
        try:
            with _verrou_serveur:
                heure, morceaux = time.strftime("%Y-%m-%d %H:%M:%S"), []
                for ligne in texte.splitlines(True):
                    morceaux.append((f"[{heure}] " if self.debut else "") + ligne)
                    self.debut = ligne.endswith("\n")
                with open(SERVEUR, "a", encoding="utf-8", errors="replace") as f:
                    f.write("".join(morceaux))
        except OSError:
            pass
        return len(texte)

    def flush(self):
        try:
            if self.origine is not None:
                self.origine.flush()
        except Exception:
            pass

    def isatty(self):
        return False

    def __getattr__(self, nom):  # le reste (errors, buffer…) : comme la sortie d'origine
        origine = self.__dict__.get("origine")
        if origine is None:
            raise AttributeError(nom)
        return getattr(origine, nom)

    def fileno(self):
        if self.origine is None:
            raise OSError("pas de sortie d'origine")
        return self.origine.fileno()


def brancher_serveur():
    """À appeler une fois au démarrage du serveur."""
    try:
        os.makedirs(os.path.dirname(SERVEUR), exist_ok=True)
        if os.path.exists(SERVEUR) and os.path.getsize(SERVEUR) > TAILLE_MAX:
            os.replace(SERVEUR, SERVEUR + ".1")
    except OSError:
        pass
    if not isinstance(sys.stdout, _Copie):
        sys.stdout, sys.stderr = _Copie(sys.stdout), _Copie(sys.stderr)
    print("=== Atelier démarré ===", flush=True)


def projet_de(ident):
    """Le projet d'une demande d'après la première ligne de son journal (« demande … · projet <id> · … »), ou ""."""
    try:
        with open(chemin(ident), encoding="utf-8", errors="replace") as f:
            m = re.search(r" · projet ([a-z0-9_]+) · ", f.readline())
            return m.group(1) if m else ""
    except OSError:
        return ""


_LIGNE_DEMANDE = re.compile(r"^(.*?\b(?:CONTRÔLE|ÉCHEC) · demande ([0-9a-f]{8}) · ).*$")


def lire_serveur(lignes=300, prives=()):
    """Les dernières lignes du journal du serveur. Les lignes « CONTRÔLE » et « ÉCHEC » des demandes des projets
    `prives` perdent leur détail (titre, défauts vus, message) : ce journal se lit hors de tout projet, et les
    lignes écrites avant ce réglage sont voilées elles aussi."""
    texte = _lire_serveur(lignes)
    if not prives:
        return texte
    vus = {}

    def voile(m):
        ident = m.group(2)
        if ident not in vus:
            vus[ident] = projet_de(ident) in prives
        return m.group(1) + "projet privé (détail dans son projet)" if vus[ident] else m.group(0)
    return "\n".join(_LIGNE_DEMANDE.sub(voile, ligne) for ligne in texte.split("\n"))


def _lire_serveur(lignes=300):
    try:
        with open(SERVEUR, "rb") as f:
            f.seek(0, os.SEEK_END)
            f.seek(max(0, f.tell() - 400_000))
            texte = f.read().decode("utf-8", "replace")
    except OSError:
        return ""
    return "\n".join(texte.splitlines()[-max(1, min(int(lignes), 5000)):])
