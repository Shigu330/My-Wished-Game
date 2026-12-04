"""Pages HTML servies à côté de l'interface : Galerie, résultat Tout-en-un, comparaison côte à côte, document
(Markdown du dépôt en lecture seule) et visionneuse 3D simple."""
import html
import json
import os
import re

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse, Response

from noyau import file, projets, registre, simulation
from noyau.config import C
from noyau.outils import dans, lire_json
from noyau.stockage import modifier_json
from travaux import modele3d, tout_en_un
from . import api, galerie

routeur = APIRouter()
STATIQUE = C["statique"]


BANDEAU_SIMULATION = ("<div style='position:fixed;left:0;right:0;bottom:0;z-index:9999;background:#a02020;color:#fff;"
                      "font:600 13px Segoe UI,sans-serif;text-align:center;padding:4px'>MODE SIMULATION : aucun modèle "
                      "d'IA ne tourne, les résultats sont des faux marqués « SIMULATION ».</div><style>#am{bottom:26px}</style>")


def _menu():
    with open(os.path.join(STATIQUE, "menu.html"), encoding="utf-8") as f:
        return f.read()


def _page(nom):
    """Une page de l'Atelier, habillée comme les autres (jonathan, 04/12 : « une interface complète », pas une page
    posée à côté de l'ancien site) : le même menu à gauche et les mêmes couleurs partout. Le menu est écrit dans la
    page par le serveur : il est là même si un script de la page échoue."""
    with open(os.path.join(STATIQUE, nom), encoding="utf-8") as f:
        page = f.read()
    # Page montrée dans un cadre (l'ancienne interface en montre deux) : sans le menu, qui y serait en double.
    page = page.replace("</head>", '<link rel="stylesheet" href="/statique/commun.css"><script>if(top!==self)'
                        "document.documentElement.classList.add('cadre')</script></head>", 1)
    # Le script commun suit le menu : les icônes (ICONES) sont prêtes avant le script de la page.
    debut = _menu() + '<script src="/statique/commun.js"></script>'
    page = re.sub(r"<body[^>]*>", lambda m: m.group(0) + debut, page, count=1)
    return page.replace("</body>", BANDEAU_SIMULATION + "</body>") if simulation.active() else page


def _json_dans_page(donnees):
    """JSON à écrire dans une balise <script> : un texte contenant « </script> » ne peut pas en sortir."""
    return json.dumps(donnees, ensure_ascii=False).replace("</", "<\\/").replace("<!--", "<\\!--")


async def _corps(req: Request):
    """Corps JSON (un objet) d'une action de page. Lu à part : les routes qui écrivent sont des fonctions ordinaires,
    que le serveur fait tourner hors de sa boucle (voir api.corps_json)."""
    try:
        d = await req.json()
    except ValueError:
        raise HTTPException(status_code=400, detail="le corps de la requête doit être du JSON")
    if not isinstance(d, dict):
        raise HTTPException(status_code=400, detail="le corps de la requête doit être un objet JSON {…}")
    return d


# ------------------------------------------------------------------ pages de l'interface
@routeur.get("/accueil", response_class=HTMLResponse)
def page_accueil():
    """L'accueil : ce qu'on peut créer (grandes icônes), ce qui est à reprendre, les dernières créations."""
    return _page("accueil.html")


@routeur.get("/file", response_class=HTMLResponse)
def page_file():
    """La file d'attente et la carte graphique : ce qui tourne, ce qui attend, ce qui vient de finir."""
    return _page("file.html")


@routeur.get("/aide", response_class=HTMLResponse)
def page_aide():
    """Le mode d'emploi : créer pas à pas, la Galerie, la file, installer l'Atelier sur un autre PC."""
    return _page("aide.html")


@routeur.get("/studio", response_class=HTMLResponse)
def page_studio():
    """Le Studio (jonathan, 03/12) : réglages à gauche, aperçu au centre, file et historique à droite. La page ne
    parle qu'à l'API : tout ce qu'elle fait, un script ou une session Claude peut le faire (GET /api/actions)."""
    return _page("studio.html")


@routeur.get("/sujets", response_class=HTMLResponse)
def page_sujets():
    """« Travailler le sujet » sans passer par la Galerie (jonathan, 02/12) : liste des sujets, recherche, projet."""
    return _page("sujets.html")


@routeur.get("/galerie", response_class=HTMLResponse)
def page_galerie():
    return _page("galerie.html")


@routeur.get("/galerie/donnees")
def donnees(projet: str = ""):
    """Éléments d'un projet, ou de tous avec projet=* (chaque élément porte alors son projet)."""
    if projet == galerie.TOUS:
        return JSONResponse(galerie.elements_de_tous())
    return JSONResponse(galerie.elements(projet or None))


@routeur.get("/galerie/ailleurs")
def ailleurs(projet: str = ""):
    """Ce qui est neuf dans les AUTRES projets (vu le 02/12 : un modèle fini dans Essais libres restait invisible
    pour qui regardait Pacte de Cendre) : [{projet, nom, nouveaux}]."""
    return JSONResponse(galerie.nouveaux_ailleurs(projet or None))


@routeur.get("/galerie/vignette")
def vign(f: str):
    v, raison = galerie.vignette_ou_raison(f)
    if v:
        return FileResponse(v, media_type="image/jpeg")
    # La raison part avec le refus, et le navigateur ne garde pas ce refus en mémoire (un nouvel essai peut réussir).
    return JSONResponse({"detail": raison}, status_code=404, headers={"Cache-Control": "no-store"})


@routeur.get("/galerie/sans_vignette")
def sans_vignette(projet: str = ""):
    """Diagnostic : les éléments dont la vignette ne peut pas être faite, et pourquoi."""
    return JSONResponse(galerie.sans_vignette(projet or None))


@routeur.post("/galerie/relancer")
def rel(req: Request, d: dict = Depends(_corps)):
    ident = galerie.relancer(d.get("projet") or None, d.get("cle"), d.get("prompt"))
    return JSONResponse({"ok": True, "id": ident, "message": f"Demande {ident} ajoutée à la file de l'Atelier."})


@routeur.post("/galerie/valider")
def val(req: Request, d: dict = Depends(_corps)):
    projets.valider(projets.charger(d.get("projet") or None), d.get("cle"), d.get("statut"), str(d.get("note") or ""),
                    api.auteur_de(req, d.get("auteur"), d.get("statut")))
    galerie.oublier_cache()
    return JSONResponse({"ok": True})


@routeur.post("/galerie/orienter")
def ori(req: Request, d: dict = Depends(_corps)):
    try:
        return JSONResponse(galerie.orienter(str(d.get("glb") or ""), float(d.get("lacet"))))
    except (TypeError, ValueError):
        raise HTTPException(status_code=400, detail="lacet : un angle en degrés")


# ------------------------------------------------------------------ Tout-en-un : page de résultat
@routeur.get("/tout_en_un/{ident}", response_class=HTMLResponse)
def page_tout_en_un(ident: str, projet: str = ""):
    p, f, r = _sujet(projet, ident)
    et = r.get("etapes", {})
    plan = r.get("plan", {})
    c = plan.get("criteres", {})
    glb = tout_en_un.glb_final(et) or ""
    if not os.path.isfile(glb):
        glb = ""  # modèle rangé aux archives (noyau/archives.py) : rien à montrer tant que la 3D n'est pas refaite
    elem = galerie.element(p["id"], "3d:" + ident) or {}
    donnees_page = {"ident": ident, "projet": p["id"], "glb": galerie.url(glb), "anime": bool(et.get("squelette", {}).get("glb")),
                    "reference": galerie.url(et.get("image", {}).get("reference", "")),
                    "icone": galerie.url(et.get("icone", {}).get("icone", "")),
                    "sons": [{"nom": s["nom"], "url": galerie.url(s["fichier"]), "prompt": s["prompt"]}
                             for s in et.get("sons", {}).get("sons", [])],
                    "carte": et.get("carte", {}), "prompt": et.get("prompt", {}).get("prompt", ""),
                    "prompt_icone": et.get("icone", {}).get("prompt", ""),
                    "chaine": et.get("3d", {}).get("chaine", ""), "criteres": c, "plan": plan,
                    "squelette_info": et.get("squelette", {}), "actuel": elem.get("actuel", ""),
                    "orient": elem.get("orient"), "orient_actuel": elem.get("orient_actuel"),
                    "boite": elem.get("boite"), "boite_actuel": elem.get("boite_actuel"),
                    "statut": elem.get("statut", "à juger"), "note": elem.get("note", ""),
                    "etapes_faites": list(et), "noms_etapes": tout_en_un.NOMS_ETAPES,
                    # Écran « Travailler les briques » : état brut de chaque brique, ses versions et son avis.
                    "briques": {k: _sans_modele_range(_urls(v)) for k, v in et.items()},
                    "versions": {k: [_sans_modele_range(_urls(x)) for x in v] for k, v in r.get("versions", {}).items()},
                    "archive": (et.get("3d") or {}).get("archivee"),
                    "attente": r.get("attente") or {},
                    "avis": {c.split("#", 1)[1]: v for c, v in projets.validation(p).items() if c.startswith(f"3d:{ident}#")},
                    "squelettes": modele3d.SQUELETTES, "source": r.get("source", "")}
    return _page("tout_en_un.html").replace("/*DONNEES*/null", _json_dans_page(donnees_page))


def _sans_modele_range(brique):
    """Une brique rangée aux archives n'a plus de modèle : la page ne tente pas de l'afficher."""
    if isinstance(brique, dict) and brique.get("archivee"):
        return dict(brique, glb="")
    return brique


def _urls(x):
    """Chemins disque -> URL servies (pour que la page affiche images, sons et modèles des briques)."""
    if isinstance(x, str) and os.path.isfile(x):
        return galerie.url(x) or x
    if isinstance(x, dict):
        return {k: _urls(v) for k, v in x.items()}
    if isinstance(x, list):
        return [_urls(v) for v in x]
    return x


def _sujet(projet, ident):
    p = projets.charger(projet or None)
    if not re.fullmatch(r"[\w.-]{1,80}", ident or ""):  # l'identifiant nomme un dossier : jamais de « .. » ni de « / »
        raise HTTPException(status_code=404, detail="sujet Tout-en-un introuvable")
    f = os.path.join(p["resultats"], "tout_en_un", ident, "resultat.json")
    r = lire_json(f, None)
    if not isinstance(r, dict):
        raise HTTPException(status_code=404, detail="sujet Tout-en-un introuvable")
    return p, f, r


def _recataloguer(p, ident, r):
    """Le sujet change de modèle final (version remise, partie recolorée) : Galerie et miniature à jour."""
    et = r["etapes"]
    glb = tout_en_un.glb_final(et)
    if glb and os.path.exists(glb):
        c = r["plan"]["criteres"]
        modele3d.au_catalogue(p, ident, glb, {"categorie": r["plan"].get("categorie"), "hauteur": r["plan"].get("hauteur", 1.0),
                                              "description": c["description"], "comparer": r["plan"].get("comparer", ""),
                                              "prompt_brut": et.get("prompt", {}).get("prompt", ""), "graine": 7},
                              et.get("3d", {}).get("chaine", "") + " (Tout-en-un)", r["plan"].get("modele_3d"),
                              tout_en_un.est_anime(et), et.get("image", {}).get("reference", ""),
                              tout_en_un=os.path.join(p["resultats"], "tout_en_un", ident, "resultat.json"))
    galerie.oublier_cache()


@routeur.post("/tout_en_un/{ident}/version")
def remettre_version(ident: str, req: Request, d: dict = Depends(_corps)):
    """Remet une ancienne version d'une brique (la version actuelle est gardée dans les versions)."""
    p, f, _ = _sujet(d.get("projet"), ident)
    try:
        e, n = str(d["etape"]), int(d["n"])
    except (KeyError, TypeError, ValueError):
        raise HTTPException(status_code=400, detail="il faut etape (nom de la brique) et n (numéro de version)")

    r = modifier_json(f, {}, lambda r: tout_en_un.remettre_version(os.path.dirname(f), r, e, n))
    _recataloguer(p, ident, r)
    return {"ok": True}


@routeur.post("/tout_en_un/{ident}/carte")
def ecrire_carte(ident: str, req: Request, d: dict = Depends(_corps)):
    p, f, _ = _sujet(d.get("projet"), ident)

    def ecrire(r):
        r.setdefault("etapes", {})["carte"] = dict(r["etapes"].get("carte", {}), nom=str(d.get("nom", ""))[:120],
                                                   texte=str(d.get("texte", ""))[:2000], propose=False)
    modifier_json(f, {}, ecrire)
    galerie.oublier_cache()
    return {"ok": True}


@routeur.post("/tout_en_un/{ident}/partie")
def recolorer_partie(ident: str, req: Request, d: dict = Depends(_corps)):
    """« Retexturer seule » une partie : matériau uni de la couleur choisie (Blender, processeur, quelques secondes)."""
    from noyau.outils import lancer
    p, f, r = _sujet(d.get("projet"), ident)
    glb = r["etapes"].get("parties", {}).get("glb")
    if not glb or not dans(glb, p["resultats"]):
        raise HTTPException(status_code=400, detail="pas encore de parties : lance d'abord la brique « Parties »")
    partie, couleur = str(d.get("partie") or ""), str(d.get("couleur") or "")
    if not re.fullmatch(r"[\w .-]{1,60}", partie) or not re.fullmatch(r"#?[0-9a-fA-F]{6}", couleur):
        raise HTTPException(status_code=400, detail="il faut une partie et une couleur #rrggbb")
    if not simulation.active():
        script = os.path.join(C["atelier"], "parties", "recolorer_partie.py")
        with file.processeur():
            out = lancer([C["blender"], "-b", "--factory-startup", "-P", script, "--", glb, glb, partie, couleur], 300)
        if "RECOLORE OK" not in out:
            raise HTTPException(status_code=500, detail=out[-300:])
    # Le squelette et la finition ont été bâtis sur les parties d'avant : ils gardent l'ancienne couleur tant qu'on ne
    # les refait pas, la page le dit (P-131).
    perimes = [e for e in ("squelette", "finition") if isinstance(r["etapes"].get(e), dict)]

    def marquer(r):
        tout_en_un.marquer_perimes(r, ["parties"])
    if perimes:  # le modèle final redevient celui des parties, recolorées : la Galerie le montre
        _recataloguer(p, ident, modifier_json(f, {}, marquer))
    galerie.oublier_cache()
    return dict({"ok": True, "perimees": perimes}, **({"simulation": True} if simulation.active() else {}))


@routeur.post("/tout_en_un/{ident}/refaire")
def refaire(ident: str, req: Request, d: dict = Depends(_corps)):
    r = api.creer_demande({"type": "tout_en_un", "projet": d.get("projet"), "reprendre": ident,
                           "etapes": d.get("etapes") or [], "plan_modifie": d.get("plan_modifie") or {},
                           "suite": d.get("suite", True), "sons_seuls": d.get("sons_seuls") or [],
                           "dos_seul": bool(d.get("dos_seul")), "dos": d.get("dos") or "",
                           "origine": "page"}, "page")
    return JSONResponse(r)


# ------------------------------------------------------------------ comparaison côte à côte
@routeur.get("/comparaison/{groupe}", response_class=HTMLResponse)
def page_comparaison(groupe: str):
    ts = file.du_groupe(groupe)
    if not ts:
        raise HTTPException(status_code=404, detail="comparaison introuvable")
    cartes = []
    for t in ts:
        r = t.get("resultat") or {}
        nom = registre.tous().get(t.get("modele") or "", {}).get("nom", t.get("modele"))
        if t["etat"] in ("en attente", "en cours"):  # seule cette classe fait recharger la page
            corps = f"<div class='attente'>{html.escape(t['etat'])}{(' — ' + html.escape(t.get('etape') or '')) if t.get('etape') else ''}</div>"
        elif t["etat"] != "fini":  # échec ou annulé : c'est définitif, on dit pourquoi et on ne recharge plus
            corps = f"<div class='arrete'>{html.escape(t['etat'])}{(' — ' + html.escape((t.get('message') or '')[:300])) if t.get('message') else ''}</div>"
        elif r.get("glb"):
            corps = f"<model-viewer src='{_attr(galerie.url(r['glb']))}' camera-controls autoplay shadow-intensity='0.6'></model-viewer>"
        elif r.get("images"):
            corps = "".join(f"<img src='{_attr(galerie.url(i))}'>" for i in r["images"])
        elif r.get("texture"):
            corps = f"<img src='{_attr(galerie.url(r.get('apercu_3x3') or r['texture']))}'>"
        elif r.get("son"):
            corps = f"<audio controls src='{_attr(galerie.url(r.get('galerie') or r['son']))}'></audio>"
        else:
            corps = "<div class='arrete'>(pas de résultat)</div>"
        temps = f"{t['fin'] - t['debut']:.0f} s" if t.get("fin") and t.get("debut") else ""
        alertes = "".join(f"<div class='alerte'>⚠ {html.escape(a)}</div>" for a in (t.get("controle") or {}).get("alertes", []))
        cartes.append(f"<div class='carte'><h3>{html.escape(str(nom))}</h3><div class='zone'>{corps}</div>{alertes}"
                      f"<div class='bas'><span>{temps} {html.escape((t.get('message') or '')[:80])}</span>"
                      f"<button onclick=\"garder('{_attr(t['id'])}')\" {'disabled' if t['etat'] != 'fini' else ''}>"
                      f"Garder celui-ci</button></div></div>")
    return (_page("comparaison.html").replace("<!--TITRE-->", html.escape(ts[0]["titre"]))
            .replace("<!--CARTES-->", "".join(cartes)).replace("__GROUPE__", _attr(groupe)))


def _attr(x):
    return html.escape(str(x), quote=True)


# ------------------------------------------------------------------ documents et visionneuse
def _md_vers_html(texte):
    """Markdown très simple -> HTML (titres, listes, gras, italique, code, liens, paragraphes, tableaux en bloc)."""
    out, liste, tableau = [], False, []

    def ligne(s):
        s = html.escape(s)
        s = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", s)
        s = re.sub(r"(?<!\*)\*(?!\s)(.+?)\*", r"<i>\1</i>", s)
        s = re.sub(r"`(.+?)`", r"<code>\1</code>", s)
        # Liens : seulement http(s), ancres et chemins relatifs (jamais « javascript: »).
        return re.sub(r"\[(.+?)\]\(((?:https?://|/|#|\.{0,2}/|[\w-]+[/.])[^)\s]*)\)", r"<a href='\2'>\1</a>", s)
    for brut in texte.splitlines() + [""]:
        s = brut.rstrip()
        if s.startswith("|"):
            tableau.append(s)
            continue
        if tableau:
            lignes = [[ligne(x.strip()) for x in t.strip("|").split("|")] for t in tableau if not re.match(r"^\|[\s:|-]+\|$", t)]
            out.append("<table>" + "".join("<tr>" + "".join(f"<td>{x}</td>" for x in l) + "</tr>" for l in lignes) + "</table>")
            tableau = []
        m = re.match(r"^(#{1,6})\s+(.*)", s)
        if re.match(r"^\s*[-*]\s+", s):
            if not liste:
                out.append("<ul>")
                liste = True
            out.append("<li>" + ligne(re.sub(r"^\s*[-*]\s+", "", s)) + "</li>")
            continue
        if liste:
            out.append("</ul>")
            liste = False
        if m:
            out.append(f"<h{len(m.group(1))}>{ligne(m.group(2))}</h{len(m.group(1))}>")
        elif s:
            out.append("<p>" + ligne(s) + "</p>")
    return "\n".join(out)


EXT_MODELES = {".glb", ".gltf", ".bin", ".vrm", ".png", ".jpg", ".jpeg", ".webp"}  # ce que la visionneuse charge
EXT_DOCUMENTS = {".md", ".txt", ".pdf", ".png", ".jpg", ".jpeg", ".webp"}  # ce qu'un document peut montrer


def _dans_depot(f, extensions):
    """Fichier du dépôt du jeu (lecture seule), seulement s'il est d'un type prévu et hors des dossiers cachés :
    ni .git, ni un script, ni un réglage ne sortent par l'Atelier."""
    depot = os.path.abspath(C.get("depot_jeu") or os.devnull)
    c = os.path.abspath(os.path.join(depot, str(f or "")))
    morceaux = os.path.relpath(c, depot).replace("\\", "/").split("/") if dans(c, depot) else [".."]
    if any(m.startswith(".") for m in morceaux) or os.path.splitext(c)[1].lower() not in extensions \
            or not os.path.isfile(c):
        raise HTTPException(status_code=404, detail="fichier introuvable dans le dépôt du jeu")
    return c


@routeur.get("/externe/{rang}/{chemin:path}")
def fichier_externe(rang: str, chemin: str):
    """Un modèle 3D du jeu, servi depuis son dossier d'origine (réglage « dossiers du jeu ») : lecture seule, et
    seulement un modèle à l'intérieur d'un dossier réglé."""
    from noyau import dossiers_jeu
    c = dossiers_jeu.chemin(rang, chemin)
    if not c:
        raise HTTPException(status_code=404, detail="modèle introuvable dans les dossiers du jeu")
    return FileResponse(c, media_type=dossiers_jeu.TYPES_MIME.get(os.path.splitext(c)[1].lower(), "application/octet-stream"))


@routeur.get("/depot/{chemin:path}")
def fichier_depot(chemin: str):
    """Modèles et textures du jeu, pour la visionneuse 3D du tableau de bord."""
    return FileResponse(_dans_depot(chemin, EXT_MODELES))


@routeur.get("/document", response_class=HTMLResponse)
def document(f: str):
    """Un document du dépôt du jeu (lecture seule), Markdown rendu en HTML."""
    c = _dans_depot(f, EXT_DOCUMENTS)
    if not c.lower().endswith(".md"):
        return FileResponse(c)
    with open(c, encoding="utf-8", errors="replace") as fic:
        corps = _md_vers_html(fic.read())
    return ("<!doctype html><html lang='fr'><meta charset='utf-8'><title>" + html.escape(os.path.basename(c)) +
            "</title><link rel='icon' href='/statique/favicon.ico'><style>body{font-family:Segoe UI,sans-serif;"
            "max-width:860px;margin:auto;padding:24px;background:#1d2126;color:#e8e8e8;line-height:1.55}"
            "a{color:#e0b060}code{background:#2a3038;padding:1px 4px;border-radius:4px}table{border-collapse:collapse}"
            "td{border:1px solid #444;padding:4px 8px}h1,h2,h3{color:#f0c070}</style>" + corps + "</html>")


@routeur.get("/reglages", response_class=HTMLResponse)
def page_reglages():
    """Contrôle par vision et prompts : API, modèle local ou désactivé ; crédits restants (données : /api/reglages)."""
    return _page("reglages.html")


@routeur.get("/journal", response_class=HTMLResponse)
def page_journal():
    """État, travaux en échec et journal du serveur : ce que montrait la fenêtre console (données : /api/journal)."""
    return _page("journal.html")


@routeur.get("/voir", response_class=HTMLResponse)
def voir(glb: str, titre: str = ""):
    if not re.match(r"^/(nuit|jeu|projets|depot)/", glb or ""):  # seulement un modèle servi par l'Atelier
        raise HTTPException(status_code=400, detail="modèle hors des dossiers de l'Atelier")
    return ("<!doctype html><html lang='fr'><meta charset='utf-8'><title>" + html.escape(titre or glb) +
            "</title><script type='module' src='/statique/model-viewer.min.js'></script>"
            "<script src='/statique/animations.js'></script><style>body{margin:0;"
            "background:#d0d6ca;font-family:Segoe UI}model-viewer{width:100vw;height:100vh}</style>"
            f"<model-viewer src='{_attr(glb)}' camera-controls autoplay shadow-intensity='0.6' "
            "camera-orbit='30deg 70deg auto'></model-viewer></html>")
