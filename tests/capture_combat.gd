extends SceneTree
## Captures de l'écran de combat à huit (4 héros + 4 créatures contre le Sergent Dabrel et sa patrouille).
## Lancer : godot --path . -s res://tests/capture_combat.gd -- <dossier de sortie> [--contraste]
## Prend combat_debut.png (premier choix d'action) puis quitte. Ne touche pas à la sauvegarde.
## --contraste : mode contraste élevé, gardé en mémoire seulement (options.json n'est pas écrit).
var n := 0
var P
var sortie := "user://"


func _initialize():
	var args := OS.get_cmdline_user_args()
	if "--contraste" in args:
		var O = load("res://scripts/systeme/options.gd")
		O.sans_ecriture = true
		O.changer("contraste_eleve", true)
		args.erase("--contraste")
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	var Creature = load("res://scripts/creatures/creature.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	var betes := {"aren": "renard_roux", "kael": "ours_brun", "lys": "rainette", "sena": "chouette_effraie"}
	for h in betes:
		var cr: Dictionary = Creature.nouvelle(betes[h])
		if not cr.is_empty():
			P.etat_heros(h).creature = cr
	P.pv_manquants = {"kael": 30}
	P.lancer_combat(self, "res://scenes/etages/etage_1.tscn", Vector3.ZERO, "sergent_dabrel", "sergent_dabrel")


func _process(_d):
	n += 1
	if n == 420:
		root.get_viewport().get_texture().get_image().save_png(sortie + "combat_debut.png")
		print("CAPTURE OK : ", sortie)
		quit()
	return false
