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
| P-8 | N5 | souhaitable | Reste du lot 7 de l'audit : cris des 15 animaux, transitions musicales, mesure des performances | à faire | à écrire au moment de prendre le point |
| P-10 | N3 | démo | Parcours automatisé de la tour dans le vrai jeu (pour E-1) | à faire (après P-3 et P-4) | `tests/parcours_tour.gd` lancé avec fenêtre sur le PC : nouvelle partie, chaque zone des 7 étages visitée, chaque combat obligatoire joué en auto, l'écran de fin s'affiche ; 0 `SCRIPT ERROR` dans godot.log, une capture par zone vérifiée, sauvegarde, options et succès inchangés (empreintes) |
| P-11 | N6 | démo | Tenues Quaternius (paysan, paysanne, rôdeur, rôdeuse) sur des PNJ des hameaux (choix de jonathan le 30/11 : PNJ, pas les héros) | fait (PR #36 ; captures `C:\MyGame\captures\tenues\` vérifiées par l'IA : tête, rien ne traverse, Idle/Walk/Run, en jeu au hameau) | des habitants des hameaux portent ces tenues sur un corps Quaternius (Universal Base Character, CC0) animé par UAL1 ; captures `tests/capture_betes.gd`-like sous 4 angles, rien ne traverse, tête présente ; licences notées |
| P-12 | N5 | souhaitable | Masse KayKit (hammer_C) tenue par le manche : 13 réglages essayés (position, retourner, objet_rotation, prise poing), aucun correct ; la masse reste en formes simples | en attente (règle des trois échecs : revoir l'origine du modèle ou ajouter un décalage de prise le long du manche dans personnages.gd) | la main en bas du manche, tête en haut, en main et au repos, captures vérifiées |
| P-23 | N5 | démo | Renommer les héros et les créatures (demande de jonathan du 30/11) | testé (IA, 30/11) : `tests/test_noms.gd` 44 OK ; captures `docs/captures/renommer/` vérifiées par l'IA (saisie, héros et créature renommés, nom repris dans la liste et le lien) | menu Équipe, fiche d'un héros, de sa créature ou d'une créature portée, et onglet Réserve → bouton « Renommer », saisir un nom (1 à 16 lettres), Entrée → le nouveau nom s'affiche partout (menu, combat, HUD, dialogues où l'Appelé est nommé, écrans de fin, menu Charger), reste après sauvegarde et chargement, et après l'Éveil ou la Forme d'une créature ; un nom vide rend le nom d'origine. Test `tests/test_noms.gd` + capture `tests/capture_menu_equipe.gd` vérifiée |
| P-24 | N6 | démo | Personnaliser l'apparence des héros avec les ressources déjà là : teinte des cheveux, teinte de la tenue, couleur de la cape, casque visible ou non (demande de jonathan du 30/11) | à faire (après P-23) | menu Équipe › fiche d'un héros › « Apparence » → choisir dans une palette → le portrait 3D, la carte et l'arène montrent le changement, gardé dans la sauvegarde ; « D'origine » rend l'apparence de départ ; captures vérifiées sous 4 angles |
| P-9 | N6 | plus tard | Pêche aux Bassins, arbre complet des Voies | à faire | à écrire au moment de prendre le point |

## Idées à arbitrer

| ID | Idée | Origine et nombre de mentions | Arbitrage |
|---|---|---|---|
| I-2 | Personnalisation complète des personnages : coiffures, visages, tenues et morphologie au choix, apparence des créatures (pelage, accessoires), apparence d'arme différente de l'arme portée. Prises déjà là : même squelette VRM, apparence décrite en données (`apparences.json`), personnalisation rangée par héros dans la sauvegarde | jonathan, 28/11 (refonte des Appelés) et 30/11 : 2 mentions | plus tard (vision) ; la partie faisable avec les ressources présentes est P-24 |

Les idées validées pour « plus tard » avant ce fichier sont dans la mémoire du projet (vision, `vision-plus-tard-audit`). On les rattache ici quand elles reviennent.

## Essais en jeu

L'IA joue chaque essai d'abord elle-même dans le vrai jeu et note sa preuve. jonathan juge le ressenti en séances de 15 à 20 minutes, groupées par lieu. Il lui suffit de répondre « ok E-n », « pas ok E-n : … » ou « pas pu E-n ». Son avis l'emporte toujours.

| ID | Version (commit ou export) | Prérequis → geste → résultat attendu | Essai de l'IA (preuve) | Ressenti de jonathan | État |
|---|---|---|---|---|---|
| E-1 | export actuel sur le PC | nouvelle partie → jouer la tour de l'étage 1 à la fin de l'étage 7 → aucun plantage ni blocage, la fin s'affiche selon les choix | | | à faire |
| E-2 | 68d9953 (export 08:36) | un combat à l'étage 1, puis un combat de gardien → les effets de sorts s'affichent sur la bonne cible, et la musique change entre exploration, combat et gardien | 30/11, IA sur le PC, combat auto contre 2 sangliers (8,5 s) puis la Mère-Racine (40 s) : chaque effet sur la bonne cible (slash, projectile du renard, griffe, critique) ; musique combat puis gardien_mere_racine OK. Deux défauts trouvés → PR #32 : hameau qui jouait « racines » (troncons() perdait « musique ») et 4 ERROR « Lambda capture was freed » en fin de combat. Captures `C:\MyGame\captures\kobo\e2_*`  Revérifié par l'IA sur 384d589 (PR #32, fusionnée 9511452) : « hameau » au hameau, sangliers 6,7 s, Mère-Racine 41,4 s, 57 effets, 0 ERROR. | | fait (IA) ; ressenti de jonathan à venir |

**Plafond** : PR de contenu fusionnées et pas encore essayées en jeu (ni par l'IA, ni par jonathan) : **2** sur 8 (P-1, P-2).

## Décisions

Les décisions de conception déjà prises sont dans `docs/conception/` et dans la mémoire du projet. Les nouvelles décisions de méthode ou de portée sont notées ici, datées, avec leur auteur.

| ID | Date et auteur | Décision | Remplace |
|---|---|---|---|
| D-1 | 30/11, jonathan | Appliquer au projet 9 idées de la méthode Tensho : CLAUDE.md, « fait quand », essais E-, plan et idées numérotés, trois échecs, natures et un seul contenu en cours, plafond d'essais, tests juges, règles changées seulement sur accord | — |
| D-2 | 30/11, jonathan | Les essais en jeu faits par l'IA dans le vrai jeu comptent comme validation et pour le plafond. jonathan garde le ressenti, et son avis l'emporte. | D-1 en partie (« validé en jeu » réservé à jonathan) |
