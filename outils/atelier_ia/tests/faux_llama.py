"""Faux « llama-mtmd-cli » pour les tests du contrôle par vision local : mêmes options que le vrai programme, pas de
modèle. Il vérifie que les fichiers donnés existent, écrit ce qu'il a reçu (FAUX_LLAMA_TRACE) et répond comme le vrai :
des messages, puis un objet JSON à la fin de la sortie. Le texte demandé pilote la réponse :
« défaut simulé » -> un défaut ; « vision en panne » -> aucune réponse lisible ; « vision plantée » -> code d'erreur ;
« mauvaise espèce simulée » -> le modèle voit une autre espèce mais note 10 (P-127) ; « trop indulgent simulé » -> 10
sans aucun défaut ; « défaut grave simulé » -> une queue manquante notée 9. Les images d'un dossier de cas peuvent
aussi piloter la réponse : un fichier « reponse.json » à côté de la première image est rendu tel quel."""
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
reponse = os.path.join(os.path.dirname(images[0]), "reponse.json") if images else ""
desc = texte.split("Description demandée : ", 1)[1].split("\n", 1)[0] if "Description demandée : " in texte else ""
if reponse and os.path.isfile(reponse):
    with open(reponse, encoding="utf-8") as fic:
        v = json.load(fic)
elif "mauvaise espèce simulée" in desc:
    v = {"vu": "un grand-duc d'Europe (aigrettes, yeux orange)", "parties": ["2 ailes", "2 aigrettes"],
         "espece_conforme": False, "defauts": [], "defauts_graves": [], "note": 10, "ok": True, "resume": "Très beau."}
elif "trop indulgent simulé" in desc:
    v = {"vu": "un hérisson", "parties": ["4 pattes"], "espece_conforme": True, "defauts": [], "defauts_graves": [],
         "note": 10, "ok": True, "resume": "Parfait."}
elif "défaut grave simulé" in desc:
    v = {"vu": "une fouine", "parties": ["4 pattes", "queue presque absente"], "espece_conforme": True,
         "defauts": ["pelage un peu lisse"], "defauts_graves": ["queue presque absente"], "note": 9, "ok": True,
         "resume": "Belle fouine."}
elif "défaut simulé" in desc:
    v = {"ok": False, "note": 4, "defauts": ["patte avant gauche en double (vue de face)"], "resume": "Un défaut net."}
else:
    v = {"ok": True, "note": 8, "defauts": [], "resume": f"Rien à signaler sur {len(images)} image(s)."}
print("Voici mon contrôle :\n```json\n" + json.dumps(v, ensure_ascii=False, indent=1) + "\n```")
print("llama_perf_context_print: total time = 812.00 ms / 1300 tokens", file=sys.stderr)
