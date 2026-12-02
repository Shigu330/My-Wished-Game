# P-142 : prompts des créatures non animales (série lot_995e3d, 02/12)

Un dossier par sujet : Le Mur, Éboulis vivant, Racine vive, Cœur-d'Orage, martinet noir, loutre.

| Fichier | Contenu |
|---|---|
| `prompt.txt` | Le champ `prompt` de la brique « prompt » de `resultat.json`, tel quel (celui du 1er essai) |
| `criteres.json` | Critères du sujet (nature, mouvement, taille, élément, étage, description), catégorie du prompt, et la demande de la série |
| `essais_image.json` | Pour chaque essai : graine, note, défauts, mineurs, consignes ajoutées et **prompt réellement envoyé** (`prompt` + `, ` + consignes) |
| `essai_1.png` … `essai_3.png` | Les 3 essais (tous refusés) |
| `reference.png` | L'image gardée (l'essai `essai_garde`) |

## Modèle d'images et réglages

- Modèle `qwen_precis` de l'Atelier = **Qwen-Image** (Qwen/Qwen-Image, révision 75e0b4b), transformer
  **GGUF Q5_K_M** (city96/Qwen-Image-gguf), encodeur de texte Qwen2.5-VL 7B gardé en float8, VAE d'origine ;
  diffusers `QwenImagePipeline` (venv_flux).
- **LoRA : Qwen-Image-Lightning 8 steps V2.0 bf16** (lightx2v/Qwen-Image-Lightning), poids 1,0.
- **8 pas**, `true_cfg_scale = 1.0` : **pas de prompt négatif** (avec Lightning, l'Atelier ne le passe pas ; le
  `negatif_3d` du projet est ignoré). Les « sans … » / « no … » ne vivent que dans le prompt positif.
- Taille **1024 × 1024**.
- Graine : celle de la demande pour l'essai 1, puis `graine + 7919 × (essai − 1)` ; les valeurs sont dans
  `essais_image.json`.
- Réglage « Descriptions traduites en anglais » : **désactivé** → la description française part telle quelle en tête
  du prompt.
- Essais 2 et 3 : le prompt reçoit les consignes tirées des défauts de l'essai précédent (`consignes_ajoutees`).

## Ce qui saute aux yeux

Le Mur (`elementaire/bipede`), Éboulis vivant et Cœur-d'Orage (`elementaire/quadrupede`) prennent le modèle de
prompt **« creature »**, fait pour les animaux : « full body standing on all four legs », « large expressive eyes »,
« clean readable muzzle and nose », « fur, feathers or scales with a clear pattern », « claws or hooves ». Pour Le Mur,
un bipède, le prompt dit même « standing on all four legs ». La loutre et le martinet le prennent aussi.
Racine vive (`plante/rampant`) prend la catégorie **« decor »**.
