"""LA file de travaux de l'Atelier : unique pour tous les projets et toutes les origines (page, Claude, file de
nuit, lots). Un seul travail sur la carte graphique à la fois.

Une demande = {id, type, titre, projet, origine, modele, params, etat, cree, debut, fin, resultat, message,
               comparaison, etape, progression}
États : « en attente », « en cours », « fini », « échec », « annulé ».
La file est sauvegardée dans <projets>\\file.json : à la reprise, ce qui attendait attend encore, ce qui tournait
est noté « interrompu »."""
import json
import os
import subprocess
import threading
import time
import traceback
import uuid

from . import projets, registre
from .config import C
from .outils import IMAGES, SANS_FENETRE

FICHIER = os.path.join(C["projets"], "file.json")
TYPES = ("image", "sol", "modele3d", "squelette", "musique", "bruitage", "tout_en_un")
TYPE_MODELE = {"image": "image", "sol": "image", "modele3d": "modele3d", "squelette": "squelette",
               "musique": "musique", "bruitage": "bruitage"}  # type de travail -> type de modèle du registre
ORIGINES = ("page", "Claude", "nuit", "lot")

verrou = threading.RLock()
travaux = []
_executeurs = {}  # type -> fonction(travail, projet) -> (resultat, message) ; rempli par travaux/__init__.py


def enregistrer_executeurs(d):
    _executeurs.update(d)


def sauver():
    with verrou:
        tmp = FICHIER + ".tmp"
        json.dump(travaux[-500:], open(tmp, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        os.replace(tmp, FICHIER)


def reprendre():
    global travaux
    try:
        travaux[:] = json.load(open(FICHIER, encoding="utf-8"))
    except Exception:
        travaux[:] = []
        # Première fois : reprise de l'ancienne file de l'Atelier (avant les projets), rangée dans Pacte de Cendre.
        ancien = os.path.join(C["nuit"], "atelier", "file.json")
        try:
            for t in json.load(open(ancien, encoding="utf-8")):
                t.setdefault("projet", "pacte_de_cendre")
                t.setdefault("origine", "page")
                t.setdefault("modele", None)
                t.setdefault("comparaison", None)
                travaux.append(t)
        except Exception:
            pass
    for t in travaux:
        if t["etat"] == "en cours":
            t["etat"], t["message"] = "échec", "interrompu (Atelier fermé)"


# ------------------------------------------------------------------ demandes
def ajouter(type_, titre, params, projet=None, origine="page", modele=None, comparaison=None):
    """Ajoute une demande et rend son identifiant. Vérifie le type, le projet et le modèle tout de suite."""
    if type_ not in TYPES:
        raise ValueError(f"type inconnu : {type_} (types : {', '.join(TYPES)})")
    p = projets.charger(projet)
    if type_ in TYPE_MODELE:
        modele = registre.verifier(TYPE_MODELE[type_], modele if type_ != "sol" else (modele or "zimage"))
    t = {"id": uuid.uuid4().hex[:8], "type": type_, "titre": (titre or type_)[:90], "projet": p["id"],
         "origine": origine if origine in ORIGINES else "Claude", "modele": modele, "params": params,
         "etat": "en attente", "cree": time.time(), "debut": None, "fin": None, "resultat": None, "message": "",
         "comparaison": comparaison, "etape": "", "progression": 0.0}
    with verrou:
        travaux.append(t)
    sauver()
    return t["id"]


def ajouter_comparaison(type_, titre, params, modeles, projet=None, origine="page"):
    """La même demande sur plusieurs modèles, en série dans la file (toujours un seul à la fois)."""
    groupe = "cmp_" + uuid.uuid4().hex[:6]
    return groupe, [ajouter(type_, titre, dict(params), projet, origine, m, groupe) for m in modeles]


def annuler(ident):
    with verrou:
        for t in travaux:
            if t["id"] == ident:
                if t["etat"] != "en attente":
                    return False, f"La demande {ident} est « {t['etat']} » : seule une demande en attente s'annule."
                t["etat"] = "annulé"
                sauver()
                return True, f"Demande {ident} annulée."
    return False, f"Demande {ident} introuvable."


def trouver(ident):
    with verrou:
        return next((dict(t) for t in travaux if t["id"] == ident), None)


def du_groupe(groupe):
    with verrou:
        return [dict(t) for t in travaux if t.get("comparaison") == groupe]


def progresser(t, etape, progression):
    """Appelé par les travaux à plusieurs étapes (Tout-en-un) : affiché dans la file et dans l'API."""
    with verrou:
        t["etape"], t["progression"] = etape, round(float(progression), 3)
    sauver()


# ------------------------------------------------------------------ estimations
def estimation(t):
    p = t.get("params", {})
    if t["type"] == "tout_en_un":
        return float(p.get("estimation_s") or 900)
    m = registre.tous().get(t.get("modele") or "", {})
    base = float(m.get("temps_moyen_s") or 120)
    if t["type"] == "image":
        base *= int(p.get("nombre", 1))
        if IMAGES.modele != (m.get("moteur")):
            base += 60  # chargement du modèle
    if t["type"] == "musique":
        base = 40 + float(p.get("duree", 60)) * 1.1
    if t["type"] == "sol":
        base += 10
    return base


def etat_file(projet=None, limite=40):
    """Liste ordonnée : en cours, puis en attente (avec l'heure de fin estimée), puis les dernières terminées."""
    with verrou:
        out, cumul = [], 0.0
        for t in travaux:
            if t["etat"] == "en cours":
                reste = max(estimation(t) - (time.time() - (t["debut"] or time.time())), 5)
                cumul += reste
                out.append(dict(t, reste_s=round(reste), fin_estimee_s=round(cumul)))
        pos = 0
        for t in travaux:
            if t["etat"] == "en attente":
                pos += 1
                cumul += estimation(t)
                out.append(dict(t, position=pos, fin_estimee_s=round(cumul)))
        finis = [t for t in travaux if t["etat"] in ("fini", "échec", "annulé")]
        out += [dict(t) for t in reversed(finis[-limite:])]
    if projet:
        out = [t for t in out if t["projet"] == projet]
    return out


def occupee():
    with verrou:
        return any(t["etat"] in ("en attente", "en cours") for t in travaux)


# ------------------------------------------------------------------ boucle
def carte_occupee():
    """Vrai si un autre programme (pas l'Atelier) utilise la carte : vieux scripts de lots, essais à la main."""
    if os.path.exists(C["verrou_nuit"]):
        return True
    try:
        sortie = subprocess.run(["powershell", "-NoProfile", "-Command",
                                 "Get-CimInstance Win32_Process -Filter \"Name='python.exe'\" | % { $_.CommandLine }"],
                                capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=30,
                                creationflags=SANS_FENETRE).stdout or ""
    except Exception:
        return False
    autres = ("file_nuit.py --ancien", "images_lot.py", "lot_images", "comparatif_3d.py", "outil_images\\app.py")
    return any(a in sortie for a in autres)


def boucle():
    while True:
        try:
            _un_travail()
        except Exception:
            traceback.print_exc()
            time.sleep(5)


def _un_travail():
    with verrou:
        t = next((x for x in travaux if x["etat"] == "en attente"), None)
    if t is None:
        time.sleep(1)
        return
    while carte_occupee():
        time.sleep(10)
    with verrou:
        if t["etat"] != "en attente":
            return
        t["etat"], t["debut"], t["etape"], t["progression"] = "en cours", time.time(), "", 0.0
    sauver()
    open(C["verrou_atelier"], "w").close()
    p = None
    try:
        p = projets.charger(t["projet"])
        if t["type"] not in ("image", "sol", "tout_en_un"):
            IMAGES.arreter()  # un seul modèle en mémoire à la fois
        t["resultat"], t["message"] = _executeurs[t["type"]](t, p)
        t["etat"], t["progression"] = "fini", 1.0
        duree = time.time() - t["debut"]
        if t.get("modele") and t["type"] != "tout_en_un":
            n = int(t["params"].get("nombre", 1)) if t["type"] == "image" else 1
            registre.mesurer(t["modele"], duree / max(n, 1))
    except Exception as e:
        traceback.print_exc()
        t["etat"], t["message"] = "échec", f"{type(e).__name__} : {e}"[:400]
    finally:
        t["fin"] = time.time()
        if os.path.exists(C["verrou_atelier"]):
            os.remove(C["verrou_atelier"])
        sauver()
        if p is not None:
            projets.historiser(p, t)


def demarrer():
    reprendre()
    sauver()
    threading.Thread(target=boucle, daemon=True).start()
