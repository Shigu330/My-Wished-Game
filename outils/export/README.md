# Export de la démo

`exporter.sh` fait tout l'export Windows, sans étape à la main. Il s'arrête **sans exporter** à la première étape ratée.

## Lancer

Sur le PC, depuis n'importe quel dossier (Git Bash) :

```
bash outils/export/exporter.sh --arbre <copie Git dédiée à l'export> --meshy <copie qui a les fichiers Meshy> \
     --godot <godot.exe> --sortie <dossier>/PacteDeCendre_demo.exe [--revision origin/main] [--porte <script>]
```

Chaque option peut aussi venir de l'environnement :

| Option | Variable | Par défaut |
|---|---|---|
| `--arbre` | `EXPORT_ARBRE` | (obligatoire) |
| `--meshy` | `EXPORT_MESHY` | (obligatoire) |
| `--godot` | `EXPORT_GODOT` | (obligatoire) |
| `--sortie` | `EXPORT_SORTIE` | (obligatoire) |
| `--revision` | `EXPORT_REVISION` | `origin/main` |
| `--porte` | `EXPORT_PORTE` | aucune |
| `--preset` | `EXPORT_PRESET` | `Windows Desktop` |

Aucun chemin du PC n'est écrit dans le dépôt : il est public.

- `--arbre` : une copie Git qui ne sert qu'à l'export. Le script y fait `checkout --detach`.
- `--porte` : un script optionnel qui sort en erreur si la carte graphique est prise (génération IA en cours…). Il est appelé avant de commencer et avant l'export.
- Le script refuse aussi de démarrer si le jeu tourne.

## Étapes

1. Porte : le jeu ne tourne pas, la carte graphique est libre. L'import et les tests du script tournent avec un `APPDATA` temporaire : leurs journaux ne vont pas dans `%APPDATA%\Pacte de Cendre` (le dossier du joueur). L'export garde le vrai `APPDATA`, où sont les modèles d'export de Godot.
2. `git fetch`, `checkout --detach <révision>`, `git lfs pull`. Avant le checkout, les `.import` et `.uid` non suivis de la copie que la révision suit sont retirés : sinon Git refuse le checkout.
3. `copie_meshy.py` : copie les fichiers Meshy cités par `donnees/meshy.json`, avec leurs réglages d'import (tables d'os des héros). `assets/meshy/` est ignoré par Git.
4. `--import`, puis `tests/outils/textures_meshy.gd` (compression en mémoire vidéo, taille max), puis `--import` encore.
5. **Contrôle bloquant** : `textures_meshy.gd -- --verifier`. Si une image Meshy importée n'est pas compressée ou dépasse 1024, l'export est refusé.
6. **Contrôle bloquant** : `tests/test_meshy_anime.gd` (tables d'os, textures) doit passer sans échec.
7. `--export-release`, puis la taille et l'empreinte SHA-256 de l'exe.

## Après l'export

Ces deux étapes restent à part :
- la vérification dans le pack exporté (`--main-pack <exe> -s <script>`, avec un `APPDATA` à part) ;
- la copie de l'exe vers son dossier de partage.

Le script ne lance pas le jeu et ne touche ni à la sauvegarde ni aux options du joueur.
