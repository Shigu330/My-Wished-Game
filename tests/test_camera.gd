extends SceneTree
## Caméra d'exploration (SUIVI P-58) : les touches et la souris tournent la vue dans le bon sens,
## l'orbite reste sur le cercle autour du héros (pas de raccourci à travers), les axes s'inversent
## sur demande, la molette rapproche ou éloigne.
## Lancer : godot --headless --path . -s tests/test_camera.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (les options sont changées en mémoire seulement).

var ok := 0
var echecs: PackedStringArray = []
var Cam
var Options
var _cam: Camera3D
var _heros: Node3D
var _image := 0
var _etape := 0
var _avant := Vector3.ZERO


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	Options = load("res://scripts/systeme/options.gd")
	Options._lire()
	Options._valeurs["sensibilite_camera"] = 100
	Options._valeurs["sensibilite_souris"] = 100
	Options._valeurs["inverser_camera_x"] = false
	Options._valeurs["inverser_camera_y"] = false
	load("res://scripts/systeme/controles.gd").installer(true)
	Cam = load("res://scripts/joueur/camera_suivi.gd")
	Cam.angle = 0.0
	Cam.inclinaison = 45.0
	Cam.zoom = 1.0
	_heros = Node3D.new()
	root.add_child(_heros)
	_cam = Camera3D.new()
	_cam.set_script(Cam)
	_cam.cible = _heros
	root.add_child(_cam)


## Direction du regard, à plat (vue de dessus).
func _regard() -> Vector3:
	var f := -_cam.global_transform.basis.z
	f.y = 0.0
	return f.normalized()


## Signe du virage entre deux regards : > 0 = la vue a tourné vers la gauche, < 0 = vers la droite.
func _virage(a: Vector3, b: Vector3) -> float:
	return a.cross(b).y


func _process(_delta: float) -> bool:
	_image += 1
	if _image < 3:
		return false
	match _etape:
		0:
			_avant = _regard()
			Input.action_press("camera_droite")
			_etape = 1
			_image = 0
		1:
			if _image < 20:
				return false
			Input.action_release("camera_droite")
			var apres := _regard()
			verifier("E (« Tourner la caméra (droite) ») tourne la vue vers la droite", _virage(_avant, apres) < -0.05,
				"virage %.3f" % _virage(_avant, apres))
			verifier("Pendant la rotation, la caméra reste à la même distance du héros",
				absf(_cam.global_position.distance_to(_heros.global_position) - 5.5 * sqrt(2.0)) < 0.05,
				"%.2f m" % _cam.global_position.distance_to(_heros.global_position))
			_avant = apres
			Input.action_press("camera_gauche")
			_etape = 2
			_image = 0
		2:
			if _image < 20:
				return false
			Input.action_release("camera_gauche")
			var apres := _regard()
			verifier("A (« Tourner la caméra (gauche) ») tourne la vue vers la gauche", _virage(_avant, apres) > 0.05,
				"virage %.3f" % _virage(_avant, apres))
			_souris()
			_etape = 3
			_image = 0
		3:
			# La caméra a fini de bouger : l'arbre se pose entre elle et le héros, puis on laisse passer des images.
			if _image == 3:
				_poser_arbre()
			if _image < 8:
				return false
			_verifier_trou()
			print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
			quit(1 if echecs.size() > 0 else 0)
	return false


## Correction 03/12 (un feuillu cachait le héros, la fenêtre percée restait au centre de l'écran) : un arbre
## estompable posé entre la caméra et le héros.
var _arbre: Node3D
var _feuilles: MeshInstance3D


func _poser_arbre() -> void:
	_arbre = Node3D.new()
	_feuilles = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/toon.gdshader")
	sphere.material = m
	_feuilles.mesh = sphere
	_arbre.add_child(_feuilles)
	_arbre.add_to_group("estompable")
	_arbre.set_meta("rayon_estompe", 1.0)
	_arbre.set_meta("hauteur_estompe", 6.0)
	root.add_child(_arbre)
	_arbre.global_position = _heros.global_position.lerp(Vector3(_cam.global_position.x, 0.0, _cam.global_position.z), 0.45)


## La fenêtre percée suit le héros à l'écran et le couvre en entier ; les shaders du décor la lisent.
func _verifier_trou() -> void:
	var vue := _cam.get_viewport().get_visible_rect().size
	var pied := _cam.unproject_position(_heros.global_position)
	var tete := _cam.unproject_position(_heros.global_position + Vector3(0.0, 1.8, 0.0))
	var voulu := (pied + tete) * 0.5 / vue
	# La caméra note aussi sur le décor ce qu'elle donne aux shaders (« trou » : [centre, rayon]) : sans carte
	# graphique (--headless), les paramètres d'instance ne se relisent pas.
	var trou: Array = _arbre.get_meta("trou", [null, null])
	var centre = trou[0]
	var rayon = trou[1]
	verifier("Feuillage devant le héros : la fenêtre percée est centrée sur le héros à l'écran (%s)" % str(voulu),
		centre is Vector2 and (centre as Vector2).distance_to(voulu) < 0.01, str(centre))
	verifier("Feuillage devant le héros : la fenêtre couvre le héros des pieds à la tête",
		rayon != null and float(rayon) * vue.y * 0.45 >= pied.distance_to(tete) * 0.5, "rayon %s, héros %.0f px" % [str(rayon), pied.distance_to(tete)])
	var sans: Array = ["toon", "contour", "cape", "cape_contour"].filter(func(n): return not "VIEWPORT_SIZE * trou_centre" in (load("res://shaders/%s.gdshader" % n) as Shader).code)
	verifier("Les shaders estompables percent leur fenêtre autour du héros (trou_centre)", sans.is_empty(), str(sans))


func _souris() -> void:
	# Souris vers la droite : la vue tourne vers la droite, tout de suite (sans traîner).
	var a0: float = Cam.angle
	Cam.orienter_souris(Vector2(100.0, 0.0))
	verifier("Souris vers la droite : la vue tourne vers la droite", Cam.angle < a0, "%.3f → %.3f" % [a0, Cam.angle])
	verifier("100 pixels de souris tournent d'environ 26° à sensibilité 100 %",
		absf(rad_to_deg(a0 - Cam.angle) - 25.8) < 1.0, "%.1f°" % rad_to_deg(a0 - Cam.angle))
	# Souris vers le haut : regarder vers l'horizon (la caméra descend).
	var i0: float = Cam.inclinaison
	Cam.orienter_souris(Vector2(0.0, -50.0))
	verifier("Souris vers le haut : la caméra regarde vers l'horizon", Cam.inclinaison < i0, "%.1f → %.1f" % [i0, Cam.inclinaison])
	Cam.orienter_souris(Vector2(0.0, -10000.0))
	verifier("L'inclinaison reste dans ses bornes", is_equal_approx(Cam.inclinaison, Cam.INCLINAISON_MIN), str(Cam.inclinaison))
	Cam.inclinaison = 45.0
	# Axes inversés sur demande.
	Options._valeurs["inverser_camera_x"] = true
	Options._valeurs["inverser_camera_y"] = true
	a0 = Cam.angle
	i0 = Cam.inclinaison
	Cam.orienter_souris(Vector2(100.0, -50.0))
	verifier("Axe horizontal inversé : souris à droite = vue à gauche", Cam.angle > a0)
	verifier("Axe vertical inversé : souris vers le haut = vue de plus haut", Cam.inclinaison > i0)
	Options._valeurs["inverser_camera_x"] = false
	Options._valeurs["inverser_camera_y"] = false
	# Sensibilité souris séparée de celle du clavier.
	Options._valeurs["sensibilite_souris"] = 200
	a0 = Cam.angle
	Cam.orienter_souris(Vector2(100.0, 0.0))
	verifier("Sensibilité souris 200 % : deux fois plus de rotation", absf(rad_to_deg(a0 - Cam.angle) - 51.6) < 2.0,
		"%.1f°" % rad_to_deg(a0 - Cam.angle))
	Options._valeurs["sensibilite_souris"] = 100
	# Molette : rapprocher puis éloigner, dans des bornes.
	var molette := InputEventMouseButton.new()
	molette.button_index = MOUSE_BUTTON_WHEEL_UP
	molette.pressed = true
	var z0: float = Cam.zoom
	_cam._unhandled_input(molette)
	verifier("Molette vers l'avant : la caméra se rapproche", Cam.zoom < z0, "%.2f → %.2f" % [z0, Cam.zoom])
	for i in 50:
		_cam._unhandled_input(molette)
	verifier("Le rapprochement s'arrête à sa limite", is_equal_approx(Cam.zoom, Cam.ZOOM_MIN), str(Cam.zoom))
	Cam.zoom = 1.0
