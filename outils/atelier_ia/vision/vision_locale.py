"""Contrôle par vision avec le modèle LOCAL (P-108) : Qwen3-VL au format GGUF, lancé par llama.cpp.

Installé sur le PC le 01/12 avec l'accord écrit de jonathan (poids Qwen/Qwen3-VL-8B-Instruct-GGUF, Apache 2.0 ;
moteur llama.cpp, MIT). Aucun venv : llama.cpp est un programme, et ce fichier n'utilise que Python.

L'Atelier s'en sert par travaux/controle_vision.py (dans la file de la carte graphique). Pour un essai à la main,
Atelier arrêté ou file vide (une seule tâche à la fois sur la carte) :

    python vision_locale.py --programme llama-mtmd-cli.exe --poids modele.gguf --projecteur mmproj.gguf
                            image1.png [image2.png ...] [--description "un renard roux"]

Le programme est lancé une fois par contrôle : il charge le modèle, répond et s'arrête, la carte est rendue."""
import json
import re
import subprocess
import sys

# Réglages mesurés sur le PC (4070 Ti, 12 Go) : tout le modèle sur la carte, 8192 jetons de contexte (5 images),
# réponse courte et peu de hasard. modeles.json peut les remplacer (clé « options » de la fiche).
OPTIONS = ["-ngl", "99", "-c", "8192", "--temp", "0.2", "-n", "600", "--no-warmup"]
CONSIGNE_JSON = ("Réponds par un seul objet JSON, sans texte autour : {\"ok\": true ou false, \"note\": entier de 0 à "
                 "10, \"defauts\": [phrases courtes en français], \"resume\": \"une phrase en français\"}.")


def consigne(systeme, description="", contexte=""):
    """Le texte donné au modèle : la grille du contrôle, ce qui était demandé, le contexte, puis le format."""
    t = systeme.strip() + "\n\nContrôle ces images."
    if description:
        t += "\nDescription demandée : " + description
    if contexte:
        t += "\nContexte : " + contexte
    return t + "\n" + CONSIGNE_JSON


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


def verdict_de(texte):
    """{ok, note, defauts, resume} lu dans la sortie du modèle ; ValueError s'il n'y a pas de note."""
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
    defauts = [str(d)[:300] for d in v.get("defauts")][:20] if isinstance(v.get("defauts"), list) else []
    ok = v.get("ok") if isinstance(v.get("ok"), bool) else (note >= 7 and not defauts)
    return {"ok": bool(ok), "note": note, "defauts": defauts, "resume": str(v.get("resume") or "")[:400]}


def main(argv):
    def option(nom, defaut=""):
        return argv[argv.index(nom) + 1] if nom in argv else defaut
    nommes = {"--programme", "--poids", "--projecteur", "--description"}
    images = [a for k, a in enumerate(argv) if not a.startswith("--") and (k == 0 or argv[k - 1] not in nommes)]
    if not images or not all(option(n) for n in ("--programme", "--poids", "--projecteur")):
        print(__doc__)
        return 2
    texte = consigne("Tu es le contrôleur qualité visuel d'un jeu vidéo. Cherche les vrais défauts visibles des "
                     "images (anatomie, matière, géométrie, texture perdue, écart avec la description). Le fond blanc "
                     "uni est voulu.", option("--description"))
    r = subprocess.run(commande(option("--programme"), option("--poids"), option("--projecteur"), images, texte),
                       capture_output=True, text=True, encoding="utf-8", errors="replace")
    print(r.stdout[-2000:])
    print(json.dumps(verdict_de(r.stdout), ensure_ascii=False, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
