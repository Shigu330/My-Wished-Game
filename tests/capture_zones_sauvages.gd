extends SceneTree
## Captures des zones sauvages (SUIVI P-30) : pour chaque tronçon sauvage d'un étage, une vue de
## haut (tout le labyrinthe), une vue de jeu au sol depuis une impasse, et une vue rapprochée
## du premier groupe de bêtes (placement et échelle des monstres).
## Lancer : godot --path . -s res://tests/capture_zones_sauvages.gd -- <dossier de sortie> [etage_1]
## Ne touche ni à la sauvegarde ni aux options.
var n := 0
var P
var Pas = preload("res://scripts/monde/pas.gd")
var Cam
var sortie := "user://"
var etage := "etage_1"
var sauvages: Array = []
var i_zone := 0
var t := 0
var cam_haut: Camera3D
var cam_betes: Camera3D
var betes_cible: Node3D
var betes_recul := Vector3.ZERO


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



func _process(_d):
	n += 1
	# Partie lancée à la 3e image : lancée dès _initialize, le chargement des modèles en arrière-plan
	# peut se bloquer sur une machine lente (rendu logiciel, voir capture_rendu.gd).
	if n == 3:
		P.aller(self, "res://scenes/etages/%s.tscn" % etage, "")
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
		# Au sol : le héros dans la première impasse, tourné vers son coffre, la caméra derrière
		# lui dans le passage par où l'on entre (jamais contre les murs du cul-de-sac).
		var zone = sc.get("_charges").get(z.id) if sc.get("_charges") else null
		if zone and zone.get("plan") and not zone.plan.get("impasses", []).is_empty():
			var c: Vector2i = zone.plan.impasses[0]
			var entree := c
			for e in zone.plan.ouverts:
				if e[0] == c:
					entree = e[1]
				elif e[1] == c:
					entree = e[0]
			var pc: Vector3 = zone.centre_cellule(c)
			var dir: Vector3 = (pc - zone.centre_cellule(entree)).normalized()
			# Un peu de côté, pour que le héros ne cache pas le coffre.
			var cote := Vector3(-dir.z, 0.0, dir.x)
			h.global_position = z.origine + pc - dir * 3.5 + cote * 1.6 + Vector3(0, 0.5, 0)
			Cam.inclinaison = 30.0
			Cam.angle = atan2(-dir.x, -dir.z)
	if t == 170:
		_capturer("%s_%s_sol.png" % [etage, z.id])
		# Les bêtes : le héros à 4 m du premier groupe de la zone, caméra tournée vers lui.
		var zone = sc.get("_charges").get(z.id) if sc.get("_charges") else null
		var cible: Node3D = null
		if zone:
			for e in zone.get_children():
				if e is Node3D and str(e.get_meta("id_ennemi", "")).begins_with("sauv_"):
					cible = e
					break
		if cible == null:
			i_zone += 1
			t = 0
			return false
		# Une caméra à part, à 4,5 m au plus de la bête du côté le plus dégagé, qui la suit des yeux pendant
		# sa ronde ; le héros est caché le temps de la vue.
		var vers := Vector3.BACK
		var meilleur := -1.0
		for k in 8:
			var d := Vector3(cos(TAU * k / 8.0), 0.0, sin(TAU * k / 8.0))
			var libre: float = Pas.portee(h, cible.global_position * Vector3(1, 0, 1) + d * 1.2, d, 6.0)
			if libre > meilleur:
				meilleur = libre
				vers = d
		h.global_position = Pas.place_libre(h, cible.global_position * Vector3(1, 0, 1) + vers * minf(6.5, meilleur)) + Vector3(0, 0.5, 0)
		h.visible = false   # la vue des bêtes ne montre que les bêtes
		cam_betes = Camera3D.new()
		cam_betes.fov = 50.0
		sc.add_child(cam_betes)
		cam_betes.current = true
		betes_cible = cible
		betes_recul = vers * clampf(meilleur - 0.3, 2.5, 4.5) + Vector3(0, 1.8, 0)
	if t > 170 and t < 240 and cam_betes and is_instance_valid(betes_cible):
		# La caméra suit la bête pendant sa ronde, toujours au même recul.
		var vise: Vector3 = betes_cible.global_position + Vector3(0, 0.5, 0)
		cam_betes.global_position = betes_cible.global_position * Vector3(1, 0, 1) + betes_recul
		cam_betes.look_at(vise)
	if t == 240:
		_capturer("%s_%s_betes.png" % [etage, z.id])
		h.visible = true
		if cam_betes:
			cam_betes.queue_free()
			cam_betes = null
		i_zone += 1
		t = 0
	return false


func _capturer(nom: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	if img:
		img.save_png(sortie + nom)
		print("CAPTURE ", nom)
