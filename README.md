# Pacte de Cendre

RPG 3D au tour par tour fait avec Godot 4.7 (GDScript). On joue des Appelés nés au fond d'une tour enterrée, chacun lié à une créature. Ils montent étage par étage pour sortir à la surface, le Dehors.

La démo est gratuite, pour Windows, sur itch.io. Elle contient la première tour en entier (7 étages) et toutes les mécaniques de base : combat au tour par tour, éléments, Voies, apprivoisement et évolution des créatures, gardiens et choix d'alignement.

## Ouvrir le projet

1. Installe Git LFS une fois (`git lfs install`), puis clone le dépôt :
   ```
   git clone https://github.com/Shigu330/My-Wished-Game.git
   ```
   Les modèles, textures et sons passent par Git LFS. Sans LFS, le jeu se lance quand même, avec des formes simples à la place des modèles.
2. Ouvre `project.godot` avec **Godot 4.7.2**.
3. Appuie sur **F5** : le jeu démarre sur le menu principal.

## Contrôles

Le jeu lit les touches physiques et les affiche selon la disposition du clavier : en AZERTY, on se déplace avec **ZQSD**, en QWERTY avec **WASD** (ce sont les mêmes touches, jamais les deux à la fois). Les flèches et la manette marchent aussi. Toutes les touches se changent dans **Options**, section « Contrôles (clavier) ».

## Tests

- Tous les tests : `godot --headless --path . -s tests/lancer_tests.gd`
- Un seul test : la commande est écrite en tête de chaque `tests/test_*.gd`.
- Le nombre minimum de tests par fichier est dans `tests/plancher_tests.json`. GitHub lance la vérification « Tests » sur chaque PR.
- Les tests n'écrivent jamais la sauvegarde ni les options du joueur.

## Organisation

| Dossier | Contenu |
| --- | --- |
| `scenes/` | Scènes du jeu (menus, zones, combat) |
| `scripts/` | Code GDScript |
| `donnees/` | Toutes les données moddables (JSON) : compétences, combattants, éléments, modèles… |
| `traductions/` | Textes traduits |
| `shaders/` | Rendu « toon » et contours |
| `assets/` | Modèles, textures, sons et musiques (chaque dossier a son `SOURCES.txt`) |
| `tests/` | Tests, captures et simulateur d'équilibrage |
| `exemples_mods/` | Un mod d'exemple complet |
| `outils/` | Outils de production (Atelier IA, scripts) |
| `docs/` | Conception (`docs/conception/`), suivi du projet (`docs/suivi/SUIVI.md`), guide des mods (`docs/MODDING.md`) |

## Mods et licences

- Les mods s'installent dans un dossier `mods/` à côté du jeu, ou dans `%APPDATA%\Pacte de Cendre\mods`. Voir `docs/MODDING.md`.
- Toutes les ressources sont gratuites, sous licence claire (CC0 de préférence). Les sources sont détaillées dans `LICENCES.md` et dans le `SOURCES.txt` de chaque dossier.
