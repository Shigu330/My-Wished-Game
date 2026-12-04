"""Partie web de l'Atelier : monte l'API JSON, les pages (Galerie, Tout-en-un, comparaison, tableau de bord) et
les dossiers servis sur l'application FastAPI, avant l'ancienne interface Gradio (montée sur « /ancien »).

Sécurité (l'Atelier n'écoute que sur ce PC, mais un site web ouvert dans le navigateur peut essayer de lui parler) :
- une requête dont l'en-tête Host n'est pas l'adresse de l'Atelier est refusée (attaque par « DNS rebinding ») ;
- une requête qui modifie quelque chose (POST, PUT, DELETE) et qui vient d'une autre origine que l'Atelier
  lui-même est refusée (un site ne peut pas lancer de génération ni valider à la place de jonathan) ;
- une page d'un autre site ne peut pas non plus charger une adresse de l'Atelier (image, script) : le navigateur
  l'annonce (Sec-Fetch-Site), et l'Atelier refuse.
Les scripts et la ligne de commande n'envoient pas d'en-tête Origin : ils passent."""
import asyncio
import json
import os
import time
import traceback
from urllib.parse import urlsplit

from fastapi.responses import JSONResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles

from noyau.config import C

LOCAUX = {"127.0.0.1", "localhost", "[::1]", "::1"}


def _hote(valeur):
    """« 127.0.0.1:7860 » -> « 127.0.0.1 » ; « [::1]:7860 » -> « [::1] »."""
    v = (valeur or "").strip().lower()
    if v.startswith("["):
        return v.split("]")[0] + "]"
    return v.rsplit(":", 1)[0] if ":" in v else v


def hotes_autorises():
    return LOCAUX | {str(C.get("hote", "")).lower()} | {str(h).lower() for h in C.get("hotes_autorises", [])}


class Garde:
    """Filtre d'entrée (ASGI) : contrôle Host et Origin, et note l'activité (pour la mise en veille)."""

    def __init__(self, app, activite):
        self.app, self.activite = app, activite

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http":
            return await self.app(scope, receive, send)
        entetes = {k.decode("latin-1").lower(): v.decode("latin-1") for k, v in scope.get("headers", [])}
        refus = None
        ouvert = str(C.get("hote", "")) in ("0.0.0.0", "::")  # jonathan a ouvert l'Atelier au réseau local : son choix
        if not ouvert and _hote(entetes.get("host")) not in hotes_autorises():
            refus = "adresse refusée : l'Atelier ne répond qu'à son adresse locale"
        elif entetes.get("sec-fetch-site") == "cross-site" and entetes.get("sec-fetch-mode") != "navigate":
            # Une page d'un autre site qui charge une adresse de l'Atelier (image, script, requête) : refusé.
            # Un lien cliqué vers l'Atelier (navigation) reste permis.
            refus = "origine refusée : cette requête vient d'un autre site"
        elif scope.get("method", "GET") not in ("GET", "HEAD", "OPTIONS") and entetes.get("origin"):
            origine = urlsplit(entetes["origin"])
            if origine.netloc.lower() != (entetes.get("host") or "").lower():
                refus = "origine refusée : cette requête ne vient pas d'une page de l'Atelier"
        if refus:
            # Le corps de la requête est lu avant de répondre (1 Mo et 5 secondes au plus). Sinon la connexion est
            # fermée avec des données pas lues, et Windows la coupe avant que l'appelant ait lu le refus : il voyait
            # une connexion interrompue (WinError 10053) au lieu du 403 (vu dans les vérifications GitHub, 02/12).
            try:
                lu = 0
                while lu < 1 << 20:
                    m = await asyncio.wait_for(receive(), 5)
                    lu += len(m.get("body") or b"")
                    if m["type"] != "http.request" or not m.get("more_body"):
                        break
            except Exception:
                pass
            corps = json.dumps({"detail": refus}, ensure_ascii=False).encode("utf-8")
            await send({"type": "http.response.start", "status": 403,
                        "headers": [(b"content-type", b"application/json; charset=utf-8"),
                                    (b"content-length", str(len(corps)).encode())]})
            return await send({"type": "http.response.body", "body": corps})
        if scope.get("path") != "/api/sante":  # un script qui surveille l'Atelier ne l'empêche pas de se mettre en veille
            self.activite["t"] = time.time()
        return await self.app(scope, receive, send)


def monter(app, accueil=None, ancienne=True):
    """Monte tout sur `app`. `accueil` : adresse vers laquelle « / » renvoie (l'accueil de l'interface).
    `ancienne` faux : l'ancienne interface n'est pas montée (tests, --sans-interface), /ancien l'explique."""
    from . import api, pages, tableau
    for cle in ("nuit", "jeu_galerie", "projets"):
        os.makedirs(C[cle], exist_ok=True)
    app.mount("/nuit", StaticFiles(directory=C["nuit"]), name="nuit")
    app.mount("/jeu", StaticFiles(directory=C["jeu_galerie"]), name="jeu")
    app.mount("/projets", StaticFiles(directory=C["projets"]), name="projets")
    app.mount("/statique", StaticFiles(directory=C["statique"]), name="statique")
    # Le dépôt du jeu n'est pas servi en entier : seuls ses modèles, textures et documents (pages.fichier_depot).
    app.include_router(api.routeur)
    app.include_router(pages.routeur)
    app.include_router(tableau.routeur)
    app.add_middleware(Garde, activite=api.ACTIVITE)

    @app.exception_handler(ValueError)
    async def _mauvaise_demande(requete, e):  # demande mal formée : une explication, jamais une erreur 500
        return JSONResponse({"detail": str(e)}, status_code=400)

    @app.exception_handler(Exception)
    async def _erreur_interne(requete, e):
        traceback.print_exception(type(e), e, e.__traceback__)
        return JSONResponse({"detail": f"erreur interne de l'Atelier : {type(e).__name__} : {e}"}, status_code=500)

    if accueil:
        @app.get("/", include_in_schema=False)
        def _accueil():
            return RedirectResponse(accueil)

    if not ancienne:
        @app.get("/ancien", include_in_schema=False)
        def _ancien():  # serveur lancé sans l'ancienne interface (--sans-interface) : on le dit, au lieu d'une erreur
            return RedirectResponse("/aide#ancienne")
    return api.ACTIVITE
