"""Journal par demande : <projets>/journaux/<id>.log. Tout ce qu'une demande fait y est écrit avec l'heure : ses
étapes, les programmes lancés et leur sortie complète, les erreurs avec leur trace. C'est ce qu'on lit (page,
API /api/demandes/<id>/journal, CLI « atelier.py journal <id> ») quand un travail échoue, au lieu des 300 derniers
caractères gardés dans la file.

Le travail en cours d'un fil d'exécution est suivi par un « contexte » : les outils communs (lancer un programme,
noter une étape) écrivent dans le bon journal sans qu'on leur passe l'identifiant à chaque appel."""
import contextlib
import contextvars
import os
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
