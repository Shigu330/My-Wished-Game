r"""Contrôle par vision avec le modèle LOCAL (P-108) : Qwen3-VL au format GGUF, lancé par llama.cpp.

Installé sur le PC le 01/12 avec l'accord écrit de jonathan (poids Qwen/Qwen3-VL-8B-Instruct-GGUF, Apache 2.0 ;
moteur llama.cpp, MIT). Aucun venv : llama.cpp est un programme, et ce fichier n'utilise que Python.

L'Atelier s'en sert par travaux/controle_vision.py (dans la file de la carte graphique). Pour un essai à la main,
Atelier arrêté ou file vide (une seule tâche à la fois sur la carte) :

    python vision_locale.py --programme llama-mtmd-cli.exe --poids modele.gguf --projecteur mmproj.gguf
                            image1.png [image2.png ...] [--description "un renard roux"]

Rejouer les cas d'essai de P-127 (un sous-dossier par cas : ses images, description.txt, et note_api.txt avec la
note de l'API sur les mêmes images, suivie du mot « espece » si c'est la mauvaise espèce) :

    python vision_locale.py --programme ... --poids ... --projecteur ... --cas local\installateurs\vision\cas_controle

Le programme est lancé une fois par contrôle : il charge le modèle, répond et s'arrête, la carte est rendue."""
import json
import os
import re
import subprocess
import sys

# Réglages mesurés sur le PC (4070 Ti, 12 Go) : tout le modèle sur la carte, 8192 jetons de contexte (5 images),
# réponse courte et peu de hasard. modeles.json peut les remplacer (clé « options » de la fiche).
OPTIONS = ["-ngl", "99", "-c", "8192", "--temp", "0.2", "-n", "600", "--no-warmup"]
# P-127 : le modèle local était trop indulgent (10/10 à un grand-duc demandé comme chouette effraie, 9/10 à une
# fouine presque sans queue). Il doit d'abord dire ce qu'il voit, SANS regarder la demande, puis comparer ; la note
# est ensuite bornée ici, dans le code, selon ce qu'il a lui-même écrit (on ne se fie pas à sa note seule).
PLAFOND_SANS_DEFAUT = 8   # aucun défaut listé : un « 10 » sans un mot de critique ne vaut pas plus que 8
PLAFOND_DEFAUT = 7        # au moins un défaut mineur
PLAFOND_GRAVE = 5         # un défaut grave (anatomie, partie manquante ou en trop, sujet coupé)
PLAFOND_ESPECE = 3        # mauvaise espèce ou mauvais sujet : inutilisable tel quel
METHODE = (
    "Méthode, dans cet ordre, sans sauter d'étape :\n"
    "1. Décris ce que tu vois AVANT de lire la demande : le sujet au plus précis (espèce exacte pour un animal, avec "
    "les traits qui la distinguent des espèces voisines), puis les parties visibles comptées (têtes, yeux, oreilles, "
    "pattes, queue, ailes, bras, mains, cornes ou bois), leur forme et leur taille relative, la matière et les "
    "couleurs, ce qui entoure le sujet.\n"
    "2. Compare à la description demandée : est-ce le même sujet et la même espèce (une espèce voisine est une "
    "mauvaise espèce) ? Quelles parties manquent, sont en trop, trop courtes, déformées, fondues ou coupées ?\n"
    "3. Liste chaque écart dans « defauts ». Mets dans « defauts_graves » ceux qui touchent l'espèce, l'anatomie "
    "(partie manquante, en trop ou déformée) ou un sujet coupé.\n"
    "4. Note sévère : sans aucun défaut listé, 8 au plus ; un défaut grave, 5 au plus ; une mauvaise espèce, 3 au "
    "plus. Ne mets pas 9 ou 10 par politesse.")
CONSIGNE_JSON = ("Réponds par un seul objet JSON, sans texte autour, champs dans cet ordre : {\"vu\": \"le sujet et "
                 "l'espèce que tu vois\", \"parties\": [\"partie vue avec son nombre\"], \"espece_conforme\": true ou "
                 "false, \"defauts\": [phrases courtes en français], \"defauts_graves\": [phrases courtes], \"note\": "
                 "entier de 0 à 10, \"ok\": true ou false, \"resume\": \"une phrase en français\"}.")


def consigne(systeme, description="", contexte=""):
    """Le texte donné au modèle : la grille du contrôle, ce qui était demandé, le contexte, la méthode (voir d'abord,
    comparer ensuite), puis le format."""
    t = systeme.strip() + "\n\nContrôle ces images."
    if description:
        t += "\nDescription demandée : " + description
    if contexte:
        t += "\nContexte : " + contexte
    return t + "\n" + METHODE + "\n" + CONSIGNE_JSON


def commande(programme, poids, projecteur, images, texte, options=None):
    """La ligne de commande de llama.cpp (llama-mtmd-cli). Un « programme » en .py est lancé par Python : c'est
    ainsi que les tests remplacent llama.cpp par un faux programme."""
    debut = [sys.executable, programme] if str(programme).lower().endswith(".py") else [programme]
    cmd = debut + ["-m", poids, "--mmproj", projecteur]
    for i in images:
        cmd += ["--image", str(i)]
    return cmd + ["-p", texte] + [str(o) for o in (OPTIONS if options is None else options)]


def extraire_json(texte):
    """Le DERNIER objet JSON de la sortie qui porte une note : la réponse du modèle arrive à la fin, après les
    messages du programme, et parfois entourée de texte ou de ```json."""
    decodeur = json.JSONDecoder()
    debut = texte.rfind("{")
    while debut >= 0:
        try:
            v, _ = decodeur.raw_decode(texte[debut:])
            if isinstance(v, dict) and "note" in v:
                return v
        except ValueError:
            pass
        debut = texte.rfind("{", 0, debut)
    return None


def _liste(v, cle):
    return [str(d)[:300] for d in v.get(cle) if str(d).strip()][:20] if isinstance(v.get(cle), list) else []


def verdict_de(texte):
    """{ok, note, defauts, resume} lu dans la sortie du modèle ; ValueError s'il n'y a pas de note.

    Avec la consigne de P-127, la réponse dit aussi ce que le modèle a vu (« vu », « parties », « espece_conforme »,
    « defauts_graves ») ; la note est alors bornée par ce qu'il a écrit : mauvaise espèce 3, défaut grave 5, défaut
    mineur 7, aucun défaut 8. « plafond » dit quelle borne a joué, « note_modele » la note qu'il avait donnée."""
    v = extraire_json(texte) or {}
    note = v.get("note")
    if isinstance(note, str) and note.strip().isdigit():
        note = int(note)
    if not isinstance(note, (int, float)) or isinstance(note, bool):
        m = re.findall(r"(\d+)\s*/\s*10\b", texte[-600:])
        note = int(m[-1]) if m else None
    if note is None:
        raise ValueError("réponse du modèle sans note : " + texte[-400:])
    note = max(0, min(10, int(round(note))))
    vu = str(v.get("vu") or "").strip()[:200]
    graves = _liste(v, "defauts_graves")
    defauts = _liste(v, "defauts")
    if v.get("espece_conforme") is False:
        espece = "mauvaise espèce ou mauvais sujet" + (" : vu « " + vu + " »" if vu else "")
        if not any("espèce" in d.lower() or "espece" in d.lower() for d in graves + defauts):
            graves.insert(0, espece)
    defauts = graves + [d for d in defauts if d not in graves]
    if v.get("espece_conforme") is False:
        plafond, raison = PLAFOND_ESPECE, "mauvaise espèce"
    elif graves:
        plafond, raison = PLAFOND_GRAVE, "défaut grave"
    elif defauts:
        plafond, raison = PLAFOND_DEFAUT, "défaut listé"
    else:
        plafond, raison = PLAFOND_SANS_DEFAUT, "aucun défaut listé"
    r = {}
    if note > plafond:
        r = {"note_modele": note, "plafond": f"{raison} : {note} ramené à {plafond}"}
        note = plafond
    ok = v.get("ok") if isinstance(v.get("ok"), bool) else (note >= 7 and not defauts)
    ok = bool(ok) and not graves  # un défaut grave n'est jamais « ok », quoi que le modèle ait répondu
    resume = str(v.get("resume") or "")[:400]
    if vu:
        resume = ("Vu : " + vu + ". " + resume).strip()[:400]
        r["vu"] = vu
    if _liste(v, "parties"):
        r["parties"] = _liste(v, "parties")
    return dict({"ok": ok, "note": note, "defauts": defauts, "resume": resume}, **r)


def rejouer_cas(dossier, lancer_modele):
    """Rejoue les cas d'essai de P-127 (un sous-dossier par cas : ses images, « description.txt » et, si on l'a,
    « note_api.txt » avec la note donnée par l'API sur les mêmes images). `lancer_modele(images, description)` rend
    la sortie du modèle. Rend une ligne par cas : note locale, note de l'API, écart, et si le cas passe (écart de 2
    au plus ; une mauvaise espèce attendue, « espece » écrit dans note_api.txt, doit être signalée)."""
    lignes = []
    for nom in sorted(os.listdir(dossier)):
        cas = os.path.join(dossier, nom)
        if not os.path.isdir(cas):
            continue
        images = sorted(os.path.join(cas, f) for f in os.listdir(cas)
                        if f.lower().endswith((".png", ".jpg", ".jpeg", ".webp")))
        if not images:
            continue

        def lire(f):
            try:
                with open(os.path.join(cas, f), encoding="utf-8") as fic:
                    return fic.read().strip()
            except OSError:
                return ""
        description, api = lire("description.txt"), lire("note_api.txt")
        ligne = {"cas": nom, "images": len(images), "description": description}
        try:
            v = verdict_de(lancer_modele(images, description))
        except ValueError as e:
            lignes.append(dict(ligne, erreur=str(e)[:300], passe=False))
            continue
        ligne.update(note=v["note"], note_modele=v.get("note_modele", v["note"]), vu=v.get("vu", ""),
                     defauts=v["defauts"])
        m = re.search(r"\d+", api)
        if m:
            ligne["note_api"] = int(m.group())
            ligne["ecart"] = abs(v["note"] - ligne["note_api"])
            ligne["passe"] = ligne["ecart"] <= 2
            if "espece" in api.lower() or "espèce" in api.lower():
                ligne["espece_signalee"] = any("espèce" in d.lower() for d in v["defauts"])
                ligne["passe"] = ligne["passe"] and ligne["espece_signalee"]
        lignes.append(ligne)
    return lignes


SYSTEME_ESSAI = ("Tu es le contrôleur qualité visuel d'un jeu vidéo. Cherche les vrais défauts visibles des images "
                 "(anatomie, matière, géométrie, texture perdue, écart avec la description). Le fond blanc uni est "
                 "voulu.")


def main(argv):
    def option(nom, defaut=""):
        return argv[argv.index(nom) + 1] if nom in argv else defaut
    nommes = {"--programme", "--poids", "--projecteur", "--description", "--cas"}
    images = [a for k, a in enumerate(argv) if not a.startswith("--") and (k == 0 or argv[k - 1] not in nommes)]
    if not (images or option("--cas")) or not all(option(n) for n in ("--programme", "--poids", "--projecteur")):
        print(__doc__)
        return 2

    def lancer_modele(imgs, description):
        r = subprocess.run(commande(option("--programme"), option("--poids"), option("--projecteur"), imgs,
                                    consigne(SYSTEME_ESSAI, description)),
                           capture_output=True, text=True, encoding="utf-8", errors="replace",
                           env=dict(os.environ, PYTHONIOENCODING="utf-8"))  # sortie lue en UTF-8, même sous Windows
        return r.stdout
    if option("--cas"):
        lignes = rejouer_cas(option("--cas"), lancer_modele)
        for x in lignes:
            if "erreur" in x:
                print(f"{x['cas']} : pas de verdict lisible ({x['erreur']})")
                continue
            api = f" · API {x['note_api']} · écart {x['ecart']}" if "note_api" in x else ""
            fin = "" if "passe" not in x else (" · PASSE" if x["passe"] else " · NE PASSE PAS")
            print(f"{x['cas']} : local {x['note']}/10 (le modèle disait {x['note_modele']}){api}{fin}"
                  f"\n    vu : {x['vu'] or '?'}\n    défauts : {' ; '.join(x['defauts']) or 'aucun'}")
        jugés = [x for x in lignes if "passe" in x]
        print(f"\n{sum(x['passe'] for x in jugés)} cas sur {len(jugés)} passent (écart de 2 au plus, espèce signalée).")
        return 0 if jugés and all(x["passe"] for x in jugés) else 1
    sortie = lancer_modele(images, option("--description"))
    print(sortie[-2000:])
    print(json.dumps(verdict_de(sortie), ensure_ascii=False, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
