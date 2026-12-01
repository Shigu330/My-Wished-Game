<!-- Source : https://claude.ai/artifact/RKCBUsWBnoWa6M7jhpqXRD (exporté le 28 novembre 2026) -->

Pacte de Cendre · conception v0 · sans code

# Règles du Pacte

Les jeux de figurines et de rôle Warhammer sont réputés pour leurs règles détaillées : chaque unité a le même profil de stats, chaque coup passe par des étapes claires, et le moral compte autant que les PV. On reprend ces idées, pas leurs termes, et on les adapte au tour par tour avec des chiffres exacts affichés au joueur.

Ce qu'on retient

## Dix idées de Warhammer, passées au filtre du tour par tour

| Idée chez Warhammer                                | Pourquoi elle marche                                                           | Notre version                                                                                                  |
|----------------------------------------------------|--------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------|
| Garder · Le même profil pour tous                  | Un soldat, un monstre et un héros se comparent d'un coup d'œil.                | Héros, créatures et ennemis ont les mêmes 11 stats.                                                            |
| Garder · Toucher, puis blesser                     | Deux questions séparées : est-ce que ça touche, est-ce que ça perce.           | Précision contre Esquive, puis Attaque contre Défense.                                                         |
| Garder · Armure et perforation                     | Les armes lourdes ont un vrai rôle contre les cibles blindées.                 | La Perforation ignore un % de la Défense.                                                                      |
| Garder · Sauvegarde spéciale                       | Une protection que rien ne traverse, rare et précieuse.                        | La Garde : chance fixe de diviser un coup par deux, même face à la Perforation.                                |
| Garder · Moral, peur et terreur                    | Une armée peut perdre sans être morte.                                         | Une jauge de Moral par combattant, avec les états Ébranlé et Panique.                                          |
| Garder · Blessures critiques                       | Un gros coup laisse des séquelles précises, pas seulement des PV en moins.     | Table des Blessures graves quand un critique enlève plus de 25 % des PV max.                                   |
| Garder · Points de chance                          | Le joueur garde un recours contre un mauvais jet.                              | Fortune : une relance par héros et par combat.                                                                 |
| Garder · Corruption et mutations                   | Le Chaos donne du pouvoir et le fait payer.                                    | L'Emprise : plus on l'utilise, plus on gagne de Marques (un bonus fort et un défaut).                          |
| Garder · Carrières à paliers                       | On progresse dans un métier, et on peut en changer.                            | Les Voies (nos jobs) : 4 rangs gagnés par la Maîtrise, et les stats des Voies maîtrisées coûtent moitié moins. |
| Garder · Coût croissant des améliorations          | Se spécialiser coûte cher, s'étaler coûte moins : c'est le cœur du min-maxing. | La n-ième amélioration d'une même stat coûte n points.                                                         |
| Laisser · Dés à six faces et tables de comparaison | Pratique sur une table, opaque à l'écran.                                      | On calcule et on affiche des % exacts.                                                                         |
| Laisser · Déplacements et lignes de vue            | Pas de grille dans notre combat.                                               | Deux rangées, avant et arrière, suffisent.                                                                     |
| Laisser · Mort définitive par défaut               | Punitif sur un RPG long.                                                       | Proposée seulement en mode Exigeant (voir les questions).                                                      |

Le profil

## Onze stats, les mêmes pour tous

On part des 10 stats du prototype et on ajoute la **Volonté**, qui porte le moral, la peur et l'Emprise. Valeurs des quatre Appelés au niveau 1 et au niveau 50, avant les améliorations (3 points à placer par niveau) et l'équipement. Ce sont les chiffres du jeu (`donnees/combattants.json`, `donnees/voies.json`), arbitrés par jonathan le 29/11 : on garde l'échelle du jeu.

| Stat                       | Sert à                                                                | Niv. 1 | Niv. 50 | Limite |
|----------------------------|-----------------------------------------------------------------------|--------|---------|--------|
| **PV**                     | Points de vie. À 0, le combattant est à terre.                        | 105–160 | 600–650 | —      |
| **ATQ** Attaque            | Puissance des coups physiques.                                        | 8–15   | 75–85   | —      |
| **DÉF** Défense            | Réduit les dégâts physiques reçus.                                    | 7–14   | 55–65   | —      |
| **MAG** Magie              | Puissance des sorts et des soins.                                     | 6–16   | 75–85   | —      |
| **RÉS** Résistance         | Réduit les dégâts magiques reçus.                                     | 6–12   | 55–60   | —      |
| **VIT** Vitesse            | Remplit la jauge de tour : plus elle est haute, plus on joue souvent. | 8–14   | 28–34   | 200    |
| **PRÉ** Précision          | Chance de toucher, avant l'Esquive adverse.                           | 95 %   | 95 % (+ équipement) | 150 %  |
| **ESQ** Esquive            | Retire des % à la Précision de l'attaquant.                           | 3–12 % | 3–12 % (+ équipement) | 60 %   |
| **CRIT** Critique          | Chance de coup critique.                                              | 5–10 % | 5–10 % (+ équipement) | 75 %   |
| **DCRIT** Dégâts critiques | Multiplicateur d'un coup critique.                                    | +50–60 % | +50–60 % (+ équipement) | +200 % |
| **VOL** Volonté nouvelle   | Protège le Moral, résiste à la peur, freine l'Emprise.                | 10–18  | 40–48   | 200    |

Deux valeurs viennent des compétences et de l'équipement, pas du profil : la **Perforation** (0 à 60 % de Défense ignorée) et la **Garde** (0 à 40 % de chance de diviser un coup par deux).

Un coup, étape par étape

## Cinq étapes, toutes affichées

1

### Toucher

Chance de toucher = PRÉ de l'attaquant − ESQ de la cible bornée entre 20 % et 100 %

Les sorts qui visent une zone ignorent l'Esquive. Une cible Aveuglée perd 30 % de Précision.

2

### Base des dégâts

Défense effective = DÉF × (1 − Perforation) Base = Puissance de la compétence × ATQ × 2 × 30 ÷ (30 + Défense effective)

Pour un sort, on prend MAG et RÉS. La Puissance d'une compétence va de 0,4 à 3 (1 pour un coup simple). 30 de DÉF divise les dégâts par deux : 15 de DÉF = −33 %, 30 = −50 %, 60 = −67 %, 90 = −75 %. La Défense ne rend jamais intouchable.

3

### Multiplicateurs, dans cet ordre

Dégâts = Base × Élément (×2 / ×1,5 / ×1 / ×0,5, ou soin : voir la Boussole) × (1 + bonus %) (affinité, spécialiste, forme, buffs, Marques : ils s'additionnent) × Critique (DCRIT si critique) × Rangée (×0,5 sur la rangée arrière en mêlée, si la rangée avant est debout) × Garde (×0,5 si elle se déclenche) × Aléa (entre 0,95 et 1,05)

La règle d'or du min-maxing : les bonus d'un même groupe s'additionnent, les groupes se multiplient. Empiler +10 % sur +10 % rapporte peu ; ajouter un critique ou un élément qui domine rapporte beaucoup.

4

### Critique et Blessures graves

Après un coup qui touche, la chance de critique est égale à CRIT. Si le critique enlève plus de **25 % des PV max** de la cible, elle subit aussi une Blessure grave. Chacune des six a 16,7 % de chances :

| Blessure grave    | Effet                                | Durée   |
|-------------------|--------------------------------------|---------|
| Entaille profonde | Saignement : 5 % des PV max par tour | 3 tours |
| Sonné             | Perd son prochain tour               | 1 tour  |
| Jambe touchée     | VIT −25 %                            | 3 tours |
| Bras touché       | ATQ et MAG −20 %                     | 3 tours |
| Commotion         | PRÉ −20 %                            | 3 tours |
| Côtes fêlées      | DÉF −20 %, soins reçus −20 %         | 3 tours |

5

### Soins

Soin = (Puissance × MAG × 1,5 + 10) × (1 + bonus %), sans aléa

Les soins ne sont pas réduits par la Résistance et ne font pas de critique, sauf talent. Le drain du Chaos suit la formule des dégâts, puis rend une part de ce qu'il inflige.

Calculateur

## Ce que le joueur verra avant de valider

Change les valeurs : la prévision affichée en combat sera exactement celle-ci. Exemple de départ : l'Aigle royal (affinité Vent) lance une rafale sur un ennemi Flore.

Puissance compétence ATQ / MAG attaquant DÉF / RÉS cible Perforation % PRÉ attaquant % ESQ cible % CRIT % DCRIT % Bonus additifs % ÉlémentTotal +2 · ×2Domine · ×1,5Neutre · ×1Ne prend pas · ×0,5 PV max cible

Cible en rangée arrière (mêlée) La Garde de la cible se déclenche

Bonus de l'exemple : affinité Vent +10 % et héros spécialiste Vent +10 %.

Touche : **85 %**

Dégâts : **60–67**

Critique : **8 %**

Moyenne attendue : **56**

Blessure grave possible**Oui, sur critique**

Touche = 95 − 10 = 85 % DÉF eff = 15 × (1 − 0 %) = 15 Base = 1,2 × 22 × 2 × 30 ÷ (30 + 15) = 35,2 × élément 1,5 × (1 + 20 %) = 63,4 Aléa ±5 % → 60 à 67 Critique ×1,50 → 90 à 100 Seuil Blessure grave : 25 % de 160 = 40

L'ordre des tours

## Une jauge, pas des rounds

Chaque instant : jauge += VIT À 1 000, le combattant joue, puis repart à 0.

Un combattant à 40 de VIT joue deux fois plus souvent qu'un autre à 20. Les 8 prochains tours sont affichés en haut de l'écran : le joueur voit l'effet d'une Hâte ou d'un ralentissement avant de choisir.

### Ce qui modifie la jauge

- Hâte : +300 de jauge tout de suite.
- Ralentir (Boue) : −250 de jauge.
- Sonné : remis à 0.
- Compétence lourde : repart à −200 au lieu de 0.
- Début de combat : jauge de départ = VIT × 10, pour que les rapides ouvrent.

Le moral

## On peut perdre un combat sans tomber

Chaque combattant commence à **100 de Moral**. Les événements le font monter ou descendre. Toute perte est réduite par la Volonté.

Perte réelle = perte × 100 ÷ (100 + VOL)

| Événement                          | Moral       |
|------------------------------------|-------------|
| Un allié tombe                     | −15         |
| Ton héros tombe (pour sa créature) | −30         |
| Tu subis un critique               | −5          |
| Compétence de Peur ou de Terreur   | −20 / −35   |
| Ton camp est en sous-nombre        | −5 par tour |
| Un ennemi tombe                    | +10         |
| Inspiration (soutien Bon)          | +20         |

| État    | Seuil       | Effet                                                                   |
|---------|-------------|-------------------------------------------------------------------------|
| Normal  | 50 et plus  | Aucun                                                                   |
| Ébranlé | 25 à 49     | ATQ, MAG et PRÉ −10 %                                                   |
| Panique | moins de 25 | 30 % de chances de perdre son tour. Une créature sauvage tente de fuir. |

Les bêtes sauvages paniquées ouvrent un choix : les laisser fuir, ou tenter de les approcher. C'est le lien naturel avec la capture de créatures.

L'alignement

## Une jauge de −100 à +100

Le questionnaire du Bestiaire donne le point de départ (score × 20 : de −60 à +60). Les grands choix du récit le déplacent ensuite de 5 à 15 points.

−100 · −40 · 0 · +40 · +100

Chaos · Neutre · Bon

### Chaos L'Emprise

Une seconde jauge de 0 à 100. Chaque compétence Chaos utilisée l'augmente de 1 (réduit par la Volonté), certains choix de 5 à 10. À 25, 50 et 75, le héros reçoit une **Marque**, à choisir parmi deux tirées au hasard :

- Griffes : ATQ +15 %, PRÉ −10 %.
- Cuir de pierre : DÉF +20, VIT −10 %.
- Œil noir : CRIT +10 %, RÉS −15 %.
- Soif : drains +20 %, soins reçus −20 %.

À 100 : **Possédé**. Stats offensives +20 %, mais 10 % de chances par tour d'agir seul. Un rite rare fait redescendre l'Emprise.

### Neutre L'Équilibre

Pas de Marque ni de Serment. En échange :

- Entre −20 et +20 : +5 % à toutes les stats.
- Une fois par combat, utiliser la version Bon ou Chaos d'une compétence.
- Pertes de Moral −10 %.

C'est la voie la plus souple, et la seule qui garde l'accès aux deux faces.

### Bon Les Serments

À +40, +70 et +100, le héros prête un **Serment** : un bonus permanent, tant qu'il respecte une règle. S'il la rompt, il perd le bonus pendant 3 combats.

- Jamais en arrière : DÉF +15 % en rangée avant.
- Pas de coup bas : +10 % de dégâts, mais pas sur une cible paniquée.
- Nul ne tombe seul : soins +15 % sur un allié sous 30 % de PV.
- Pertes de Moral ×0,75, pour lui et ses voisins.

La progression

## Niveaux, améliorations et Voies

### À chaque niveau

- Gains fixes selon le rôle (un tank gagne plus de PV et de DÉF).
- **3 points d'amélioration** à dépenser librement.

Coût de la n-ième amélioration d'une stat = n points (moitié prix, arrondi au-dessus, si une de tes Voies au rang Initié ou plus compte cette stat)

La 10e amélioration d'ATQ coûte 10 points ; la 1re de VIT n'en coûte qu'un. Spécialiser coûte cher, compléter son profil coûte peu : c'est là que le min-maxing se joue.

### Taille d'une amélioration

|                         |      |
|-------------------------|------|
| PV                      | +10  |
| ATQ, DÉF, MAG, RÉS, VOL | +2   |
| VIT                     | +1   |
| PRÉ, ESQ, CRIT          | +1 % |
| DCRIT                   | +5 % |

### Les Voies (nos jobs)

Chaque Voie a **4 rangs** : Novice, Initié, Maître, Légende. On monte d'un rang quand la Voie a gagné assez de **Maîtrise** en combat (60, 240, 720 au total) et que le héros a atteint un niveau (10, 25, 45). Chaque combat gagné donne 2 + le numéro de l'étage en Maîtrise à la Voie principale (élite ×3, gardien ×10), et 25 % de ce gain à la Voie secondaire. On change de Voie librement hors combat : les améliorations restent, les compétences des rangs atteints aussi. Détail complet : [Voies et Arsenal](https://claude.ai/artifact/5uXifYAWM6cYg3fnhNujEC).

Règle modifiée le 28 novembre 2026 : avant, le rang dépendait des améliorations achetées dans les stats de la Voie.

Les créatures suivent les mêmes règles d'amélioration, mais leurs compétences viennent des éléments appris (voir le Bestiaire), pas des Voies.

Fortune

## Le recours contre la malchance

Chaque héros a **1 point de Fortune par combat**. Il permet de relancer un jet le concernant : toucher, critique, Blessure grave, perte de tour par Panique. Un talent ou un Serment peut en donner un deuxième.

Tranché le 28 novembre 2026

## Décisions

1.  La Volonté devient la 11e stat.Elle donne un contre-jeu au moral, à la peur et à l'Emprise.
2.  L'ordre des tours suit une jauge continue.Les 8 prochains tours sont affichés ; la Vitesse compte vraiment.
3.  Aucun jet de dé n'est montré : le joueur voit de vrais pourcentages.Avant d'agir : « Touche 85 % · 66–80 dégâts · Critique 8 % ». Dans le journal : « Touché (85 %) · 73 dégâts ». Jamais de dé, de face ou de nombre tiré.
4.  Un mode Exigeant, avec mort définitive et points de Destin, est proposé en option.Il se choisit seulement au début de la partie.
5.  Les Marques du Chaos se voient sur le modèle 3D du héros et de sa créature.C'est le prix visible du pouvoir.
6.  Une créature sauvage paniquée est plus facile à capturer.Le jeu de moral est récompensé.

Pacte de Cendre · Règles v0 · s'appuie sur la Boussole des éléments et le Bestiaire du Pacte. Inspiré des principes des jeux Warhammer, sans reprendre leurs termes ni leurs contenus.
