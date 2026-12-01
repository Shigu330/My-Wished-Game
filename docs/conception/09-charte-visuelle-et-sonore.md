<!-- Source : https://claude.ai/artifact/KfZgNmLrzkd9HQaNnywCva (exporté le 28 novembre 2026) -->

Charte du Reliquaire

*\[Schéma : voir le PDF ou la version HTML\]*

Direction artistique et sonore · v1 validée · 28 novembre 2026

# Charte du Reliquaire

Une seule identité pour l'interface, les décors 3D et le son : la **pierre** des bâtisseurs, le **cristal** qui fait vivre chaque étage, et la couleur de l'**élément** qui dit tout de suite à quoi on a affaire. Tout ce qui est proposé ici est gratuit, avec une licence qui autorise la vente du jeu.

[Principes](#principes)[Palette](#palette)[Éléments](#elements)[Polices](#polices)[Icônes et cadres](#icones)[Écran de combat](#combat)[Menus](#menus)[Dans Godot](#godot)[3D par étage](#trois-d)[Audio](#audio)[Décisions](#questions)

Ce qui guide chaque choix

## Quatre principes

### L'élément d'abord

Chaque compétence, créature et effet porte la couleur et le symbole de son élément. Le symbole compte autant que la couleur, pour rester lisible par les joueurs daltoniens.

### Les chiffres en vrai

On affiche des pourcentages exacts, des fourchettes de dégâts et des durées en tours. Chaque total se détaille en un appui. Aucun dé n'apparaît, comme le veulent les Règles du Pacte.

### Le décor reste au centre

L'interface tient dans les bords de l'écran, en panneaux sombres un peu translucides. Le milieu de l'écran reste réservé à la 3D.

### Un seul cadre

Tous les panneaux partagent le même cadre de pierre à coins biseautés et filet d'or. Le cyan du cristal sert seulement au curseur et à la sélection.

Charte de l'interface

## Palette « pierre et cristal »

Un fond d'ardoise bleutée, plus froid que les forêts et les laves des étages, fait ressortir les sept couleurs d'éléments sans jamais leur faire concurrence. L'or reste réservé aux cadres et aux titres, le cristal à ce qu'on a sous le curseur.

**Nuit d'ardoise**`#0D1218`Fond des menus plein écran

**Pierre**`#161F29 · 92 %`Fond des panneaux, légèrement translucide

**Or ancien**`#C9A961`Filets des cadres, titres, points à répartir

**Cristal**`#9FE3E0`Curseur, sélection, focus manette, alliés

**Ivoire**`#ECE6D6`Texte principal

**Brume**`#93A0AB`Texte secondaire, libellés

**Sang impérial**`#D9505E`Ennemis, danger, PV bas

**Améthyste**`#A68CF0`Réservée (le jeu n'a pas de PM depuis l'arbitrage du 29/11). Aucun élément n'est violet.

Les jauges se lisent par leur place et leur libellé, jamais par une couleur d'élément. Les PV sont ivoire, puis ambre sous 50 % et rouge sous 25 %. Il n'y a pas de PM : le Moral est or, et la jauge de fusion prend le cyan du cristal.

Couleurs et symboles

## Les sept éléments, plus le Neutre

On reprend les couleurs déjà utilisées dans la Boussole, pour que les documents et le jeu se ressemblent. Chaque élément a aussi un symbole plein, reconnaissable même en noir et blanc. Le Vent et l'Eau sont proches en couleur, c'est donc leur symbole qui les distingue.

*\[Schéma : voir le PDF ou la version HTML\]*

**Feu**`#F0764C`Flamme. Braises qui montent.

*\[Schéma : voir le PDF ou la version HTML\]*

**Vent**`#7EC3D6`Trois souffles. Traînées et feuilles.

*\[Schéma : voir le PDF ou la version HTML\]*

**Foudre**`#F0C63A`Éclair. Arcs et flash blanc.

*\[Schéma : voir le PDF ou la version HTML\]*

**Eau**`#6A9CF2`Goutte. Éclaboussures, reflets.

*\[Schéma : voir le PDF ou la version HTML\]*

**Flore**`#5FC276`Feuille. Pollen, lianes qui poussent.

*\[Schéma : voir le PDF ou la version HTML\]*

**Terre**`#C49A6C`Montagne. Éclats de roche, poussière.

*\[Schéma : voir le PDF ou la version HTML\]*

**Faune**`#EF7FA6`Patte. Griffures, poils, empreintes.

*\[Schéma : voir le PDF ou la version HTML\]*

**Neutre**`#B9B4A8`Anneau vide. Créature pas encore éveillée.

### Formes de paire

Une forme comme l'Orage (Vent + Eau) affiche les deux symboles côte à côte et un dégradé des deux couleurs sur sa pastille. Les 15 formes n'ont pas besoin de nouvelles couleurs.

### Alignement

L'alignement ne change pas la couleur. Il ajoute un liseré : or doux pour le Bon, aucun pour le Neutre, veines violet sombre pour le Chaos. Un soin du Chaos devenu drain garde donc sa couleur d'élément.

### Effets de combat

Les particules d'un sort reprennent la couleur de l'élément, avec un cœur plus clair. Les chiffres de dégâts prennent la couleur de l'élément. Les soins sont toujours ivoire avec un « + » devant.

Toutes sous licence OFL, gratuites même pour un jeu vendu

## Quatre polices, quatre rôles

Titres, noms de lieux et de compétences

Marcellus · Les Racines

Des capitales gravées dans la pierre, qui rappellent les bâtisseurs. Variante Marcellus SC pour les en-têtes de menu.

Texte de l'interface

Source Sans 3 · Objets

Très lisible en petit et sur Steam Deck, avec tous les accents et assez de langues pour les traductions.

Chiffres et statistiques

87 % · 142–173 · ×1,5

Barlow Semi Condensed, avec des chiffres de largeur fixe. Les colonnes de stats restent alignées et beaucoup de chiffres tiennent dans peu de place.

Dialogues et textes d'histoire

*« Les pierres t'ont appelé. »*

Alegreya, un caractère de livre chaleureux. On sent tout de suite la différence entre l'histoire et l'interface.

Tailles minimales à 1080p : 18 px pour le texte, 16 px pour les libellés, 22 px pour les dialogues. Une option propose trois tailles de texte (100, 115 et 130 %).

Icônes et cadres

## Icônes recolorées, cadre unique

### Icônes

- **game-icons.net** : plus de 4 000 icônes vectorielles de compétences, d'armes et d'objets CC BY 3.0. On les recolore dans la couleur de l'élément, et on crédite les auteurs dans le jeu.
- **Kenney, Game Icons et UI Pack RPG** : boutons, flèches et touches de manette CC0.
- Les 8 symboles d'éléments ci-dessus sont dessinés pour le jeu. Ils nous appartiennent et sont modifiables.
- Une icône de compétence est faite d'un symbole blanc sur une pastille de la couleur de l'élément, avec un coin qui montre le symbole d'élément.

### Règles du cadre

- Coins biseautés de 10 px, filet d'or de 1 px, fond pierre à 92 % d'opacité.
- Le panneau actif prend un filet cristal. Un panneau ennemi prend un filet rouge.
- Animations courtes de 120 à 180 ms. Le curseur pulse doucement. Tout reste lisible si les animations sont coupées.
- Le focus est toujours visible, au clavier comme à la manette.

**Panneau standard** : Filet or ancien

**Panneau actif** : Filet cristal, celui où l'on agit

**Fiche ennemie** : Filet sang impérial

**Compétence Feu** : Le filet prend la couleur de l'élément

Maquette · 1920 × 1080

## Écran de combat

Le joueur choisit Braise vive pour Kael. Avant de valider, il voit tout : chance de toucher, fourchette de dégâts, critique, multiplicateur d'élément et d'où vient chaque chiffre. Les valeurs sont des exemples.

158FEU ×1,5

**Les Racines** : Lisière des fourrés · tour 4

Ordre KS1ARoÉKS2A

**Sanglier des fourrés** : Niv 6

*\[Schéma : voir le PDF ou la version HTML\]*

Flore Ébranlé · Moral 46

PV412 / 640

*\[Schéma : voir le PDF ou la version HTML\]*

×1,5

*\[Schéma : voir le PDF ou la version HTML\]*

×1,5

*\[Schéma : voir le PDF ou la version HTML\]*

×0,5

*\[Schéma : voir le PDF ou la version HTML\]*

soigne

*\[Schéma : voir le PDF ou la version HTML\]*

Braise vive → Sanglier

Toucher  
87 %

PRÉ 107 − ESQ 20

Dégâts  
142–173

×1,5 Feu domine

Critique  
18 %

→ 256–311

Effet  
Brûlure

30 % · 3 tours

- Attaquer
- Compétences
- Pacte
- Objets
- Garde
- Fuir

&nbsp;

- *\[Schéma : voir le PDF ou la version HTML\]*

  Braise vive

- *\[Schéma : voir le PDF ou la version HTML\]*

  Étincelle

- *\[Schéma : voir le PDF ou la version HTML\]*

  Coup de griffe

- *\[Schéma : voir le PDF ou la version HTML\]*

  Bruine

- *\[Schéma : voir le PDF ou la version HTML\]*

  Cri du Pacte

Journal

**Aren** · Étincelle → Éclaireur : 64 (touché à 81 %)

**Sanglier** · Charge → Kael : 37, Garde ×0,5

**Kael** prépare…

KaelAvant · Feu

*PV*312 / 420

ATQ +20 % · 2

RouxCréature · Faune

*PV*96 / 210

*Fusion*62 %

Saigne · 1

ArenArrière · Foudre

*PV*268 / 300

ESQ +10 % · 3

BrindilleCréature · Neutre

*PV*41 / 180

*Moral*58

### En haut

Le lieu et le numéro du tour à gauche. Au centre, les 8 prochains tours : filet cristal pour les alliés, rouge pour les ennemis, le personnage actif plus grand. À droite, la fiche de la cible avec ses multiplicateurs par élément.

### En bas

Le menu et les compétences à gauche, chaque compétence colorée par son élément. Ce qui est trop cher ou inutile est grisé. Au centre, le journal en phrases avec les vrais %. À droite, l'équipe de 1 à 4 héros, chacun avec sa créature.

### Pour le min-maxing

Une touche (Y sur la manette, Tab au clavier) ouvre le calcul complet du coup, étape par étape, selon les formules des Règles du Pacte. Les bonus montrent leur durée en tours restants.

Maquettes · menus

## Fiche de personnage et dialogue

La fiche montre les 11 statistiques avec leur origine : base, équipement, bonus et total. Le joueur voit le prix de la prochaine amélioration avant de dépenser ses points.

**Équipe**

StatistiquesCompétencesÉquipementCréaturePacte

- ArenNiv 12
- LueurNiv 11
- KaelNiv 12
- RouxNiv 10
- LysNiv 11
- BrindilleNiv 9

**Aren**

*\[Schéma : voir le PDF ou la version HTML\]*

Foudre

Voie de l'Étincelle · rang 2 · Arrière

Alignement+26 · Neutre

−100 ChaosBon +100

Expérience3 410 / 4 000

| Stat  | Base  | Équip. | Bonus | Total |
|-------|-------|--------|-------|-------|
| PV    | 240   | +40    | +20   | 300   |
| ATQ   | 28    | +6     | 0     | 34    |
| DÉF   | 26    | +12    | 0     | 38    |
| MAG   | 52    | +14    | +5    | 71    |
| RÉS   | 40    | +8     | 0     | 48    |
| VIT   | 44    | 0      | +4    | 48    |
| PRÉ   | 100 % | +5 %   | 0     | 105 % |
| ESQ   | 12 %  | +3 %   | 0     | 15 %  |
| CRIT  | 11 %  | +4 %   | +3 %  | 18 %  |
| DCRIT | 150 % | +10 %  | 0     | 160 % |
| VOL   | 30    | 0      | +6    | 36    |

**CRIT 18 %** = 5 % de départ + 6 % (points dépensés) + 4 % Dague d'ambre + 3 % Serment de la Lame. Prochain +1 % : **4 points**, ou 2 si c'est une stat de ta Voie.

Points à répartir3

Ysolde

« Les pierres du Cercle ne parlent qu'une fois par génération. Cette nuit, elles ont dit ton nom, et la forêt a commencé à faner. »

▾

Dans les dialogues, les mots liés à un élément prennent sa couleur. Le nom du personnage prend la couleur de son élément, ou l'or s'il n'en a pas.

Pour le fil qui code le jeu

## Appliquer la charte dans Godot 4.7

### Thème

- Un seul fichier Theme (`theme_reliquaire.tres`) pour tous les écrans, avec des StyleBox pour le cadre biseauté (filet or, cristal, rouge, couleur d'élément).
- Les couleurs et les polices viennent de `donnees/interface/charte.json`, que les mods peuvent remplacer.
- Les couleurs des éléments sont lues depuis les données des éléments, jamais écrites en dur dans le code.

### Écran et lisibilité

- Résolution de référence 1920 × 1080, mise à l'échelle en mode `canvas_items` et `expand`. On teste aussi en 1280 × 800 pour le Steam Deck.
- Polices en MSDF pour rester nettes à toutes les tailles.
- Options d'accessibilité : taille du texte, symboles d'élément sur tous les chiffres et animations réduites.

Direction artistique 3D

## Un rendu commun, sept pays différents

Personnages anime aux proportions normales (VRoid), décors et créatures low-poly retouchés (Quaternius, Kenney, KayKit), tout unifié par un seul shader toon. Ce qui change d'un étage à l'autre, c'est la lumière, la palette et le ciel de cristal.

### Shader toon commun

Trois bandes d'ombre, un liseré de lumière teinté par l'élément de l'étage, et un contour fin sur les personnages et les créatures, pas sur les décors. Les textures sont simples et les couleurs fortes, sans photo réaliste.

### Le ciel de cristal

Chaque étage a un plafond-ciel avec de fines facettes hexagonales, visibles surtout au lever et au coucher. C'est le signe que l'on est dans une tour. Il pâlit quand l'Empire pompe le cœur, ou après un gardien Absorbé.

### L'Empire

Fer noir, cuir rouge sang, lignes droites, tuyaux qui aspirent le cristal. Les bâtisseurs ont fait l'inverse, avec des courbes, de la pierre pâle et des veines de cristal. On reconnaît un lieu impérial d'un seul coup d'œil.

1

### Les Racines

Flore

Lumière  
Matin doré qui filtre entre les feuilles, rayons visibles, brume au sol.

Matières  
Mousse, écorce, bois sculpté du hameau, pierre couverte de lierre.

Repère  
La Mère-Racine qui traverse le plafond. La forêt fane près du poste impérial.

Empire  
Un seul poste de bois et de fer, une bannière rouge.

Ressources  
Nature et animaux Quaternius, KayKit Forest Nature, Kenney Fantasy Town Kit pour le hameau.

2

### Les Bassins

Eau

Lumière  
Lumière diffuse et nacrée, reflets sur l'eau, arcs-en-ciel près des cascades.

Matières  
Eau en aplats toon avec écume blanche, bois de pilotis, roseaux, coquillages.

Repère  
Les cascades qui tombent du plafond et le village de pêcheurs sur pilotis.

Empire  
Des bouées-sondes et un bateau patrouilleur.

Ressources  
Kenney Pirate Kit et Nature Kit, eau faite avec un shader maison.

3

### La Fracture

Terre

Lumière  
Lumière rasante d'en haut du gouffre, galeries éclairées par des cristaux bleus et des lanternes.

Matières  
Strates de roche, poussière en suspension, échafaudages.

Repère  
Le gouffre, avec un fil de ciel visible tout en haut.

Empire  
Les premières vraies mines : rails, grues, habitants forcés au travail.

Ressources  
KayKit Dungeon, Kenney Mini Dungeon, rochers Quaternius.

4

### Les Fournaises

Feu

Lumière  
Contre-jour rouge-orange qui vient du sol, ciel de cendre, braises qui montent.

Matières  
Basalte noir, lave avec des bords lumineux, métal chauffé, cendre.

Repère  
La Fosse, l'arène impériale, et les forges creusées dans la lave.

Empire  
Très présent : forges, gradins et chaînes.

Ressources  
KayKit Dungeon recoloré, rochers Quaternius assombris, Kenney Particle Pack.

5

### Les Hauts-Vents

Vent

Lumière  
Grand ciel clair, ombres des nuages qui glissent, couleurs pastel au coucher.

Matières  
Pierre blanche des bâtisseurs, toiles et cordages, herbes couchées par le vent.

Repère  
Îles suspendues reliées par des ponts, ruines où l'on apprend la vérité sur la catastrophe.

Empire  
Des tours de guet et des dirigeables.

Ressources  
Kenney Castle Kit, rochers Quaternius retournés pour les îles, ciels Poly Haven.

6

### Le Ciel captif

Foudre

Lumière  
Nuit d'orage permanente, éclairs qui illuminent la scène, lueurs des machines.

Matières  
Laiton et cristal des machines anciennes, pluie, métal mouillé qui brille.

Repère  
Les pompes impériales branchées sur le cœur de la tour.

Empire  
Occupation industrielle : câbles, pompes et bâtiments en fer.

Ressources  
Kenney Space Kit et KayKit Space Base, retouchés en laiton et cristal.

7

### Le Faîte

Faune

Lumière  
Lumière chaude de fin de journée, des touches des six autres étages qui se mélangent.

Matières  
Une vraie savane de pierre et de végétation, d'immenses ossements anciens, des nids.

Repère  
La Porte du Dehors, qui laisse passer une lumière d'une autre couleur.

Empire  
Son quartier général : forteresse noire posée sur le sommet vivant.

Ressources  
Tous les animaux Quaternius, KayKit Dungeon et Kenney Castle Kit assombris pour la forteresse.

Les packs sont ceux de la page Ressources 3D ou de la même famille de licence. Avant d'importer un modèle, on note sa licence dans `LICENCES.md`. Quaternius, Kenney, KayKit et Poly Haven sont en CC0, mais on les crédite quand même.

Plan audio · 100 % gratuit pour l'instant

## Musique et effets sonores

Un même thème court, « le Pacte », revient partout : à l'écran titre, dans le hameau, au moment de lier une créature, et en version sombre chez l'Empire. Chaque étage change d'instruments selon son élément.

| Étage               | Instruments et ambiance                                            | Pistes                                 |
|---------------------|--------------------------------------------------------------------|----------------------------------------|
| **1 · Racines**     | Flûtes en bois, harpe, cordes douces. Chant d'oiseaux, feuilles.   | Hameau, forêt, donjon, gardien         |
| **2 · Bassins**     | Piano, célesta, cordes lentes. Clapotis, gouttes.                  | Hameau, lacs, donjon, gardien          |
| **3 · Fracture**    | Percussions graves, violoncelle, marteaux. Échos, vent du gouffre. | Hameau, mines, donjon, gardien         |
| **4 · Fournaises**  | Cuivres, grands tambours, cris de foule à la Fosse.                | Forges, Fosse, donjon, gardien         |
| **5 · Hauts-Vents** | Flûtes aériennes, cordes pizzicato, chœur lointain.                | Îles, ruines, donjon, gardien          |
| **6 · Ciel captif** | Orchestre et synthé grave, tonnerre, bourdonnement des machines.   | Machines, pompes, donjon, gardien      |
| **7 · Faîte**       | Chœur, percussions tribales, reprise de tous les thèmes d'étage.   | Faîte, forteresse, gardien, boss final |

### Pour la démo (étage 1)

- Écran titre
- Hameau natal
- Forêt (exploration)
- Combat normal
- Poste impérial
- Gardien : la Mère-Racine
- Jingles : victoire, capture, montée de niveau

6 musiques et 3 jingles.

### Pour la version 1.0

Environ 28 musiques d'étage, 8 musiques communes (titre, deux combats « sol » et « ciel », Empire, boss impérial, émotion, final, crédits) et 6 jingles, soit à peu près 40 pistes.

### Musique qui s'adapte

Godot 4.7 sait enchaîner l'exploration et le combat sans coupure (AudioStreamInteractive) et ajouter des couches, par exemple des percussions quand le Moral de l'équipe baisse (AudioStreamSynchronized).

### Effets sonores à prévoir

### Interface

Curseur, valider, annuler, refus, ouvrir un menu, point dépensé. Un son doux, cristallin, jamais agaçant au centième clic.

### Combat

Coups par type d'arme, un son par élément (7) avec des variantes par forme, soin, drain du Chaos, critique, esquive, Garde, KO, fuite, fusion.

### Exploration

Pas sur 5 sols (herbe, bois, pierre, eau, métal), coffres, portes, téléporteur des paliers, et une ambiance de fond par étage.

### Créatures

Cris faits à partir de vrais animaux (banques CC0), modifiés en hauteur et superposés. Chaque espèce a son cri, et l'éveil le rend plus grave.

### Sources gratuites qui autorisent la vente du jeu

| Source                                  | Pour quoi                                                                        | Licence         | À savoir                                                                                                                                                     |
|-----------------------------------------|----------------------------------------------------------------------------------|-----------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Kenney** (kenney.nl)                  | Sons d'interface, impacts, RPG Audio, jingles                                    | CC0             | Le point de départ pour l'interface et les coups.                                                                                                            |
| **Sonniss · GDC Game Audio Bundle**     | Des dizaines de Go de bruitages professionnels                                   | Libre de droits | Gratuit chaque année, usage commercial permis sans crédit. On n'a pas le droit de redistribuer les fichiers bruts, donc pas dans les mods.                   |
| **Freesound** (freesound.org)           | Cris d'animaux, ambiances, éléments                                              | CC0 CC BY       | Filtrer sur CC0 ou CC BY. Ne jamais prendre de « NC » (pas d'usage commercial).                                                                              |
| **OpenGameArt** (opengameart.org)       | Musiques fantasy et orchestrales, par exemple Alexandr Zhelanov ou Matthew Pablo | CC0 CC BY       | Vérifier la licence de chaque piste. On évite les licences GPL et « SA » pour rester simple.                                                                 |
| **Scott Buckley** (scottbuckley.com.au) | Pièces orchestrales et émouvantes pour les moments forts                         | CC BY 4.0       | Très bonne qualité. Créditer dans le jeu.                                                                                                                    |
| **Soundimage.org** (Eric Matyas)        | Boucles d'ambiance et de donjon                                                  | Crédit demandé  | Gratuit avec crédit, usage commercial permis.                                                                                                                |
| **Incompetech** (Kevin MacLeod)         | Dépannage pour combler un trou                                                   | CC BY 4.0       | Très connu et très utilisé, les joueurs le reconnaissent. À garder pour des pistes secondaires.                                                              |
| **Outils gratuits**                     | Retoucher et fabriquer                                                           | Libres          | Audacity pour couper, normaliser et faire des boucles. jsfxr pour les petits sons d'interface. MuseScore 4 avec Muse Sounds pour arranger le thème du Pacte. |

### Organisation dans le jeu

- Cinq canaux de son, chacun réglable dans les options : Musique, Effets, Ambiance, Interface et Créatures.
- Les pistes de chaque étage sont listées dans les données (`etages/<id>/audio.json`). Un mod peut changer la musique d'un étage sans toucher au code.
- Changer une piste plus tard, même pour celle d'un compositeur, demande seulement de remplacer un fichier.

### Crédits et licences

- Le fichier `LICENCES.md` du dépôt, en tableau : fichier, auteur, source, licence, lien, modifié ou pas.
- L'écran Crédits du jeu est généré à partir de ce fichier, ce qui couvre automatiquement tous les CC BY.
- C'est aussi la liste demandée pour l'étape légale avant Steam.

**Plus tard, si les retours sont bons :** faire composer le thème du Pacte et les sept gardiens par un compositeur, puis remplacer les pistes une par une. Rien d'autre à changer dans le jeu.

Validé par jonathan le 28 novembre 2026

## Décisions prises

Les sept questions ouvertes ont été tranchées selon les recommandations. Elles s'appliquent au jeu à partir de maintenant.

1

**Interface sombre « pierre et cristal »**

Elle met mieux en valeur les couleurs des éléments et la 3D.

2

**Cadres à coins biseautés**

De la pierre taillée, comme les bâtisseurs, dans l'ambiance Warhammer.

3

**Contour fin**

Seulement sur les personnages et les créatures, pas sur les décors.

4

**Prévision de combat complète par défaut**

Une option dans les réglages permet de l'alléger.

5

**Petits sons de voix pendant les dialogues**

Un son différent pour chaque personnage, sans voix enregistrée.

6

**Musiques gratuites trouvées en ligne**

Le thème du Pacte est arrangé par Claude dans MuseScore pour donner son identité au jeu. Un compositeur viendra plus tard, si les retours sont bons.

7

**Les quatre polices sont gardées**

Marcellus, Source Sans 3, Barlow Semi Condensed et Alegreya.
