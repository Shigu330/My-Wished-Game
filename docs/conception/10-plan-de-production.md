<!-- Source : https://claude.ai/artifact/V8L9CFxGDuqpfsAN4NgKQS (exporté le 28 novembre 2026) -->

# Plan de production

Nov 28, 2026 · @jonathan

## En bref

On découpe le jeu comme un vrai studio : **pré-production → vertical slice → production → alpha → beta → gold → post-lancement**, chaque phase fermée par une porte (« gate ») avec des critères de sortie écrits à l'avance. On ne passe à la suivante que si les critères sont tenus.

Adapté à notre cas (jonathan décide et teste, Claude écrit le code, Godot 4.7, budget 0 €), la règle d'or est la même que chez les indés qui ont réussi : **prouver le plaisir du combat et de la collecte sur une toute petite tranche avant de produire du contenu en masse**, et tout mettre en données moddables dès le départ pour que le contenu se fabrique sans toucher au code.

Objectif concret du plan : une **démo publique (vertical slice)** d'environ 30 à 45 minutes, puis une version 1.0 resserrée (une région, environ 60 créatures) plutôt qu'un jeu immense jamais fini.

## Où on en est

On est au milieu de la **pré-production** : le cœur technique tourne, mais le design n'est pas encore figé ni prouvé en jeu.

| Domaine | Fait | Manque pour sortir de pré-prod |
| --- | --- | --- |
| Exploration 3D | Héros VRoid animé, 2 zones, transitions | Caméra finale, rencontres sur la carte |
| Combat | Premier combat jouable | 8 combattants, formation avant/arrière, éléments, jauge de fusion, prévisions de dégâts |
| Créatures | [Bestiaire v0](https://claude.ai/artifact/1NtMCd5fic2rUUX42j5dxe) (21 animaux, évolutions) | Validation de jonathan, 3 créatures jouables de bout en bout |
| Éléments | [Boussole des éléments](https://claude.ai/artifact/SFpGTDBeXxNLpjTpQYd7wT) (7 éléments, 15 formes) | Table de résistances en données, test en combat |
| Narration | Dialogues, sauvegarde auto | Questionnaire d'ouverture (alignement + créature), trame de la démo |
| Données / modding | Principe décidé (mods/\<nom>/, jeu de base = mod « base ») | Chargeur de mods réel, schémas JSON |
| Outils dev | Aucun | Console, triches, éditeur de configs en jeu |
| Jobs | Idée (FF3/FF5) | Liste et règles des jobs v0 |

Le [dossier de démarrage](https://claude.ai/artifact/GpoEaa8P5LkgmCUhZDQf6e) reste la source de vérité du design ; ce plan dit **dans quel ordre** et **avec quelles preuves** on avance.

## Périmètre gelé de la démo

**Décidé le 28 novembre 2026 : la démo, c'est l'étage 1 en solo, avec 6 à 8 animaux et 4 jobs, finie et jolie.** Aucun nouveau grand système n'est ajouté avant qu'elle soit terminée. Toute la vision reste dans les documents et l'architecture du code la prévoit, mais elle ne se construit pas avant la démo.

| Dans la démo | Hors démo (vision, plus tard) |
| --- | --- |
| Étage 1 complet (exploration, PNJ, 1 boss) | Étages 2 à 7 |
| Jeu solo : le joueur fait les choix des 4 héros | Coop à 4 en ligne, PvP, matchmaking, lobby, chat |
| Questionnaire d'ouverture (alignement + créature) | Conséquences d'alignement au-delà de l'étage 1 |
| 6 à 8 animaux de départ (parmi les 21) avec leur éveil | Les 13 à 15 autres animaux, formes de paire, formes légendaires |
| 4 jobs | Les autres jobs |
| Combat complet à 8 : éléments, formation, jauge de fusion, stats visibles | Météo, systèmes de fin de jeu |
| Chargement des données en mod `base`, console et triches dev | Guide de modding public, Workshop |
| Windows (et Linux si gratuit sans effort), sur itch.io | Android, macOS, iOS, Steam |
| Français | Autres langues |

**Ce que l'architecture prépare dès maintenant sans le construire** : combat séparé de l'affichage, hasard à graine, état de partie sérialisable, choix et alignement par héros, couche réseau vide, données en mods. Ces points coûtent peu maintenant et évitent une réécriture plus tard.

**Après la démo** : tests par quelques personnes (voir Tests joueurs), puis décision sur la suite d'après leurs retours. Toute nouvelle idée d'ici là va dans la liste « plus tard » du GDD.

## Les phases, jalons et critères de sortie

Sept phases, chacune avec une porte. À chaque porte, jonathan joue la build et dit « on passe » ou « on reste ». Les durées sont des estimations pour un rythme de quelques sessions par semaine.

### 1. Pré-production (en cours, environ 1 à 2 mois)

But : répondre aux questions risquées avant de produire. Les studios la considèrent comme la dernière occasion de changer de direction à moindre coût.

- Livrables : piliers écrits ; prototypes gris (sans beaux graphismes) du combat à 8, des éléments, de la fusion et de la capture/lien ; chargeur de mods minimal ; console dev ; pipelines figés ; combat séparé de l'affichage et état de partie sérialisable (base du futur multijoueur).
- Porte de sortie : un combat gris contre 2 ennemis est amusant à rejouer 5 fois de suite ; les dégâts suivent la formule écrite (test automatique) ; ajouter une créature ne demande qu'un fichier JSON ; jonathan a validé bestiaire et éléments v0.

### 2. Vertical slice (environ 2 à 3 mois)

But : 15 à 20 minutes de jeu **au niveau de qualité final**, qui montrent un peu de tout : exploration, dialogue, combat, évolution, interface.

- Contenu : le début de l'étage 1 au niveau final (questionnaire d'ouverture, 4 héros, 4 jobs, premiers animaux jouables, 1 zone finie, 1 boss, 1 éveil). La démo complète étend ce slice à tout l'étage 1 (voir Périmètre gelé de la démo).
- Porte de sortie : quelqu'un qui ne connaît pas le jeu le finit sans aide ; l'interface de combat est jugée belle par jonathan ; la build tient 60 images/s sur son PC ; on connaît le temps réel pour produire une créature, une zone, un boss. **Ce chiffre sert à calculer tout le reste du planning.**

### 3. Production (la plus longue, à chiffrer après le slice)

But : fabriquer le contenu avec les pipelines prouvés, sans inventer de nouveaux systèmes.

- Jalons internes tous les 4 à 6 semaines, chacun = une build jouable avec une liste fermée (ex. : « zone 2 + 10 créatures + job Chevalier »).
- Règle : une idée nouvelle va dans la liste « plus tard » sauf si elle remplace quelque chose de prix égal.
- Jalon public possible : la **démo** (le slice poli, sur itch.io ou Steam Next Fest) pour recueillir des avis.

### 4. Alpha (environ 1 mois)

But : le jeu est **complet de bout en bout**, même moche par endroits.

- Porte d'entrée : toutes les fonctions présentes (feature complete), tout le contenu prévu en place, même en version provisoire.
- Travail : équilibrage avec le simulateur de combat, premier vrai test par 3 à 5 joueurs extérieurs, gel des formats de données.

### 5. Beta (environ 1 à 2 mois)

But : plus aucun ajout, seulement polir et corriger. « Le temps du polish est fini » : on corrige.

- Livrables : guide de modding public et mod d'exemple ; traduction anglaise si prévue ; build Android si elle reste dans le périmètre.
- Porte de sortie : zéro bug bloquant connu, une partie complète jouée sans console ni triche, sauvegarde stable entre versions.

### 6. Gold (1 à 2 semaines)

On choisit la build de sortie, on refait un passage de test complet, on prépare la page du magasin (captures, bande-annonce, texte), on publie.

### 7. Post-lancement

Correctifs rapides les deux premières semaines, puis le multijoueur (PvP en arène, puis coop à 4, voir la section Multijoueur), des mises à jour de contenu planifiées et le soutien aux mods. On fixe dès maintenant une fin : un jeu solo n'a pas à devenir un service sans fin.

## Les documents de référence

Un studio ne tient pas un gros GDD figé : il tient quelques documents vivants, courts, mis à jour à chaque jalon. Pour nous, cinq suffisent.

| Document | Rôle | Qui le tient | Quand on le met à jour |
| --- | --- | --- | --- |
| [Dossier de démarrage](https://claude.ai/artifact/GpoEaa8P5LkgmCUhZDQf6e) (GDD vivant) | Vision, piliers, règles de jeu tranchées | Claude rédige, jonathan valide | À chaque décision de design |
| Ce plan de production | Phases, jalons, critères de sortie, risques | Claude | À chaque porte de phase |
| Bible des données | Schéma de chaque fichier JSON (créatures, compétences, jobs, objets, zones), ids stables, formules de dégâts | Claude | À chaque nouveau type de donnée |
| Guide des assets | Sources gratuites autorisées et licences, échelle, nombre de polygones, nommage, étapes d'import Godot | Claude | À chaque nouvelle source d'asset |
| Journal de version (CHANGELOG) | Ce qui change à chaque build testée | Claude | À chaque build |

**Les piliers** (à écrire en tête du GDD, 3 phrases maximum) servent de filtre : toute idée qui ne sert aucun pilier part dans la liste « plus tard ». Proposition : *un lien héros-créature qui évolue selon tes choix* ; *un combat d'équipe lisible où chaque chiffre est visible* ; *un monde ouvert au modding*.

Le document de modding public (comment créer un mod) n'arrive qu'en beta : avant, les formats bougent trop.

## Pipelines

Un pipeline, c'est le chemin fixe qu'un élément suit de l'idée au jeu. Les fixer tôt évite de refaire le travail.

**Assets 3D** (personnages, créatures, décors)

1. Trouver une base gratuite à licence claire (VRoid pour les humains, packs CC0 type Kenney / Quaternius pour décors et animaux), noter la licence dans le guide des assets.
2. Retoucher : couleurs, accessoires, échelle (1 unité = 1 mètre), budget de polygones fixé par type.
3. Exporter en glTF (.glb), nommage `type_nom_variante`.
4. Importer dans Godot avec un preset d'import commun, appliquer les shaders toon/contour existants.
5. Vérifier dans une scène de contrôle (lumière, taille à côté du héros, animations) avant d'entrer dans une zone.

**Données moddables** (le cœur du contenu)

- Tout ce qui est du contenu vit en JSON dans `mods/<nom>/` ; le jeu de base est le mod `base`. Aucun chiffre d'équilibrage dans le code.
- Chaque fichier a un schéma ; le jeu valide au chargement et affiche une erreur claire (fichier, ligne, champ) au lieu de planter.
- Ids stables et clés de traduction dès le départ, ordre de chargement des mods et surcharge champ par champ.
- Godot charge ces fichiers au démarrage, et en jeu via un bouton « recharger les données » pour équilibrer sans relancer.

**Outils dev en jeu** (ce que les studios appellent les debug tools)

- Console (touche ²) : donner une créature, fixer un niveau, lancer un combat précis, téléporter, changer l'alignement.
- Triches : invincibilité, combat gagné, XP ×10, désactiver les rencontres.
- Éditeur de configs : voir et modifier les valeurs d'une créature ou d'une compétence en jeu, puis sauvegarder dans le JSON du mod.
- Simulateur de combat : 1 000 combats automatiques entre deux équipes pour voir taux de victoire et durée moyenne. C'est l'outil qui rend le min-maxing équilibrable.

**Tests et builds**

- Tests automatiques (GUT ou gdUnit4) sur les formules : dégâts, résistances élémentaires, évolutions, chargement des mods.
- GitHub Actions construit une build Windows à chaque push sur `main` ; jonathan teste toujours une build numérotée, jamais « ce qui traîne ».
- Rituel par build : jonathan joue 15 minutes, note 3 choses (ce qui plaît, ce qui gêne, un bug) ; Claude les classe en tâches.

## Multijoueur

La sortie 1.0 est **solo**, puis viennent **le PvP en arène en ligne**, puis **la coop à 4 sur une sauvegarde partagée** : un joueur par héros, chacun avec son propre questionnaire, son alignement et sa créature. Le réseau arrive tard, mais l'architecture qui le permet se construit dès la pré-production : la refaire après coup coûterait presque une réécriture.

**Ce qu'on prépare dès maintenant (sans réseau)**

- **Combat séparé de l'affichage** : un moteur de règles pur (entrées = actions choisies, sortie = résultats) qui tourne sans scène 3D. Il sert aussi au simulateur de 1 000 combats et aux tests automatiques.
- **Hasard contrôlé** : tous les jets de dés viennent d'un générateur à graine ; avec la même graine et les mêmes actions, le combat donne le même résultat partout.
- **État de partie sérialisable** : toute la partie (héros, créatures, inventaire, drapeaux d'histoire, position) tient dans un seul objet enregistrable, sans rien de caché dans les scènes.
- **Choix et alignement par héros** : chaque décision est enregistrée avec le héros qui l'a prise ; chaque héros a son propre alignement, sa créature et son questionnaire. En solo, le joueur fait les choix des 4.
- **Actions sous forme de commandes** : « héros 2 utilise compétence X sur cible Y » est un message, pas un appel direct. En solo il est traité sur place, en ligne il est envoyé à l'hôte.
- **Choix collectifs** : règle à trancher pour les décisions communes (aller où, accepter une quête) : vote, chef de groupe tournant, ou héros concerné par la scène.

**Comment ça marchera en ligne**

| Mode | Qui fait autorité | Sauvegarde | Coût serveur |
| --- | --- | --- | --- |
| Coop 4 joueurs | Le joueur hôte (son jeu valide toutes les actions) | Chez l'hôte, une copie envoyée aux autres après chaque session | Aucun en pair-à-pair, ou relais gratuit via Steam |
| PvP arène amical | L'hôte du match | Aucune (équipes importées) | Aucun |
| PvP classé | Un serveur dédié Godot sans affichage, qui rejoue le combat | Classement sur le serveur | Environ 5 à 20 €/mois pour un petit serveur au début (estimation), plus en cas de succès |

**Serveur dédié Linux et Windows** : si on en fait un, c'est le même projet Godot exporté en mode serveur (sans affichage), avec les mêmes règles de combat que le jeu. Godot exporte ce mode vers Linux et vers Windows ; GitHub Actions construit les deux à chaque version. Linux sert pour un serveur loué (le moins cher), Windows pour qu'un joueur ou une communauté héberge le sien chez soi. Réglages dans un fichier texte (port, nombre de joueurs, mods autorisés), sans dépendance propre à un système. Si on choisit Nakama pour le crossplay, il tourne lui aussi sous Linux et Windows.

**Anti-triche face au modding et aux triches** : en ligne, seul l'hôte ou le serveur calcule les résultats, jamais le client. Les triches et la console sont coupées en ligne (sauf coop entre amis si l'hôte les autorise). Pour le PvP, chaque joueur doit avoir les mêmes mods, vérifiés par une empreinte (hash) des fichiers ; le PvP classé n'accepte que le mod `base`. Une équipe importée est revérifiée par le serveur (stats possibles au niveau donné).

**Quand dans le planning** : architecture en pré-production et vertical slice ; prototype coop à 2 en réseau local après la sortie solo ; PvP en ligne en première mise à jour majeure (plus simple : un combat isolé) ; coop à 4 complète ensuite, car elle touche toute l'histoire.

**Risques spécifiques**

- *Coop qui casse l'histoire* : 4 alignements différents dans un même groupe. Parade : scènes écrites dès le départ avec une réaction par héros, et une règle claire pour les choix communs.
- *Rythme de la coop* : 4 personnes doivent être là en même temps. Parade : un héros absent est joué par l'IA ou par l'hôte, et son joueur retrouve sa progression au retour.
- *Désynchronisation* : les écrans ne montrent plus la même chose. Parade : autorité de l'hôte et hasard à graine, testés par le simulateur.
- *Coût et entretien des serveurs* : un PvP classé impose un serveur à payer et à surveiller dans la durée. Parade : commencer par le PvP amical sans serveur, n'ouvrir le classé que si la communauté le demande.
- *Charge de travail* : le réseau peut doubler le temps de test. Parade : il ne commence qu'après la sortie solo, jamais avant.

## Plateformes et social

**Steam d'abord, puis Android et d'autres plateformes, avec crossplay.** Le matchmaking n'est pas le plus dur si on s'appuie sur un service existant : on ne code pas de serveur de mise en relation, on code les écrans et les règles. Le vrai travail, c'est la modération du chat et les tests sur plusieurs plateformes.

**Plateformes**

- **Steam (1re sortie)** : intégration via GodotSteam (lobbies, invitations d'amis, relais réseau, succès, Workshop pour partager les mods). On développe avec l'App ID de test 480, et on ne paie les 100 $ de Steam Direct que si la démo gratuite sur itch.io a de bons retours.
- **Android puis autres plateformes** : même jeu, interface adaptée au tactile, budget graphique plus bas. Les mods y passent par un dossier ou un téléchargement en jeu, puisque le Workshop n'existe que sur Steam.
- **Couche réseau abstraite** : le jeu parle à une interface « en ligne » unique (créer un lobby, rejoindre, envoyer un message), branchée sur Steam ou sur un service multiplateforme. Sans elle, chaque nouvelle plateforme demanderait de réécrire le réseau.
- **Crossplay** : pour que Steam et Android jouent ensemble, il faut un service commun. Deux candidats : **Epic Online Services** (gratuit, comptes, lobbies, matchmaking, relais) ou **Nakama** (open source, auto-hébergé sur un petit serveur, plus de contrôle). À trancher au moment du PvP, après un petit test des deux.

| Plateforme bonus | Difficulté | Contraintes |
| --- | --- | --- |
| Linux et Steam Deck | Faible | Godot exporte vers Linux nativement ; GitHub Actions peut construire la build ; vérifier les contrôles manette et la lisibilité sur l'écran du Deck. |
| macOS | Moyenne | Export Godot natif, mais pour distribuer il faut signer et faire certifier (notariser) l'application par Apple, ce qui demande le compte Apple Developer. GitHub Actions propose des machines Mac pour compiler sans en acheter un. |
| iOS (iPhone, iPad) | Haute | Un Mac est nécessaire pour compiler (machine Mac de GitHub Actions possible) ; compte Apple Developer 99 $/an ; validation de l'App Store ; règles Apple sur les mods et le contenu téléchargé plus strictes qu'Android. |

Ordre conseillé : Windows, puis Linux/Steam Deck dès la sortie Steam (presque gratuit), Android, puis macOS et iOS ensemble puisqu'ils partagent le même compte Apple.

**Social**

| Fonction | Ce qu'elle fait | Difficulté |
| --- | --- | --- |
| Lobby | Salle d'attente avant la partie : choix du héros, équipe visible, bouton « prêt », l'hôte lance | Moyenne |
| Regroupement | Inviter des amis, rejoindre une partie ouverte, reprendre la sauvegarde partagée avec le même groupe | Moyenne |
| Matchmaking | Trouver des joueurs selon des critères : style de jeu (exploration, min-max, histoire), alignement, progression (zone ou étage atteint), langue ; et niveau d'équipe pour le PvP | Moyenne avec un service, haute sans |
| Chat texte en jeu | Canal du groupe et du lobby, pas de vocal ; messages rapides prédéfinis traduits automatiquement pour jouer entre langues | Moyenne |
| Modération | Filtre de mots, signalement d'un joueur, blocage (on ne voit plus ses messages et on ne tombe plus avec lui), coupure du chat dans les options | Moyenne, mais obligatoire |

La modération n'est pas un bonus : les magasins (Google Play en particulier) exigent signalement et blocage dès qu'il y a du chat entre joueurs. Les mineurs sont un cas à prévoir (chat coupé par défaut sous un certain âge).

**Coûts (estimations)** : Steam Direct 100 $ une fois ; Google Play environ 25 $ une fois ; Epic Online Services gratuit ; Nakama auto-hébergé environ 5 à 20 €/mois au début ; le chat et le matchmaking passent par ces mêmes services, sans coût à part.

**Ordre** : couche réseau abstraite dès la pré-production (vide, juste l'interface) ; Steam et lobby d'amis avec le PvP ; matchmaking à critères et chat avec la coop ; Android et crossplay ensuite.

## Tests joueurs, légal, communauté et budget

Ce sont les tâches qui ne sont pas du jeu mais qui bloquent une sortie si on les oublie. Chacune a sa phase.

**Tests avec de vrais joueurs (playtests)**

| Phase | Qui teste | Combien | Ce qu'on mesure |
| --- | --- | --- | --- |
| Pré-production | jonathan | À chaque build | Le combat gris est-il amusant ? |
| Vertical slice | 3 à 5 proches qui ne connaissent pas le jeu | Une session chacun, observée sans aider | Où ils bloquent, ce qu'ils comprennent seuls, temps pour finir |
| Production | 10 à 20 joueurs du Discord | Une fois par jalon | Questionnaire court + enregistrement de la partie (avec accord) |
| Démo publique | Tout le monde (itch.io, Steam Next Fest) | Une fois | Avis, listes de souhaits gagnées, statistiques anonymes d'abandon |
| Alpha / beta | 30 à 100 testeurs (clés Steam) | Continu | Bugs, équilibrage, tests multijoueur à plusieurs |

Règle : on n'explique rien pendant un test. Ce qu'il faut expliquer est un défaut du jeu.

**Légal**

- **Titre libre** : avant d'en choisir un définitivement, chercher le nom sur Steam, Google Play, l'App Store et les bases de marques (INPI pour la France, EUIPO pour l'Europe). Dépôt de marque seulement si le jeu décolle.
- **Registre des licences** : un fichier `LICENCES.md` dans le dépôt, une ligne par asset (nom, source, lien, licence, auteur à créditer). Il alimente l'écran de crédits. Aucun asset n'entre dans le jeu sans sa ligne.
- **RGPD** (dès qu'il y a comptes, chat ou statistiques) : politique de confidentialité, collecter le minimum, permettre de supprimer son compte et ses données, accord parental sous 15 ans en France pour les données. Les services en ligne choisis (Steam, Epic, Nakama) doivent être listés comme sous-traitants.
- **Classification d'âge** : questionnaire IARC (gratuit, il donne PEGI pour l'Europe) demandé par Google Play et utile partout ; déclarer le chat entre joueurs et l'ambiance sombre façon Warhammer. À faire avant la démo publique.
- **Mods** : conditions d'utilisation qui interdisent les contenus illégaux et permettent de retirer un mod signalé.

**Communauté**

- **Discord** ouvert à la vertical slice : salons annonces, retours, bugs, mods. Il sert aussi de réserve de testeurs.
- **Page Steam** ouverte seulement après de bons retours sur la démo itch.io (d'ici là, la page itch.io gratuite joue ce rôle) : les listes de souhaits s'accumulent pendant toute la production et décident de la visibilité au lancement.
- **Journal de développement** régulier (une courte vidéo ou une image par jalon) sur Discord et les réseaux.
- **Steam Next Fest** avec la démo, quelques mois avant la sortie.

**Budget (estimations)**

| Poste | Coût | Quand |
| --- | --- | --- |
| Godot, assets CC0, VRoid, GitHub, Discord | 0 € | Déjà |
| Démo et versions de test sur itch.io (Windows, Linux, Android en APK) | 0 € | Vertical slice |
| Coop entre amis en pair-à-pair, Epic Online Services | 0 € | Multijoueur |
| Page web gratuite (itch.io ou GitHub Pages) | 0 € | Vertical slice |
| *Plus tard, si bons retours :* Steam Direct | 100 $ une fois | Quand la démo itch.io a de bons retours |
| *Plus tard :* Google Play | Environ 25 $ une fois | Version Android en magasin |
| *Plus tard :* Apple Developer (macOS + iOS) | 99 $ par an | Version Apple |
| *Plus tard :* serveur (Nakama ou PvP classé) | Environ 5 à 20 € par mois | Si la communauté le demande |
| *Plus tard :* musique originale, assets payants, nom de domaine | Variable | Si le projet décolle |

**Pour l'instant, tout est à 0 €.** La démo sort gratuitement sur itch.io et sert de test : si les retours sont bons (avis, joueurs qui finissent, demandes de suite), on débloque les dépenses dans l'ordre du tableau, en commençant par Steam. Le code est écrit dès maintenant pour que Steam, Android en magasin ou Apple se branchent plus tard sans rien réécrire.

## Leçons des indés qui l'ont fait

Le message commun : les petites équipes réussissent en verrouillant le périmètre et en choisissant des outils qui font gagner du temps ; elles souffrent quand le contenu gonfle ou quand elles annoncent des dates trop tôt.

| Jeu | Équipe | Ce qui s'est passé | Ce qu'on en retient |
| --- | --- | --- | --- |
| [Cassette Beasts](https://godotengine.org/article/godot-showcase-cassette-beasts/) | 2 personnes, Godot | Un RPG à monde ouvert de plus de 30 h ; Godot choisi après des prototypes et plugins d'éditeur pour la vitesse de travail ; quelques soucis de performance corrigés à la main ; jeu révélé avant d'avoir un éditeur. | Godot tient la route pour notre genre. Investir dans les outils d'éditeur tôt. Ne pas annoncer de date avant que la build finale soit verrouillée. |
| [Coromon](https://www.digitaltq.com/coromon-interview-future-developers) | 2 fondateurs, commencé en 2014 | Semaines de 70 à 80 h avant la sortie, fin d'histoire précipitée, contenu de fin de jeu coupé ; une dizaine de versions du prologue, aucun sprite d'origine conservé. | Le début du jeu sera réécrit plusieurs fois : c'est normal, le faire dans le slice. Garder une marge en fin de production pour ne pas couper la fin. |
| [Temtem](https://www.shacknews.com/article/132158/temtem-1-release-interview-early-access-switch) | Équipe en croissance, accès anticipé de plusieurs années | Périmètre bien plus grand que prévu, mécaniques changées par les retours ; le PDG dit ensuite qu'une île et ses créatures coûtent trop cher pour continuer à ce rythme ([GamesRadar](https://www.gamesradar.com/temtem-ceo-says-the-mmos-audience-expects-infinite-content-even-though-it-is-not-feasible-to-continue-big-updates-at-all-so-the-devs-making-a-new-game-instead)). | Mesurer le coût réel d'une zone + ses créatures pendant le slice. Rester un jeu solo, pas un service en ligne. Prudence sur les dates. |
| [Sea of Stars](https://www.rpgsite.net/interview/14807-developer-debrief-chatting-with-the-mind-behind-sea-of-stars) | Sabotage Studio | Donjons volontairement un peu plus courts ; plafonds d'argent et boucles de ressources serrées pour que chaque système ait une raison d'exister. Le studio ne fixe sa date qu'une fois « la forme » du jeu apparue ([Game Informer](https://gameinformer.com/interview/2025/07/30/sea-of-stars-was-seven-times-more-successful-than-anticipated-and-more-from)). | Chaque système (jobs, éléments, fusion, alignement) doit nourrir les autres. On chiffre le planning après le slice, pas avant. |

Côté méthode, deux idées reviennent : la pré-production sert à **valider le plaisir par des prototypes** et figer les pipelines, car changer de pipeline en production coûte beaucoup plus cher ([Game Developer](https://www.gamedeveloper.com/game-platforms/what-you-should-take-out-of-pre-production)) ; et le slice sert à **connaître la valeur d'une fonction pour ajuster le plan** ([Clinton Keith](https://gamedeveloper.com/design/why-we-should-stop-saying-vertical-slices-)).

## Risques et parades

Le risque numéro un est le périmètre : 21 créatures × éveils × 15 formes élémentaires × 3 alignements, c'est des centaines de variantes à dessiner et équilibrer.

| Risque | Probabilité | Parade |
| --- | --- | --- |
| Explosion du contenu (formes, évolutions, jobs) | Haute | Les formes partagent un modèle de base + couleurs/accessoires/effets ; la 1.0 vise une région et environ 60 créatures ; le reste en mises à jour ou par les mods. |
| Le combat à 8 est confus ou lent | Moyenne | Prototype gris en pré-prod, mesurer la durée d'un tour ; vitesse ×2 et combat auto dès le départ. |
| Équilibrage impossible vu le min-maxing | Haute | Formules en données, simulateur de 1 000 combats, tests automatiques sur les formules. |
| Assets gratuits incohérents entre eux | Moyenne | Guide des assets avec palette, shader toon commun et scène de contrôle ; peu de sources différentes. |
| Licence d'un asset incompatible avec une vente | Moyenne | N'utiliser que CC0 ou licences commerciales claires, listées avec lien dans le guide des assets. |
| Format de mod qui casse à chaque version | Moyenne | Numéro de version dans chaque mod, gel des formats en alpha, guide public seulement en beta. |
| Performance Godot (3D + 8 combattants + Android) | Moyenne | Budget polygones par type, mesure d'images/s à chaque jalon ; Android traité après la version Windows. |
| Perte de motivation sur un projet long | Moyenne | Une build jouable toutes les 4 à 6 semaines ; démo publique tôt pour avoir des retours réels. |

## Audit face aux meilleurs RPG (novembre 2026)

Audit validé par jonathan le 30 novembre 2026 (page « Pacte de Cendre face aux grands RPG »). Règle ferme : la difficulté de base ne baisse jamais ; le confort oui, la facilité non.

**Dans la démo, par lots :** IA des ennemis par profils et coups chargés des gardiens ; simulateur sur les 7 étages et XP réduite selon l'écart de niveau ; Contraintes du Pacte et succès ; pouvoirs de terrain des 7 éléments et une énigme par étage ; traits individuels des créatures ; la Tour réveillée (fin de partie : étages +2 rangs, Échos des gardiens, Fosse sans fond, super-boss secret) ; Foyer minimal à Souchebrune, cris des animaux, confort (copies de secours, ×4, répéter le tour).

**Plus tard (vision) :**
- Fin de partie : nouvelles zones du réveil, New Game+ « Le Pacte renouvelé ».
- Mode Récit plus doux, jamais par défaut, seulement après le contenu dur, sans Échos ni succès de défi.
- Montures : nage, planage, escalade ; véhicules (barge, esquif volant) dans le Dehors.
- Le Foyer complet : pièces, meubles libres, mods, maison partagée en coopération.
- Techniques à deux héros ; approche des bêtes hors combat ; transmission de compétences ; Voies secrètes par région.
- Actions sur les PNJ selon la Voie ; jeu de cartes des créatures ; liens entre Appelés.
- Bande-son originale avec un leitmotiv.

## Sources

- [Godot Showcase : Cassette Beasts](https://godotengine.org/article/godot-showcase-cassette-beasts/) (Godot, 2023)
- [Coromon : interview TRAGSoft](https://www.digitaltq.com/coromon-interview-future-developers) (DigitalTQ, 2022)
- [Temtem : interview à la sortie 1.0](https://www.shacknews.com/article/132158/temtem-1-release-interview-early-access-switch) (Shacknews, 2022)
- [Temtem : le coût du contenu selon le PDG de Crema](https://www.gamesradar.com/temtem-ceo-says-the-mmos-audience-expects-infinite-content-even-though-it-is-not-feasible-to-continue-big-updates-at-all-so-the-devs-making-a-new-game-instead) (GamesRadar, 2024)
- [Sea of Stars : Developer Debrief](https://www.rpgsite.net/interview/14807-developer-debrief-chatting-with-the-mind-behind-sea-of-stars) (RPG Site, 2023)
- [Sea of Stars : interview Sabotage](https://gameinformer.com/interview/2025/07/30/sea-of-stars-was-seven-times-more-successful-than-anticipated-and-more-from) (Game Informer, 2025)
- [What you should take out of pre-production](https://www.gamedeveloper.com/game-platforms/what-you-should-take-out-of-pre-production) (Game Developer, 2022)
- [Why we should stop saying vertical slices](https://gamedeveloper.com/design/why-we-should-stop-saying-vertical-slices-) (Clinton Keith, Game Developer, 2011)
- [Pre-Production? Alpha? What?](https://dougpennant.substack.com/p/pre-production-alpha-what) (Doug Pennant, 2026) : définitions des phases jusqu'à la sortie
- [GDC 2026 : six mois pour une démo jouable (Aelwater)](https://schedule.gdconf.com/session/six-months-to-a-playable-demo-building-aelwater-as-indie-devs-presented-by-yeariver/917020) : 2 personnes, démo + slice en 6 mois
- [Heat Signature : gérer le changement de périmètre](https://gamedeveloper.com/production/video-how-tom-francis-dealt-with-scope-change-while-making-i-heat-signature-i-) (GDC 2018) : le jeu a pris trois fois plus de temps que le précédent
