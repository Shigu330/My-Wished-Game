# My Wished Game

RPG 3D original en cours de création avec Godot 4 : un groupe de 4 héros, des jobs, et une créature liée à chaque héros, qui évolue et peut fusionner avec lui en combat.

Dossier de conception : voir le document « Dossier de démarrage du RPG » dans le projet Claude.

## Ouvrir le projet

1. Récupère le projet dans `C:\MyGame` :
   ```
   cd C:\MyGame
   git lfs install
   git clone https://github.com/Shigu330/My-Wished-Game.git
   ```
   Si le dossier existe déjà : `cd C:\MyGame\My-Wished-Game` puis `git pull`.
2. Lance Godot, clique sur **Importer**, choisis `C:\MyGame\My-Wished-Game\project.godot`, puis **Importer et modifier**.
3. Appuie sur **F5** (ou le bouton ▶ en haut à droite) pour lancer la scène de test.

## Contrôles de la scène de test

- Clavier : ZQSD, WASD ou les flèches
- Manette : stick gauche ou croix directionnelle

## Organisation

| Dossier | Contenu |
| --- | --- |
| `scenes/` | Les scènes du jeu (`test/` = scène de test de l'étape 1) |
| `scripts/` | Le code GDScript |
| `shaders/` | Shader toon et contour communs à tous les modèles |
| `assets/personnages` | Héros et PNJ (VRoid, format .vrm) |
| `assets/creatures` | Créatures (modèles retouchés dans Blender) |
| `assets/decors` | Nature, villages, donjons |
| `assets/ui`, `assets/audio` | Interface, musiques et sons |
| `addons/` | Extensions Godot (VRM viendra ici) |

Les gros fichiers (modèles, textures, sons) passent par Git LFS : lance `git lfs install` une fois sur ton PC avant de cloner.
