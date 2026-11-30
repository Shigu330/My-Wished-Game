extends SceneTree
## Capture du menu pause en 3D (l'équipe en vrais modèles à droite), et de la fiche ouverte par un clic.
## Lancer : godot --path . -s res://tests/capture_pause.gd -- <dossier de sortie>
## Prend pause.png et pause_fiche.png. Ne touche pas à la sauvegarde du joueur.
var n := 0
var P
var pause = null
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
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_etage_1"] = true
	P.pv_manquants = {"kael": 46, "sena": 70}
	P.argent = 137
	P.temps_jeu = 2.0 * 3600.0 + 17.0 * 60.0
	var betes := {"aren": "renard_roux", "kael": "ours_brun", "lys": "rainette", "sena": "chouette_effraie"}
	for h in betes:
		var cr: Dictionary = Creature.nouvelle(betes[h])
		if not cr.is_empty():
			P.etat_heros(h).creature = cr
	P.choix_heros("lys", "capture_bon", true, 45)
	P.choix_heros("sena", "capture_chaos", true, -45)
	P.aller(self, "res://scenes/etages/etage_1.tscn", "")


func _process(_d):
	n += 1
	var sc = current_scene
	if sc == null or sc.get("heros") == null:
		return false
	if n == 100:
		pause = load("res://scripts/menu/menu_pause.gd").new()
		root.add_child(pause)
	if n == 200:
		root.get_viewport().get_texture().get_image().save_png(sortie + "pause.png")
		# Un clic sur la carte de Kael : sa fiche s'ouvre.
		for b in pause.find_children("*", "Button", true, false):
			if b.custom_minimum_size.y >= 70:
				b.pressed.emit()
				break
	if n == 260:
		root.get_viewport().get_texture().get_image().save_png(sortie + "pause_fiche.png")
		quit()
	return false
