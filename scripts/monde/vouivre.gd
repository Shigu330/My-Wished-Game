extends Node3D
## La Vouivre de la source des Galeries : légendaire unique (legendaires.json › vouivre).
## Elle se baigne : tantôt à la surface, la tête qui tourne (cône de vue), tantôt sous l'eau,
## aveugle. Son escarboucle attend sur la rive. Qui la prend pendant qu'elle plonge peut
## ensuite l'apprivoiser ; qui se fait voir doit la combattre sans pouvoir la lier.

const Modeles := preload("res://scripts/monde/modeles.gd")
const Sons := preload("res://scripts/systeme/sons.gd")
const VUE := 10.0        # m : jusqu'où elle voit
const ANGLE := 60.0      # demi-angle du cône de vue, en degrés
const SURFACE := 6.5     # s à la surface, à guetter
const PLONGEE := 5.0     # s sous l'eau, aveugle
const TOUR := 2.2        # s entre deux mouvements de tête

var zone: Node = null
var _modele: Node3D
var _lueur: OmniLight3D
var _t := 0.0
var _t_tete := 0.0
var _sous_l_eau := false
var _occupe := false
var _hasard := RandomNumberGenerator.new()


func _ready() -> void:
	_hasard.seed = 1943
	_modele = Modeles.instancier("vouivre", 1)
	if _modele:
		_modele.position.y = 0.4
		add_child(_modele)
	# La pierre du front manque : une lueur rouge, faible, là où elle devrait briller.
	_lueur = OmniLight3D.new()
	_lueur.light_color = Color(1.0, 0.35, 0.2)
	_lueur.light_energy = 0.6
	_lueur.omni_range = 5.0
	_lueur.position = Vector3(0.0, 1.8, 0.0)
	add_child(_lueur)
	rotation.y = _hasard.randf() * TAU


func plonge() -> bool:
	return _sous_l_eau


func _physics_process(delta: float) -> void:
	if _occupe or zone == null or zone.heros == null or zone.heros.bloque:
		return
	_t += delta
	if _sous_l_eau:
		if _t >= PLONGEE:
			_remonter()
		return
	if _t >= SURFACE:
		_plonger()
		return
	_t_tete += delta
	if _t_tete >= TOUR:
		_t_tete = 0.0
		var cible := rotation.y + deg_to_rad(_hasard.randf_range(60.0, 140.0)) * (1.0 if _hasard.randf() < 0.5 else -1.0)
		create_tween().tween_property(self, "rotation:y", cible, 0.7).set_trans(Tween.TRANS_SINE)
	if voit_heros():
		_occupe = true
		zone.vouivre_voit(self)


## Le héros est-il dans son cône de vue (à la surface seulement) ?
func voit_heros() -> bool:
	if _sous_l_eau or zone == null or zone.heros == null:
		return false
	var v: Vector3 = zone.heros.global_position - global_position
	v.y = 0.0
	var dist := v.length()
	var avant := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	return dist < VUE and dist > 0.01 and rad_to_deg(avant.angle_to(v / dist)) < ANGLE


func _plonger() -> void:
	_t = 0.0
	_sous_l_eau = true
	Sons.jouer("eau")
	var t := create_tween()
	t.tween_property(self, "position:y", position.y - 2.6, 0.6).set_trans(Tween.TRANS_SINE)
	t.tween_callback(func(): visible = false)


func _remonter() -> void:
	_t = 0.0
	_t_tete = 0.0
	_sous_l_eau = false
	visible = true
	rotation.y = _hasard.randf() * TAU
	create_tween().tween_property(self, "position:y", position.y + 2.6, 0.6).set_trans(Tween.TRANS_SINE)


## Elle surgit de l'eau, face au héros (avant le combat).
func surgir() -> void:
	_occupe = true
	set_physics_process(false)
	if _sous_l_eau:
		_sous_l_eau = false
		visible = true
		position.y += 2.6
	if zone != null and zone.heros != null:
		var v: Vector3 = zone.heros.global_position - global_position
		rotation.y = atan2(v.x, v.z)
	if _modele:
		Modeles.jouer(_modele, "Attack")
	_lueur.light_energy = 2.4
