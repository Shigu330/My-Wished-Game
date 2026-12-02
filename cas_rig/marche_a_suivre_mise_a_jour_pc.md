# Mise à jour de l'Atelier IA sur le PC (passage professionnel, PR #101)

Écrit par le fil « passage professionnel de l'Atelier » pour la session du PC. Un seul fil à la fois sur `C:\MyGame`, une seule génération à la fois sur la carte. Rien n'est installé : aucun paquet, aucun modèle, aucun service Windows.

## Avant de commencer

1. La PR #101 est fusionnée dans `main` (elle contient la PR #85 et le code des parties).
2. La file est vide (`python atelier.py file`) et aucun autre fil ne travaille sur `C:\MyGame`.

## Étapes

1. **Arrêter l'Atelier actuel**, comme d'habitude (l'ancienne version n'a pas la commande `arreter`). Vérifier que le port 7860 ne répond plus.
2. **Sauvegarder** : copier `C:\MyGame\essais_ia\local\atelier` vers `C:\MyGame\essais_ia\local\atelier_avant_pro_2026-12-01` (sans `__pycache__`), et copier `C:\MyGame\essais_ia\projets\file.json` à côté.
3. **Prendre le code de `main` sans toucher à la copie de travail du jeu** :
   `git -C C:\MyGame\My-Wished-Game fetch origin main`, puis extraire seulement le dossier :
   `git -C C:\MyGame\My-Wished-Game archive origin/main outils/atelier_ia | tar -x -C %TEMP%\atelier_main`.
4. **Comparer avant d'écraser** : `robocopy %TEMP%\atelier_main\outils\atelier_ia C:\MyGame\essais_ia\local\atelier /E /L /XD __pycache__ tests /XF config.json`. Tout fichier présent seulement sur le PC (ligne « EXTRA ») est du code pas encore dans le dépôt : me le signaler avant de continuer.
5. **Copier** : la même commande sans `/L`. `config.json` du PC est gardé tel quel (les nouveaux réglages ont des valeurs par défaut). `modeles.json` est remplacé : les mesures de vitesse et de mémoire vivent maintenant à part, dans le dossier `projets`.
6. **Démarrer sans fenêtre** : double-clic sur `lancer_atelier.vbs` (ou `wscript lancer_atelier.vbs`). Attendu : aucune fenêtre noire, une icône « Atelier IA » près de l'horloge, `python atelier.py sante` répond `ok`.
   En cas de souci : `lancer_atelier.bat` montre la console, et `C:\MyGame\essais_ia\projets\atelier_demarrage.log` et `atelier_serveur.log` gardent les messages.

## Vérifications (à noter avec captures, vérifiées avant de les montrer)

| N° | Geste | Attendu |
|---|---|---|
| V1 | Ouvrir le site, puis la Galerie | Les éléments d'avant sont tous là, les avis aussi |
| V2 | `python atelier.py file` | Les demandes de l'ancienne file sont listées (reprise de `file.json`) |
| V3 | Page « Journal et erreurs » (lien du tableau de bord) | L'état, les derniers échecs et le journal du serveur se lisent |
| V4 | Menu de l'icône : Ouvrir, État, Redémarrer, Arrêter | Chaque entrée fait ce qu'elle dit, sans fenêtre noire |
| V5 | Une image : `python atelier.py demande image --description "un renard roux" --categorie creature --projet essais_libres --attendre` | Code 0, image dans la Galerie du projet « essais libres » |
| V6 | Un Tout-en-un court dans « essais libres », depuis la page | Toutes les briques finies, page du sujet complète |
| V7 | Sur ce sujet : « Refaire seulement cette étape » sur la forme 3D | Squelette et finition marqués « Périmée », l'ancienne forme dans les versions |
| V8 | PartCrafter : `python atelier.py demande parties --param moteur=partcrafter --param image=<image de V5> --param nombre_parties=4 --projet essais_libres --attendre` | Code 0, `parties.glb` et planche de contrôle |
| V9 | Pendant V6 : `python atelier.py arreter --attendre`, puis relancer par l'icône | Le Tout-en-un reprend à la brique en cours, sans refaire les précédentes |
| V10 | Un échec provoqué (image absente pour HoloPart) | Refus immédiat avec la raison, rien dans la file |

Ne pas cocher « Lancer à l'ouverture de Windows » dans le menu de l'icône : c'est le choix de jonathan.

## Retour arrière

Arrêter l'Atelier (menu de l'icône), renommer `atelier` en `atelier_pro_en_panne` et `atelier_avant_pro_2026-12-01` en `atelier`, remettre `file.json`, relancer. Me prévenir avec le contenu de `atelier_serveur.log`.

---

# Lot 2 : contrôle par vision (PR #110, fusionnée le 01/12, main 9c622b4)

Même marche que plus haut (étapes 3 à 5 depuis `origin/main`, `config.json` du PC gardé), puis `python atelier.py redemarrer`. Rien n'est installé. Le modèle de vision local n'est PAS à installer : il attend l'accord écrit de jonathan.

## Avant

- La copie de travail du jeu (`C:\MyGame\My-Wished-Game`) doit contenir `outils\credits_api` à la version de la PR #112 (réservation du plafond) : l'Atelier lit ce module là, par `depot_jeu` de `config.json`. S'il est absent ou trop ancien, rien ne casse : chaque résultat affiche « non contrôlé : module des crédits introuvable » ou « trop ancien ».
- La clé API reste où le fil des crédits l'a posée. Elle ne s'affiche nulle part : ne pas la copier ni la montrer dans une capture.

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V11 | Page `http://127.0.0.1:7860/reglages` (lien « Réglages » du tableau de bord) | Contrôle sur « API », descriptions traduites sur « Désactivé », crédits du mois lisibles (50 $ pour le contrôle), modèle local « non installé », pas de bandeau de simulation |
| V12 | `python atelier.py demande image --description "un renard roux" --categorie creature --projet essais_libres --attendre` | Code 0 ; la sortie porte `controle.vision` avec `fait: true`, `fournisseur: "api"`, une note sur 10 et un résumé en français ; la sortie d'erreur dit « contrôle par vision en cours… » |
| V13 | Galerie du projet « essais libres » | Pastille de la note sur la vignette ; dans le détail : résumé, défauts, bouton « Regarder de nouveau » |
| V14 | `python atelier.py reglages` puis `python atelier.py controles --projet essais_libres` | Un appel compté et une dépense de quelques centimes pour l'usage contrôle ; le verdict de V12 est listé |
| V15 | `python atelier.py reglages --controle local`, une image, puis `python atelier.py reglages --controle api` | L'image sort « non contrôlé : modèle local non installé… », aucune demande `controle_vision` dans la file, aucun appel compté en plus |
| V16 | Un Tout-en-un court dans « essais libres », puis « Refaire seulement cette étape » sur les sons | Le modèle est contrôlé une fois (référence et quatre vues) ; refaire les sons ne compte aucun appel de plus |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu, avec le verdict rendu par l'API pour V12 et V16 (note, défauts) et ton avis : ce verdict est-il juste quand tu regardes l'image ? C'est la première fois que ce contrôle tourne pour de vrai.

## Retour arrière

Le réglage `python atelier.py reglages --controle desactive` coupe le contrôle sans rien désinstaller.

---

# Suite du lot 2 : modèle de vision local branché, défauts du PC corrigés (PR à venir, numéro donné par message)

Même marche (étapes 3 à 5 depuis `origin/main`, `config.json` du PC gardé), puis `python atelier.py redemarrer`. Rien n'est installé : le modèle local et llama.cpp sont déjà là (installés le 01/12 avec l'accord écrit de jonathan).

## Ce qui change

- `modeles.json` : la fiche `qwen3_vl_8b` pointe vers `llama_cpp\b12900\llama-mtmd-cli.exe`, `poids_vision\Qwen3-VL-8B-Instruct-GGUF\Qwen3VL-8B-Instruct-Q4_K_M.gguf` et `mmproj-Qwen3VL-8B-Instruct-F16.gguf`, relatifs à `C:\MyGame\essais_ia\local`. Si tes dossiers diffèrent, ne touche pas à `modeles.json` : mets les chemins complets dans `config.json` (`vision_programme`, `vision_poids`, `vision_projecteur`) et dis-le-moi.
- Le programme est lancé une fois par contrôle, dans la file (`llama-mtmd-cli.exe -m … --mmproj … --image … -p … -ngl 99 -c 8192 --temp 0.2 -n 600 --no-warmup`), et le verdict est lu à la fin de sa sortie. `llama-server` gardé chargé viendra avec l'ordonnanceur (P-119).
- Le contexte donné au contrôleur dit le projet et son style (plus de style du jeu jugé dans « Essais libres »), que le fond blanc est voulu, et qu'une référence avec un sol ou un décor est un défaut.
- Vignettes : une vignette refusée répond 404 avec la raison, la page réessaie une fois puis affiche « pas d'aperçu » (raison au survol). Diagnostic : `http://127.0.0.1:7860/galerie/sans_vignette?projet=essais_libres`.

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V17 | Page `/reglages` | Modèle local « installé » (Qwen3-VL 8B), « 1 appel » au singulier quand il n'y en a qu'un |
| V18 | `python atelier.py reglages --controle local`, puis `python atelier.py demande image --description "une chouette effraie" --categorie creature --projet essais_libres --attendre` | `controle.vision` avec `fait: true`, `fournisseur: "local"`, `cout: 0`, une note et un résumé en français avec les accents intacts ; une demande `controle_vision` finie dans la file ; aucun appel API compté en plus |
| V19 | Regarder le journal de cette demande `controle_vision` (`atelier.py journal <id>`) | La ligne de commande de llama.cpp, le texte donné au modèle lisible (accents), « Le fond blanc uni est voulu », « n'est PAS le jeu Pacte de Cendre » ; le verdict ne signale plus le fond blanc |
| V20 | Un Tout-en-un court dans « essais libres », réglage « local » | Contrôle local avec cinq images (référence + quatre vues) sans dépassement de mémoire ; noter le temps et le pic de mémoire de la carte |
| V21 | Pendant qu'une image se génère, en demander une autre | Le contrôle de la première attend la fin de la seconde : jamais deux modèles sur la carte (`nvidia-smi`) |
| V22 | Remettre `--controle api`. Le même renard des sables que pour V12 (référence posée sur un sol, s'il existe encore : bouton « Regarder de nouveau ») | Le verdict ne reproche plus le style anime ; un sol dans la référence est signalé |
| V23 | Galerie du projet du jeu et d'« essais libres », défiler toute la page, puis `/galerie/sans_vignette?projet=…` | Plus de case blanche : chaque élément a sa vignette ou « pas d'aperçu » avec une raison. Me renvoyer la liste du diagnostic telle quelle, même vide |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu, les verdicts locaux (note, défauts) à côté de ceux de l'API pour le même élément, et ton avis sur leur justesse. Si la sortie de llama.cpp casse les accents ou si le verdict n'est pas lu (« pas de verdict lisible »), envoie-moi la fin du journal de la demande : le lanceur se corrige sans rien réinstaller.

## Retour arrière

`python atelier.py reglages --controle api` (ou `desactive`) : le modèle local n'est plus appelé. Rien à désinstaller.

---

# Lot 3 : chaîne 3D (P-121) : squelette, parties, finition (PR #122, fusionnée)

Même marche (étapes 3 à 5 depuis `origin/main`, `config.json` du PC gardé), puis `python atelier.py redemarrer`. Rien n'est installé. File de la carte libre avant de commencer, un seul fil sur `C:\MyGame`.

## Ce qui change

- **Squelette** (`externes/rig/rigger.py`) : le sens tête / queue vient du lacet d'`orientations.py` (image de référence) ; sans lui, la demande porte l'alerte « sens tête / queue non vérifié ». Bouton « Il marche à reculons : retourner » sur la page du sujet. Un GLB à plusieurs maillages est accepté. Aucun sommet ne sort sans poids. Le squelette n'écrase plus le modèle qu'il lit : refaire le squelette d'un modèle déjà animé écrit `modele_squelette.glb`, sans les animations de l'ancien squelette, avec un seul jeu d'animations aux noms nus (`Walk`).
- **Cas du blaireau de jonathan** : `modele_anime.glb` portait 32 animations (8 de l'ancien squelette, 12 du renard avec préfixe, 12 sans) et le jeu jouait les mauvaises. Refait dans le cloud depuis ton dossier `cas_rig` : 12 animations, 0 sommet sans poids. Reste connu : les pattes arrière du renard sont trop longues pour un blaireau (lot suivant, P-124).
- **Parties** : reprises par le squelette et par la finition. « Découper… et refaire la suite » refait squelette et finition.
- **Finition** : yeux et sabots gardent tous leurs triangles (ils disparaissaient sur un modèle à tête dense), la tête est mieux servie que le corps, l'éclairage cuit de côté est retiré de la texture de couleur seulement.
- **Trous du « modèle final » (bug vu par jonathan le 01/12 sur son gobelin, P-126)** : la finition réduisait un maillage coupé à chaque couture de texture, le modèle s'ouvrait le long de toutes les coutures (blaireau : 4 bords ouverts avant, 7 401 après). Les sommets au même endroit sont maintenant réunis avant la réduction et avant les LOD ; la finition compte les trous et s'arrête en erreur si elle en a ouvert. Chaque résultat 3D est contrôlé sans Blender : alerte « modèle troué » au-delà de trois fois la taille du modèle en bords ouverts. **Les modèles allégés par l'Atelier avant ce lot ont ce défaut** : leur modèle détaillé est intact, il suffit de refaire la finition. Les modèles déjà dans le dépôt du jeu ont été mesurés dans le cloud le 01/12 (275 fichiers `.glb`) : aucune créature générée (`*_ia.glb`) n'est déchirée.
- **Dos (P-125, première étape)** : le contrôle par vision compare la vue de dos à l'avant et écrit « dos incohérent avec l'avant ».
- Chaque script finit par « RIG OK », « PARTIES OK » ou « FINITION OK » : sans ce mot, la demande échoue et ne laisse pas de fichier.

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V24 | Dans le dossier de l'Atelier, si `pytest` est déjà là : `set ATELIER_BLENDER=<blender.exe du config.json>` puis `python -m pytest tests\test_blender.py -q` (ne rien installer pour ça : sinon « pas pu ») | 26 tests passent avec le Blender du PC (environ 3 minutes, processeur seulement, rien n'est écrit dans `C:\MyGame`) |
| V25 | Un Tout-en-un court d'un quadrupède dans « essais libres » (avec image de référence), jusqu'à la finition | Carte « Squelette » : sens lu sur l'image, pas d'alerte de sens ; l'animal marche vers l'avant ; `modele_anime_rig.json` : `poids.sans_poids` = 0. Me renvoyer ce fichier et le temps de chaque brique |
| V26 | Le même sujet avec des parties (yeux, sabots ou bois) | Après squelette et finition, les yeux sont encore là sur `…_jeu.glb` (vues de contrôle vérifiées par toi, tête de près) ; le rapport de finition a `etapes.reduction.taux_parties` = 1.0 |
| V27 | Le blaireau : « Tout-en-un depuis » le modèle 3D existant, puis refaire le squelette (fox) | Le modèle d'origine n'est pas modifié ; `modele_squelette.glb` porte 12 animations (pas 32) ; regarder Walk, Attack, Hit, Death et me dire ce qui reste bizarre (pattes, sol traversé) |
| V28 | Sur la page d'un sujet animé : « Il marche à reculons : retourner », puis « Annuler le demi-tour » | Le squelette est refait tête-bêche, puis remis ; la finition est refaite avec lui à chaque fois (le bouton relance la suite) |
| V29 | Demande `squelette` seule sur un GLB sans image de référence (`atelier.py demande squelette --param glb=… --param squelette=fox --attendre`) | Le résultat porte l'alerte « sens tête / queue non vérifié » |
| V30 | Finition d'un modèle lourd déjà présent (100 000 triangles ou plus, avec des yeux découpés si possible) | Dans le budget, yeux visibles de près, temps noté |
| V31 | Le gobelin de jonathan (son Tout-en-un du 01/12, « modèle final » troué) : bouton « refaire » de la brique finition | Avant : le contrôle du résultat de l'ancien modèle final porte « modèle troué » (le mesurer : `python -c "from noyau import controle; print(controle.modele_avec_trous(r'…_jeu.glb'))"` dans le dossier de l'Atelier). Après : plus de trous (mesure proche de celle du modèle brut, vues de près vérifiées par toi), texture intacte. Me dire quel moteur 3D a fait ce gobelin |
| V32 | Contrôle par vision de ce même gobelin (bouton « Contrôler » ou « Regarder de nouveau ») | Le verdict signale le dos (« dos incohérent avec l'avant ») ; me renvoyer le verdict tel quel, local et API si possible |
| V33 | Compter les modèles de la Galerie qui ont le défaut : passer `controle.modele_avec_trous` sur les `…_jeu.glb` de `C:\MyGame\essais_ia` (lecture seule) | La liste des fichiers « modèle troué » avec leur mesure, pour que jonathan dise lesquels refaire |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu, avec les rapports JSON et les vues. Si V25 à V27 et V31 passent, la chaîne 3D est débloquée : je le dirai à jonathan, et les séries peuvent reprendre (en deux passes tant que l'ordonnanceur P-119 n'est pas là : étapes de la carte d'abord, puis parties, squelette, finition).

## Retour arrière

Remettre le dossier de l'Atelier d'avant (sauvegarde de l'étape 2), `python atelier.py redemarrer`. Les fichiers déjà produits restent lisibles.

---

# Lot 4 : ranger les anciens modèles 3D (P-130, étape B) (PR #124)

À faire **après** les vérifications V24 à V33 du lot 3 (V31 et V33 lisent les anciens modèles). Même marche de mise à jour, puis `python atelier.py redemarrer`. Rien n'est installé. File vide avant de commencer, un seul fil sur `C:\MyGame`.

## Ce qui change

- Nouvelle commande `python atelier.py archiver-3d <inventaire.csv> [--essai] [--remettre]` (code : `noyau/archives.py`). Elle lit ton `inventaire.csv` tel quel (UTF-8 avec BOM, « ; », chemin de la copie relatif à `C:\MyGame\essais_ia\`).
- Un `.glb` n'est retiré que si sa copie est là, a l'empreinte SHA-256 de l'inventaire, et si l'original n'a pas changé depuis la copie. Jamais retirés : `a_garder_en_place = oui`, ce qu'une demande en cours ou en attente lit, ce qui est hors de `nuit_3d` et de `projets`, le dossier des squelettes, `jeu_galerie`.
- Un sujet rangé garde image, prompts, graine, sons, icône, fiche et avis. La Galerie le montre avec son image et « 3D archivée, à refaire ». Sur sa page, « Modèle 3D » avec la suite repart de l'image de référence.
- `--remettre` recopie chaque modèle à sa place et retire les marques. Chaque passage laisse sa trace dans `nuit_3d\archivages\`.

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V34 | `python atelier.py archiver-3d C:\MyGame\essais_ia\archives\modeles_3d_2026-12-01\inventaire.csv --essai --lisible` | Rien n'est retiré. Me renvoyer le bilan entier : `retires` (ce qui le serait), `compte` par raison, `refus`. Si un refus surprend (« hors de l'Atelier » sur un dossier qui devrait se ranger, « modifié depuis la copie »), on s'arrête là et tu me le dis |
| V35 | Si le bilan de V34 est celui attendu : la même commande sans `--essai` | `retires` égal à celui de V34 ; les copies sont toujours dans `archives\` ; `nuit_3d\archivages\archivage_<date>.json` existe |
| V36 | Ouvrir la Galerie (Firefox) | Elle s'ouvre sans erreur ; les anciens sujets sont là avec leur image, leur avis et l'étiquette « 3D archivée » ; les éléments « à garder en place » ont toujours leur modèle |
| V37 | Sur un sujet Tout-en-un rangé d'« essais libres » qui a une image de référence : refaire « Modèle 3D » avec la suite | Le sujet retrouve un modèle fait par la nouvelle chaîne, l'étiquette disparaît, l'avis est gardé |
| V38 | Seulement si jonathan le demande : `… --remettre` | Tout revient à sa place à l'identique |

## Retour arrière

`python atelier.py archiver-3d <inventaire.csv> --remettre` remet les modèles ; puis, si besoin, le dossier de l'Atelier d'avant et `python atelier.py redemarrer`.

---

# Lot 5 : boucle « contrôler, corriger, recontrôler » sur l'image de référence (P-129 étape 1, P-128) (PR #125)

À faire après le lot 4, file vide, un seul fil sur `C:\MyGame`. Même marche de mise à jour, puis `python atelier.py redemarrer`. Rien n'est installé.

## Ce qui change

- L'image de référence d'un Tout-en-un est regardée **avant** la 3D, dans la demande : ses bords sans IA (`controle.bords` : la bande de 3 % autour de l'image doit être un fond clair et neutre), puis le contrôle par vision selon le réglage (API : un contrôle payé par essai ; local : Qwen regarde tout de suite, sans passer par la file ; sinon les bords seuls).
- Image refusée (bords fautifs, verdict « pas ok » ou note sous 6) : nouvel essai avec une autre graine et des consignes en blocs fixes, 3 essais au plus. Le meilleur essai devient `reference.png`, tous restent dans `<sujet>\essais_image\`.
- Image encore refusée : **la 3D n'est pas lancée**, le reste du sujet (sons, icône, carte) est fait, la demande finit avec une alerte, la Galerie montre le sujet avec « image refusée ». Pour passer outre : bouton « Lancer la 3D quand même » de la page, `forcer_3d: true` par l'API, `--forcer-3d` en ligne de commande. Ne pas forcer dans une série sans l'avis de jonathan.
- Pour tes séries en deux passes : après la première passe, les sujets sans modèle sont ceux dont `sans_modele` n'est pas vide dans `GET /api/galerie`. La reprise « parties, squelette, finition » sur un tel sujet finit en échec avec « ce sujet n'a pas encore de modèle 3D » : ne la lance que sur ceux qui ont un modèle.
- Demande `modele3d` simple : pas de boucle, mais l'alerte « bords de l'image de référence : … » dans `resultat.alertes`.
- `plan.boucle: false` ne fait qu'un essai (l'image est jugée quand même).

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V39 | Lecture seule, dans le dossier de l'Atelier : `python -c "import glob; from noyau import controle; L=[(f, controle.bords(f)) for f in glob.glob(r'C:\MyGame\essais_ia\**\reference.png', recursive=True)]; [print(b['mesures'].get('hors_fond'), '|', '; '.join(b['alertes']) or 'ok', '|', f) for f, b in L]; print(sum(b['ok'] for _, b in L), 'propres sur', len(L))"` | Me renvoyer la sortie entière. Le nain de jonathan (cadre de pierre) doit être signalé. Regarde toi-même 5 images signalées et 5 « ok » et dis-moi où le contrôle se trompe (sujet clair refusé à tort, cadre ou sol non vu) : c'est ce qui cale les seuils |
| V40 | Réglage `api`. Un Tout-en-un court dans « essais libres » (prompt, image, 3d, carte) | La page du sujet montre « Contrôle automatique : N essai(s) » sous l'image, avec la note et les défauts de chaque essai. Me renvoyer la brique `image` de `resultat.json` et le temps de la brique |
| V41 | Réglage `local`, même geste sur un autre sujet | Le modèle local regarde l'image dans la demande (pas de demande `controle_vision` à part pour l'image ; celle du modèle fini reste). Me donner le temps de chaque passage image puis vision : c'est la mesure qui manque au cloud (deux modèles qui se suivent sur la carte) |
| V42 | Une reprise réelle : refaire l'image du nain de jonathan depuis sa page (« Refaire l'image et la suite »), ou un sujet dont la première image sort avec un cadre ou un sol | Au moins un deuxième essai part tout seul, avec les consignes ajoutées ; l'essai gardé est le meilleur ; vérifie toi-même l'image gardée. Si aucune image ne sort fautive : « pas pu » |
| V43 | Si une image reste refusée après 3 essais (sinon « pas pu ») | Pas de modèle 3D, sons, icône et carte faits, Galerie « image refusée » avec l'image, bouton « Lancer la 3D quand même » sur la page |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu, avec les fichiers demandés.

## Retour arrière

Remettre le dossier de l'Atelier d'avant, `python atelier.py redemarrer`. Les sujets déjà faits restent lisibles (les champs `essais`, `garde`, `refusee` et `attente` sont ignorés par l'ancienne version).

# Lot 6 : animations justes, étape 1 (P-124) (PR #126)

À faire après le lot 5, file vide, un seul fil sur `C:\MyGame`. Même marche de mise à jour, puis `python atelier.py redemarrer`. Rien n'est installé. Seul Blender tourne (processeur), pas la carte graphique.

## Ce qui change

- **Les pieds suivent les pattes.** Le squelette était posé avec l'échelle 1 pour les déplacements des animations, alors que l'armature de Quaternius est à l'échelle 100 : les pieds du renard et du loup (os à part) restaient presque immobiles. L'échelle est maintenant lue dans le fichier `<squelette>_copie.glb`. Le script vérifie lui-même que chaque os est, dans chaque animation, là où l'animal d'origine le met, avant d'écrire et en relisant le fichier écrit : `fidelite` dans `…_rig.json` (`ecart`, `ecart_fichier`, `echelle_armature`). Au-delà de 1 % : erreur « animations infidèles », aucun fichier.
- **Étendue de queue choisie par le script** (`queue`, `queues` du rapport), au lieu de « longue » d'office pour le renard.
- **Animations mesurées après chaque squelette** (`externes/rig/animations.py`) : sol traversé, modèle qui flotte, arêtes étirées, par animation, avec l'animal d'origine pour référence. Fichier `<modele>_animations.json` à côté du modèle, `mesures_animations` dans le rapport, alertes « animations : … » dans `resultat.alertes`.
- **Reprise automatique** : si les animations font moins bien que l'animal d'origine, le squelette est reposé avec les autres étendues de queue qui déforment peu le modèle, et la plus juste est gardée (`essais_queue` du rapport). Jusqu'à trois passages de Blender : le squelette peut prendre trois fois plus de temps qu'avant.
- Ce lot ne corrige pas tout : sur un modèle aux pattes courtes, la marche et la mort restent sous le sol (alerte). L'ajustement du squelette aux pattes du modèle est le lot 7.

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V44 | Refaire le squelette du blaireau de jonathan (renard), sans toucher à l'original, comme en V27 | Me renvoyer `…_rig.json` en entier (`fidelite`, `queue`, `queues`, `essais_queue`, `mesures_animations`) et le temps. Attendu dans le cloud sur son fichier : `ecart` 0, queue « courte » gardée, galop 3 % sous le sol (30 % avant), marche 14 %, mort 25 % |
| V45 | Même geste sur un renard ou un autre modèle récent, avec un autre squelette (loup, cerf ou raton) | Mêmes fichiers. `fidelite.echelle_armature` de chaque `_copie.glb` (100 dans le dépôt : dis-moi si les copies du PC diffèrent) |
| V46 | Regarde toi-même, dans la visionneuse de la page du sujet ou dans Blender, Walk, Attack, un coup reçu et Death du blaireau refait | Les pieds bougent avec les pattes (ils glissaient ou restaient plantés avant). Dis-moi ce qui reste bizarre, animation par animation, avec une capture des pires images (`image_sol` des mesures) |
| V47 | Une demande de squelette dont le script refuse le résultat, s'il y en a une (« animations infidèles ») | Me renvoyer le message entier et le rapport : ce serait un squelette que le cloud n'a pas vu |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu, avec les fichiers demandés. Ne refais pas en série les squelettes des modèles existants avant le lot 7 : les proportions changeront encore.

## Retour arrière

Remettre le dossier de l'Atelier d'avant, `python atelier.py redemarrer`. Les rapports et les modèles déjà faits restent lisibles (les champs `fidelite`, `queue`, `queues`, `essais_queue` et `mesures_animations` sont ignorés par l'ancienne version).

# Lot 7 : squelette ajusté aux pattes du modèle, recalage au sol (P-124, étape 2) (PR #134, fusionnée, main c835a59)

À faire après le lot 8 (le PC est en 4cebe3b, à passer en c835a59), file vide, un seul fil sur `C:\MyGame`. Même marche de mise à jour, puis `python atelier.py redemarrer`. Rien n'est installé. Seul Blender tourne (processeur).

## Ce qui change

- **Le squelette va au modèle, plus l'inverse.** Le modèle garde ses proportions (`etirement` vaut 1). Le script lit des repères sur l'animal d'origine et sur le modèle (pieds avant et arrière, ventre, dessous et dessus du corps) et place chaque os entre ces repères ; un os de patte reste accroché à son pied. Les déplacements des animations sont mis à l'échelle des pattes, les pieds à part restent soudés au bas de leur patte. Rapport : `ajustement` (`methode: "pattes"`, `pattes`, `animal`, `modele`, `pieds_a_part`).
- **Repli.** Si les pattes ne se lisent pas sur le modèle (corps au ras du sol, pattes non séparées) : ancienne façon (`methode: "boite"`, avec `raison`), et l'alerte « squelette : pattes non lues sur le modèle (…) » dans `resultat.alertes`. L'essai des étendues de queue du lot 6 ne joue plus que dans ce cas.
- **Recalage au sol** de chaque animation (`sol` du rapport). Le sol est le bas du modèle au repos, là où le jeu le pose. Le corps est remonté, clé par clé, de ce qui passe sous ce sol au-delà de 1,5 % ; une animation qui ne touche jamais le sol est redescendue ; les sauts gardent leur hauteur.
- **La queue est comptée à part.** Une queue qui plonge toute seule ne soulève plus l'animal. Rapport : `queue_sous_le_sol` ; mesures : `queue` à côté de `sol` ; alerte « animations : la queue passe sous le sol (…) » au-delà de 10 %.
- La page du Tout-en-un écrit « Squelette ajusté aux pattes du modèle » ou « Pattes non lues sur le modèle ».
- Pour revenir à l'ancienne façon sur un modèle : `params.ajuster: false` (demande `squelette` ou `modele3d`), `plan.ajuster: false` (Tout-en-un).
- Les squelettes posés avant ce lot ne changent pas tout seuls : il faut les refaire (processeur seul).

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V48 | Refaire le squelette du blaireau de jonathan (renard), sans toucher à l'original | `ajustement.methode` = « pattes », pattes vers 0,34 et 0,39 ; `mesures_animations` : `sol` à 2 % au plus dans les 12 animations (Death vers 1,7 %, 25 % avant ce lot), `flotte` à 0, `queue` vers 6 % dans Walk ; aucune alerte d'animation. Me renvoyer `…_rig.json` en entier et le temps |
| V49 | Regarde toi-même Walk, Gallop, Attack et Death du blaireau refait (visionneuse ou Blender), puis fais une capture de profil de 3 images par animation, avec le sol tracé au bas du modèle au repos | Pattes courtes qui bougent sous le corps, pieds au sol, corps qui ne s'enfonce plus, blaireau couché sur le flanc posé sur le sol à la fin de Death. Dis-moi ce qui reste bizarre, animation par animation |
| V50 | Même geste sur trois autres modèles récents de proportions différentes (un haut sur pattes, un trapu, un très bas), chacun avec son squelette habituel | Pour chacun : `ajustement`, les alertes, les pires mesures. Un animal au ras du sol doit tomber sur le repli avec son alerte. Une queue tombante peut donner l'alerte de la queue (hermine sur le renard : 41 % dans un saut) : c'est attendu, pas corrigé |
| V51 | Un modèle posé sur le raton | Idle, Idle_Eating et Headbutt restent à la hauteur du repos (c'est le sol du jeu), Walk, Run et Death sont remontés d'environ 25 % (`sol` du rapport, racines `All` et `Root` ensemble) ; `flotte` à 0 ; les sauts gardent leur hauteur |
| V52 | Mettre à jour dans le jeu (C:\MyGame, en accord avec le fil qui y travaille) le blaireau refait, et lancer une capture en jeu de sa marche et de sa mort | Les pieds touchent le sol, le corps ne passe pas dessous. C'est l'essai que jonathan regardera |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu, avec les fichiers demandés.

## Retour arrière

Remettre le dossier de l'Atelier d'avant, `python atelier.py redemarrer`. Les modèles animés déjà écrits restent valables. Sur un seul modèle : `ajuster: false`.

# Lot 8 : blocs de prompt selon le mouvement, effets d'élément sur le corps (P-136) (PR #133)

Lot court, indépendant des lots 6 et 7 : il peut s'appliquer avant eux. File vide, un seul fil sur `C:\MyGame`. Même marche de mise à jour, puis `python atelier.py redemarrer`. Rien n'est installé, rien ne tourne sur la carte.

## Ce qui change

- **La catégorie suit le mouvement** : `nageur` et `rampant` ont leur modèle de prompt (plus de « standing on all four legs »), `volant` a ses détails (bec, plumes, serres). Une plante qui bouge (Racine vive) prend la pose de son mouvement, plus celle d'un décor.
- **Blocs réécrits** dans `exemples\prompts_pacte_de_cendre.json` : `cadrage` (sujet entier, marge blanche tout autour, sans le mot « frame »), fond « pure white all around and beneath the subject », plus de « legs, paws and tail » ni de « only one tail », éléments « shown on the body only » (plus de braises, gouttes, feuilles ni poussière autour du sujet), `eveil` garde la pose du mouvement.
- **Le négatif reste hors jeu avec Qwen rapide** (voulu : il tourne sans guidage). Tout ce qui compte est maintenant dit en positif dans les blocs. Pour un sujet qui résiste, on peut encore choisir Qwen normal dans la demande.
- Dans une description, mêmes règles : dire ce que le corps a (« long legless serpentine body »), pas ce qu'il n'a pas (« sans pattes », « sans sol », « sans cadre » font apparaître la chose nommée).

## À faire sur le PC

1. Copier `nuit_3d\prompts.json` en `nuit_3d\prompts_avant_lot8.json` (sauvegarde).
2. Copier `outils\atelier_ia\exemples\prompts_pacte_de_cendre.json` sur `nuit_3d\prompts.json`, et sur `nuit_3d\prompts_origine.json` s'il existe (jonathan n'a rien modifié : vérifié le 01/12 par le fil du PC).
3. `python atelier.py redemarrer`.

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V53 | `python atelier.py demande tout-en-un --nature animal --mouvement nageur --element foudre --description "une anguille" --apercu`, puis le même avec `--nature plante --mouvement rampant --element flore --description "une racine vive"` et `--mouvement volant --element feu --description "un milan noir"` | Anguille : « floating in empty white space », aucun « legs », « paws », « tail ». Racine : « resting low and stretched out », aucun « prop » ni « stone ». Milan : « both wing tips visible », « beak ». Les trois : « wide empty white margin on every side », « on the body only », aucun « frame ». Rien n'est lancé |
| V54 | Refaire les 10 images refusées de la première passe (une à la fois dans la file, image seule : `suite` à faux), descriptions réécrites en positif | Regarde chaque image toi-même : aucune patte ni queue ajoutée, aucun sol, cadre ou décor, ailes entières. Me renvoyer la planche et, pour chaque sujet encore mauvais, son prompt assemblé |

Cœur-d'Orage (sorti en chat ailé) : ce n'est pas un défaut de bloc, sa description ne disait pas ce qu'il est. Le dossier de conception dit « une créature-machine à moitié vivante », gardien de l'étage de la Foudre (orage permanent, machines anciennes). Décris sa forme en clair, en positif, sans nuage autour.

## Retour arrière

Remettre `nuit_3d\prompts_avant_lot8.json` sur `nuit_3d\prompts.json`, puis `python atelier.py redemarrer`.

# Lot 9 : dos mesuré puis repeint depuis l'image de référence (P-125, étape 2a) (PR #135)

À faire après le lot 7, file vide, un seul fil sur `C:\MyGame`. Même marche de mise à jour, puis `python atelier.py redemarrer`. Rien n'est installé, rien n'est téléchargé. Seul Blender tourne (processeur, 30 secondes à une minute par modèle).

Ce lot a été repris dans le cloud sur tes trois cas de `claude/cas-rig` (écureuil, pangolin, chouette) : les attendus ci-dessous viennent de ces essais.

## Ce qui change

- **Juste après la forme 3D**, `externes\dos\peindre_dos.py` retrouve la caméra de l'image, mesure sans IA le côté que l'image ne montre pas (teintes absentes de l'avant, clarté, saturation, plein dos éclairci qui a perdu ses tons sombres, écart avec le flanc vu en miroir), et le repeint seulement si la mesure dit « incohérent ». La forme, le dépliage et ce que l'image montre ne changent pas.
- **La peinture** : une autre vue si on en donne (`vues`, pour l'étape 2b), le flanc vu en miroir lu dans l'image quand le modèle est bien symétrique, et partout ailleurs la texture du moteur recolorée. Là où ses grandes couleurs se sont écartées de celles du côté vu, elles y sont ramenées ; le détail dessiné par le moteur est gardé, avec le contraste du côté vu.
- **Fichiers** : le modèle repeint prend la place de `modele.glb` ; celui du moteur reste dans `modele_avant_dos.glb` ; le rapport est dans `modele_dos.json` (`camera`, `dos_avant`, `dos_apres`, `parts` dont `recolore`, `contraste`). L'image lue est `forme.glb.rgba.png` (TripoSG), sinon `spar3d\0\input.png`, sinon `reference.png`.
- **Réglage `dos`** : `auto` (par défaut), `toujours`, `jamais`. Dans une demande `modele3d` : `params.dos`. Dans un Tout-en-un : `dos` ou `plan.dos`, `--dos` en ligne de commande.
- **Sur un sujet déjà fait, sans refaire la forme (pas de carte graphique)** : boutons « Repeindre le dos » et « Remettre le dos du moteur » de la page du sujet, ou `python atelier.py demande tout-en-un --reprendre SUJET --etapes 3d --dos-seul --dos toujours [--sans-suite]`. Sans `--sans-suite`, le squelette et la finition sont refaits à la suite. Refusé, sans toucher au sujet : modèle existant repris tel quel, modèle rangé aux archives, modèle bâti sur l'ancienne image.
- **Alertes** (seulement s'il reste à regarder) : « dos : non mesuré (…) », « dos : repeint, mais il jure encore avec l'avant (…) ». Aucune ne fait échouer la chaîne.
- **Limites connues** : le détail du côté caché reste celui que le moteur a inventé (la peinture corrige ses couleurs, elle ne dessine rien) ; il peut rester des zones un peu pâles (croupe de l'écureuil) ; un dos déjà juste repeint de force prend du grain (chouette). Les vraies vues de dos viendront avec l'étape 2b.

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V55 | Sur l'écureuil, la chouette et le pangolin de la première passe (SPAR3D) : `--reprendre SUJET --etapes 3d --dos-seul --sans-suite` (réglage `auto`). Si ces sujets n'ont plus leur modèle (rangé aux archives), à la main sur une copie : `blender -b --factory-startup -P externes\dos\peindre_dos.py -- modele.glb image.png sortie.glb rapport.json` | Comme dans le cloud : écureuil, caméra vers 159 / −21, « dos délavé » avant, cohérent après, `parts.recolore` vers 0,3 ; pangolin, caméra vers 178 / 6, « dos délavé » avant, cohérent après ; chouette, caméra vers 172 / 0, mesurée cohérente, pas repeinte. Me renvoyer les trois `modele_dos.json` et le temps seulement si un résultat s'écarte de cela |
| V56 | Pour l'écureuil et le pangolin, une planche avant / après (modèle du moteur, modèle repeint) en 4 vues : face, dos, les deux flancs. Regarde-la toi-même | Le dos et le flanc caché ont les couleurs de l'avant (pangolin : brun au lieu de lavande ; écureuil : roux, joue et ventre blancs gardés), l'avant n'a pas changé. Dis-moi ce qui reste faux : zone pâle, couture visible entre le vu et le repeint, tache d'une mauvaise couleur |
| V57 | Un modèle dont le dos est déjà bon (un TripoSG avec texture projetée de ta deuxième passe, ou l'hybride) : même geste en `auto` | Mesuré cohérent, pas repeint, `modele.glb` inchangé au bit près. S'il est mesuré incohérent alors que son dos est bon à l'œil : renvoie le rapport et le modèle, c'est le renseignement le plus utile |
| V58 | Deux ou trois autres SPAR3D de la première passe, en `auto` | Pour chacun : la caméra trouvée est-elle la bonne (regarde `camera.lacet` contre l'image), la mesure dit-elle ce que tu vois ? Les seuils ne sont calés que sur 4 vrais modèles |
| V59 | Un Tout-en-un neuf d'un sujet simple, de bout en bout | La brique « Modèle 3D » de la page dit « Dos mesuré : cohérent » ou « Dos repeint (…) », la vue « Maillage 3D avant la peinture du dos » existe si repeint, le squelette et la finition partent du modèle repeint, le temps ajouté reste sous 1 minute 30 |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu. Pousser les nouveaux cas dans `claude/cas-rig`, `cas_rig/dos/SUJET/` : le modèle du moteur, le modèle repeint, `modele_dos.json`, l'image lue.

## Retour arrière

Sur un sujet : bouton « Remettre le dos du moteur », ou `--dos-seul --dos jamais`. Pour tout couper : `dos: "jamais"` dans les demandes. Pour revenir au lot d'avant : remettre le dossier de l'Atelier d'avant, `python atelier.py redemarrer` ; les fichiers `modele_avant_dos.glb` et `modele_dos.json` sont ignorés par l'ancienne version.


# Lot 10 : sens du modèle et vues « face » / « dos » (P-137) (PR #138)

À installer avec le lot 9 ou après lui. Même marche de mise à jour, puis `python atelier.py redemarrer`. Rien n'est installé, rien n'est téléchargé.

## Ce qui change

- **Le script du dos dit où est l'avant du modèle.** `modele_dos.json` a un champ `avant` : `lacet` (comme `orientations.py`), `symetrie`, `angle_camera`, `sur` (faux si l'image est un profil).
- **Ce sens passe avant la silhouette** dans `lacet_connu` (après la correction à la main de la Galerie). Il sert au squelette, à la découpe en parties, à la finition et à la Galerie. Dans `nuit_3d\orientations.json`, l'entrée du modèle porte `"par": "symétrie"`.
- **Les vues de contrôle d'un modèle sans squelette suivent ce sens** : `vues\face.png` montre la face. Le dossier `vues\` contient aussi `vues.json` (d'où chaque vue regarde).
- Un modèle dont le dos n'a pas été mesuré (réglage `jamais`, image illisible) garde l'ancienne façon.

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V60 | Après V55 sur l'écureuil, le pangolin et la chouette SPAR3D : lis `avant` dans les trois `modele_dos.json` | Comme dans le cloud : écureuil `lacet` vers 141, pangolin vers −129, chouette vers 141, `sur: true` pour les trois |
| V61 | Sur ces trois sujets, refais les vues de contrôle (une reprise du sujet les refait : `--reprendre SUJET --etapes 3d --dos-seul --sans-suite`), puis regarde `vues\face.png` et `vues\dos.png` toi-même | `face.png` montre la face détaillée, `dos.png` le dos. Si c'est encore inversé sur un sujet : renvoie son `modele_dos.json` et son `vues\vues.json` |
| V62 | Un Tout-en-un neuf d'un quadrupède avec squelette, moteur SPAR3D | Le rapport du squelette dit `sens.source: "lacet"`, la tête est sur l'os de la tête, l'animal marche vers l'avant dans la vue animée de la Galerie, et le contrôle par vision ne dit plus « dos » pour la face |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu.

## Retour arrière

Revenir au commit du lot 9. Les entrées `"par": "symétrie"` du cache des orientations sont recalculées à l'ancienne façon au passage suivant.


# Lot 11 : contrôle de l'image avant la 3D, défauts bloquants et mineurs (P-129, étape 2a) (PR #139)

À installer avec les lots 9 et 10 ou après eux. Même marche de mise à jour, puis `python atelier.py redemarrer`. Rien n'est installé, rien n'est téléchargé. Ce lot répond à ce que tu as vu à V39 et V54.

## Ce qui change

- **Bloquant ou mineur.** Le contrôleur marque chaque défaut `[BLOQUANT]` (cadre, décor, sol, sujet coupé, plusieurs sujets, texte, membre en trop ou en moins, mauvaise espèce) ou `[MINEUR]` (pose, ombre légère, détail, style). Des défauts mineurs seuls n'empêchent plus la 3D (note d'au moins 4, `boucle_note_min_mineur`). Un défaut bloquant l'arrête, même avec une bonne note. Un défaut sans marque est classé par ses mots, sinon la note tranche comme avant.
- **La bonne espèce.** Le contrôleur regarde d'abord si l'image montre le sujet demandé.
- **Bords.** Fond gris ou en dégradé : « le fond n'est pas blanc » (plus « le sujet touche le bord du haut »). Sol clair teinté (sable) : « sol clair en bas de l'image ». Un côté est fautif à 15 % au lieu de 25 %.
- **Un modèle périmé n'est plus recontrôlé** quand on refait seulement l'image.
- Dans chaque essai de la brique « image » : `mineurs` (les défauts qui n'empêchent pas la 3D). La page du sujet les montre à part.

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V63 | Repasse tes 53 références de V39 par `noyau.controle.bords`, comme à V39 | Le renard des sables et la tortue sont signalés (« sol clair en bas »), l'aile coupée à 23,9 % aussi, les images à fond gris disent « le fond n'est pas blanc ». Donne-moi le compte des signalées (18 à V39) et chaque image nouvellement signalée à tort : les seuils sont calés sur des images fabriquées |
| V64 | Refais l'image seule (`suite` à faux) de 3 des sujets refusés à V54 pour des défauts mineurs, réglage API puis réglage local | Les défauts portent leur marque dans le verdict (le journal le montre), l'essai est accepté avec ses `mineurs`, et aucun contrôle de modèle ne repart (un seul contrôle par essai d'image). Dis-moi si le modèle local pose les marques : s'il ne le fait pas, c'est la note qui décide comme avant |
| V65 | Le « martinet noir » dont la référence était une hirondelle : refais l'image seule | Le contrôle écrit « mauvaise espèce » en bloquant si l'image est encore une hirondelle, et la 3D ne part pas |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu.

## Retour arrière

Revenir au commit du lot 10. Sans changer de version : `boucle_note_min_mineur: 6` dans `config.json` rend la boucle presque aussi sévère qu'avant pour les défauts mineurs.

# Lot 12 : la forme 3D jugée avant le squelette, refaite avec un autre moteur (P-129, étape 2b) (PR #140)

À installer après le lot 11. Même marche de mise à jour, puis `python atelier.py redemarrer`. Rien n'est installé, rien n'est téléchargé.

## Ce qui change

- **La brique « Modèle 3D » d'un Tout-en-un juge sa forme** avant que rien ne se bâtisse dessus : sans IA (modèle vide ou troué : refusé ; dos non mesuré ou qui jure encore après la peinture : à revoir), puis contrôle par vision de l'image de référence et des 4 vues de l'essai, avec `[BLOQUANT]` / `[MINEUR]`. Un contrôle de plus par essai de forme (clé `3d:<sujet>#forme`).
- **Forme refusée ou à revoir : un autre moteur est essayé**, 2 essais au plus (`boucle_essais_3d`). Ordre : le moteur du sujet, puis les autres modèles 3D installés (aujourd'hui `hybride` avant `triposg`). `boucle_moteurs_3d` dans `config.json` change cet ordre, par exemple `["triposg", "hybride"]`.
- **Le meilleur essai reprend sa place** avec ses fichiers ; les autres restent dans `<sujet>\essais_3d\essai_<n>\` (modèle et vues).
- **Forme encore refusée : parties, squelette et finition attendent.** L'alerte de la demande le dit, `attente` les note. Pour les lancer quand même : bouton « Lancer la suite quand même » de la page, ou `reprendre` avec `etapes: ["squelette"]`.
- Brique « 3d » de `resultat.json` : `essais`, `essai_garde`, `refusee`. Galerie : « 3D : 2 essais (SPAR3D 3/10, Hybride 8/10), essai 2 gardé » quand il y a eu une reprise ou un refus.
- Pour une série en deux passes : une forme refusée arrête le sujet après la 3D. La deuxième passe (squelette, finition) demandée en toutes lettres part quand même : ne la lance que sur les sujets sans `refusee` dans leur brique « 3d ».

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V66 | Un Tout-en-un d'essai normal (réglage API puis réglage local) | La brique « 3d » a un essai avec sa note et `controle: vision (…)` ; les vues de l'essai sont dans `essais_3d\essai_1\vues\`. Dis-moi le temps ajouté (rendu des vues + contrôle) |
| V67 | Refais la 3D de 3 sujets dont tu sais la forme mauvaise (pattes fondues, forme écrasée, dos qui jure) | Le contrôle la refuse ou la dit à revoir, le deuxième moteur tourne, le meilleur essai est gardé et l'historique se lit sur la page. Dis-moi pour chacun quel moteur a gagné, et si `hybride` ou `triposg` est le meilleur secours de SPAR3D |
| V68 | Sur les 3 SPAR3D de `cas_rig/dos` (bons d'après toi), refais la 3D | Aucun n'est refusé à tort. Donne-moi chaque refus qui te semble faux, avec ses défauts : les mots bloquants de la forme ne sont calés sur aucun cas réel |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu.

## Retour arrière

Revenir au commit du lot 11. Sans changer de version : `boucle_essais_3d: 1` dans `config.json` garde le jugement mais n'essaie plus d'autre moteur ; `"boucle": false` dans le plan d'une demande fait de même pour elle seule.

# Lot 13 : le dos peint avec une vraie vue de dos (P-125, étape 2b) (PR #146)

À installer après le lot 12. Même marche de mise à jour, puis `python atelier.py redemarrer`. Rien n'est installé ni téléchargé par ce lot : la fabrication des vues reste ton essai Qwen, hors de la chaîne.

## Ce qui change

- **Le script du dos reçoit une vue de dos sans son angle** (`--vue-dos image.png`). Il la cale lui-même du côté de l'arrière du modèle (silhouette, puis couleurs là où l'image de référence montre le modèle), écrit l'angle trouvé dans le rapport (`vues[].lacet`, degrés depuis la caméra de l'image de référence, `ecart_au_dos`), et ne peint avec elle que ce qui regarde vers l'arrière. Une vue qui ne se cale pas est écartée (`vues[].ecartee`), sans arrêter le travail.
- **Dans l'Atelier : pose la vue dans `<sujet>\vues_dos\`** (à côté de `modele.glb`, n'importe quel nom). La brique « Modèle 3D » et « Repeindre le dos » la prennent toutes seules. La page du sujet dit « Vraie vue de dos « dos.png » : calée à 195° de l'image de référence », ou pourquoi elle a été laissée de côté. Une vue plus vieille que `reference.png` ne sert pas.
- **Une seule vue par sujet : celle de la consigne « back view »**, faite depuis l'image que le moteur a lue (fond blanc). Sur l'écureuil, elle se cale à 195° et suffit ; les deux trois quarts arrière n'apportent rien de plus. Une mauvaise vue est écartée avec sa raison (`vues[].ecartee`) : fond pas blanc, silhouette sous 0,70, ou vue qui se cale aussi bien devant le modèle que derrière (`silhouette_devant` contre `silhouette`, 0,08 d'écart exigé sur un modèle non symétrique).

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V69 | Sur l'écureuil et le pangolin de `cas_rig/dos` : `peindre_dos.py -- modele_brut.glb input.png sortie.glb rapport.json --mode toujours --vue-dos vues\dos.png` | La vue est calée derrière (écureuil : environ 195°, silhouette 0,81 ; pangolin : environ 181°, 0,78), `parts.vues` vers 0,2 à 0,35, et sur ta planche le dos montre le dessin de la vue (écureuil : dos roux franc, une seule guirlande). Dans le cloud, le pangolin sort plus sombre derrière que devant, avec une couture sur les flancs : dis-moi si tu vois pareil |
| V70 | Dans l'Atelier, un sujet SPAR3D déjà fait : pose sa vue de dos dans `vues_dos\`, puis « Repeindre le dos » | La page dit où la vue a été calée, le dos du modèle est celui de la vue, le côté de l'image n'a pas changé. Regarde aussi le contrôle par vision de la forme : il ne doit pas trouver le dos pire qu'avant |
| V71 | Les deux vues de la chouette (`dos_1024.png`, `dos_768.png`) et la vue « côté droit » de l'écureuil, données en `--vue-dos` | Les trois sont écartées, le rapport dit pourquoi (`vues[].ecartee` : « son fond n'est pas blanc » pour la chouette, « elle se cale aussi bien devant le modèle que derrière » pour l'écureuil), et le dos est repeint comme sans vue |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu.

## Retour arrière

Revenir au commit du lot 12. Sans changer de version : vider `vues_dos\` du sujet, puis « Repeindre le dos ».

# Lot 14 : corrections après tes essais V55 à V68 (P-129, P-137, P-125) (PR #149)

À installer après le lot 13. Même marche de mise à jour, puis `python atelier.py redemarrer`. Rien n'est installé ni téléchargé.

## Ce qui change

- **Image : une ombre ne refuse plus.** L'ombre du sujet à ses pieds est un défaut mineur, même marquée, même si le contrôleur la marque `[BLOQUANT]`. Un sol dessiné (herbe, sable, rocher) reste bloquant.
- **Forme : trois classes.** `[BLOQUANT]` pour la forme (membre en trop, en moins ou fondu, forme écrasée ou creuse, trou), `[PEINTURE]` pour le dos, la texture et les couleurs, `[MINEUR]` pour le reste. Un défaut de l'image de référence et la vue de dessus « écrasée » sont rangés en mineurs, quelle que soit la marque.
- **L'avis du contrôle par vision sur la forme n'arrête plus la suite** (`boucle_forme_bloque: "mesures"`, par défaut). Seul un modèle vide ou troué refuse la forme. L'avis fait toujours essayer un autre moteur et reste en alerte sur la demande et la page : « forme à revoir d'après le contrôle par vision (…) » ou « peinture du modèle à revoir (…) ».
- **TripoSG est le premier secours** de SPAR3D (et SPAR3D celui de TripoSG). L'hybride ne sert plus que si `boucle_moteurs_3d` le demande.
- **Message de fin** : « 5 étape(s) : Prompt, Image de référence, Sons, Icône, Carte · pas lancée(s) : Modèle 3D texturé, … » au lieu de compter la 3D non lancée.
- **Caméra de l'image** : une caméra sous l'horizon n'est gardée que si elle cale mieux de 0,08 que la meilleure au-dessus. C'est ce qui donnait un sens faux au nouveau pangolin et à la tortue.
- **Dos délavé** : seuil des tons sombres passé de 0,10 à 0,08 (le nouveau pangolin passait à 0,088).

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V72 | Refaire l'image du renard de V64 (ou d'un sujet dont l'image avait été refusée pour son ombre) | L'ombre est rangée dans `mineurs`, l'image n'est plus refusée pour elle, la 3D part |
| V73 | Un Tout-en-un SPAR3D neuf (comme V66 à V68) | Le squelette et la finition sont faits. La page et la demande portent au plus une alerte « forme à revoir … » ou « peinture du modèle à revoir … ». Si un deuxième moteur est essayé, c'est TripoSG. Dis-moi ce que le contrôle a mis dans `defauts`, `mineurs` et `peinture` de chaque essai |
| V74 | « Repeindre le dos » (ou `peindre_dos.py … --mode mesure`) sur le nouveau pangolin et la tortue de `cas_rig/sens` | Caméra au-dessus de l'horizon (cloud : pangolin 178,5 / 0, tortue 180 / 15), sens du modèle juste (cloud : −129 et 135), vues « face » et « dos » dans le bon sens |
| V75 | La mesure du dos du nouveau pangolin (V58) | « dos délavé » dans les raisons, le dos est repeint |
| V76 | Une image refusée pour ses bords (cadre) dans un Tout-en-un complet | Le message de fin de la demande ne compte que les étapes faites et nomme celles qui n'ont pas été lancées |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu.

## Retour arrière

Revenir au commit du lot 13. Sans changer de version : `"boucle_forme_bloque": "vision"` dans `config.json` rend l'arrêt de la suite sur l'avis du contrôle par vision (lot 12) ; `"boucle_moteurs_3d": ["hybride", "triposg"]` rend l'ancien ordre des secours.

# Lot 15 : sable et cailloux autour du sujet (P-129) (PR #152)

À installer après le lot 14. Même marche de mise à jour, puis `python atelier.py redemarrer`. Rien n'est installé ni téléchargé.

## Ce qui change

- **Le contrôle des bords (sans IA) voit ce qui est posé autour du sujet**, même quand rien ne touche le bord : cailloux, tas de sable, feuilles, en bas de l'image et séparés du sujet. Alerte : « bords : sol ou décor autour du sujet (N morceaux séparés du sujet en bas de l'image … ; X % de l'image) ». Mesures : `morceaux_au_sol` (part de l'image, seuil 0,004) et `morceaux`.
- L'ombre du sujet, qui le touche, n'est pas un morceau : elle ne fait pas refuser.
- Cloud, sur tes images : renard des sables 0,014 (refusé), tortue 0,047 (refusée), référence du pangolin de `cas_rig/dos` 0,009 (refusée), Haute-Aile 0 et écureuil 0,001 (acceptées).

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V77 | `python -c "from noyau import controle; print(controle.bords(r'<image>'))"` sur les trois images de `cas_rig/sable` | Renard et tortue : `ok` faux, alerte « sol ou décor autour du sujet ». Haute-Aile : `ok` vrai |
| V78 | La même commande sur 10 à 20 images de référence déjà faites et bonnes à l'œil (dont des sujets blancs ou très clairs : hermine, cygne, chouette) | Aucune bonne image refusée par « sol ou décor autour du sujet ». Si une l'est, envoie-la sur `claude/cas-rig` avec ses mesures : c'est le risque de ce lot |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu.

## Retour arrière

Revenir au commit du lot 14.

# Lot 16 : corrections après la série de 19 et V78 (P-129, P-137, P-125) (PR #155)

À installer après le lot 15. Même marche de mise à jour, puis **une étape de plus**, puis `python atelier.py redemarrer`. Rien n'est installé ni téléchargé.

## Étape de plus : le script de projection de TripoSG

L'Atelier lance `nuit_3d\projeter_texture.py` (réglage `nuit`), pas la copie du dépôt. Après la copie du code :

1. Comparer `C:\MyGame\essais_ia\nuit_3d\projeter_texture.py` avec celui du dépôt d'avant ce lot (`git -C C:\MyGame\My-Wished-Game show dd08c51:outils/atelier_ia/externes/nuit_3d/projeter_texture.py`). S'ils diffèrent, ne pas écraser : me le dire d'abord.
2. Sinon, garder l'ancien en `nuit_3d\projeter_texture_avant_lot16.py`, puis copier `local\atelier\externes\nuit_3d\projeter_texture.py` sur `nuit_3d\projeter_texture.py`.

## Ce qui change

- **Ombre détachée (V78)** : un morceau au sol sans bord net et sans teinte chaude est une ombre, il ne fait plus refuser l'image. Cloud, sur tes images : héron et anguille acceptés (0 morceau) ; renard, tortue et pangolin aux cailloux toujours refusés.
- **Pangolin à l'envers** : la projection de texture de TripoSG calait l'image par en dessous pour 0,008 de mieux. Elle ne garde une caméra sous l'horizon que si elle cale mieux de 0,05, et sa silhouette n'est plus étirée avant d'être comparée (le pangolin était aussi calé 20 degrés trop de profil). Sa ligne de fin dit la caméra : « PROJECTION OK … caméra 315.0 / 6 … ». Cloud, sur ton `forme.glb` : caméra 315 / 6, puis script du dos : caméra 43,5 / 6, avant à 3 degrés, tête devant sur les vues.
- **Couleurs pâles** : le script du dos ramène toute la texture aux couleurs de l'image de référence quand l'écart moyen dépasse 0,03 (`couleurs.ecart`, `couleurs.ramenees` dans `modele_dos.json`). Le modèle est écrit même si le dos n'est pas repeint ; celui du moteur reste dans `modele_avant_dos.glb`. Réglage `dos_couleurs: "moteur"` dans `config.json` pour revenir en arrière sans changer de code. Cloud, sur tes modèles SPAR3D : écureuil 0,09, pangolins 0,08, tortue 0,11, chouette 0,05, tous ramenés ; un TripoSG bien projeté n'est pas touché (0,003).
- **Reprise** : `--etapes image 3d …` refait l'image, et la 3D ne part que si la nouvelle image est acceptée. La 3D part « quand même » seulement avec `--etapes 3d` seule ou `--forcer-3d`.

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V79 | `python -c "from noyau import controle; print(controle.bords(r'<image>'))"` sur le héron, l'anguille et les 16 autres bonnes images de V78, puis sur le renard et la tortue de `cas_rig/sable` | Les 18 bonnes images : `ok` vrai. Renard et tortue : toujours « sol ou décor autour du sujet » |
| V80 | Pangolin de la série : refaire la 3D avec TripoSG (`--reprendre SUJET --etapes 3d --sans-suite`, moteur TripoSG), puis regarder `modele_dos.json` et les vues | Ligne « PROJECTION OK » avec une caméra de tangage 0 ou plus ; `camera.tangage` du dos à 0 ou plus ; vue « face » : la tête ; vue « dos » : la queue. Puis le squelette : la tête bouge comme une tête |
| V81 | Sur l'écureuil, la tortue et un pangolin SPAR3D : `--reprendre SUJET --etapes 3d --dos-seul --sans-suite` | `couleurs.ramenees` vrai, `couleurs.ecart` proche des valeurs ci-dessus ; à l'œil, le côté vu a les couleurs de l'image de référence, plus de rose ni de pêche pâle ; `modele_avant_dos.glb` est le modèle du moteur |
| V82 | Un sujet dont l'image est refusée (le renard des sables) : `--reprendre SUJET --etapes image 3d squelette finition` | Si l'image est encore refusée : pas de 3D, alerte « la 3D n'a pas été lancée » |
| V83 | Si V80 et V81 sont bonnes : refaire le contrôle par vision de 3 ou 4 sujets de la série après V81 | Me renvoyer les notes et les défauts écrits : je veux voir si « couleurs délavées » a disparu |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu.

## Retour arrière

Revenir au commit du lot 15, et remettre `nuit_3d\projeter_texture_avant_lot16.py` sur `nuit_3d\projeter_texture.py`. Pour les couleurs seules : `dos_couleurs: "moteur"`.

## Résultats du PC (02/12, installé depuis la branche, commit 07c436b)

V79 ok. V80 ok pour le sens (nouveau défaut noté sous P-124 : la queue du pangolin passe sous le sol). V81 ok sur les mesures, changement à peine visible. V82 pas pu. V83 : la pâleur reste au contrôle par vision (notes 3 à 5). Fichiers : `cas_rig/lot16/` sur `claude/cas-rig`.

# Lot 17 : ce qui n'est pas un animal, et les négations (P-142) (même PR #155, même branche)

À installer après le lot 16. Même marche de mise à jour, puis les prompts du projet, puis `python atelier.py redemarrer`. Rien n'est installé ni téléchargé.

## Ce qui change

- **Nature « élémentaire » ou « plante »** : le Tout-en-un prend les nouveaux modèles de prompt `elementaire` et `plante`, plus celui des animaux. Plus de « muzzle and nose », « fur, feathers or scales », « claws or hooves ». `{pose}` suit le mouvement : Le Mur (bipède) est « standing upright on two legs », plus « on all four legs ». Leurs effets d'élément (`elements_matiere`) ne parlent ni de poils ni de plumes.
- **Négations retirées de la description** avant l'assemblage : « pelage brun uni sans aucune tache bleue » part en « pelage brun uni », « sans fourrure, sans visage d'animal, sans queue » disparaît. Ce qui était nommé va au prompt négatif (utile seulement avec Qwen normal). `--apercu` montre le prompt et le négatif. Réglage `prompt_negations: "garder"` pour revenir en arrière.
- **Consignes des essais 2 et 3 en positif** : plus de « no frame, no ground, no cast shadow » ni de « paws ».
- Les prompts que cela donne pour tes six sujets : `/mnt/project-files/atelier/p142_nouveaux_prompts.txt`.

## À faire sur le PC

1. Copier `nuit_3d\prompts.json` en `nuit_3d\prompts_avant_lot17.json` (sauvegarde). S'il diffère de l'exemple du dépôt d'avant ce lot (`git show bc40fd0:outils/atelier_ia/exemples/prompts_pacte_de_cendre.json`), ne pas écraser : me le dire d'abord.
2. Copier `outils\atelier_ia\exemples\prompts_pacte_de_cendre.json` (v4) sur `nuit_3d\prompts.json`, et sur `nuit_3d\prompts_origine.json` s'il existe.
3. `python atelier.py redemarrer`.

## Vérifications

| N° | Geste | Attendu |
|---|---|---|
| V84 | `--apercu` du Tout-en-un pour Le Mur, l'Éboulis vivant, la Racine vive, le Cœur-d'Orage et la loutre, avec leurs critères actuels | Les prompts de `p142_nouveaux_prompts.txt` : aucun « sans », « muzzle », « fur », « claws » pour les quatre premiers ; « standing upright on two legs » pour Le Mur ; la loutre garde son modèle d'animal, sans « tache bleue » |
| V85 | Refaire le prompt et l'image de ces cinq sujets (`--reprendre SUJET --etapes prompt,image`, sans `--suite` : la brique « prompt » garde l'ancien prompt tant qu'elle n'est pas refaite), une à la fois | Regarde chaque image toi-même, puis la note du contrôle : Le Mur en maçonnerie, debout ; l'Éboulis en rochers ; la Racine en bois et racines ; le Cœur-d'Orage en métal ; la loutre sans tache bleue. Me renvoyer les images, les notes et les défauts écrits |
| V86 | Si un sujet reste un animal : relancer son image avec le modèle Qwen normal (le négatif y est envoyé) | Me dire si le négatif change le résultat, et le temps que cela prend |

Me renvoyer pour chaque ligne : ok / pas ok / pas pu.

## Retour arrière

Remettre `nuit_3d\prompts_avant_lot17.json` sur `nuit_3d\prompts.json`, revenir au commit du lot 16 (bc40fd0), puis `python atelier.py redemarrer`. Pour les négations seules : `prompt_negations: "garder"`.
