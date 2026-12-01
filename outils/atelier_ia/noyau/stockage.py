"""Lecture et écriture sûres des fichiers JSON de l'Atelier (file, catalogues, validation, prompts, résultats).

Pourquoi ce module : le serveur a plusieurs fils d'exécution (la file, les requêtes web, les calculs de fond) qui
lisent et réécrivent les mêmes petits fichiers. Sans précaution, deux écritures se croisent (une validation perdue)
ou un arrêt en pleine écriture laisse un fichier coupé (toute la file perdue).

- ecrire_json : écrit à côté puis remplace d'un coup (jamais de fichier à moitié écrit), avec quelques essais si
  Windows ou l'antivirus tient le fichier une fraction de seconde ;
- modifier_json : lire, changer, réécrire sous un verrou propre au fichier (une seule modification à la fois) ;
- lire_json : rend la valeur par défaut si le fichier manque ; si le fichier est abîmé, il est mis de côté
  (« .abime ») au lieu d'être écrasé en silence, et la sauvegarde « .bak » est reprise quand elle existe."""
import copy
import json
import os
import shutil
import threading
import time

_verrous = {}
_verrou_des_verrous = threading.Lock()


def _cle(fichier):
    return os.path.normcase(os.path.abspath(fichier))


def verrou(fichier):
    """Verrou réentrant propre à un fichier (le même pour tous les fils du serveur)."""
    cle = _cle(fichier)
    with _verrou_des_verrous:
        v = _verrous.get(cle)
        if v is None:
            v = _verrous[cle] = threading.RLock()
        return v


def _remplacer(tmp, fichier):
    """os.replace avec quelques essais : sous Windows, un antivirus ou un lecteur peut tenir le fichier un instant."""
    for essai in range(8):
        try:
            os.replace(tmp, fichier)
            return
        except PermissionError:
            if essai == 7:
                raise
            time.sleep(0.05 * (essai + 1))


def lire_json(fichier, defaut=None):
    """Contenu JSON du fichier ; `defaut` (copié) s'il manque. Un fichier abîmé est mis de côté, jamais ignoré."""
    with verrou(fichier):
        try:
            with open(fichier, encoding="utf-8-sig") as f:
                return json.load(f)
        except FileNotFoundError:
            return copy.deepcopy(defaut)
        except (ValueError, UnicodeDecodeError):
            # Fichier coupé ou corrompu : on le garde pour enquête et on reprend la sauvegarde s'il y en a une.
            try:
                shutil.copy(fichier, fichier + ".abime")
            except OSError:
                pass
            try:
                with open(fichier + ".bak", encoding="utf-8-sig") as f:
                    return json.load(f)
            except (OSError, ValueError, UnicodeDecodeError):
                return copy.deepcopy(defaut)
        except OSError:
            return copy.deepcopy(defaut)


def ecrire_json(fichier, donnees, indent=1, sauvegarde=False):
    """Écrit le JSON d'un coup (fichier temporaire puis remplacement). `sauvegarde` garde l'ancienne version en .bak."""
    dossier = os.path.dirname(os.path.abspath(fichier))
    os.makedirs(dossier, exist_ok=True)
    with verrou(fichier):
        tmp = f"{fichier}.{os.getpid()}.{threading.get_ident()}.tmp"
        try:
            with open(tmp, "w", encoding="utf-8") as f:
                json.dump(donnees, f, ensure_ascii=False, indent=indent)
                f.flush()
                try:
                    os.fsync(f.fileno())
                except OSError:
                    pass
            if sauvegarde and os.path.exists(fichier):
                try:
                    shutil.copy(fichier, fichier + ".bak")
                except OSError:
                    pass
            _remplacer(tmp, fichier)
        finally:
            if os.path.exists(tmp):
                try:
                    os.remove(tmp)
                except OSError:
                    pass


def modifier_json(fichier, defaut, fonction, indent=1, sauvegarde=False):
    """Lit le fichier, applique fonction(donnees) et réécrit, le tout sous le verrou du fichier.
    fonction modifie les données sur place (et rend None) ou rend les nouvelles données. Rend les données écrites."""
    with verrou(fichier):
        donnees = lire_json(fichier, defaut)
        nouveau = fonction(donnees)
        if nouveau is not None:
            donnees = nouveau
        ecrire_json(fichier, donnees, indent=indent, sauvegarde=sauvegarde)
        return donnees
