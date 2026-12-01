extends Node3D
## Faune sauvage de la carte (cerf, écureuil, renard, oiseaux…). Chaque bête est une vraie
## rencontre : la toucher lance le combat contre elle, et on peut l'apprivoiser.
## Son tempérament se lit à son comportement, sans tutoriel :
##   - proie : détale quand le héros approche, mais s'essouffle (on peut la rattraper) ;
##   - prédateur : fonce sur le héros quand il entre dans son territoire ;
##   - neutre : continue sa route, indifférente.
## De près, son nom et son niveau s'affichent au-dessus d'elle.

const Modeles := preload("res://scripts/monde/modeles.gd")
const Pas := preload("res://scripts/monde/pas.gd")
const Detection := preload("res://scripts/monde/detection.gd")

var zone: Node = null
var id_rencontre := ""
var groupe := ""
var points: Array = []
var temperament := "proie"
var vitesse := 1.4
var vole := false
var modele: Node3D = null
## Espèce (animaux.json) : ses sens viennent de donnees/detection.json (SUIVI P-90).
var espece := ""

## Après avoir repéré le héros, la bête reste sur ses gardes un moment, même s'il sort de ses sens.
const MEMOIRE := 1.5
const CONTACT := 1.1
const VITESSE_FUITE := 4.2   # le héros court à 5 : une proie qui fuit se rattrape
const VITESSE_CHARGE := 3.6

var _cible := 1
var _pause := 0.0
var _fuite := 0.0
var _souffle := 0.0
var _heros: Node3D = null
var _h := RandomNumberGenerator.new()
var _role := ""
var _lance := false
var _t := 0.0


## Distance de contact (centre à centre, à plat) : au moins CONTACT, plus pour une grande bête dont le
## corps toucherait le héros avant que les centres soient à 1,1 m (SUIVI P-89 : ours, loups, taureaux
## collés au héros sans combat).
var contact := CONTACT
const RAYON_HEROS := 0.4
## Chiffres de détection de l'espèce ({vue, angle, ouie, odorat}) et temps d'alerte restant.
var sens: Dictionary = {}
var _alerte := 0.0
var _marque: Label3D = null


func _ready() -> void:
	_h.randomize()
	_pause = _h.randf_range(0.0, 3.0)
	# Plafond : une boîte de maillage mal réglée ne doit pas lancer un combat à 4 m.
	contact = clampf(demi_longueur(modele, self) + RAYON_HEROS, CONTACT, 2.6)
	sens = Detection.reglage(espece)


## La bête repère-t-elle le héros ? (vue de face seulement, ouïe, odorat ; voir detection.gd)
## « ecart » : du héros vers la bête, à plat.
func repere(ecart: Vector3, delta: float) -> bool:
	if _heros == null or ecart == Vector3.INF:
		return false
	var v := 0.0
	if _heros is CharacterBody3D:
		var vel: Vector3 = (_heros as CharacterBody3D).velocity
		v = Vector2(vel.x, vel.z).length()
	var regard := global_transform.basis.z
	var par := Detection.sens_repere(sens, regard, -ecart, v)
	if par != "":
		if _alerte <= 0.0:
			_montrer_alerte()
		_alerte = MEMOIRE
		return true
	_alerte = maxf(0.0, _alerte - delta)
	return _alerte > 0.0


## Un « ! » au-dessus de la bête quand elle repère le héros : on voit qu'on a été vu (ou entendu, ou senti).
func _montrer_alerte() -> void:
	if _marque == null:
		_marque = Label3D.new()
		_marque.text = "!"
		_marque.font_size = 72
		_marque.outline_size = 14
		_marque.pixel_size = 0.006
		_marque.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_marque.modulate = Color(1.0, 0.55, 0.35) if temperament == "predateur" else Color(0.95, 0.9, 0.78)
		_marque.position.y = (1.15 if vole else 0.0) + 1.6 + demi_longueur(modele, self) * 0.5
		add_child(_marque)
	_marque.visible = true
	var t := create_tween()
	t.tween_interval(1.0)
	t.tween_callback(func(): if is_instance_valid(_marque): _marque.visible = false)


## Plus grande demi-étendue à plat (x ou z) des maillages du modèle, dans le repère de « repere ».
static func demi_longueur(m: Node3D, repere: Node3D) -> float:
	if m == null or repere == null:
		return 0.0
	var demi := 0.0
	var inv := repere.global_transform.affine_inverse() if repere.is_inside_tree() else Transform3D.IDENTITY
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var gi := mi as MeshInstance3D
		if gi.mesh == null:
			continue
		var t: Transform3D = (inv * gi.global_transform) if repere.is_inside_tree() else _vers(gi, repere)
		var boite: AABB = t * gi.mesh.get_aabb()
		for v in [boite.position, boite.end]:
			demi = maxf(demi, maxf(absf(v.x), absf(v.z)))
	return demi


## Transformation de « n » dans le repère d'un ancêtre « repere », hors de l'arbre.
static func _vers(n: Node3D, repere: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var x: Node = n
	while x != null and x != repere:
		if x is Node3D:
			t = (x as Node3D).transform * t
		x = x.get_parent()
	return t


func _jouer(role: String, vit := 1.0) -> void:
	if modele == null or role == _role:
		return
	_role = role
	if not Modeles.jouer(modele, role, vit) and role == "Run":
		Modeles.jouer(modele, "Walk", 2.2)


## Temps passé contre un obstacle pendant la promenade (au-delà d'une seconde : point suivant).
var _bloque := 0.0


func _avancer(dir: Vector3, v: float, delta: float) -> bool:
	dir.y = 0.0
	if dir.length() < 0.01:
		return true
	dir = dir.normalized()
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * 8.0))
	var p := position + dir * v * delta
	if zone and "taille_terrain" in zone:
		var demi: float = zone.taille_terrain / 2.0 - 2.0
		p.x = clampf(p.x, -demi, demi)
		p.z = clampf(p.z, -demi, demi)
	# Pas à travers les murs, les maisons ni les rochers (SUIVI P-25).
	var voulu := p - position
	var fait := Pas.avancer(self, voulu, 0.3)
	return fait.length() >= voulu.length() * 0.3


func _process(delta: float) -> void:
	if _lance:
		return
	_t += delta
	if vole and modele:
		modele.position.y = 1.15 + sin(_t * 2.2) * 0.18
	if _heros == null or not is_instance_valid(_heros):
		_heros = get_tree().get_first_node_in_group("heros")
	var ecart := Vector3.INF
	if _heros != null:
		ecart = global_position - _heros.global_position
		ecart.y = 0.0
		if ecart.length() < contact and zone and zone.has_method("lancer_rencontre"):
			if zone.lancer_rencontre(id_rencontre, groupe):
				_lance = true
				_jouer("Idle")
				return
	_souffle = maxf(0.0, _souffle - delta)

	match temperament:
		"proie":
			if _fuite > 0.0:
				_fuite -= delta
				_avancer(ecart, VITESSE_FUITE, delta)
				_jouer("Run")
				if _fuite <= 0.0:
					_souffle = 2.5   # essoufflée : elle reprend son souffle sur place
				return
			if _souffle > 0.0:
				_jouer("Idle")
				return
			if repere(ecart, delta):
				_fuite = 3.0
				return
		"predateur":
			if repere(ecart, delta):
				_avancer(-ecart, VITESSE_CHARGE, delta)
				_jouer("Run")
				return

	# Promenade entre quelques points, avec des pauses pour brouter.
	if _pause > 0.0:
		_pause -= delta
		_jouer("Idle")
		return
	var vers: Vector3 = points[_cible]
	var d := vers - position
	d.y = 0.0
	if d.length() < 0.2:
		_cible = (_cible + 1) % points.size()
		_pause = _h.randf_range(2.0, 5.0)
		return
	var passe := _avancer(d, minf(vitesse, d.length() / maxf(delta, 0.001)), delta)
	_bloque = 0.0 if passe else _bloque + delta
	if _bloque > 1.0:
		_bloque = 0.0
		_cible = (_cible + 1) % points.size()
		_pause = _h.randf_range(1.0, 2.5)
	_jouer("Walk")
