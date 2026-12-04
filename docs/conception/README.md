# Dossier de conception : Pacte de Cendre

*Pacte de Cendre* est un titre de travail. Le jeu est un RPG 3D original qui mêle la collection de créatures et les jobs d'équipe. Ce dossier rassemble toute la conception validée au 28 novembre 2026.

**Pour tout lire d'un coup :** [dossier-de-conception-complet.pdf](dossier-de-conception-complet.pdf). C'est un seul PDF de 137 pages, avec un sommaire et des signets. C'est le fichier à partager.

## Les documents

| # | Document | Contenu | Markdown | Page en ligne |
| --- | --- | --- | --- | --- |
| 01 | Dossier de démarrage | Vision, choix de départ, systèmes clés, décisions | [01-dossier-demarrage.md](01-dossier-demarrage.md) | [lien](https://claude.ai/artifact/GpoEaa8P5LkgmCUhZDQf6e) |
| 02 | Scénario : L'Aube des Aubrins | Peuple, Empire, trois actes, Appelés, fins | [02-scenario.md](02-scenario.md) | [lien](https://claude.ai/artifact/7M6gtiLzXZM5BKeGoku8kQ) |
| 03 | Le Reliquaire | Le monde : la tour de 7 étages, les gardiens, le Dehors | [03-le-reliquaire.md](03-le-reliquaire.md) | [lien](https://claude.ai/artifact/1Nsz2agD2oHNR3x8TdE4rB) |
| 04 | Étage 1 : Les Racines | Contenu de la démo : zones, créatures, gardien | [04-etage-1-les-racines.md](04-etage-1-les-racines.md) | [lien](https://claude.ai/artifact/MfCUu3wsipYHNPTHPheQa4) |
| 05 | Boussole des éléments | Les 7 éléments, leurs relations, les formes | [05-boussole-des-elements.md](05-boussole-des-elements.md) | [lien](https://claude.ai/artifact/SFpGTDBeXxNLpjTpQYd7wT) |
| 06 | Bestiaire du Pacte | Questionnaire d'ouverture, les 21 animaux | [06-bestiaire.md](06-bestiaire.md) | [lien](https://claude.ai/artifact/1NtMCd5fic2rUUX42j5dxe) |
| 07 | Règles du Pacte | Stats, formules de combat, moral, alignement | [07-regles-du-pacte.md](07-regles-du-pacte.md) | [lien](https://claude.ai/artifact/RKCBUsWBnoWa6M7jhpqXRD) |
| 08 | Voies et Arsenal | Jobs, équipement, artisanat, économie | [08-voies-et-arsenal.md](08-voies-et-arsenal.md) | [lien](https://claude.ai/artifact/5uXifYAWM6cYg3fnhNujEC) |
| 09 | Charte visuelle et sonore | Direction artistique, interface, musique | [09-charte-visuelle-et-sonore.md](09-charte-visuelle-et-sonore.md) | [lien](https://claude.ai/artifact/KfZgNmLrzkd9HQaNnywCva) |
| 10 | Plan de production | Phases, démo, multijoueur, risques, budget | [10-plan-de-production.md](10-plan-de-production.md) | [lien](https://claude.ai/artifact/V8L9CFxGDuqpfsAN4NgKQS) |
| 11 | Annexe : ressources 3D | Sources gratuites de modèles et licences | [11-annexe-ressources-3d.md](11-annexe-ressources-3d.md) | |
| 12 | Évolutions mythiques | Le mythe réel derrière chaque éveil et chaque forme légendaire, légendaires uniques | [12-evolutions-mythiques.md](12-evolutions-mythiques.md) | [lien](https://claude.ai/artifact/YJUen3Gk7g1tU9EWRGHAAv) |
| 13 | Bible de style (brouillon) | Le style 3D figé avant la production : finition, palette par étage, lumière sous terre, échelle, fiches par famille, blocs de l'Atelier | [13-bible-de-style.md](13-bible-de-style.md) | |

## Formats

- **PDF** : la version complète et mise en page, à partager.
- **Markdown** (`.md`) : le texte de chaque document, lisible directement sur GitHub. Les schémas dessinés (cercle des éléments, coupe de la tour…) n'y figurent pas : ils sont dans le PDF et dans les pages HTML.
- **HTML** (dossier [`html/`](html/)) : les pages d'origine. Ouvre-les dans un navigateur pour retrouver les schémas et les outils interactifs (simulateur d'évolution du bestiaire, calculateur de dégâts des Règles).

## Mise à jour

Les pages en ligne restent la source de vérité pendant la conception. Ce dossier en est une copie datée du 28 novembre 2026 : il faut le régénérer quand une page change.

Le guide technique pour créer des mods est à part : [../MODDING.md](../MODDING.md).

## Décisions du 29 novembre 2026 (après l'audit de la démo)

Ces choix, validés par Jonathan, priment sur le texte des documents ci-dessus. Quand il dit autre chose, c'est le jeu qui fait foi. Le 30 novembre, les fichiers Markdown (01, 04, 06, 07, 08, 09) ont été corrigés dans ce sens (SUIVI P-20) ; les versions HTML et le PDF restent la copie du 28 novembre.

- **Pas de PM.** Le jeu n'a pas de points de magie. Les compétences se paient en temps : une compétence « lourde » retarde le prochain tour. Les passifs et objets du dossier qui parlent de PM sont remplacés (par exemple Économe : +5 de Moral à chaque soin ; Fil de cristal : les compétences lourdes retardent moitié moins).
- **Formule de dégâts.** Dégâts × 30 / (30 + DÉF ou RÉS) : 30 de défense divise les dégâts par deux. Les stats sont réglées en conséquence (12 à 15 d'ATQ au départ, environ 650 PV au niveau 50).
- **Garde.** Conforme au dossier : de 0 à 40 % de chances de diviser par deux les dégâts de n'importe quel coup.
- **Équilibrage selon le nombre de héros.** Un « budget de menace » choisit les ennemis selon le nombre de paires héros + créature, et un héros seul reçoit un bonus. Les PV des ennemis ne sont pas réduits.
- **Voie secrète.** Le Bâtisseur, la Voie oubliée des bâtisseurs, attend derrière la porte scellée de l'Archive (étage 5).
- **La Montée** (court donjon avant le gardien) n'existe qu'à l'étage 1. Aux autres étages, le gardien est dans sa propre zone.
