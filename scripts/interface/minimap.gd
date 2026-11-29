extends PanelContainer
## Minimap d'exploration, dans le style de la Charte du Reliquaire : cadre de pierre,
## filet d'or, nord en haut. Elle dessine ce que les zones ont noté dans leur liste « carte »
## (chemins, bâtiments, arbres, habitants, lieux, ennemis, passages) et le héros.
##
## Petite en haut à droite (environ 40 m autour du héros). La touche « carte » (Tab par défaut)
## l'agrandit sur tout l'étage.
##
## Le fond est l'image de l'étage entier, prise de dessus avec tous ses tronçons chargés
## (res://assets/cartes/<scène>.jpg, faite par tests/generer_cartes.gd) : la carte est donc
## complète même loin du héros. Les repères (lieux, passages, habitants, ennemis) se dessinent
## par-dessus. Sans image (un tronçon ajouté par un mod), on retombe sur le dessin simple.

const Charte := preload("res://scripts/systeme/charte.gd")
const Controles := preload("res://scripts/systeme/controles.gd")

## Rayon montré autour du héros dans la petite carte, en mètres.
const RAYON := 40.0
const TAILLE_PETITE := 210.0

## La zone ou l'étage : fournit heros, zones_carte(), terrains_carte(), nom_lieu().
var source: Node

var grande := false
var _titre: Label
## Petite carte : un disque (cadre rond) ; grande carte : le cadre de pierre habituel.
var _cadre_petit: StyleBoxFlat
var _cadre_grand: StyleBoxFlat
var _aide: Label
var _vue: Control
var _focus := Vector2.ZERO
var _echelle := 1.0
var _centre := Vector2.ZERO
var _police: Font
var _police_titre: Font
## Image de l'étage et rectangle qu'elle couvre (mètres) ; chargées une fois par scène.
var _image: Texture2D
var _image_rect := Rect2()
var _image_scene := ""

## Repères fixes : déjà présents sur l'image de l'étage.
const FIXES := ["bande", "bati", "arbre", "roche"]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_police = Charte.police("texte")
	_police_titre = Charte.police("titre_sc")
	_cadre_grand = Charte.cadre(Charte.couleur("or"), Color(Charte.couleur("nuit"), 0.88), 1, 8)
	_cadre_petit = StyleBoxFlat.new()
	_cadre_petit.bg_color = Charte.couleur("nuit")
	_cadre_petit.set_corner_radius_all(int(TAILLE_PETITE))
	_cadre_petit.corner_detail = 24
	_cadre_petit.set_content_margin_all(0)
	_cadre_petit.anti_aliasing = true
	var boite := VBoxContainer.new()
	boite.add_theme_constant_override("separation", 4)
	boite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(boite)
	_titre = Label.new()
	_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_titre.add_theme_font_override("font", _police_titre)
	_titre.add_theme_font_size_override("font_size", 16)
	_titre.add_theme_color_override("font_color", Charte.couleur("or_pale"))
	_titre.clip_text = true
	boite.add_child(_titre)
	_vue = Control.new()
	_vue.clip_contents = true
	_vue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vue.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vue.draw.connect(_dessiner)
	boite.add_child(_vue)
	_aide = Label.new()
	_aide.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_aide.add_theme_font_override("font", _police)
	_aide.add_theme_font_size_override("font_size", 12)
	_aide.add_theme_color_override("font_color", Charte.couleur("brume"))
	boite.add_child(_aide)
	_disposer()
	get_viewport().size_changed.connect(_disposer)


func _disposer() -> void:
	var ecran := get_viewport_rect().size
	add_theme_stylebox_override("panel", _cadre_grand if grande else _cadre_petit)
	# Le disque coupe ce qui dépasse (la carte reste carrée dessous).
	clip_children = CanvasItem.CLIP_CHILDREN_DISABLED if grande else CanvasItem.CLIP_CHILDREN_AND_DRAW
	_titre.visible = grande
	_aide.visible = grande
	if grande:
		var cote := floorf(minf(ecran.x, ecran.y) * 0.78)
		_vue.custom_minimum_size = Vector2(cote, cote - 40.0)
		set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
		_aide.text = "%s : réduire la carte" % Controles.touche("carte")
	else:
		_vue.custom_minimum_size = Vector2(TAILLE_PETITE, TAILLE_PETITE) * 0.86
		set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
		_aide.text = "%s : carte de l'étage" % Controles.touche("carte")
	reset_size()
	if grande:
		position = (ecran - size) / 2.0
	else:
		position = Vector2(ecran.x - size.x - 16.0, 16.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("carte"):
		grande = not grande
		_disposer()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	var ok := source != null and is_instance_valid(source) and source.get("heros") != null
	# Interface épurée ou aucune (Options) : la petite carte disparaît, la grande reste sur Tab.
	var mode_hud := str(load("res://scripts/systeme/options.gd").valeur("hud", "complet"))
	visible = ok and (grande or mode_hud == "complet")
	if ok:
		var nom: String = source.nom_lieu()
		_titre.text = nom if nom != "" else " "
		_vue.queue_redraw()


func _px(x: float, z: float) -> Vector2:
	# Nord (-Z) en haut : z grandit vers le bas de l'écran, comme y.
	return _centre + (Vector2(x, z) - _focus) * _echelle


func _dessiner() -> void:
	var taille := _vue.size
	_centre = taille / 2.0
	_vue.draw_rect(Rect2(Vector2.ZERO, taille), Charte.couleur("nuit"))
	if source == null or not is_instance_valid(source) or source.get("heros") == null or not source.heros.is_inside_tree():
		return
	var h: Vector3 = source.heros.global_position
	var terrains: Array = source.terrains_carte()
	_charger_image()
	if grande and not terrains.is_empty():
		var tout: Rect2 = terrains[0].rect
		for t in terrains:
			tout = tout.merge(t.rect)
		_focus = tout.get_center()
		_echelle = minf(taille.x / tout.size.x, taille.y / tout.size.y) * 0.94
	else:
		_focus = Vector2(h.x, h.z)
		_echelle = taille.x / (RAYON * 2.0)

	# Terrains : sol des tronçons chargés, silhouette des autres.
	var brume := Charte.couleur("brume")
	if _image:
		var ri := Rect2(_px(_image_rect.position.x, _image_rect.position.y), _image_rect.size * _echelle)
		_vue.draw_texture_rect(_image, ri, false, Color(0.88, 0.88, 0.88))
	for t in terrains:
		var r: Rect2 = t.rect
		var ecran := Rect2(_px(r.position.x, r.position.y), r.size * _echelle)
		if _image and _image_rect.grow(0.5).encloses(r):
			_vue.draw_rect(ecran, Color(brume, 0.25), false, 1.0)
			continue
		if t.charge and t.couleur is Color:
			_vue.draw_rect(ecran, (t.couleur as Color).darkened(0.45))
		else:
			_vue.draw_rect(ecran, Color(Charte.couleur("pierre_claire"), 0.9))
		_vue.draw_rect(ecran, Color(brume, 0.35), false, 1.0)

	for zone in source.zones_carte():
		if not is_instance_valid(zone) or not zone.is_inside_tree():
			continue
		var o: Vector3 = zone.global_position
		for e in zone.carte:
			_dessiner_element(e, o)

	if grande:
		for t in terrains:
			var r: Rect2 = t.rect
			var p := _px(r.get_center().x, r.position.y) + Vector2(-80.0, 20.0)
			_vue.draw_string(_police_titre, p, t.nom, HORIZONTAL_ALIGNMENT_CENTER, 160.0, 14, Color(Charte.couleur("or_pale"), 0.9))

	# Le héros : un triangle de cristal tourné vers où il regarde.
	var dir := Vector2(0.0, -1.0)
	var modele: Node3D = source.heros.get("modele")
	if modele:
		var avant := modele.global_transform.basis.z
		if Vector2(avant.x, avant.z).length() > 0.01:
			dir = Vector2(avant.x, avant.z).normalized()
	var c := _px(h.x, h.z)
	var cote := dir.orthogonal()
	var t := 7.0 if not grande else 8.0
	var pts := PackedVector2Array([c + dir * t * 1.3, c - dir * t * 0.8 + cote * t * 0.8, c - dir * t * 0.4, c - dir * t * 0.8 - cote * t * 0.8])
	_vue.draw_colored_polygon(pts, Charte.couleur("cristal"))
	pts.append(pts[0])
	_vue.draw_polyline(pts, Charte.couleur("nuit"), 1.5, true)

	# Le nord.
	_vue.draw_string(_police_titre, Vector2(taille.x / 2.0 - 10.0, 16.0), "N", HORIZONTAL_ALIGNMENT_CENTER, 20.0, 14, Charte.couleur("or"))
	# Petite carte ronde : un anneau d'or et un fondu sombre vers le bord.
	if not grande:
		var r := minf(taille.x, taille.y) / 2.0
		_vue.draw_arc(_centre, r - 6.0, 0.0, TAU, 64, Color(Charte.couleur("nuit"), 0.45), 10.0, true)
		_vue.draw_arc(_centre, r - 1.5, 0.0, TAU, 64, Charte.couleur("or"), 2.0, true)


func _dessiner_element(e: Dictionary, o: Vector3) -> void:
	var nuit := Charte.couleur("nuit")
	var pos: Vector3
	if e.has("noeud"):
		if not is_instance_valid(e.noeud) or not e.noeud.is_inside_tree():
			return
		pos = e.noeud.global_position
	else:
		pos = o + e.pos
	if _image and e.type in FIXES and _image_rect.has_point(Vector2(pos.x, pos.z)):
		return
	var p := _px(pos.x, pos.z)
	# Hors de la vue : rien à dessiner (marge pour les grands éléments).
	if p.x < -60.0 or p.y < -60.0 or p.x > _vue.size.x + 60.0 or p.y > _vue.size.y + 60.0:
		return
	match e.type:
		"bande":
			var s: Vector2 = e.taille * _echelle
			_vue.draw_rect(Rect2(p - s / 2.0, s), (e.couleur as Color).darkened(0.2))
		"bati":
			var s: Vector2 = e.taille * _echelle
			if e.get("rond", false):
				_vue.draw_circle(p, maxf(s.x / 2.0, 1.2), e.couleur)
			else:
				_vue.draw_rect(Rect2(p - s / 2.0, s), e.couleur)
		"arbre":
			_vue.draw_circle(p, maxf(e.rayon * _echelle, 1.0), Color((e.couleur as Color).darkened(0.1), 0.95))
		"roche":
			_vue.draw_circle(p, maxf(e.rayon * _echelle, 0.8), Color(e.couleur, 0.8))
		"passage":
			var ouvert: bool = e.get("ouvert", true)
			_losange(p, 5.0, Charte.couleur("or") if ouvert else Charte.couleur("brume"), nuit)
		"lieu":
			_losange(p, 5.0, Charte.couleur("cristal"), nuit)
		"pnj":
			_vue.draw_circle(p, 4.0, nuit)
			_vue.draw_circle(p, 3.0, Charte.couleur("ivoire"))
		"ennemi":
			_vue.draw_circle(p, 5.0, nuit)
			_vue.draw_circle(p, 4.0, Charte.couleur("moral") if e.get("sauvage", false) else Charte.couleur("empire"))


func _charger_image() -> void:
	var scene := str(source.scene_file_path)
	if scene == _image_scene:
		return
	_image_scene = scene
	_image = null
	var base := "res://assets/cartes/" + scene.get_file().get_basename()
	if not ResourceLoader.exists(base + ".jpg") or not FileAccess.file_exists(base + ".json"):
		return
	var r = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
	if not r is Dictionary:
		return
	_image_rect = Rect2(float(r.get("x", 0.0)), float(r.get("z", 0.0)), float(r.get("largeur", 0.0)), float(r.get("hauteur", 0.0)))
	if _image_rect.size.x > 0.0 and _image_rect.size.y > 0.0:
		_image = load(base + ".jpg")


func _losange(p: Vector2, r: float, couleur: Color, bord: Color) -> void:
	var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
	_vue.draw_colored_polygon(pts, couleur)
	pts.append(pts[0])
	_vue.draw_polyline(pts, bord, 1.0, true)
