# Créer un mod

Le jeu est pensé pour être modifié par la communauté. Les données (éléments, compétences, combattants, groupes d'ennemis) sont dans des fichiers JSON lisibles, et un mod n'a qu'à fournir les morceaux qu'il veut changer.

## Où mettre un mod

Le jeu cherche les mods dans deux dossiers :

- `mods/` à côté de l'exécutable du jeu ;
- le dossier utilisateur du jeu, sous-dossier `mods/` (sous Windows : `%APPDATA%\Godot\app_userdata\<nom du jeu>\mods`).

Chaque mod est un dossier :

```
mods/
  mon_mod/
    mod.json
    donnees/
      competences.json
      combattants.json
      ...
```

## mod.json

```json
{
	"nom": "Mon mod",
	"version": "1.0",
	"auteur": "Pseudo",
	"description": "Ce que fait le mod.",
	"priorite": 0,
	"actif": true
}
```

- `priorite` : les mods sont appliqués du plus petit au plus grand. Celui qui passe en dernier gagne en cas de conflit. À priorité égale, l'ordre est alphabétique (nom du dossier).
- `actif` : mettre `false` pour désactiver le mod sans le supprimer.

## Comment les données sont fusionnées

Le jeu lit d'abord `res://donnees/*.json`, puis les fichiers du même nom dans chaque mod.

- Une entrée qui n'existe pas est **ajoutée** (nouvelle compétence, nouvel ennemi…).
- Une entrée qui existe est **complétée** : seuls les champs que tu donnes sont remplacés. Exemple pour rendre Taille ardente plus forte :
  ```json
  {"competences": {"taille_ardente": {"puissance": 1.6}}}
  ```
- Une liste (ex. `competences` d'un héros, `ennemis` d'un groupe) est **remplacée en entier**.
- Pour retirer des entrées : `"_supprimer": ["id1", "id2"]` dans la section concernée.
- Les clés qui commencent par `_` (comme `_info`) sont des commentaires.

## Les fichiers

| Fichier | Contenu |
|---|---|
| `elements.json` | Éléments (nom, couleur), points par relation, tableau des relations attaque → cible (`domine`, `legere`, `neprendpas`, `nourrit`). |
| `competences.json` | Compétences. Voir les champs plus bas. |
| `combattants.json` | Héros et ennemis : stats de base, éléments, rangée (`avant`/`arriere`), compétences. |
| `groupes.json` | `equipe_depart` (l'équipe du joueur) et les groupes d'ennemis posés sur la carte. |
| `etages.json` | Les étages de la tour. Chaque étage est une seule carte faite de tronçons (les zones) posés côte à côte : `scene`, `origine` [x, y, z] en mètres (le nord est vers −Z), `taille` du terrain carré, `nom`, `ordre`. Les tronçons proches du héros sont chargés en arrière-plan, les lointains retirés. Un passage d'une zone vers une zone voisine du même étage devient une ouverture dans le bord. Un mod peut ajouter un tronçon ou en déplacer un. |

### Champs d'une compétence

- `nom`, `desc` : texte affiché.
- `type` : `degats`, `soin` ou `effet`.
- `nature` (dégâts) : `physique` (ATQ contre DÉF) ou `magique` (MAG contre RÉS).
- `element` : un identifiant de `elements.json`, ou `neutre`.
- `puissance` : multiplicateur de la formule.
- `cible` : `ennemi`, `allie` ou `soi`.
- `zone` : `true` pour toucher tout le camp visé (ex. Spores de cendre).
- `portee` : `melee` (ne touche que la rangée avant tant qu'elle tient debout) ou `distance`.
- `effets` (type `effet`) : liste de `{"id", "stat", "valeur", "tours"}`.
  - `stat` : `attaque`, `defense`, `magie`, `resistance`, `vitesse`, `precision`, `esquive`, `critique`, `degats_crit` ou `provoque`.
  - `valeur` : `0.30` = +30 % pour les stats normales ; en points pour `precision`, `esquive`, `critique`, `degats_crit`.
  - `tours` : nombre d'actions du porteur pendant lesquelles l'effet reste actif.
  - `"jusqu_au_tour": true` : l'effet s'arrête au début du prochain tour du porteur (comme Défendre).
  - Relancer un effet du même `id` rafraîchit sa durée au lieu de le cumuler.

### Gardiens (boss)

Un combattant peut avoir un bloc `gardien` (voir `mere_racine` dans `combattants.json`) :

- `phases` : liste de phases. Chaque phase a un `nom`, un `seuil` (part des PV où elle commence : `0.6` = sous 60 %), une `repousse` (part des PV max regagnée au début de son tour), éventuellement `repousse_renforts` (remplace la repousse tant qu'un renfort vit), ses `competences`, des `renforts` (identifiants de combattants qui sortent du sol en rangée avant) et un `texte` écrit dans le journal.
- `solo` : `repousse_facteur` (la repousse est multipliée par ce nombre pour un héros seul) et `renforts_max`.
- `hauteur_nom`, `echelle_arene` : réglages d'affichage.

Le champ `silhouette` d'un combattant (`arbre_gardien`, `racine`) dessine une forme simple quand il n'a pas d'apparence VRoid.

### Formules (pour équilibrer)

- Dégâts = Puissance × ATQ (ou MAG) × 2 × 30 / (30 + DÉF (ou RÉS)) × multiplicateur d'élément, ±5 %.
- Élément : on additionne les points de chaque élément de la cible. ≥ 2 → ×2 ; ≥ 1 → ×1,5 ; ≥ 0,5 → ×1,2 ; normal ×1 ; jusqu'à −1 → ×0,8 puis ×0,5 ; −2 ou moins → la cible est nourrie (soignée de la moitié des dégâts bruts).
- Toucher = Précision de l'attaquant − Esquive de la cible (entre 5 et 100 %).
- Critique : chance = Critique, dégâts × (1 + Dégâts crit. / 100).
- Soin = Puissance × MAG × 1,5 + 10.

## Exemple

Le dossier `exemples_mods/exemple_equilibrage` du dépôt est un mod complet : il renforce Taille ardente, ajoute la compétence Racines à Sena et remplace le loup de la patrouille par un Sanglier ronce. Copie-le dans un dossier `mods/` pour l'essayer.

## Conflits entre mods

Quand deux mods changent la même valeur (par exemple la puissance de la même compétence), le jeu le note. Le menu **Mods** affiche la liste des conflits, et le journal du jeu aussi. C'est le mod appliqué en dernier qui gagne (priorité la plus haute, puis ordre alphabétique). Pour trancher, change la `priorite` d'un des deux mods.

## Traductions

Les textes des écrans sont écrits en français, et c'est la langue source. Une traduction est un fichier `traductions/<langue>.json` (`en.json`, `es.json`…), dans le jeu ou dans un mod :

```json
{"Nouvelle partie": "New game", "Pause": "Pause"}
```

La clé est le texte français exact, la valeur sa traduction. Une valeur vide ou absente laisse le français. Dès qu'un fichier de langue contient au moins une ligne, la langue apparaît dans Options › Langue. Le jeu a déjà `traductions/en.json`, commencé : un mod peut le compléter.

## Modèles 3D

Un mod peut apporter ses propres modèles `.glb` ou `.gltf`. Mets-les dans le dossier du mod et écris leur chemin avec `mod://` dans `modeles.json` :

```json
{"modeles": {"renard": {"fichiers": ["mod://modeles/mon_renard.glb"], "hauteur": 0.7}}}
```

`mod://` désigne le dossier du mod. Le modèle est lu au lancement du combat ou de la zone, puis gardé en mémoire. Les réglages habituels marchent (`hauteur`, `rotation_y`, `teinte`, `animations`…).

## Sons et musiques

Un son est trouvé par son nom (`sons.json` peut régler son volume). Il suffit de déposer un fichier `.ogg`, `.mp3` ou `.wav` portant le bon nom dans `assets/audio/musique/` ou `assets/audio/effets/` :

- musiques : `gardien_<id du gardien>`, `boss_final`, `pacte`, `lieu_<tronçon>` (ex. `lieu_poste`) ;
- effets : `el_<élément>` (sorts), `arme_<famille>` (coups), `cri_<animal>`, `fusion`, `pas`, `voix` (bips des dialogues) ;
- ambiances en boucle : `amb_<tronçon>` ou `amb_etage_<n>`.

Un fichier absent ne fait rien : on entend le son générique à la place.

## Apparence des formes

Chaque forme de niveau 35 a son apparence dans `formes.json` › `formes` › `<paire>` › `visuel` (et `pures` pour les formes Pures et la Voie neutre) : particules, arcs électriques, cristaux sur le dos, orbites, voile, anneau au sol, lumière. Le détail des champs est dans `_info_visuel` en haut du fichier.

## Prévu ensuite

Les dialogues et les zones passeront aussi par des fichiers de données, avec le même système de fusion.
