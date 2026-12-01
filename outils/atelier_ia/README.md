# Atelier IA

L'Atelier IA est un site local, en français (http://127.0.0.1:7860), qui génère sur la carte graphique du PC, sans connexion :

- images ;
- textures de sol ;
- modèles 3D, avec squelette et animations ;
- musiques et bruitages ;
- sujets complets « Tout-en-un ».

Une seule file de travaux sert tout le monde : la page, l'API, la ligne de commande, les sessions Claude et les lots. La carte ne fait qu'un travail à la fois.

Le raccourci **Atelier IA** du Bureau démarre le serveur s'il ne tourne pas. Il ouvre ensuite une nouvelle fenêtre Firefox. Le serveur s'arrête seul au bout de 10 minutes quand rien ne se passe : pas de page ouverte, pas d'appel d'API, pas de travail.

**L'Atelier tourne sans fenêtre.** Une icône près de l'horloge (`atelier_icone.ps1`, lancée par `lancer_atelier.vbs`) le remplace :
- double-clic : ouvrir le site (et relancer l'Atelier s'il s'est mis en veille) ;
- clic droit : état (en cours, en attente, arrêté), « Journal et erreurs », redémarrer, arrêter, « Lancer à l'ouverture de Windows » ;
- une bulle prévient quand un travail échoue.

Ce que montrait l'ancienne fenêtre noire se lit dans le site, page **Journal** (`/journal`, lien en haut du tableau de bord) : l'état, les derniers travaux en échec avec leur journal, et le journal du serveur (`<projets>\atelier_serveur.log`). Pour dépanner avec une console visible, il reste `lancer_atelier.bat`.

## Organisation du code

| Dossier / fichier | Rôle |
|---|---|
| `atelier.py` | Point d'entrée : le serveur (sans argument), ou la ligne de commande (sous-commandes, voir « Pour Claude »). |
| `config.json` | Tous les chemins. Aucun chemin n'est écrit en dur dans le code. Le jeton Hugging Face n'y est jamais : seulement le chemin de son fichier. |
| `modeles.json` | Registre des modèles d'IA : nom, type, licence, venv, VRAM, temps moyen mesuré, recommandé, forces. Pour ajouter un modèle, on ajoute une entrée. |
| `noyau/` | `config` (configuration), `stockage` (écritures JSON sûres : jamais de fichier à moitié écrit), `projets` (projets, prompts, validation, historique), `registre` (modèles), `file` (LA file unique : jeton de la carte graphique, priorités, reprise, arrêt propre), `journal` (un journal par demande), `controle` (contrôle automatique de chaque résultat), `simulation` (faux moteurs pour les tests), `materiel` (VRAM, réglage automatique), `outils`. |
| `travaux/` | Une fonction par type de demande : `image` (image, sol), `modele3d` (3D, squelette, finition), `audio` (musique, bruitage), `tout_en_un`. |
| `web/` | `api` (API JSON `/api`), `galerie`, `pages` (Tout-en-un, comparaison, documents, visionneuse), `tableau` (tableau de bord), `interface` (onglets Gradio). |
| `statique/` | Pages HTML (`galerie`, `tableau`, `tout_en_un`, `comparaison`), `model-viewer.min.js` (Google, Apache 2.0) et icône. |
| `orientations.py`, `boites.py`, `vues_orientees.py` | Axe avant de chaque modèle (pour que les deux vues de la Galerie regardent pareil), boîtes de cadrage, rendus de contrôle. |
| `finition/` | Finition jeu (Blender, processeur seulement) et rapport de performance par modèle. La finition réduit les polygones, cuit les normales, fait les LOD, enlève l'éclairage cuit, harmonise les couleurs et met les textures à la bonne taille. |
| `parties/` | Découpe en parties dans Blender, sans IA : yeux, sabots, bois ou cornes séparés, chacun avec son matériau. Et les parties par IA (travail « parties », `travaux/parties_ia.py`) : PartCrafter, HoloPart, « Régénérer avec un prompt ». Voir « Parties par IA » plus bas. |
| `installation/` | `installer.ps1` : vérifie les prérequis, recrée les venvs, le code des outils et les extensions, retélécharge les poids et recrée les raccourcis. `exporter.ps1` : archive pour un autre PC. On y trouve aussi les requirements figés, `poids.json` (révisions figées) et nos correctifs. |
| `tests/` | Tests automatiques (pytest) en mode simulation : voir « Tests et mode simulation ». |
| `externes/` | Scripts d'appui que l'Atelier appelle à leur place d'origine. `installer.ps1` les y remet. |

### Projets

Un projet est choisi en haut de la page.

- **Pacte de Cendre** est le projet par défaut. Ses fichiers restent dans `nuit_3d\`.
- **Essais libres** est toujours présent. Il sert aux tests sans rapport avec le jeu, avec des styles neutres.
- Les autres projets sont créés avec « Nouveau projet ».

Chaque projet a ses propres résultats, prompts, galerie, validation et historique. La file reste commune, et chaque demande porte l'étiquette de son projet.

### Modèles

Chaque onglet propose le choix du modèle. Le modèle **recommandé** est présélectionné, avec ses forces, son temps et sa VRAM. **Comparer** lance la même demande sur plusieurs modèles, l'un après l'autre. La page `/comparaison/<id>` les montre côte à côte, avec un bouton « Garder celui-ci ».

## Installation sur un autre PC

1. Copier ce dossier dans `<local>\atelier`, et régler les chemins dans `config.json`.
2. Vérifier les prérequis : `powershell -ExecutionPolicy Bypass -File installation\installer.ps1 -Verifier`. Le script donne les liens officiels de Python, du pilote NVIDIA, de CUDA 12.8, des Build Tools et de Blender.
3. Lancer `installer.ps1` sans option. Comptez beaucoup de téléchargements : environ 60 Go de poids.

## Changer de PC (par exemple pour une meilleure carte graphique)

**Sur l'ancien PC**, lancer :

```
powershell -ExecutionPolicy Bypass -File installation\exporter.ps1 -AvecResultats
```

Deux archives arrivent sur le Bureau :
- `atelier_ia_<date>.zip` (quelques Mo) : code, réglages, projets, prompts, validation, catalogues, orientations, squelettes, et un manifeste qui note d'où viennent les chemins ;
- `atelier_ia_resultats_<date>.zip` (facultative) : images, modèles et sons.

Aucun poids de modèle n'est dans les archives (ils se retéléchargent), et jamais le jeton.

**Sur le nouveau PC :**
1. Décompresser le dossier `atelier` dans `<base>\local\atelier`.
2. Régler `base` (et au besoin les autres chemins) dans `config.json`.
3. Placer le fichier du jeton Hugging Face à l'endroit indiqué par `jeton_hf_fichier`.
4. Lancer :

```
powershell -ExecutionPolicy Bypass -File installation\installer.ps1 -Archive atelier_ia_<date>.zip -ArchiveResultats atelier_ia_resultats_<date>.zip
```

L'installateur :
- vérifie les prérequis et donne leurs liens officiels ;
- reprend les réglages et réécrit les chemins de l'ancien PC ;
- recrée les venvs et recompile les extensions ;
- retélécharge les poids à leurs révisions figées ;
- recrée les raccourcis.

**Carte plus puissante :** l'Atelier mesure la VRAM au démarrage (`noyau/materiel.py`).
- À partir de 20 Go, les modèles d'image tournent entièrement sur la carte, sans déchargement, donc plus vite.
- Les modèles du registre trop gros pour une carte sont signalés « trop gros pour cette carte ». Ils se débloquent tout seuls sur une carte plus grande ; TRELLIS.2, par exemple, demande 24 Go.
- Les temps moyens de `modeles.json` se remettent à jour tout seuls après quelques travaux.

## Pour Claude

Cette section est pour une future session Claude qui doit se servir de l'Atelier sans rien redécouvrir.

**Règles :**
- Toujours passer par l'API ou la CLI, qui alimentent la file unique. Ne jamais lancer un modèle à la main pendant que l'Atelier tourne : un seul travail sur la carte à la fois.
- Les demandes venues de Claude portent l'origine « Claude ». Elles sont visibles dans la file et sur le tableau de bord.
- Ne jamais écrire ni afficher le jeton Hugging Face.
- Ne rien mettre dans le jeu sans l'accord de jonathan. La Galerie et la validation servent à ça.
- **Seul jonathan valide.** Un script (donc Claude) peut noter « à refaire », « rejeté » ou « à juger » sous son nom (`atelier.py avis`), jamais « validé ». Si jonathan a écrit son oui dans la conversation, on le transmet avec `--statut valide --auteur jonathan --note "sa phrase"` : l'historique de l'élément garde « jonathan (transmis par un script) ».
- Codes de retour de la ligne de commande : 0 = tout va bien ; 1 = l'Atelier a refusé, ou un travail attendu a échoué ; 2 = commande mal écrite ; 3 = le serveur ne répond pas. Les résultats sont en JSON sur la sortie standard ; l'avancement et les erreurs vont sur la sortie d'erreur.
- Chaque résultat porte un `controle` (`ok`, `alertes`, `mesures`) : image vide ou unie, modèle sans maillage, son muet… Une alerte ne remplace pas le regard : on ouvre quand même le fichier avant de le montrer.
- Après une mise à jour du code de l'Atelier : `atelier.py redemarrer`. Les travaux commencés finissent d'abord (ou `--maintenant` : ils sont interrompus et reprendront à l'étape en cours). La file n'est jamais perdue.

### Règle des prompts (obligatoire)

Toute génération passe par `atelier.py` ou l'API, avec **sujet + catégorie + critères**. L'Atelier assemble lui-même le prompt complet avec les **blocs** du projet : style, pose, fond et lumière, détails par partie, négatif. Ce sont les mêmes que sur le site, et on les modifie dans l'onglet Prompts.

- Un prompt brut (`--prompt-brut`) est **refusé**.
- Il ne passe qu'avec `--brut` : l'option est notée dans la demande et dans l'historique, et doit rester exceptionnelle.
- `--apercu` montre le prompt final (et le négatif) sans rien lancer.

Catégories :
- `creature`, `humain`, `volant` ;
- `eveil`, `legendaire` ;
- `decor`, `objet` ;
- `portrait`, `concept`, `icone`.

Critères :
- `--nature`, `--mouvement`, `--taille` ;
- `--element` (feu, eau, terre, vent, foudre, flore, faune) ;
- `--alignement` (ordre, chaos) ;
- `--details` : détails des parties, en anglais, par exemple « small glossy black eyes clearly separated from the white fur ».

Pour un mot difficile (le féminin surtout), mettre l'anglais entre parenthèses dans la description. L'Atelier ajoute « female character » tout seul pour un humain au féminin.

Exemples :

```
python atelier.py demande modele3d --categorie creature --description "une hermine blanche (a white stoat)" --taille petit --details "small round glossy black eyes clearly separated from the white fur, pink nose, black tail tip" --apercu
python atelier.py demande modele3d --categorie humain --nature humain --description "une forgeronne naine au tablier de cuir" --details "braided copper hair, clear green eyes, small steel hammer" --attendre
python atelier.py demande image --categorie icone --description "une potion de soin rouge dans une fiole ronde" --element feu
```

### Ligne de commande

`atelier.py` n'utilise que la bibliothèque standard, donc n'importe quel Python convient. Il démarre le serveur en arrière-plan s'il ne répond pas. Toutes les sorties sont en JSON, et `--lisible` les indente.

```
python atelier.py sante
python atelier.py demarrer
python atelier.py projets
python atelier.py modeles --type modele3d
python atelier.py demande image --description "un blaireau roux, style anime" --projet essais_libres --attendre
python atelier.py demande modele3d --description "un hérisson brun" --modele spar3d --param squelette=raccoon --attendre
python atelier.py demande modele3d --description "un hérisson brun" --comparer spar3d,triposg
python atelier.py demande bruitage --description "a wooden chest lid creaking open" --duree 2 --attendre
python atelier.py demande musique --description "forêt souterraine paisible, flûte et harpe" --duree 60
python atelier.py plan --nature animal --mouvement quadrupede --taille petit --element feu --description "un renard de braise"
python atelier.py demande tout-en-un --nature animal --mouvement quadrupede --taille petit --element feu --etage 4 --description "un renard de braise aux yeux d'ambre" --attendre
python atelier.py demande tout-en-un --reprendre tout_2026-12-01_10-58-34 --etapes icone
python atelier.py lot demandes.json --attendre
python atelier.py lot C:\MyGame\essais_ia\nuit_3d\file_nuit.json
python atelier.py lot-etat <lot> --attendre
python atelier.py lot-annuler <lot>
python atelier.py file
python atelier.py etat <id> --attendre
python atelier.py journal <id> --suivre
python atelier.py annuler <id>
python atelier.py relancer <id> --attendre   # demande en échec ou annulée : reprend à l'étape en panne, le reste est gardé
python atelier.py galerie --type créature --statut a_refaire
python atelier.py validation --statut valide
python atelier.py avis 3d:tout_2026-12-01_10-58-34 --statut a_refaire --note "la queue traverse la patte arrière"
python atelier.py arreter
python atelier.py redemarrer
python atelier.py prompts --projet essais_libres
python atelier.py prompts --projet essais_libres --mettre nouveaux_prompts.json
```

Notes sur ces commandes :
- `demarrer` lance l'Atelier en arrière-plan, sans fenêtre, s'il ne tourne pas (les autres commandes le font aussi). S'il ne démarre pas, la raison est dans `<projets>\atelier_demarrage.log`.
- `--attendre` affiche l'avancement sur la sortie d'erreur, puis le JSON final, avec les chemins des résultats.
- `demande tout-en-un --reprendre … --etapes icone` refait seulement une étape. Les étapes qui en dépendent sont refaites aussi.
- `lot` est « tout ou rien » : si une seule demande du fichier est refusée, aucune n'est lancée, et le message donne son numéro. Il rend `{lot, ids}` ; `lot-etat <lot>` donne le bilan (finies, en échec, restantes).
- `journal <id>` montre tout ce que la demande a fait (programmes lancés, sorties, erreurs). C'est la première chose à lire après un échec.
- `annuler <id>` marche aussi sur une demande en cours : son programme est arrêté.
- `arreter` et `redemarrer` laissent finir les travaux commencés ; avec `--maintenant`, ils sont interrompus et reprendront. Un fichier `STOP` posé dans le dossier des projets fait la même chose sans ligne de commande.
- `lot …\file_nuit.json` convertit les sujets restants de l'ancienne file de nuit en demandes de la file unique, avec l'origine « nuit ».

### API (même serveur, JSON)

| Méthode et chemin | Effet |
|---|---|
| `GET /api/sante` | L'Atelier répond ; demandes en attente et en cours, qui tient la carte graphique, arrêt demandé ou non, mode simulation. N'empêche pas la mise en veille. |
| `GET /api/materiel` | Carte graphique, mémoire, réglage automatique. |
| `GET /api/journal?lignes=300` | Journal du serveur (dernières lignes) et derniers travaux en échec. Page : `/journal`. |
| `GET /api/projets` · `POST /api/projets {nom, description}` | Liste des projets · nouveau projet. |
| `GET /api/modeles?type=image` | Registre des modèles, le recommandé en premier, avec `etiquette`. |
| `POST /api/demandes` | Une demande (format ci-dessous). Rend `{id}`, ou `{comparaison, ids, page}` si `comparer` est donné. |
| `POST /api/tout_en_un/plan {criteres}` | Plan Tout-en-un proposé. Rien n'est lancé. |
| `GET /api/file?projet=` | File : en cours, en attente (avec `fin_estimee_s`), terminées. |
| `GET /api/demandes/<id>` | État, `etape`, `progression`, `resultat` (chemins), `cle_galerie`. |
| `POST /api/demandes/<id>/relancer` | Remet dans la file une demande en échec ou annulée ; ses étapes déjà faites sont gardées. |
| `DELETE /api/demandes/<id>` | Annule une demande en attente ou en cours (son programme est arrêté). |
| `GET /api/demandes/<id>/journal?depuis=` | Journal de la demande (texte), à partir d'une position ; rend `suite` pour lire la suite. |
| `POST /api/lots {demandes: […], projet}` · `GET /api/lots/<lot>` · `DELETE /api/lots/<lot>` | Lot « tout ou rien » · son bilan · annuler ce qu'il en reste. |
| `GET /api/suivi?depuis=<version>&attente=<s>&projet=` | Suivi en direct : la réponse arrive dès que la file change (ou au bout de `attente` secondes). Plus besoin d'interroger en boucle. |
| `POST /api/arret {mode: "apres" ou "maintenant", redemarrer}` | Arrêt propre, ou redémarrage. |
| `GET /api/comparaisons/<groupe>` · `POST …/garder {id}` | Résultats côte à côte · garder un résultat : il est validé, les autres sont rejetés. |
| `GET /api/galerie?projet&type&statut&texte&etage&outil&trop_lourd` | Éléments de la Galerie, avec statut, note et rapport de performance. |
| `GET /api/validation?projet&statut` · `POST /api/validation {projet, cle, statut, note, auteur}` | Avis et notes, avec l'historique de chaque élément (qui, quand, quoi) · poser un avis (« validé » : réservé à jonathan, voir les règles). |
| `GET /api/prompts?projet=` · `PUT /api/prompts?projet=` | Styles de prompt du projet. |

Format d'une demande :

```json
{"type": "modele3d", "projet": "pacte_de_cendre", "modele": "spar3d", "origine": "Claude",
 "titre": "hérisson", "params": {"description": "un hérisson brun", "squelette": "raccoon",
 "hauteur": 0.4, "finition": true}}
```

Les types de demande et leurs paramètres :

- **image** : `description`, `format` (carre, paysage, portrait, icone), `nombre`, `eviter`, `prompt_brut`, `graine`.
- **sol** : `description`, `palette`, `froid`.
- **modele3d** : `description` ou `image` (chemin) ; `squelette` (fox, wolf, stag, deer, raccoon, bull ou vide) ; `modele_squelette` ; `modele_image` ; `categorie` (creature, decor, objet, boss, legendaire) ; `hauteur` ; `finition` (vrai par défaut) ; `etage`.
- **squelette** : `glb`, `squelette`.
- **musique** : `description`, `ambiance`, `duree`, `bouclable`.
- **bruitage** : `description` (en anglais, c'est mieux), `duree`.
- **tout_en_un** : `criteres` = `{nature, mouvement, taille, element, etage, description}`. Valeurs possibles :
  - `nature` : humain, animal, elementaire, plante, objet ;
  - `mouvement` : bipede, quadrupede, volant, nageur, rampant, immobile ;
  - `taille` : petit, moyen, grand, gigantesque.

  On peut ajouter `plan_modifie` (par exemple `{"squelette": ""}`). Ou bien `reprendre` et `etapes` pour refaire une partie.

Statuts de validation : `validé`, `rejeté`, `à refaire`, `à juger`. La CLI accepte aussi `valide`, `rejete` et `a_refaire`.

Clés de Galerie :
- `3d:<id>` (modèles, Tout-en-un) ;
- `image:<fichier>` ;
- `sol:…` ;
- `audio:<fichier>` ;
- `comparatif:<sujet>_<chaine>` ;
- `concept:…` et `portrait:…`.

### Tests et mode simulation

Le mode simulation remplace les modèles d'IA et Blender par de faux moteurs qui écrivent de vraies images, de vrais `.glb` et de vrais `.wav` en quelques millisecondes. Tout le reste est le vrai code : file, projets, prompts, API, pages, ligne de commande. Il sert aux tests et à essayer une modification sans carte graphique. Un bandeau rouge « MODE SIMULATION » s'affiche sur chaque page, pour ne jamais confondre un faux résultat avec un vrai.

```
pip install -r outils/atelier_ia/tests/requirements.txt
python -m pytest outils/atelier_ia/tests -q
```

- Les tests lancent un vrai serveur (`atelier.py serveur --sans-interface`) dans un dossier temporaire : rien n'est écrit dans le dépôt ni dans `C:\MyGame`.
- Ils couvrent chaque onglet (image, sol, 3D, squelette, musique, bruitage, Tout-en-un, comparaison, Galerie, tableau de bord), la file (une seule génération à la fois sur la carte, priorités, annulation, lots), l'arrêt et la reprise après coupure, la ligne de commande et la sécurité.
- La vérification GitHub « Tests Atelier » les lance sur chaque PR qui touche `outils/atelier_ia/`.
- Pour passer en simulation à la main : variable d'environnement `ATELIER_SIMULATION=1`, ou `"simulation": true` dans un `config.json` d'essai (jamais dans celui du PC). `ATELIER_SIMULATION_DELAI` règle le faux temps de calcul.
- Un résultat testé en simulation est « testé », pas « validé » : l'essai avec les vrais modèles se fait sur le PC.

### Parties par IA (PartCrafter, HoloPart)

Deux outils sous licence MIT, chacun dans son venv (`venv_partcrafter`, `venv_holopart`). Poids à révision figée dans `local\poids_parties\`, code d'origine dans `local\partcrafter` et `local\holopart`, sans modification. Les petites incompatibilités Windows sont contournées par nos scripts : `parties/cales/` remplace `torch_cluster` et `diso`, l'extraction se fait sans « flash ». Pas de RMBG : le détourage se fait avec rembg u2net, sur le processeur, plus les pixels colorés qui touchent le sujet.

Type de demande `parties`, avec `params.moteur` :
- `partcrafter` : `image`, `nombre_parties` (2 à 16). Rend `parties.glb`, une couleur par partie, géométrie seule. Compter 2 à 3 minutes et 6 à 7 Go de VRAM ;
- `holopart` : `glb` (un modèle par parties, par exemple la découpe Blender), `seulement` (noms de parties). Complète chaque partie, y compris ce qui était caché par le corps ;
- `regenerer` : `ident` (sujet Tout-en-un), `partie`, `prompt`, `couleur`. Nouvelle image (prompt du sujet + prompt de la partie), puis PartCrafter, puis recalage sur l'ancien modèle (`aligner_partie.py`), puis remplacement dans Blender avec la couleur choisie et les poids du squelette recopiés (`remplacer_partie.py`). L'ancienne découpe reste dans les versions. C'est le bouton « Régénérer avec un prompt » de « Travailler le sujet ».

```
python atelier.py demande parties --modele partcrafter --param moteur=partcrafter --param image=<chemin> --param nombre_parties=6 --attendre
python atelier.py demande parties --modele holopart --param moteur=holopart --param glb=<modele_parties.glb> --attendre
```

`parties/vues_parties.py` fait une planche de contrôle (une couleur par partie, 4 angles, Workbench).

Le travail « parties » suit les mêmes règles que les autres : il passe par la file, ne tient la carte que pendant PartCrafter ou HoloPart (le recalage et Blender tournent sur le processeur), reprend à l'étape en cours après un arrêt, et deux demandes sur le même sujet ne tournent jamais ensemble. Une demande mal écrite (moteur inconnu, image absente, `nombre_parties` hors de 2 à 16, sujet sans brique « Parties ») est refusée tout de suite. Après « Régénérer avec un prompt », l'ancienne découpe est archivée avec son fichier dans les versions du sujet, et la finition bâtie dessus est marquée « périmée ».

### Où sont les fichiers

- Résultats d'un projet : le champ `resultats` de `GET /api/projets`.
- Pour Pacte de Cendre :
  - résultats : `nuit_3d\atelier\` ;
  - modèles de la Galerie : `nuit_3d\modeles\` (et `catalogue.json`) ;
  - sons : `nuit_3d\audio\` ;
  - validation : `nuit_3d\validation.json`.
- File et historique : `<projets>\file.json` et `<projets>\<id>\historique.json`.
- Axe avant des modèles : `nuit_3d\orientations.json`. Les corrections faites à la main dans la Galerie vont dans `orientations_manuelles.json`.
