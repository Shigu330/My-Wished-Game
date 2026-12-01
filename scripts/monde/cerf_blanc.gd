extends Node3D
## Le cerf blanc de la Clairière : il broute, relève la tête et tourne de temps en temps.
## S'il voit le héros devant lui (cône de vue), il détale vers un autre coin du pré.
## On ne l'approche que par derrière, en profitant du moment où il regarde ailleurs.

const Modeles := preload("res://scripts/monde/modeles.gd")
const VUE := 11.0       # m : jusqu'où il voit
const ANGLE := 70.0     # demi-angle du cône de vue, en degrés
const CONTACT := 2.0    # m : assez près pour le toucher
const TOUR := 3.2       # s entre deux changements de direction

var zone: Node = null
var points: Array = []  # coins du pré où il se réfugie
var _i := 0
var _modele: Node3D
var _t := 0.0
var _occupe := false
var _hasard := RandomNumberGenerator.new()


func _ready() -> void:
	_hasard.seed = 1717
	_modele = Modeles.instancier("cerf_elaphe", 1, {"teinte": [1.9, 1.9, 1.85], "gris": 1.0, "hauteur": 1.9})
	if _modele:
		add_child(_modele)
	if not points.is_empty():
		position = points[0]
	rotation.y = _hasard.randf() * TAU


func _physics_process(delta: float) -> void:
	if _occupe or zone == null or zone.heros == null or zone.heros.bloque:
		return
	var v: Vector3 = zone.heros.global_position - global_position
	v.y = 0.0
	var dist := v.length()
	_t += delta
	if _t >= TOUR:
		_t = 0.0
		_tourner()
	var avant := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	var vu := dist < VUE and dist > 0.01 and rad_to_deg(avant.angle_to(v / dist)) < ANGLE
	if vu:
		_fuir()
	elif dist < CONTACT:
		_occupe = true
		set_physics_process(false)
		zone.cerf_blanc_approche(self)


func _tourner() -> void:
	var cible := rotation.y + deg_to_rad(_hasard.randf_range(70.0, 150.0)) * (1.0 if _hasard.randf() < 0.5 else -1.0)
	create_tween().tween_property(self, "rotation:y", cible, 0.6).set_trans(Tween.TRANS_SINE)


func _fuir() -> void:
	_occupe = true
	_i = (_i + 1) % points.size()
	var cible: Vector3 = points[_i]
	var dir := (cible - position)
	rotation.y = atan2(dir.x, dir.z)
	if _modele:
		Modeles.jouer(_modele, "Run")
	var t := create_tween()
	t.tween_method(_courir.bind(position, cible), 0.0, 1.0, maxf(1.2, dir.length() / 9.0)).set_trans(Tween.TRANS_SINE)
	await t.finished
	if _modele:
		Modeles.jouer(_modele, "Idle")
	rotation.y = _hasard.randf() * TAU
	_t = 0.0
	_occupe = false


## Disparaît dans les arbres (après la rencontre).
func s_en_aller() -> void:
	if _modele:
		Modeles.jouer(_modele, "Walk")
	var t := create_tween()
	t.tween_method(_courir.bind(position, position + Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * 6.0), 0.0, 1.0, 2.5)
	t.tween_callback(queue_free)


## Une course de « de » à « vers » : il suit le sol (relief), sans passer dans une colline.
func _courir(k: float, de: Vector3, vers: Vector3) -> void:
	var p := de.lerp(vers, k)
	p.y = zone.hauteur_locale(p) if zone and zone.has_method("hauteur_locale") else 0.0
	position = p
