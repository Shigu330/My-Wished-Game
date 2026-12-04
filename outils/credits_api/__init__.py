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
    reserver(usage, estimation) -> id                  réserve le pire cas d'un lot (avant envoi)
    enregistrer(usage, modele, jetons, lot=True, reservation=id)   coût réel d'un lot récupéré
    annuler(id)                                        lot abandonné
    definir_fournisseur_local(controle_visuel=f1, traduire_prompt=f2)   modèle local (Atelier)
    lister_manuel(), repondre_manuel(id, resultat), reponse_manuelle(id)  mode manuel
Modes par usage (bareme.json) : api, local, auto, manuel, desactive (P-109).
Mode sans réseau : CREDITS_API_SIMULATION=1 (ou simulation=True).
"""
from .appel import Reponse, appeler
from .noyau import (ApiAbsente, ErreurCredits, PlafondAtteint, annuler, charger_bareme,
                    disponible, enregistrer, reserver, rapport, rapport_texte, simulation_active)
from .modes import (definir_fournisseur_local, lister_manuel, repondre_manuel,
                    reponse_manuelle)
from .usages import controle_visuel, reperer_yeux, traduire_prompt

__all__ = [
    "ApiAbsente", "ErreurCredits", "PlafondAtteint", "Reponse", "annuler", "appeler", "reserver", "charger_bareme",
    "controle_visuel", "reperer_yeux", "definir_fournisseur_local", "disponible", "lister_manuel",
    "repondre_manuel", "reponse_manuelle", "enregistrer", "rapport", "rapport_texte",
    "simulation_active", "traduire_prompt",
]
