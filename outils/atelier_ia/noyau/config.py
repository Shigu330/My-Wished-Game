"""Configuration de l'Atelier : lit config.json (à côté d'atelier.py, ou le fichier indiqué par la variable
d'environnement ATELIER_CONFIG) et remplace les ${clé} par la valeur de la clé. Aucun autre module n'écrit de chemin
en dur : ils passent tous par C (le dictionnaire de configuration) ou par chemin().

Les chemins de config.json et des projets sont écrits à la façon de Windows (« \\ ») ; sur une autre machine (les
tests automatiques tournent sous Linux), separateurs() les remet au séparateur local."""
import json
import os
import re

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # dossier de l'Atelier (atelier.py)
FICHIER = os.environ.get("ATELIER_CONFIG") or os.path.join(ICI, "config.json")


def separateurs(v):
    """Chemin écrit à la façon de Windows -> séparateur de la machine (ne change rien sous Windows)."""
    return v.replace("\\", os.sep) if isinstance(v, str) and os.sep != "\\" else v


def _charger():
    with open(FICHIER, encoding="utf-8-sig") as f:
        brut = json.load(f)
    vals = {k: v for k, v in brut.items() if not k.startswith("_")}
    motif = re.compile(r"\$\{(\w+)\}")
    for _ in range(10):  # les références peuvent s'enchaîner (local -> base)
        change = False
        for k, v in vals.items():
            if isinstance(v, str) and "${" in v:
                nv = motif.sub(lambda m: str(vals.get(m.group(1), m.group(0))), v)
                change |= nv != v
                vals[k] = nv
        if not change:
            break
    return {k: separateurs(v) for k, v in vals.items()}


C = _charger()
C["atelier"] = ICI
C["statique"] = os.path.join(ICI, "statique")
# Valeurs par défaut des réglages ajoutés après la première version (un ancien config.json reste valable).
C.setdefault("travaux_simultanes", 3)  # 1 travail sur la carte + des travaux dans leurs étapes processeur
C.setdefault("historique_file", 500)  # demandes terminées gardées dans la file


def chemin(cle, *suite):
    """Chemin de la configuration, complété : chemin("local", "venv_spar3d")."""
    return os.path.join(C[cle], *suite)


def python_venv(nom):
    """Python d'un environnement virtuel de local\\ (nom relatif, ex. « venv_spar3d ») ou chemin absolu."""
    if os.path.isabs(nom):
        return nom
    if os.name != "nt":
        return os.path.join(C["local"], nom, "bin", "python")
    return os.path.join(C["local"], nom, "Scripts", "python.exe")


def adresse():
    return f"http://{C['hote']}:{C['port']}"
