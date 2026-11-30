# Suivi du projet : plan, idées, essais

Ce fichier est tenu par l'IA. Les règles sont dans `CLAUDE.md` (« Méthode de travail »). Les identifiants ne changent jamais, même une fois le point fermé.
Avant de modifier ce fichier, on le relit sur `main` à jour, parce que plusieurs fils peuvent y écrire.

**Natures**, dans l'ordre de priorité : N1 sauvegardes et données · N2 corrections · N3 outils · N4 dette · N5 amélioration · N6 nouveau contenu.
**Classes** : démo (indispensable pour la démo) · souhaitable · plus tard (hors démo, voir la vision).
**États** : à faire · en cours · en attente (de quoi ?) · fait (avec sa preuve : PR, test, capture, essai E-…).

## Contenu en cours

**Intégration des packs itch restants** (ordre validé par jonathan le 30/11 : effets, musiques, Kobo, armes et tenues) : tous intégrés le 30/11 (P-1 à P-4, P-11). Reste le ressenti de jonathan (E-2) avant de fermer ce contenu ; seule la masse KayKit (P-12) est en attente.

## Plan

| ID | Nature | Classe | Résultat attendu | État | Fait quand… / preuve |
|---|---|---|---|---|---|
| P-1 | N6 | démo | Effets de sorts Binbun FX en combat | fait | branche `effets-binbun` fusionnée ; essai E-2 |
| P-2 | N6 | démo | Musiques JRPG Alkakrab (titre, étages, hameaux, combat, gardiens, fin) | fait (7dbd593, export 08:28 ; titre et étage 1 jouent et bouclent, 0 erreur) ; reste à vérifier la musique du hameau dans E-2 | réglages, crédits et licence : commit 454cefc ; fait quand les 12 fichiers sont sur `main` (vérifié par `git ls-remote` + LFS), le menu titre et une zone jouent leur musique en boucle sans erreur dans l'export ; essai E-2 |
| P-3 | N6 | démo | Animaux Kobo à la place des créatures IA correspondantes (sanglier → inoshishi, blaireau → tanuki ; les 4 autres Kobo n'ont pas de créature IA en face) | fait (3e8dc1d + 68d9953, export 08:36 ; captures `C:\MyGame\captures\kobo\` vérifiées par l'IA : orientation, taille, sol, 6 animations, arène) | chaque animal remplacé se voit sur la carte et dans l'arène (captures `tests/capture_betes.gd` vérifiées sous tous les angles : face, profil, dos, marche, attaque, coup, mort ; rien d'enfoncé dans le sol ; tourné vers l'avant), licence notée dans `SOURCES.txt` |
| P-4 | N6 | démo | Armes KayKit des personnages : épée (sword_B), sabre (sword_C), hachette, bâton, arc, lance, dague ; bouclier rond d'origine (KayKit n'en a pas). Tenues Quaternius : voir P-11 | fait (PR armes-kaykit, d494aa5 ; captures `C:\MyGame\captures\armes\v2` et `v3` vérifiées par l'IA : en main, au repos, aucun objet qui traverse ; lance du soldat tenue au poing ; bidon de cristal collé au dos) | les 4 héros portent leur arme en main et dans le dos sans traverser le corps (captures `tests/capture_arme.gd`, options propre/repos), licences notées |
| P-5 | N3 | démo | Lots d'images IA, un modèle par groupe (PR #24) | en attente (relecture et fusion) | PR #24 à jour avec main et fusionnée |
| P-6 | N5 | souhaitable | Reste du lot 2 « combat lisible » : arène dans le décor, ressenti des coups, ordre des tours au survol | à faire | à écrire au moment de prendre le point |
| P-7 | N5 | souhaitable | Lot 5 « image » de la refonte (shader commun, lumière, LUT par étage) | à faire | à écrire au moment de prendre le point |
| P-8 | N5 | souhaitable | Reste du lot 7 de l'audit : cris des 15 animaux (6 cris sur 21 au 30/11), courtes fanfares d'entrée et de sortie de combat (les fondus existent déjà dans `sons.gd`), mesure des à-coups sur les 7 étages (l'outil ne parcourt que l'étage 1) | à faire | à écrire au moment de prendre le point |
| P-10 | N3 | démo | Parcours automatisé de la tour dans le vrai jeu (pour E-1) | à faire (après P-3 et P-4) | `tests/parcours_tour.gd` lancé avec fenêtre sur le PC : nouvelle partie, chaque zone des 7 étages visitée, chaque combat obligatoire joué en auto, l'écran de fin s'affiche ; 0 `SCRIPT ERROR` dans godot.log, une capture par zone vérifiée, sauvegarde, options et succès inchangés (empreintes) |
| P-11 | N6 | démo | Tenues Quaternius (paysan, paysanne, rôdeur, rôdeuse) sur des PNJ des hameaux (choix de jonathan le 30/11 : PNJ, pas les héros) | fait (PR #36 ; captures `C:\MyGame\captures\tenues\` vérifiées par l'IA : tête, rien ne traverse, Idle/Walk/Run, en jeu au hameau) | des habitants des hameaux portent ces tenues sur un corps Quaternius (Universal Base Character, CC0) animé par UAL1 ; captures `tests/capture_betes.gd`-like sous 4 angles, rien ne traverse, tête présente ; licences notées |
| P-12 | N5 | souhaitable | Masse KayKit (hammer_C) tenue par le manche : 13 réglages essayés (position, retourner, objet_rotation, prise poing), aucun correct ; la masse reste en formes simples | en attente (règle des trois échecs : revoir l'origine du modèle ou ajouter un décalage de prise le long du manche dans personnages.gd) | la main en bas du manche, tête en haut, en main et au repos, captures vérifiées |
| P-23 | N2 | démo | Murs respectés par tout ce qui bouge (demande de jonathan, 30/11) : les PNJ (`pnj.gd`), les rondes impériales (`ronde.gd`), la faune (`faune.gd`) et les ennemis de la carte (ronde par tween dans `zone_base.gd`) avançaient sans tester les collisions et traversaient murs, maisons et rochers. Le héros, lui, est un CharacterBody3D | fait (testé par l'IA dans le cloud : `tests/test_murs.gd` 10/10, l'ancien code échoue 4/9 ; `tests/releve_murs.gd` sur les 7 étages : 0 marcheur dans un solide sur 76, contre 5 avec l'ancien code aux étages 1 et 4 ; un sanglier posé dans un tronc au Bois est décalé hors du tronc). Reste à voir en jeu sur le PC (E-3) | `scripts/monde/pas.gd` : chacun glisse le long des murs et change de but s'il est bloqué ; `tests/test_murs.gd` : il ne dépasse jamais le mur et continue à bouger ; relevé des 7 étages : 0 dans un solide ; tests existants verts |
| P-9 | N6 | démo | Pêche aux Bassins, arbre complet des Voies (D-3) | à faire (après le contenu en cours) | à écrire au moment de prendre le point |
| P-13 | N5 | démo | Audit RPG, combat : « Faille », toucher une faiblesse recule la jauge de la cible, dans les deux sens | à faire | à écrire au moment de prendre le point ; mesure au simulateur avant et après |
| P-14 | N5 | démo | Audit RPG, confort : « Répéter le tour » en combat (les ordres du tour précédent) | à faire | à écrire au moment de prendre le point |
| P-15 | N6 | démo | Audit RPG, montures : monture simple pour 5 grandes espèces au stade d'Éveil (cerf, loup, sanglier, ours, aigle), hors combat seulement | à faire (après le contenu en cours) | à écrire au moment de prendre le point |
| P-16 | N3 | démo | Audit RPG, économie : courbe de l'argent au simulateur (éclats gagnés contre prix, étage par étage) | à faire | à écrire au moment de prendre le point |
| P-17 | N3 | démo | Audit RPG, rythme : carte du temps par section des 7 étages pendant le parcours complet (avec P-10) | à faire | à écrire au moment de prendre le point |
| P-18 | N5 | démo | Audit RPG, équilibrage : vérifier que chacun des 7 gardiens force un choix différent (statut, élément, rangée, Moral) | à faire | à écrire au moment de prendre le point |
| P-19 | N5 | souhaitable | Audit dossier (29/11) : la trentaine de points « mineurs » jamais repris (ex. pas d'action « Fuir », plafonds de stats, rareté sans losanges, Sorin « Le Fané » / « Brume ») | à faire | à écrire au moment de prendre le point ; les trier d'abord un par un |
| P-20 | N4 | démo | Dossier de conception remis d'accord avec les arbitrages de l'audit du 29/11 (validés par jonathan) : plus de PM dans Voies et Charte, échelle de stats et de PV du jeu dans les Règles (30 de DÉF = moitié, ~650 PV au niveau 50), équilibrage solo par budget de menace | à faire | `grep -w PM docs/conception/*.md` ne trouve plus rien ; les Règles donnent les chiffres de `scripts/combat/regles.gd` ; PDF régénéré ; trouvé par la vérification des audits du 30/11 (absent de P-13 à P-19) |
| P-21 | N5 | démo | Textures du monde (demande de jonathan, 30/11) : sol avec relief et rugosité (cartes normal et roughness Poly Haven CC0), marches et escaliers en vraie pierre ou bois (modèles KayKit Dungeon ou texture), murs, paroi et décors moins plats. Lié à P-7 (lot « image ») | à faire | pour chaque étage, une capture avant/après au même endroit (sol, escalier de sortie, paroi, un décor) par `tests/capture_horizon.gd` ou une capture dédiée, vérifiée par l'IA sous 3 angles ; aucune marche qui flotte ou s'enfonce ; aucune image au-dessus de 34 ms en plus dans `mesure_chargement.gd` ; licences dans `SOURCES.txt` et `credits.json` |
| P-22 | N6 | démo | Monstres propres à chaque étage, selon l'élément de l'étage, comme une tour tutoriel où chaque étage apprend son élément (demandes de jonathan, 30/11 ; aujourd'hui les étages mélangent, ex. étage 1 Flore : rainette Eau, hermine Foudre, sanglier Faune). Il n'y a que 3 animaux par élément : il faut 2 à 3 nouveaux monstres par élément (40 des 55 modèles Quaternius CC0 de `assets/monstres` ne servent pas). Ordre : 1 Flore, 2 Eau, 3 Terre, 4 Feu, 5 Vent, 6 Foudre, 7 Faune | à faire (choix D-3 de jonathan) | sur chaque étage, les bêtes sauvages des rencontres, chasses et rôdeurs sont de l'élément de l'étage selon le choix de jonathan (vérifié par un test qui lit `groupes.json` et les zones) ; au moins 5 types de bêtes par étage ; nouveaux monstres ajoutés par les données (`combattants.json`, `groupes.json`, `modeles.json`) ; captures carte + arène vérifiées sous tous les angles ; simulateur d'équilibrage sans baisse de difficulté (victoires ≤ valeur actuelle) ; licences notées |

## Idées à arbitrer

| ID | Idée | Origine et nombre de mentions | Arbitrage |
|---|---|---|---|
| I-1 | Une grande ville une fois la tour finie (le Dehors) | jonathan, 30/11, 1 mention | plus tard (vision, hors démo). Prise d'architecture : les zones se chargent déjà par tronçons (`etage.gd`, `etages.json`) ; une ville = un « étage » de surface avec plus de tronçons et de PNJ. À vérifier au moment de la vision : nombre de PNJ animés en même temps (mesure des performances, P-8) |

Les idées validées pour « plus tard » avant ce fichier sont dans la mémoire du projet (vision, `vision-plus-tard-audit`). On les rattache ici quand elles reviennent.

## Essais en jeu

L'IA joue chaque essai d'abord elle-même dans le vrai jeu et note sa preuve. jonathan juge le ressenti en séances de 15 à 20 minutes, groupées par lieu. Il lui suffit de répondre « ok E-n », « pas ok E-n : … » ou « pas pu E-n ». Son avis l'emporte toujours.

| ID | Version (commit ou export) | Prérequis → geste → résultat attendu | Essai de l'IA (preuve) | Ressenti de jonathan | État |
|---|---|---|---|---|---|
| E-1 | export actuel sur le PC | nouvelle partie → jouer la tour de l'étage 1 à la fin de l'étage 7 → aucun plantage ni blocage, la fin s'affiche selon les choix | | | à faire |
| E-2 | 68d9953 (export 08:36) | un combat à l'étage 1, puis un combat de gardien → les effets de sorts s'affichent sur la bonne cible, et la musique change entre exploration, combat et gardien | 30/11, IA sur le PC, combat auto contre 2 sangliers (8,5 s) puis la Mère-Racine (40 s) : chaque effet sur la bonne cible (slash, projectile du renard, griffe, critique) ; musique combat puis gardien_mere_racine OK. Deux défauts trouvés → PR #32 : hameau qui jouait « racines » (troncons() perdait « musique ») et 4 ERROR « Lambda capture was freed » en fin de combat. Captures `C:\MyGame\captures\kobo\e2_*`  Revérifié par l'IA sur 384d589 (PR #32, fusionnée 9511452) : « hameau » au hameau, sangliers 6,7 s, Mère-Racine 41,4 s, 57 effets, 0 ERROR. | | fait (IA) ; ressenti de jonathan à venir |
| E-3 | branche murs-deplacements | export à jour → aller au hameau de Souchebrune, puis au Bois de Cendre et au Poste → regarder les PNJ qui se promènent, les rondes et les bêtes près des maisons, des arbres et des palissades : aucun ne passe à travers ; ils longent l'obstacle ou repartent ailleurs | | | à faire |

**Plafond** : PR de contenu fusionnées et pas encore essayées en jeu (ni par l'IA, ni par jonathan) : **2** sur 8 (P-1, P-2).

## Décisions

Les décisions de conception déjà prises sont dans `docs/conception/` et dans la mémoire du projet. Les nouvelles décisions de méthode ou de portée sont notées ici, datées, avec leur auteur.

| ID | Date et auteur | Décision | Remplace |
|---|---|---|---|
| D-1 | 30/11, jonathan | Appliquer au projet 9 idées de la méthode Tensho : CLAUDE.md, « fait quand », essais E-, plan et idées numérotés, trois échecs, natures et un seul contenu en cours, plafond d'essais, tests juges, règles changées seulement sur accord | — |
| D-2 | 30/11, jonathan | Les essais en jeu faits par l'IA dans le vrai jeu comptent comme validation et pour le plafond. jonathan garde le ressenti, et son avis l'emporte. | D-1 en partie (« validé en jeu » réservé à jonathan) |
| D-3 | 30/11, jonathan | La pêche aux Bassins et l'arbre complet des Voies vont dans la démo, comme l'audit face aux meilleurs RPG les classait. | classement « plus tard » de P-9 |
| D-3 | 30/11, jonathan | Monstres par étage (P-22) : toutes les bêtes sauvages d'un étage ont l'élément de l'étage ; les soldats de l'Empire gardent leur propre élément (ils viennent d'en haut). Sur un étage, on n'apprivoise donc que ses 3 animaux. | — |
| D-4 | 30/11, jonathan | Monstres (P-22) : 12 par étage (84 en tout, autant par élément), avec Éveil et Forme. Tous apprivoisables sauf les humains ; certains sont des « apprivoisements spéciaux » avec moins d'évolutions (pas légendaires). Compétences : environ 500 dans la démo, 1 000 dans le jeu complet, avec des façons d'apprendre variées (niveau, Voie, coup reçu, arme portée, maîtres, parchemins, défis). Étages environ 2 fois plus grands, chemins moins directs (boucles, impasses récompensées, raccourcis). Ordre : murs (P-23), puis étages (taille, chemins, textures), puis monstres et compétences étage par étage | D-3 en partie (on apprivoise les 12 monstres de l'étage, plus seulement ses 3 animaux) |
| D-5 | 30/11, jonathan | Compétences : un système de renforcement d'une compétence existante (elle monte en rangs : puissance, effet, coût, portée…) plutôt que d'ajouter la même compétence en plus forte. Les ~500 compétences de D-4 sont donc toutes différentes, sans « Flammèche II ». Fusion de compétences possible aussi (jonathan, même jour) : deux compétences d'éléments différents donnent une compétence de la forme combinée, comme dans la Boussole (Vent + Eau = Orage) | — |
