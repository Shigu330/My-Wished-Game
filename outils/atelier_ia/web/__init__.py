"""Partie web de l'Atelier : monte l'API JSON, les pages (Galerie, Tout-en-un, comparaison, tableau de bord) et
les dossiers servis sur l'application FastAPI, avant l'interface Gradio (montée sur « / »)."""
from fastapi.staticfiles import StaticFiles

from noyau.config import C


def monter(app):
    from . import api, pages, tableau
    app.mount("/nuit", StaticFiles(directory=C["nuit"]), name="nuit")
    app.mount("/jeu", StaticFiles(directory=C["jeu_galerie"]), name="jeu")
    app.mount("/projets", StaticFiles(directory=C["projets"]), name="projets")
    app.mount("/statique", StaticFiles(directory=C["statique"]), name="statique")
    app.mount("/depot", StaticFiles(directory=C["depot_jeu"]), name="depot")  # dépôt du jeu : lecture seule
    app.include_router(api.routeur)
    app.include_router(pages.routeur)
    app.include_router(tableau.routeur)
    return api.ACTIVITE
