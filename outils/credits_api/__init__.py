"""Crédits API Claude du projet Pacte de Cendre (P-92).

Tout appel à l'API Claude dans le projet passe par ce module : il vérifie l'enveloppe de
l'usage AVANT l'appel, note le coût réel APRÈS, et s'arrête seul quand le plafond est atteint.
Barème : bareme.json (validé par jonathan le 01/12/2026). Mode d'emploi : README.md.

Interface :
    appeler(usage, messages, ...) -> Reponse           lève PlafondAtteint / ApiAbsente
    controle_visuel(images, description, ...) -> dict  ne lève jamais
    traduire_prompt(texte_fr, categorie) -> dict       ne lève jamais
    disponible(usage) -> float                         dollars encore utilisables
    rapport() -> dict, rapport_texte() -> str          état de la période
    enregistrer(usage, modele, jetons, lot=True)       pour les lots récupérés plus tard
Mode sans réseau : CREDITS_API_SIMULATION=1 (ou simulation=True).
"""
from .appel import Reponse, appeler
from .noyau import (ApiAbsente, ErreurCredits, PlafondAtteint, charger_bareme, disponible,
                    enregistrer, rapport, rapport_texte, simulation_active)
from .usages import controle_visuel, traduire_prompt

__all__ = [
    "ApiAbsente", "ErreurCredits", "PlafondAtteint", "Reponse", "appeler", "charger_bareme",
    "controle_visuel", "disponible", "enregistrer", "rapport", "rapport_texte",
    "simulation_active", "traduire_prompt",
]
