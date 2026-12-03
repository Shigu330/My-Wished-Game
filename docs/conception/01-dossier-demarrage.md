<!-- Source : https://claude.ai/artifact/GpoEaa8P5LkgmCUhZDQf6e (exporté le 28 novembre 2026) -->

# Dossier de démarrage du RPG

Nov 28, 2026 · @jonathan

## Tes choix en bref

On part sur un RPG 3D style anime sous Godot 4, sur Windows d'abord puis Android, avec 0 € de budget et une première démo courte en tranche verticale.

| Sujet | Ton choix |
| --- | --- |
| Moteur | Godot 4, code en GDScript écrit par Claude |
| Style | Anime, proportions normales, décors fantasy sombres type Warhammer médiéval |
| Ressources | Modèles gratuits retouchés (VRoid pour les héros, Quaternius, KayKit, Kenney) |
| Caméra et monde | Vue de dessus inclinée, zones reliées, 8 régions à emblèmes |
| Équipe | Groupe de 4 héros, chacun avec sa créature liée |
| Combat | Tour par tour avec ordre des tours affiché, arène séparée, ennemis visibles |
| Taille de départ | Démo de 30 à 60 min, 4 jobs, 10 à 15 créatures |
| Travail | Plus de 12 h par semaine, rythme irrégulier, Claude avance et tu relis |
| Code | Git en ligne de commande, dépôt privé, Claude pousse directement |
| Suivi | Ce document + une liste de tâches |

Point d'attention : tu veux beaucoup de contenu annexe (arène, artisanat, quêtes, secrets) et 8 régions. Tout ça reste au plan, mais la démo n'en contiendra qu'un échantillon.

## Installation

Tout est gratuit et s'installe en une heure environ sur ton PC Windows. Ta carte NVIDIA et tes 32 Go de RAM suffisent largement.

- [ ] **Godot 4** : télécharge la dernière version stable sur [godotengine.org](https://godotengine.org/download/windows/), édition standard (pas la version .NET). Pas d'installation : dézippe dans `C:\Outils\Godot` et lance l'exécutable.
- [ ] **Blender** : sur [blender.org](https://www.blender.org/download/), pour retoucher les modèles (couleurs, cornes, ailes).
- [ ] **VRoid Studio** : sur [vroid.com](https://vroid.com/en/studio) ou Steam, pour créer les 4 héros avec des curseurs.
- [ ] **Git LFS** : tu as déjà Git. Lance `git lfs install` une fois. Il garde les gros fichiers 3D sans alourdir le dépôt.
- [ ] **Récupérer le dépôt** : `git clone https://github.com/Shigu330/My-Wished-Game.git` dans `C:\Projets`.
- [ ] **VS Code** (déjà installé) : ajoute l'extension « godot-tools » pour lire le GDScript avec la coloration.
- [ ] **Plus tard, pour Android** : le modèle d'export Android de Godot et un JDK. On le fera quand la démo tournera sur PC.

De mon côté, je prépare dans le dépôt la structure du projet Godot, le fichier `.gitignore`, la configuration Git LFS et l'extension VRM pour importer les héros VRoid.

## Plan par étapes

On construit la démo en 6 étapes, chacune jouable à la fin. Pas de dates fixes vu ton rythme irrégulier : on passe à l'étape suivante quand tu valides la précédente.

1. **Socle et scène test** : projet Godot dans le dépôt, un héros VRoid qui marche dans un bout de forêt avec le shader toon. On juge le rendu avant de télécharger plus.
2. **Exploration** : caméra inclinée, un village et une route, dialogues avec des PNJ, changement de zone, sauvegarde automatique.
3. **Combat de base** : arène, 4 héros contre des ennemis, ordre des tours affiché, formation avant / arrière, attaques, sorts, statuts.
4. **Créatures liées** : chaque héros a sa créature en combat, capture de créatures sauvages, gain de niveau et première évolution.
5. **Jobs et fusion** : 4 jobs (tank, soigneur, dégâts, soutien), changement libre hors combat, compétence gardée en changeant, première fusion héros + créature.
6. **Boucle complète** : village, route, donjon, gardien qui donne le premier emblème, retour au village. C'est la démo.

Après la démo : les 7 autres régions, puis les contenus annexes (encyclopédie, arène, artisanat, quêtes, boss optionnels, secrets).

## Conception du jeu (version 0)

Le cœur du jeu : un groupe de 4 héros, chacun lié à une créature qui évolue selon le job et les choix du joueur, et qui peut fusionner avec lui en combat.

### Univers

- **Cadre** : fantasy avec technologie ancienne (cristaux, machines oubliées), ambiance médiévale sombre façon Warhammer fantasy, ton épique.
- **Menace** : un empire qui conquiert le monde région après région.
- **Thèmes** : nature, destin, pouvoir, découverte, rivalité, mémoire.
- **Liberté** : maximale (5 sur 5). Les choix du joueur changent l'histoire et l'alignement du groupe.
- **Rival** : revient tout au long du jeu et évolue (allié, ennemi, retournement).
- **Inspirations de sensations** : Eragon (lien avec une créature), Shangri-La Frontier et The Exiled Heavy Knight (optimiser ses builds). Noms, personnages et visuels restent 100 % originaux.

### Héros et créatures liées

- Chaque héros a **une créature liée** qui combat à ses côtés. On peut aussi capturer, élever (œufs), recevoir ou échanger d'autres créatures.
- La créature **évolue par niveau**, et la branche d'évolution dépend du chemin choisi. Objectif : en faire une « machine de guerre » à l'image de ton style.
- Les créatures **apprennent aussi des rôles** selon ce qu'on fait avec elles. Une créature peut avoir un rôle différent de son héros : une équipe sans héros tank peut tenir avec une créature tank.
- Démo : 10 à 15 créatures, 7 éléments (Feu, Vent, Foudre, Eau, Flore, Terre, Faune), voir la Boussole des éléments plus bas.

### Jobs et rôles

- 4 rôles de base : **tank**, **soigneur**, **dégâts**, **soutien**. Les jobs de la démo en découlent : protecteur, soigneur, guerrier ou mage offensif, barde. Voleur et alchimiste viendront ensuite.
- Changement de job libre hors combat. On garde une compétence apprise en changeant, pour créer des combinaisons.

### Combat

- Arène séparée, ennemis visibles sur la carte (pas de rencontres aléatoires envahissantes).
- Tour par tour avec l'ordre des prochains tours affiché.
- **Formation** : le tank devant prend les coups. Certaines attaques passent derrière lui, avec des limites.
- Statuts : poison, sommeil, paralysie, confusion, silence. Difficulté normale, défaite = retour au dernier lieu de soin.
- Duels fréquents contre d'autres dresseurs et aventuriers.

### Fusion héros + créature

La fusion change le style de combat selon le couple rôle du héros / rôle de la créature. Tes trois exemples, à compléter :

| Héros | Créature | Effet de la fusion |
| --- | --- | --- |
| Dégâts | Dégâts | Dégâts énormes |
| Dégâts | Soigneur | Attaques qui drainent la vie |
| Soigneur | Dégâts | Soin de groupe proportionnel aux dégâts infligés |
| Tank | Tank | À définir |
| Soutien | Soutien | À définir |

### Monde et progression

- Une tour de 7 étages (voir « La tour » plus bas) : chaque étage est une région avec son gardien d'escalier. Montée et descente libres une fois l'escalier ouvert.
- Nouvelles zones ouvertes par les capacités des créatures et des jobs, les véhicules, les objets clés et l'histoire.
- Déplacements : à pied, sur une créature, en bateau, en engin volant, téléportation.
- À éviter absolument : le grind sans raison et les rencontres trop fréquentes qui ne font pas progresser.

## Décisions du 28 novembre

| Sujet | Décision |
| --- | --- |
| Titre | À choisir parmi les propositions ci-dessous |
| Combattants | 8 sur le terrain : 4 héros + leurs 4 créatures. Au début les créatures sont plus fragiles que leurs maîtres, la tendance s'inverse au fil des évolutions |
| Fusion | Une jauge qui se remplit pendant le combat |
| Alignement | Chaos, neutre ou bon, avec des nuances, dans l'esprit Warhammer |
| Créature de départ | Chaque héros a un spécimen de base neutre qui évolue entièrement selon les compétences apprises |
| Langue | Français en priorité, multilingue prévu dès la base |

### Évolution par compétences

Le système complet est dans la [Boussole des éléments](https://claude.ai/artifact/SFpGTDBeXxNLpjTpQYd7wT). C'est la référence pour l'équilibrage.

- **7 éléments** sur un cercle : Feu, Vent, Foudre en haut (ciel, offensif), Eau, Flore, Terre en bas (sol, résistant), Faune au centre, voisine de tous. Pas de Glace, de Lumière ni d'Ombre.
- **Trois relations** : domine (×1,5), ne prend pas (×0,5), nourrit (l'attaque soigne la cible et renforce sa prochaine action).
- **Plusieurs éléments** : les résistances de la cible s'additionnent en points. Plus une créature mélange d'éléments, moins elle a de vraies faiblesses.
- **Évolution** : chaque créature naît Neutre, et chaque compétence apprise la pousse vers un élément. Deux éléments voisins donnent une forme Alliée (+15 %), deux éléments opposés une forme Équilibrée (−20 %, mais elle couvre ses faiblesses). Chaque paire d'éléments a sa forme et son apparence (Orage, Magma, Marais…).
- **Héros** : spécialistes d'un seul élément, avec un bonus dans l'élément de leur créature liée.
- **Combinaisons** : deux éléments sur la même cible déclenchent une réaction (Brasier, Vapeur, Électrocution…). Six d'entre elles sont prévues pour la démo.

### Propositions de titre

- **Pacte de Cendre** (ma préférence) : le lien héros-créature dans un monde ravagé par l'empire.
- **Les Emblèmes du Monde Brisé** : met en avant les 8 régions à libérer.
- **Cristal et Serment** : la technologie ancienne et la promesse entre maître et créature.
- **Sang Lié** : plus sombre, proche de l'ambiance Warhammer.

## Indispensables et outils de développement

La liste de tout ce qu'un jeu complet doit avoir à côté du gameplay, classée par priorité. La priorité 1 se pose maintenant, parce que les créatures, les jobs et les mods vont s'y brancher.

### Déjà en place

- Sauvegarde automatique (un emplacement) et reprise au lancement.
- Passages entre zones, dialogues.
- Données de combat en fichiers JSON (éléments, compétences, combattants, groupes) et chargement de mods depuis un dossier `mods/`. Mode d'emploi : `docs/MODDING.md` dans le dépôt.

### Priorité 1 : fondations à poser maintenant

- **Console de commandes** (touche ²) : aide, historique, autocomplétion. Chaque système y ajoute ses commandes, les mods aussi.
- **Mode triche / développeur**, par la console et par un petit menu : invincibilité (god mode), gagner ou perdre un combat, tuer les ennemis, ajouter de l'argent et des objets, modifier stats et niveau des héros et créatures, donner une créature, se téléporter dans une zone, accélérer le jeu (×2, ×4), couper les rencontres. Coupé par défaut dans la version publique, activable par une option.
- **Éditeur de données en jeu** : parcourir et modifier compétences, combattants, éléments et groupes, appliquer tout de suite, puis enregistrer le résultat comme un mod.
- **Infos de debug** (F3) : images par seconde, zone, position, état du combat, mods chargés.
- **Journal et erreurs** : tout est écrit dans un fichier de log, et une erreur grave laisse un rapport lisible.
- **Réglages centralisés** dans un fichier de configuration, base de tous les menus d'options.
- **État de partie unique** : argent, inventaire, équipe, créatures, choix d'histoire, sauvegardés ensemble avec un numéro de version.

### Priorité 2 : avant la première démo jouable

- Menu principal : nouvelle partie, continuer, charger, options, mods, quitter.
- Menu pause : équipe, inventaire, options, sauvegarder, quitter.
- Plusieurs emplacements de sauvegarde, plus l'auto-sauvegarde.
- Options graphiques : plein écran ou fenêtre, résolution, qualité des ombres, anticrénelage, V-Sync, limite d'images.
- Options audio : volume général, musique, effets, voix.
- Contrôles : touches et manette réassignables, sensibilité et inversion de la caméra.
- Options de combat : vitesse des animations, combat automatique, affichage des formules.
- Écran de transition entre zones.
- Gestionnaire de mods en jeu : activer, désactiver, ordre de chargement.

### Priorité 3 : avant la sortie

- Traductions : tous les textes dans des fichiers de langue (français d'abord), mods compris.
- Accessibilité : taille du texte, mode daltonien (icônes d'éléments en plus des couleurs), réduction des tremblements, difficulté réglable.
- Bestiaire : créatures vues, éléments, faiblesses.
- Statistiques de partie et succès.
- Version Android : contrôles tactiles, interface adaptée, performances.
- Crédits et licences des ressources gratuites (obligatoire pour certaines licences).
- Version du jeu affichée, exports Windows puis Android.

### Plus tard

- Nouvelle partie +, mode photo, partage de mods en ligne, sauvegarde dans le cloud.

### Ordre proposé

Je construis la priorité 1 avant l'étape 4 (créatures), dans cet ordre : console, triche, infos de debug et journal, état de partie, éditeur de données. La priorité 2 vient avec la démo de l'étape 6.

## Coop à 4 et PvP (prévu)

Plus tard, quatre joueurs pourront partager une sauvegarde, chacun jouant un héros et faisant ses propres choix. Le jeu est préparé dès maintenant pour que ça ne demande pas de tout réécrire.

### Déjà en place

- Chaque héros a un **contrôleur** (aujourd'hui « local » pour les quatre), ses **propres choix** et son **alignement** (bon, neutre, chaos). Les événements du monde restent communs.
- En combat, **toutes les actions passent par un seul point d'entrée** qui vérifie qu'elles sont permises : bon tour, compétence connue, cible possible. Un joueur distant ne pourra donc pas tricher en envoyant n'importe quoi.
- Le **hasard du combat a une graine connue**, et chaque action est notée. Même graine et mêmes actions donnent exactement le même combat (vérifié). En ligne, les machines n'auront qu'à s'échanger les actions.
- Toutes les commandes de la console passent aussi par un seul point d'entrée, qu'on pourra relayer à l'hôte.
- La sauvegarde est entièrement en JSON et versionnée, donc transmissible.

### À faire au moment du réseau

- Modèle hôte / invités : l'hôte garde la sauvegarde et valide tout, les invités envoient leurs actions.
- Salon : inviter des amis, attribuer un héros à chacun, reprendre un héros si quelqu'un part (l'IA ou l'hôte le joue).
- Choix d'histoire : chacun décide pour son héros ; pour les décisions de groupe, un vote.
- Exploration : chaque joueur voit son héros, les autres suivent ou se déplacent librement dans la zone.
- PvP en arène : la même arène, avec un joueur de chaque côté.
- Triche : coupée en ligne, sauf si l'hôte l'autorise.

## La tour (structure du monde)

Validé le 28 novembre : le jeu se passe dans une tour de 7 étages, un Reliquaire parmi beaucoup d'autres dans le monde. Détail complet sur la page [Le Reliquaire](https://claude.ai/artifact/1Nsz2agD2oHNR3x8TdE4rB).

- **Lore** : la tour n'est pas une prison. C'est un refuge bâti par l'ancienne civilisation contre une catastrophe, et il en existe des dizaines à travers le monde. Les héros sont nés à l'étage 1, comme leurs ancêtres, et prennent les étages du dessus et le Dehors pour des contes. Ce n'est ni un jeu vidéo ni une simulation.
- **L'Empire** : un peuple qui a survécu dehors à la catastrophe, sans tour (décidé par jonathan). Il en veut aux peuples des tours et les chasse pour prendre leurs cœurs de cristal. Dans notre tour, il est entré par le sommet et descend : sa présence grandit à chaque étage.
- **Étages** : 1 Les Racines (Flore, hameau natal), 2 Les Bassins (Eau), 3 La Fracture (Terre), 4 Les Fournaises (Feu), 5 Les Hauts-Vents (Vent), 6 Le Ciel captif (Foudre), 7 Le Faîte (Faune, boss final et Porte du Dehors). Remplace les « 8 régions avec emblème » : chaque étage est une région.
- **Gardiens et alignement** : chaque escalier est gardé par une créature ancienne liée par les bâtisseurs. Après la victoire, chaque héros choisit Libérer (bon), Honorer (neutre, le gardien reste à son poste) ou Absorber (chaos).
- **Gabarit d'un étage** : palier (sauvegarde, téléporteur), hameau, 2 ou 3 zones, poste de l'Empire, passage caché à rouvrir plus tard, Montée vers le gardien. Montée et descente libres une fois l'escalier ouvert.
- **Taille** : démo = une partie de l'étage 1 (30 à 45 min) ; 1.0 = 7 étages compacts, environ 60 créatures, environ 25 h ; le Dehors et ses autres tours = grande extension après la sortie.
- **Coop et PvP** : choix au gardien à la majorité, alignement propre à chaque héros ; la Fosse de l'étage 4 justifie l'arène PvP.
- **Modding** : des tours entières ajoutées par la communauté, ou des « étages oubliés » insérés entre deux étages officiels, au même format de données que le jeu.

Tout est tranché : les tours s'appellent des Reliquaires et chaque tour porte aussi le nom de son peuple (à inventer pour le nôtre) ; 7 étages pour la 1.0 ; Libérer, Honorer ou Absorber au gardien ; vote à la majorité en coop, l'hôte tranche les égalités ; la fin dépend de l'alignement (une tour libérée sort avec les héros, une tour honorée reste un refuge, une tour absorbée reste derrière).

**Scénario validé le 28 novembre** : détail complet sur la page [L'Aube des Aubrins](https://claude.ai/artifact/7M6gtiLzXZM5BKeGoku8kQ).

- Peuple de la tour : les Aubrins, et la tour s'appelle le Reliquaire d'Aube. L'Empire des Cendres (les Restés, capitale Ostrade) vit grâce au cristal volé dans les tours.
- Thème : prendre ou rendre. À l'étage 5, on apprend que les bâtisseurs ont causé la catastrophe en tirant trop de cristal, et qu'ils ont laissé dehors les ancêtres de l'Empire.
- Trois actes : Le plafond (étages 1 à 3), Le ciel intérieur (4 et 5), La Porte (6 et 7). Chaque étage a un dilemme d'histoire Bon, Neutre ou Chaos en plus du gardien.
- Antagonistes : la Légate Ismara Vorn et sa chimère Morne (boss final), Sorin le rival (Appelé d'une tour déjà vidée), plus un ennemi par étage, tous épargnables.
- Les 4 Appelés ont chacun un fil et un temps fort : Aren à l'étage 3, Kael au 4, Sena au 5, Lys au 6. Ils sont écrits pour marcher en Solitaire, en Compagnie ou à plusieurs, avec un épilogue personnel selon la jauge de chaque héros.
- Fins : L'Aube (majorité Libérer), Le Refuge (Honorer), La Couronne de cendre (Absorber), et une fin secrète, La Trêve. Toutes s'ouvrent sur le Dehors.

Décisions du scénario : Sorin n'est pas jouable dans la 1.0 (invité au Faîte seulement) ; Joran, Sorin et la Légate peuvent mourir selon les choix, avec un avertissement avant ; Aren et Sena sont des garçons, Kael et Lys des filles, tous sont adultes, entre 20 et 30 ans ; la révélation de l'étage 5 et la fin secrète La Trêve sont gardées.

### Étage 1 : Les Racines (démo)

Détail complet sur la page [Étage 1 : Les Racines](https://claude.ai/artifact/MfCUu3wsipYHNPTHPheQa4). Proposition du 28 novembre, à valider.

- **Zones** : hameau de Souchebrune, Bois de Cendre (Ysolde, Cercle du Pacte), route marchande (Bastien, patrouille), Poste impérial (sergent éclaireur), Étang aux rainettes, Racine creuse (passage caché), la Montée. Le bois devient gris parce que l'Empire pompe le cristal.
- **Démo d'environ 40 minutes** : Ysolde, puis le Pacte, les premières captures, la route, le Poste, la Montée et la Mère-Racine, et enfin la vue sur l'étage 2.
- **Créatures** : 10 animaux natifs (8 dans la démo). Un sur dix est déjà éveillé dans sa forme Flore.
- **Gardien** : la Mère-Racine (Flore, niveau 8, repousse 5 % par tour), en 3 phases. L'Eau et la Terre la soignent.
- **De 1 à 4 joueurs** : les quatre pierres du Cercle appellent jusqu'à quatre Appelés (Aren, Kael, Lys, Sena), un par joueur. En solo, on commence avec 1 héros et 1 créature. Les Appelés absents sont rencontrés plus tard : au Poste impérial, puis aux étages 2 et 3. Un ami qui rejoint reprend un Appelé. Validé le 28 novembre : au début de la partie, on choisit entre deux modes. En « Solitaire », on reste seul toute l'histoire. En « Compagnie », les Appelés rencontrés rejoignent l'équipe. Le multijoueur, de 1 à 4, marche à tout moment, pour toute l'histoire ou pour quelques séances.
- **Équilibrage** : un « budget de menace » (inspiré de Pathfinder 2e, `donnees/groupes.json` › rencontres) choisit le nombre et le rang des ennemis selon le nombre de paires héros + créature ; un héros seul reçoit un bonus. Les PV des ennemis ne sont pas réduits (arbitrage du 29/11). L'expérience par créature ne change pas.
- **Modèles 3D** : héros et PNJ principaux dans VRoid ; soldats et villageois avec Quaternius Base Characters ; animaux issus de packs gratuits retouchés ; décors avec le Nature MegaKit, Kenney et KayKit. Le seul modèle à créer vraiment est la Mère-Racine.

## Voies (jobs) et arsenal

Validé le 28 novembre (toutes les recommandations acceptées). Détail chiffré complet sur la page [Voies et Arsenal](https://claude.ai/artifact/5uXifYAWM6cYg3fnhNujEC).

- **Les Voies** : 5 de base (Rempart, Lame, Évocateur, Guérisseur, Héraut), 10 avancées, une par paire de Voies de base (Briseur, Sentinelle, Runiste, Porte-Étendard, Lame-sort, Rôdeur, Ascète, Alchimiste, Oracle, Lieur), et 3 Voies du Pacte réservées à un alignement (Porte-Serment, Arpenteur, Dévoreur). 18 pour la 1.0, plus une Voie secrète.
- **Façon FF5** : une Voie principale (stats, compétences, passifs gratuits), une Voie secondaire (ses compétences actives) et des passifs d'autres Voies, avec un budget de 3 à 8 points. Changement libre hors combat. En Solitaire, 2 Voies secondaires.
- **Rangs** : Novice, Initié, Maître, Légende, par la Maîtrise gagnée en combat (60, 240, 720) et le niveau (10, 25, 45). Environ 1 800 de Maîtrise sur une partie : on ne peut pas tout maîtriser.
- **Synergies** : même rôle que la créature, fusion +20 % ; rôles différents, jauge de fusion +15 %. Nouvelles fusions Citadelle (tank + tank) et Chœur (soutien + soutien). Compétences à 3 faces selon l'alignement.
- **Équipement** : 6 emplacements pour un héros, 2 pour une créature. 10 familles d'armes, 3 poids d'armure. Tout se porte, avec 15 % de perte hors de sa Voie. 5 raretés lues par un métal (fer, bronze, argent, or, cristal), 20 affixes avec qualité affichée, panoplies, Reliques des gardiens.
- **Artisanat** : forge +1 à +10 sans échec, remodelage d'un affixe, gravure d'élément, démontage en Poussière de cristal, recettes.
- **Économie** : la monnaie est l'Éclat (fragment de cristal), aucun achat en argent réel. 3 Éclats par niveau d'ennemi vaincu, butin à pourcentages affichés, Persévérance contre la malchance, marchands selon l'alignement, coop avec bourse commune et butin propre à chaque joueur.
- **Démo** : 4 Voies (Rempart, Lame, Guérisseur, Héraut) au rang Novice, environ 20 pièces, raretés Commun à Rare, la Relique Sève-Mère, le marchand de Souchebrune et la forge jusqu'à +3.
- **Ajustements du Pacte validés et reportés dans les Règles du Pacte** : monter de rang par la Maîtrise au lieu des améliorations achetées ; stat à moitié prix si une Voie au rang Initié la compte.
