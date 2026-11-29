extends Camera3D
## Caméra de dessus inclinée qui suit le héros en douceur.
## Un décor qui passe entre elle et le héros (arbre, toit…) devient transparent.
## Elle tourne autour du héros : touches « camera_gauche/droite », stick droit, ou clic droit
## maintenu + souris. La vitesse suit le réglage « Sensibilité de la caméra ».

const Options := preload("res://scripts/systeme/options.gd")
## Vitesse de rotation (radians par seconde) à sensibilité 100 %.
const VITESSE_ROTATION := 2.0

## Angle autour du héros, gardé d'une zone à l'autre.
static var angle := 0.0

@export var cible: Node3D
@export var decalage := Vector3(0.0, 5.5, 5.5)
@export var reactivite := 6.0
## Transparence d'un décor qui cache le héros (0 = opaque, 1 = invisible).
@export var estompe := 0.97

## Décors estompés en ce moment.
var _estompes: Array = []


func _ready() -> void:
	if cible:
		global_position = cible.global_position + _decalage()
		look_at(cible.global_position + Vector3(0.0, 0.9, 0.0))


func _process(delta: float) -> void:
	if not cible:
		return
	if InputMap.has_action("camera_gauche") and not get_tree().paused:
		angle += Input.get_axis("camera_gauche", "camera_droite") * VITESSE_ROTATION * Options.sensibilite() * delta
	var voulu := cible.global_position + _decalage()
	global_position = global_position.lerp(voulu, 1.0 - exp(-reactivite * delta))
	look_at(cible.global_position + Vector3(0.0, 0.9, 0.0))
	_estomper()


func _decalage() -> Vector3:
	return decalage.rotated(Vector3.UP, angle)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) and not get_tree().paused:
		angle -= event.relative.x * 0.006 * Options.sensibilite()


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
	for d in _estompes:
		if is_instance_valid(d) and not d in caches:
			_regler(d, 0.0)
	for d in caches:
		if not d in _estompes:
			_regler(d, estompe)
	_estompes = caches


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
