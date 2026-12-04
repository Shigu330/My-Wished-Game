# Grand lot d'essai de v20 (joué sur main ea4098f, après #244, le 04/12)

Joué par la session du PC (vrais modèles Meshy présents), règle 6 de CLAUDE.md, même méthode que le grand lot de v10 (`grand_lot_v16.md`) : 57 passages sur 44 scripts de capture, 57/57 sans erreur de script, **1 161 images** (v16 : 1 152). Chaque image est comparée à celle de v16, côte à côte, et aux références (bible de style, photos de l'étage 1, charte, CLAUDE.md). Pour les 764 vues des 191 modèles Meshy : 676 sont identiques au pixel près à celles de v16 (déjà relues au grand lot de v10) ; les 88 qui changent ont été relues côte à côte. Toutes les autres images ont été relues une à une.

**Aucun plantage, aucune casse grave vue** (57 passages sans erreur de script, aucune sauvegarde touchée ; le jeu démarre, voir l'export). **6 écarts nouveaux** : 4 outils (3 corrigés dans ce lot, 1 laissé ouvert) et 2 modèles (Atelier, plus tard). Les écarts du grand lot de v10 encore ouverts ne sont pas recomptés : P-213 à P-219, P-174, la lumière de l'étage 1 (#229).

## Ce que le lot confirme (corrigé depuis v16)
- P-207 : le jeton d'Aren dans la barre ORDRE montre son visage [jetons_ordre, combat_meshy_eboulis].
- P-208 : plus de corps qui se traversent au Foyer ni devant l'étal ; « PERNELLE, MARCHANDE » entier [foyer, rendu_etage_1].
- P-209 : la maison se voit sous les 4 angles [meshy/maison_*].
- P-210 : le coffre de la Route marchande se voit, au fond de sa niche [modeles_partout/08 à 10].
- P-211 : la fiche du Renard roux écrit l'effet de chaque trait (« Pelage sombre (apparence seule) ») [traits].
- P-212 : gros plans des 4 visages [apparence/apparence_visage_*] ; moulin et parois visibles [decor_meshy] ; plus de bras d'un autre habitant au premier plan, mini-carte cachée [habitants] ; le héros du Poste est sur le sol [horizon/horizon_coeur_2] ; vues des lanternes au pied de la lumière [lanternes].

## N3 outils (scripts de capture), corrigés dans ce lot
Captures de contrôle relancées après correction (gestes_combat, placement_arene, meshy, decor_meshy, dos_meshy, combat_meshy_eboulis : 0 erreur), chaque vue changée relue.
- 1. `capture_gestes_combat`, vues « _pres » : de près, le grand nom « Kael » au-dessus de la tête sort de l'image par le haut (déjà en v16, pas noté). Détail. → les noms sont cachés sur les vues de près, gardés sur les vues « _combat ».
- 2. `capture_placement_arene`, `placement_garnison_qg` : la Garde de la Légate (VIT 20, plus rapide que Sena, VIT 17) ouvre le combat ; à la capture, elle a déjà vaincu le Renard roux (77 dégâts) et le menu est vide. L'ordre suit la règle (les plus rapides ouvrent) ; c'est la vue qui vient trop tard. Le cadre vide du menu pendant le tour ennemi est déjà connu (P-213). Détail. → attaque surprise pour la capture (le groupe ouvre), et la vue attend le menu du premier héros.
- 3. `capture_meshy`, `maison_*` : la maison, décalée de son origine, sort du cadre par la droite. Détail. → la caméra vise le milieu du modèle, plus son origine.

## N3 outils, laissé ouvert
- 4. `capture_habitants`, `habitant_bastien_heros` : la caméra est derrière la clôture de la Route marchande, une barrière au premier plan coupe Bastien et le héros. Détail. Un essai (caméra plus haute quand un côté est gêné) n'a rien changé : le critère de gêne actuel ne voit pas cette barrière (essai retiré de la PR). À reprendre avec un autre critère (point à proposer).

## N5 améliorations → rattachées à P-174 (Atelier, plus tard)
- 5. Le dos du moulin de l'Étang aux rainettes est un tas de pierres moussues sans forme : ni mur, ni roue, ni toit (on ne le voyait pas en v16, caméra dans les arbres) [decor_meshy/decor_moulin, decor_moulin_dos]. Visible.
- 6. Route marchande : la niche du coffre est fermée par « Racines mortes », un gros volume gris uni en trapèze et des bâtons gris sans texture, au milieu de modèles finis [modeles_partout/08 à 10]. Visible.

## Ordre
Les outils 1 à 3 sont dans la PR de ce lot (nature 3) ; le 4 reste à reprendre. Les 2 modèles attendent l'Atelier, avec P-174.
