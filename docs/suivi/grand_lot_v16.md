# Grand lot d'essai de v10 (joué sur la v16, dba54c2, 04/12)

Joué par la session du PC (vrais modèles Meshy présents), règle 6 de CLAUDE.md : 57 passages sur 44 scripts de capture, 57/57 sans erreur, 1 152 images, chacune relue par l'IA (les 191 modèles Meshy sous les 4 angles). Aucun plantage, aucune casse grave. 40 écarts : 6 corrections, 5 outils, 29 améliorations. Le numéro est celui du tableau de la session du PC ; entre crochets, la capture.

Écarts déjà connus, non recomptés : lumière de l'étage 1 (planche #229, attend l'ok de jonathan), bord net de la tache du puits, stèle et soufflet (Atelier, plus tard), gestes et squelettes (temps 2b).

## N2 corrections → P-207 à P-211
- 4. Barre ORDRE : le jeton d'Aren est presque vide, le portrait est cadré hors de la tête [combat_meshy_eboulis]. Visible. → P-207
- 20. Corps qui se touchent ou se traversent : Kael collé à Mère Hulotte, sa main dans sa jupe [foyer] ; Aren les jambes dans le ballot devant l'étal de Pernelle [rendu_etage_1/rendu_1_2] ; un nom de PNJ coupé au bord gauche. Visible. → P-208
- 27. Le modèle « maison » (decor/maison.glb) est invisible sous les 4 angles, les 190 autres s'affichent. À diagnostiquer : cadrage du script, modèle vide ou hors champ, visible ou non en jeu [meshy/maison_*]. Visible. → P-209
- 31. Route marchande : les 3 vues du coffre ne montrent que de grands pans plats sans texture, la 09 est noire ; caméra dans l'objet ou coffre enfoncé dans un autre ? Un coffre doit rester visible et atteignable [modeles_partout/08-10]. Visible. → P-210
- 38. Fiche d'un Renard roux en combat : traits « Précis (PRÉ +4) · Placide (PV +8 %, VIT −4 %) · Pelage sombre », mais la colonne « Effets » est vide, et « Pelage sombre » n'a aucun effet écrit (stats transparentes) [traits]. Détail. → P-211

## N3 outils (scripts de capture) → P-212
- 2. capture_apparence : le gros plan « visage » ne montre aucun visage.
- 11. capture_decor_meshy : caméra dans les arbres pour le moulin et les parois.
- 22. capture_habitants : caméra posée dans un autre habitant ; mini-carte noire sauf sur les vues « _heros ».
- 24. capture_horizon : le point Poste impérial (12, 0, −48) pose le héros sous le relief, la vue montre le dessous du monde (il faut un rayon vers le sol). Visible.
- 25. capture_lanternes : aucune des 3 vues ne montre de lanterne (héros dans un rocher à l'étage 3, dans le gris à l'étage 6). Visible.

## N5 améliorations
**A. Interface → P-213** : 5. cadre vide du menu d'action pendant le tour ennemi ; 16. une quinzaine de noms de bêtes empilés dans le Bois (visible) ; 19. textes gris foncé peu lisibles (formation, succès du Registre), « Chouette effr… » coupé ; 34. en combat, « Arbalétrier » et « Loup de cendre » se chevauchent (visible) ; 35. boutique aux lignes coupées à droite, titre « Forge · Forge », première ligne du Sac à moitié cachée.

**B. Caméra → P-214** : 17. caméra bouchée par un énorme tronc plat près du héros (étang), sans effacement. Visible.

**C. Modèles et primitives → rattachés à P-174 (Atelier, plus tard)** : 3. Archive (étage 5) : piliers cylindres blancs, cube gris, image surexposée ; 8. Refuge des Caves : borne rouge, table et banc orange unis ; 14. Cristal de palier (prisme sur disque blanc), Sanctuaire (plaque blanche), pierres levées blanches du Poste, Lit de paille (pavé beige), Mur des trophées (panneau brun) ; 26. cristaux pâles (étage 3), pilier brun uni ; 28. caillou gris uni ; 29. onze soldats de l'Empire au même uniforme noir, seule la tête change (visible) ; 30. traqueuse des Appelés en pose en T, « racine mère » en simple corne grise, Étincelle vivante à tête de soleil souriant ; 33. le Coffre du Foyer reste fermé sur la vue « ouvert ».

**D. Effets → P-215** : 13. feu de camp du hameau en facettes orange plates, sans lueur ni particules (visible) ; 7. lave des Forges en disque orange plat qui n'éclaire rien (visible).

**E. Disposition → P-216** : 12. haies orange et rochers en labyrinthes à angles droits : les 14 zones sauvages des étages 1 à 3 ont le même gabarit, vu de haut comme un plan de couloirs, sentier en croix (visible) ; 18. sentier du Bois mauve pâle, hors palette (visible).

**F. Décor et horizon de l'étage 1 → P-217** : 15. paroi de la tour en grands pans gris sans relief, bord du monde en plan gris rayé de pointillés ; 23. au ras du sol, le hameau a un ciel blanc et un long mur gris bordé d'arbres alignés (« dehors, dans un enclos ») ; 32. lieux de Montée en primitives (volumes unis, rampes vertes plates), escaliers des étages 2 et 3 en boîtes unies ; 39. voûte : étage 1, plafond gris uni, racines en cartes plates, puits blanc découpé ; étages 2 à 7, dôme uni découpé en hexagones (serre de verre, pas grotte). Visible.

**G. Rendu et palette des étages 2 à 7 → après l'ok de la planche #229 (P-218)** : 1. arène de combat : disque olive plat sur fond vert vide, pas sous terre (visible) ; 6. tous les étages éclairés comme en plein jour ; 9. Mareuil : eau violet saturé, panneaux gris unis ; 10. Bobines (étage 6) : sol violet vif clair au lieu de sombre ; 36. étage 2 : Écho d'Ondoire en cylindre, eau plate à ovales blancs, alors que l'illustration d'arrivée promet une grotte vert d'eau en terrasses ; 37. étage 2 : sol bleu-violet scintillant qu'on prend pour de l'eau, vasques et Rideau d'eau en primitives grises ; 40. étages trop semblables : la Fracture (3) et les Fournaises (4) presque identiques, l'étage 7 copie l'étage 5, même scène d'arrivée à chaque étage (visible).

**H. Gestes → temps 2b (P-219)** : 21. Pernelle penchée, la jupe éclate en pans plats et le buste entre dans le comptoir ; Joran plie le cou dans le torse. Visible.

## Ordre (règle des natures)
P-207 à P-211 d'abord (P-209 et P-210 demandent un diagnostic sur le PC), puis P-212, puis P-213, P-214 et P-216, qui n'attendent ni l'Atelier ni la planche. P-215 et P-217 suivent le style figé ; C attend l'Atelier, G la planche, H le temps 2b.
