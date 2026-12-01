"""Modes sans crédit API (P-109) : chaque usage choisit son fournisseur.

- api       : l'API Claude, dans les limites du barème (crédits).
- local     : un modèle sur la carte graphique du PC, fourni par l'Atelier IA via
              definir_fournisseur_local() (gratuit). Il peut répondre « en file » : l'Atelier
              écrit alors le résultat plus tard, quand la carte est libre.
- auto      : l'API tant que l'enveloppe le permet, puis le local.
- manuel    : la demande est mise de côté (dossier manuel/attente) pour qu'une session Claude
              la traite avec le forfait, sans crédit API.
- desactive : rien n'est fait.
"""
from __future__ import annotations

import datetime as _dt
import json
import shutil
import uuid
from pathlib import Path
from typing import Callable

from . import noyau

MODES = ("api", "local", "auto", "manuel", "desactive")
_LOCAL: dict[str, Callable | None] = {"controle_visuel": None, "traduire_prompt": None}


def definir_fournisseur_local(controle_visuel: Callable | None = None,
                              traduire_prompt: Callable | None = None) -> None:
    """Branché par l'Atelier au démarrage. Chaque fonction reçoit les mêmes arguments nommés
    que la fonction publique (sans simulation ni mode) et rend le même dictionnaire, avec
    "modele" = nom du modèle local et "cout" = 0. None retire le fournisseur."""
    _LOCAL["controle_visuel"] = controle_visuel
    _LOCAL["traduire_prompt"] = traduire_prompt


def fournisseur_local(fonction: str) -> Callable | None:
    return _LOCAL.get(fonction)


def mode_de(usage: str, mode: str | None = None) -> str:
    if mode:
        return mode
    try:
        u = noyau.charger_bareme()["usages"].get(usage, {})
    except (OSError, ValueError):
        u = {}
    return u.get("mode", "auto")


def _local(fonction: str, arguments: dict) -> dict:
    f = _LOCAL.get(fonction)
    if f is None:
        return {"fait": False, "raison": "modèle local non installé", "cause": "local_absent"}
    try:
        r = dict(f(**arguments))
    except Exception as e:  # le fournisseur local ne doit jamais casser l'appelant
        return {"fait": False, "raison": f"modèle local en erreur : {e}", "cause": "local_erreur"}
    r.setdefault("cout", 0.0)
    r["fournisseur"] = "local"
    return r


def executer(fonction: str, usage: str, mode: str | None, arguments: dict,
             appel_api: Callable[[], dict]) -> dict:
    mode = mode_de(usage, mode)
    if mode not in MODES:
        return {"fait": False, "raison": f"mode inconnu : {mode}", "cause": "autre"}
    if mode == "desactive":
        return {"fait": False, "raison": "usage désactivé", "cause": "desactive"}
    if mode == "manuel":
        return mettre_de_cote(fonction, usage, arguments)
    if mode == "local":
        return _local(fonction, arguments)
    r = appel_api()
    if r.get("fait"):
        r["fournisseur"] = "api"
        return r
    if mode == "auto" and r.get("cause") in ("plafond", "api_absente"):
        local = _local(fonction, arguments)
        if local.get("fait") or local.get("cause") not in ("local_absent",):
            local["raison_api"] = r.get("raison")
            return local
    return r


# ---------------------------------------------------------------- mode manuel

def dossier_manuel() -> Path:
    return noyau.dossier_local() / "manuel"


def mettre_de_cote(fonction: str, usage: str, arguments: dict) -> dict:
    """Écrit la demande (et une copie des images) dans manuel/attente/<id>/demande.json."""
    ident = _dt.datetime.now().strftime("%Y%m%d-%H%M%S") + "_" + usage + "_" + uuid.uuid4().hex[:6]
    dossier = dossier_manuel() / "attente" / ident
    try:
        dossier.mkdir(parents=True, exist_ok=True)
        donnees = {}
        for cle, valeur in arguments.items():
            if cle == "images":
                noms = []
                for i, chemin in enumerate(valeur):
                    nom = f"{i:02d}_{Path(chemin).name}"
                    shutil.copy2(chemin, dossier / nom)
                    noms.append(nom)
                donnees["images"] = noms
                donnees["images_origine"] = [str(c) for c in valeur]
            else:
                donnees[cle] = valeur
        demande = {"id": ident, "fonction": fonction, "usage": usage,
                   "date": _dt.datetime.now().isoformat(timespec="seconds"), "arguments": donnees}
        (dossier / "demande.json").write_text(json.dumps(demande, ensure_ascii=False, indent=1),
                                              encoding="utf-8")
    except OSError as e:
        return {"fait": False, "raison": f"mise de côté impossible : {e}", "cause": "autre"}
    return {"fait": False, "raison": "en attente (manuel)", "cause": "manuel", "demande": ident}


def lister_manuel() -> list[dict]:
    """Demandes en attente, de la plus ancienne à la plus récente."""
    attente = dossier_manuel() / "attente"
    demandes = []
    for d in sorted(attente.glob("*/demande.json")) if attente.exists() else []:
        try:
            demande = json.loads(d.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        demande["dossier"] = str(d.parent)
        demandes.append(demande)
    return demandes


def repondre_manuel(ident: str, resultat: dict) -> Path:
    """Range la réponse (même format que la fonction publique, fournisseur « manuel », coût 0)
    et déplace la demande dans manuel/faites/."""
    source = dossier_manuel() / "attente" / ident
    if not source.is_dir():
        raise FileNotFoundError(f"Demande inconnue : {ident}")
    resultat = {**resultat, "fournisseur": "manuel", "cout": 0.0}
    (source / "reponse.json").write_text(json.dumps(resultat, ensure_ascii=False, indent=1),
                                         encoding="utf-8")
    cible = dossier_manuel() / "faites" / ident
    cible.parent.mkdir(parents=True, exist_ok=True)
    shutil.move(str(source), str(cible))
    return cible


def reponse_manuelle(ident: str) -> dict | None:
    """La réponse d'une demande manuelle, si elle a été traitée."""
    f = dossier_manuel() / "faites" / ident / "reponse.json"
    try:
        return json.loads(f.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
