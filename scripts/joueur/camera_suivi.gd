extends Camera3D
## Caméra de dessus inclinée qui suit le héros en douceur.
## Un décor qui passe entre elle et le héros (arbre, toit…) devient transparent.
## Un mur ou une maison qui la gênerait (surtout caméra basse) la fait avancer devant lui.
## Elle tourne autour du héros comme dans les jeux d'action-aventure récents (SUIVI P-58) :
## « camera_droite » (E en AZERTY) ou le stick droit vers la droite tourne la VUE vers la droite ;
## clic droit maintenu : le curseur disparaît et la souris oriente la caméra dans les deux axes
## (droite = regarder à droite, haut = regarder vers l'horizon) ; la molette rapproche ou éloigne.
## Réglages : sensibilité clavier/manette, sensibilité souris, inversion de chaque axe (Options).
## La caméra suit le héros en douceur, mais tourne sans retard : elle reste toujours sur le cercle
## autour de lui (avant, elle coupait à travers le cercle et traînait derrière la souris).

const Options := preload("res://scripts/systeme/options.gd")
## Vitesse de rotation (radians par seconde) à sensibilité 100 %.
const VITESSE_ROTATION := 2.0

## Angle autour du héros, gardé d'une zone à l'autre.
static var angle := 0.0
## Inclinaison (degrés au-dessus de l'horizontale), gardée aussi : de 20° (on voit l'horizon
## et les repères lointains) à 60° (vue de dessus). 45° = la vue d'origine.
static var inclinaison := 45.0
const INCLINAISON_MIN := 20.0
const INCLINAISON_MAX := 60.0
## Rapprocher / éloigner (molette) : facteur de distance, gardé d'une zone à l'autre.
static var zoom := 1.0
const ZOOM_MIN := 0.65
const ZOOM_MAX := 1.5
## Souris à sensibilité 100 % : radians par pixel (horizontal), degrés par pixel (vertical).
const SOURIS_RAD_PAR_PIXEL := 0.0045
const SOURIS_DEG_PAR_PIXEL := 0.18

@export var cible: Node3D
@export var decalage := Vector3(0.0, 5.5, 5.5)
@export var reactivite := 6.0
## Transparence d'un décor qui cache le héros (0 = opaque, 1 = invisible).
@export var estompe := 0.97

## Décors estompés en ce moment.
var _estompes: Array = []
## Décors cachés en entier (la caméra est dedans).
var _caches_entiers: Array = []
## Point suivi (le héros, lissé) : la caméra tourne autour de lui.
var _pivot := Vector3.ZERO
## Clic droit maintenu : la souris oriente la caméra (curseur capturé).
var _souris_capturee := false


func _ready() -> void:
	if cible:
		_pivot = cible.global_position
		global_position = cible.global_position + _decalage()
		look_at(cible.global_position + Vector3(0.0, 0.9, 0.0))


func _process(delta: float) -> void:
	if not cible:
		return
	if get_tree().paused:
		_liberer_souris()
	if InputMap.has_action("camera_gauche") and not get_tree().paused:
		tourner_vue(Input.get_axis("camera_gauche", "camera_droite") * VITESSE_ROTATION * Options.sensibilite() * delta
			* (-1.0 if Options.valeur("inverser_camera_x", false) else 1.0))
	if InputMap.has_action("camera_haut") and not get_tree().paused:
		incliner(Input.get_axis("camera_haut", "camera_bas") * 35.0 * Options.sensibilite() * delta
			* (-1.0 if Options.valeur("inverser_camera_y", false) else 1.0))
	# Le héros est suivi en douceur ; l'orbite, elle, s'applique tout de suite autour de ce point.
	_pivot = _pivot.lerp(cible.global_position, 1.0 - exp(-reactivite * 1.5 * delta))
	if _pivot.distance_to(cible.global_position) > 6.0:
		_pivot = cible.global_position  # passage de zone, téléportation
	var vise := _pivot + Vector3(0.0, 0.9 + clampf((45.0 - inclinaison) / 25.0, 0.0, 1.0) * 1.6, 0.0)
	var depuis_h := cible.global_position + Vector3(0.0, 1.2, 0.0)
	var voulu := _pivot + _decalage()
	var libre := _sans_obstacle(depuis_h, voulu)
	# Obstacle tout près (tente, mur) : plutôt que de coller la caméra au héros, elle monte par-dessus,
	# comme une caméra de Zelda. On essaie des inclinaisons plus hautes, la première dégagée gagne.
	if not libre.is_equal_approx(voulu) and depuis_h.distance_to(libre) < depuis_h.distance_to(voulu) * 0.6:
		var meilleur := libre
		for plus in [12.0, 24.0, 36.0, 50.0]:
			var essai := _pivot + _decalage(minf(inclinaison + plus, 80.0))
			var l2 := _sans_obstacle(depuis_h, essai)
			if l2.is_equal_approx(essai):
				meilleur = essai
				break
			if depuis_h.distance_to(l2) > depuis_h.distance_to(meilleur):
				meilleur = l2
		voulu = meilleur
		libre = meilleur
	if libre.is_equal_approx(voulu):
		global_position = voulu
	else:
		# Un obstacle : on avance tout de suite devant lui (jamais d'image prise dans un mur).
		var depuis := cible.global_position + Vector3(0.0, 1.2, 0.0)
		if depuis.distance_to(global_position) > depuis.distance_to(libre):
			global_position = libre
		else:
			global_position = global_position.lerp(libre, 1.0 - exp(-reactivite * delta))
	# Plus la caméra est basse, plus elle vise haut : l'horizon et les repères lointains entrent dans l'image.
	look_at(vise)
	_estomper()


func _decalage(incl := -1.0) -> Vector3:
	if incl < 0.0:
		incl = inclinaison
	# Même distance que la vue d'origine (un peu plus loin quand on regarde l'horizon).
	var dist := decalage.length() * zoom * lerpf(1.15, 1.0, inverse_lerp(INCLINAISON_MIN, 45.0, clampf(incl, INCLINAISON_MIN, 45.0)))
	var a := deg_to_rad(incl)
	var d := Vector3(0.0, sin(a), cos(a)) * dist
	return d.rotated(Vector3.UP, angle)


## Position la plus proche de « voulu » que rien de solide ne sépare du héros.
## Ignorés : les décors estompables (arbres : ils deviennent transparents ; pas les bâtiments), les murs invisibles
## (bord de zone, paroi) et les personnages.
func _sans_obstacle(depuis: Vector3, voulu: Vector3) -> Vector3:
	if not is_inside_tree() or get_world_3d() == null:
		return voulu
	var espace := get_world_3d().direct_space_state
	var exclus: Array[RID] = []
	if cible is CollisionObject3D:
		exclus.append((cible as CollisionObject3D).get_rid())
	for _i in 6:
		var q := PhysicsRayQueryParameters3D.create(depuis, voulu)
		q.exclude = exclus
		q.hit_back_faces = false
		var r := espace.intersect_ray(q)
		if r.is_empty():
			return voulu
		var corps = r.collider
		if corps is CollisionObject3D and _traversable(corps):
			exclus.append((corps as CollisionObject3D).get_rid())
			continue
		var dir := (voulu - depuis)
		var l := dir.length()
		if l < 0.01:
			return voulu
		var d := maxf(depuis.distance_to(r.position) - 0.35, minf(0.4, l))
		return depuis + dir / l * d
	return voulu


func _traversable(corps: Node) -> bool:
	if corps is CharacterBody3D or corps is RigidBody3D or corps is Area3D:
		return true
	if corps.get_meta("bloque_camera", false):
		return false
	# Obstacle mince (pieu, poteau, lanterne) : on le traverse plutôt que de coller la caméra au héros.
	if not corps.has_meta("mince"):
		corps.set_meta("mince", _est_mince(corps))
	if corps.get_meta("mince"):
		return true
	var n := corps
	while n and n is Node3D:
		if n.is_in_group("estompable"):
			return true
		n = n.get_parent()
	# Mur invisible : aucun maillage dedans.
	return corps.find_children("*", "GeometryInstance3D", true, false).is_empty()


func _est_mince(corps: Node) -> bool:
	var formes := corps.find_children("*", "CollisionShape3D", false, false)
	if formes.is_empty():
		return false
	for f in formes:
		var sh: Shape3D = (f as CollisionShape3D).shape
		if sh is BoxShape3D:
			var t: Vector3 = (sh as BoxShape3D).size
			if minf(t.x, t.z) > 0.8 or maxf(t.x, t.z) > 1.6:
				return false
		elif sh is CylinderShape3D:
			if (sh as CylinderShape3D).radius > 0.45:
				return false
		elif sh is CapsuleShape3D:
			if (sh as CapsuleShape3D).radius > 0.45:
				return false
		else:
			return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	# Clic droit maintenu : la souris oriente la caméra, sans curseur qui bute au bord de l'écran.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			_souris_capturee = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			_liberer_souris()
	if event is InputEventMouseMotion and (_souris_capturee or (event.button_mask & MOUSE_BUTTON_MASK_RIGHT)):
		orienter_souris(event.relative)
	# Molette : rapprocher ou éloigner la caméra.
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = clampf(zoom - 0.06, ZOOM_MIN, ZOOM_MAX)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = clampf(zoom + 0.06, ZOOM_MIN, ZOOM_MAX)


## Tourne la vue : positif = la vue tourne vers la droite (la caméra passe sur la gauche du héros).
static func tourner_vue(radians: float) -> void:
	angle -= radians


## Incline la vue : positif = regarder de plus haut (vers le dessus), négatif = vers l'horizon.
static func incliner(degres: float) -> void:
	inclinaison = clampf(inclinaison + degres, INCLINAISON_MIN, INCLINAISON_MAX)


## Mouvement de souris (pixels) : droite = regarder à droite, haut = regarder vers l'horizon
## (sauf axes inversés dans les Options).
static func orienter_souris(relatif: Vector2) -> void:
	var s := Options.sensibilite_souris()
	var sx := -1.0 if Options.valeur("inverser_camera_x", false) else 1.0
	var sy := -1.0 if Options.valeur("inverser_camera_y", false) else 1.0
	tourner_vue(relatif.x * SOURIS_RAD_PAR_PIXEL * s * sx)
	incliner(relatif.y * SOURIS_DEG_PAR_PIXEL * s * sy)


func _liberer_souris() -> void:
	if _souris_capturee:
		_souris_capturee = false
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _exit_tree() -> void:
	_liberer_souris()


## Estompe les décors du groupe « estompable » qui coupent la ligne caméra → héros.
## Chacun donne son encombrement : meta « rayon_estompe » et « hauteur_estompe » (cylindre
## posé sur son origine). Les autres reprennent leur opacité.
func _estomper() -> void:
	var a := global_position
	var b := cible.global_position + Vector3(0.0, 0.9, 0.0)
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var ab := b2 - a2
	var l2 := maxf(ab.length_squared(), 0.0001)
	var caches: Array = []
	for n in get_tree().get_nodes_in_group("estompable"):
		var d := n as Node3D
		if d == null or not d.is_inside_tree():
			continue
		var p := d.global_position
		var r := float(d.get_meta("rayon_estompe", 1.0))
		var h := float(d.get_meta("hauteur_estompe", 3.0))
		var p2 := Vector2(p.x, p.z)
		var t := clampf((p2 - a2).dot(ab) / l2, 0.0, 1.0)
		if (a2 + ab * t).distance_to(p2) > r + 0.4:
			continue
		# Hauteur de la ligne de vue au-dessus du décor : le cache-t-elle ?
		var y := lerpf(a.y, b.y, t)
		if y < p.y - 0.2 or y > p.y + h + 0.2:
			continue
		if t > 0.98:
			continue
		caches.append(d)
	# Un décor qui contient la caméra elle-même (feuillage d'un arbre en caméra basse) est caché en entier :
	# la trame ne suffit pas quand il remplit tout l'écran.
	var dedans: Array = []
	for d in caches:
		var p2 := Vector2((d as Node3D).global_position.x, (d as Node3D).global_position.z)
		var r := float(d.get_meta("rayon_estompe", 1.0))
		var hh := float(d.get_meta("hauteur_estompe", 3.0))
		if a2.distance_to(p2) < r + 0.6 and a.y < (d as Node3D).global_position.y + hh + 0.3:
			dedans.append(d)
	for d in _caches_entiers:
		if is_instance_valid(d) and not d in dedans:
			(d as Node3D).visible = true
	for d in dedans:
		(d as Node3D).visible = false
	_caches_entiers = dedans
	for d in _estompes:
		if is_instance_valid(d) and not d in caches:
			_regler(d, 0.0)
	for d in caches:
		if not d in _estompes:
			_regler(d, estompe)
	_estompes = caches
	_placer_trou(caches)


## La fenêtre percée suit le héros à l'écran (03/12 : un feuillu près de la caméra le cachait en entier,
## la fenêtre restait au centre de l'écran, au-dessus de lui). Rayon : la moitié de sa taille à l'écran,
## plus une marge, pour qu'il se lise en entier à travers le feuillage.
func _placer_trou(caches: Array) -> void:
	if caches.is_empty():
		return
	var vue := get_viewport().get_visible_rect().size
	if vue.y <= 0.0:
		return
	var pied := cible.global_position
	var tete := pied + Vector3(0.0, 1.8, 0.0)
	if is_position_behind(pied) or is_position_behind(tete):
		return
	var e_pied := unproject_position(pied)
	var e_tete := unproject_position(tete)
	var milieu := (e_pied + e_tete) * 0.5
	# FRAGCOORD part du haut de l'écran, comme unproject_position.
	var centre := Vector2(milieu.x / vue.x, milieu.y / vue.y)
	var rayon := clampf(e_pied.distance_to(e_tete) / vue.y * 0.6 + 0.08, 0.2, 0.5)
	for d in caches:
		(d as Node).set_meta("trou", [centre, rayon])
		for m in (d as Node).find_children("*", "GeometryInstance3D", true, false):
			(m as GeometryInstance3D).set_instance_shader_parameter("trou_centre", centre)
			(m as GeometryInstance3D).set_instance_shader_parameter("trou_rayon", rayon)


func _regler(d: Node, valeur: float) -> void:
	# Trame du shader toon (instance uniform « estompe »), pour chaque maillage du décor.
	var depart := float(d.get_meta("estompe_actuel", 0.0))
	d.set_meta("estompe_actuel", valeur)
	var maillages := d.find_children("*", "GeometryInstance3D", true, false)
	var tw := d.create_tween()
	tw.tween_method(func(v: float) -> void:
		for m in maillages:
			if is_instance_valid(m):
				(m as GeometryInstance3D).set_instance_shader_parameter("estompe", v), depart, valeur, 0.2)
