# Cas de squelette : blaireau

Il s'agit du Tout-en-un de jonathan du 01/12, 14:04 (heure de Belgique), fait depuis l'existant `3d:blaireau` (demande `d3130286`, sujet `tout_2026-12-01_14-04-28`, projet Pacte de Cendre).

## Fichiers

| Fichier | Ce que c'est |
|---|---|
| `modele.glb` | Le modèle texturé avant le squelette (`nuit_3d\3d\blaireau\mesh_20k.glb`, TripoSG + texture projetée). |
| `modele_anime.glb` | Le modèle rigué par le Tout-en-un (étape « squelette »). |
| `modele_anime_jeu.glb` | Le même après la finition jeu, celui que jonathan a regardé. |
| `reference.png` | L'image de référence (Qwen-Image Lightning, graine 7). |
| `resultat.json` | Le plan et les étapes du sujet, avec le prompt complet. |
| `planche_animations_premieres.png` | Idle, Walk, Attack, Hit et Death, en prenant pour chaque nom la **première** action trouvée dans le fichier. |
| `planche_animations_fox.png` | Les mêmes animations, en ne prenant que les actions du squelette posé par le Tout-en-un (`AnimalArmature|…`). |

## Squelette utilisé

- Le plan dit `squelette: fox`, avec `modele_squelette: quaternius` : le squelette du renard de Quaternius, réutilisé pour un blaireau.
- `modele_anime_jeu.glb` contient **32 animations pour un seul squelette** :
  - 8 actions au nom triplé, `AnimalArmature|AnimalArmature|AnimalArmature|Idle/Walk/Run/Death/Headbutt/…`. Elles viennent de l'ancien rig du `blaireau.glb` d'origine (17 os) et ont été recopiées ;
  - 12 actions `AnimalArmature|Attack/Death/Gallop/Idle/…` du squelette renard ;
  - les mêmes 12 encore, sans préfixe (`Attack`, `Death`…).

## Animations qui posent problème (vues sous 2 angles, au début, au milieu et à la fin)

1. **Death, si le jeu prend l'action au nom triplé** (la première qui contient « Death ») : le blaireau ne bouge pas, il reste debout. L'action vise des os de l'ancien rig, qui n'existent plus sous ces noms ou n'ont plus la même place. Idle et Walk au nom triplé bougent à peine, pour la même raison. **C'est sans doute la cause principale des « animations bizarres »** : deux jeux d'actions pour deux squelettes différents vivent dans le même fichier, et le jeu peut prendre le mauvais.
2. **Death avec l'action du renard** : le corps se couche bien, mais il s'enfonce d'environ 12 % de sa taille dans le sol. Un petit fragment (un œil ou un bout de maillage) flotte au-dessus du corps couché : il n'est pas lié aux os du corps.
3. **Walk avec l'action du renard** : les pattes du blaireau, courtes et trapues, ne suivent presque pas les grandes foulées du renard. Le corps se tasse et descend sous le sol (environ 8 %). L'animal glisse plus qu'il ne marche.
4. **Attack et Hit** : ils bougent peu, mais sans casse visible. Le corps descend de 4 à 6 % sous le sol.
5. **Idle** : correct.

## Pistes pour la refonte

- Au moment du rig, supprimer les actions de l'ancien squelette (ou n'en garder qu'un jeu, au nom propre).
- Recaler le squelette du renard sur les proportions du blaireau (pattes plus courtes), ou prendre le squelette « raccoon », plus trapu.
- Recaler le modèle au sol pendant Death et Walk (point le plus bas suivi), et rattacher aux os les morceaux isolés (yeux) avant le transfert des poids.
