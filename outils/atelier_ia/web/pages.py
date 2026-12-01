"""Pages HTML servies à côté de l'interface : Galerie, résultat Tout-en-un, comparaison côte à côte, document
(Markdown du dépôt en lecture seule) et visionneuse 3D simple."""
import html
import json
import os
import re

from fastapi import APIRouter, HTTPException, Request
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse, Response

from noyau import file, projets, registre
from noyau.config import C
from noyau.outils import lire_json
from . import api, galerie

routeur = APIRouter()
STATIQUE = C["statique"]


def _page(nom):
    return open(os.path.join(STATIQUE, nom), encoding="utf-8").read()


# ------------------------------------------------------------------ Galerie
@routeur.get("/galerie", response_class=HTMLResponse)
def page_galerie():
    return _page("galerie.html")


@routeur.get("/galerie/donnees")
def donnees(projet: str = ""):
    api.ACTIVITE["t"] = __import__("time").time()
    return JSONResponse(galerie.elements(projet or None))


@routeur.get("/galerie/vignette")
def vign(f: str):
    v = galerie.vignette(f)
    return FileResponse(v, media_type="image/jpeg") if v else Response(status_code=404)


@routeur.post("/galerie/relancer")
async def rel(req: Request):
    d = await req.json()
    ident = galerie.relancer(d.get("projet") or None, d["cle"], d["prompt"])
    return JSONResponse({"ok": True, "message": f"Demande {ident} ajoutée à la file de l'Atelier."})


@routeur.post("/galerie/valider")
async def val(req: Request):
    d = await req.json()
    projets.valider(projets.charger(d.get("projet") or None), d["cle"], d["statut"], d.get("note", ""))
    return JSONResponse({"ok": True})


@routeur.post("/galerie/orienter")
async def ori(req: Request):
    d = await req.json()
    return JSONResponse(galerie.orienter(d["glb"], d["lacet"]))


# ------------------------------------------------------------------ Tout-en-un : page de résultat
@routeur.get("/tout_en_un/{ident}", response_class=HTMLResponse)
def page_tout_en_un(ident: str, projet: str = ""):
    p = projets.charger(projet or None)
    f = os.path.join(p["resultats"], "tout_en_un", ident, "resultat.json")
    r = lire_json(f, None)
    if r is None:
        raise HTTPException(status_code=404, detail="sujet Tout-en-un introuvable")
    et = r.get("etapes", {})
    plan = r.get("plan", {})
    c = plan.get("criteres", {})
    glb = et.get("finition", {}).get("glb") or et.get("squelette", {}).get("glb") or et.get("3d", {}).get("glb", "")
    elem = next((e for e in galerie.elements(p["id"]) if e["cle"] == "3d:" + ident), {})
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
                    "etapes_faites": list(et), "noms_etapes": __import__("travaux.tout_en_un", fromlist=["x"]).NOMS_ETAPES,
                    # Écran « Travailler les briques » : état brut de chaque brique, ses versions et son avis.
                    "briques": {k: _urls(v) for k, v in et.items()},
                    "versions": {k: [_urls(x) for x in v] for k, v in r.get("versions", {}).items()},
                    "avis": {c.split("#", 1)[1]: v for c, v in projets.validation(p).items() if c.startswith(f"3d:{ident}#")},
                    "squelettes": __import__("travaux.modele3d", fromlist=["x"]).SQUELETTES, "source": r.get("source", "")}
    return _page("tout_en_un.html").replace("/*DONNEES*/null", json.dumps(donnees_page, ensure_ascii=False))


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
    f = os.path.join(p["resultats"], "tout_en_un", ident, "resultat.json")
    r = lire_json(f, None)
    if r is None:
        raise HTTPException(status_code=404, detail="sujet Tout-en-un introuvable")
    return p, f, r


def _enregistrer(f, r):
    json.dump(r, open(f, "w", encoding="utf-8"), ensure_ascii=False, indent=1)


def _recataloguer(p, ident, r):
    """Le sujet change de modèle final (version remise, partie recolorée) : Galerie et miniature à jour."""
    from travaux import modele3d
    et = r["etapes"]
    glb = (et.get("finition", {}).get("glb") or et.get("squelette", {}).get("glb") or et.get("3d", {}).get("glb"))
    if glb and os.path.exists(glb):
        c = r["plan"]["criteres"]
        modele3d.au_catalogue(p, ident, glb, {"categorie": r["plan"]["categorie"], "hauteur": r["plan"].get("hauteur", 1.0),
                                              "description": c["description"], "comparer": r["plan"].get("comparer", ""),
                                              "prompt_brut": et.get("prompt", {}).get("prompt", ""), "graine": 7},
                              et.get("3d", {}).get("chaine", "") + " (Tout-en-un)", r["plan"].get("modele_3d"),
                              bool(r["plan"].get("squelette")), et.get("image", {}).get("reference", ""))
        cat = lire_json(p["catalogue_3d"], {})
        if ident in cat:
            cat[ident]["tout_en_un"] = os.path.join(p["resultats"], "tout_en_un", ident, "resultat.json")
            json.dump(cat, open(p["catalogue_3d"], "w", encoding="utf-8"), ensure_ascii=False, indent=1)


@routeur.post("/tout_en_un/{ident}/version")
async def remettre_version(ident: str, req: Request):
    """Remet une ancienne version d'une brique (la version actuelle est gardée dans les versions)."""
    d = await req.json()
    p, f, r = _sujet(d.get("projet"), ident)
    e, n = d["etape"], int(d["n"])
    vs = r.get("versions", {}).get(e, [])
    if not 1 <= n <= len(vs):
        raise HTTPException(status_code=400, detail="version inconnue")
    actuelle = r["etapes"].get(e)
    r["etapes"][e] = {k: v for k, v in vs[n - 1].items() if k != "date"}
    if actuelle:
        vs.append(dict(actuelle, date="remplacée"))
    _enregistrer(f, r)
    _recataloguer(p, ident, r)
    return {"ok": True}


@routeur.post("/tout_en_un/{ident}/carte")
async def ecrire_carte(ident: str, req: Request):
    d = await req.json()
    p, f, r = _sujet(d.get("projet"), ident)
    r["etapes"]["carte"] = dict(r["etapes"].get("carte", {}), nom=d.get("nom", ""), texte=d.get("texte", ""), propose=False)
    _enregistrer(f, r)
    return {"ok": True}


@routeur.post("/tout_en_un/{ident}/partie")
async def recolorer_partie(ident: str, req: Request):
    """« Retexturer seule » une partie : matériau uni de la couleur choisie (Blender, processeur, quelques secondes)."""
    from noyau.outils import lancer
    d = await req.json()
    p, f, r = _sujet(d.get("projet"), ident)
    glb = r["etapes"].get("parties", {}).get("glb")
    if not glb:
        raise HTTPException(status_code=400, detail="pas encore de parties : lance d'abord la brique « Parties »")
    script = os.path.join(C["atelier"], "parties", "recolorer_partie.py")
    out = lancer([C["blender"], "-b", "--factory-startup", "-P", script, "--", glb, glb, d["partie"], d["couleur"]], 300)
    if "RECOLORE OK" not in out:
        raise HTTPException(status_code=500, detail=out[-300:])
    return {"ok": True}


@routeur.post("/tout_en_un/{ident}/refaire")
async def refaire(ident: str, req: Request):
    d = await req.json()
    r = api.creer_demande({"type": "tout_en_un", "projet": d.get("projet"), "reprendre": ident,
                           "etapes": d.get("etapes") or [], "plan_modifie": d.get("plan_modifie") or {},
                           "suite": d.get("suite", True), "sons_seuls": d.get("sons_seuls") or [],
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
        if t["etat"] != "fini":
            corps = f"<div class='attente'>{html.escape(t['etat'])}{(' — ' + html.escape(t.get('etape') or '')) if t.get('etape') else ''}</div>"
        elif r.get("glb"):
            corps = f"<model-viewer src='{galerie.url(r['glb'])}' camera-controls autoplay shadow-intensity='0.6'></model-viewer>"
        elif r.get("images"):
            corps = "".join(f"<img src='{galerie.url(i)}'>" for i in r["images"])
        elif r.get("texture"):
            corps = f"<img src='{galerie.url(r['apercu_3x3'])}'>"
        elif r.get("son"):
            corps = f"<audio controls src='{galerie.url(r.get('galerie') or r['son'])}'></audio>"
        else:
            corps = "<div class='attente'>(pas de résultat)</div>"
        temps = f"{t['fin'] - t['debut']:.0f} s" if t.get("fin") and t.get("debut") else ""
        cartes.append(f"<div class='carte'><h3>{html.escape(str(nom))}</h3><div class='zone'>{corps}</div>"
                      f"<div class='bas'><span>{temps} {html.escape(t.get('message') or '')[:80]}</span>"
                      f"<button onclick=\"garder('{t['id']}')\" {'disabled' if t['etat'] != 'fini' else ''}>"
                      f"Garder celui-ci</button></div></div>")
    return (_page("comparaison.html").replace("<!--TITRE-->", html.escape(ts[0]["titre"]))
            .replace("<!--CARTES-->", "".join(cartes)).replace("__GROUPE__", groupe))


# ------------------------------------------------------------------ documents et visionneuse
def _md_vers_html(texte):
    """Markdown très simple -> HTML (titres, listes, gras, italique, code, liens, paragraphes, tableaux en bloc)."""
    out, liste, tableau = [], False, []

    def ligne(s):
        s = html.escape(s)
        s = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", s)
        s = re.sub(r"(?<!\*)\*(?!\s)(.+?)\*", r"<i>\1</i>", s)
        s = re.sub(r"`(.+?)`", r"<code>\1</code>", s)
        return re.sub(r"\[(.+?)\]\((.+?)\)", r"<a href='\2'>\1</a>", s)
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


@routeur.get("/document", response_class=HTMLResponse)
def document(f: str):
    """Un document du dépôt du jeu (lecture seule), Markdown rendu en HTML."""
    depot = os.path.abspath(C["depot_jeu"])
    c = os.path.abspath(os.path.join(depot, f))
    if not c.lower().startswith(depot.lower() + os.sep) or not os.path.isfile(c):
        raise HTTPException(status_code=404, detail="document introuvable")
    if not c.lower().endswith(".md"):
        return FileResponse(c)
    corps = _md_vers_html(open(c, encoding="utf-8", errors="replace").read())
    return ("<!doctype html><html lang='fr'><meta charset='utf-8'><title>" + html.escape(os.path.basename(c)) +
            "</title><link rel='icon' href='/statique/favicon.ico'><style>body{font-family:Segoe UI,sans-serif;"
            "max-width:860px;margin:auto;padding:24px;background:#1d2126;color:#e8e8e8;line-height:1.55}"
            "a{color:#e0b060}code{background:#2a3038;padding:1px 4px;border-radius:4px}table{border-collapse:collapse}"
            "td{border:1px solid #444;padding:4px 8px}h1,h2,h3{color:#f0c070}</style>" + corps + "</html>")


@routeur.get("/voir", response_class=HTMLResponse)
def voir(glb: str, titre: str = ""):
    return ("<!doctype html><html lang='fr'><meta charset='utf-8'><title>" + html.escape(titre or glb) +
            "</title><script type='module' src='/statique/model-viewer.min.js'></script>"
            "<script src='/statique/animations.js'></script><style>body{margin:0;"
            "background:#d0d6ca;font-family:Segoe UI}model-viewer{width:100vw;height:100vh}</style>"
            f"<model-viewer src='{html.escape(glb)}' camera-controls autoplay shadow-intensity='0.6' "
            "camera-orbit='30deg 70deg auto'></model-viewer></html>")
