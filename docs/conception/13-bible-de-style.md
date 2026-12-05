# Bible de style — le jeu tel qu'il doit être vu

**Statut : brouillon, en attente du « ok » de jonathan** (jalon J0 du plan studio). Tant qu'il n'a pas dit oui à la planche de style, ce document est une proposition.

Ce document **fige le style** avant toute production en série, pour qu'aucun modèle ne soit fait deux fois. Il complète la charte (`09-charte-visuelle-et-sonore.md`) sans la répéter : l'interface, la palette « pierre et cristal », les polices et les éléments restent là-bas. Ici, on fixe **la 3D** : finition, palette de chaque étage, lumière sous terre, échelle, textures, et une fiche par famille de modèles.

Références visées, dans cet ordre :
1. **De vraies photos** des lieux réels, pour la logique : où va quoi, comment la lumière tombe. Voir `regles_placement_0412.md`.
2. **Pokémon Écarlate-Violet** et le **remake de Final Fantasy III**, pour le rendu : même finesse de matière partout, couleurs franches, contours propres, lumière qui raconte.

On s'en inspire, sans jamais copier.

---

## 1. Les quatre règles qui priment sur tout

1. **Un seul jeu dans l'image.** Sur une même capture, aucun objet ne doit sembler venir d'un autre jeu : même finition, même grain, même palette d'étage. C'est le défaut V-2 de l'audit, le plus grave après la lumière.
2. **On est sous terre.** La lumière vient de quelque part : un puits, un cristal, une lanterne, de la lave. Il y a toujours des zones d'ombre franches. Jamais une lumière blanche égale partout (V-1).
3. **Le héros est la mesure.** Chaque objet se juge à côté d'un héros de 1,70 m. Une fleur ne dépasse pas le genou, une porte fait 2 m, une lanterne tient dans une main (V-8).
4. **Une pierre de 20 cm fait 20 cm partout.** La finesse des textures est la même sur le sol, les murs et les maisons (règle d'échelle des textures, section 5).

---

## 2. La finition commune (tous les modèles)

Elle est appliquée par le code de style (`modeles.gd › styliser`) et par le shader toon commun (`shaders/toon_lumiere.gdshaderinc`). Un modèle ne passe en jeu que s'il la reçoit.

| Réglage | Valeur figée | Pourquoi |
|---|---|---|
| Ombres | **3 bandes** (lumière, demi-teinte, ombre), bord net mais pas cranté | Lecture « dessin animé moderne », comme les références |
| Contour | **Personnages, créatures et objets qu'on peut prendre** : contour fin, teinte sombre de la matière (jamais noir pur). **Décor** (bâtiments, roches, arbres) : **pas de contour** | Ce qui vit et ce qui sert ressort du décor (charte) |
| Liseré de lumière | Teinté par l'élément de l'étage (vert-doré à l'étage 1) | Chaque étage a sa signature |
| Saturation | Ramenée dans la **palette de l'étage** (section 3) : aucune couleur hors palette, sauf les couleurs d'élément des compétences | Supprime les objets qui « crient » |
| Grain | Un léger grain commun sur toutes les surfaces texturées, pour que le lisse d'un modèle et le grain d'une texture se rejoignent | Supprime l'écart « plastique ou photo » |
| Texture de modèle | **Couleur dessinée, plate** (pas de photo, pas de reflets cuits dedans), 2048 px au plus. Relief seulement par carte de normales | Une maison photo-réaliste à côté d'une maison dessinée jure (V-2) |
| Brillance | Mate partout, sauf le métal, l'eau, le cristal et la lave, qui ont un reflet toon (une tache nette) | Reste lisible et stylé |

**Interdits** : textures photo non retouchées sur un modèle, aplats sans aucune matière (l'abri brun de l'étang), contour noir pur, couleur fluo hors élément.

---

## 3. La palette de chaque étage

On monte vers le Dehors : **chaque étage est un peu plus clair et plus chaud que celui d'en dessous**, jusqu'à l'or du Faîte. Les couleurs ci-dessous sont des **ancres** : la lumière, le brouillard et la saturation des modèles s'y ramènent. Les valeurs exactes seront réglées sur la planche de style.

| Étage | Lumière dominante | Ombres | Accent | Brouillard | Luminosité générale |
|---|---|---|---|---|---|
| 1 · Racines | Vert-doré filtré `#C8D49A` | Vert mousse profond `#1F2E22` | Or chaud des lanternes `#F2B35E` | Vert-gris teinté `#4A5A48` | La plus sombre, avec de grands puits de lumière |
| 2 · Bassins | Bleu-vert nacré `#A8D8D0` | Bleu pétrole `#16303A` | Écume blanche `#EEF6F2` | Bleu laiteux `#5A7A80` | Sombre, des reflets partout |
| 3 · Fracture | Lumière rasante froide `#B8C4D0` | Brun-noir des strates `#1E1A18` | Bleu des cristaux `#7FD8F0` | Poussière ocre `#5E5448` | Sombre mais lisible, éclairée par les cristaux |
| 4 · Fournaises | Rouge-orange d'en bas `#F0703A` | Noir de basalte `#120C0A` | Jaune des fissures de lave `#FFD060` | Cendre brune `#3A2A24` | De grandes zones noires, lumière par le sol |
| 5 · Hauts-Vents | Bleu clair froid `#D8E6F0` | Gris-bleu `#3A4656` | Blanc de la pierre des bâtisseurs `#F2EEE4` | Brume blanche épaisse `#C8D2DC` | Clair et vaporeux, le fond est caché |
| 6 · Ciel captif | Violet de nuit `#5A4A8A` | Indigo `#141028` | Éclair blanc-cyan `#E0F4FF`, laiton `#C9A25A` | Violet sombre `#2A2440` | Sombre, révélé par les éclairs |
| 7 · Faîte | Or de fin de journée `#F4D08A` | Brun chaud `#3A2C20` | Lumière du Dehors, d'une autre couleur (blanc rosé `#FFE8E0`) | Doré léger `#C8B08A` | La plus claire : on sort |

**L'Empire** garde partout ses propres couleurs (fer noir, cuir rouge sang `#8A2A2A`, lignes droites) pour qu'un lieu impérial se reconnaisse d'un coup d'œil (charte).

---

## 4. La lumière sous terre (règles valables à chaque étage)

1. **Une source principale visible** par lieu : un puits de lumière, une cascade lumineuse, une veine de cristal, la lave. Elle fait une **vraie tache claire au sol**.
2. **Lumière générale basse** et teintée par la palette de l'étage : on ne voit pas tout d'un coup.
3. **Îlots chauds** là où l'on vit : lanternes, feux, fenêtres éclairées. Un village se repère de loin à sa lumière.
4. **Une voûte qu'on devine** : racines pendantes, roche, lueurs. Rien au-dessus, ce n'est plus une tour enterrée.
5. **Un brouillard teinté**, jamais gris neutre, qui fond le lointain dans la couleur de l'étage.
6. **Les puits de lumière ne sont jamais identiques** : taille, angle et poussière varient.

Tout réglage de lumière passe par les deux fichiers prévus (`toon_lumiere.gdshaderinc` et `scripts/monde/rendu.gd`), jamais ailleurs.

---

## 5. Échelle

### 5a. Les modèles, comparés au héros
Héros : de 1,65 m (Kael, Sena) à 1,85 m (Aren). Soldats impériaux : 1,78 m. Le test d'échelle automatique (étape é10, `tests/test_echelle_familles.gd`) vérifie chaque modèle dans la fourchette de sa famille. Les fourchettes et la famille de chaque modèle vivent dans `donnees/echelle.json` ; le test vérifie que ce tableau dit les mêmes chiffres.

| Famille | Fourchette de hauteur | Exemples en jeu aujourd'hui |
|---|---|---|
| Petits objets qu'on prend | 0,1 à 0,5 m | livres, potions, marmite, champignons |
| Objets du quotidien | 0,4 à 1,2 m | coffre 0,7, tonneau 0,95, enclume 0,8, banc 0,45 |
| Meubles hauts, outils debout | 1 à 2 m | étagère 1,8, râtelier 1,6, chandelier 1,5 |
| Végétation basse | 0,2 à 0,9 m | herbe 0,45, fleurs 0,45 (**jamais plus haut que la hanche**), buisson 0,9 |
| Fougères, lierre | 0,5 à 2 m | fougère 0,7, lierre 2,0 |
| Arbres | 4 à 8 m, et 3 tailles mêlées dans un même bois | arbre 5, pin 6 |
| Roches et pierres posées | 0,1 à 1,5 m | caillou 0,3, rocher 1, rocher anguleux 1,4 |
| Habitants et humains | 1,55 à 1,95 m | habitants de 1,60 à 1,90 |
| Petites bêtes | 0,25 à 0,6 m | rainette 0,35, écureuil 0,38 |
| Bêtes moyennes | 0,6 à 1,3 m | renard 0,7, loup 0,95, sanglier 0,85 |
| Grandes bêtes | 1,3 à 2 m | ours 1,3, biche 1,5, cerf 1,9 |
| Monstres | 1 à 1,8 m | loup de cendre 1,05, racine vive 1,8 |
| Gardiens | 2,5 à 5 m | Haute-Aile 2,8, le Mur 4,2, Morne 4,8 |
| Formes légendaires | 1,5 fois leur bête telle qu'elle est en jeu | cerf légendaire 2,85, rainette légendaire 0,53 |
| Petites constructions | 1,5 à 4 m | puits 2,4, étal 2,6, tente 2,3, kiosque 3,2 |
| Galeries de mine | 3 à 5 m | mur de galerie, pilier et étai 4 |
| Bâtiments | 4 à 10 m ; porte de 2 m, étage de 2,5 à 3 m | maison-souche 6, auberge 6,5, clocher 9 |
| Architecture de racine | 3 à 12 m | porte de la Montée 4,4, escalier 4,4, racine creuse 6,5, pilier de palier 3,7 à 11,7 |
| Repère d'étage | ce qui se voit de partout, 20 m et plus | racine maîtresse |

### 5b. Les textures
- **Matières fines** (herbe, terre, sable, planches, écorce) : **1 répétition = 2 m**.
- **Matières moyennes** (pavés, chemins, murs maçonnés) : **1 répétition = 3 m**.
- **Roches et parois** : **1 répétition = 6 m**, mélangée à une seconde échelle de **1,5 m** pour casser la répétition.
- Un test (étape é11) vérifie chaque entrée de `etages.json` et `modeles.json`.

---

## 6. Fiches par famille de modèles

Chaque fiche dit d'où vient le modèle, son poids, sa texture, ce qui est permis et interdit. **D'où il vient** suit la décision de jonathan (4/12) :
- **Atelier sur son PC** pour tout ce qui ne bouge pas ;
- **Meshy** pour tout ce qui est animé ;
- rien de payant sans son accord.

Triangles : les nouveaux modèles visent la qualité maximale à la source, puis le jeu les réduit avec les niveaux de détail (LOD 40 000 / 20 000 / 10 000 / 3 000).

### Héros (Aren, Kael, Lys, Sena)
- **Source** : VRoid (essai en cours pour Kael) ou Meshy. Âge de 20 à 30 ans : ils doivent **paraître adultes**.
- **Poids** : environ 40 000 triangles. Squelette humain complet, 5 doigts par main.
- **Style** : anime aux proportions normales (pas chibi). Équipement porté **visible**, en pièces séparées.
- **Interdit** : cape ou arme fondue dans le corps (elles sont accrochées à un os), visage d'enfant.

### Habitants et personnages importants
- **Source** : Meshy (animés). **Poids** : au moins 20 000, viser 40 000.
- **Style** : vêtements de toile, de cuir et de laine, teintes de la palette de l'étage, un détail qui dit le métier (tablier, outil).
- **Interdit** : plusieurs personnages dans un même modèle, une tenue moderne.

### Soldats de l'Empire
- **Source** : Meshy. **Poids** : au moins 20 000.
- **Style** : fer noir, cuir rouge sang, lignes droites. Soldats masqués, sans visage ; seuls les officiers nommés ont un visage. Arme sur l'os de la main.
- **Interdit** : armure dorée ou de couleur claire, qui est réservée aux bâtisseurs.

### Bêtes (faune apprivoisable)
- **Source** : Meshy. **Poids** : plancher de 20 000 triangles.
- **Style** : animaux réels, proportions vraies, couleurs naturelles **sans marque d'élément** (l'élément vient du Pacte). Seule la dernière évolution a son propre modèle.
- **Pose de départ** : neutre, prête à animer (les grenouilles neutres et légèrement accroupies, pas en plein saut).

### Monstres (élémentaires, créatures de la tour)
- **Source** : Meshy. **Poids** : au moins 20 000.
- **Style** : silhouette lisible de loin, couleur de leur élément **franche**, une forme simple et forte (un remous, une braise, un éboulis).
- **Interdit** : un détail si fin qu'il disparaît à 10 m.

### Gardiens (boss)
- **Source** : Meshy. **Poids** : 40 000 et plus.
- **Style** : 2,5 à 5 m, une silhouette unique reconnaissable en ombre chinoise, des parties lumineuses à la couleur de l'élément de l'étage.

### Végétation
- **Source** : Atelier sur le PC pour les modèles (arbres, souches, troncs tombés). Le jeu lui-même fait l'herbe, les roseaux et les nénuphars, en cartes texturées instanciées.
- **Poids** : arbre de 5 000 à 15 000, touffe de 50 à 500.
- **Style** : écorce texturée (`ecorce.jpg`), feuillage d'**au moins deux tons** avec un léger grain. Trois tailles d'arbres dans un même bois. Mousse sur le dessus des troncs et des souches.
- **Interdit** : arbres à facettes de couleur unie, fleurs plus hautes que la hanche.

### Roches et parois
- **Source** : Atelier sur le PC pour les rochers. La paroi elle-même est un terrain avec une texture de falaise (`falaise.jpg`, `rock_wall_04`).
- **Style** : roche naturelle (pas de moellons maçonnés), pied moussu et sombre, deux échelles de texture mêlées, éboulis au pied des parois.

### Bâtiments en bois (hameau, pilotis, campements)
- **Source** : Atelier sur le PC. **Poids** : de 10 000 à 40 000.
- **Référence de qualité** : les **maisons-souches** et le puits actuels. Tous les bâtiments se mettent à leur niveau.
- **Style** : bois sculpté, toits épais, **soubassement de pierre** (jamais posés à plat dans l'herbe), porche, banc près de la porte (photos du village de forêt).

### Bâtiments en pierre (bâtisseurs, Faîte, Hauts-Vents)
- **Source** : Atelier sur le PC.
- **Style** : pierre pâle, courbes, veines de cristal (les bâtisseurs font l'inverse de l'Empire). La maison de pierre Meshy actuelle est trop photo-réaliste : on la ramène vers la finition commune.

### Objets du quotidien (coffres, tonneaux, outils, mobilier)
- **Source** : Atelier sur le PC. Pas de nouvel objet sur Meshy. On garde les objets Meshy déjà en jeu.
- **Poids** : de 1 000 à 8 000.
- **Style** : usés, solides, contour fin (on peut les prendre ou s'en servir). Toujours placés **avec une raison** (règles de placement).
- **Interdit** : un objet en formes simples à la place d'un vrai modèle, une fois qu'un modèle existe (test `test_modeles_meshy_partout`).

### Constructions de l'Empire
- **Source** : Atelier sur le PC.
- **Style** : fer noir, rivets, tuyaux qui aspirent le cristal, bannière rouge. Toujours un peu **plaqué** sur le lieu, comme un corps étranger.

---

## 7. Pour l'Atelier : comment ce style entre dans la génération

L'Atelier assemble ses prompts avec des **blocs** (voir la section « Pour Claude » de son README). Pour que le décor sorte tout de suite dans le bon style :
- **Un bloc « finition Pacte de Cendre »** commun à toutes les catégories de décor : couleur dessinée plate, pas de photo, toon, usé mais propre.
- **Un bloc par étage** avec sa palette et ses matières (section 3).
- **Un bloc par famille** avec son échelle et ses interdits (sections 5 et 6).
- Le contrôle qualité de l'Atelier note chaque résultat sur 10 : **sous 7, il n'est pas gardé** (règle de jonathan). Il refuse aussi un modèle qui contient plusieurs sujets.

Ces blocs sont écrits dans l'Atelier au moment de produire le premier décor, et relus contre ce document.

---

## 8. La planche de style, pour le « ok » de jonathan

Avant de produire quoi que ce soit en série, on montre **une seule planche** :
- **La même scène de l'étage 1** (la place du hameau, avec la forge, un coin de bois et le bord de l'étang), rendue avec la finition, la palette et la lumière de ce document.
- **À côté**, au même cadrage : une capture d'aujourd'hui, et les références (photos réelles et captures de référence).
- **Dessous** : une rangée « tous les modèles de l'étage côte à côte, même lumière, à côté d'un héros », pour juger d'un coup l'unité de style et l'échelle.

Quand jonathan dit « ok », ce document perd son statut de brouillon et devient la règle de la production.
