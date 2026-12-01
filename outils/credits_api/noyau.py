"""Cœur des crédits API : barème, journal des dépenses, plafonds et rapport.

Bibliothèque standard seulement. Le journal est un fichier JSONL local, hors dépôt :
une ligne par appel, avec l'usage, le modèle, les jetons et le coût en dollars.
"""
from __future__ import annotations

import datetime as _dt
import json
import os
import threading
from pathlib import Path

ICI = Path(__file__).resolve().parent
_VERROU = threading.Lock()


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


def enregistrer(usage: str, modele: str, jetons: dict, lot: bool = False,
                note: str = "", bareme: dict | None = None) -> float:
    """Ajoute une dépense au journal et rend son coût. Sert aussi aux lots récupérés plus tard."""
    bareme = bareme or charger_bareme()
    montant = cout(bareme, modele, jetons, lot)
    entree = {
        "date": _dt.datetime.now().isoformat(timespec="seconds"),
        "usage": usage, "modele": modele, "lot": lot,
        "jetons": {k: jetons.get(k, 0) or 0 for k in (
            "input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens", "output_tokens")},
        "cout": round(montant, 6),
        "simulation": simulation_active(),
    }
    if note:
        entree["note"] = note[:200]
    chemin = chemin_journal()
    with _VERROU:
        chemin.parent.mkdir(parents=True, exist_ok=True)
        with open(chemin, "a", encoding="utf-8") as f:
            f.write(json.dumps(entree, ensure_ascii=False) + "\n")
    return montant


# ---------------------------------------------------------------- plafonds

def etat(bareme: dict | None = None, maintenant: _dt.datetime | None = None) -> dict:
    """Dépenses de la période, par usage, avec ce qui reste et la part de réserve prise."""
    bareme = bareme or charger_bareme()
    debut = debut_periode(maintenant, bareme.get("jour_renouvellement", 1))
    depenses: dict[str, float] = {}
    appels: dict[str, int] = {}
    for e in lire_journal(debut):
        depenses[e["usage"]] = depenses.get(e["usage"], 0.0) + float(e.get("cout", 0))
        appels[e["usage"]] = appels.get(e["usage"], 0) + 1
    usages = {}
    reserve_prise = 0.0
    for nom, u in bareme["usages"].items():
        d = depenses.get(nom, 0.0)
        depasse = max(0.0, d - u["plafond"])
        if u.get("prioritaire"):
            reserve_prise += depasse
        usages[nom] = {
            "nom": u.get("nom", nom), "plafond": u["plafond"], "depense": round(d, 4),
            "reste": round(max(0.0, u["plafond"] - d), 4), "appels": appels.get(nom, 0),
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
        "reste_global": round(max(0.0, bareme["plafond_global"] - total), 4),
        "reserve": {"montant": bareme.get("reserve", 0), "prise": round(reserve_prise, 4),
                    "reste": round(max(0.0, bareme.get("reserve", 0) - reserve_prise), 4)},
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
    """Lève PlafondAtteint si l'appel (coût maximal estimé) ne tient pas dans ce qui reste."""
    bareme = bareme or charger_bareme()
    e = etat(bareme)
    if not e["actif"]:
        raise PlafondAtteint(usage, "Crédits API coupés (bareme.json actif=false ou fichier ARRET).")
    if usage not in bareme["usages"]:
        raise PlafondAtteint(usage, f"Usage inconnu du barème : {usage}.")
    if not bareme["usages"][usage].get("actif", True):
        raise PlafondAtteint(usage, f"Usage coupé dans le barème : {usage}.")
    reste = disponible(usage, bareme, e)
    if estimation > reste:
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
