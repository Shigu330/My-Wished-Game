<!-- Source : https://claude.ai/artifact/SFpGTDBeXxNLpjTpQYd7wT (exporté le 28 novembre 2026) -->

Pacte de Cendre · conception v0 · sans code

# Boussole des éléments

Une seule règle pour tout le système : un élément fait en combat ce qu'il fait dans la nature. Si le joueur peut l'imaginer dehors, il peut le deviner en combat.

## Trois verbes, pas plus

Chaque relation entre deux éléments se dit avec un seul de ces trois verbes. Le joueur n'apprend pas une table, il reconnaît une phrase.

**▲ ×1,5 Domine** : L'eau éteint le feu. L'attaque est efficace.

**▽ ×0,5 Ne prend pas** : La pierre ne brûle pas. L'attaque glisse.

**✚ Nourrit** : Arroser une plante la fait pousser. L'attaque ne blesse pas : elle soigne un peu la cible et renforce sa prochaine action.

Le troisième verbe est la signature du jeu. Frapper un ennemi Flore avec de l'Eau le soigne, et le joueur comprend tout seul pourquoi. À l'inverse, souffler du Vent sur son propre allié Feu devient une vraie tactique de soutien.

Le schéma

## Le cercle : ciel en haut, sol en bas

*\[Schéma : voir le PDF ou la version HTML\]*

**Voisins (trait plein).** Deux éléments qui vont ensemble dans la nature : le vent attise le feu, l'orage donne la foudre, la pluie tombe de l'orage, l'eau irrigue les plantes, les plantes font l'humus, la terre crache le feu des volcans.

**Opposés (pointillés).** Feu et Eau, Vent et Flore, Foudre et Terre. Dans chaque paire, l'un domine l'autre.

**Deux moitiés.** Le ciel frappe fort mais encaisse mal. Le sol encaisse bien et a plus de victimes naturelles. Ça colle aux rôles : DPS plutôt en haut, tank et soin plutôt en bas.

**La Faune au centre.** Les bêtes vivent de tous les autres éléments : elles boivent l'Eau, mangent la Flore, respirent le Vent. Le Feu et la Foudre les blessent. Placée au centre, la Faune est voisine de tout le monde.

Ce cercle sert surtout à l'évolution des créatures (plus bas) : « proche » veut dire voisin, « opposé » veut dire en face.

Les relations

## Chaque règle est une phrase

### ▲ Domine

- Eau sur Feu : l'eau éteint le feu.
- Feu sur Flore : le feu brûle les plantes.
- Vent sur Flore : la tempête déracine les arbres.
- Flore sur Eau : les plantes boivent l'eau.
- Flore sur Terre : les racines fendent la roche.
- Terre sur Feu : le sable étouffe le feu.
- Terre sur Foudre : la terre avale la foudre.
- Foudre sur Eau : l'eau conduit l'éclair.
- Feu sur Faune : le feu brûle la chair.
- Foudre sur Faune : le choc arrête le cœur.
- Faune sur Flore : les bêtes broutent les plantes.

### ✚ Nourrit

- Eau sur Flore : arroser fait pousser.
- Terre sur Flore : la bonne terre nourrit les racines.
- Vent sur Feu : souffler attise les flammes.
- Vent sur Eau : le vent lève les vagues.
- Vent sur Foudre : le vent porte l'orage.
- Flore sur Feu : le bois fait du feu.
- Foudre sur Feu : l'éclair allume l'incendie.
- Eau sur Faune : les bêtes boivent.
- Flore sur Faune : les bêtes mangent les plantes.
- Vent sur Faune : les bêtes respirent l'air.

### ▽ Ne prend pas

- Feu sur Terre : la pierre ne brûle pas.
- Foudre sur Terre : l'éclair se perd dans le sol.
- Vent sur Terre : le vent ne déplace pas la montagne.
- Terre sur Vent : on ne frappe pas le vent avec une pierre.
- Feu sur Eau : le feu s'éteint en touchant l'eau.
- Un élément sur lui-même : le feu ne brûle pas le feu.

Référence pour l'équilibrage

## La table complète

| Attaque ↓ / Cible → | Feu | Vent | Foudre | Eau | Flore | Terre | Faune |
|---------------------|-----|------|--------|-----|-------|-------|-------|
| Feu                 | ▽   | ·    | ·      | ▽   | ▲     | ▽     | ▲     |
| Vent                | ✚   | ▽    | ✚      | ✚   | ▲     | ▽     | ✚     |
| Foudre              | ✚   | △    | ▽      | ▲   | ·     | ▽     | ▲     |
| Eau                 | ▲   | ·    | ·      | ▽   | ✚     | ·     | ✚     |
| Flore               | ✚   | ·    | ·      | ▲   | ▽     | ▲     | ✚     |
| Terre               | ▲   | ▽    | ▲      | ·   | ✚     | ▽     | ·     |
| Faune               | ·   | ·    | ·      | ·   | ▲     | ·     | ▽     |

Ligne = élément de l'attaque, colonne = élément de la cible. ▲ ×1,5 · △ ×1,2 · ▽ ×0,5 · ✚ nourrit · « · » normal. Survoler une case affiche sa phrase.

Bilan : chaque élément a une ou deux victimes et une ou deux faiblesses. Le Vent n'est dominé par rien et n'a qu'une victime. Il a peu de PV et une très légère faiblesse à la Foudre (×1,2, la foudre traverse le ciel). C'est l'élément de soutien, celui qui nourrit le plus ses alliés. La Terre est le mur du sol, battue seulement par les racines.

La Flore a trois faiblesses (Feu, Vent, Faune) et nourrit le Feu. En échange, elle repousse : une créature Flore récupère un peu de PV à chaque tour (environ 5 % de ses PV max), et ses alliés Eau et Terre peuvent la soigner en l'attaquant. Elle a aussi deux victimes, l'Eau et la Terre. Comme la Faune la broute aussi, sa repousse est son vrai atout.

La Faune a une seule victime (la Flore) et deux faiblesses (Feu, Foudre), mais trois éléments la nourrissent. Face à un ennemi Eau, Flore ou Vent, une créature Faune se soigne presque à chaque coup reçu.

Décidé le 28 novembre

## Cible à plusieurs éléments

Une créature peut avoir deux, trois éléments ou plus. L'effet d'une attaque dépend donc de la résistance totale de la cible : chaque élément de la cible donne des points, et on fait le total.

**Chaque élément de la cible**▲ domine : +1 · △ légère faiblesse : +0,5 · ▽ ne prend pas : −1 · ✚ nourrit : −2 · normal : 0

**Total**+2 ou plus : ×2 · +1 ou +1,5 : ×1,5 · +0,5 : ×1,2 · 0 : ×1 · −0,5 : ×0,8 · −1 ou −1,5 : ×0,5 · −2 ou moins : la cible est nourrie (soin)

- Eau sur une créature Flore pure : −2, elle est nourrie.
- Eau sur Flore + Feu : −2 + 1 = −1. L'eau éteint le feu mais la plante boit, donc ×0,5.
- Eau sur Feu + Terre : +1 + 0 = +1, donc ×1,5.
- Foudre sur Eau + Vent + Feu : +1 + 0,5 − 2 = −0,5, donc ×0,8. Plus une créature mélange d'éléments, moins elle a de vraies faiblesses.

Les **héros**, eux, sont des spécialistes d'un seul élément : leurs forces et faiblesses sont nettes. En plus, chaque héros reçoit un bonus dans le ou les éléments de sa créature liée.

À plusieurs sur le terrain

## Les combinaisons

Avec 8 combattants, deux éléments se croisent souvent. Quand une cible déjà touchée par un élément reçoit le second, la nature réagit. Les cartes marquées « v1 » suffisent pour la première version jouable.

v1Vent + FeuBrasier

Le feu se propage à toute la rangée ennemie.

v1Vent + EauOrage

Un éclair tombe gratuitement : dégâts Foudre sur la cible.

v1Eau + FeuVapeur

Un brouillard baisse la précision des deux camps pendant 2 tours.

v1Eau + FloreFloraison

Sur un allié, soin sur la durée. Sur un ennemi, des lianes l'immobilisent un tour.

v1Foudre + EauÉlectrocution

Tous les combattants mouillés prennent des dégâts, alliés compris.

v1Feu + FloreIncendie

Brûlure qui dure et grossit chaque tour.

Eau + TerreBoue

La cible est ralentie et joue plus tard.

Feu + TerreMagma

Le sol brûle et blesse la rangée avant chaque tour.

Vent + TerreTempête de sable

Aveugle la rangée touchée.

Vent + FlorePollen

Les graines portées par le vent endorment ou empoisonnent.

Terre + FloreRacines

Sur un allié, grosse défense pour la rangée avant.

Foudre + FloreArbre foudroyé

L'éclair enflamme la cible : elle reçoit l'état Feu.

Foudre + VentTempête électrique

L'éclair rebondit d'un ennemi à l'autre.

Foudre + FeuExplosion

Gros dégâts immédiats, puis plus rien.

Feu + FaunePanique

Les bêtes fuient le feu : la cible Faune perd son prochain tour.

Foudre + TerreMise à la terre

Rien ne se passe : la terre avale tout. Le joueur l'apprend en essayant.

Créatures

## Comment une créature prend son élément

Chaque créature naît **Neutre**, sans élément : ni force, ni faiblesse. Chaque compétence apprise pousse son aiguille vers l'élément de cette compétence. Son élément principal est celui qui a le plus de compétences, et sa forme dépend de la distance avec le deuxième. Un troisième élément ou plus ajoute de la couverture, et les résistances se calculent comme expliqué plus haut.

Un seul élément

### Pure

+25 % de puissance sur son élément. Garde toutes ses faiblesses. Exemple : une créature 100 % Feu.

Voisins sur le cercle

### Alliée

+15 % sur les deux éléments et une combinaison qu'elle déclenche seule. Exemple : Feu + Vent, qui provoque Brasier toute seule.

Un cran d'écart

### Mixte

Puissance normale sur les deux. Couvre plus de cibles. Exemple : Vent + Eau.

Opposés

### Équilibrée

−20 % de puissance, mais chaque élément couvre les faiblesses de l'autre. Exemple : Feu + Eau, une créature de vapeur qui ne craint plus l'eau.

### Deux éléments changent la forme

Quand une créature réunit deux éléments, ils ne s'additionnent pas : ils deviennent une nouvelle forme, comme Vent + Eau qui devient Orage. La créature change d'apparence et gagne une compétence signature. Elle garde les résistances de ses deux éléments, calculées comme plus haut. Avec trois éléments ou plus, la paire la plus forte donne la forme et les autres ajoutent de la couverture. Comme la Faune est au centre, elle compte comme voisine de tous : une forme avec la Faune est toujours Alliée.

Feu + VentBrasier

Flammes qui dansent au vent. Signature : propage le feu à toute une rangée.

Feu + FoudrePlasma

Corps d'éclairs brûlants. Signature : explosion très forte, longue à recharger.

Feu + EauVapeur

Corps de brume chaude. Signature : brouillard qui fait rater les ennemis.

Feu + FloreCendre

Bois calciné, braises dans l'écorce. Signature : brûlure qui dure.

Feu + TerreMagma

Roche fondue qui coule. Signature : sol brûlant sous la rangée avant.

Vent + FoudreTempête

Nuée qui crépite. Signature : éclair qui rebondit d'ennemi en ennemi.

Vent + EauOrage

Nuage noir chargé de pluie. Signature : appelle un éclair.

Vent + FlorePollen

Fleurs et graines en suspension. Signature : endort ou empoisonne.

Vent + TerreSable

Tourbillon de poussière. Signature : aveugle une rangée.

Foudre + EauCourant

Eau qui brille d'électricité. Signature : frappe tous les mouillés.

Foudre + FloreFoudroyé

Arbre fendu par l'éclair, sève lumineuse. Signature : enflamme la cible.

Foudre + TerreFulgurite

Verre né de la foudre dans le sable. Signature : renvoie une partie des dégâts.

Eau + FloreMarais

Mousse, roseaux, eau stagnante. Signature : lianes qui immobilisent.

Eau + TerreBoue

Argile molle et lourde. Signature : ralentit la cible.

Flore + TerreSylve

Racines, mousse et pierre. Signature : grosse défense pour la rangée avant.

Faune + FeuSalamandre

Lézard de braise. Signature : se régénère quand il est dans le feu.

Faune + VentRapace

Ailes et serres. Signature : attaque en piqué sur la rangée arrière.

Faune + FoudreTorpille

Comme le vrai poisson électrique. Signature : paralyse la cible un tour.

Faune + EauRécif

Corail vivant et carapace. Signature : protège un allié et le soigne doucement.

Faune + FloreEssaim

Insectes pollinisateurs. Signature : piqûres sur plusieurs ennemis.

Faune + TerreFouisseur

Griffes et terrier. Signature : disparaît sous terre un tour, puis surgit.

C'est exactement ta règle : un élément proche renforce, un élément opposé rend polyvalent mais moins fort. L'apparence de la créature suit la même logique (flammes, feuilles, givre de vapeur…), ce qui rend son élément lisible d'un coup d'œil, sans icône.

Décisions

## Ce qui est tranché

- La Foudre naît de Vent + Eau (l'orage).
- Nourrir dépend de la résistance totale de la cible, car une créature peut avoir plusieurs éléments.
- Les héros sont spécialistes et reçoivent un bonus dans l'élément de leur créature.
- La Flore nourrit le Feu : le bois fait du feu. En échange de ses trois faiblesses, elle repousse et récupère un peu de PV à chaque tour.
- Le Vent a peu de PV et une très légère faiblesse à la Foudre, sans domination.
- Pas de Glace, Lumière ni Ombre comme éléments. L'alignement change le visage d'un élément : feu qui purifie côté bon, incendie qui dévore côté chaos.
- La météo viendra après la première version jouable.
- Nature devient Flore (les plantes), et la Faune (les bêtes) devient un 7e élément, au centre du cercle.

Conception v0 du 28 novembre 2026, pour le dossier de démarrage du RPG. Les chiffres (×1,5, +25 %…) sont des points de départ à régler en jouant.
