extends Node3D
## Personnage non joueur : quand le héros est proche, « interagir » lance son dialogue.

const Pas := preload("res://scripts/monde/pas.gd")
const Gestes := preload("res://scripts/monde/gestes.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Partie := preload("res://scripts/systeme/partie.gd")

@export var nom := "Inconnu"
@export var lignes: PackedStringArray = []
@export var rayon := 2.0
@export var invite := "E : parler"
## Nom affiché au-dessus (0 : pas de nom, par exemple quand un PNJ porte déjà le même).
@export var hauteur_nom := 2.15
## Appelé à la fin du dialogue (ex. ouvrir le Pacte). Peut être vide.
var action: Callable

## Rayon de promenade autour de sa place (0 : reste sur place). Il s'arrête quand on lui parle.
var errance := 0.0
## Le modèle 3D animé (s'il y en a un) : il marche quand il se promène.
var visuel: Node3D = null
var _marche := false
## Routine de métier (donnees/routines.json › habitants) : étapes jouées en boucle.
var etapes: Array = []
var _etape := 0
var _en_route := true
var _reste := 0.0
## Ce que joue le modèle en ce moment (« Idle », « Walk » ou « gestes/… »).
var _joue := ""
## Ce que le geste en cours a lancé (pour le reprendre quand le héros s'éloigne).
var _attendu := ""
## Distance à laquelle un habitant remarque le héros et se tourne vers lui.
const REGARD_HEROS := 3.5
## Taille des noms à l'écran (Label3D à taille fixe).
const PIXEL_FIXE := 0.0011
## Faux pour un lieu (lit, panneau, coffre) : il ne se tourne pas vers le héros.
var se_tourne := true

## Le HUD d'exploration affiche l'invite en bas de l'écran : plus de texte au-dessus de la tête.
static var invites_hud := false

var _heros: Node3D = null
var _invite: Label3D
## La marque de quête au-dessus de la tête (SUIVI P-78) : « ! », « ? »… selon l'état, jamais une direction.
var _marque: Label3D
var marque_etat := ""
var _marque_attente := 0.0
var _marque_y := 2.6
var _origine := Vector3.ZERO
var _but := Vector3.ZERO
var _pause := 0.0
var _parle := false
var _temps := 0.0
var _bloque := 0.0
var _hasard := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("interactif")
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
	etapes = routine(nom)
	_ready_anim()

	if hauteur_nom > 0.0 and not se_tourne:
		# Un lieu ou un objet (coffre, enclume, feu de camp, panneau…) : le nom flottant commun des objets du
		# monde (SUIVI P-171) : affiché jusqu'à la portée des données, caché derrière un mur.
		var etat := Callable()
		if has_meta("etat_etiquette"):
			etat = get_meta("etat_etiquette")
		load("res://scripts/monde/etiquettes_monstres.gd").poser_objet(_zone_de(self), self, nom, hauteur_nom, etat)
	elif hauteur_nom > 0.0:
		var etiquette := Label3D.new()
		etiquette.text = nom
		etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		etiquette.position.y = hauteur_nom
		etiquette.font = load("res://scripts/systeme/charte.gd").police("titre_sc")
		etiquette.font_size = 34
		etiquette.outline_size = 10
		# Taille fixe à l'écran : de près, le nom ne couvre plus les habitants (vu au PC, PR #64).
		etiquette.fixed_size = true
		etiquette.pixel_size = PIXEL_FIXE
		etiquette.modulate = Color(0.96, 0.93, 0.84)
		etiquette.outline_modulate = Color(0.08, 0.09, 0.12, 0.9)
		# Seulement de près (moins de 7 m) : de loin, les noms faisaient un fouillis à l'écran.
		etiquette.visibility_range_end = 7.0
		etiquette.visibility_range_end_margin = 2.0
		etiquette.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		# Par-dessus le décor : une tente ou un mur ne coupe plus le nom en deux (SUIVI P-61).
		etiquette.no_depth_test = true
		etiquette.render_priority = 10
		etiquette.outline_render_priority = 9
		etiquette.add_to_group("etiquettes_pnj")  # les noms des ennemis ne le couvrent pas (P-171)
		add_child(etiquette)

	_invite = Label3D.new()
	# « E : parler » affiche la vraie touche d'interaction (disposition du clavier, remappage).
	_invite.text = invite.replace("E :", "%s :" % load("res://scripts/systeme/controles.gd").touche("interagir")) if invite.begins_with("E :") else invite
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.position.y = (hauteur_nom + 0.35) if hauteur_nom > 0.0 else 2.0
	_invite.font_size = 30
	_invite.outline_size = 12
	_invite.pixel_size = 0.006
	_invite.modulate = Color(0.95, 0.80, 0.50)
	_invite.visible = false
	add_child(_invite)

	if se_tourne:
		_marque = Label3D.new()
		_marque.name = "MarqueQuete"
		_marque.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_marque_y = (hauteur_nom + 0.42) if hauteur_nom > 0.0 else 2.6
		_marque.position.y = _marque_y
		_marque.font = load("res://scripts/systeme/charte.gd").police("titre")
		_marque.font_size = 64
		_marque.outline_size = 16
		_marque.fixed_size = true
		_marque.pixel_size = PIXEL_FIXE * 1.1
		_marque.outline_modulate = Color(0.08, 0.09, 0.12, 0.95)
		# Visible d'un peu plus loin que le nom : on voit qui a quelque chose, pas où aller.
		_marque.visibility_range_end = 24.0
		_marque.visibility_range_end_margin = 4.0
		_marque.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		# Caché par les murs et le décor (au contraire du nom) : la marque ne sert pas à repérer à travers tout.
		_marque.render_priority = 11
		_marque.outline_render_priority = 10
		_marque.visible = false
		add_child(_marque)
		actualiser_marque()


## La zone qui contient ce nœud (le premier parent qui tient une carte), ou son parent.
static func _zone_de(n: Node) -> Node:
	var p := n.get_parent()
	while p != null:
		if p.get("carte") != null:
			return p
		p = p.get_parent()
	return n.get_parent()


## Les étapes de la routine d'un habitant, ou [] s'il n'en a pas (ou si sa condition manque).
## Une entrée est une liste d'étapes, ou {"si_valeur": [drapeau, valeur], "etapes": [...]}.
static func routine(qui: String) -> Array:
	var e = Donnees.table("routines", "habitants").get(qui, [])
	if e is Dictionary:
		var si = e.get("si_valeur", [])
		if si is Array and si.size() == 2 and str(Partie.drapeaux.get(str(si[0]), "")) != str(si[1]):
			return []
		e = e.get("etapes", [])
	return e if e is Array else []


func _ready_anim() -> void:
	_anim("Idle")
	var lecteur: AnimationPlayer = visuel.get_meta("animations") if visuel and visuel.has_meta("animations") else null
	if lecteur:
		lecteur.seek(_hasard.randf() * 2.0)


## Joue « Idle » ou « Walk » sur le modèle (catalogue ou apparence humaine).
func _anim(role: String) -> void:
	if visuel == null or not visuel.has_meta("animations"):
		return
	_joue = role
	if visuel.has_meta("noms_animations"):
		load("res://scripts/monde/modeles.gd").jouer(visuel, role)
		return
	var a: AnimationPlayer = visuel.get_meta("animations")
	if a.has_animation(role):
		a.play(role, 0.2)


func _marcher(oui: bool) -> void:
	if oui != _marche or (not oui and _joue != "Idle" and _joue != ""):
		_marche = oui
		_anim("Walk" if oui else "Idle")


## Joue le geste de métier (ou reste au repos si le modèle ne sait pas le faire).
func _geste(geste: String) -> void:
	_marche = false
	var anim := Gestes.animation(geste)
	if anim == "Idle" or not Gestes.jouer(visuel, anim):
		_anim("Idle")
	else:
		_joue = "gestes/" + anim
	_attendu = _joue


func _tourner_vers(cible: Vector3, delta: float) -> void:
	var d := cible - global_position
	d.y = 0.0
	if d.length() > 0.05:
		var angle: float = atan2(d.x, d.z) - (get_parent().global_rotation.y if get_parent() is Node3D else 0.0)
		rotation.y = lerp_angle(rotation.y, angle, minf(1.0, delta * 4.0))


func _heros_proche() -> Node3D:
	if _heros != null and is_instance_valid(_heros):
		return _heros
	var h := get_tree().get_first_node_in_group("heros") as Node3D if is_inside_tree() else null
	if h and global_position.distance_to(h.global_position) < REGARD_HEROS:
		return h
	return null


func _point(v) -> Vector3:
	return Vector3(float(v[0]), position.y, float(v[1])) if v is Array and v.size() >= 2 else position


## Une étape de la routine : marcher jusqu'au point, puis faire le geste un moment.
func _routine(delta: float) -> void:
	var e: Dictionary = etapes[_etape % etapes.size()]
	if _en_route:
		var d := _point(e.get("vers")) - position
		d.y = 0.0
		var voulu := d.normalized() * minf(0.9 * delta, d.length())
		var fait := Vector3.ZERO if d.length() < 0.1 else Pas.avancer(self, voulu)
		_bloque = _bloque + delta if fait.length() < voulu.length() * 0.3 else 0.0
		if d.length() >= 0.1 and _bloque < 1.0:
			_marcher(true)
			rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), minf(1.0, delta * 5.0))
			return
		# Arrivé (ou bloqué une seconde : il fait son geste là où il est).
		_bloque = 0.0
		_en_route = false
		var duree = e.get("duree", [3, 5])
		_reste = _hasard.randf_range(float(duree[0]), float(duree[1])) if duree is Array and duree.size() == 2 else 4.0
		_geste(str(e.get("geste", "attendre")))
		return
	if e.has("regard") and get_parent() is Node3D:
		_tourner_vers((get_parent() as Node3D).to_global(_point(e.get("regard"))), delta)
	if _joue != _attendu:
		_geste(str(e.get("geste", "attendre")))
	_reste -= delta
	if _reste <= 0.0:
		_etape = (_etape + 1) % etapes.size()
		_en_route = true


## Plusieurs personnages ou lieux à portée : seul le plus proche du héros répond à la
## touche et montre son invite (sinon deux invites « E » se superposent).
func est_actif() -> bool:
	if _heros == null or not is_instance_valid(_heros):
		return false
	var moi := _distance_heros()
	for n in get_tree().get_nodes_in_group("interactif"):
		if n == self or n._heros == null or not is_instance_valid(n._heros):
			continue
		var d: float = n._distance_heros()
		if d < moi or (is_equal_approx(d, moi) and n.get_instance_id() < get_instance_id()):
			return false
	return true


func _distance_heros() -> float:
	var d := global_position - _heros.global_position
	d.y = 0.0
	return d.length()


## Relit l'état des quêtes de ce PNJ et met sa marque à jour.
func actualiser_marque() -> void:
	if _marque == null:
		return
	var Quetes = load("res://scripts/systeme/quetes.gd")
	marque_etat = Quetes.marque(nom)
	var st: Dictionary = Quetes.style_marque(marque_etat)
	_marque.text = str(st.get("signe", ""))
	_marque.modulate = Color.html(str(st.get("couleur", "#f2c14e")))


func _process(delta: float) -> void:
	_temps += delta
	if _marque:
		_marque_attente -= delta
		if _marque_attente <= 0.0:
			_marque_attente = 0.5
			actualiser_marque()
		_marque.visible = marque_etat != "" and _marque.text != "" and not _parle
		_marque.position.y = _marque_y + sin(_temps * 2.2) * 0.04
	if _invite:
		_invite.visible = not invites_hud and _heros != null and not _parle and not _heros.bloque and est_actif()
	# Respiration : le corps se gonfle à peine.
	for c in get_children():
		if c is MeshInstance3D:
			c.scale = Vector3(1.0, 1.0 + sin(_temps * 1.8 + _origine.x) * 0.018, 1.0)
			break
	# Le héros approche : l'habitant pose ce qu'il fait et se tourne vers lui.
	var proche := _heros_proche() if se_tourne else null
	if proche != null and not _parle:
		_marcher(false)
		_tourner_vers(proche.global_position, delta)
		if not etapes.is_empty() and not _en_route:
			_reste = maxf(_reste, 1.0)
		return
	if not etapes.is_empty() and not _parle:
		_routine(delta)
		return
	if errance <= 0.0 or _parle or _heros != null:
		_marcher(false)
		return
	if _pause > 0.0:
		_pause -= delta
		_marcher(false)
		return
	var d := _but - position
	d.y = 0.0
	if d.length() < 0.1:
		_marcher(false)
		_pause = _hasard.randf_range(2.5, 6.0)
		var a := _hasard.randf() * TAU
		_but = _origine + Vector3(cos(a), 0.0, sin(a)) * _hasard.randf_range(0.5, errance)
		return
	_marcher(true)
	var voulu := d.normalized() * minf(0.9 * delta, d.length())
	var fait := Pas.avancer(self, voulu)
	# Un mur, une maison ou un rocher barre le chemin : après une demi-seconde, il s'arrête
	# et choisit un autre but.
	_bloque = _bloque + delta if fait.length() < voulu.length() * 0.3 else 0.0
	if _bloque > 0.5:
		_bloque = 0.0
		_but = position
		return
	rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), minf(1.0, delta * 5.0))


func _on_entree(corps: Node3D) -> void:
	if corps.is_in_group("heros"):
		_heros = corps
		_invite.visible = not invites_hud


func _on_sortie(corps: Node3D) -> void:
	if corps == _heros:
		_heros = null
		_invite.visible = false


## Deux invites se chevauchent (un feu de camp près d'une scène) : seul le plus proche du héros répond,
## celui que montre le HUD (SUIVI P-82).
func le_plus_proche() -> bool:
	var d := global_position.distance_squared_to(_heros.global_position)
	for n in get_tree().get_nodes_in_group("interactif"):
		if n != self and n.get("_heros") != null and not n.get("_parle") and n.est_actif() \
				and (n as Node3D).global_position.distance_squared_to(_heros.global_position) < d:
			return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if _heros == null or not event.is_action_pressed("interagir") or not est_actif() or not le_plus_proche():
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
	# Fil principal (SUIVI P-72) : tant que l'étape en cours le nomme, le PNJ en dit un mot d'abord.
	var indice: Array = load("res://scripts/systeme/principale.gd").indice(nom)
	if not indice.is_empty():
		boite.ouvrir(nom, PackedStringArray(indice))
		await boite.termine
	if not lignes.is_empty():
		boite.ouvrir(nom, lignes)
		await boite.termine
	_parle = false
	if action.is_valid():
		var h := _heros
		# L'action peut retirer ce lieu (objet ramassé) : c'est la zone qui l'attend et
		# qui rend la main au héros, sinon il resterait bloqué.
		var zone := get_parent()
		while zone and not zone.has_method("executer_action"):
			zone = zone.get_parent()
		if zone:
			zone.executer_action(action, h, self)
			return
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


## Appelé par la zone quand l'action de ce lieu est finie.
func fin_action() -> void:
	if _heros:
		_invite.visible = true
