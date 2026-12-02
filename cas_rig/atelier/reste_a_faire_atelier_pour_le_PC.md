# Atelier IA : ce qui reste, à reprendre sur le PC (02/12, 08 h 15 UTC)

Le fil cloud « Finir les finitions de l'Atelier IA » s'arrête de coder à la demande de jonathan.

## Déjà prêt et poussé
- PR #156, branche `claude/project-thread-qtt6cq`, tête `e54fd30` : archivage de la Galerie (P-143), Tout-en-un sans modèle 3D, minuteur juste en série (P-119). Testé dans le cloud (suite sans Blender), vérification GitHub de `e54fd30` pas encore lue.

## Brouillon NON testé (ni commité ni poussé)
`premier_jet_et_pause_NON_TESTE.patch` (même dossier), à appliquer sur la branche de #156 :
- **Premier jet** pour les séries (`origine` lot ou nuit) : prompt + image + 3D seulement, un seul essai d'image, pas de boucle, 3D faite même si l'image est refusée. Réglage `series_premier_jet` (vrai par défaut). Son test `test_premier_jet_des_series` (tests/test_boucle.py) passait dans le cloud.
- **Pause immédiate / Vider la file** : `POST /api/pause {pause}`, `POST /api/file/vider {projet}`, CLI `atelier.py pause | reprendre | vider`, boutons dans l'interface. La pause coupe tout de suite le travail en cours (rendu à la file sans reprise) et survit au redémarrage (`projets/pause.json`). Test `test_pause_immediate_puis_reprise_et_vider_la_file` écrit, **jamais lancé**.
- À faire avant installation : lancer ces tests, ligne SUIVI (P-144) et README.

## Régressions encore à corriger (sans retour à l'ancienne version)
1. Pangolin à l'envers et queue sous le sol (P-124/P-137).
2. Textures pâles (P-125, V83).
3. Notes de contrôle 2 à 4 partout, contrôle trop sévère.
4. Non-animaux qui sortent en quadrupèdes à fourrure (lot 17, à vérifier).
5. Vues de dos Qwen-Edit de 25 à 38 min (gardées hors séries).
6. Reste du périmètre Fable : P-129 (reprise auto squelette/finition), dos gris TripoSG.
