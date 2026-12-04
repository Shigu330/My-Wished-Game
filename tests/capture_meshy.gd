extends SceneTree
## Captures des modèles Meshy branchés (donnees/meshy.json) : chaque modèle seul, sous quatre angles
## (face, trois quarts, profil, dos), en jouant une animation (attente, attaque…) pour les humanoïdes.
## Lancer : godot --path . -s res://tests/capture_meshy.gd -- <dossier de sortie> [animation] [instant_s] [cle1,cle2…]
## Ex. : -- C:/MyGame/captures/meshy Sword_Attack 0.5
## Prend <cle>_<angle>.png pour chaque entrée dont le fichier est présent, puis quitte.
## Sans fichier Meshy sur la machine (dépôt seul), ne prend rien et le dit. Ne touche pas à la sauvegarde.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Meshy := preload("res://scripts/monde/meshy.gd")
const ANGLES := {"face": 0.0, "trois_quarts": 40.0, "profil": 90.0, "dos": 180.0}

var sortie := "user://"
var animation := "Idle"
var instant := 0.6
var sujets: Array = []  # [{cle, table}]
var i_sujet := -1
var i_angle := 0
var attente := 0
var scene: Node3D
var modele: Node3D
var camera: Camera3D
var hauteur := 1.8
## Milieu du modèle au sol (grand lot v20 : la maison, décalée de son origine, sortait du cadre à droite).
var milieu := Vector3.ZERO


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		animation = args[1]
	if args.size() > 2:
		instant = float(args[2])
	var filtre: Array = Array(args[3].split(",")) if args.size() > 3 else []
	DirAccess.make_dir_recursive_absolute(sortie)
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	for table in ["apparences", "modeles"]:
		for cle in Donnees.table("meshy", table):
			if not Meshy.entree(table, cle).is_empty() and (filtre.is_empty() or cle in filtre):
				sujets.append({"cle": cle, "table": table})
	print("Modèles Meshy présents : ", sujets.size())
	scene = Node3D.new()
	root.add_child(scene)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.78, 0.8, 0.84)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.72)
	scene.add_child(env)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50, 30, 0)
	soleil.shadow_enabled = true
	scene.add_child(soleil)
	var sol := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(40, 40)
	sol.mesh = plan
	scene.add_child(sol)
	camera = Camera3D.new()
	camera.fov = 35
	scene.add_child(camera)
	camera.current = true
	_suivant()


func _suivant() -> void:
	if modele:
		modele.queue_free()
		modele = null
	i_sujet += 1
	i_angle = 0
	if i_sujet >= sujets.size():
		print("CAPTURE OK : ", sortie, " (", sujets.size(), " modèles)")
		quit()
		return
	var s: Dictionary = sujets[i_sujet]
	if s.table == "apparences":
		modele = load("res://scripts/monde/personnages.gd").creer(s.cle)
	else:
		modele = load("res://scripts/monde/modeles.gd").instancier(s.cle)
	if modele == null:
		push_error("Meshy : %s ne se charge pas" % s.cle)
		_suivant()
		return
	scene.add_child(modele)
	var M = load("res://scripts/monde/modeles.gd")
	var boite: AABB = M.englobant(modele)
	hauteur = max(boite.size.y, 0.5)
	milieu = Vector3(boite.get_center().x, 0.0, boite.get_center().z)
	var lecteur := _lecteur(modele)
	if lecteur:
		var nom := animation if lecteur.has_animation(animation) else ""
		if nom == "" and lecteur.has_animation("Idle"):
			nom = "Idle"
		if nom != "":
			lecteur.play(nom)
			lecteur.seek(instant, true)
			lecteur.pause()
	_placer_camera()
	attente = 0


func _lecteur(n: Node) -> AnimationPlayer:
	for a in n.find_children("*", "AnimationPlayer", true, false):
		return a
	return null


func _placer_camera() -> void:
	var angle := deg_to_rad(ANGLES.values()[i_angle])
	var d := hauteur * 2.6 + 1.0
	var cible := milieu + Vector3(0, hauteur * 0.5, 0)
	camera.look_at_from_position(cible + Vector3(sin(angle) * d, hauteur * 0.25, cos(angle) * d), cible)


func _process(_d):
	if i_sujet >= sujets.size():
		return false
	attente += 1
	if attente < 12:
		return false
	var s: Dictionary = sujets[i_sujet]
	var nom_angle: String = ANGLES.keys()[i_angle]
	root.get_viewport().get_texture().get_image().save_png(sortie + "%s_%s.png" % [s.cle, nom_angle])
	i_angle += 1
	attente = 0
	if i_angle >= ANGLES.size():
		_suivant()
	else:
		_placer_camera()
	return false
