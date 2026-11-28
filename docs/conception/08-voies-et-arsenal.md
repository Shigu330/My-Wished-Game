<!-- Source : https://claude.ai/artifact/5uXifYAWM6cYg3fnhNujEC (exporté le 28 novembre 2026) -->

Pacte de Cendre · conception v1 · validée le 28 novembre 2026

# Voies et Arsenal

Le système de jobs (les Voies), puis l'équipement, les objets, l'artisanat et l'économie. Tout est chiffré pour qu'on puisse l'équilibrer, et tout vit dans des fichiers de données que les mods peuvent changer.

[Les Voies](#voies)[Les 18 Voies](#liste)[Créature et alignement](#synergies)[Exemple de build](#build)[Équipement](#equipement)[Objets](#objets)[Artisanat](#artisanat)[Économie](#economie)[Données](#donnees)[Démo](#demo)[Décisions](#questions)

Les jobs

## Une Voie principale, une Voie secondaire, des passifs

On reprend le cœur de FF5 : le job qu'on porte donne ses stats et ses compétences, et ce qu'on a appris ailleurs se garde et se recombine. Changer de Voie est gratuit, partout, hors combat.

### Voie principale

- Donne ses **modificateurs de stats** (en %) tant qu'elle est portée.
- Toutes ses compétences des rangs atteints.
- Tous ses passifs des rangs atteints, **gratuits**.
- Fixe le **rôle** du héros pour la fusion.
- Gagne 100 % de la Maîtrise.

### Voie secondaire

- Ajoute ses compétences actives des rangs atteints, sans perte de puissance.
- Pas ses stats, pas ses passifs, pas sa compétence de Légende.
- Gagne 25 % de la Maîtrise.
- En mode Solitaire : **2 Voies secondaires**, pour couvrir les rôles qui manquent.

### Passifs équipés

- Chaque passif d'une autre Voie coûte **1 à 3 points**.
- Budget = 3 + 1 tous les 10 niveaux (3 au niveau 1, 8 au niveau 50).
- Seuls les passifs des rangs atteints sont disponibles.

### Les rangs et la Maîtrise

Chaque combat gagné donne de la **Maîtrise** à la Voie principale. On monte de rang quand la Maîtrise *et* le niveau du héros sont atteints.

| Rang    | Maîtrise totale | Niveau | Ouvre                          |
|---------|-----------------|--------|--------------------------------|
| Novice  | 0               | 1      | 2 actives, 1 passif            |
| Initié  | 60              | 10     | +2 actives, +1 passif          |
| Maître  | 240             | 25     | +1 active, +1 passif           |
| Légende | 720             | 45     | 1 compétence ultime, +1 passif |

Maîtrise par combat = 2 + numéro de l'étage élite ×3 · gardien ×10 Étage 1 : 3 par combat · étage 7 : 9 par combat Sur une partie complète : environ 1 800 par héros

Avec 1 800 points sur une partie, un héros peut finir 2 Voies en Légende, ou 7 en Maître. Il ne peut pas tout avoir : c'est le choix qui fait le build. Le contenu d'après-jeu permettra de compléter.

### Deux ajustements des Règles du Pacte (validés)

- **Monter de rang** se fait par la Maîtrise au lieu des améliorations achetées. Sinon les points de stats manquent pour 18 Voies.
- **Stats à moitié prix** : une stat coûte moitié moins si *une* de tes Voies au rang Initié ou plus la compte parmi ses stats. Plus besoin de changer de Voie juste pour acheter moins cher, et explorer plusieurs Voies est récompensé.

Version 1.0

## Les 18 Voies

5 Voies de base, 10 Voies avancées (une pour chaque paire de Voies de base) et 3 Voies du Pacte liées à l'alignement. Une Voie avancée s'ouvre quand ses deux parentes sont au rang Initié et qu'on a trouvé son **Éclat de Voie**, caché dans les étages 2 à 6 (deux par étage).

*\[Schéma : voir le PDF ou la version HTML\]*

### Les 5 Voies de base

| Voie           | Modificateurs de stats                                               | Stats de Voie (moitié prix) | Armes                        | Armures         | Ouverture |
|----------------|----------------------------------------------------------------------|-----------------------------|------------------------------|-----------------|-----------|
| **Rempart**    | PV +25 % · DÉF +30 % · RÉS +15 % · Garde +10 · VIT −10 % · MAG −20 % | PV, DÉF, RÉS                | Épée, masse, lance, bouclier | Toutes          | Départ    |
| **Lame**       | ATQ +20 % · PV +5 % · PRÉ +5 · CRIT +5 · RÉS −10 %                   | ATQ, PRÉ, CRIT              | Épée, hache, lance, dague    | Légère, moyenne | Départ    |
| **Évocateur**  | MAG +25 % · RÉS +5 % · PV −15 % · DÉF −15 %                          | MAG, DCRIT, RÉS             | Bâton, focus                 | Légère          | Étage 2   |
| **Guérisseur** | MAG +15 % · RÉS +15 % · VOL +20 % · ATQ −20 %                        | MAG, VOL, RÉS               | Bâton, masse, focus          | Légère, moyenne | Départ    |
| **Héraut**     | VIT +15 % · VOL +15 % · ESQ +5 · ATQ −10 % · MAG −10 %               | VIT, VOL, ESQ               | Instrument, dague, arc       | Légère, moyenne | Départ    |

PRÉ, CRIT, ESQ et Garde se comptent en points de % (CRIT +5 = 5 % de plus). P = puissance de la compétence dans la formule des dégâts du Pacte (une attaque de base vaut 10).

### Leurs compétences, rang par rang

Les compétences marquées 3 faces changent selon l'alignement du héros. Le coût indiqué après un passif est celui qu'il demande quand on l'équipe depuis une autre Voie.

### Rempart tank

- Novice · **Défi** 3 faces : Bon Protéger (prend les coups visant un allié, 2 tours) · Neutre Provocation (attire les attaques, 2 tours) · Chaos Épines (renvoie 25 % des dégâts de mêlée reçus, 3 tours). **Coup de bouclier** P 8, jauge de la cible −200. Passif **Robustesse** : PV +10 % 1 pt
- Initié · **Muraille** : DÉF +30 % pour la rangée avant, 3 tours. **Fracas** P 11, Garde de la cible −50 %, 2 tours. Passif **Maniement lourd** : armures lourdes et boucliers sans pénalité 1 pt
- Maître · **Mur vivant** : Garde +25 pour toute l'équipe, 2 tours. Passif **Tenir bon** : survit à 1 PV une fois par combat 2 pts
- Légende · **Inébranlable** : aucun dégât subi pendant 1 tour, compétence lourde. Passif **Couverture** : intercepte 30 % des coups visant un allié sous 30 % de PV 3 pts

### Lame dégâts physiques

- Novice · **Taille** P 12. **Coup précis** P 9, PRÉ +30. Passif **Maniement des armes** : épées, haches et lances sans pénalité 1 pt
- Initié · **Fente** P 10, frappe la rangée arrière sans le malus ×0,5. **Taillade** 3 faces P 9 : Bon +10 Moral aux alliés · Neutre Perforation +20 % · Chaos Saignement 5 % PV max, 3 tours. Passif **Œil du duelliste** : CRIT +5 2 pts
- Maître · **Tourbillon** P 7 sur toute la rangée avant. Passif **Second souffle** : jauge +150 après avoir vaincu un ennemi 2 pts
- Légende · **Coup de grâce** P 30, lourde, ×1,5 si la cible est sous 30 % de PV. Passif **Double frappe** : l'attaque de base a 25 % de chances de frapper deux fois 3 pts

### Évocateur dégâts magiques

- Novice · **Trait** P 12, élément du héros. **Onde** P 6 sur tous les ennemis. Passif **Maniement arcanique** : bâtons et focus sans pénalité 1 pt
- Initié · **Marque élémentaire** : pose l'élément du héros sans dégâts, pour préparer une réaction. **Sort** 3 faces P 10 : Bon retire un buff ennemi · Neutre ignore 20 % de RÉS · Chaos Malédiction, RÉS −15 % 3 tours. Passif **Concentration** : MAG +8 % 2 pts
- Maître · **Déferlante** P 10 sur tous. Passif **Écho** : 20 % de chances de relancer gratuitement un sort à cible unique, à 50 % de puissance 3 pts
- Légende · **Cataclysme** P 22 sur tous, lourde, ×1,25 sur les cibles marquées. Passif **Fil de cristal** : coût en PM −15 % 2 pts

### Guérisseur soin

- Novice · **Soin** 3 faces : Bon P 14 + bouclier de 10 % des PV max · Neutre P 14 · Chaos Drain, P 12 en dégâts et rend 60 % de ce qu'il inflige. **Purifier** : retire un statut. Passif **Maniement sacré** : bâtons, masses et focus sans pénalité 1 pt
- Initié · **Soin de groupe** P 7 sur tous. **Apaiser** : Moral +25. Passif **Mains sûres** : soins +10 % 2 pts
- Maître · **Relever** 3 faces : ranime à 30 % des PV (Chaos : à 50 %, mais l'allié perd 10 % de PV max pour le combat). Passif **Veille** : régénère 2 % des PV max par tour 2 pts
- Légende · **Sanctuaire** : soin P 10 sur tous et immunité aux statuts pendant 2 tours. Passif **Économe** : PM des soins −20 % 2 pts

### Héraut soutien

- Novice · **Cadence** 3 faces : Bon Inspiration, Moral +20 et jauge +150 · Neutre jauge +250 à un allié · Chaos Cri d'effroi, Moral −20 aux ennemis. **Chant de guerre** : ATQ et MAG +15 % à l'équipe, 3 tours. Passif **Maniement léger** : instruments, dagues et arcs sans pénalité 1 pt
- Initié · **Discordance** : PRÉ −10 aux ennemis, 3 tours. **Ralentando** : jauge −250 à un ennemi. Passif **Voix portante** : buffs lancés +1 tour 3 pts
- Maître · **Hymne** : jauge +300 à tous les alliés, lourde. Passif **Présence** : pertes de Moral de l'équipe −15 % 2 pts
- Légende · **Ultime refrain** : double l'effet des buffs actifs de l'équipe pendant 2 tours. Passif **Tempo** : jauge de départ +200 1 pt

### Où mènent les Voies de base

Chaque Voie de base a 6 actives et 4 passifs, soit 30 compétences et 20 passifs en tout. Les Voies avancées en ont autant chacune ; elles sont résumées ci-dessous par leur compétence signature et leur passif le plus recherché.

Toute compétence a une couleur d'élément quand elle en porte un (règle déjà validée). Les compétences physiques neutres prennent l'élément gravé sur l'arme (voir Artisanat).

### Les 10 Voies avancées

| Voie               | Parentes               | Rôle               | Modificateurs clés                | Compétence signature                                                                 | Passif phare                               |
|--------------------|------------------------|--------------------|-----------------------------------|--------------------------------------------------------------------------------------|--------------------------------------------|
| **Briseur**        | Rempart + Lame         | Tank offensif      | PV +15 % · ATQ +15 % · DÉF +15 %  | **Riposte** : contre-attaque P 8 à chaque coup de mêlée reçu, 3 tours                | Perforation +10 % 2 pts                    |
| **Sentinelle**     | Rempart + Guérisseur   | Tank soigneur      | PV +20 % · RÉS +20 % · VOL +10 %  | **Lien vital** : reçoit 50 % des dégâts d'un allié, 3 tours                          | Soins reçus +15 % 2 pts                    |
| **Runiste**        | Rempart + Évocateur    | Tank magique       | RÉS +30 % · MAG +10 % · DÉF +10 % | **Rune d'absorption** : l'équipe absorbe un élément choisi en soin, 2 tours          | Dégâts magiques reçus −10 % 2 pts          |
| **Porte-Étendard** | Rempart + Héraut       | Tank de moral      | PV +15 % · VOL +25 % · DÉF +10 %  | **Bannière** : aura, Moral +5 par tour et immunité à la Peur pour l'équipe           | Immunité Ébranlé 3 pts                     |
| **Lame-sort**      | Lame + Évocateur       | Dégâts mixtes      | ATQ +12 % · MAG +12 %             | **Lame chargée** : P 14, physique et de l'élément du héros ; déclenche les réactions | Attaques de base élémentaires 2 pts        |
| **Rôdeur**         | Lame + Héraut          | Dégâts et butin    | VIT +15 % · CRIT +8 · ESQ +5      | **Dérober** : vole un objet de la table de butin de la cible                         | Chance d'objet +25 % (multiplie) 3 pts     |
| **Ascète**         | Lame + Guérisseur      | Dégâts autonomes   | ATQ +15 % · PV +10 % · VOL +10 %  | **Paume** : P 11, rend 30 % des dégâts en PV (mains nues)                            | Poings : CRIT +10 sans arme 1 pt           |
| **Alchimiste**     | Évocateur + Guérisseur | Objets             | MAG +10 % · RÉS +10 % · VOL +10 % | **Mélange** : combine deux objets de la besace en un effet plus fort                 | Objets ×1,5 2 pts                          |
| **Oracle**         | Évocateur + Héraut     | Contrôle du temps  | VIT +20 % · MAG +10 %             | **Inversion** : échange la place de deux combattants dans l'ordre des tours          | Voit 12 tours à l'avance au lieu de 8 1 pt |
| **Lieur**          | Guérisseur + Héraut    | Maître de créature | VOL +20 % · VIT +10 %             | **Ordre du Pacte** : la créature liée joue tout de suite, à +20 % de puissance       | Jauge de fusion +20 % 2 pts                |

### Les 3 Voies du Pacte

Elles demandent une Voie avancée au rang Maître, le seuil d'alignement et d'avoir atteint l'étage 6. Un héros ne peut en ouvrir qu'une : celle de son alignement à ce moment-là.

### Bon Porte-Serment

Alignement +40 ou plus. Les Serments donnent 50 % de bonus en plus. Signature **Égide** : l'équipe ne peut pas tomber sous 1 PV pendant 1 tour. Passif : rompre un Serment ne coûte qu'un combat au lieu de trois.

### Neutre Arpenteur

Alignement entre −39 et +39. Utilise la face Bon ou Chaos de ses compétences deux fois par combat au lieu d'une. Signature **Bascule** : inverse la relation élémentaire d'une cible (une faiblesse devient une résistance et l'inverse), 2 tours.

### Chaos Dévoreur

Alignement −40 ou moins. Chaque tranche de 10 d'Emprise donne +3 % d'ATQ et de MAG. Signature **Festin** : P 18, rend 100 % des dégâts en PV, Emprise +3. Passif : la possession à 100 d'Emprise n'agit seule que 5 % des tours au lieu de 10 %.

Une Voie oubliée, secrète, attend dans un passage caché d'un étage. Les mods pourront en ajouter autant qu'ils veulent.

Synergies

## Créature, alignement et nombre de joueurs

### L'Accord avec la créature

Le rôle de la Voie principale du héros se compare au rôle que la créature a appris.

- **Même rôle** : la fusion est plus forte, puissance de fusion +20 %.
- **Rôles différents** : la fusion arrive plus vite, jauge de fusion +15 %.
- L'élément de la créature garde son effet déjà prévu : bonus de spécialiste sur les compétences de cet élément.

Changer de Voie change donc aussi la fusion : c'est un vrai levier de build.

### Les deux fusions qui manquaient

- **Tank + Tank, Citadelle** : l'équipe ne subit aucun dégât pendant 1 tour, puis la fusion encaisse 50 % des dégâts reçus par les alliés pendant 3 tours.
- **Soutien + Soutien, Chœur** : jauge +500 pour tous les alliés et durée de tous les buffs actifs doublée.

Elles complètent le tableau de fusion du dossier, où ces deux cases étaient « à définir ».

### L'alignement

- Les compétences à 3 faces suivent la règle déjà validée : le Bon donne, le Neutre équilibre, le Chaos prend.
- Les Voies du Pacte sont réservées à un alignement.
- L'alignement ouvre aussi des marchands différents (voir Économie).

### De 1 à 4 joueurs

- En Solitaire, le héros a 2 Voies secondaires : un Lame peut porter Guérisseur et Rempart à la fois.
- La créature peut tenir le rôle qui manque (règle du dossier).
- En coop, chaque joueur choisit ses Voies pour son héros. Aucune Voie n'est réservée à un seul héros.

Exemple chiffré

## Le build d'Aren au niveau 20

Aren a la Lame au rang Initié, le Rempart et le Héraut au rang Initié aussi. Il porte une hache Rare et une armure lourde.

### Ce qu'il porte

- **Principale** : Lame. Passifs gratuits : Maniement des armes, Œil du duelliste.
- **Secondaire** : Rempart, donc Défi, Coup de bouclier, Muraille et Fracas.
- **Passifs** (budget 5) : Robustesse 1 + Maniement lourd 1 + Voix portante 3 = 5.
- **Arme** : Hache Rare, niveau d'objet 20, forgée +3, affixes ATQ +6 % et CRIT +3.
- **Corps** : Cuirasse lourde Soignée, niveau 18, affixe PV +5 %.
- **Accessoire** : Anneau de cendre, Garde +8.

Hache = (6 + 1,2 × 20) × 1,25 hache × 1,2 Rare × 1,12 forge +3 = 50 ATQ ATQ = (70 + 50) × (1 + 0,20 Lame + 0,06) = 151 PV = (640 + 90) × (1 + 0,05 + 0,10 + 0,05) = 876 CRIT = 9 + 5 Lame + 5 Œil + 3 = 22 % PRÉ = 100 + 5 Lame − 5 hache = 100 % VIT = 40 × (1 − 0,05 lourd) = 38 Taille (P 12) sur DÉF 50, Perforation 15 % : 12 × 151 ÷ 10 × 100 ÷ (100 + 42,5) ≈ 127 avant élément, bonus et aléa

Sans Maniement lourd, la cuirasse perdrait 15 % de ses stats, car la Lame ne porte pas d'armure lourde. Ce point dépensé rend un tank-dégâts possible : c'est exactement le genre de choix qu'on veut.

L'arsenal

## Emplacements, familles et poids

| Héros · 6 emplacements | Stat de base au niveau d'objet n                                                        |
|------------------------|-----------------------------------------------------------------------------------------|
| Arme                   | ATQ ou MAG 6 + 1,2n                                                                     |
| Main gauche            | Bouclier : DÉF 3 + 0,8n, Garde 5 à 15. Focus : MAG 3 + 0,6n. Vide si arme à deux mains. |
| Tête                   | DÉF et RÉS 2 + 0,5n                                                                     |
| Corps                  | DÉF et RÉS 4 + n, PV 10 + 4n                                                            |
| Accessoire ×2          | Pas de stat de base : une propriété fixe et des affixes                                 |

| Créature · 2 emplacements | Contenu                                                                         |
|---------------------------|---------------------------------------------------------------------------------|
| Harnais                   | DÉF et RÉS 3 + 0,8n, PV 8 + 3n                                                  |
| Charme                    | Comme un accessoire, avec des affixes propres aux créatures (évolution, fusion) |

Le niveau d'objet suit le niveau des ennemis de l'étage : environ 1 à 8 à l'étage 1, 45 à 50 à l'étage 7. L'arme, la main gauche, la tête et le corps se voient sur le modèle 3D.

### Familles d'armes

| Famille    | Base      | Particularité                                             | Mains       |
|------------|-----------|-----------------------------------------------------------|-------------|
| Épée       | ATQ ×1,00 | PRÉ +5                                                    | 1           |
| Hache      | ATQ ×1,25 | Perforation 15 %, PRÉ −5                                  | 2           |
| Masse      | ATQ ×1,10 | Garde adverse −30 % contre ses coups                      | 1           |
| Lance      | ATQ ×1,10 | Malus de rangée arrière ×0,75 au lieu de ×0,5             | 2           |
| Dague      | ATQ ×0,75 | CRIT +8, VIT +5                                           | 1           |
| Arc        | ATQ ×0,90 | Aucun malus de rangée, ni pour le tireur ni pour la cible | 2           |
| Bâton      | MAG ×1,00 | Soins +10 %                                               | 2           |
| Focus      | MAG ×0,60 | En main gauche ; dégâts de son élément +10 %              | main gauche |
| Instrument | MAG ×0,70 | Buffs lancés +1 tour                                      | 1           |
| Poings     | —         | Sans arme ; l'Ascète en tire ses bonus                    | 0           |

### Poids des armures

- **Légère** : DÉF ×0,7, RÉS ×1,1, ESQ +2 par pièce.
- **Moyenne** : DÉF ×1, RÉS ×1.
- **Lourde** : DÉF ×1,4, RÉS ×0,8, VIT −5 % par pièce.

### Tout se porte, rien n'est interdit

Un héros peut porter n'importe quelle pièce. Si sa Voie principale ne l'autorise pas, la pièce perd **15 % de ses stats de base**, et c'est affiché. Le passif Maniement correspondant supprime cette perte, quelle que soit la Voie portée.

### Raretés

Les couleurs sont déjà prises par les éléments. Les raretés se lisent donc par un **métal** et un nombre de losanges, jamais par une couleur vive.

| Rareté            | Affixes                      | Stats de base | Forge max | Où la trouver                                      |
|-------------------|------------------------------|---------------|-----------|----------------------------------------------------|
| Commun · fer      | 0                            | ×1,00         | +3        | Boutiques, butin courant                           |
| Soigné · bronze   | 1                            | ×1,10         | +5        | Boutiques, butin                                   |
| Rare · argent     | 2                            | ×1,20         | +7        | Butin, élites, marchand itinérant                  |
| Épique · or       | 3                            | ×1,30         | +10       | Élites, gardiens, panoplies                        |
| Relique · cristal | 2 fixes + 1 propriété unique | ×1,35         | +10       | Une par gardien, plus les secrets. Nommée, unique. |

Exemple de Relique : **Sève-Mère**, bâton laissé par la Mère-Racine. MAG, soins +10 %, et chaque soin fait repousser la cible de 2 % de ses PV max pendant 2 tours.

### Affixes

Chaque affixe a une fourchette qui grandit avec le niveau d'objet. Le jeu affiche la valeur exacte, la fourchette possible et la **qualité** du tirage (où elle se place dans la fourchette, de 0 à 100 %). Les bonus en % vont dans le groupe des bonus additifs du Pacte : ils s'additionnent entre eux.

Plafond au niveau d'objet n = plafond au niveau 50 × (0,3 + 0,7 × n ÷ 50) Valeur tirée entre 50 % et 100 % du plafond

| Affixe               | Au niveau 50 | Emplacements              | Affixe                    | Au niveau 50 | Emplacements            |
|----------------------|--------------|---------------------------|---------------------------|--------------|-------------------------|
| ATQ ou MAG           | +6 à +12 %   | Arme, accessoire          | Perforation               | +5 à +10 %   | Arme                    |
| PV                   | +7 à +15 %   | Corps, tête, harnais      | Garde                     | +4 à +8      | Main gauche, accessoire |
| DÉF ou RÉS           | +8 à +16 %   | Armures                   | VOL                       | +6 à +12     | Tête, accessoire        |
| VIT                  | +3 à +6      | Corps léger, accessoire   | Dégâts d'un élément       | +8 à +15 %   | Arme, focus, charme     |
| PRÉ                  | +4 à +8      | Arme, tête                | Dégâts reçus d'un élément | −8 à −15 %   | Armures, harnais        |
| ESQ                  | +3 à +5      | Armure légère, accessoire | Pertes de Moral           | −8 à −15 %   | Tête, accessoire        |
| CRIT                 | +3 à +6      | Arme, accessoire          | Jauge de départ           | +100 à +200  | Accessoire              |
| DCRIT                | +12 à +25 %  | Arme                      | Soins donnés ou reçus     | +6 à +12 %   | Arme, accessoire        |
| Maîtrise gagnée      | +10 à +20 %  | Accessoire                | Jauge de fusion           | +8 à +15 %   | Charme                  |
| Emprise gagnée Chaos | −15 à −30 %  | Accessoire                | Points d'évolution        | +10 à +20 %  | Charme                  |

### Panoplies

Une panoplie Épique par étage (7) et une par Voie du Pacte (3). Deux pièces donnent un petit bonus, quatre pièces un effet qui change la façon de jouer. Exemple, **Écorce des Racines** : 2 pièces, DÉF +10 % ; 4 pièces, la règle de repousse de la Flore (5 % des PV max par tour) s'applique au porteur, et il devient faible au Feu comme une créature Flore.

Objets

## Consommables, besace et capture

Utiliser un objet en combat prend le tour. Chaque héros a une **besace de combat** de 6 emplacements, 5 objets par emplacement. Ce qu'on emporte est un choix, comme l'équipement. Hors combat, l'inventaire est illimité.

| Objet            | Effet                                                                                   | Prix   | Dès     |
|------------------|-----------------------------------------------------------------------------------------|--------|---------|
| Baume            | Rend 30 % des PV max                                                                    | 50     | Étage 1 |
| Grand baume      | Rend 60 % des PV max                                                                    | 220    | Étage 3 |
| Élixir           | Rend 100 % des PV et des PM, Moral +20                                                  | 900    | Étage 5 |
| Fiole d'éther    | Rend 30 % des PM max                                                                    | 80     | Étage 1 |
| Remède           | Retire un statut (poison, sommeil, paralysie, confusion, silence)                       | 40     | Étage 1 |
| Sel de courage   | Moral +30, retire la Peur                                                               | 120    | Étage 2 |
| Bandage          | Retire une Blessure grave                                                               | 150    | Étage 2 |
| Tonique          | Une stat +20 % pendant 3 tours (un tonique par stat)                                    | 100    | Étage 2 |
| Bombe d'élément  | Dégâts fixes de 12 × niveau d'objet, de son élément, sur une rangée ; ignore DÉF et RÉS | 15 × n | Étage 1 |
| Phénix de cendre | Ranime à 25 % des PV                                                                    | 600    | Étage 3 |

### Sceaux de Pacte (capture)

- **Sceau simple** : +0 point de capture · 30
- **Sceau tressé** : +15 points · 150
- **Sceau royal** : +30 points · 600
- **Sceau d'élément** : +25 points sur une créature de cet élément · 250

La chance exacte s'affiche avant de lancer le sceau, panique comprise (règle validée du Pacte).

### Ce qui ne s'achète pas

- **Essences d'élément** : +5 points d'évolution vers un élément pour une créature. Butin rare et gardiens.
- **Rite de purification** : Emprise −25. Un par étage, caché.
- **Éclats de Voie** : ouvrent les Voies avancées.
- **Objets clés** : ouvrent passages et étages.

Artisanat

## Forge, remodelage, gravure et démontage

Aucune opération ne peut échouer. On voit le résultat exact avant de payer, sauf pour le remodelage qui propose trois tirages et laisse garder l'ancien.

### Forge (+1 à +10)

Chaque niveau de forge : stats de base +4 % Coût du niveau k = 10 % du prix de base × k + k matériaux communs (dès +6 : 1 matériau rare) De +0 à +10 : 5,5 fois le prix de base

La limite dépend de la rareté (voir le tableau des raretés).

### Remodelage

- On choisit **un** affixe d'un objet. Ce sera toujours le même pour cet objet.
- Le jeu tire 3 nouvelles valeurs ou affixes ; on en garde un, ou l'ancien.
- Coût : 20 % du prix de base, puis ×1,5 à chaque fois sur le même objet.

Un objet presque parfait reste précieux, sans qu'on puisse tout refaire à l'infini.

### Gravure d'élément

Un **Noyau d'élément** (8 % sur les créatures de cet élément) grave une arme. Ses attaques de base et ses compétences physiques neutres prennent cet élément, avec les multiplicateurs de la Boussole. Une arme porte un seul élément ; regraver coûte un nouveau noyau.

### Démontage et recettes

- Démonter rend de la **Poussière de cristal** : 1, 3, 9, 27 selon la rareté. Elle paie la forge et les recettes.
- Chaque espèce de créature laisse 2 matériaux communs et 1 rare (dans le Bestiaire).
- Les recettes (consommables, sceaux, accessoires) se trouvent dans le monde. L'Alchimiste en double l'effet.

Économie

## Les Éclats, et ce qu'on peut se payer

La monnaie, ce sont les **Éclats** : des fragments de cristal, la même ressource que l'Empire arrache aux cœurs des tours. Chaque achat rappelle ce qui est en jeu. Il n'y a aucun achat en argent réel : tout se gagne en jouant.

Éclats par ennemi vaincu = 3 × son niveau Prix d'une pièce Commune = 25 × niveau d'objet (arme ×1,5 · accessoire ×1,2 · Soigné ×2 · Rare ×4) Revente : 25 % du prix (40 % pour un héros Neutre)

| Étage             | Niveau moyen | Éclats gagnés sur l'étage (4 héros) | Arme Commune | Équipement Commun complet d'un héros |
|-------------------|--------------|-------------------------------------|--------------|--------------------------------------|
| 1 Les Racines     | 5            | ≈ 2 250                             | 190          | 860                                  |
| 2 Les Bassins     | 12           | ≈ 5 400                             | 450          | 2 060                                |
| 3 La Fracture     | 19           | ≈ 8 550                             | 710          | 3 270                                |
| 4 Les Fournaises  | 26           | ≈ 11 700                            | 980          | 4 470                                |
| 5 Les Hauts-Vents | 33           | ≈ 14 850                            | 1 240        | 5 680                                |
| 6 Le Ciel captif  | 40           | ≈ 18 000                            | 1 500        | 6 880                                |
| 7 Le Faîte        | 47           | ≈ 21 150                            | 1 760        | 8 080                                |

Calcul sur environ 50 combats par étage de 3 ennemis. Avec 4 héros, les Éclats d'un étage paient les deux tiers d'un équipement Commun pour l'équipe : le butin et l'artisanat font le reste. En solo, il y a moins d'ennemis par groupe, donc moins d'Éclats, mais un seul héros à équiper.

### Boutiques

- Un marchand par hameau : Commun et Soigné, consommables, sceaux.
- Un marchand itinérant par étage, avec 3 pièces Rares qui changent à chaque montée d'étage.
- La Fosse (étage 4) : Jetons de la Fosse contre accessoires et cosmétiques.

### Marchands selon l'alignement

- Bon Confiance du hameau : prix −10 % et des **Offrandes**, objets bénis liés aux Serments.
- Neutre Troc : revente à 40 % au lieu de 25 %.
- Chaos Marché noir au poste de l'Empire : objets **Maudits**, un affixe très fort et un défaut, comme les Marques.

### Où va l'argent

La forge, le remodelage qui coûte de plus en plus cher, les sceaux et les consommables. Les soins au palier et les téléporteurs restent gratuits, pour ne pas punir l'exploration.

### Butin

| Source        | Chance d'objet                                                                       | Commun | Soigné | Rare | Épique    | Relique    |
|---------------|--------------------------------------------------------------------------------------|--------|--------|------|-----------|------------|
| Ennemi normal | 12 %                                                                                 | 70 %   | 25 %   | 5 %  | —         | —          |
| Élite         | 100 %                                                                                | —      | 55 %   | 35 % | 10 %      | —          |
| Gardien       | 100 %                                                                                | —      | —      | —    | 1 garanti | 1 garantie |
| Coffre        | Contenu fixe, placé à la main. Pas de hasard : un coffre a toujours le même contenu. |        |        |      |           |            |

### Persévérance

Chaque combat sans objet ajoute **+2 points** à la chance d'objet du suivant, jusqu'à ce qu'un objet tombe. La valeur est affichée. Les longues séries sans rien disparaissent, sans dé caché.

### En coop

Une bourse d'Éclats commune, et un butin **propre à chaque joueur** : chacun voit et ramasse ses objets, personne ne prend ceux des autres. Les échanges entre joueurs sont libres. En PvP classé, les niveaux et les objets sont ramenés au même niveau d'objet pour que le combat reste juste.

Modding

## Tout dans des fichiers de données

Rien de ce qui est sur cette page n'est écrit dans le code. Le jeu de base est le mod « base », et un mod peut ajouter une Voie, une famille d'arme ou un marchand sans toucher au reste.

| Fichier           | Contient                                                                                                                                              |
|-------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------|
| voies             | Rôle, parentes, conditions (rang, Éclat, alignement, étage), modificateurs, stats de Voie, armes et armures permises, compétences et passifs par rang |
| passifs           | Effet, coût en points, Voie d'origine                                                                                                                 |
| familles          | Familles d'armes et poids d'armures, multiplicateurs, mains, modèle 3D                                                                                |
| objets            | Pièces d'équipement, Reliques, consommables, sceaux, objets clés                                                                                      |
| raretes · affixes | Nombre d'affixes, plafonds au niveau 50, emplacements permis, groupe de bonus                                                                         |
| panoplies         | Pièces, bonus à 2 et à 4 pièces                                                                                                                       |
| boutiques         | Inventaires par hameau, conditions d'alignement, prix                                                                                                 |
| butin             | Tables par ennemi, élite, gardien et coffre ; Persévérance                                                                                            |
| recettes · forge  | Ingrédients, résultats, coûts de forge et de remodelage                                                                                               |

Chaque entrée a un identifiant stable et des clés de traduction, comme les créatures et les compétences déjà en place.

Vertical slice

## Ce qui entre dans la démo de l'étage 1

La démo est fixée : étage 1, en solo, 6 à 8 animaux, **4 Voies**. Voici l'équipement minimal qu'il lui faut, rien de plus.

### Voies

- Rempart, Lame, Guérisseur et Héraut, au rang Novice (la démo s'arrête vers le niveau 8 à 10).
- En solo, le héros a 2 Voies secondaires et des passifs d'autres Voies : la démo montre déjà le mélange.
- Les fusions Citadelle et Chœur, si la fusion est dans la démo.

### Arsenal

- Environ 20 pièces : épée, hache, bâton, instrument, bouclier, 3 poids d'armure.
- Raretés Commun à Rare, 8 affixes, la Relique Sève-Mère.
- Le marchand de Souchebrune, la forge jusqu'à +3, 6 consommables et le sceau simple.

Validé par jonathan le 28 novembre 2026

## Décisions

1.  On monte de rang par la Maîtrise gagnée en combat (60, 240, 720) et le niveau (10, 25, 45).Remplace l'ancienne règle des améliorations achetées. Reporté dans les Règles du Pacte.
2.  Une stat est à moitié prix si une de tes Voies au rang Initié ou plus la compte parmi ses stats.Reporté dans les Règles du Pacte.
3.  Tout équipement se porte ; hors de sa Voie, une pièce perd 15 % de ses stats de base.Les passifs Maniement suppriment cette perte.
4.  La démo a 4 Voies : Rempart, Lame, Guérisseur, Héraut. L'Évocateur s'ouvre à l'étage 2.Démo : étage 1, en solo, 6 à 8 animaux.
5.  Les raretés se lisent par un métal et des losanges, sans couleur vive.Les couleurs restent réservées aux éléments.
6.  La monnaie s'appelle les Éclats.Aucun achat en argent réel.
7.  En coop : bourse d'Éclats commune et butin propre à chaque joueur.Échanges libres entre joueurs.
8.  Les marchands changent selon l'alignement : Offrandes (Bon), Troc (Neutre), Marché noir (Chaos).
9.  En mode Solitaire, le héros a deux Voies secondaires.
10. Les fusions manquantes sont Citadelle (tank + tank) et Chœur (soutien + soutien).Valeurs à ajuster en test.

Pacte de Cendre · Voies et Arsenal v1 · validé le 28 novembre 2026 · s'appuie sur les Règles du Pacte, la Boussole des éléments, le Bestiaire et Le Reliquaire. Tous les chiffres sont des points de départ à vérifier avec le simulateur de combats.
