extends SceneTree
## Capture de l'infobulle d'un jeton de l'ordre des tours (écarts d'interface du 02/12) : combat à huit
## contre le Sergent Dabrel, la souris posée sur le 2ᵉ jeton de la barre du haut.
## Lancer (fenêtre) : godot --path . -s res://tests/capture_jetons_ordre.gd -- <dossier de sortie>
## Prend jeton_ordre_infobulle.png. Ne touche pas à la sauvegarde (Partie.sans_sauvegarde).
var n := 0
var P
var sortie := "user://"


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	var Creature = load("res://scripts/creatures/creature.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.emplacement = 9
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	var betes := {"aren": "renard_roux", "kael": "ours_brun", "lys": "rainette", "sena": "chouette_effraie"}
	for h in betes:
		var cr: Dictionary = Creature.nouvelle(betes[h])
		if not cr.is_empty():
			P.etat_heros(h).creature = cr
	P.pv_manquants = {"kael": 30}
	P.lancer_combat(self, "res://scenes/etages/etage_1.tscn", Vector3.ZERO, "sergent_dabrel", "sergent_dabrel")


func _arene():
	for x in root.get_children():
		if "_ordre_box" in x:
			return x
	return null


func _process(_d):
	n += 1
	if n == 400:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var a = _arene()
		if a == null or a._ordre_box.get_child_count() < 2:
			print("CAPTURE pas de barre d'ordre")
			quit(1)
			return false
		var j: Control = a._ordre_box.get_child(1)
		var ecran := j.get_global_rect().get_center() * root.content_scale_factor
		Input.warp_mouse(ecran)
		var ev := InputEventMouseMotion.new()
		ev.position = ecran
		ev.global_position = ecran
		root.push_input(ev)
	if n == 480:
		root.get_viewport().get_texture().get_image().save_png(sortie + "jeton_ordre_infobulle.png")
		print("CAPTURE OK : ", sortie)
		quit()
	return false
