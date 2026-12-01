# Cas « dos incohérent » : SPAR3D contre TripoSG (P-125)

Trois sujets de la 1re passe du 01/12 : `ecureuil_roux`, `chouette_effraie` et `pangolin`. La même image de référence a servi aux deux moteurs.

Dans chaque dossier `SUJET/` :

| Fichier | Contenu |
|---|---|
| `reference.png` | L'image de référence. |
| `spar3d/input.png` | L'image détourée que SPAR3D a vraiment lue (`spar3d\0\input.png`). |
| `spar3d/modele_brut.glb` | La sortie brute de SPAR3D (`spar3d\0\mesh.glb`), avant parties, squelette et finition. |
| `spar3d/modele.glb` | Le modèle SPAR3D tel que l'Atelier l'a gardé (`modele.glb` du sujet). |
| `spar3d/vue_face.png`, `spar3d/vue_dos.png` | Les vues de contrôle de l'Atelier, nommées comme l'Atelier les a nommées. |
| `spar3d/verdict.json` | Le contrôle API du modèle SPAR3D. |
| `triposg/forme.glb.rgba.png` | L'image détourée que TripoSG a vraiment lue. |
| `triposg/modele_brut.glb` | La forme brute de TripoSG (`forme.glb`), sans texture. |
| `triposg/modele.glb` | La forme TripoSG avec la texture projetée. |
| `triposg/vue_face.png`, `triposg/vue_dos.png`, `triposg/verdict.json` | Comme pour SPAR3D. |

Notes du contrôle API : SPAR3D 3, 3 et 4 ; TripoSG 3, 3 et 3 (écureuil, chouette, pangolin).

## Ce qu'on voit

- **SPAR3D.** La silhouette est fidèle (queue du pangolin, panache de l'écureuil). Mais le côté qu'on ne voit pas sur la référence est **délavé** : rose pâle pour l'écureuil, bleu pâle pour la chouette, blanchâtre pour le pangolin. La forme y est, la couleur non.
- **Attention aux noms des vues SPAR3D.** Sur ces trois sujets (et sur les 9 de la passe), `vue_dos.png` montre en fait la face détaillée, et `vue_face.png` le dos délavé. L'axe avant lu pour SPAR3D est inversé (lacet décalé de 180°). Le contrôle par vision juge donc un « dos » qui est l'avant. À corriger dans l'orientation des modèles SPAR3D, sinon le jeu les fera aussi marcher à reculons.
- **TripoSG.** La face est fidèle, car la texture est projetée depuis l'image. Le dos est fait de **grandes taches de couleur floues**, puisque la texture projetée n'a rien à projeter de dos. La silhouette se perd aussi par endroits : la queue du pangolin a disparu, et la tête de l'écureuil se fond dans le panache.
- Aucun des deux ne donne un dos cohérent. Le plus utilisable reste SPAR3D, pour sa forme. Il faudrait un moteur multivue, ou une deuxième image de dos générée puis projetée, pour avoir un dos juste.
