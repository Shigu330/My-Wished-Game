extends SceneTree
## Captures des zones sauvages (SUIVI P-30) : pour chaque tronçon sauvage d'un étage, une vue de
## haut (tout le labyrinthe) et une vue de jeu au sol, depuis une impasse.
## Lancer : godot --path . -s res://tests/capture_zones_sauvages.gd -- <dossier de sortie> [etage_1]
## Ne touche ni à la sauvegarde ni aux options.
var n := 0
var P
var Cam
var sortie := "user://"
var etage := "etage_1"
var sauvages: Array = []
var i_zone := 0
var t := 0
var cam_haut: Camera3D


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		etage = args[1]
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	Cam = load("res://scripts/joueur/camera_suivi.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["kael"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_" + etage] = true
	for x in load("res://scripts/monde/etages.gd").troncons(etage):
		if str(x.scene).contains("/sauvage/"):
			sauvages.append(x)
	P.aller(self, "res://scenes/etages/%s.tscn" % etage, "")


func _process(_d):
	n += 1
	var sc = current_scene
	if sc == null or sc.get("heros") == null or n < 40:
		return false
	if i_zone >= sauvages.size():
		print("CAPTURE OK : ", sortie)
		quit()
		return false
	var z: Dictionary = sauvages[i_zone]
	var h = sc.heros
	t += 1
	if t == 1:
		h.global_position = z.origine + Vector3(0, 0.5, 0)
		h.set("bloque", true)
	if t == 90:
		cam_haut = Camera3D.new()
		cam_haut.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam_haut.size = 64.0
		cam_haut.far = 400.0
		sc.add_child(cam_haut)
		cam_haut.global_position = z.origine + Vector3(0, 80, 0)
		cam_haut.rotation_degrees = Vector3(-90, 0, 0)
		cam_haut.current = true
	if t == 100:
		_capturer("%s_%s_haut.png" % [etage, z.id])
		cam_haut.queue_free()
		# Au sol : le héros dans la première impasse, caméra basse vers le centre de la zone.
		var zone = sc.get("_charges").get(z.id) if sc.get("_charges") else null
		if zone and zone.get("plan") and not zone.plan.get("impasses", []).is_empty():
			var c: Vector3 = zone.centre_cellule(zone.plan.impasses[0])
			h.global_position = z.origine + c + Vector3(1.5, 0.5, 1.5)
			var dir: Vector3 = (-c).normalized() if c.length() > 0.1 else Vector3.FORWARD
			Cam.inclinaison = 30.0
			Cam.angle = atan2(-dir.x, -dir.z)
	if t == 170:
		_capturer("%s_%s_sol.png" % [etage, z.id])
		i_zone += 1
		t = 0
	return false


func _capturer(nom: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	if img:
		img.save_png(sortie + nom)
		print("CAPTURE ", nom)
