# CLAUDE.md — Pacte de Cendre

RPG 3D au tour par tour sous Godot 4.7 (GDScript). Démo gratuite pour Windows sur itch.io : la première tour enterrée, ses 7 étages et toutes les mécaniques de base.
Le propriétaire, jonathan, est francophone. Il ne code pas et ne modélise pas : l'IA fait tout le travail et lui décide, joue et teste.
Ce fichier est court exprès. Le détail se trouve dans `docs/conception/` (README en index), dans `docs/suivi/SUIVI.md` (plan, idées, essais et décisions) et, hors dépôt, dans la mémoire et le pilotage de Claude sur le PC de jonathan (D-12).

## Règles du jeu (à respecter partout)

- Tout est en français : textes, commits, comptes rendus.
- **La difficulté de base ne baisse jamais.** Le confort, oui ; la facilité, non. Les tutoriels sont permis, mais légers, et jamais imposés au joueur (D-11).
- Les stats sont complètes et transparentes : rien de caché, de vrais pourcentages, jamais de dés.
- **Les tours sont enterrées** : on monte de l'étage 1 jusqu'au sommet pour sortir à la surface, le Dehors.
- Le clavier utilise les touches physiques, affichées selon la disposition (ZQSD en AZERTY), sans doublon W/Z.
- Ressources gratuites seulement, sous licence claire (CC0 de préférence). Chaque fichier a sa ligne dans le `SOURCES.txt` de son dossier, et les crédits vont dans `donnees/credits.json` (voir `LICENCES.md`). Jamais de fichier piraté ni extrait d'un autre jeu.
- Les données sont moddables (`donnees/*.json`, `traductions/`, `mod://`). On ajoute du contenu par les données plutôt que dans le code.

## Pièges techniques

- Ne pas modifier `project.godot` sans raison : jonathan a une conversion 4.7 locale.
- `trait` est un mot réservé en GDScript.
- Les `.glb`, `.vrm`, `.png`… passent par Git LFS, et LFS est bloqué depuis le cloud. On met les petites images en exception dans `.gitattributes`, sinon on les fait pousser par le PC. Après chaque push, vérifier avec `git ls-remote`.
- Dans les `.import` suivis, toujours mettre `gltf/embedded_image_handling=3`.
- Les outils de test n'écrivent jamais `options.json` ni la vraie sauvegarde (`Partie.sans_sauvegarde = true`).
- Toute génération IA passe par `outils/atelier_ia/atelier.py` (ou son API) avec catégorie + critères, jamais de prompt brut : l'Atelier assemble le prompt avec ses blocs (voir la section « Pour Claude » de son README).

## Tests et preuves

- Chaque script `tests/*.gd` donne en en-tête sa commande de lancement : `godot --headless --path . -s tests/test_formules.gd`, captures `tests/capture_*.gd`, simulateur `tests/simulateur_equilibrage.gd`.
- Tous les tests d'un coup : `godot --headless --path . -s tests/lancer_tests.gd` (`-- --fenetre` sur le PC pour ceux qui demandent une fenêtre). La vérification GitHub « Tests » le lance sur chaque PR (c'est le « on la teste » de la règle 9). Plancher du nombre de tests par fichier : `tests/plancher_tests.json`.
- **Les tests sont le juge.** Leur nombre ne baisse jamais. Un test modifié, retiré ou affaibli demande une raison écrite dans la PR.
- **On vérifie soi-même chaque capture** avant de la montrer : tous les angles, aucun objet qui traverse un corps.
- Un compte rendu distingue trois niveaux : **produit** (le code existe), **testé** (tests ou captures passés, avec le résultat) et **validé en jeu**. « Validé en jeu » veut dire que le vrai jeu a été lancé, soit par l'IA elle-même (partie automatisée ou pilotée, captures vérifiées), soit par jonathan. On note toujours qui a fait l'essai.

## Méthode de travail

1. **Noter avant de faire.** Une demande ou un bug devient un point `P-…` du plan (`docs/suivi/SUIVI.md`). Une idée sans demande de la faire va dans les idées `I-…`. Une idée redite est rattachée à la première et comptée, jamais ajoutée en double. On dit à jonathan en une ligne où elle va : dans la démo ou plus tard.
2. **Natures, dans cet ordre de priorité :**
   1. sauvegardes et données (perte de sauvegarde, mods, licences) ;
   2. corrections (plantage, bug vu en jeu, test rouge, capture fausse) ;
   3. outils (tests, captures, simulateur, export) ;
   4. dette (code mort, documents périmés) ;
   5. amélioration d'un contenu existant ;
   6. nouveau contenu.

   Un lot (une PR) ne traite qu'une seule nature. On ne passe à la nature suivante que si les précédentes n'ont plus de travail faisable sans un essai de jonathan.
3. **Un seul contenu en cours à la fois** (un étage, les montures, un pack de ressources…), sauf lien réel entre deux contenus. Il reste en cours tant que ses corrections et ses essais en jeu ne sont pas finis. Seule exception : une dérogation datée de jonathan.
4. **« Fait quand… » est écrit avant de coder**, pour chaque point : la situation, le geste, ce qu'on doit observer, plus le test ou la capture attendue. Un point n'est fait que si ce critère est rempli.
5. **Les essais en jeu sont numérotés** `E-…`, avec le prérequis, le geste et le résultat attendu. **L'IA les joue d'abord elle-même** dans le vrai jeu et note le résultat avec ses preuves. jonathan garde les essais de **ressenti** (plaisir, difficulté, rythme, beauté), en courtes séances de 15 à 20 minutes. Il répond « ok E-3 », « pas ok E-3 : … » ou « pas pu E-3 », et la réponse est notée tout de suite avec la version. Son avis l'emporte toujours sur celui de l'IA.
6. **Rythme des versions** (D-10) : chaque PR fusionnée est une version. À chaque version : les tests automatiques (la vérification GitHub « Tests »), puis SEULEMENT l'essai qui correspond à ce qui a changé : visuel = 2 ou 3 captures vérifiées par l'IA ; combat = simulateur ; sauvegarde = test de sauvegarde ; et ainsi de suite. On ne lance pas les autres essais. Toutes les 5 versions : export sur le OneDrive de jonathan, avec une mesure de fluidité. Toutes les 10 versions : grand lot d'essai (toutes les captures comparées aux références, corrections en bloc, puis les essais de jonathan). Une casse grave (jeu qui ne démarre plus, difficulté qui baisse, sauvegarde abîmée) est corrigée tout de suite. Le compteur est tenu dans `docs/suivi/SUIVI.md`. Le ressenti de jonathan ne bloque pas le travail.
7. **Trois échecs** : après trois corrections ratées du même problème, on revoit les preuves avant de toucher encore au code. On note le point bloqué et on passe au suivant, sans rien laisser de cassé.
8. **Changer une règle** : on donne le pour et le contre, on redit ce qu'on a compris, et on n'écrit la règle qu'après le oui de jonathan. Une règle ne vit qu'à un seul endroit.
9. **PR** : on fait une PR par lot. On la met à jour avec `main` et on la teste, puis on la fusionne si elle ne casse rien. L'export sur le PC (`C:\MyGame`) suit le rythme de la règle 6. Un seul fil à la fois modifie `C:\MyGame`, et une seule génération IA à la fois tourne sur sa carte graphique.
