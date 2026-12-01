"""Travail « controle_vision » : le contrôle d'un résultat par le modèle de vision LOCAL (P-108).

C'est l'Atelier qui crée ces demandes (noyau/vision.py), jamais la page ni Claude : elles passent par la file comme
tout ce qui utilise la carte graphique, avec la priorité la plus basse (après tous les travaux). Le contrôle par
l'API, lui, ne passe pas par ici : il n'a pas besoin de la carte."""
import os

from noyau import file, simulation, vision
from noyau.config import C, python_venv
from noyau.outils import lancer, lire_json
from noyau.stockage import ecrire_json

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONSIGNE_JSON = ("\nRéponds par un seul objet JSON, sans texte autour : {\"ok\": true ou false, \"note\": entier de 0 à "
                 "10, \"defauts\": [phrases courtes en français], \"resume\": \"une phrase en français\"}.")


def _systeme():
    c = vision.credits()
    try:
        return c.usages.SYSTEME_CONTROLE + CONSIGNE_JSON  # la même grille que le contrôle par l'API
    except AttributeError:
        return ("Tu es le contrôleur qualité visuel d'un jeu vidéo. Cherche les vrais défauts visibles des images "
                "(anatomie, matière, géométrie, texture perdue, écart avec la description)." + CONSIGNE_JSON)


def regarder(t, p, fiche, images):
    q = t["params"]
    with file.carte("vision:" + str(fiche.get("moteur") or "local")):
        if simulation.active():
            return simulation.verdict_vision(images, q.get("description", ""))
        travail = os.path.join(p["resultats"], "travail")
        os.makedirs(travail, exist_ok=True)
        demande, sortie = os.path.join(travail, f"vision_{t['id']}.json"), os.path.join(travail, f"vision_{t['id']}_verdict.json")
        if os.path.exists(sortie):
            os.remove(sortie)
        ecrire_json(demande, {"images": images, "description": q.get("description", ""),
                              "contexte": q.get("contexte", ""), "systeme": _systeme(),
                              "poids": os.path.join(C["local"], "poids_vision", str(fiche.get("dossier_poids") or
                                                                                    fiche.get("moteur") or "")),
                              "sortie": sortie})
        out = lancer([python_venv(fiche.get("venv") or "venv_vision"), os.path.join(ICI, "vision", "vision_locale.py"),
                      demande], 1800)
    v = lire_json(sortie, None)
    if not isinstance(v, dict) or "note" not in v:
        raise RuntimeError("modèle de vision local : pas de verdict lisible. " + out[-400:])
    return {"ok": bool(v.get("ok")), "note": max(0, min(10, int(v.get("note") or 0))),
            "defauts": [str(d)[:300] for d in (v.get("defauts") or [])][:20], "resume": str(v.get("resume") or "")[:400]}


def faire(t, p):
    q = t["params"]
    ident, fiche = vision.modele_local()
    if not ident:
        raise RuntimeError(str(fiche))
    images = [f for f in q.get("images") or [] if os.path.isfile(str(f))]
    if not images:
        raise RuntimeError("les images à contrôler n'existent plus")
    file.progresser(t, "le modèle de vision regarde le résultat", 0.2)
    v = file.etape(t, "vision", lambda: regarder(t, p, fiche, images))
    verdict = vision.noter(p, q["cle"], dict(v, fait=True, fournisseur="local", modele=fiche.get("nom") or ident,
                                             cout=0.0, demande=q.get("pour") or "", demande_controle=t["id"],
                                             reglage=vision.reglages()["controle"],
                                             images=[os.path.basename(f) for f in images],
                                             empreinte=q.get("empreinte") or vision._empreinte(images)))
    if q.get("pour") and not file.cles_vision(q["pour"]):
        file.noter_vision(q["pour"], [q["cle"]])
    file.rafraichir_vision(t["projet"], q["cle"])
    return {"vision": verdict, "cle": q["cle"]}, "Contrôle local : " + vision.resume(verdict)
