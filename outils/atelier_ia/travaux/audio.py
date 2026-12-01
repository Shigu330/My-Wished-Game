"""Travaux « musique » (ACE-Step) et « bruitage » (Stable Audio Open). Chaque son va aussi au catalogue d'écoute
du projet (<audio>\\catalogue_audio.json et la page ecoute.html)."""
import json
import os
import shutil

from noyau import registre
from noyau.config import python_venv
from noyau.outils import ecrire_infos, horodate, lancer, lire_json

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def catalogue_audio(p, fichier, type_, description, infos):
    f = os.path.join(p["audio"], "catalogue_audio.json")
    c = lire_json(f, {})
    c[os.path.basename(fichier)] = {"fichier": fichier, "type": type_, "description": description, "infos": infos,
                                    "projet": p["id"]}
    json.dump(c, open(f, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    ecrire_page_ecoute(p)


def faire_musique(t, p):
    q = t["params"]
    m = registre.entree(t["modele"])
    nom = f"{horodate()}_{q.get('graine', 7)}"
    sortie = os.path.join(p["resultats"], "musiques", nom + ".wav")
    demande = os.path.join(p["resultats"], "travail", nom + "_musique.json")
    prompt = q.get("prompt_brut") or (q["description"] + (", " + q["ambiance"] if q.get("ambiance") else "")
                                      + ", instrumental, game soundtrack")
    json.dump({"prompt": prompt, "duree": q.get("duree", 60), "bouclable": q.get("bouclable", True), "sortie": sortie,
               "graine": q.get("graine", 7)}, open(demande, "w", encoding="utf-8"))
    out = lancer([python_venv(m["venv"]), os.path.join(ICI, "travail_musique.py"), demande], 3600)
    ligne = next((l for l in out.splitlines() if l.startswith("MUSIQUE OK")), "")
    if not ligne:
        raise RuntimeError(f"{m['nom']} : " + out[-300:])
    cat = os.path.join(p["audio"], "musiques", nom + ".wav")
    shutil.copy(sortie, cat)
    ecrire_infos(sortie[:-4], {"Description": prompt, "Duree": q.get("duree", 60), "Bouclable": q.get("bouclable", True),
                               "Rapport": ligne, "Modele_id": t["modele"], "Projet": p["id"]})
    catalogue_audio(p, cat, "musique", prompt, ligne)
    return {"son": sortie, "galerie": cat, "prompt": prompt}, ligne[11:]


def faire_bruitage(t, p):
    q = t["params"]
    m = registre.entree(t["modele"])
    nom = f"{horodate()}_{q.get('graine', 7)}"
    sortie = os.path.join(p["resultats"], "bruitages", nom + ".wav")
    demande = os.path.join(p["resultats"], "travail", nom + "_bruitage.json")
    prompt = q.get("prompt_brut") or q["description"]
    json.dump({"prompt": prompt, "duree": q.get("duree", 2), "sortie": sortie, "graine": q.get("graine", 7)},
              open(demande, "w", encoding="utf-8"))
    out = lancer([python_venv(m["venv"]), os.path.join(ICI, "travail_bruitage.py"), demande], 1800)
    ligne = next((l for l in out.splitlines() if l.startswith("BRUITAGE OK")), "")
    if not ligne:
        raise RuntimeError(f"{m['nom']} : " + out[-300:])
    cat = os.path.join(p["audio"], "bruitages", nom + ".wav")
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
            if v["type"] == type_:
                src = "file:///" + v["fichier"].replace("\\", "/")
                boucle = " loop" if type_ == "musique" else ""
                lignes.append(f"<div class='son'><b>{k}</b><br>{v['description']}<br><small>{v['infos']}</small><br>"
                              f"<audio controls preload='none'{boucle} src='{src}'></audio></div>")
    html = ("<!doctype html><html lang='fr'><meta charset='utf-8'><title>Écoute audio IA — " + p["nom"] + "</title>"
            "<style>body{font-family:Segoe UI,sans-serif;background:#1d2126;color:#eee;max-width:900px;margin:auto;padding:20px}"
            ".son{background:#2a3038;margin:10px 0;padding:10px;border-radius:8px}audio{width:100%;margin-top:6px}"
            "small{color:#aab}</style><h1>Écoute audio IA — " + p["nom"] + "</h1><p>Sons générés en local. "
            "Les musiques jouent en boucle.</p>" + "".join(lignes) + "</html>")
    open(os.path.join(p["audio"], "ecoute.html"), "w", encoding="utf-8").write(html)
