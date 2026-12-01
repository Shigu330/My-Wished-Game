"""Ligne de commande (lancer depuis le dossier outils) :

    python -m credits_api rapport          état de la période (--json pour le JSON)
    python -m credits_api tester           un tout petit appel (Haiku, < 0,001 $) pour vérifier la clé
    python -m credits_api arret            coupe tous les appels (crée le fichier ARRET)
    python -m credits_api reprise          les réautorise
    python -m credits_api controle IMG...  contrôle visuel d'images (usage controle_atelier)
    python -m credits_api manuel           demandes mises de côté (mode manuel), à traiter au forfait
"""
from __future__ import annotations

import json
import sys

from . import noyau
from .appel import appeler
from .modes import lister_manuel
from .usages import controle_visuel


def main(args: list[str]) -> int:
    commande = args[0] if args else "rapport"
    if commande == "rapport":
        print(json.dumps(noyau.rapport(), ensure_ascii=False, indent=1)
              if "--json" in args else noyau.rapport_texte())
    elif commande == "tester":
        cle = noyau.lire_cle()
        if not cle and not noyau.simulation_active():
            print("Pas de clé trouvée (ANTHROPIC_API_KEY ou", noyau.dossier_local() / "cle_api.txt", ")")
            return 1
        try:
            r = appeler("prompts_atelier", "Réponds seulement : OK", max_tokens=300, note="test de clé")
        except noyau.ErreurCredits as e:
            print("Échec :", e)
            return 1
        print(("(simulation, aucun appel réel) " if r.simulation else "")
              + f"Clé valide. Réponse : {r.texte.strip()!r} · modèle {r.modele} · coût {r.cout:.5f} $")
    elif commande == "arret":
        noyau.chemin_arret().parent.mkdir(parents=True, exist_ok=True)
        noyau.chemin_arret().write_text("Appels API coupés à la main.\n", encoding="utf-8")
        print("Crédits API coupés. « reprise » pour les réautoriser.")
    elif commande == "reprise":
        noyau.chemin_arret().unlink(missing_ok=True)
        print("Crédits API réautorisés (dans les limites du barème).")
    elif commande == "controle":
        print(json.dumps(controle_visuel(args[1:]), ensure_ascii=False, indent=1))
    elif commande == "manuel":
        demandes = lister_manuel()
        print(f"{len(demandes)} demande(s) en attente.")
        for d in demandes:
            print(f"  {d['id']}  {d['fonction']}  {d['dossier']}")
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
