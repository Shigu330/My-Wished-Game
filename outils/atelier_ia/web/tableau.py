"""Tableau de bord d'un projet (page d'accueil de l'Atelier). Les sections viennent de <projet>\\tableau.json :
chacune se branche par configuration (aucun chemin en dur ici). Tout ce qui vient du dépôt du jeu ou des dossiers
de captures est lu en LECTURE SEULE.

Types de section : file, validation, galerie (liens filtrés), captures (dossiers d'images), modeles_jeu (modèles
actuels du jeu), documents (fichiers du dépôt), liens (programmes ou raccourcis à ouvrir sur le PC)."""
import glob
import hashlib
import os
import re
import threading
import time
from urllib.parse import quote

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse, Response
from PIL import Image

from noyau import file, projets, registre, simulation
from noyau.config import C, separateurs
from noyau.outils import dans, lire_json
from noyau.stockage import ecrire_json
from . import galerie
from .api import corps_json

routeur = APIRouter()

TABLEAU_PACTE = {
    "_doc": "Sections du tableau de bord (ordre d'affichage). ${clé} = valeur de config.json. Lecture seule partout.",
    "sections": [
        {"type": "file", "titre": "File et derniers résultats"},
        {"type": "validation", "titre": "Validation"},
        {"type": "galerie", "titre": "Galerie", "liens": [
            {"titre": "Créatures 3D (avant / après)", "filtre": "type=créature"},
            {"titre": "Éveils", "filtre": "type=éveil"}, {"titre": "Gardiens", "filtre": "type=gardien"},
            {"titre": "Formes légendaires", "filtre": "type=forme légendaire"},
            {"titre": "Tout-en-un", "filtre": "type=tout-en-un"}, {"titre": "Décors", "filtre": "type=décor"},
            {"titre": "Textures de sol", "filtre": "type=sol"}, {"titre": "Portraits", "filtre": "type=portrait"},
            {"titre": "Concept art", "filtre": "type=concept"}, {"titre": "Sons", "filtre": "type=audio"},
            {"titre": "Comparatif 3D", "filtre": "type=comparatif"}, {"titre": "À refaire", "filtre": "statut=à refaire"},
            {"titre": "Trop lourds (performance)", "filtre": "lourd=1"}]},
        {"type": "captures", "titre": "Essais et captures du jeu", "par_dossier": 8, "dossiers": [
            "C:\\MyGame\\captures", "C:\\MyGame\\captures_combat", "C:\\MyGame\\captures_hud", "C:\\MyGame\\captures_lot4",
            "${base}\\captures_cape_v4", "${base}\\captures_cape_v3", "${base}\\captures_baton"]},
        {"type": "modeles_jeu", "titre": "Modèles actuels du jeu (dépôt, lecture seule)",
         "catalogue": "${depot_jeu}\\donnees\\modeles.json", "racine": "${depot_jeu}", "filtre_dossier": "assets/creatures"},
        {"type": "documents", "titre": "Documents de conception", "racine": "${depot_jeu}",
         "motifs": ["docs/conception/*.md", "docs/conception/*.pdf", "README.md", "CLAUDE.md"]},
        {"type": "liens", "titre": "Le jeu", "liens": [
            {"titre": "Lancer l'export du jeu (démo)", "chemin": "C:\\MyGame\\export\\PacteDeCendre_demo.exe"},
            {"titre": "Galerie 3D IA (Godot)", "chemin": "%BUREAU%\\Galerie 3D IA.lnk"},
            {"titre": "Écoute audio IA", "chemin": "${nuit}\\audio\\ecoute.html"},
            {"titre": "Dossier des résultats de l'Atelier", "chemin": "${nuit}\\atelier"}]}]}


def _resoudre(v):
    if isinstance(v, str):
        bureau = os.path.join(os.environ.get("USERPROFILE", ""), "OneDrive", "Bureau")
        if not os.path.isdir(bureau):
            bureau = os.path.join(os.environ.get("USERPROFILE", ""), "Desktop")
        v = v.replace("%BUREAU%", bureau)
        v = re.sub(r"\$\{(\w+)\}", lambda m: str(C.get(m.group(1), m.group(0))), v)
        return separateurs(v) if re.match(r"^[A-Za-z]:\\|^\\\\|^/", v) else v  # seulement les chemins
    if isinstance(v, dict):
        return {k: _resoudre(x) for k, x in v.items()}
    if isinstance(v, list):
        return [_resoudre(x) for x in v]
    return v


def config_tableau(p):
    f = os.path.join(C["projets"], p["id"], "tableau.json")
    if not os.path.exists(f):
        if p["id"] != "pacte_de_cendre":
            return {"sections": [{"type": "file", "titre": "File et derniers résultats"},
                                 {"type": "validation", "titre": "Validation"},
                                 {"type": "galerie", "titre": "Galerie", "liens": [
                                     {"titre": "Tout", "filtre": ""}, {"titre": "Images", "filtre": "type=image"},
                                     {"titre": "Modèles 3D", "filtre": "type=atelier"},
                                     {"titre": "Tout-en-un", "filtre": "type=tout-en-un"},
                                     {"titre": "Sons", "filtre": "type=audio"}]}]}
        ecrire_json(f, TABLEAU_PACTE)
    t = lire_json(f, TABLEAU_PACTE)
    return _resoudre(t if isinstance(t, dict) and isinstance(t.get("sections"), list) else TABLEAU_PACTE)


def _dossiers_captures(p):
    return [d for s in config_tableau(p)["sections"] if s["type"] == "captures" for d in s.get("dossiers", [])]


def _carte_graphique():
    """L'occupation de la carte (P-119) : sur la dernière période de travail (un lot, du premier travail à la file
    vide) et depuis le démarrage, avec l'heure de fin de la file."""
    r = file.resume()
    o = r["occupation"]
    fin = r.get("fin_de_la_file_s")
    return {"periode": o.get("periode"), "taux": o.get("taux"), "cedees": o.get("cedees", 0),
            "fin_de_la_file_s": fin, "fin_heure": time.strftime("%H:%M", time.localtime(time.time() + fin)) if fin else None}


def _section(p, s, k):
    t = s["type"]
    if t == "file":
        f = file.etat_file(p["id"], limite=12)
        return {"travaux": [{"id": x["id"], "type": x["type"], "titre": x["titre"], "etat": x["etat"],
                             "origine": x.get("origine", "page"), "etape": x.get("etape", ""),
                             "fin_estimee_s": x.get("fin_estimee_s"), "message": (x.get("message") or "")[:100],
                             "alertes": (x.get("controle") or {}).get("alertes", []),
                             "sur_la_carte": bool(x.get("sur_la_carte"))}
                            for x in f[:20]],
                "carte": _carte_graphique()}
    if t == "validation":
        v = projets.validation(p)
        n = {}
        for x in v.values():
            n[x.get("statut", "?")] = n.get(x.get("statut", "?"), 0) + 1
        notes = sorted(((c, x) for c, x in v.items() if x.get("note")), key=lambda cx: cx[1].get("date", ""),
                       reverse=True)[:6]
        return {"compteurs": n, "notes": [{"cle": c, "statut": x["statut"], "note": x["note"]} for c, x in notes]}
    if t == "galerie":
        return {"liens": s.get("liens", [])}
    if t == "captures":
        out = []
        for d in s.get("dossiers", []):
            if not os.path.isdir(d):
                continue
            fs = sorted((f for f in glob.glob(os.path.join(d, "**", "*.png"), recursive=True)
                         + glob.glob(os.path.join(d, "**", "*.jpg"), recursive=True)), key=os.path.getmtime, reverse=True)
            out.append({"dossier": d, "nombre": len(fs), "date": time.strftime("%Y-%m-%d", time.localtime(os.path.getmtime(fs[0]))) if fs else "",
                        "images": [{"vignette": "/tableau/vignette?f=" + quote(f), "plein": "/tableau/fichier?f=" + quote(f),
                                    "nom": os.path.relpath(f, d)} for f in fs[:int(s.get("par_dossier", 8))]]})
        return {"dossiers": out}
    if t == "modeles_jeu":
        cat = lire_json(s["catalogue"], {}).get("modeles", {})
        out = []
        for nom, v in cat.items():
            if not isinstance(v, dict) or not v.get("fichiers"):
                continue
            rel = v["fichiers"][0].replace("res://", "")
            if s.get("filtre_dossier") and not rel.startswith(s["filtre_dossier"]):
                continue
            out.append({"nom": nom, "fichier": rel, "voir": "/voir?glb=" + quote("/depot/" + rel) + "&titre=" + quote(nom),
                        "hauteur": v.get("hauteur")})
        return {"modeles": out}
    if t == "documents":
        fs = []
        for m in s.get("motifs", []):
            fs += sorted(glob.glob(os.path.join(s["racine"], m)))
        return {"documents": [{"titre": os.path.relpath(f, s["racine"]).replace("\\", "/"),
                               "url": "/document?f=" + quote(os.path.relpath(f, C["depot_jeu"]).replace("\\", "/"))}
                              for f in fs if dans(f, C["depot_jeu"])]}
    if t == "liens":
        return {"liens": [{"titre": l["titre"], "existe": os.path.exists(l["chemin"]), "index": i}
                          for i, l in enumerate(s.get("liens", []))]}
    return {}


@routeur.get("/tableau", response_class=HTMLResponse)
def page():
    from . import pages
    return pages._page("tableau.html")


@routeur.get("/tableau/donnees")
def donnees(projet: str = ""):
    p = projets.charger(projet or None)
    secs = []
    for k, s in enumerate(config_tableau(p)["sections"]):
        try:
            secs.append(dict(type=s["type"], titre=s.get("titre", ""), index=k, **_section(p, s, k)))
        except Exception as e:
            secs.append({"type": s["type"], "titre": s.get("titre", ""), "index": k, "erreur": str(e)[:200]})
    return JSONResponse({"projet": {"id": p["id"], "nom": p["nom"], "description": p.get("description", "")},
                         "sections": secs, "simulation": simulation.active(),
                         "recommandes": {t: registre.recommande(t) for t in
                                         ("image", "modele3d", "squelette", "musique", "bruitage")}})


def _autorise(f, p):
    return dans(f, *_dossiers_captures(p))


@routeur.get("/tableau/vignette")
def vignette(f: str, projet: str = ""):
    p = projets.charger(projet or None)
    if not _autorise(f, p) or not os.path.isfile(f):  # confiné AVANT de toucher au disque
        return Response(status_code=404)
    h = hashlib.md5(f"{f}|{os.path.getmtime(f)}".encode()).hexdigest()
    sortie = os.path.join(galerie.VIGNETTES, "t_" + h + ".jpg")
    if not os.path.exists(sortie):
        try:
            with Image.open(f) as im:
                im = im.convert("RGB")
                im.thumbnail((256, 256))
                tmp = f"{sortie}.{threading.get_ident()}.tmp"
                im.save(tmp, "JPEG", quality=80)
            os.replace(tmp, sortie)
        except (OSError, ValueError):
            return Response(status_code=404)
    return FileResponse(sortie, media_type="image/jpeg")


@routeur.get("/tableau/fichier")
def fichier(f: str, projet: str = ""):
    p = projets.charger(projet or None)
    if not _autorise(f, p) or not os.path.isfile(f):  # confiné AVANT de toucher au disque
        return Response(status_code=404)
    return FileResponse(f)


@routeur.post("/tableau/ouvrir")
def ouvrir(d=Depends(corps_json)):
    """Ouvre sur le PC un lien CONFIGURÉ (par son numéro dans tableau.json) : jamais un chemin envoyé par la page."""
    if not isinstance(d, dict):
        raise HTTPException(status_code=400, detail="il faut {projet, section, index}")
    p = projets.charger(d.get("projet") or None)
    try:
        s = config_tableau(p)["sections"][int(d["section"])]
        if s["type"] != "liens":
            raise HTTPException(status_code=400, detail="section sans liens")
        chemin = s["liens"][int(d["index"])]["chemin"]
    except (KeyError, IndexError, TypeError, ValueError):
        raise HTTPException(status_code=400, detail="lien inconnu (section, index)")
    if not os.path.exists(chemin):
        raise HTTPException(status_code=404, detail="introuvable : " + chemin)
    if not hasattr(os, "startfile") or simulation.active():
        raise HTTPException(status_code=400, detail="ouvrir un programme n'est possible que sur le PC Windows de l'Atelier")
    os.startfile(chemin)
    return {"ok": True}
