<!-- Source : fichier du projet ressources-3d.html -->

Projet RPG · Godot 4 · budget 0 €

# Ressources 3D gratuites pour notre RPG

Une sélection de modèles, animations, décors et interface utilisables dans Godot 4, avec une licence qui permet de les modifier et de vendre le jeu. Le style visé est anime aux proportions normales. La plupart des packs gratuits sont en low-poly « mignon », donc la sélection mise sur un outil de personnages anime pour les humains et sur un shader toon commun pour harmoniser le reste.

CC0 domaine public, tout permis Gratuit sous conditions commercial OK, règles à respecter À vérifier licence au cas par cas Style anime **●●●** bon · **●○○** à retravailler

## La recette recommandée

1.  **Héros et PNJ humains :** créés dans VRoid Studio (curseurs, pas de modélisation), importés dans Godot avec l'extension VRM.
2.  **Animations :** Universal Animation Library 1 et 2 de Quaternius (CC0), complétées par Mixamo.
3.  **Créatures :** monstres Quaternius retouchés dans Blender (couleurs, cornes, ailes, proportions) en attendant nos propres designs.
4.  **Décors :** Stylized Nature MegaKit (Quaternius) pour la nature, Kenney et KayKit pour villages et donjons, Poly Haven pour ciels et textures.
5.  **Interface :** packs UI de Kenney (CC0), recolorés à notre charte.
6.  **Liant visuel :** un shader toon maison (ombres en aplats + contour) appliqué à tout, pour que des packs d'origines différentes aient l'air du même jeu.

1

## Personnages humains

Le point le plus important pour le style anime. Les packs CC0 sont tous low-poly, donc VRoid passe devant.

### [VRoid Studio](https://vroid.com/en/studio) (pixiv)

Choix n°1Gratuit sous conditionsStyle **●●●**

Logiciel gratuit qui crée des personnages anime aux proportions normales avec des curseurs (visage, cheveux, tenue), déjà riggés et avec expressions faciales. Export VRM, que Godot lit via l'extension ci-dessous.

Licence ([règles officielles](https://vroid.com/en/studio/guidelines)) : usage commercial et modification autorisés, y compris dans un jeu, pas de crédit obligatoire. Interdit : intégrer un éditeur de personnages basé sur VRoid dans le jeu. Vérifier les items de la boutique qui ont leur propre licence. Les modèles de base ne sont pas CC0 mais restent utilisables.

### [VRM Importer & MToon Shader](https://github.com/V-Sekai/godot-vrm) pour Godot

Indispensable avec VRoidOpen source (MIT)

Extension gratuite (aussi dans la [bibliothèque d'assets Godot](https://godotengine.org/asset-library/asset/2031)) qui importe les fichiers VRM avec leur shader anime MToon. C'est ce qui relie VRoid à Godot 4.

### [Modèles VRoid CC0](https://opengameart.org/content/vroid-studio-cc0-models) (OpenGameArt)

CC0Style **●●●**

Quelques personnages VRoid déjà faits et mis en CC0. Utiles comme PNJ de départ ou pour tester l'import sans rien créer.

### [Universal Base Characters](https://quaternius.com/packs/universalbasecharacters.html) + [Outfits Fantasy](https://quaternius.com/packs/modularcharacteroutfitsfantasy.html) (Quaternius)

CC0Style **●●○**

Corps humains aux proportions réalistes et tenues fantasy modulaires, sur le même squelette que les animations Quaternius. Visages simples : bon plan B pour la foule et les PNJ secondaires, avec le shader toon.

### [KayKit Adventurers](https://kaylousberg.itch.io/kaykit-adventurers) (Kay Lousberg)

CC0Style **●○○**

Guerrier, mage, voleur, etc., riggés et animés, prêts pour Godot. Proportions chibi, donc à garder seulement comme personnages provisoires pour prototyper les combats.

2

## Animations

Marche, course, attaque, sort, coup reçu, victoire : la base d'un combat au tour par tour.

### [Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html) et [UAL 2](https://quaternius.com/packs/universalanimationlibrary2.html) (Quaternius)

Choix n°1CC0

Plus de 250 animations au total sur un squelette humanoïde standard, pensées pour Godot, Unity et Unreal (aussi sur la [boutique Godot](https://store.godotengine.org/asset/quaternius/universal-animation-library/)). Godot sait les transférer sur un personnage VRoid grâce au « retargeting » humanoïde.

### [Mixamo](https://www.mixamo.com) (Adobe)

Gratuit sous conditions

Des milliers d'animations motion capture, export FBX. Pour les gestes qui manquent (danses, sorts spectaculaires).

Licence ([FAQ Adobe](https://community.adobe.com/t5/mixamo-discussions/mixamo-faq-licensing-royalties-ownership-eula-and-tos/td-p/13234775)) : gratuit et sans redevance dans un jeu commercial, mais compte Adobe requis et interdiction de redistribuer les fichiers bruts. On ne les mettra donc pas tels quels dans un dépôt public.

### [KayKit Character Animations](https://kaylousberg.itch.io/kaykit-character-animations)

CC0

Animations pour les personnages KayKit. Utile seulement si on prototype avec eux.

3

## Créatures à capturer

Aucune source gratuite ne fournit des créatures au niveau d'un jeu de capture. On part de bases qu'on retouche.

### [Ultimate Monsters](https://quaternius.com) (Quaternius)

Choix n°1CC0Style **●●○**

Une cinquantaine de monstres riggés et animés (marche, attaque, mort…), formes rondes et lisibles. Bonne base pour des créatures : on change couleurs, cornes, queues, yeux dans Blender pour en faire des espèces originales et des évolutions.

### [Lowpoly Animated Monsters](https://quaternius.itch.io/lowpoly-animated-monsters) (Quaternius)

CC0Style **●○○**

Pack plus ancien et plus simple. Pour des ennemis communs ou des formes de base.

### [Poly Pizza](https://poly.pizza) et [Sketchfab (filtre CC0 / CC-BY)](https://sketchfab.com/search?features=downloadable&licenses=322a749bcfa841b29dff1e8a1bb74b0b&licenses=7c23a1ba438d4306920229c12afcb5f9&type=models)

À vérifierStyle **●●○**

Énormes catalogues avec des animaux et monstres variés. La licence change d'un modèle à l'autre : CC0 sans souci, CC-BY demande de citer l'auteur dans les crédits. On évite tout le reste.

4

## Décors : nature, villages, donjons

### [Stylized Nature MegaKit](https://quaternius.com/packs/stylizednaturemegakit.html) (Quaternius)

Choix n°1CC0Style **●●●**

Arbres, rochers, herbes, fleurs, chemins au rendu stylisé et coloré, qui colle bien à une ambiance anime. Disponible aussi sur la [boutique Godot](https://store.godotengine.org/asset/quaternius/stylized-nature-megakit/).

### [Kenney](https://kenney.nl/assets) (Fantasy Town Kit, Nature Kit…)

CC0Style **●○○**

Maisons, remparts, ponts, marchés en kits modulaires. Très propres mais très simples : parfaits pour poser la carte d'un village, à enrichir ensuite.

### [KayKit](https://kaylousberg.itch.io/kaykit) (Dungeon, Medieval, Forest…)

CC0Style **●●○**

Kits de donjons, villages médiévaux et forêts avec une palette chaude. Nombreux packs déjà au format Godot.

### [Poly Haven](https://polyhaven.com)

CC0

Ciels HDRI, textures de sol, pierre et bois, quelques modèles réalistes. Surtout utile pour le ciel et l'éclairage, qui font beaucoup pour l'aspect « plus beau que FF3 ».

5

## Interface et effets

### [UI Pack + RPG Extension](https://opengameart.org/content/ui-pack-rpg-extension) et [Fantasy UI Borders](https://kenney-assets.itch.io/fantasy-ui-borders) (Kenney)

Choix n°1CC0

Cadres de fenêtres, boutons, barres de vie, icônes. De quoi monter des menus de combat et d'équipe façon JRPG, recolorés à notre style.

### [Kenney Particle Pack](https://kenney.nl/assets) et icônes

CC0

Textures de particules (feu, étincelles, fumée, magie) pour les sorts et les attaques des créatures.

Ce qui manque

## Les manques à combler

Ce qu'aucune source gratuite ne couvre bien, et comment on peut s'en sortir.

### Des créatures originales et vraiment « anime »

Le plus gros manque. Les monstres gratuits sont mignons mais génériques. Solution : retoucher les bases Quaternius dans Blender (je peux scripter une partie des modifications), puis plus tard commander ou générer quelques designs phares pour les créatures emblématiques.

### Les jobs visibles sur les personnages

VRoid propose des tenues génériques. Pour qu'un mage, un chevalier ou un dresseur se reconnaissent, il faudra des tenues et armes dédiées : textures VRoid personnalisées et accessoires pris dans les packs fantasy Quaternius et KayKit.

### Les animations propres au jeu

Lancer une capsule de capture, invoquer une créature, changer de job : aucune bibliothèque ne les a. On les assemblera à partir d'animations existantes (lancer, sort) plus des effets visuels.

### Une cohérence visuelle entre packs

Mélanger VRoid, Quaternius et Kenney donne un patchwork si on ne fait rien. Le shader toon commun, une palette de couleurs fixée et un éclairage unique règlent l'essentiel.

### Deux comptes à créer de ton côté

VRoid Studio s'installe sur ton PC (gratuit, sur Steam ou le site de pixiv) et Mixamo demande un compte Adobe gratuit. Je ne peux pas les utiliser à ta place, mais je te guiderai pas à pas.

**Prochaine étape proposée :** une petite scène de test dans Godot avec un héros VRoid, les animations Quaternius, un bout de forêt du Nature MegaKit et le shader toon, pour juger le rendu avant de télécharger plus.

Licences vérifiées le 28 novembre 2026 sur les pages officielles. Avant de publier le jeu, on garde un fichier de crédits qui liste chaque pack et sa licence.
