extends CanvasLayer
## Intro du jeu : quelques tableaux de texte sur la tour, dessinés sans aucune image
## (formes, particules de cendre, couleurs de la charte), sur la musique du titre.
## Passable à tout moment : Échap, Entrée, Espace, clic ou bouton de manette.
## Usage : var i = Intro.new(); add_child(i); await i.fini

signal fini

const Charte := preload("res://scripts/systeme/charte.gd")
const Elements := preload("res://scripts/combat/elements.gd")

const DUREE_TABLEAU := 5.2
const FONDU := 1.1

## Chaque tableau : texte, et ce que la scène montre en même temps.
const TABLEAUX := [
	{"texte": "Avant, le monde avait un ciel.", "scene": "ciel"},
	{"texte": "Les bâtisseurs élevèrent des tours de cristal.\nPuis la cendre couvrit la terre, et les portes se fermèrent.", "scene": "cendre"},
	{"texte": "Ils laissèrent une promesse au peuple de la tour :\nun jour viendrait l'Aube, le matin où la tour s'ouvrirait.", "scene": "promesse"},
	{"texte": "Le peuple en prit son nom : les Aubrins.\nEt leur tour devint le Reliquaire d'Aube.", "scene": "tour"},
	{"texte": "Les siècles passèrent. Chaque étage oublia les autres.\nPersonne ne monta plus.", "scene": "tour"},
	{"texte": "Au plus bas, dans le Bois de Cendre,\nquatre enfants naquirent liés par le Pacte.", "scene": "quatre"},
	{"texte": "Et cette année, quelque chose descend du sommet.", "scene": "braises"},
]

## Couleurs des quatre héros (leur élément).
const ELEMENTS_HEROS := ["terre", "feu", "eau", "vent"]

var _toile: Control
var _texte: Label
var _titre: Label
var _passer: Label
var _scene := "ciel"
var _alpha_scene := 0.0
var _temps := 0.0
var _cendres: Array = []
var _braises: Array = []
var _fini := false
var _tween: Tween


func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.theme = Charte.theme()
	racine.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(racine)
	var fond := ColorRect.new()
	fond.color = Charte.couleur("nuit")
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.add_child(fond)
	_toile = Control.new()
	_toile.set_anchors_preset(Control.PRESET_FULL_RECT)
	_toile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toile.draw.connect(_dessiner)
	racine.add_child(_toile)

	_texte = Label.new()
	_texte.set_anchors_preset(Control.PRESET_FULL_RECT)
	_texte.offset_top = 470
	_texte.offset_bottom = -90
	_texte.offset_left = 120
	_texte.offset_right = -120
	_texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_texte.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_texte.add_theme_font_override("font", Charte.police("histoire"))
	_texte.add_theme_font_size_override("font_size", 28)
	_texte.add_theme_color_override("font_color", Charte.couleur("ivoire"))
	_texte.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	_texte.add_theme_constant_override("shadow_offset_y", 2)
	_texte.modulate.a = 0.0
	racine.add_child(_texte)

	_titre = Label.new()
	_titre.text = "Le Pacte de Cendre"
	_titre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_titre.offset_top = 500
	_titre.offset_bottom = -80
	_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_titre.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_titre.add_theme_font_override("font", Charte.police("titre"))
	_titre.add_theme_font_size_override("font_size", 76)
	_titre.add_theme_color_override("font_color", Charte.couleur("or_pale"))
	_titre.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_titre.add_theme_constant_override("shadow_offset_y", 3)
	_titre.modulate.a = 0.0
	racine.add_child(_titre)

	_passer = Label.new()
	_passer.text = "Échap / Entrée : passer"
	_passer.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_passer.position = Vector2(-260, -44)
	_passer.add_theme_font_size_override("font_size", 14)
	_passer.add_theme_color_override("font_color", Color(Charte.couleur("brume"), 0.7))
	racine.add_child(_passer)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 90:
		_cendres.append({"p": Vector2(rng.randf_range(0, 1280), rng.randf_range(0, 720)),
			"v": rng.randf_range(10, 34), "d": rng.randf_range(-12, 12), "t": rng.randf_range(1.0, 2.6),
			"a": rng.randf_range(0.15, 0.55)})
	for i in 26:
		_braises.append({"x": 640 + rng.randf_range(-46, 46), "y": rng.randf_range(-400, 0),
			"v": rng.randf_range(26, 60), "o": rng.randf_range(0, TAU)})
	_derouler()


func _derouler() -> void:
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	for t in TABLEAUX:
		var tab: Dictionary = t
		_tween.tween_callback(func():
			_texte.text = tab.texte
			if tab.scene != _scene:
				_scene = tab.scene
				_alpha_scene = 0.0)
		_tween.tween_property(_texte, "modulate:a", 1.0, FONDU)
		_tween.tween_interval(DUREE_TABLEAU - 2.0 * FONDU)
		_tween.tween_property(_texte, "modulate:a", 0.0, FONDU)
	_tween.tween_callback(func():
		_scene = "titre"
		_alpha_scene = 0.0)
	_tween.tween_property(_titre, "modulate:a", 1.0, 1.6)
	_tween.tween_interval(2.6)
	_tween.tween_callback(_terminer)


func _process(delta: float) -> void:
	_temps += delta
	_alpha_scene = minf(1.0, _alpha_scene + delta / 1.4)
	for c in _cendres:
		c.p.y += c.v * delta
		c.p.x += (c.d + sin(_temps * 0.7 + c.p.y * 0.01) * 8.0) * delta
		if c.p.y > 730:
			c.p.y = -10
			c.p.x = fposmod(c.p.x + 337.0, 1280.0)
	for b in _braises:
		b.y += b.v * delta
		if b.y > 470:
			b.y = -20
	_toile.queue_redraw()


func _input(event: InputEvent) -> void:
	if _fini:
		return
	# Le menu en dessous ne reçoit rien tant que l'intro tourne.
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
	var passer := false
	if event is InputEventKey and event.pressed and not event.echo:
		passer = event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
	elif event is InputEventMouseButton and event.pressed:
		passer = true
	elif event is InputEventJoypadButton and event.pressed:
		passer = true
	if passer:
		get_viewport().set_input_as_handled()
		_terminer()


func _terminer() -> void:
	if _fini:
		return
	_fini = true
	if _tween:
		_tween.kill()
	var t := create_tween()
	t.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	for n in get_children():
		t.parallel().tween_property(n, "modulate:a", 0.0, 0.7)
	t.tween_callback(func():
		fini.emit()
		queue_free())


# --- Dessin (aucune image : tout est tracé) ---

func _dessiner() -> void:
	var a := _alpha_scene
	var cristal := Charte.couleur("cristal")
	var or_c := Charte.couleur("or")
	match _scene:
		"ciel":
			_ciel(1.0)
			_horizon(Color(0.12, 0.2, 0.16))
		"cendre":
			_ciel(1.0 - a)
			_horizon(Color(0.1, 0.11, 0.12))
			_tours_lointaines(Color(cristal, 0.25 * (1.0 - a) + 0.08))
		"promesse":
			_horizon(Color(0.08, 0.09, 0.1))
			_tour(Color(0.11, 0.14, 0.18), Color(or_c, 0.5 + 0.2 * sin(_temps * 1.5)) * Color(1, 1, 1, a))
		"tour":
			_horizon(Color(0.08, 0.09, 0.1))
			_tour(Color(0.11, 0.14, 0.18), Color(cristal, 0.45 * a))
			_etages(Color(or_c, 0.35 * a))
		"quatre":
			_horizon(Color(0.08, 0.09, 0.1))
			_tour(Color(0.11, 0.14, 0.18), Color(cristal, 0.3))
			for i in ELEMENTS_HEROS.size():
				var c := Elements.couleur(ELEMENTS_HEROS[i])
				var pos := Vector2(616 + i * 16, 418 + sin(_temps * 2.0 + i) * 2.0)
				_toile.draw_circle(pos, 9.0, Color(c, 0.18 * a))
				_toile.draw_circle(pos, 3.5, Color(c, 0.95 * a))
		"braises":
			_horizon(Color(0.08, 0.09, 0.1))
			_tour(Color(0.11, 0.14, 0.18), Color(Charte.couleur("empire"), 0.5 * a))
			var emp := Charte.couleur("empire")
			for b in _braises:
				if b.y < 60:
					continue
				var p := Vector2(b.x + sin(_temps * 2.0 + b.o) * 4.0, b.y)
				_toile.draw_circle(p, 5.0, Color(emp, 0.16 * a))
				_toile.draw_circle(p, 2.0, Color(emp.lightened(0.3), 0.9 * a))
		"titre":
			_horizon(Color(0.08, 0.09, 0.1))
			_tour(Color(0.11, 0.14, 0.18), Color(cristal, 0.35))
	var gris := Charte.couleur("brume")
	for c in _cendres:
		_toile.draw_circle(c.p, c.t, Color(gris, c.a))


func _ciel(f: float) -> void:
	if f <= 0.0:
		return
	var cristal := Charte.couleur("cristal")
	# Un vrai ciel : bandes d'un bleu d'aube qui pâlissent vers l'horizon.
	for k in 12:
		var y := k * 40.0
		var c := Color(0.16, 0.26, 0.36).lerp(Color(0.42, 0.46, 0.5), k / 11.0)
		_toile.draw_rect(Rect2(0, y, 1280, 40), Color(c, 0.55 * f))
	_toile.draw_circle(Vector2(900, 170), 120.0, Color(cristal, 0.05 * f))
	_toile.draw_circle(Vector2(900, 170), 60.0, Color(Charte.couleur("or_pale"), 0.12 * f))


func _horizon(c: Color) -> void:
	var pts := PackedVector2Array([Vector2(0, 470), Vector2(180, 455), Vector2(360, 468), Vector2(520, 450),
		Vector2(760, 462), Vector2(980, 448), Vector2(1140, 466), Vector2(1280, 456), Vector2(1280, 720), Vector2(0, 720)])
	_toile.draw_colored_polygon(pts, c)


func _tours_lointaines(c: Color) -> void:
	for x in [220.0, 470.0, 1010.0]:
		_toile.draw_colored_polygon(PackedVector2Array([Vector2(x - 12, 462), Vector2(x - 6, 330),
			Vector2(x, 312), Vector2(x + 6, 330), Vector2(x + 12, 462)]), c)


func _tour(c: Color, sommet: Color) -> void:
	var corps := PackedVector2Array([Vector2(590, 470), Vector2(604, 160), Vector2(622, 110),
		Vector2(640, 90), Vector2(658, 110), Vector2(676, 160), Vector2(690, 470)])
	_toile.draw_colored_polygon(corps, c)
	_toile.draw_polyline(corps, Color(sommet, sommet.a * 0.5), 1.2, true)
	_toile.draw_circle(Vector2(640, 92), 30.0, Color(sommet, sommet.a * 0.25))
	_toile.draw_circle(Vector2(640, 92), 7.0, sommet)


func _etages(c: Color) -> void:
	for i in 7:
		var y := 440.0 - i * 46.0
		var demi := lerpf(46.0, 34.0, i / 6.0)
		_toile.draw_line(Vector2(640 - demi, y), Vector2(640 + demi, y), c, 1.0)
