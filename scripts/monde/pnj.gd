extends Node3D
## Personnage non joueur : quand le héros est proche, « interagir » lance son dialogue.

@export var nom := "Inconnu"
@export var lignes: PackedStringArray = []
@export var rayon := 2.0
@export var invite := "E : parler"
## Appelé à la fin du dialogue (ex. ouvrir le Pacte). Peut être vide.
var action: Callable

## Rayon de promenade autour de sa place (0 : reste sur place). Il s'arrête quand on lui parle.
var errance := 0.0

var _heros: Node3D = null
var _invite: Label3D
var _origine := Vector3.ZERO
var _but := Vector3.ZERO
var _pause := 0.0
var _parle := false
var _temps := 0.0
var _hasard := RandomNumberGenerator.new()


func _ready() -> void:
	_origine = position
	_but = position
	_hasard.seed = hash(nom)
	_pause = _hasard.randf_range(0.5, 4.0)
	var zone := Area3D.new()
	var forme := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = rayon
	forme.shape = sphere
	forme.position.y = 1.0
	zone.add_child(forme)
	add_child(zone)
	zone.body_entered.connect(_on_entree)
	zone.body_exited.connect(_on_sortie)

	_invite = Label3D.new()
	# « E : parler » affiche la vraie touche d'interaction (disposition du clavier, remappage).
	_invite.text = invite.replace("E :", "%s :" % load("res://scripts/systeme/controles.gd").touche("interagir")) if invite.begins_with("E :") else invite
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.position.y = 2.0
	_invite.font_size = 30
	_invite.outline_size = 12
	_invite.pixel_size = 0.006
	_invite.modulate = Color(0.95, 0.80, 0.50)
	_invite.visible = false
	add_child(_invite)


func _process(delta: float) -> void:
	_temps += delta
	# Respiration : le corps se gonfle à peine.
	for c in get_children():
		if c is MeshInstance3D:
			c.scale = Vector3(1.0, 1.0 + sin(_temps * 1.8 + _origine.x) * 0.018, 1.0)
			break
	if errance <= 0.0 or _parle or _heros != null:
		return
	if _pause > 0.0:
		_pause -= delta
		return
	var d := _but - position
	d.y = 0.0
	if d.length() < 0.1:
		_pause = _hasard.randf_range(2.5, 6.0)
		var a := _hasard.randf() * TAU
		_but = _origine + Vector3(cos(a), 0.0, sin(a)) * _hasard.randf_range(0.5, errance)
		return
	position += d.normalized() * minf(0.9 * delta, d.length())
	rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), minf(1.0, delta * 5.0))


func _on_entree(corps: Node3D) -> void:
	if corps.is_in_group("heros"):
		_heros = corps
		_invite.visible = true


func _on_sortie(corps: Node3D) -> void:
	if corps == _heros:
		_heros = null
		_invite.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if _heros == null or not event.is_action_pressed("interagir"):
		return
	var boite := get_tree().get_first_node_in_group("boite_dialogue")
	if boite == null or boite.est_ouverte():
		return
	get_viewport().set_input_as_handled()
	_invite.visible = false
	_heros.bloque = true
	_parle = true
	var cible := _heros.global_position
	cible.y = global_position.y
	if global_position.distance_to(cible) > 0.1:
		look_at(cible, Vector3.UP, true)  # le PNJ se tourne vers le héros
	if not lignes.is_empty():
		boite.ouvrir(nom, lignes)
		await boite.termine
	_parle = false
	if action.is_valid():
		var h := _heros
		await action.call()
		# L'action est finie (choix fait, dialogue lu) : le héros peut repartir.
		if is_instance_valid(h) and h.is_inside_tree():
			h.bloque = false
		if _heros:
			_invite.visible = true
		return
	if _heros:
		_heros.bloque = false
		_invite.visible = true
