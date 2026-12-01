"""Travail « controle_vision » : le contrôle d'un résultat par le modèle de vision LOCAL (P-108).

C'est l'Atelier qui crée ces demandes (noyau/vision.py), jamais la page ni Claude : elles passent par la file comme
tout ce qui utilise la carte graphique, avec la priorité la plus basse (après tous les travaux). Le contrôle par
l'API, lui, ne passe pas par ici : il n'a pas besoin de la carte."""
import importlib.util
import os

from noyau import file, simulation, vision
from noyau.config import C
from noyau.outils import lancer

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _lanceur():
    """vision/vision_locale.py, chargé par son chemin (le dossier « vision » n'est pas un paquet, et son nom est
    aussi celui de noyau.vision)."""
    spec = importlib.util.spec_from_file_location("atelier_vision_locale", os.path.join(ICI, "vision", "vision_locale.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _systeme():
    c = vision.credits()
    try:
        return c.usages.SYSTEME_CONTROLE  # la même grille que le contrôle par l'API
    except AttributeError:
        return ("Tu es le contrôleur qualité visuel d'un jeu vidéo. Cherche les vrais défauts visibles des images "
                "(anatomie, matière, géométrie, texture perdue, écart avec la description). note : 0 (inutilisable) "
                "à 10 (parfait). ok = true si rien n'empêche de l'utiliser.")


def regarder(t, p, fiche, images):
    q = t["params"]
    return regarder_direct(fiche, images, q.get("description", ""), q.get("contexte", ""))


def regarder_direct(fiche, images, description="", contexte=""):
    """Le modèle local regarde ces images maintenant (la carte est prise le temps de la réponse) et rend son verdict.
    Sert à la demande « controle_vision » et à la boucle « contrôler, corriger, recontrôler » d'un travail en cours."""
    q = {"description": description, "contexte": contexte}
    with file.carte("vision:" + str(fiche.get("moteur") or "local")):
        if fiche.get("moteur") == "simulation":
            return simulation.verdict_vision(images, description, contexte)
        lanceur = _lanceur()
        chemins, manquants = vision.fichiers_locaux(fiche)
        if manquants:
            raise RuntimeError("modèle de vision local : " + ", ".join(manquants) + " introuvable")
        texte = lanceur.consigne(_systeme(), q.get("description", ""), q.get("contexte", ""))
        options = fiche.get("options") if isinstance(fiche.get("options"), list) else None
        # Le programme charge le modèle, répond et s'arrête : la carte est rendue à la fin de ce bloc.
        out = lancer(lanceur.commande(chemins["programme"], chemins["poids"], chemins["projecteur"], images, texte,
                                      options), int(C.get("vision_delai_s", 600)))
    try:
        return lanceur.verdict_de(out)
    except ValueError:
        raise RuntimeError("modèle de vision local : pas de verdict lisible. " + out[-400:]) from None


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
