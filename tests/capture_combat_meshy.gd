extends SceneTree
## Capture de l'écran de combat contre un ennemi donné, pour voir un modèle Meshy branché en vrai combat
## (taille, place dans l'arène, rien qui traverse).
## Lancer : godot --path . -s res://tests/capture_combat_meshy.gd -- <dossier de sortie> <id_ennemi> [groupe]
## Prend combat_<id>.png au premier choix d'action puis quitte. Ne touche ni à la sauvegarde ni aux options.
var n := 0
var P
var sortie := "user://"
var ennemi := "eboulis_vivant"


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		ennemi = args[1]
	var groupe: String = args[2] if args.size() > 2 else "essai_capture_meshy"
	DirAccess.make_dir_recursive_absolute(sortie)
	# Sans groupe donné : un groupe d'essai en mémoire (deux fois l'ennemi), rien n'est écrit sur le disque.
	if groupe == "essai_capture_meshy":
		var D = load("res://scripts/systeme/donnees.gd")
		D.assurer()
		D.ajouter("groupes", "groupes", groupe, {"nom": "Essai", "menace": "moderee", "max": 2, "niveau_fixe": true,
			"ennemis": [{"id": ennemi, "niveau": 10}, {"id": ennemi, "niveau": 10}]})
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	P.lancer_combat(self, "res://scenes/etages/etage_1.tscn", Vector3.ZERO, ennemi, groupe)


func _process(_d):
	n += 1
	if n == 420:
		root.get_viewport().get_texture().get_image().save_png(sortie + "combat_%s.png" % ennemi)
		print("CAPTURE OK : ", sortie)
		quit()
	return false
