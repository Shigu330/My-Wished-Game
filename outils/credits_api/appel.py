"""Appel à l'API Claude (Messages) avec contrôle du plafond avant, et enregistrement du coût après.

Bibliothèque standard seulement (urllib) : l'Atelier tourne dans un venv du PC sans dépendance
réseau, et la CI n'a rien à installer. Le mode simulation (CREDITS_API_SIMULATION=1 ou
simulation=True) ne fait aucun appel réseau : il rend une réponse factice et compte un coût estimé
dans un journal à part.
"""
from __future__ import annotations

import base64
import json
import os
import socket
import struct
import time
import urllib.error
import urllib.request
from dataclasses import dataclass, field
from pathlib import Path

from . import noyau

URL = "https://api.anthropic.com/v1/messages"
VERSION_API = "2026-10-21"
BETA_REPLI = "server-side-fallback-2026-07-01"
MAX_OCTETS_IMAGE = 5 * 1024 * 1024
JETONS_IMAGE_MAX = 4800  # estimation prudente d'une grande image


@dataclass
class Reponse:
    texte: str
    modele: str
    cout: float
    jetons: dict
    arret: str  # stop_reason de l'API : end_turn, max_tokens, refusal…
    simulation: bool = False
    brut: dict = field(default_factory=dict, repr=False)


# ---------------------------------------------------------------- images

def taille_png(donnees: bytes) -> tuple[int, int] | None:
    if donnees[:8] == b"\x89PNG\r\n\x1a\n" and len(donnees) >= 24:
        return struct.unpack(">II", donnees[16:24])
    return None


def bloc_image(chemin: str | Path) -> tuple[dict, int]:
    """Bloc image base64 pour l'API et estimation de ses jetons. Lève ValueError si trop gros."""
    chemin = Path(chemin)
    donnees = chemin.read_bytes()
    if len(donnees) > MAX_OCTETS_IMAGE:
        raise ValueError(f"Image trop lourde pour l'API (> 5 Mo) : {chemin.name}")
    ext = chemin.suffix.lower()
    types = {".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp"}
    if ext not in types:
        raise ValueError(f"Format d'image non pris en charge : {chemin.name}")
    dims = taille_png(donnees)
    jetons = min(JETONS_IMAGE_MAX, dims[0] * dims[1] // 750 + 1) if dims else JETONS_IMAGE_MAX
    bloc = {"type": "image", "source": {"type": "base64", "media_type": types[ext],
                                        "data": base64.b64encode(donnees).decode("ascii")}}
    return bloc, jetons


# ---------------------------------------------------------------- estimation

def estimer_jetons_entree(system: str | None, messages: list[dict], jetons_images: int = 0) -> int:
    """Estimation large (≈ 2 caractères par jeton, plus les images) : on préfère trop réserver."""
    texte = len(system or "")
    for m in messages:
        c = m.get("content")
        if isinstance(c, str):
            texte += len(c)
        elif isinstance(c, list):
            for b in c:
                if b.get("type") == "text":
                    texte += len(b.get("text", ""))
    return texte // 2 + 100 + jetons_images


def estimer_cout(bareme: dict, modele: str, jetons_entree: int, max_tokens: int, lot=False,
                 repli: bool = False) -> float:
    """Coût maximal : toute l'entrée écrite en cache, toute la sortie utilisée. Avec le repli
    automatique, l'API peut finir sur un autre modèle : on compte alors le plus cher connu."""
    jetons = {"cache_creation_input_tokens": jetons_entree, "output_tokens": max_tokens}
    montant = noyau.cout(bareme, modele, jetons, lot)
    if repli:
        for nom in bareme.get("tarifs", {}):
            if not nom.startswith("_"):
                montant = max(montant, noyau.cout(bareme, nom, jetons, lot))
    return montant


# ---------------------------------------------------------------- appel

def _requete(cle: str, corps: dict, beta: list[str], delai: float) -> dict:
    entetes = {"content-type": "application/json", "x-api-key": cle, "anthropic-version": VERSION_API}
    if beta:
        entetes["anthropic-beta"] = ",".join(beta)
    donnees = json.dumps(corps).encode("utf-8")
    derniere = None
    for essai in range(3):
        req = urllib.request.Request(URL, data=donnees, headers=entetes, method="POST")
        try:
            with urllib.request.urlopen(req, timeout=delai) as r:
                return json.loads(r.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            detail = e.read().decode("utf-8", "replace")[:500]
            derniere = noyau.ApiAbsente(f"API Claude : erreur {e.code} : {detail}")
            if e.code not in (408, 409, 429) and e.code < 500:
                raise derniere from None
            attente = float(e.headers.get("retry-after") or 2 ** (essai + 1))
        except (urllib.error.URLError, socket.timeout, TimeoutError, ConnectionError) as e:
            derniere = noyau.ApiAbsente(f"API Claude injoignable : {e}")
            attente = 2 ** (essai + 1)
        time.sleep(min(attente, 30))
    raise derniere


def _simuler(modele: str, jetons_entree: int, max_tokens: int, simulation_texte: str | None) -> dict:
    """Réponse factice au pire cas (toute l'entrée estimée, toute la sortie permise), pour que
    les essais de plafond en simulation soient aussi stricts qu'en vrai.
    CREDITS_API_SIMULATION_DELAI (secondes) imite la durée d'un vrai appel."""
    delai = float(os.environ.get("CREDITS_API_SIMULATION_DELAI") or 0)
    if delai > 0:
        time.sleep(delai)
    texte = simulation_texte if simulation_texte is not None else "Réponse simulée."
    return {"model": modele, "stop_reason": "end_turn",
            "content": [{"type": "text", "text": texte}],
            "usage": {"input_tokens": jetons_entree, "output_tokens": max_tokens}}


def appeler(usage: str, messages: list[dict] | str, *, system: str | None = None,
            images: list[str | Path] | None = None, modele: str | None = None,
            max_tokens: int | None = None, effort: str | None = None,
            schema: dict | None = None, cache: bool = True, simulation: bool | None = None,
            simulation_texte: str | None = None, delai: float = 300.0, note: str = "") -> Reponse:
    """Un appel à Claude pour `usage` (clé de bareme.json).

    - messages : texte (un seul message utilisateur) ou liste de messages de l'API.
    - images : chemins ajoutés en tête du dernier message utilisateur.
    - schema : JSON Schema de la réponse (sorties structurées) ; le texte rendu est alors du JSON.
    Lève PlafondAtteint (plafond, usage coupé) ou ApiAbsente (pas de clé, réseau, erreur API).
    """
    bareme = noyau.charger_bareme()
    if usage not in bareme["usages"]:
        raise noyau.PlafondAtteint(usage, f"Usage inconnu du barème : {usage}.")
    reglage = bareme["usages"][usage]
    modele = modele or reglage["modele"]
    max_tokens = max_tokens or reglage.get("max_tokens", 4000)
    effort = effort or reglage.get("effort")
    simulation = noyau.simulation_active() if simulation is None else simulation

    if isinstance(messages, str):
        messages = [{"role": "user", "content": messages}]
    messages = [dict(m) for m in messages]
    jetons_images = 0
    if images:
        blocs = []
        for chemin in images:
            bloc, j = bloc_image(chemin)
            blocs.append(bloc)
            jetons_images += j
        dernier = messages[-1]
        contenu = dernier["content"]
        if isinstance(contenu, str):
            contenu = [{"type": "text", "text": contenu}]
        dernier["content"] = blocs + list(contenu)

    jetons_entree = estimer_jetons_entree(system, messages, jetons_images)
    repli = modele.startswith(("claude-opus-5", "claude-sonnet-5-5", "claude-fable"))

    corps: dict = {"model": modele, "max_tokens": max_tokens, "messages": messages}
    if system:
        corps["system"] = system
    if cache:
        corps["cache_control"] = {"type": "ephemeral"}
    config = {}
    if effort:
        config["effort"] = effort
    if schema:
        config["format"] = {"type": "json_schema", "schema": schema}
    if config:
        corps["output_config"] = config
    beta = []
    if repli:
        # Si un filtre de sécurité refuse à tort, l'API relance sur un modèle de repli.
        corps["fallbacks"] = "default"
        beta.append(BETA_REPLI)

    cle = None
    if not simulation:
        cle = noyau.lire_cle()
        if not cle:
            raise noyau.ApiAbsente(
                "Pas de clé API : définir ANTHROPIC_API_KEY ou créer le fichier "
                f"{noyau.dossier_local() / 'cle_api.txt'} (voir outils/credits_api/README.md).")

    # Vérification et réservation du pire cas en un seul geste (appels parallèles compris).
    estimation = estimer_cout(bareme, modele, jetons_entree, max_tokens, repli=repli)
    reservation = noyau.reserver(usage, estimation, bareme)
    try:
        if simulation:
            brut = _simuler(modele, jetons_entree, max_tokens, simulation_texte)
        else:
            brut = _requete(cle, corps, beta, delai)
    except BaseException:
        noyau.annuler(reservation)
        raise

    modele_reel = brut.get("model", modele)
    jetons = brut.get("usage", {})
    montant = noyau.enregistrer(usage, modele_reel, jetons, note=note, bareme=bareme,
                               reservation=reservation)
    texte = "".join(b.get("text", "") for b in brut.get("content", []) if b.get("type") == "text")
    return Reponse(texte=texte, modele=modele_reel, cout=montant, jetons=jetons,
                   arret=brut.get("stop_reason", ""), simulation=simulation, brut=brut)
