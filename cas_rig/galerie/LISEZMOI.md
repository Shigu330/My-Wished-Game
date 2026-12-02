# Où sont les 19 modèles de la série lot_995e3d dans la Galerie (02/12)

Capture : `galerie_pacte_tout_en_un_serie19.jpg` (Galerie, projet Pacte de Cendre, filtre « tout-en-un »).

- Les 19 sont bien dans la Galerie du projet **pacte_de_cendre** (`/api/galerie` : 19 sur 19, statut « à juger »),
  type **tout-en-un**, outils « Atelier : SPAR3D (Tout-en-un) » ou « TripoSG + texture projetée (Tout-en-un) ».
- Sans filtre, ils sont **aux places 157 à 175 sur 308**. Il faut descendre loin, et rien ne dit qu'ils datent de cette nuit.
- Avec « Tous les types » → **tout-en-un**, ils remplissent les lignes 2 à 5 de la page (26 éléments). Les 7 autres
  sont des Tout-en-un d'avant (renard de braise, forgeronnes, lanterne, blaireaux, nain, renard et loup de V72/V73).

## Pourquoi ils sont noyés (défaut de l'Atelier, à corriger)

1. La série a **repris** les sujets existants (`reprendre: tout_2026-12-01_HH-MM-SS`). Une reprise refait les
   briques **dans le même dossier**, sous la même clé `3d:tout_2026-12-01_…`, nommée d'après la date de **création**
   du sujet (hier soir). Aucun nouveau sujet n'est créé.
2. La Galerie garde l'**ordre du catalogue** (`catalogue_3d`, ordre d'ajout, `web/galerie.py`). Un sujet repris
   **ne remonte pas** en haut.
3. Les éléments n'ont **pas de date** (`date: null` dans `/api/galerie`). Il n'y a ni tri « plus récent d'abord » ni
   filtre « cette nuit ». La page n'affiche pas l'heure de la dernière version.
4. Les vignettes de la Galerie sont les bonnes : celles de cette nuit.

Pistes : dater chaque élément par la dernière brique faite (`resultat.json`), trier par cette date, et afficher
« refait le 02/12 05:28 ».
