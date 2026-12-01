"""Faux « llama-mtmd-cli » pour les tests du contrôle par vision local : mêmes options que le vrai programme, pas de
modèle. Il vérifie que les fichiers donnés existent, écrit ce qu'il a reçu (FAUX_LLAMA_TRACE) et répond comme le vrai :
des messages, puis un objet JSON à la fin de la sortie. Le texte demandé pilote la réponse :
« défaut simulé » -> un défaut ; « vision en panne » -> aucune réponse lisible ; « vision plantée » -> code d'erreur."""
import json
import os
import sys

a = sys.argv[1:]


def valeur(nom):
    return a[a.index(nom) + 1] if nom in a else ""


images = [a[k + 1] for k, x in enumerate(a) if x == "--image"]
for f in [valeur("-m"), valeur("--mmproj")] + images:
    if not os.path.isfile(f):
        print("error: failed to load", f, file=sys.stderr)
        sys.exit(1)
texte = valeur("-p")
if os.environ.get("FAUX_LLAMA_TRACE"):
    with open(os.environ["FAUX_LLAMA_TRACE"], "a", encoding="utf-8") as f:
        f.write(json.dumps({"images": images, "texte": texte, "options": a}, ensure_ascii=False) + "\n")
print("build: 12900 (faux) with fake compiler", file=sys.stderr)
print("llama_model_loader: loaded meta data with 30 key-value pairs {general.name = faux}", file=sys.stderr)
if "vision plantée" in texte:
    print("CUDA error: out of memory", file=sys.stderr)
    sys.exit(3)
if "vision en panne" in texte:
    print("Je ne peux pas répondre à cette demande.")
    sys.exit(0)
if "défaut simulé" in texte:
    v = {"ok": False, "note": 4, "defauts": ["patte avant gauche en double (vue de face)"], "resume": "Un défaut net."}
else:
    v = {"ok": True, "note": 8, "defauts": [], "resume": f"Rien à signaler sur {len(images)} image(s)."}
print("Voici mon contrôle :\n```json\n" + json.dumps(v, ensure_ascii=False, indent=1) + "\n```")
print("llama_perf_context_print: total time = 812.00 ms / 1300 tokens", file=sys.stderr)
