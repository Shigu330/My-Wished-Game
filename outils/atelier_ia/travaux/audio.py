"""Travaux « musique » (ACE-Step) et « bruitage » (Stable Audio Open). Chaque son va aussi au catalogue d'écoute
du projet (<audio>\\catalogue_audio.json et la page ecoute.html)."""
import html
import os
import shutil

from noyau import file, registre, simulation
from noyau.config import C, python_venv
from noyau.outils import ecrire_infos, horodate, lancer, lire_json
from noyau.stockage import ecrire_json, modifier_json

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def catalogue_audio(p, fichier, type_, description, infos):
    def poser(c):
        c[os.path.basename(fichier)] = {"fichier": fichier, "type": type_, "description": description, "infos": infos,
                                        "projet": p["id"]}
    modifier_json(os.path.join(p["audio"], "catalogue_audio.json"), {}, poser)
    ecrire_page_ecoute(p)


def _generer(t, p, genre, script, marque, demande, delai):
    """Une génération audio (musique ou bruitage) : le modèle tourne dans son environnement, carte graphique tenue
    le temps du calcul seulement. Rend la ligne de rapport du script (durée, crête…)."""
    m = registre.entree(t["modele"])
    with file.carte("audio:" + m["moteur"]):
        if simulation.active():
            return f"{marque} " + simulation.son(demande["sortie"], demande["duree"], demande["graine"])
        f = os.path.join(p["resultats"], "travail", os.path.basename(demande["sortie"])[:-4] + f"_{genre}.json")
        ecrire_json(f, demande)
        out = lancer([python_venv(m["venv"]), os.path.join(ICI, script), f], delai)
    ligne = next((x for x in out.splitlines() if x.startswith(marque)), "")
    if not ligne:
        raise RuntimeError(f"{m['nom']} : " + out[-300:])
    return ligne


def faire_musique(t, p):
    q = t["params"]
    nom = file.etape(t, "nom", lambda: f"{horodate()}_{q.get('graine', 7)}")
    sortie = os.path.join(p["resultats"], "musiques", nom + ".wav")
    os.makedirs(os.path.dirname(sortie), exist_ok=True)
    prompt = q.get("prompt_brut") or (q["description"] + (", " + q["ambiance"] if q.get("ambiance") else "")
                                      + ", instrumental, game soundtrack")
    ligne = file.etape(t, "son", lambda: _generer(t, p, "musique", "travail_musique.py", "MUSIQUE OK", {
        "prompt": prompt, "duree": q.get("duree", 60), "bouclable": q.get("bouclable", True), "sortie": sortie,
        "graine": q.get("graine", 7), "depot": os.path.join(C["local"], "ace-step")}, 3600))
    cat = os.path.join(p["audio"], "musiques", nom + ".wav")
    os.makedirs(os.path.dirname(cat), exist_ok=True)
    shutil.copy(sortie, cat)
    ecrire_infos(sortie[:-4], {"Description": prompt, "Duree": q.get("duree", 60), "Bouclable": q.get("bouclable", True),
                               "Rapport": ligne, "Modele_id": t["modele"], "Projet": p["id"]})
    catalogue_audio(p, cat, "musique", prompt, ligne)
    return {"son": sortie, "galerie": cat, "prompt": prompt}, ligne[11:]


def faire_bruitage(t, p):
    q = t["params"]
    nom = file.etape(t, "nom", lambda: f"{horodate()}_{q.get('graine', 7)}")
    sortie = os.path.join(p["resultats"], "bruitages", nom + ".wav")
    os.makedirs(os.path.dirname(sortie), exist_ok=True)
    prompt = q.get("prompt_brut") or q["description"]
    ligne = file.etape(t, "son", lambda: _generer(t, p, "bruitage", "travail_bruitage.py", "BRUITAGE OK", {
        "prompt": prompt, "duree": q.get("duree", 2), "sortie": sortie, "graine": q.get("graine", 7),
        "poids": os.path.join(C["local"], "poids_stableaudio")}, 1800))
    cat = os.path.join(p["audio"], "bruitages", nom + ".wav")
    os.makedirs(os.path.dirname(cat), exist_ok=True)
    shutil.copy(sortie, cat)
    ecrire_infos(sortie[:-4], {"Description": prompt, "Duree": q.get("duree", 2), "Rapport": ligne,
                               "Modele_id": t["modele"], "Projet": p["id"]})
    catalogue_audio(p, cat, "bruitage", prompt, ligne)
    return {"son": sortie, "galerie": cat, "prompt": prompt}, ligne[12:]


def ecrire_page_ecoute(p):
    """Page HTML locale d'écoute du projet : tous les sons de son catalogue, avec lecteur."""
    c = lire_json(os.path.join(p["audio"], "catalogue_audio.json"), {})
    lignes = []
    for type_, titre in (("musique", "Musiques"), ("bruitage", "Bruitages")):
        lignes.append(f"<h2>{titre}</h2>")
        for k, v in sorted(c.items(), reverse=True):
            if v.get("type") == type_:
                src = "file:///" + str(v.get("fichier", "")).replace("\\", "/")
                boucle = " loop" if type_ == "musique" else ""
                lignes.append(f"<div class='son'><b>{html.escape(k)}</b><br>{html.escape(str(v.get('description', '')))}"
                              f"<br><small>{html.escape(str(v.get('infos', '')))}</small><br>"
                              f"<audio controls preload='none'{boucle} src='{html.escape(src, quote=True)}'></audio></div>")
    page = ("<!doctype html><html lang='fr'><meta charset='utf-8'><title>Écoute audio IA — " + html.escape(p["nom"])
            + "</title><style>body{font-family:Segoe UI,sans-serif;background:#1d2126;color:#eee;max-width:900px;"
            "margin:auto;padding:20px}.son{background:#2a3038;margin:10px 0;padding:10px;border-radius:8px}"
            "audio{width:100%;margin-top:6px}small{color:#aab}</style><h1>Écoute audio IA — " + html.escape(p["nom"])
            + "</h1><p>Sons générés en local. Les musiques jouent en boucle.</p>" + "".join(lignes) + "</html>")
    with open(os.path.join(p["audio"], "ecoute.html"), "w", encoding="utf-8") as f:
        f.write(page)
