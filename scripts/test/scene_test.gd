extends Node3D
## Scène de test de l'étape 1 : un sol, des arbres provisoires, un héros provisoire,
## la caméra inclinée et le shader toon. Tout est construit par code pour l'instant ;
## les vrais modèles (VRoid, Quaternius) remplaceront ces formes simples.

const SHADER_TOON := preload("res://shaders/toon.gdshader")
const SHADER_CONTOUR := preload("res://shaders/contour.gdshader")
const Joueur := preload("res://scripts/joueur/joueur.gd")
const CameraSuivi := preload("res://scripts/joueur/camera_suivi.gd")
const BoiteDialogue := preload("res://scripts/systeme/boite_dialogue.gd")
const Pnj := preload("res://scripts/monde/pnj.gd")

## Modèle VRoid du héros. Si le fichier manque, une capsule provisoire le remplace.
const MODELE_HEROS := "res://assets/personnages/AvatarSample_B.vrm"
## Animations humanoïdes (Quaternius, CC0), déjà converties au squelette standard de Godot.
const ANIMATIONS := "res://assets/animations/UAL1_Standard.glb"
const ANIMS_UTILES := ["Idle", "Walk", "Jog_Fwd", "Sprint"]


func _ready() -> void:
	_creer_controles()
	_creer_ambiance()
	_creer_sol()
	_creer_foret()
	var heros := _creer_heros()
	_creer_camera(heros)
	_creer_dialogues()


func _creer_controles() -> void:
	# Clavier (ZQSD, WASD, flèches) et manette (stick gauche, croix).
	_action("haut", [KEY_Z, KEY_W, KEY_UP], JOY_AXIS_LEFT_Y, -1.0, JOY_BUTTON_DPAD_UP)
	_action("bas", [KEY_S, KEY_DOWN], JOY_AXIS_LEFT_Y, 1.0, JOY_BUTTON_DPAD_DOWN)
	_action("gauche", [KEY_Q, KEY_A, KEY_LEFT], JOY_AXIS_LEFT_X, -1.0, JOY_BUTTON_DPAD_LEFT)
	_action("droite", [KEY_D, KEY_RIGHT], JOY_AXIS_LEFT_X, 1.0, JOY_BUTTON_DPAD_RIGHT)
	if not InputMap.has_action("interagir"):
		InputMap.add_action("interagir")
		for touche in [KEY_E, KEY_SPACE, KEY_ENTER]:
			var ev := InputEventKey.new()
			ev.physical_keycode = touche
			InputMap.action_add_event("interagir", ev)
		var bouton := InputEventJoypadButton.new()
		bouton.button_index = JOY_BUTTON_A
		InputMap.action_add_event("interagir", bouton)


func _action(nom: String, touches: Array, axe: JoyAxis, sens: float, bouton: JoyButton) -> void:
	if InputMap.has_action(nom):
		return
	InputMap.add_action(nom, 0.3)
	for touche in touches:
		var ev := InputEventKey.new()
		ev.physical_keycode = touche
		InputMap.action_add_event(nom, ev)
	var stick := InputEventJoypadMotion.new()
	stick.axis = axe
	stick.axis_value = sens
	InputMap.action_add_event(nom, stick)
	var croix := InputEventJoypadButton.new()
	croix.button_index = bouton
	InputMap.action_add_event(nom, croix)


func _materiau(couleur: Color, contour := true) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_TOON
	mat.set_shader_parameter("couleur", couleur)
	if contour:
		var contour_mat := ShaderMaterial.new()
		contour_mat.shader = SHADER_CONTOUR
		mat.next_pass = contour_mat
	return mat


func _creer_ambiance() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.62, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.45, 0.55)
	env.ambient_light_energy = 0.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.55, 0.62, 0.72)
	env.fog_density = 0.01
	var monde := WorldEnvironment.new()
	monde.environment = env
	add_child(monde)

	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	soleil.light_energy = 1.2
	soleil.shadow_enabled = true
	# Ombres plus nettes : moins de distance couverte, bords adoucis.
	soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	soleil.directional_shadow_max_distance = 40.0
	soleil.shadow_blur = 1.5
	soleil.shadow_bias = 0.05
	add_child(soleil)


func _creer_sol() -> void:
	var sol := StaticBody3D.new()
	sol.name = "Sol"
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(60.0, 1.0, 60.0)
	forme.shape = boite
	forme.position.y = -0.5
	sol.add_child(forme)

	var visuel := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(60.0, 60.0)
	plan.material = _materiau(Color(0.36, 0.48, 0.30), false)
	visuel.mesh = plan
	sol.add_child(visuel)
	add_child(sol)


func _creer_foret() -> void:
	# Graine fixe : la forêt est la même à chaque lancement.
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 330
	var tronc_mat := _materiau(Color(0.38, 0.27, 0.20))
	var feuille_mat := _materiau(Color(0.20, 0.38, 0.26))
	var roche_mat := _materiau(Color(0.50, 0.50, 0.54))

	for i in 45:
		var pos := Vector3(hasard.randf_range(-27.0, 27.0), 0.0, hasard.randf_range(-27.0, 27.0))
		if pos.length() < 5.0:
			continue  # laisser une clairière au départ
		var taille := hasard.randf_range(0.8, 1.5)
		var arbre := StaticBody3D.new()
		arbre.position = pos

		var tronc := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.18 * taille
		cyl.bottom_radius = 0.25 * taille
		cyl.height = 1.6 * taille
		cyl.material = tronc_mat
		tronc.mesh = cyl
		tronc.position.y = 0.8 * taille
		arbre.add_child(tronc)

		var feuillage := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 1.1 * taille
		cone.height = 2.6 * taille
		cone.material = feuille_mat
		feuillage.mesh = cone
		feuillage.position.y = 2.6 * taille
		arbre.add_child(feuillage)

		var col := CollisionShape3D.new()
		var cyl_col := CylinderShape3D.new()
		cyl_col.radius = 0.3 * taille
		cyl_col.height = 2.0
		col.shape = cyl_col
		col.position.y = 1.0
		arbre.add_child(col)
		add_child(arbre)

	for i in 12:
		var roche := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		var r := hasard.randf_range(0.3, 0.8)
		sphere.radius = r
		sphere.height = r * 1.2
		sphere.material = roche_mat
		roche.mesh = sphere
		roche.position = Vector3(hasard.randf_range(-25.0, 25.0), r * 0.3, hasard.randf_range(-25.0, 25.0))
		add_child(roche)


func _creer_heros() -> CharacterBody3D:
	var heros := CharacterBody3D.new()
	heros.name = "Heros"
	heros.set_script(Joueur)
	heros.position = Vector3(0.0, 1.0, 0.0)

	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	col.shape = capsule
	col.position.y = 0.85
	heros.add_child(col)

	var modele := Node3D.new()
	modele.name = "Modele"
	var scene_vrm: PackedScene = null
	if ResourceLoader.exists(MODELE_HEROS):
		scene_vrm = load(MODELE_HEROS) as PackedScene
	if scene_vrm:
		# Le modèle VRoid regarde vers +Z, comme le déplacement du héros.
		var vrm := scene_vrm.instantiate()
		modele.add_child(vrm)
		heros.animations = _brancher_animations(vrm)
	else:
		push_warning("Modèle du héros introuvable, capsule provisoire utilisée : " + MODELE_HEROS)
		_ajouter_capsule(modele)
	heros.add_child(modele)

	heros.modele = modele
	add_child(heros)
	return heros


func _creer_camera(heros: CharacterBody3D) -> void:
	var cam := Camera3D.new()
	cam.set_script(CameraSuivi)
	cam.fov = 50.0
	cam.cible = heros
	heros.camera = cam
	add_child(cam)
	cam.make_current()


func _ajouter_capsule(modele: Node3D) -> void:
	# Visuel provisoire : une capsule et un "nez" pour voir où il regarde.
	var corps := MeshInstance3D.new()
	var corps_mesh := CapsuleMesh.new()
	corps_mesh.radius = 0.35
	corps_mesh.height = 1.7
	corps_mesh.material = _materiau(Color(0.75, 0.30, 0.28))
	corps.mesh = corps_mesh
	corps.position.y = 0.85
	modele.add_child(corps)
	var nez := MeshInstance3D.new()
	var nez_mesh := BoxMesh.new()
	nez_mesh.size = Vector3(0.2, 0.15, 0.3)
	nez_mesh.material = _materiau(Color(0.95, 0.85, 0.70))
	nez.mesh = nez_mesh
	nez.position = Vector3(0.0, 1.35, 0.35)
	modele.add_child(nez)


func _brancher_animations(racine: Node) -> AnimationPlayer:
	# Copie les animations sur le squelette du héros, en recalant les chemins des pistes.
	var squelettes := racine.find_children("*", "Skeleton3D", true, false)
	if squelettes.is_empty():
		push_warning("Aucun squelette trouvé dans le modèle du héros.")
		return null
	var squelette: Skeleton3D = squelettes[0]
	if squelette.find_bone("Hips") == -1:
		push_warning("Os du héros non standard (premier os : %s), animations désactivées." % squelette.get_bone_name(0))
		return null
	var source := load(ANIMATIONS) as PackedScene
	if source == null:
		push_warning("Animations introuvables : " + ANIMATIONS)
		return null
	var instance := source.instantiate()
	var lecteur_source := instance.find_child("AnimationPlayer", true, false) as AnimationPlayer

	var lecteur := AnimationPlayer.new()
	lecteur.name = "Animations"
	racine.add_child(lecteur)
	var chemin := str(racine.get_path_to(squelette))
	var bibliotheque := AnimationLibrary.new()
	for nom in ANIMS_UTILES:
		if lecteur_source == null or not lecteur_source.has_animation(nom):
			continue
		var anim: Animation = lecteur_source.get_animation(nom).duplicate(true)
		for i in range(anim.get_track_count() - 1, -1, -1):
			var os := anim.track_get_path(i).get_concatenated_subnames()
			if os == "" or squelette.find_bone(os) == -1:
				anim.remove_track(i)
			else:
				anim.track_set_path(i, NodePath(chemin + ":" + os))
		anim.loop_mode = Animation.LOOP_LINEAR
		bibliotheque.add_animation(nom, anim)
	lecteur.add_animation_library("", bibliotheque)
	instance.free()
	if lecteur.has_animation("Idle"):
		lecteur.play("Idle")
	return lecteur


func _creer_dialogues() -> void:
	add_child(BoiteDialogue.new())

	# Premier PNJ (visuel provisoire). Personnage et répliques originaux.
	var pnj := Node3D.new()
	pnj.set_script(Pnj)
	pnj.nom = "Ysolde, garde-forestière"
	pnj.lignes = PackedStringArray([
		"Halte, voyageur. Peu de gens s'aventurent encore dans le Bois de Cendre.",
		"Les éclaireurs de l'Empire ont été vus au nord. Ils cherchent les anciens cristaux.",
		"Si tu comptes partir à l'aventure, il te faudra un compagnon. Une créature liée à toi.",
		"Reviens me voir quand tu seras prêt. La forêt t'observe.",
	])
	pnj.position = Vector3(3.0, 0.0, -3.0)
	var corps := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.3
	capsule.height = 1.6
	capsule.material = _materiau(Color(0.30, 0.45, 0.70))
	corps.mesh = capsule
	corps.position.y = 0.8
	pnj.add_child(corps)
	var obstacle := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var forme := CapsuleShape3D.new()
	forme.radius = 0.3
	forme.height = 1.6
	col.shape = forme
	col.position.y = 0.8
	obstacle.add_child(col)
	pnj.add_child(obstacle)
	add_child(pnj)
