"""Contrôle par vision avec un modèle local (P-108), lancé par travaux/controle_vision.py dans son propre venv.

ÉTAT : écrit d'après la documentation du dépôt QwenLM/Qwen3-VL (transformers >= 4.57, AutoModelForImageTextToText),
PAS ENCORE ESSAYÉ : le modèle n'est pas installé sur le PC (il faut l'accord écrit de jonathan à la session du PC).
Le premier essai réel se fait à l'installation, et ce fichier est corrigé à ce moment-là si besoin.

    python vision_locale.py demande.json

demande.json : {images: [chemins], description, contexte, systeme, poids: dossier local des poids, sortie: fichier}.
Écrit dans `sortie` : {ok, note, defauts, resume}. Rien n'est téléchargé : les poids sont lus sur le disque."""
import json
import re
import sys


def extraire_json(texte):
    """Le premier objet JSON de la réponse du modèle (il arrive qu'il l'entoure de texte ou de ```json)."""
    debut = texte.find("{")
    while debut >= 0:
        fin = texte.rfind("}")
        while fin > debut:
            try:
                v = json.loads(texte[debut:fin + 1])
                if isinstance(v, dict):
                    return v
            except ValueError:
                pass
            fin = texte.rfind("}", debut, fin)
        debut = texte.find("{", debut + 1)
    return None


def verdict_de(texte):
    v = extraire_json(texte) or {}
    note = v.get("note")
    if not isinstance(note, (int, float)):
        m = re.search(r"(\d+)\s*/\s*10", texte)
        note = int(m.group(1)) if m else None
    if note is None:
        raise ValueError("réponse du modèle sans note : " + texte[:400])
    defauts = v.get("defauts") if isinstance(v.get("defauts"), list) else []
    ok = v.get("ok") if isinstance(v.get("ok"), bool) else (note >= 7 and not defauts)
    return {"ok": ok, "note": int(note), "defauts": [str(d) for d in defauts], "resume": str(v.get("resume") or "")}


def main():
    with open(sys.argv[1], encoding="utf-8") as f:
        d = json.load(f)
    from transformers import AutoModelForImageTextToText, AutoProcessor
    modele = AutoModelForImageTextToText.from_pretrained(d["poids"], dtype="auto", device_map="auto",
                                                         local_files_only=True)
    processeur = AutoProcessor.from_pretrained(d["poids"], local_files_only=True)
    consigne = "Contrôle ces images."
    if d.get("description"):
        consigne += "\nDescription demandée : " + d["description"]
    if d.get("contexte"):
        consigne += "\nContexte : " + d["contexte"]
    messages = [{"role": "system", "content": [{"type": "text", "text": d["systeme"]}]},
                {"role": "user", "content": [{"type": "image", "path": i} for i in d["images"]]
                 + [{"type": "text", "text": consigne}]}]
    entrees = processeur.apply_chat_template(messages, tokenize=True, add_generation_prompt=True, return_dict=True,
                                             return_tensors="pt").to(modele.device)
    sortie = modele.generate(**entrees, max_new_tokens=700, do_sample=False)
    texte = processeur.batch_decode(sortie[:, entrees["input_ids"].shape[1]:], skip_special_tokens=True)[0]
    print("RÉPONSE DU MODÈLE :", texte)
    with open(d["sortie"], "w", encoding="utf-8") as f:
        json.dump(verdict_de(texte), f, ensure_ascii=False, indent=1)
    print("VISION OK")


if __name__ == "__main__":
    main()
