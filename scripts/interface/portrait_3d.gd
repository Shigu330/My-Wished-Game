extends SubViewportContainer
## Portrait 3D d'un héros ou d'une créature, pour les menus : le vrai modèle du jeu,
## éclairé dans son propre petit monde, qui tourne doucement sur lui-même.
## On peut le faire tourner à la souris (clic gauche maintenu). Sans modèle : rien n'est affiché.

const Modeles := preload("res://scripts/monde/modeles.gd")
const Personnages := preload("res://scripts/monde/personnages.gd")

## Quand on ne le touche pas : il se balance doucement autour de la vue de trois quarts face.
const ANGLE_REPOS := 0.45
const BALANCEMENT := 0.4

var _vue: SubViewport
var _socle: Node3D
var _camera: Camera3D
var _tire := false
var _pause_auto := 0.0
var _temps := 0.0
var _angle_main := 0.0
var _boite := AABB()
## Recul de la caméra (1 = au plus juste ; plus grand = plus de marge autour du modèle).
var recul := 1.0
## Part de la largeur du modèle prise en compte (moins de 1 : on accepte qu'une arme frôle le bord
## pour que le personnage remplisse la hauteur d'un cadre étroit).
var poids_largeur := 1.0
## Remonte le modèle dans l'image (part de la hauteur), pour laisser le bas libre (un médaillon).
var remonter := 0.0


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_vue = SubViewport.new()
	_vue.own_world_3d = true
	_vue.transparent_bg = true
	_vue.msaa_3d = Viewport.MSAA_4X
	_vue.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_vue)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.78, 0.85)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	_vue.add_child(env)
	var cle := DirectionalLight3D.new()
	cle.rotation_degrees = Vector3(-35.0, 35.0, 0.0)
	cle.light_energy = 1.25
	_vue.add_child(cle)
	var contre := DirectionalLight3D.new()
	contre.rotation_degrees = Vector3(-20.0, 200.0, 0.0)
	contre.light_energy = 0.6
	contre.light_color = Color(0.70, 0.88, 0.95)
	_vue.add_child(contre)
	_socle = Node3D.new()
	_vue.add_child(_socle)
	_camera = Camera3D.new()
	_camera.fov = 30.0
	_vue.add_child(_camera)
	resized.connect(_cadrer)


## Montre un héros (son apparence et son équipement visible). Rend false s'il n'a pas de modèle.
func montrer_heros(id_heros: String) -> bool:
	var ap := Personnages.apparence_combattant(id_heros)
	var m: Node3D = Personnages.creer(ap, true, id_heros) if ap != "" else null
	return _poser(m, "Idle")


## Montre une créature par son animal (ou son modèle), plus grande à l'Éveil et à la Forme.
func montrer_creature(animal: String, graine := 0, stade := 1) -> bool:
	if animal == "" or not Modeles.existe(animal):
		return _poser(null, "")
	var reglages := {}
	if stade >= 2:
		reglages["hauteur"] = float(Modeles.entree(animal).get("hauteur", 1.0)) * (1.15 if stade == 2 else 1.35)
	return _poser(Modeles.instancier(animal, graine, reglages), "Idle")


func _poser(m: Node3D, anim: String) -> bool:
	for x in _socle.get_children():
		x.queue_free()
	visible = m != null
	if m == null:
		return false
	_temps = 0.0
	_angle_main = 0.0
	_socle.rotation.y = ANGLE_REPOS
	_socle.add_child(m)
	if anim != "":
		var lecteur: AnimationPlayer = m.get_meta("animations") if m.has_meta("animations") else Personnages.animations_de(m)
		if lecteur and lecteur.has_animation(anim):
			lecteur.play(anim)
		else:
			Modeles.jouer(m, anim)
	# Cadrage : tout le modèle dans l'image, vu un peu de haut et de trois quarts.
	var boite := Modeles.englobant(m)
	if boite.size.length() < 0.01:
		boite = AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 1.7, 0.8))
	# Centré sur l'axe de rotation, pour qu'il tourne sur lui-même.
	m.position -= Vector3(boite.get_center().x, 0.0, boite.get_center().z)
	_boite = boite
	_cadrer()
	return true


## Place la caméra pour que tout le modèle tienne dans le cadre, en hauteur comme en largeur
## (un ours dans un cadre étroit recule la caméra au lieu d'être coupé).
func _cadrer() -> void:
	# Taille pas encore connue (avant la mise en page) : on attendra « resized ».
	if _boite.size.length() < 0.01 or size.x < 2.0 or size.y < 2.0:
		return
	var aspect := size.x / size.y
	var demi_v := tan(deg_to_rad(_camera.fov * 0.5))
	var centre := Vector3(0.0, _boite.get_center().y, 0.0)
	var rayon_v := maxf(_boite.size.y * 0.55, maxf(_boite.size.x, _boite.size.z) * 0.35)
	# En largeur : le côté le plus large (une arme peut frôler le bord quand il tourne).
	var rayon_h := maxf(_boite.size.x, _boite.size.z) * 0.5 * 0.9 * poids_largeur
	var dist := maxf(rayon_v / demi_v * 0.95, rayon_h / (demi_v * aspect)) * recul
	var vise := centre - Vector3(0.0, remonter * 2.0 * dist * demi_v, 0.0)
	_camera.transform = Transform3D(Basis(), vise + Vector3(0.0, rayon_v * 0.25, dist)).looking_at(vise)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_pause_auto = maxf(0.0, _pause_auto - delta)
	if not _tire and _pause_auto <= 0.0:
		# Revient doucement de l'angle donné à la main, puis se balance.
		_angle_main = lerpf(_angle_main, 0.0, 1.0 - exp(-1.5 * delta))
		_temps += delta
		_socle.rotation.y = ANGLE_REPOS + _angle_main + sin(_temps * 0.7) * BALANCEMENT


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_tire = event.pressed
		_pause_auto = 2.5
		accept_event()
	elif event is InputEventMouseMotion and _tire:
		_angle_main += event.relative.x * 0.012
		_socle.rotation.y = ANGLE_REPOS + _angle_main + sin(_temps * 0.7) * BALANCEMENT
		accept_event()
