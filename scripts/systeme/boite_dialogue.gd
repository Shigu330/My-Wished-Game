extends CanvasLayer
## Boîte de dialogue en bas de l'écran. Le texte s'écrit lettre par lettre ;
## la touche « interagir » affiche tout, puis passe à la réplique suivante.

signal termine

const VITESSE_LETTRES := 45.0  # lettres par seconde

var _nom: Label
var _texte: Label
var _indice: Label
var _lignes: PackedStringArray = []
var _index := 0
var _lettres := 0.0


func _ready() -> void:
	add_to_group("boite_dialogue")
	layer = 10
	var panneau := PanelContainer.new()
	panneau.anchor_left = 0.08
	panneau.anchor_right = 0.92
	panneau.anchor_top = 1.0
	panneau.anchor_bottom = 1.0
	panneau.offset_top = -170.0
	panneau.offset_bottom = -24.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.07, 0.10, 0.92)
	style.border_color = Color(0.78, 0.66, 0.42)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(18)
	panneau.add_theme_stylebox_override("panel", style)
	add_child(panneau)

	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 6)
	panneau.add_child(colonne)

	_nom = Label.new()
	_nom.add_theme_color_override("font_color", Color(0.95, 0.80, 0.50))
	_nom.add_theme_font_size_override("font_size", 20)
	colonne.add_child(_nom)

	_texte = Label.new()
	_texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_texte.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_texte.add_theme_font_size_override("font_size", 19)
	colonne.add_child(_texte)

	_indice = Label.new()
	_indice.text = "▼"
	_indice.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_indice.add_theme_color_override("font_color", Color(0.95, 0.80, 0.50))
	colonne.add_child(_indice)

	visible = false


func est_ouverte() -> bool:
	return visible


func ouvrir(nom: String, lignes: PackedStringArray) -> void:
	if lignes.is_empty():
		return
	_nom.text = nom
	_lignes = lignes
	_index = 0
	_afficher_ligne()
	visible = true


func _afficher_ligne() -> void:
	_texte.text = _lignes[_index]
	_lettres = 0.0
	_texte.visible_characters = 0
	_indice.visible = false


func _process(delta: float) -> void:
	if not visible or _texte.visible_characters == -1:
		return
	_lettres += VITESSE_LETTRES * delta
	_texte.visible_characters = int(_lettres)
	if _texte.visible_characters >= _texte.get_total_character_count():
		_texte.visible_characters = -1
		_indice.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("interagir"):
		return
	get_viewport().set_input_as_handled()
	if _texte.visible_characters != -1:
		_texte.visible_characters = -1  # afficher toute la réplique d'un coup
		_indice.visible = true
		return
	_index += 1
	if _index < _lignes.size():
		_afficher_ligne()
	else:
		visible = false
		termine.emit()
