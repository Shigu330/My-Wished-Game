extends SceneTree
## Gros plan d'un héros et de son arme en main, de face, de profil et de trois quarts, à l'arrêt
## (Idle) : pour régler la prise des armes (apparences.json › position / rotation).
## Lancer : godot --path . -s res://tests/capture_arme.gd -- <dossier de sortie> [id_heros] [animation] [options]
## options (séparées par des virgules) : « propre » = l'arme propre de l'apparence, sans l'équipement visible ;
## « repos » = arme rangée (exploration) ; « equiper=<objet> » = le héros porte cet objet en arme.
## Prend arme_<id>_face.png, arme_<id>_profil.png, arme_<id>_34.png.
var n := 0
var sortie := "user://"
var id := "lys"
var anim := "Idle"
var options: PackedStringArray = []
var cam: Camera3D
var modele: Node3D
const VUES := [["face", 0.0], ["34", 45.0], ["profil", 90.0]]


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		id = args[1]
	if args.size() > 2:
		anim = args[2]
	if args.size() > 3:
		options = args[3].split(",")
	DirAccess.make_dir_recursive_absolute(sortie)
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	var Personnages = load("res://scripts/monde/personnages.gd")
	# « equiper=<objet> » : le héros porte cet objet en arme (ex. equiper=masse_cloutee, pour la masse P-12).
	for o in options:
		if o.begins_with("equiper="):
			load("res://scripts/systeme/donnees.gd").assurer()
			load("res://scripts/systeme/voies.gd").etat(id).equipement["arme"] = o.trim_prefix("equiper=")
	var monde := Node3D.new()
	root.add_child(monde)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.12, 0.15, 0.19)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.8, 0.85)
	e.ambient_light_energy = 0.6
	env.environment = e
	monde.add_child(env)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-40, 30, 0)
	monde.add_child(l)
	modele = Personnages.creer(Personnages.apparence_combattant(id), "repos" in options, "" if "propre" in options else id)
	monde.add_child(modele)
	var lecteur = Personnages.animations_de(modele)
	if lecteur and lecteur.has_animation(anim):
		lecteur.play(anim)
	cam = Camera3D.new()
	cam.fov = 35.0
	monde.add_child(cam)


func _process(_d):
	n += 1
	if n == 35:
		_diagnostic()
	for i in VUES.size():
		if n == 40 + i * 30:
			var a := deg_to_rad(float(VUES[i][1]))
			cam.position = Vector3(sin(a) * 3.2, 1.2, cos(a) * 3.2)
			cam.look_at(Vector3(0, 0.95, 0))
		if n == 55 + i * 30:
			root.get_viewport().get_texture().get_image().save_png(sortie + "arme_%s%s_%s.png" % [id, ("_" + "_".join(options)) if options.size() > 0 else "", VUES[i][0]])
	if n > 55 + VUES.size() * 30:
		quit()
	return false


## Où sont la main, l'attache et l'arme (pour régler les prises sans deviner).
func _diagnostic() -> void:
	var sqs := modele.find_children("*", "Skeleton3D", true, false)
	print("DIAG squelettes : ", sqs.map(func(x): return str(modele.get_path_to(x)) + " (" + str(x.get_bone_count()) + " os)"))
	for sq in sqs:
		var i: int = sq.find_bone("RightHand")
		if i == -1:
			continue
		print("DIAG ", modele.get_path_to(sq), " RightHand pose monde = ", (sq.global_transform * sq.get_bone_global_pose(i)).origin,
			" repos = ", (sq.global_transform * sq.get_bone_global_rest(i)).origin, " echelle squelette = ", sq.global_transform.basis.get_scale())
	for a in modele.find_children("*", "BoneAttachment3D", true, false):
		print("DIAG attache ", a.name, " os=", a.bone_name, " parent=", modele.get_path_to(a.get_parent()), " monde=", a.global_position,
			" externe=", a.use_external_skeleton)
		for c in a.get_children():
			if c is Node3D:
				print("DIAG    objet ", c.name, " monde=", c.global_position, " axeY=", c.global_transform.basis.y.normalized())
	var lecteur = load("res://scripts/monde/personnages.gd").animations_de(modele)
	if lecteur:
		print("DIAG animation ", lecteur.current_animation, " racine=", lecteur.root_node, " en cours=", lecteur.is_playing())
