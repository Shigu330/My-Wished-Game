# Grand lot d'essai de v30 (joué sur main 4eb8e9e, après #250, le 04/12)

Joué par la session du PC (vrais modèles Meshy présents), règle 6 de CLAUDE.md, même méthode que le grand lot de v20 (`grand_lot_v20.md`).

**Ce qui a tourné :**
- 58 passages sur 45 scripts de capture, soit ceux de v20 plus `capture_style_etage1`, qui est nouveau ;
- 58 sur 58 sans erreur de script ;
- **1 168 images** (v20 : 1 161).

**Comparaison avec v20, image par image :**

| Résultat | Images |
|---|---|
| Identiques au pixel près | 468 |
| Presque identiques (écart moyen ≤ 0,5 sur 255 : grain, ombre, pose) | 350 |
| Changées | 343 |
| Nouvelles : les 7 vues de `style_etage1` | 7 |

Les 343 images changées ont été relues côte à côte avec v20, en tenant compte des références : bible de style, plan studio de l'étage 1, charte.

Presque tous les changements viennent de deux lots voulus :
- la nouvelle lumière de l'étage 1 (#229) : plus sombre, brume verte, rayons venus de l'oculus ;
- les textures du sol (é18 a, #250) : chemins de terre brune à bords effrangés, sol aux nuances douces, écorce, racines.

**Aucun plantage, aucune casse grave.** Le jeu démarre ; l'export v30 a gagné son combat. Aucune difficulté ne baisse, aucune sauvegarde n'est touchée.

**5 écarts nouveaux :**
- 3 viennent de la nouvelle lumière de l'étage 1 ;
- 1 vient d'un outil ;
- 1 est un détail.

Les écarts suivants, déjà ouverts, ne sont pas recomptés :
- P-212 à P-219 et P-174 ;
- les raccords des chemins (P-229, PR #252) ;
- l'écorce du grand tronc peu lisible dans la brume (vue `06_tronc_pied`, noté à é18 a).

## Ce que le lot confirme
- **Page Voies sans infobulle** [infobulles/voies_page] : en v20, l'infobulle « Évocateur · fermée » restait affichée alors que la vue la veut fermée. En v30, la page est nette.
- **Combat au Quartier général** [placement_arene/placement_garnison_qg] : le menu « Sena, que faire ? », vide en v20, est rempli (correctif d'outil du lot v20).
- **Modèles Meshy** [meshy] : les 191 modèles sont tous présents, à la bonne taille et posés au sol (764 vues). Les seuls écarts avec v20 sont des ombres et des poses.
- **Écorce** : la texture d'écorce d'é18 a habille aussi le grand tronc des autres étages [lanternes/lanterne_etage6, voute_2 à voute_7/vers_coeur]. C'est cohérent, sans défaut.

## N4 : lumière de l'étage 1 (#229)
- **1. Caméra dans le puits de lumière de la Clairière** [decor_meshy/decor_l5b_biche_ouest, decor_l5b_biches_est, decor_l5b_lapins_lisiere ; relief/relief_clairiere_pre_vers_nord_ouest, relief_clairiere_pre_vers_sud_est]. Visible.
  - Quand la caméra est dans le volume de lumière, tout l'écran passe sous un voile vert pâle laiteux.
  - Les arbres du fond disparaissent et les noms des bêtes deviennent pâles, à peine lisibles.
  - Un arc sombre courbe traverse le bas de l'image : c'est le bord du disque de lumière au sol, vu de l'intérieur.
  - En v20, ces vues étaient nettes.
  - Ça arrive en jouant, dès qu'on marche près de la stèle de la Clairière.
- **2. Rayons de lumière vus d'en dessous** [voute_1/voute_etage_1_plafond, voute_etage_1_regard_haut]. Visible quand on lève la caméra.
  - Un rayon de l'oculus apparaît comme un tube plein, pâle et opaque, à bords nets et bout arrondi.
  - Il ne ressemble pas à un faisceau qui se fond dans l'air.
  - Les racines suspendues de la voûte, visibles en v20, sont noyées dans la brume.
- **3. Vues de haut de l'étage 1 délavées** [disposition_*_dessus et _haute, sauvages_1/*_haut, echelle_textures/echelle_hameau_ensemble]. Visible.
  - De haut, la brume verte couvre tout : l'herbe, les chemins et les toits ont presque la même valeur.
  - Le réseau des chemins du hameau et du Bois, très lisible en v20, se devine à peine.
  - Les zones sauvages deviennent un aplat vert-gris où seules les haies rouges ressortent.
  - De près, à hauteur du héros, la lumière est lisible et cohérente avec le plan studio.

## N3 : outils (scripts de capture)
- **4. `capture_habitants` montre l'ancienne lumière.** Le script charge la zone seule (`route.tscn`, `souchebrune.tscn`), sans l'étage. Le style de l'étage 1 ne s'applique donc pas : les 47 vues des habitants de la Route marchande gardent la lumière claire de v20. Les autres scripts du même lieu (`modeles_partout`, `decor_meshy`) montrent la nouvelle lumière. Détail. → passer par l'étage (`P.aller` vers le tronçon) comme `capture_echelle_textures`, ou appliquer le style de l'étage à la zone.

## Détail
- **5. Noms de lieu gris clair sur la brume claire** [lot7b/rodeur_etage_1, relief/*, style_etage1]. Le titre de zone en haut à gauche (« Étang aux rainettes · Étage 1 · Les Racines ») se lit mal. Il était déjà pâle en v20, il l'est un peu plus. À rattacher à P-213 (textes peu lisibles).

## Ordre proposé
- **Écarts 1 à 3** : un lot de réglage de la lumière de l'étage 1.
  - La densité du volume de lumière quand la caméra y entre (ou un fondu à l'approche).
  - Des rayons de l'oculus qui s'estompent vers leurs bords et leur bout.
  - Un peu moins de brume au-dessus d'une certaine hauteur de caméra.
  - À vérifier avec les mêmes vues.
- **Écart 4** : avec les outils, nature 3.
- **Écart 5** : avec P-213.
