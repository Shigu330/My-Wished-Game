extends SceneTree
## Capture d'une scène à écouter (SUIVI P-82) : au palier de l'étage 2, en Compagnie avec Aren et Kael,
## les deux Appelés en formes spectrales sous le titre de la scène, avec l'invite du HUD.
## Lancer : godot --path . -s res://tests/capture_scenes_ecouter.gd -- <dossier de sortie>
## Prend scene_ecouter, scene_ecouter_loin (.png). Ne touche pas à la sauvegarde.
var n := 0
var P
var sortie := "user://"
var _lieu: Node3D = null
var _cam: Camera3D


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.mode_solo = "compagnie"
	P.equipe = ["aren", "kael"]
	P.drapeaux["pacte_fait"] = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "bassins_rives"
	root.add_child(load("res://scenes/etages/etage_2.tscn").instantiate())


func _process(_d):
	n += 1
	if _lieu == null:
		var l := get_nodes_in_group("scene_a_ecouter")
		if not l.is_empty():
			_lieu = l[0]
			n = 0
			# Le héros juste devant : l'invite du HUD s'affiche.
			var h = get_first_node_in_group("hud")
			if h and h.source and h.source.heros:
				h.source.heros.global_position = _lieu.global_position + Vector3(1.2, 0.0, 1.8)
			_cam = Camera3D.new()
			root.add_child(_cam)
			_cam.global_position = _lieu.global_position + Vector3(0.6, 2.2, 5.2)
			_cam.look_at(_lieu.global_position + Vector3(0.0, 1.2, 0.0))
			_cam.make_current()
		elif n > 400:
			print("pas de scène à écouter")
			quit(1)
		return false
	if n == 40:
		_photo("scene_ecouter")
		_cam.global_position = _lieu.global_position + Vector3(-3.0, 4.5, 11.0)
		_cam.look_at(_lieu.global_position + Vector3(0.0, 1.0, 0.0))
	if n == 70:
		_photo("scene_ecouter_loin")
		print("fin des captures")
		quit()
	return false


func _photo(nom: String) -> void:
	var t := root.get_viewport().get_texture()
	if t and t.get_image():
		t.get_image().save_png(sortie + nom + ".png")
