extends Node3D
## Personnage non joueur : quand le héros est proche, « interagir » lance son dialogue.

@export var nom := "Inconnu"
@export var lignes: PackedStringArray = []
@export var rayon := 2.0
@export var invite := "E : parler"
## Appelé à la fin du dialogue (ex. ouvrir le Pacte). Peut être vide.
var action: Callable

var _heros: Node3D = null
var _invite: Label3D


func _ready() -> void:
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

	var etiquette := Label3D.new()
	etiquette.text = nom
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiquette.position.y = 2.2
	etiquette.font_size = 48
	etiquette.outline_size = 12
	etiquette.pixel_size = 0.006
	add_child(etiquette)

	_invite = Label3D.new()
	# « E : parler » affiche la vraie touche d'interaction (disposition du clavier, remappage).
	_invite.text = invite.replace("E :", "%s :" % load("res://scripts/systeme/controles.gd").touche("interagir")) if invite.begins_with("E :") else invite
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.position.y = 2.55
	_invite.font_size = 40
	_invite.outline_size = 12
	_invite.pixel_size = 0.006
	_invite.modulate = Color(0.95, 0.80, 0.50)
	_invite.visible = false
	add_child(_invite)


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
	var cible := _heros.global_position
	cible.y = global_position.y
	if global_position.distance_to(cible) > 0.1:
		look_at(cible, Vector3.UP, true)  # le PNJ se tourne vers le héros
	if not lignes.is_empty():
		boite.ouvrir(nom, lignes)
		await boite.termine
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
