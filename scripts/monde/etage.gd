extends "res://scripts/monde/zone_base.gd"
## Un étage de la tour d'un seul tenant : une seule carte, sans écran de chargement.
##
## Les zones (hameau, bois, route, poste…) sont des « tronçons » posés côte à côte
## (donnees/etages.json). Pendant que le héros marche, les tronçons proches sont chargés
## en arrière-plan (ResourceLoader.load_threaded_request) et les lointains sont retirés.
## L'étage porte ce qui dure : héros, caméra, ambiance, dialogues, sauvegarde automatique.
## La sauvegarde garde la scène de l'étage et la position dans son monde.

const CharteUI := preload("res://scripts/systeme/charte.gd")

## Un tronçon est chargé quand le héros est à moins de CHARGE mètres de son bord,
## et retiré au-delà de DECHARGE (l'écart évite de charger et retirer en boucle).
const CHARGE := 32.0
const DECHARGE := 52.0

signal troncon_change(id: String, nom: String)

@export var id_etage := "etage_1"

var _troncons: Array = []
## id -> nœud du tronçon chargé
var _charges := {}
## id -> chemin de la scène en cours de chargement
var _en_cours := {}
var troncon_actuel := ""
var _bandeau: Label
var _bandeau_anim: Tween


func _ready() -> void:
	_demarre = true
	Outils.installer(get_tree())
	Partie.charger()
	_creer_controles()
	_creer_ambiance()
	add_child(BoiteDialogue.new())
	_troncons = Etages.troncons(id_etage)
	if _troncons.is_empty():
		push_error("Étage sans tronçon : " + id_etage)
		return
	heros = _creer_heros()
	heros.global_position = _position_depart()
	_creer_camera(heros)
	_creer_minimap()
	_creer_bandeau()
	_actualiser()
	var minuterie := Timer.new()
	minuterie.wait_time = 0.25
	minuterie.autostart = true
	minuterie.timeout.connect(_actualiser)
	add_child(minuterie)
	_creer_sauvegarde_auto()


func chemin_scene() -> String:
	return scene_file_path


func _position_depart() -> Vector3:
	var a := Partie.arrivee
	Partie.arrivee = ""
	if a != "":
		# « troncon/point » (ex. hameau/depart), ou un point du premier tronçon.
		var parties := a.split("/")
		var id_t: String = parties[0] if parties.size() > 1 else str(_troncons[0].id)
		var point: String = parties[parties.size() - 1]
		var n := _charger_maintenant(id_t)
		if n and n.points_arrivee.has(point):
			return n.position + n.points_arrivee[point]
	if Partie.zone == scene_file_path and Partie.a_une_position:
		var t := Etages.troncon_a(id_etage, Partie.position)
		if not t.is_empty():
			_charger_maintenant(t.id)
			return Partie.position + Vector3(0.0, 0.3, 0.0)
	var premier := _charger_maintenant(str(_troncons[0].id))
	return premier.position + premier.points_arrivee.get("depart", Vector3(0.0, 1.0, 0.0))


# --- Chargement au fur et à mesure ---

func _actualiser() -> void:
	if heros == null:
		return
	var p := heros.global_position
	for t in _troncons:
		var d := Etages.distance(t, p)
		if d <= CHARGE and not _charges.has(t.id) and not _en_cours.has(t.id):
			if ResourceLoader.load_threaded_request(t.scene) == OK:
				_en_cours[t.id] = t.scene
			else:
				push_error("Tronçon introuvable : " + t.scene)
		elif d > DECHARGE and _charges.has(t.id):
			_retirer(t.id)
	for id in _en_cours.keys():
		var chemin: String = _en_cours[id]
		match ResourceLoader.load_threaded_get_status(chemin):
			ResourceLoader.THREAD_LOAD_LOADED:
				_en_cours.erase(id)
				if Etages.distance(_troncon(id), heros.global_position) <= DECHARGE:
					_instancier(id, ResourceLoader.load_threaded_get(chemin))
			ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				_en_cours.erase(id)
				push_error("Chargement du tronçon impossible : " + chemin)
	# Sécurité : le sol sous le héros doit toujours exister.
	var ici := Etages.troncon_a(id_etage, p)
	if not ici.is_empty():
		if not _charges.has(ici.id):
			_charger_maintenant(ici.id)
		if ici.id != troncon_actuel:
			var premier := troncon_actuel == ""
			troncon_actuel = ici.id
			troncon_change.emit(ici.id, ici.nom)
			if not premier:
				_annoncer(ici.nom)


func _troncon(id: String) -> Dictionary:
	for t in _troncons:
		if t.id == id:
			return t
	return {}


## Charge un tronçon tout de suite (au départ, ou si le héros arrive plus vite que le chargement).
func _charger_maintenant(id: String) -> Node3D:
	if _charges.has(id):
		return _charges[id]
	var t := _troncon(id)
	if t.is_empty():
		return null
	var scene: PackedScene
	if _en_cours.has(id):
		scene = ResourceLoader.load_threaded_get(_en_cours[id])
		_en_cours.erase(id)
	else:
		scene = load(t.scene)
	return _instancier(id, scene)


func _instancier(id: String, scene: PackedScene) -> Node3D:
	if scene == null or _charges.has(id):
		return _charges.get(id)
	var t := _troncon(id)
	var n := scene.instantiate() as Node3D
	if n == null:
		return null
	if not "etage_parent" in n:
		push_error("Le tronçon %s n'est pas une zone (zone_base.gd)." % id)
		n.free()
		return null
	n.name = "Troncon_" + id
	n.etage_parent = self
	n.id_troncon = id
	n.heros = heros
	n.position = t.origine
	add_child(n)
	_charges[id] = n
	Journal.info("Tronçon chargé : %s." % id)
	return n


func _retirer(id: String) -> void:
	var n: Node = _charges[id]
	_charges.erase(id)
	remove_child(n)
	n.queue_free()
	Journal.info("Tronçon retiré : %s." % id)


## Reconstruit un tronçon (son décor a changé : cage ouverte, ennemi parti…).
func recharger_troncon(id: String) -> void:
	if _charges.has(id):
		_retirer(id)
	_charger_maintenant(id)
	if heros:
		heros.bloque = false


func troncons_charges() -> Array:
	return _charges.keys()


# --- Pour la minimap ---

func zones_carte() -> Array:
	return _charges.values()


## Tous les tronçons de l'étage : ceux qui sont chargés avec leur sol, les autres en silhouette.
func terrains_carte() -> Array:
	var liste: Array = []
	for t in _troncons:
		var demi: float = t.taille / 2.0
		var n: Node = _charges.get(t.id)
		liste.append({"rect": Rect2(t.origine.x - demi, t.origine.z - demi, t.taille, t.taille), "nom": t.nom,
			"couleur": n.couleur_sol if n else null, "charge": n != null})
	return liste


func nom_lieu() -> String:
	var t := _troncon(troncon_actuel)
	return t.nom if not t.is_empty() else str(Etages.etage(id_etage).get("nom", ""))


# --- Nom du lieu, quand on passe d'un tronçon à l'autre ---

func _creer_bandeau() -> void:
	var calque := CanvasLayer.new()
	calque.layer = 5
	add_child(calque)
	_bandeau = Label.new()
	_bandeau.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_bandeau.offset_top = 70.0
	_bandeau.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bandeau.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bandeau.add_theme_font_override("font", CharteUI.police("titre"))
	_bandeau.add_theme_font_size_override("font_size", 38)
	_bandeau.add_theme_color_override("font_color", CharteUI.couleur("or_pale"))
	_bandeau.add_theme_color_override("font_outline_color", CharteUI.couleur("nuit"))
	_bandeau.add_theme_constant_override("outline_size", 10)
	_bandeau.modulate.a = 0.0
	_bandeau.mouse_filter = Control.MOUSE_FILTER_IGNORE
	calque.add_child(_bandeau)


func _annoncer(nom: String) -> void:
	_bandeau.text = nom
	if _bandeau_anim:
		_bandeau_anim.kill()
	_bandeau_anim = create_tween()
	_bandeau_anim.tween_property(_bandeau, "modulate:a", 1.0, 0.6)
	_bandeau_anim.tween_interval(2.2)
	_bandeau_anim.tween_property(_bandeau, "modulate:a", 0.0, 1.0)
