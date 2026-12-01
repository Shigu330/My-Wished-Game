"""Cœur des crédits API : barème, journal des dépenses, plafonds et rapport.

Bibliothèque standard seulement. Le journal est un fichier JSONL local, hors dépôt :
une ligne par appel, avec l'usage, le modèle, les jetons et le coût en dollars.

Plafonds stricts, même avec des appels en parallèle (plusieurs fils ou processus) : avant
l'appel, le coût maximal estimé est RÉSERVÉ dans le journal sous un verrou de fichier (la
vérification et la réservation sont un seul geste). Après la réponse, la dépense réelle
remplace la réservation ; si l'appel échoue, la réservation est annulée.
"""
from __future__ import annotations

import contextlib
import datetime as _dt
import json
import math
import os
import threading
import time
import uuid
from pathlib import Path

ICI = Path(__file__).resolve().parent
_VERROU = threading.Lock()
# Une réservation sans suite (processus tué) cesse de compter après ce délai : un appel dure
# au plus ~16 min (3 essais de 300 s et les attentes entre eux).
DUREE_RESERVATION = _dt.timedelta(hours=1)


class ErreurCredits(Exception):
    """Base des erreurs du module."""


class PlafondAtteint(ErreurCredits):
    """L'enveloppe de l'usage (ou le plafond global) ne couvre pas cet appel."""

    def __init__(self, usage: str, message: str):
        super().__init__(message)
        self.usage = usage


class ApiAbsente(ErreurCredits):
    """Pas de clé API, module coupé, ou erreur réseau / API."""


# ---------------------------------------------------------------- réglages

def dossier_local() -> Path:
    """Dossier local hors dépôt : clé, journal. CREDITS_API_DOSSIER le remplace."""
    env = os.environ.get("CREDITS_API_DOSSIER")
    if env:
        return Path(env)
    return Path.home() / ".pacte_de_cendre" / "credits_api"


def simulation_active() -> bool:
    return os.environ.get("CREDITS_API_SIMULATION", "") not in ("", "0", "non", "false")


def charger_bareme() -> dict:
    """bareme.json du dépôt, éventuellement remplacé par CREDITS_API_BAREME (chemin)."""
    chemin = Path(os.environ.get("CREDITS_API_BAREME") or ICI / "bareme.json")
    with open(chemin, encoding="utf-8") as f:
        return json.load(f)


def lire_cle() -> str | None:
    """ANTHROPIC_API_KEY, sinon le fichier cle_api.txt du dossier local. Jamais affichée."""
    cle = os.environ.get("ANTHROPIC_API_KEY", "").strip()
    if cle:
        return cle
    fichier = Path(os.environ.get("CREDITS_API_CLE_FICHIER") or dossier_local() / "cle_api.txt")
    try:
        cle = fichier.read_text(encoding="utf-8").strip()
    except OSError:
        return None
    return cle or None


def chemin_journal() -> Path:
    env = os.environ.get("CREDITS_API_JOURNAL")
    if env:
        return Path(env)
    nom = "journal_simulation.jsonl" if simulation_active() else "journal.jsonl"
    return dossier_local() / nom


def chemin_arret() -> Path:
    return dossier_local() / "ARRET"


def arret_demande() -> bool:
    return chemin_arret().exists()


# ---------------------------------------------------------------- période

def debut_periode(maintenant: _dt.datetime | None = None, jour: int = 1) -> _dt.date:
    """Premier jour de la période en cours (mois qui commence le jour `jour`)."""
    m = (maintenant or _dt.datetime.now()).date()
    jour = max(1, min(28, int(jour)))
    if m.day >= jour:
        return m.replace(day=jour)
    annee, mois = (m.year, m.month - 1) if m.month > 1 else (m.year - 1, 12)
    return _dt.date(annee, mois, jour)


def fin_periode(debut: _dt.date) -> _dt.date:
    annee, mois = (debut.year, debut.month + 1) if debut.month < 12 else (debut.year + 1, 1)
    return _dt.date(annee, mois, debut.day)


# ---------------------------------------------------------------- coûts

def tarif(bareme: dict, modele: str) -> dict:
    tarifs = bareme.get("tarifs", {})
    if modele in tarifs:
        return tarifs[modele]
    # Modèle inconnu (ex. variante datée renvoyée par l'API) : on prend le plus cher connu.
    for nom in sorted(tarifs, key=len, reverse=True):
        if not nom.startswith("_") and modele.startswith(nom):
            return tarifs[nom]
    return max((t for n, t in tarifs.items() if not n.startswith("_")), key=lambda t: t["sortie"])


def cout(bareme: dict, modele: str, jetons: dict, lot: bool = False) -> float:
    """Coût en dollars d'un appel, à partir du champ `usage` de la réponse API."""
    t = tarif(bareme, modele)
    entree = jetons.get("input_tokens", 0) or 0
    ecrit = jetons.get("cache_creation_input_tokens", 0) or 0
    lu = jetons.get("cache_read_input_tokens", 0) or 0
    sortie = jetons.get("output_tokens", 0) or 0
    total = (entree * t["entree"] + ecrit * t["entree"] * 1.25
             + lu * t["cache_lu"] + sortie * t["sortie"]) / 1_000_000
    return total * (0.5 if lot else 1.0)


# ---------------------------------------------------------------- journal

def lire_journal(depuis: _dt.date | None = None) -> list[dict]:
    chemin = chemin_journal()
    lignes = []
    try:
        with open(chemin, encoding="utf-8") as f:
            for ligne in f:
                ligne = ligne.strip()
                if not ligne:
                    continue
                try:
                    e = json.loads(ligne)
                except json.JSONDecodeError:
                    continue
                if depuis and e.get("date", "")[:10] < depuis.isoformat():
                    continue
                lignes.append(e)
    except FileNotFoundError:
        pass
    return lignes


@contextlib.contextmanager
def verrou_journal():
    """Verrou exclusif entre fils ET processus (fichier journal.verrou à côté du journal)."""
    chemin = chemin_journal()
    chemin.parent.mkdir(parents=True, exist_ok=True)
    verrou = chemin.with_name(chemin.name + ".verrou")
    with _VERROU:
        with open(verrou, "a+b") as f:
            if os.name == "nt":
                import msvcrt
                while True:
                    try:
                        f.seek(0)
                        msvcrt.locking(f.fileno(), msvcrt.LK_LOCK, 1)
                        break
                    except OSError:
                        time.sleep(0.05)
                try:
                    yield
                finally:
                    f.seek(0)
                    msvcrt.locking(f.fileno(), msvcrt.LK_UNLCK, 1)
            else:
                import fcntl
                fcntl.flock(f.fileno(), fcntl.LOCK_EX)
                try:
                    yield
                finally:
                    fcntl.flock(f.fileno(), fcntl.LOCK_UN)


def _ecrire(entree: dict) -> None:
    """Ajoute une ligne au journal. À appeler sous verrou_journal()."""
    with open(chemin_journal(), "a", encoding="utf-8") as f:
        f.write(json.dumps(entree, ensure_ascii=False) + "\n")
        f.flush()
        os.fsync(f.fileno())


def _maintenant() -> str:
    return _dt.datetime.now().isoformat(timespec="seconds")


def enregistrer(usage: str, modele: str, jetons: dict, lot: bool = False,
                note: str = "", bareme: dict | None = None,
                reservation: str | None = None) -> float:
    """Ajoute une dépense au journal et rend son coût. Avec `reservation`, la dépense réelle
    remplace la réservation faite avant l'appel. Sert aussi aux lots récupérés plus tard."""
    bareme = bareme or charger_bareme()
    montant = cout(bareme, modele, jetons, lot)
    entree = {
        "date": _maintenant(), "type": "depense",
        "usage": usage, "modele": modele, "lot": lot,
        "jetons": {k: jetons.get(k, 0) or 0 for k in (
            "input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens", "output_tokens")},
        "cout": round(montant, 6),
        "simulation": simulation_active(),
    }
    if reservation:
        entree["reservation"] = reservation
    if note:
        entree["note"] = note[:200]
    with verrou_journal():
        _ecrire(entree)
    return montant


def annuler(reservation: str) -> None:
    """L'appel n'a rien coûté (erreur avant la réponse) : la réservation ne compte plus."""
    with verrou_journal():
        _ecrire({"date": _maintenant(), "type": "annulation", "reservation": reservation})


# ---------------------------------------------------------------- plafonds

def etat(bareme: dict | None = None, maintenant: _dt.datetime | None = None) -> dict:
    """Dépenses de la période, par usage, avec ce qui reste et la part de réserve prise."""
    bareme = bareme or charger_bareme()
    debut = debut_periode(maintenant, bareme.get("jour_renouvellement", 1))
    depenses: dict[str, float] = {}
    appels: dict[str, int] = {}
    reserve_en_cours: dict[str, float] = {}
    lignes = lire_journal(debut)
    closes = {e.get("reservation") for e in lignes
              if e.get("type") in ("depense", "annulation") and e.get("reservation")}
    limite = ((maintenant or _dt.datetime.now()) - DUREE_RESERVATION).isoformat(timespec="seconds")
    for e in lignes:
        genre = e.get("type", "depense")
        if genre == "annulation":
            continue
        u, c = e.get("usage", "?"), float(e.get("cout", 0))
        if genre == "reservation":
            if e.get("id") in closes or e.get("date", "") < limite:
                continue
            reserve_en_cours[u] = reserve_en_cours.get(u, 0.0) + c
        else:
            appels[u] = appels.get(u, 0) + 1
        depenses[u] = depenses.get(u, 0.0) + c
    usages = {}
    reserve_prise = 0.0
    for nom, u in bareme["usages"].items():
        d = depenses.get(nom, 0.0)
        depasse = max(0.0, d - u["plafond"])
        if u.get("prioritaire"):
            reserve_prise += depasse
        usages[nom] = {
            "nom": u.get("nom", nom), "plafond": u["plafond"], "depense": round(d, 4),
            "reste": round(max(0.0, u["plafond"] - d), 6), "appels": appels.get(nom, 0),
            "en_cours": round(reserve_en_cours.get(nom, 0.0), 6),
            "prioritaire": bool(u.get("prioritaire")), "actif": bool(u.get("actif", True)),
        }
    inconnus = {k: round(v, 4) for k, v in depenses.items() if k not in bareme["usages"]}
    total = sum(depenses.values())
    return {
        "periode": {"debut": debut.isoformat(), "fin": fin_periode(debut).isoformat()},
        "actif": bool(bareme.get("actif", True)) and not arret_demande(),
        "arret_manuel": arret_demande(),
        "simulation": simulation_active(),
        "credit_mensuel": bareme.get("credit_mensuel"),
        "plafond_global": bareme["plafond_global"],
        "depense_totale": round(total, 4),
        "reste_global": round(max(0.0, bareme["plafond_global"] - total), 6),
        "reserve": {"montant": bareme.get("reserve", 0), "prise": round(reserve_prise, 6),
                    "reste": round(max(0.0, bareme.get("reserve", 0) - reserve_prise), 6)},
        "usages": usages,
        "usages_inconnus": inconnus,
    }


def disponible(usage: str, bareme: dict | None = None, e: dict | None = None) -> float:
    """Dollars encore utilisables par cet usage (enveloppe, réserve si prioritaire, plafond global)."""
    bareme = bareme or charger_bareme()
    e = e or etat(bareme)
    if not e["actif"] or usage not in e["usages"] or not e["usages"][usage]["actif"]:
        return 0.0
    u = e["usages"][usage]
    possible = u["reste"]
    if u["prioritaire"]:
        possible += e["reserve"]["reste"]
    return max(0.0, min(possible, e["reste_global"]))


def verifier(usage: str, estimation: float, bareme: dict | None = None) -> None:
    """Lève PlafondAtteint si l'appel (coût maximal estimé) ne tient pas dans ce qui reste.
    Ne réserve rien : pour un appel, utiliser reserver()."""
    bareme = bareme or charger_bareme()
    _controler(usage, estimation, bareme, etat(bareme))


def reserver(usage: str, estimation: float, bareme: dict | None = None) -> str:
    """Vérifie ET réserve le coût maximal estimé, en un seul geste sous verrou de fichier.
    Rend l'identifiant de la réservation (à passer à enregistrer() ou annuler()).
    Lève PlafondAtteint si l'appel ne tient pas dans ce qui reste."""
    bareme = bareme or charger_bareme()
    ident = uuid.uuid4().hex
    with verrou_journal():
        _controler(usage, estimation, bareme, etat(bareme))
        _ecrire({"date": _maintenant(), "type": "reservation", "id": ident, "usage": usage,
                 "cout": math.ceil(estimation * 1e6) / 1e6, "simulation": simulation_active()})
    return ident


def _controler(usage: str, estimation: float, bareme: dict, e: dict) -> None:
    if not e["actif"]:
        raise PlafondAtteint(usage, "Crédits API coupés (bareme.json actif=false ou fichier ARRET).")
    if usage not in bareme["usages"]:
        raise PlafondAtteint(usage, f"Usage inconnu du barème : {usage}.")
    if not bareme["usages"][usage].get("actif", True):
        raise PlafondAtteint(usage, f"Usage coupé dans le barème : {usage}.")
    reste = disponible(usage, bareme, e)
    if estimation > reste - 1e-6:
        raise PlafondAtteint(
            usage, f"Plafond atteint pour « {e['usages'][usage]['nom']} » : il reste "
                   f"{reste:.2f} $, l'appel peut coûter jusqu'à {estimation:.2f} $.")


# ---------------------------------------------------------------- rapport

def rapport(bareme: dict | None = None) -> dict:
    """État complet de la période, prêt pour un tableau de bord (JSON)."""
    return etat(bareme)


def rapport_texte(bareme: dict | None = None) -> str:
    e = etat(bareme)
    l = [f"Crédits API, période du {e['periode']['debut']} au {e['periode']['fin']}"
         + (" (SIMULATION)" if e["simulation"] else "")]
    if not e["actif"]:
        l.append("  COUPÉS" + (" (fichier ARRET)" if e["arret_manuel"] else " (barème)"))
    l.append(f"  Dépensé : {e['depense_totale']:.2f} $ sur {e['plafond_global']:.0f} $ "
             f"(reste {e['reste_global']:.2f} $)")
    for nom, u in e["usages"].items():
        marque = "★" if u["prioritaire"] else " "
        coupe = "" if u["actif"] else "  [coupé]"
        l.append(f"  {marque} {u['nom']:<55} {u['depense']:7.2f} / {u['plafond']:3.0f} $"
                 f"  ({u['appels']} appels){coupe}")
    r = e["reserve"]
    l.append(f"  Réserve des usages ★ : {r['prise']:.2f} / {r['montant']:.0f} $ prise")
    for nom, v in e["usages_inconnus"].items():
        l.append(f"  ? usage inconnu {nom} : {v:.2f} $")
    return "\n".join(l)
