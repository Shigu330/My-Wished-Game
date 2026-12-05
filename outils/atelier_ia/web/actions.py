"""Le catalogue des actions de l'Atelier : pour CHAQUE chose qu'une page sait faire, la route d'API et la commande
`atelier.py` qui font la même chose (jonathan, 03/12 : « toujours prévoir que Claude puisse l'utiliser correctement »).

  GET /api/actions            le catalogue (aussi : atelier.py actions)
  GET /api/options            les listes de choix (catégories, natures, formats, squelettes, étapes, fiche, bornes)

Règle tenue par tests/test_studio.py : une route d'API sans ligne ici, une ligne dont la commande n'existe pas, ou un
appel d'une page du Studio vers une adresse qui n'est pas au catalogue font échouer les tests. `atelier.py appel
METHODE /chemin [--json '{…}']` atteint toute route, même sans commande à elle."""

# (nom, groupe, effet, méthode, chemin, commande, exemple de corps ou de paramètres)
_A = [
    ("sante", "état", "L'Atelier répond ; file, carte graphique, simulation", "GET", "/api/sante", "sante", None),
    ("materiel", "état", "Carte graphique, mémoire, profil, moteurs que la carte peut lancer", "GET", "/api/materiel", "materiel", None),
    ("journal_serveur", "état", "Journal du serveur et derniers travaux en échec", "GET", "/api/journal", "appel GET /api/journal", None),
    ("options", "état", "Listes de choix : catégories, natures, formats, squelettes, étapes, fiche, bornes", "GET", "/api/options", "options", None),
    ("actions", "état", "Ce catalogue", "GET", "/api/actions", "actions", None),
    ("projets", "projets", "Liste des projets", "GET", "/api/projets", "projets", None),
    ("projet_nouveau", "projets", "Créer un projet", "POST", "/api/projets", "projet-nouveau \"Mon projet\"", {"nom": "Mon projet"}),
    ("projet_prive", "projets", "Rendre un projet privé : jamais nommé ni montré hors de sa propre vue (ou l'inverse)", "POST", "/api/projets/{ident}/prive", "projet-prive <id> [--non]", {"prive": True}),
    ("projet_archiver", "projets", "Retirer un projet des listes sans rien supprimer (ou l'y remettre)", "POST", "/api/projets/{ident}/archiver", "projet-archiver <id> [--remettre]", {"remettre": False}),
    ("modeles", "moteurs", "Moteurs d'IA d'un type, le recommandé d'abord", "GET", "/api/modeles", "modeles --type modele3d", {"type": "modele3d"}),
    ("apercu", "générer", "Prompt final, négatif et avis, sans rien lancer", "POST", "/api/apercu", "demande image --categorie humain --description \"…\" --apercu",
     {"type": "image", "categorie": "humain", "criteres": {"nature": "humain", "description": "…", "visage": "…", "cheveux": "…", "tenue": "…"}}),
    ("plan", "générer", "Plan proposé pour un sujet complet, sans rien lancer", "POST", "/api/tout_en_un/plan", "plan --nature animal --description \"…\"",
     {"criteres": {"nature": "animal", "mouvement": "quadrupede", "description": "…"}}),
    ("demande", "générer", "Lancer une génération (image, sol, modele3d, squelette, musique, bruitage, tout_en_un, parties)", "POST", "/api/demandes",
     "demande modele3d --description \"…\" --categorie creature --param triangles=40000 --param texture=2048",
     {"type": "modele3d", "categorie": "creature", "params": {"description": "…", "triangles": 40000, "texture": 2048}}),
    ("lot", "générer", "Lancer plusieurs demandes ensemble (tout ou rien)", "POST", "/api/lots", "lot demandes.json", {"demandes": []}),
    ("lot_etat", "suivre", "Bilan d'un lot", "GET", "/api/lots/{lot}", "lot-etat <lot>", None),
    ("lot_annuler", "suivre", "Annuler ce qui reste d'un lot", "DELETE", "/api/lots/{lot}", "lot-annuler <lot>", None),
    ("etapes", "générer", "Étape par étape : où en est un sujet et quelle est l'étape suivante (rien n'est lancé ; --suivante la lance)", "GET", "/api/tout_en_un/etapes",
     "etapes SUJET --suivante", None),
    ("depuis_lire", "générer", "Proposition pour refaire un élément existant en sujet complet", "GET", "/api/tout_en_un/depuis", "appel GET \"/api/tout_en_un/depuis?cle=3d:…\"", None),
    ("image_choisir", "générer", "Reprendre un essai d'image, même refusé par le contrôle, comme image de référence d'un sujet", "POST", "/api/tout_en_un/image", "etapes <sujet> --image 2", {"sujet": "tout_…", "essai": 2}),
    ("image_affiner", "générer", "Affiner un essai d'image en qualité max (moteur lent, même prompt et même graine) : un essai de plus, à garder ou non", "POST", "/api/tout_en_un/affiner", "etapes <sujet> --affiner 2", {"sujet": "tout_…", "essai": 2}),
    ("taille_changer", "générer", "Changer la taille d'un sujet déjà commencé (la hauteur dans le jeu et le squelette suivent)", "POST", "/api/tout_en_un/taille", "etapes <sujet> --taille petit", {"sujet": "tout_…", "taille": "petit"}),
    ("depuis_lancer", "générer", "Refaire un élément existant en sujet complet", "POST", "/api/tout_en_un/depuis", "appel POST /api/tout_en_un/depuis --json \"{…}\"", {"cle": "3d:…", "etapes": ["finition"]}),
    ("file", "suivre", "File : en cours, en attente, dernières terminées", "GET", "/api/file", "file", None),
    ("suivi", "suivre", "Attendre un changement de la file (sans interroger en boucle)", "GET", "/api/suivi", "etat <id> --attendre", None),
    ("etat", "suivre", "État d'une demande, étape, résultat, clé de Galerie", "GET", "/api/demandes/{ident}", "etat <id>", None),
    ("journal", "suivre", "Journal d'une demande", "GET", "/api/demandes/{ident}/journal", "journal <id>", None),
    ("relancer", "suivre", "Relancer une demande en échec ou annulée", "POST", "/api/demandes/{ident}/relancer", "relancer <id>", None),
    ("annuler", "suivre", "Annuler une demande en attente ou en cours", "DELETE", "/api/demandes/{ident}", "annuler <id>", None),
    ("pause", "suivre", "Mettre la file en pause tout de suite, ou la relancer", "POST", "/api/pause", "pause  (ou : reprendre)", {"pause": True}),
    ("vider", "suivre", "Annuler tout ce qui attend dans la file", "POST", "/api/file/vider", "vider", {}),
    ("arret", "suivre", "Arrêter ou redémarrer l'Atelier proprement", "POST", "/api/arret", "arreter  (ou : redemarrer)", {"mode": "apres"}),
    ("comparaison", "juger", "Résultats côte à côte d'une comparaison", "GET", "/api/comparaisons/{groupe}", "appel GET /api/comparaisons/<groupe>", None),
    ("garder", "juger", "Garder un résultat d'une comparaison (les autres sont rejetés)", "POST", "/api/comparaisons/{groupe}/garder", "garder <groupe> <id>", {"id": "…"}),
    ("galerie", "juger", "Éléments de la Galerie, filtrés", "GET", "/api/galerie", "galerie --type créature --statut a_refaire", None),
    ("validation", "juger", "Avis et notes, avec l'historique", "GET", "/api/validation", "validation", None),
    ("avis", "juger", "Poser un avis (« validé » : réservé à jonathan)", "POST", "/api/validation", "avis <cle> --statut a_refaire --note \"…\"",
     {"cle": "3d:…", "statut": "à refaire", "note": "…"}),
    ("controles", "juger", "Verdicts du contrôle par vision", "GET", "/api/controles", "controles --defauts", None),
    ("controle", "juger", "Regarder de nouveau un élément", "POST", "/api/controles", "controle <cle>", {"cle": "3d:…"}),
    ("archiver_galerie", "ranger", "Ranger aux archives de la Galerie ce qui date d'avant une date", "POST", "/api/archives/galerie", "archiver-galerie --avant \"AAAA-MM-JJ HH:MM\" --essai", {"avant": "2026-12-01 00:00", "essai": True}),
    ("archiver_3d", "ranger", "Ranger les anciens modèles 3D d'après un inventaire", "POST", "/api/archives/3d", "archiver-3d inventaire.csv --essai", {"inventaire": "…", "essai": True}),
    ("reglages_lire", "régler", "Réglages : contrôle par vision, traductions, trouvailles, crédits", "GET", "/api/reglages", "reglages", None),
    ("reglages_ecrire", "régler", "Changer un réglage", "PUT", "/api/reglages", "reglages --controle local", {"controle": "local"}),
    ("dossiers_jeu_lire", "régler", "Dossiers du jeu dont la Galerie montre les modèles 3D (lecture seule, sans copie)", "GET", "/api/galerie/dossiers", "dossiers-jeu", None),
    ("modele_jeu", "juger", "Fiche d'un modèle du jeu : triangles, textures, os, animations, origine (lecture seule)", "GET", "/api/galerie/modele_jeu", "modele-jeu <cle>", None),
    ("dossiers_jeu_regler", "régler", "Choisir les dossiers du jeu montrés par la Galerie", "PUT", "/api/galerie/dossiers", "dossiers-jeu --ajouter C:\\MyGame\\My-Wished-Game\\assets", {"dossiers": ["C:\\MyGame\\My-Wished-Game\\assets"]}),
    ("trouvailles_lire", "régler", "Trouvailles : solutions utiles à la génération, état et paramètres", "GET", "/api/trouvailles", "trouvailles", None),
    ("trouvailles_regler", "régler", "Allumer, éteindre ou régler une trouvaille", "PUT", "/api/trouvailles", "trouvailles --regler retirer_socle.actif=oui", {"retirer_socle": {"actif": True}}),
    ("glb", "outils", "Mesurer un .glb, en garder le maillage seul (sans squelette), retirer un socle, fixer sa hauteur", "POST", "/api/outils/glb",
     "glb modele.glb --maillage-seul --hauteur 1.7", {"glb": "C:\\…\\modele.glb", "maillage_seul": True, "hauteur_m": 1.7}),
    ("prompts_lire", "régler", "Modèles de prompt du projet", "GET", "/api/prompts", "prompts", None),
    ("prompts_retard", "régler", "Prompts du projet en retard sur l'exemple livré avec l'Atelier (à regarder après une mise à jour)", "GET", "/api/prompts/retard", "prompts --retard", None),
    ("prompts_ecrire", "régler", "Changer des modèles ou des blocs de prompt", "PUT", "/api/prompts", "prompts --mettre nouveaux_prompts.json", {"bloc:style": "…"}),
]

ACTIONS = [{"nom": n, "groupe": g, "effet": e, "methode": m, "chemin": c, "commande": "atelier.py " + k, "exemple": x}
           for n, g, e, m, c, k, x in _A]


def options():
    """Les listes de choix du Studio et des scripts, lues dans le code qui les applique (aucune copie à tenir)."""
    from travaux import image, modele3d, tout_en_un
    from . import api
    return {"types": ["tout_en_un", "image", "modele3d", "sol", "musique", "bruitage", "squelette"],
            "categories": list(api.CATEGORIES),
            "natures": tout_en_un.NATURES, "mouvements": tout_en_un.MOUVEMENTS,
            "tailles": {k: {"nom": v[0], "hauteur_m": v[1]} for k, v in tout_en_un.TAILLES.items()},
            "elements": tout_en_un.ELEMENTS, "alignements": {"": "aucun", "ordre": "ordre", "chaos": "chaos"},
            "formats": {v: k for k, v in image.NOMS_FORMATS.items()},
            "squelettes": {v: k for k, v in modele3d.SQUELETTES.items()},
            "etapes": tout_en_un.NOMS_ETAPES, "premier_jet": list(tout_en_un.PREMIER_JET),
            "fiche": [{"cle": k, "nom": tout_en_un.FICHE_NOMS[k], "dans_le_prompt": en} for k, en in tout_en_un.FICHE],
            "triangles": {"bornes": list(modele3d.TRIANGLES), "choix": [0, 10000, 20000, 40000, 80000],
                          "defaut": "0 = le budget de la catégorie"},
            "textures_px": [0] + list(modele3d.TEXTURES_PX), "dos": ["auto", "toujours", "jamais"],
            "statuts": ["validé", "rejeté", "à refaire", "à juger"], "bornes": api.BORNES}
