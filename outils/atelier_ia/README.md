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
| `noyau/` | `config` (configuration), `stockage` (écritures JSON sûres : jamais de fichier à moitié écrit), `projets` (projets, prompts, validation, historique), `registre` (modèles), `file` (LA file unique : jeton de la carte graphique, priorités, reprise, arrêt propre), `journal` (un journal par demande), `controle` (contrôle automatique de chaque résultat ; `bords` : bords d'une image de référence, sans IA), `vision` (contrôle par vision et descriptions traduites, par le module commun des crédits API ou par un modèle local : voir « Contrôle par vision »), `simulation` (faux moteurs pour les tests), `materiel` (VRAM, réglage automatique), `archives` (rangement des anciens modèles 3D, copie vérifiée d'abord), `outils`. |
| `travaux/` | Une fonction par type de demande : `image` (image, sol), `modele3d` (3D, squelette, finition), `audio` (musique, bruitage), `tout_en_un`, `boucle` (reprise automatique de l'image de référence et de la forme 3D : voir « Boucle contrôler, corriger, recontrôler »), `controle_vision` (le contrôle par le modèle local, créé par l'Atelier seulement). |
| `vision/` | `vision_locale.py` : le lanceur du modèle de vision local (Qwen3-VL au format GGUF, lancé par llama.cpp ; aucun venv). Il bâtit la commande de `llama-mtmd-cli` et lit le verdict à la fin de sa sortie. |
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
- Un projet qui ne sert plus s'archive : `atelier.py projet-archiver <id>` (ou le bouton « Archiver » des Réglages). Il quitte les listes, mais rien n'est supprimé, et `--remettre` le fait revenir. `atelier.py projets --archives` les montre tous.

- **Projet privé.** Un projet privé n'est nommé et montré que dans sa propre vue : jamais dans le bandeau « N nouveaux dans… », ni dans « Tous les projets », ni dans le journal ou la santé. Dans la file vue d'un autre projet, ses demandes gardent leur place sous le titre « Demande d'un projet privé », sans rien d'autre. « Essais libres » est privé d'office ; `atelier.py projet-prive <id> [--non]` (ou la case « Privé » des Réglages) le règle pour chaque projet. Pour lire la file d'un projet privé : `atelier.py file --projet <id>` (API : `?projet=<id>` ou `?vue=<id>`).
- **Essais d'image refusés.** Aucun essai d'image n'est jeté : sur la page Créer, « Les essais d'image » montre chaque essai avec sa note et le motif du refus par le contrôle. « Utiliser cette image » (ou `atelier.py etapes <sujet> --image N`, API `POST /api/tout_en_un/image`) fait de cet essai l'image du sujet, même refusé ; seul jonathan choisit, et la suite part de cette image. Quand une image est refaite, les anciens essais restent dans `versions\image_<n>\` du sujet. Pendant le travail, la file dit depuis combien de temps l'étape tourne, combien d'essais le contrôle a refusés, et « plus long que prévu » quand l'estimation est dépassée.
- **Taille d'un sujet commencé.** Sur la page Créer, le panneau de l'étape suivante montre « Taille du sujet » et le squelette prévu. Changer la taille (ou `atelier.py etapes <sujet> --taille petit`, API `POST /api/tout_en_un/taille`) règle la hauteur du modèle dans le jeu (petit 0,4 m, moyen 1 m, grand 1,9 m, gigantesque 3,5 m) et le squelette de cette taille, dans la même famille. Le fichier .glb garde sa taille brute : c'est le jeu qui le met à la hauteur du catalogue et le pose au sol.
- **Prompts en retard après une mise à jour.** Chaque projet travaille sur sa propre copie des prompts. Après une mise à jour de l'Atelier, `atelier.py prompts --retard --projet pacte_de_cendre` (API `GET /api/prompts/retard`) nomme les clés qui ne sont plus celles de l'exemple livré (`exemples/prompts_pacte_de_cendre.json`), et `/api/sante` en donne le nombre. Pour les remettre à jour : `atelier.py prompts --projet pacte_de_cendre --mettre exemples/prompts_pacte_de_cendre.json` (l'ancien fichier est sauvegardé, les clés propres au projet restent).
- **Moteur à chaque étape.** Le panneau de l'étape suivante propose « Moteur de l'étape » pour l'image, la 3D, le squelette, les sons et l'icône : tous les moteurs du genre, ceux qui ne sont pas utilisables grisés avec la raison. En commande : `atelier.py demande tout-en-un --reprendre <sujet> --etapes 3d --modele-3d hybride` (aussi `--modele-image`, `--modele-squelette`, `--modele-son`, `--modele-icone`). Z-Image sert à toutes les images depuis le 04/12 ; il n'est recommandé que pour les icônes.

Chaque projet a ses propres résultats, prompts, galerie, validation et historique. La file reste commune, et chaque demande porte l'étiquette de son projet.

### Modèles

Chaque onglet propose le choix du modèle. Le modèle **recommandé** est présélectionné, avec ses forces, son temps et sa VRAM. **Comparer** lance la même demande sur plusieurs modèles, l'un après l'autre. La page `/comparaison/<id>` les montre côte à côte, avec un bouton « Garder celui-ci ».

### Carte graphique plus puissante

L'Atelier lit la mémoire de la carte au démarrage et règle son profil tout seul (`GET /api/materiel` : `profil`, `profils`). Des moteurs sont **inscrits à l'avance** dans `modeles.json` (`prepare: true`, `vram_min_go`) pour une carte plus grande : Direct3D-S2 (24 Go, forme en 1024), TRELLIS.2 (24 Go, permis le 03/12 à condition d'un détourage libre : l'Atelier détoure l'image lui-même, jamais RMBG-2.0), SkinTokens (16 Go, squelette et poids de peau), Step1X-3D (32 Go).

- Sur une carte trop petite, ils sont grisés dans le Studio et refusés avec la raison (`etat: "carte trop petite"`).
- Sur une carte assez grande, ils passent à `préparé` : rien n'est installé ni téléchargé tant que jonathan n'a pas dit oui. `installer.ps1` ne les connaît pas.
- `avec_une_carte_de` (dans `GET /api/materiel`) dit ce qu'une carte de 16, 24 ou 32 Go permettrait.
- `interdits` (dans `modeles.json`) : les modèles écartés, avec la raison (Hunyuan 3D, MusicGen, l'ancien TRELLIS). Le registre les refuse même installés.
- Avant d'installer un moteur préparé : relire sa licence sur la page `source`, puis écrire son moteur dans `travaux/`.

### Trouvailles (solutions utiles à la génération)

Chaque trouvaille a son interrupteur et ses paramètres (`GET` / `PUT /api/trouvailles`, `atelier.py trouvailles`). Ce qui améliore clairement le résultat est allumé d'office ; ce qui n'a pas été vérifié sur de vrais résultats part éteint. Les réglages de ce PC sont dans `<projets>\trouvailles.json`.

| Trouvaille | Au départ | Ce qu'elle fait |
|---|---|---|
| `refuser_planche` | allumée | refuse, avant d'occuper la carte, une demande qui décrit une planche à plusieurs vues |
| `refuser_arme_cape` | allumée | refuse un humain décrit avec une arme, une cape ou un bouclier (`--forcer-prompt` passe outre) |
| `maillage_seul` | allumée | `atelier.py glb modele.glb --maillage-seul [--hauteur 1.7]` : retire squelette, animations et poids, pour refaire le squelette ailleurs à la bonne taille |
| `retirer_socle` | éteinte | retire un socle plat sous les pieds ; seuils réglables (`hauteur_max`, `largeur_min`, `part_max`) ; `--sans-socle` le fait à la demande |

```
python atelier.py trouvailles
python atelier.py trouvailles --regler retirer_socle.actif=oui,retirer_socle.part_max=0.3
python atelier.py trouvailles --remettre retirer_socle
python atelier.py glb C:\…\modele.glb                      (mesures seules)
```

L'outil `.glb` n'utilise ni Blender ni la carte graphique, et n'écrit jamais sur le fichier d'origine.

## Installation sur un autre PC

**Le plus simple : l'installeur complet.** Double-clic sur `AtelierIA_Installeur.exe` (fabriqué par `installation\fabriquer_installeur.ps1`, rangé à la racine du OneDrive), ou sur `installation\INSTALLER.cmd` si le dossier de l'Atelier est déjà là. Il choisit le dossier (`C:\AtelierIA` pour l'exe), regarde la carte et le disque, propose d'installer ce qui manque (Python 3.12, Git, Blender, outils de compilation, CUDA) par winget, demande l'accord une seule fois, demande le jeton Hugging Face sans l'afficher, puis lance `installer.ps1` étape par étape, démarre l'Atelier et ouvre le Studio. Une étape ratée n'arrête pas les autres ; relancer reprend ce qui manque. `-Essai` dit tout ce qu'il ferait sans rien toucher. Les moteurs préparés pour une carte plus grande ne sont jamais installés par lui.

L'exe n'est pas signé : au premier lancement, Windows peut demander « Informations complémentaires » puis « Exécuter quand même ». L'archive `AtelierIA_Installeur.zip`, faite en même temps, sert de secours.

**Ce qui est déjà là est réutilisé.** Avant de demander l'accord, l'installeur compte les environnements Python et les modèles d'IA déjà en place : il les garde tels quels et n'annonce que ce qui manque. Un modèle d'IA déjà téléchargé n'est jamais retéléchargé ni copié une deuxième fois. `-Reparer` refait tout, pour un environnement abîmé.

À la main, étape par étape :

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
- Sans catégorie ni nature, une image ou un modèle 3D « seul » prend la catégorie que dit sa description (`deviner_categorie` : « une auberge de pierre » est un décor, « un village sous terre » un concept). Sans aucun mot connu : « concept » pour une image, « creature » pour un modèle 3D. L'aperçu rend la catégorie trouvée.
- Le prompt assemblé tient en 140 mots avec une description courte, pour toute nature, tout déplacement et toute catégorie (`test_noyau`).

**Fiche du sujet** (surtout pour un humain) : au lieu d'une longue description, on remplit une section par option, et l'Atelier les écrit à leur place dans le prompt (« face: … », « hair: … », « outfit: … »).

```
python atelier.py demande image --categorie humain --nature humain --element feu --description "Kael, jeune femme, épéiste de feu" ^
  --age 24 --carrure "athletic and agile build" --visage "expressive bright blue eyes, determined expression" ^
  --cheveux "long dark chocolate-brown twin tails tied high with small red ribbons" ^
  --tenue "fitted black leather light armor, dark steel chest plate, knee-high armored black boots" --apercu
```

- Sections : `--age`, `--carrure`, `--visage`, `--cheveux`, `--tenue`, `--matieres`, `--couleurs`, `--signes` (dans l'API : les mêmes clés dans `criteres`). En anglais de préférence.
- Un humain est adulte par défaut (bloc `adulte`) ; `--age` le remplace par l'âge exact. Un âge d'enfant retire le bloc.
- Un humain se génère seul, mains vides, sans arme, sans cape et sans socle. C'est dit en positif dans le prompt (les moteurs rapides ignorent le négatif) et répété dans le négatif pour Qwen normal. Son élément est porté sur la tenue (`elements_humain`), jamais en marques sur le corps.
- `--apercu` rend aussi `avis` : fiche incomplète, arme ou cape dans la description, planche à plusieurs vues, âge d'enfant, prompt trop long (réglage `prompt_mots_max`, 300 par défaut). Rien n'est bloqué.

Catégories :
- `creature` (quadrupède), `humain`, `volant`, `nageur`, `rampant` : la pose suit le mouvement. Un Tout-en-un la choisit seul d'après `--mouvement` ; une plante qui bouge prend la pose de son mouvement, pas celle d'un décor ;
- `elementaire`, `plante` : ce qui n'est pas un animal (être de pierre, de métal, d'énergie, de bois). Un Tout-en-un les choisit seul d'après `--nature elementaire` ou `--nature plante` ; `{pose}` dans leur modèle devient la pose du mouvement (debout pour un bipède). Leurs blocs ne parlent ni de museau, ni de fourrure, ni de griffes, et leurs effets d'élément (`elements_matiere`) ni de poils ni de plumes. Un animal bipède garde `creature`, avec la pose debout ;
- `eveil`, `legendaire` : `eveil` garde la pose du mouvement du sujet (`{base}` dans son modèle) ;
- `decor`, `objet` ;
- `portrait`, `concept`, `icone`.

Ce que les blocs du projet respectent (leçons de la première passe de régénération du 01/12, 9 images bonnes sur 19) :
- **Tout est dit en positif.** Le négatif n'est envoyé qu'à Qwen normal. Qwen rapide (le modèle par défaut), Z-Image et FLUX l'ignorent. Une contrainte s'écrit donc dans un bloc, en positif : « pure white all around and beneath the subject », pas « no ground ».
- **La description aussi se dit en positif.** « sans fourrure » fait dessiner de la fourrure, « sans aucune tache bleue » des taches bleues (série du PC du 02/12). L'Atelier retire donc chaque négation de la description avant d'assembler le prompt (`sans`, `pas de`, `aucun`, `ni`, `no`, `without` : le morceau de phrase est coupé à la négation) et ajoute ce qu'elle nommait au prompt négatif, pour les modèles qui en ont un. `--apercu` montre le résultat. Ce que la négation voulait obtenir, il faut l'écrire : « tête de pierre taillée », pas « sans visage d'animal ». Réglage `prompt_negations: "garder"` dans `config.json` pour laisser la description telle quelle.
- **Un bloc ne nomme pas une partie que tous les sujets n'ont pas.** « legs, paws and tail » donnait des pattes à l'anguille et une queue à la rainette. Les nageurs et les rampants ont leur pose, sans pattes imposées : c'est la description qui dit ce que le corps a.
- **Les effets d'élément restent sur le corps** (marques, yeux, touffes). Des braises, des gouttes ou des feuilles autour du sujet deviennent un sol ou un fond, et la 3D les prend pour de la matière.
- **Pas de « frame »** dans un bloc : le modèle dessine un cadre. Le cadrage se dit par la marge blanche autour du sujet (bloc `cadrage`).
- Un projet dont les prompts n'ont pas une catégorie (anciens fichiers sans `nageur`) prend le modèle `creature`.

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

### L'interface : un menu, six pages

Toutes les pages portent le même menu à gauche et le même habillage (`statique/menu.html`, `commun.css`, `commun.js`, posés par `web/pages.py::_page`). L'adresse `/` mène à l'accueil.

| Page | Adresse | Ce qu'on y fait |
|---|---|---|
| Accueil | `/accueil` | Choisir ce qu'on crée (neuf grandes cases), reprendre un sujet pas fini, voir les dernières créations et l'état de la carte. |
| Créer | `/studio` | Le pas à pas. `?quoi=creature` ouvre une création neuve de ce type, `?voir=<clé>` montre une création faite. |
| Galerie | `/galerie` | Tout ce qui a été produit, plus les modèles 3D du jeu (lecture seule : ni contrôle, ni Tout-en-un, ni relance). Leur fiche donne origine, triangles, textures, squelette et animations (`atelier.py modele-jeu <clé>`) ; l'avis qu'on leur donne est noté dans l'Atelier seulement. |
| File d'attente | `/file` | Ce qui tourne, ce qui attend, ce qui est fini ; pause, vider, annuler, relancer, journal, fermer l'Atelier. |
| Réglages | `/reglages` | Aides automatiques (trouvailles), carte et moteurs, dossiers du jeu, projets (archiver, remettre) ; le contrôle et les crédits sont repliés. |
| Aide | `/aide` | Le mode d'emploi en cinq gestes, les questions courantes, l'installeur. |

« Outils avancés » (replié dans le menu) : Sujets, Tableau de bord, Journal, et l'ancienne interface à onglets, qui reste entière à l'adresse `/ancien`.

### Créer (Studio) et catalogue des actions

La page **Créer** (`/studio`) : réglages à gauche (type, description, fiche, moteur, polygones visés, taille de texture, étapes), aperçu au centre (étapes, modèle 3D, mesures, avis), file et historique à droite.

**Étape par étape** (façon de faire de départ). On choisit ce qu'on veut créer (personnage, créature, objet ou décor, icône, texture, musique, bruitage, image seule, modèle 3D seul) : l'Atelier en déduit les étapes. Pour un sujet complet, le bouton ne lance que l'image ; sous chaque résultat, un bouton propose l'étape suivante. La phrase « À faire maintenant », en haut de l'aperçu, dit toujours le prochain geste. « Tout d'un coup » enchaîne les étapes sans arrêt. En ligne de commande, le même parcours :

```
python atelier.py demande tout-en-un --nature animal --description "un renard" --etapes prompt,image --attendre
python atelier.py etapes SUJET              (où en est le sujet, et l'étape suivante)
python atelier.py etapes SUJET --suivante   (lance l'étape suivante, une seule)
```

Le Studio ne parle qu'à l'API. Tout ce qu'un bouton fait, une commande le fait aussi :

- `python atelier.py actions` (ou `GET /api/actions`) : chaque action, avec sa route, sa commande et un exemple ;
- `python atelier.py options` (ou `GET /api/options`) : les listes de choix (catégories, natures, formats, squelettes, étapes, fiche, bornes) ;
- `python atelier.py appel POST /api/pause --json "{\"pause\": true}"` : n'importe quelle route, telle quelle ;
- le bouton « Commande équivalente » du Studio écrit la commande et l'appel d'API de ce qui est à l'écran.

Les tests (`tests/test_studio.py`) échouent si une route d'API n'a pas sa ligne dans `web/actions.py`, si sa commande n'existe pas, ou si le Studio appelle une adresse hors de ce catalogue.

Polygones et texture : `--triangles 40000` et `--texture 2048` (ou `triangles` et `texture` dans la demande) remplacent, pour la finition, le budget et la taille de texture de la catégorie. Bornes : 500 à 200 000 triangles ; 512, 1024, 2048 ou 4096 pixels.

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
python atelier.py demande tout-en-un --reprendre tout_2026-12-01_10-58-34 --etapes 3d --dos-seul --dos toujours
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
python atelier.py reglages
python atelier.py reglages --controle local
python atelier.py controles --defauts
python atelier.py controle 3d:tout_2026-12-01_10-58-34
```

Notes sur ces commandes :
- `demarrer` lance l'Atelier en arrière-plan, sans fenêtre, s'il ne tourne pas (les autres commandes le font aussi). S'il ne démarre pas, la raison est dans `<projets>\atelier_demarrage.log`.
- `--attendre` affiche l'avancement sur la sortie d'erreur, puis le JSON final, avec les chemins des résultats.
- `demande tout-en-un --reprendre … --etapes icone` refait seulement une étape. Les étapes qui en dépendent sont refaites aussi.
- `demande tout-en-un --reprendre … --etapes 3d --dos-seul --dos toujours` repeint le dos sans refaire la forme (processeur seul) ; `--dos jamais` remet le dos du moteur ; `--sans-suite` ne refait pas le squelette ni la finition (ils sont marqués périmés).
- `demande tout-en-un … --forcer-3d` lance la 3D même si l'image de référence est refusée par le contrôle (voir « Boucle contrôler, corriger, recontrôler »). Sans lui, la 3D attend.
- `lot` est « tout ou rien » : si une seule demande du fichier est refusée, aucune n'est lancée, et le message donne son numéro. Il rend `{lot, ids}` ; `lot-etat <lot>` donne le bilan (finies, en échec, restantes).
- `journal <id>` montre tout ce que la demande a fait (programmes lancés, sorties, erreurs). C'est la première chose à lire après un échec.
- `annuler <id>` marche aussi sur une demande en cours : son programme est arrêté.
- `arreter` et `redemarrer` laissent finir les travaux commencés ; avec `--maintenant`, ils sont interrompus et reprendront. Un fichier `STOP` posé dans le dossier des projets fait la même chose sans ligne de commande.
- `archiver-galerie --avant "AAAA-MM-JJ HH:MM"` range aux archives de la Galerie tout ce qui a été fait avant cette date (heure du PC), quel que soit son type et son avis, validés compris (P-143). Rien n'est déplacé ni supprimé : la Galerie ne le montre plus que dans la case « archives », l'avis part avec l'élément, et un élément refait revient tout seul, « à juger ». `--essai` dit ce qui serait rangé, `--remettre` fait tout ressortir, `--lisible` liste les clés.
- `archiver-3d <inventaire.csv>` range les modèles 3D déjà faits (voir « Ranger les anciens modèles 3D »). `--essai` dit ce qui serait fait sans rien toucher ; `--remettre` remet les copies en place. Le code de retour vaut 1 s'il y a des refus.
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
| `GET /api/file?projet=&limite=` | File : en cours, en attente (avec `fin_estimee_s`), puis les dernières terminées (40 par défaut, 500 au plus ; `atelier.py file --tout`). |
| `GET /api/demandes/<id>` | État, `etape`, `progression`, `resultat` (chemins), `cle_galerie`. |
| `POST /api/demandes/<id>/relancer` | Remet dans la file une demande en échec ou annulée ; ses étapes déjà faites sont gardées. |
| `DELETE /api/demandes/<id>` | Annule une demande en attente ou en cours (son programme est arrêté). |
| `GET /api/demandes/<id>/journal?depuis=` | Journal de la demande (texte), à partir d'une position ; rend `suite` pour lire la suite. |
| `POST /api/lots {demandes: […], projet}` · `GET /api/lots/<lot>` · `DELETE /api/lots/<lot>` | Lot « tout ou rien » · son bilan · annuler ce qu'il en reste. |
| `GET /api/suivi?depuis=<version>&attente=<s>&projet=` | Suivi en direct : la réponse arrive dès que la file change (ou au bout de `attente` secondes). Plus besoin d'interroger en boucle. |
| `POST /api/arret {mode: "apres" ou "maintenant", redemarrer}` | Arrêt propre, ou redémarrage. |
| `POST /api/archives/3d {inventaire, essai, remettre}` | Range les anciens modèles 3D d'après l'inventaire de leurs copies (ou les remet en place). Rend le bilan : `retires` ou `remis`, `refus` avec la raison, `compte`, `galerie`, `sujets`, `trace`. Les éléments rangés ont `archive: {date, copie}` et `glb: ""` dans `GET /api/galerie`. |
| `GET /api/comparaisons/<groupe>` · `POST …/garder {id}` | Résultats côte à côte · garder un résultat : il est validé, les autres sont rejetés. |
| `GET /api/galerie?projet&type&statut&texte&etage&outil&trop_lourd` | Éléments de la Galerie, avec statut, note et rapport de performance. |
| `GET /galerie/sans_vignette?projet` | Diagnostic : les éléments dont la vignette ne peut pas être faite, avec la raison (fichier absent, image illisible…). Une vignette refusée répond 404 avec cette raison ; la page réessaie une fois puis affiche « pas d'aperçu ». |
| `GET /api/validation?projet&statut` · `POST /api/validation {projet, cle, statut, note, auteur}` | Avis et notes, avec l'historique de chaque élément (qui, quand, quoi) · poser un avis (« validé » : réservé à jonathan, voir les règles). |
| `GET /api/prompts?projet=` · `PUT /api/prompts?projet=` | Styles de prompt du projet. |
| `GET /api/reglages` · `PUT /api/reglages {controle, prompts}` | Réglages du contrôle par vision (`api`, `local`, `desactive`) et des descriptions traduites (`api`, `desactive`), crédits restants par usage, modèle local installé ou non. |
| `GET /api/controles?projet&defauts=true` · `POST /api/controles {projet, cle}` | Verdicts du contrôle par vision, par clé de Galerie · regarder de nouveau un élément. |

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
- **squelette** : `glb`, `squelette` ; `lacet` (sens du modèle en degrés, si on le connaît) ; `retourner` (vrai = demi-tour, quand l'animal marche à reculons) ; `ajuster` (faux = l'ancienne façon : le modèle est déformé pour tenir dans la boîte du squelette, au lieu du squelette ajusté aux pattes du modèle ; `plan.ajuster` pour un Tout-en-un).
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

### Contrôle par vision (avec ou sans crédit API)

Après chaque demande finie, un modèle regarde le résultat et note ses défauts : l'image, la texture de sol posée 3 × 3, ou l'image de référence et les quatre vues d'un modèle 3D. Un son n'est pas contrôlé. Le verdict (note sur 10, défauts, résumé) s'affiche dans la Galerie, sur la vignette et dans le détail, et la case « défauts vus » filtre les éléments à revoir. Il ne valide rien : seul jonathan valide.

- **L'Atelier n'appelle jamais l'API lui-même.** Tout passe par le module commun `outils/credits_api` (`controle_visuel`, `traduire_prompt`), qui vérifie l'enveloppe validée par jonathan avant chaque appel et s'arrête seul au plafond. Un test parcourt le code de l'Atelier pour le garantir.
- **Réglage** (page `/reglages`, lien dans le tableau de bord, ou `atelier.py reglages`), gardé dans `<projets>\reglages.json` :
  - `api` (défaut) : l'API tant que l'enveloppe « Contrôle qualité de l'Atelier IA » le permet. Quand elle est vide, ou si la clé manque, le modèle local prend le relais s'il est installé. Le barème de jonathan l'emporte : si `bareme.json` met l'usage en `manuel`, `local` ou `desactive`, rien ne part à l'API ;
  - `local` : le modèle de vision local, sans crédit ;
  - `desactive` : rien n'est regardé.
- **Le contrôle ne peut pas faire échouer une demande.** Il part après la fin du travail. Par l'API, il part tout de suite et ne retarde rien, car il n'utilise pas la carte graphique. Par le modèle local, c'est une demande `controle_vision` de la file, d'origine « Atelier », servie après toutes celles qui attendent : la carte reste à un seul modèle à la fois. Il attend que la file soit calme depuis `vision_file_vide_s` secondes (20 par défaut dans `config.json`) avant de prendre la carte ; les contrôles en attente passent alors à la suite, et dès qu'une autre demande veut la carte, le contrôle en cours la lui rend et retourne dans la file (P-119). L'occupation de la carte et l'heure de fin de la file sont affichées sur le tableau de bord ; les durées mesurées sont dans `projets\durees_file.json`.
- **Un contrôle n'est jamais perdu.** La demande finie porte la marque `controle.vision.en_attente` jusqu'au verdict. Un arrêt propre laisse finir le contrôle parti ; après une coupure, il repart au démarrage. `--attendre` attend le verdict (2 minutes au plus) avant de rendre la demande. Un contrôle local en échec ou annulé écrit sa raison à la place de « en file ».
- **Un appel payant à la fois** : l'Atelier ne laisse partir qu'un contrôle ou une traduction à la fois, pour que le plafond vérifié avant l'appel tienne aussi quand plusieurs partent ensemble.
- **Où lire le verdict** : `controle.vision` de la demande (`atelier.py etat <id>`), `vision` et `vision_resume` de chaque élément de `GET /api/galerie`, `GET /api/controles` (ou `atelier.py controles --defauts`). Un défaut vu ajoute une alerte « vision : … » au contrôle de la demande, mais la demande reste « fini » : le résultat est à juger.
- **« non contrôlé » dit toujours pourquoi** : réglage désactivé, enveloppe vide, modèle local non installé, module des crédits introuvable sur le PC (il se lit dans le dépôt du jeu, `depot_jeu` de `config.json` : mettre le dépôt à jour).
- **Rien n'est payé deux fois, et une note payée ne se perd pas** : un élément dont les fichiers n'ont pas changé garde son verdict (refaire seulement les sons d'un sujet ne recontrôle pas son modèle ; l'empreinte est le contenu des fichiers, pas leur date). « Regarder de nouveau » dans la Galerie, ou `atelier.py controle <cle>`, force un nouveau regard. Si ce regard ne peut pas se faire (réglage désactivé, enveloppe vide), l'ancien verdict reste et l'essai manqué est noté à côté (`dernier_essai`).
- **Modèle local** (installé sur le PC le 01/12 par la session du PC, avec l'accord écrit de jonathan) : Qwen3-VL 8B au format GGUF (dépôt `Qwen/Qwen3-VL-8B-Instruct-GGUF`, Apache 2.0, révision figée dans `installation/poids.json`), lancé par llama.cpp (MIT, version b12900). Fiche `qwen3_vl_8b` de `modeles.json` : `programme` (`llama_cpp\b12900\llama-mtmd-cli.exe`), `poids` (quantification Q4_K_M : 8,4 s pour cinq images et 7,6 Go mesurés sur la carte de 12 Go ; la Q8 est trop juste) et `projecteur`, tous relatifs au dossier `local` de `config.json`. Les clés `vision_programme`, `vision_poids` et `vision_projecteur` de `config.json` les remplacent sans toucher à `modeles.json` ; `vision_delai_s` (600) borne un contrôle. Le programme est lancé une fois par contrôle, dans la file : il charge le modèle, répond et s'arrête, la carte est rendue. Si un des trois fichiers manque, la page des réglages dit lequel et où il est attendu. Un contrôle dont la réponse n'a pas de note, ou dont le programme plante, donne « non contrôlé » avec la fin de sa sortie, jamais un verdict inventé. Essai à la main, Atelier arrêté ou file vide : voir l'en-tête de `vision/vision_locale.py`. Le moteur llama.cpp n'est pas encore posé par `installer.ps1` (P-115) : sur un autre PC, il se télécharge depuis la page des versions de llama.cpp.
- **Le contrôleur connaît le projet.** La grille commune (`outils/credits_api`) est écrite pour Pacte de Cendre. Pour un autre projet, le contexte donné au modèle dit que ce n'est pas le jeu, donne le style du projet (bloc `style` de ses prompts, ou « aucun style imposé ») et demande de ne juger ni le style anime ni les règles du monde du jeu. Il dit aussi que le fond blanc est voulu (sauf sols), et qu'une image de référence avec un sol ou un décor est un défaut à signaler.

**Descriptions traduites en anglais** (réglage `prompts`, éteint au départ). Allumé, le sujet en français des images et des modèles 3D est traduit en un sujet anglais court, pour les demandes de l'API et de la ligne de commande, l'étape « prompt » d'un Tout-en-un et le bouton « Proposer les étapes ». La traduction se fait dans le travail, jamais dans la requête qui crée la demande : une demande refusée ne coûte rien, et un lot ne fait pas attendre la ligne de commande. Chaque traduction est gardée (`<projets>\traductions_prompts.json`) : la même description ne coûte qu'une fois. Un aperçu ne dépense rien : il montre la traduction si elle existe déjà, sinon la description. Sans crédit, la description part telle quelle, comme avant. Limites connues : les sols, l'icône d'un Tout-en-un et les détails des parties ne sont pas traduits ; dans les onglets Gradio « Image » et « 3D », le prompt final affiché pendant la saisie non plus (il le sera avec les nouvelles pages, P-113). À comparer par jonathan sur quelques sujets avant de l'allumer pour de bon.

### Boucle « contrôler, corriger, recontrôler » (image de référence)

L'image de référence d'un sujet Tout-en-un est regardée **avant** la 3D, dans la demande elle-même (`travaux/boucle.py`). Une image qui a un défaut est refaite toute seule, trois essais au plus, et la 3D ne part pas sur une image refusée.

1. **Les bords, sans IA** (`controle.bords`, gratuit, toujours fait) : la bande de 3 % qui fait le tour de l'image doit être un fond clair et neutre. Vu : un cadre, un décor sombre ou coloré, un sol (même clair, s'il est teinté comme du sable : le bord du bas est comparé au fond des côtés, plus haut), une ombre portée, un sujet coupé par le bord (plus de 15 % d'un côté), un fond gris ou en dégradé (« le fond n'est pas blanc »). Vu aussi, même quand rien ne touche le bord : ce qui est posé autour du sujet en bas de l'image et séparé de lui (cailloux, tas de sable, feuilles ; `morceaux_au_sol`, plus de 0,4 % de l'image) ; l'ombre du sujet n'en fait pas partie, qu'elle le touche ou qu'elle en soit détachée (un morceau sans bord net et sans teinte chaude : héron sur une patte, sujet qui flotte). Pas vu : un décor très clair et sans teinte, un sol uni et lisse qui ne touche pas le bord, et le sol sous un sujet blanc sans contour (c'est le contrôle par vision qui les signale).
2. **Le contrôle par vision**, selon le réglage : l'API (un contrôle par essai, dans l'enveloppe du module des crédits), ou le modèle local, qui regarde tout de suite, sans passer par la file (la carte est prise le temps de sa réponse). Réglage désactivé, enveloppe vide ou modèle local absent : les bords décident seuls, rien ne bloque.
3. **Bloquant ou mineur.** Le contrôleur vérifie d'abord que le sujet est le bon (la bonne espèce), et marque chaque défaut `[BLOQUANT]` (cadre, décor, sol, sujet coupé, plusieurs sujets, texte, membre en trop ou en moins, mauvaise espèce) ou `[MINEUR]` (pose, ombre du sujet à ses pieds, même marquée, détail de forme ou de couleur, style). Un défaut sans marque est classé par ses mots ; sinon c'est la note qui tranche. Une ombre seule est toujours mineure, quelle que soit la marque posée par le contrôleur (essais du PC du 02/12 : trois images bonnes à l'œil refusées pour leur ombre) ; un sol dessiné reste bloquant. **Refusée si** : les bords sont fautifs, ou il y a un défaut bloquant, ou la note est trop basse : sous 6 (`boucle_note_min`) quand un défaut n'est pas classé ou que le verdict dit « pas ok » sans défaut, sous 4 (`boucle_note_min_mineur`) quand il n'y a que des défauts mineurs. Des défauts mineurs seuls n'empêchent pas la 3D ; ils restent écrits (`mineurs` de l'essai, page du sujet).
4. **Nouvel essai** : une autre graine, et des consignes ajoutées au prompt. Ce sont des blocs fixes choisis d'après les défauts trouvés (fond blanc tout autour et sous le sujet, sujet entier, anatomie, netteté, image sans marque, un seul sujet), dits en positif, jamais le texte libre du contrôleur. Trois essais au plus (`boucle_essais` de `config.json`).
5. **Le meilleur essai est gardé** comme `reference.png` (accepté d'abord, puis bords propres, puis la meilleure note). Tous les essais restent dans `<sujet>\essais_image\`. La brique « image » de `resultat.json` porte `essais` (pour chacun : `ok`, `bords_ok`, `note`, `defauts`, `mineurs`, `consignes`, `graine`, `fichier`, `controle`), `garde`, et `refusee` (la raison) si aucun essai n'est accepté.
6. **Image encore refusée** : les briques 3D (modèle, parties, squelette, finition) ne sont pas lancées ; le reste du sujet (sons, icône, carte) est fait. La demande finit avec l'alerte « image de référence refusée après N essais (…) : la 3D n'a pas été lancée », `resultat.json` note `attente`, et la Galerie montre le sujet avec son image et l'étiquette « image refusée ». Sur la page du sujet : « Refaire l'image », ou « Lancer la 3D quand même ». Par l'API : `reprendre` avec `etapes: ["3d"]` seule, ou `forcer_3d: true` (`--forcer-3d` en ligne de commande). Une reprise qui nomme l'image et la 3D ensemble refait l'image : sa 3D ne part que si la nouvelle image est acceptée, ou avec `forcer_3d`.
7. **Où lire l'historique** : page du sujet (chaque essai avec son image, sa note, ses défauts et les consignes ajoutées), champ `essais` de chaque élément de `GET /api/galerie` (« Image : 3 essais (bords, 4/10, 8/10), essai 3 gardé »).

`plan.boucle: false` ne fait qu'un essai (l'image est quand même jugée). Le modèle 3D simple (demande `modele3d`) n'a pas la boucle : son résultat porte seulement l'alerte des bords de son image de référence. Le contrôle ne valide rien : seul jonathan valide.

Un modèle 3D périmé (image refaite sans la 3D) n'est pas recontrôlé par la vision : il le sera quand il sera refait.

#### La forme 3D (P-129, étape 2b)

La forme 3D d'un sujet Tout-en-un est jugée elle aussi, **avant** le squelette et la finition (`boucle.forme_3d`) :

1. **Sans IA** : modèle vide ou troué (`noyau/controle.modele_avec_trous`) : refusé. Dos mesuré par la brique (P-125) : un dos non mesuré, ou qui jure encore après la peinture, fait essayer un autre moteur, sans rien bloquer.
2. **Contrôle par vision** de l'image de référence et des quatre vues de l'essai (rendues dans `<sujet>\essais_3d\essai_<n>\vues\`), avec trois classes. `[BLOQUANT]`, la forme : ce n'est pas le sujet de l'image, membre en trop, en moins ou fondu, forme écrasée ou creuse, trou visible. `[PEINTURE]` : dos incohérent avec l'avant, texture baveuse, couleurs délavées (la peinture se refait sans refaire la forme : « Repeindre le dos », vraie vue de dos). `[MINEUR]` : le reste, dont un défaut de l'image de référence elle-même et la vue de dessus, qui écrase toujours le sujet. Un défaut bloquant ou une note trop basse sans défaut de peinture rend la forme « mauvaise ». Clé du verdict : `3d:<sujet>#forme`.
3. **Nouvel essai avec un autre moteur 3D** (les moteurs n'ont pas de graine) : celui du sujet d'abord, puis TripoSG (le meilleur secours aux essais du PC), puis les autres modèles 3D installés qui tiennent sur la carte, dans l'ordre du registre ; `boucle_moteurs_3d` (`config.json`) impose un autre ordre. Deux essais au plus (`boucle_essais_3d`). Un essai de secours en panne est noté, il ne fait pas échouer la brique.
4. **Le meilleur essai reprend sa place** (accepté, puis pas refusé, puis pas « mauvaise », puis la meilleure note ; à égalité, le moteur du sujet) avec ses fichiers (modèle, modèle d'avant la peinture du dos, rapport du dos, image lue par le moteur). Les autres restent dans `essais_3d\`. La brique « 3d » porte `essais` (pour chacun : `modele`, `chaine`, `ok`, `refuse`, `note`, `defauts`, `mineurs`, `mesures`, `controle`, `vues`), `essai_garde`, `refusee` si la forme gardée est refusée, et `a_revoir` si elle passe avec une réserve du contrôle par vision.
5. **Ce qui arrête la suite** (`boucle_forme_bloque`). Par défaut (`"mesures"`), seules les mesures sans IA (modèle vide ou troué) refusent une forme. L'avis du contrôle par vision fait essayer un autre moteur et reste écrit en alerte (« forme à revoir d'après le contrôle par vision (3/10, 2 essais : …) » ou « peinture du modèle à revoir … »), sans arrêter le squelette ni la finition : aux essais du PC du 02/12, il donnait 2 à 4 sur 10 à toutes les formes, bonnes ou non. Avec `"vision"`, un défaut bloquant vu par le contrôle refuse la forme, comme au lot 12. **Forme refusée** : les parties, le squelette et la finition ne sont pas lancés tout seuls ; `attente` les note, la demande porte l'alerte « forme 3D refusée après N essais (…) : la suite n'a pas été lancée ». Sur la page du sujet : « Refaire la 3D », ou « Lancer la suite quand même ». Par l'API : `reprendre` avec `etapes: ["squelette"]` (une suite demandée en toutes lettres sur une forme déjà là part toujours).
6. **Historique** : carte « Maillage 3D » de la page du sujet, et champ `essais` de la Galerie quand il y a quelque chose à dire (« 3D : 2 essais (SPAR3D 3/10, TripoSG + texture projetée 8/10), essai 2 gardé »).

`plan.boucle: false` ne fait qu'un essai, là aussi. « Repeindre le dos » garde la forme et son jugement.

Limites connues : une forme refusée par tous les moteurs demande une nouvelle image (c'est à jonathan ou à Claude de la demander) ; le squelette et la finition ne sont pas encore repris tout seuls (leurs alertes restent des alertes) ; le contrôleur local est indulgent (P-127), donc avec le réglage « local » ce sont surtout les bords et les mesures qui relancent ; chaque essai de plus coûte une image ou une forme de plus et, avec l'API, un contrôle de plus.

### Chaîne 3D : parties, squelette, finition

L'ordre d'un sujet est : forme 3D (avec son dos mesuré, et repeint s'il le faut), parties (yeux, sabots, bois), squelette, finition jeu. Chaque brique part du résultat de la précédente : le squelette prend le modèle découpé (chaque partie garde son matériau), la finition prend le modèle animé. Refaire une brique marque les suivantes « périmées » ; le bouton « … et refaire la suite » les refait dans la foulée.

- **Sens tête / queue.** Le squelette a besoin de savoir où est la tête. Il le tient du `lacet` calculé par `orientations.py` (silhouette comparée à l'image de référence), ou d'une orientation corrigée à la main. Sans image, le sens est seulement supposé et la demande porte l'alerte « sens tête / queue non vérifié ». Si l'animal marche à reculons : bouton « retourner » de la page du sujet, ou `params.retourner`.
- **Alertes.** Le résultat d'une demande porte `alertes` : sens non vérifié, modèle étiré ou tassé de plus de 1,6 fois pour tenir sur le squelette (essayer un squelette d'une autre taille), poids automatiques en échec remplacés par un repli. Elles s'affichent sur la page du sujet et dans le contrôle du résultat.
- **Un squelette n'écrase jamais le modèle qu'il lit.** Refaire le squelette d'un modèle déjà animé écrit `modele_squelette.glb` à côté. Les animations de l'ancien squelette sont retirées, et il ne sort qu'un jeu d'animations aux noms nus (`Walk`, pas `AnimalArmature|Walk`) : le jeu prend la première animation du bon nom.
- **Animations fidèles.** Les squelettes de Quaternius ont une armature à l'échelle 100, et leurs pieds sont des os à part, animés par des déplacements. Le script lit cette échelle dans le fichier du squelette (réglage « auto ») et l'applique aux déplacements des animations : avec une autre échelle, les pieds restent presque immobiles pendant que les pattes tournent. Il le vérifie lui-même deux fois : après la mise à l'échelle, chaque os doit être, dans chaque animation, à la place où l'animal d'origine le met (`fidelite.ecart` du rapport `…_rig.json`, en part de la hauteur) ; puis le fichier écrit est relu et comparé au squelette tel qu'il vient d'être ajusté et recalé (`ecart_fichier`). Au-delà de 1 %, il s'arrête en erreur « animations infidèles » et ne laisse aucun fichier. Un os sans clé dans une animation garde sa pose de repos, pas celle de l'animation précédente.
- **Squelette ajusté au modèle.** Le modèle garde ses proportions : c'est le squelette qui va à lui. Des repères sont lus de la même façon sur la surface de l'animal d'origine et sur celle du modèle (pieds avant et arrière, ventre entre les pattes, dessous et dessus du corps le long de l'axe), et chaque os prend la même place entre ces repères. Un pied a un corps au-dessus de lui : une queue qui traîne au sol ou une tête baissée ne sont pas pris pour des pieds. Un os de patte (sur le côté, plus bas que le ventre) se place par rapport à son pied, à l'échelle de sa patte : la patte garde sa forme, même quand le jarret est derrière le sabot (cerf). Les os ne tournent pas, donc les rotations des animations gardent leur sens ; les déplacements sont mis à l'échelle des pattes (un blaireau fait de plus petits pas qu'un renard) ; les pieds à part restent soudés au bas de leur patte. Le rapport le dit : `ajustement` (`methode: "pattes"`, longueur des pattes du modèle sur celles de l'animal, repères lus). Si les pattes ne se lisent pas (corps au ras du sol, pattes non séparées), le script garde l'ancienne façon (`methode: "boite"`, modèle mis dans la boîte du squelette) et la demande porte l'alerte « pattes non lues sur le modèle ».
- **Recalage au sol.** Le sol est le bas du modèle au repos : c'est là que le jeu le pose (il prend la boîte des maillages au repos), même quand la pose de repos du squelette est au-dessus du zéro du fichier (raton). Après les poids, chaque animation est rejouée : le corps (et les pieds à part avec lui) est remonté, clé par clé, de ce dont ses sommets passent sous ce sol au-delà de 1,5 % de la hauteur (entre deux clés il peut rester un peu plus : la mesure faite ensuite, image par image, donne 2 % environ), et une animation qui ne touche jamais le sol est redescendue d'un bloc. Les sauts (nom contenant « jump ») gardent leur hauteur. Une queue qui plonge toute seule ne soulève pas l'animal : pour le corps, chaque sommet compte à sa place la plus haute, queue animée ou queue au repos. Le rapport le dit : `sol` (animation, racine, correction la plus forte en part de la hauteur) et `queue_sous_le_sol` (animation, part de la hauteur).
- **Queue (ancienne façon seulement).** La part de la queue du squelette comptée dans la longueur du corps (`courte`, `moyenne`, `longue`) est choisie par le script : celle qui étire ou tasse le moins le modèle (`queue` et `queues` du rapport ; avant, « longue » d'office pour le renard). Un blaireau posé sur le renard ne voit plus son arrière tiré jusqu'au bout de la queue du renard.
- **Animations mesurées.** Après le squelette, `externes/rig/animations.py` joue chaque animation et mesure, en part de la hauteur du modèle : le corps passe-t-il sous le sol (`sol`, sans ce que la queue fait toute seule), la queue y passe-t-elle (`queue`), le modèle ne touche-t-il jamais le sol (`flotte`), des arêtes sont-elles étirées de plus de 3 fois (`etire`). L'animal d'origine du squelette est mesuré de la même façon : un défaut qu'il a déjà (un corps couché qui passe un peu sous le sol dans `Death`) n'est pas compté. Les mesures sont dans `<modele>_animations.json` et dans le rapport du squelette (`mesures_animations`), avec l'image où c'est le pire. Ce qui dépasse devient une alerte de la demande : « animations : le corps passe sous le sol (Death 25 %, Walk 14 %…) », « la queue passe sous le sol », « le modèle ne touche pas le sol », « maillage étiré ». Seuils : 5 % de la hauteur de plus que l'animal d'origine pour le sol, 10 % de plus que le corps et que la queue de l'animal d'origine pour la queue, 5 % pour un modèle qui flotte (un saut n'est pas compté), 1 % d'arêtes étirées. Une mesure qui échoue ne fait pas échouer le squelette : l'alerte dit « animations : non mesurées ». À la main : `blender -b --factory-startup -P externes/rig/animations.py -- modele.glb rapport.json --reference animal.glb`.
- **Contrôler, corriger, recontrôler (squelette, ancienne façon seulement).** Si les animations font moins bien que l'animal d'origine (plus de 5 % de la hauteur en tout), le squelette est reposé avec les autres étendues de queue qui déforment le modèle de moins de 25 %, chaque essai est mesuré, et le plus juste est gardé s'il gagne au moins 2 % de la hauteur. Le rapport garde la trace (`essais_queue` : étendue, étirement, défaut mesuré). Sur le blaireau de jonathan posé sur le renard : « moyenne » (proportions gardées) donne 20 % sous le sol au galop, « courte » (modèle tassé de 14 %) en donne 3 % : « courte » est gardée. Trois passages de Blender au plus, sur le processeur.
- **Aucun sommet sans poids.** Les sommets que Blender ne sait pas peser prennent les poids de leur voisin pesé le plus proche. S'il en reste, le script s'arrête en erreur et rien n'est écrit.
- **Trous.** Un `.glb` coupe le maillage à chaque couture de texture. La finition réunit donc les sommets posés au même endroit avant de réduire (sinon le modèle s'ouvre le long de toutes les coutures), puis compte les bords ouverts : si elle a ouvert des trous, elle s'arrête en erreur et ne laisse aucun fichier. Chaque résultat 3D est aussi contrôlé sans Blender (`noyau/controle.py`, `trous`) : au-delà de trois fois la taille du modèle en bords ouverts, il porte l'alerte « modèle troué » (un modèle d'IA brut en a 0 à 0,1 fois, un modèle déchiré des dizaines).
- **Dos mesuré, puis repeint.** Un modèle fait depuis une seule image a un côté que l'image ne montre pas : le moteur l'invente, souvent délavé ou d'une autre teinte. Juste après la forme, `externes/dos/peindre_dos.py` (Blender, processeur seulement, 30 secondes à une minute) fait ceci :
  1. il retrouve la caméra de l'image (silhouette du modèle calée sur celle de l'image, puis, entre les vues qui se valent, celle où la texture du modèle ressemble le plus à l'image ; une caméra placée sous le sujet n'est gardée que si elle cale nettement mieux, de 0,08, que la meilleure placée au-dessus, car une image de référence regarde de face ou un peu d'en haut ; l'image lue est celle que le moteur a détourée lui-même quand il la garde, `forme.glb.rgba.png` ou `spar3d\0\input.png`, sinon l'image de référence, fond blanc ou gris en dégradé accepté) ;
  2. il sait, pour chaque pixel de la texture, si l'image le montre ;
  3. il **mesure** sans IA le côté caché contre le côté vu : teintes absentes de l'avant, écart de clarté, saturation perdue, plein dos éclairci qui a perdu ses tons sombres (le « délavé » des modèles SPAR3D), et écart avec le flanc vu en miroir quand le modèle est symétrique ;
  4. si la mesure dit « incohérent », il **repeint** le côté caché seulement : une autre vue si on en donne (`vues`), le flanc vu en miroir, lu au pixel dans l'image quand le modèle est bien symétrique, et partout ailleurs la texture du moteur **recolorée** : là où ses grandes couleurs se sont écartées de celles du côté vu (portées de proche en proche le long de la surface), elles y sont ramenées, et le détail que le moteur a dessiné est gardé, avec le contraste du côté vu ;
  5. il mesure de nouveau. La forme, le dépliage et le dessin de ce que l'image montre ne changent pas ;
  6. **couleurs de l'image** : un moteur 3D rend souvent toute la texture plus pâle que l'image, côté vu compris (série du PC du 02/12). Quand l'écart moyen entre la texture et l'image, là où l'image montre le modèle, dépasse 0,03, toute la texture est ramenée aux couleurs de l'image, avec le même gain et le même décalage pour tous les points. Le modèle est alors écrit même si le dos n'est pas repeint (`couleurs.ecart` et `couleurs.ramenees` dans le rapport). Réglage `dos_couleurs: "moteur"` dans `config.json` pour garder les couleurs du moteur.

  Le modèle repeint prend la place de `modele.glb` ; celui du moteur reste à côté (`modele_avant_dos.glb`, vue « Maillage 3D avant la peinture du dos » de la page du sujet), et le rapport dans `modele_dos.json` (mesures avant et après, caméra, part peinte par chaque source). Un dos déjà cohérent n'est pas repeint. La brique « Modèle 3D » garde le résumé dans `dos`, et la demande porte une alerte seulement s'il reste quelque chose à regarder : « dos : non mesuré (…) », « dos : repeint, mais il jure encore avec l'avant ». Rien de cela ne fait échouer la chaîne 3D. Réglage `dos` (`params.dos` d'une demande `modele3d`, `plan.dos` ou `dos` d'un Tout-en-un, `--dos`) : `auto` (par défaut), `toujours`, `jamais`. Sur un sujet déjà fait : boutons « Repeindre le dos » et « Remettre le dos du moteur » de la page du sujet, ou `reprendre` avec `etapes: ["3d"]`, `dos_seul: true` et `dos: "toujours"` (la forme est gardée, la carte graphique ne sert pas ; le squelette et la finition sont refaits à la suite, ou marqués périmés avec `suite: false`). À la main : `blender -b --factory-startup -P externes/dos/peindre_dos.py -- modele.glb image.png sortie.glb rapport.json [--mode auto|toujours|mesure] [--vue image.png:lacet:tangage] [--vue-dos image.png] [--couleurs image|moteur]`.

  **Une vraie vue de dos (étape 2b).** Le détail du côté caché ne peut venir que d'une vraie vue de dos du sujet, fabriquée par un modèle d'images qui retourne l'image de référence (essai du PC : Qwen-Image-Edit et sa LoRA d'angles). Pose-la dans `vues_dos\` du dossier du sujet (à côté de `modele.glb`, n'importe quel nom, PNG, JPEG ou WebP) : la brique « Modèle 3D » et « Repeindre le dos » la donnent au script (`--vue-dos`). Pas besoin de dire son angle : le modèle d'images ne suit sa consigne qu'à 45 degrés près, le script cale donc la vue lui-même, du côté de l'arrière du modèle (silhouette, puis couleurs là où l'image de référence montre le modèle), et ne peint avec elle que ce qui regarde vers l'arrière. La page du sujet dit où chaque vue a été calée (« calée à 195° de l'image de référence »), ou pourquoi elle a été laissée de côté (voir plus bas ; ou vue plus vieille que l'image de référence). Une seule vue suffit : celle qui regarde le sujet de dos, sur fond blanc. Avec plusieurs, la plus proche du plein dos passe devant. Une mauvaise vue est laissée de côté, avec sa raison : fond pas blanc (ciel, sol : le modèle d'images en ajoute parfois), silhouette trop différente de celle du modèle, ou vue qui se cale aussi bien devant le modèle que derrière (une vue de l'avant ou de côté rendue pour la consigne « vue de dos »). Ce dernier garde-fou ne vaut que pour un modèle qui n'est pas symétrique (queue de côté, tête tournée : presque tous les vrais modèles) ; sur un modèle parfaitement symétrique, une vue de face serait encore peinte sur le dos, et le contrôle par vision de la forme reste le garde-fou. La fabrication de la vue par l'Atelier lui-même n'est pas encore branchée (SUIVI P-125).
  Le même passage dit où est **l'avant du modèle** (`avant` du rapport : la direction de son plan de symétrie, du côté de la caméra de l'image). Ce sens passe avant celui que `orientations.py` lit sur la seule silhouette, qui se trompait d'un demi-tour sur les modèles SPAR3D : il sert au squelette, à la finition, à la Galerie et aux vues de contrôle d'un modèle sans squelette (`miniature.py --lacet`), dont « face » et « dos » étaient échangées (SUIVI P-137). Une image de plein profil ne donne pas ce sens : l'ancienne façon reste.
  Limites : le détail du côté caché reste celui que le moteur a inventé (la peinture corrige ses couleurs, elle ne dessine rien) ; il peut rester des zones un peu pâles, et un dos déjà juste repeint de force bouge un peu et prend du grain. Sans vraie vue de dos (voir au-dessus), ce détail reste inventé ; avec elle, ce qu'aucune vue ne montre (le dessous de la queue) garde encore la texture du moteur. Les seuils de la mesure sont calés sur trois vrais modèles SPAR3D du PC (écureuil et pangolin délavés, chouette juste) et sur le blaireau de jonathan : c'est peu, ils sont à revoir avec les prochains cas. Le contrôle par vision compare toujours la vue de dos à l'avant et écrit « dos incohérent avec l'avant ».
- **Finition.** Les petites parties (yeux, sabots) gardent tous leurs triangles tant qu'elles tiennent dans 30 % du budget ; la tête est mieux servie que le corps. L'éclairage cuit n'est retiré que de la texture de couleur. Le modèle détaillé reste à côté du modèle léger (`…_jeu.glb`).
- Les scripts Blender sont ceux de l'Atelier (`externes/dos/peindre_dos.py`, `externes/rig/rigger.py`, `externes/rig/animations.py`, `parties/parties_blender.py`, `finition/finition_jeu.py`), mis à jour avec lui. Chacun finit par « DOS OK », « RIG OK », « ANIMATIONS OK », « PARTIES OK » ou « FINITION OK » : sans ce mot, la demande échoue et ne laisse pas de fichier (sauf la mesure du dos et celle des animations, qui deviennent une alerte).
- Limites connues (suite dans le SUIVI, P-124) : les squelettes sont ceux de quadrupèdes debout sur leurs pattes. Un animal au ras du sol (loutre, pangolin, lapin ramassé) garde l'ancienne façon. Une queue tombante peut passer sous le sol quand le squelette agite la sienne (hermine sur le renard : jusqu'à 41 % de la hauteur dans un saut) : c'est mesuré et dit, pas encore corrigé. Les pieds d'un animal plantigrade suivent les rotations d'un pied de renard : à regarder sur la marche.

### Ranger les anciens modèles 3D (pour les refaire)

Les modèles faits avant la chaîne 3D corrigée se rangent au lieu de s'effacer : rien n'est retiré sans une copie vérifiée, et tout se remet en place.

1. **Copie** (faite une fois, à la main) : chaque `.glb` est copié dans un dossier d'archive, avec un `inventaire.csv` (UTF-8, séparateur « ; ») qui donne au moins `chemin_origine`, `chemin_archive` (absolu, ou relatif au dossier qui contient `archives\`), `sha256`, `copie_verifiee` et `a_garder_en_place` (oui / non).
2. **Rangement** : `python atelier.py archiver-3d <inventaire.csv> --essai`, lire le bilan, puis la même commande sans `--essai`. Pour chaque ligne, le fichier d'origine n'est retiré que si sa copie est là, a l'empreinte notée, et si l'original n'a pas changé depuis la copie.
3. **Jamais retirés** : ce qui est marqué « à garder en place », ce qu'une demande en cours ou en attente lit, ce qui est hors des dossiers de l'Atelier, les squelettes et les modèles du jeu. Chaque refus est dans le bilan (`refus`), avec sa raison : `copie absente`, `copie différente`, `modifié depuis la copie`, `copie non vérifiée`, `dans la file`, `hors de l'Atelier`.
4. **Ce que devient un sujet rangé** : il garde son image de référence, ses prompts, sa graine, ses sons, son icône, sa fiche et son avis. Ses briques 3D (modèle, parties, squelette, finition) sont notées `archivee` dans `resultat.json`. La Galerie le montre avec son image et « 3D archivée, à refaire ». Sur sa page, refaire la brique « Modèle 3D » avec la suite repart de l'image de référence ; les autres briques 3D ne se refont pas seules tant que le modèle manque.
5. **Remettre** : `python atelier.py archiver-3d <inventaire.csv> --remettre` recopie chaque modèle à sa place et retire les marques.

Lance le rangement quand la file est vide. Chaque rangement laisse sa trace dans `nuit_3d\archivages\`. Le code est dans `noyau/archives.py`.

### Tests et mode simulation

Le mode simulation remplace les modèles d'IA et Blender par de faux moteurs qui écrivent de vraies images, de vrais `.glb` et de vrais `.wav` en quelques millisecondes. Tout le reste est le vrai code : file, projets, prompts, API, pages, ligne de commande. Il sert aux tests et à essayer une modification sans carte graphique. Un bandeau rouge « MODE SIMULATION » s'affiche sur chaque page, pour ne jamais confondre un faux résultat avec un vrai.

```
pip install -r outils/atelier_ia/tests/requirements.txt
python -m pytest outils/atelier_ia/tests -q
```

- Les tests lancent un vrai serveur (`atelier.py serveur --sans-interface`) dans un dossier temporaire : rien n'est écrit dans le dépôt ni dans `C:\MyGame`.
- Ils couvrent chaque onglet (image, sol, 3D, squelette, musique, bruitage, Tout-en-un, comparaison, Galerie, tableau de bord), la file (une seule génération à la fois sur la carte, priorités, annulation, lots), l'arrêt et la reprise après coupure, la ligne de commande, la sécurité, et le contrôle par vision (les trois réglages, la bascule quand l'enveloppe est vide, aucun appel à l'API hors du module des crédits).
- La vérification GitHub « Tests Atelier » les lance sur chaque PR qui touche `outils/atelier_ia/`.
- Pour passer en simulation à la main : variable d'environnement `ATELIER_SIMULATION=1`, ou `"simulation": true` dans un `config.json` d'essai (jamais dans celui du PC). `ATELIER_SIMULATION_DELAI` règle le faux temps de calcul.
- En simulation, le module des crédits est simulé lui aussi (aucun appel réseau, journal à part dans `<projets>\credits_simulation`), et le faux modèle de vision local n'existe que si le `config.json` d'essai contient `"simulation_vision_locale": true`. Les mots « défaut simulé » dans une description lui font trouver un défaut (« défaut simulé jusqu'à l'essai 2 » : seulement pendant les deux premiers essais de la boucle de reprise), « vision en panne » le font planter. « forme simulée ratée » fait trouver un défaut bloquant à la forme 3D seulement (« forme simulée ratée jusqu'à l'essai 1 » : le deuxième moteur réussit). « peinture simulée ratée » fait rendre au contrôle de la forme trois défauts marqués bloquants qui n'en sont pas (texture du dos, vue de dessus, ombre de la référence). « cadre simulé » dans une description donne une fausse image au cadre sombre, que la consigne de la boucle fait partir (« cadre simulé tenace » : il reste). Avec `"simulation_vision_locale": "reel"`, c'est le vrai lanceur qui tourne (fiche de `modeles.json`, `vision_locale.py`, file de la carte) avec un faux programme à la place de llama.cpp (`tests/faux_llama.py`, donné par `vision_programme`) : seul le modèle est faux. `ATELIER_SIMULATION_DELAI_CONTROLE` (secondes) ralentit le faux contrôle par l'API, pour essayer un arrêt pendant un contrôle.
- Les scripts Blender ont leurs propres tests, avec le vrai Blender, sur de petits modèles fabriqués par `tests/blender_essais.py` (aucun fichier binaire dans le dépôt) : `python -m pytest outils/atelier_ia/tests/test_blender.py -q`. Il faut le programme (variable `ATELIER_BLENDER` = chemin de `blender.exe`) ou le module Python `bpy` (`pip install bpy==5.3.0`, Python 3.13). Sans eux, ces tests sont sautés ; la vérification GitHub « Tests Atelier (Blender) » les rend obligatoires.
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
