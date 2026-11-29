extends CanvasLayer
## Menu pause en exploration (Échap / Start) : Reprendre, Équipe, Réserve, Sac, Journal, Codex (mêmes noms
## que les onglets du menu du groupe), puis Options, Sauvegarder, Menu principal, Quitter le jeu.

signal ferme

const Partie := preload("res://scripts/systeme/partie.gd")
const Sons := preload("res://scripts/systeme/sons.gd")
const Charte := preload("res://scripts/systeme/charte.gd")
const Plateforme := preload("res://scripts/plateforme/plateforme.gd")
const PanneauOptions := preload("res://scripts/menu/panneau_options.gd")
const MENU := "res://scenes/menu/menu_principal.tscn"

## Rubriques du menu pause : [libellé, onglet du menu du groupe].
## Les rubriques portent exactement le nom des onglets du menu du groupe (comme Pokémon / FF) :
## « Équipe » ouvre la fiche (Statistiques, Compétences, Voies, Équipement, Pacte ou Évolution).
const RUBRIQUES := [["Équipe", "Statistiques"], ["Réserve", "Réserve"], ["Sac", "Sac"], ["Journal", "Journal"], ["Codex", "Codex"]]

var _info: Label
var _premier: Button
var _racine: Control
var _panneau: PanelContainer
var _options: Control = null
var _bouton_options: Button


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.theme = Charte.theme()
	add_child(racine)
	_racine = racine
	var voile := ColorRect.new()
	voile.color = Color(Charte.couleur("nuit"), 0.7)
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.add_child(voile)
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = Vector2(380, 0)
	p.position = Vector2(-190, -345)
	racine.add_child(p)
	_panneau = p
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	p.add_child(col)
	var t := Label.new()
	t.text = "Pause"
	t.add_theme_font_override("font", Charte.police("titre_sc"))
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", Charte.couleur("or"))
	col.add_child(t)
	_premier = _bouton(col, "Reprendre", fermer)
	var sc0 := get_tree().current_scene
	if sc0 and sc0.has_method("ouvrir_equipe"):
		# Une entrée par rubrique, comme dans un FF : chacune ouvre le menu du groupe au bon onglet.
		for r in RUBRIQUES:
			var rub: Array = r
			_bouton(col, rub[0], func():
				fermer()
				var m = load("res://scripts/menu/menu_equipe.gd").new()
				m.onglet_depart = rub[1]
				sc0.add_child(m))
	_bouton_options = _bouton(col, "Options", _ouvrir_options)
	_bouton(col, "Donner mon avis", func(): add_child(load("res://scripts/menu/ecran_retours.gd").new()))
	_bouton(col, "Sauvegarder", func():
		_sauver()
		_info.text = "Partie sauvegardée (emplacement %d)." % Partie.emplacement)
	_bouton(col, "Menu principal", func():
		_sauver()
		get_tree().paused = false
		get_tree().change_scene_to_file.call_deferred(MENU)
		queue_free())
	if not Plateforme.est_mobile():
		_bouton(col, "Quitter le jeu", func():
			_sauver()
			get_tree().quit())
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 15)
	_info.add_theme_color_override("font_color", Charte.couleur("brume"))
	_info.text = "Emplacement %d · la partie se sauvegarde aussi en quittant." % Partie.emplacement
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_info)
	get_tree().paused = true
	_premier.grab_focus.call_deferred()


func _bouton(parent: Control, texte: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = texte
	b.add_theme_font_override("font", Charte.police("titre"))
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(func(): Sons.jouer("ui_valider", 0.0))
	b.pressed.connect(action)
	b.focus_entered.connect(func(): Sons.jouer("ui_deplacer", 0.0))
	b.mouse_entered.connect(func(): b.grab_focus())
	parent.add_child(b)
	return b


## Options en plein écran par-dessus la pause (mêmes réglages que le menu principal).
func _ouvrir_options() -> void:
	_panneau.visible = false
	var cadre := PanelContainer.new()
	cadre.set_anchors_preset(Control.PRESET_FULL_RECT)
	cadre.offset_left = 120
	cadre.offset_right = -120
	cadre.offset_top = 40
	cadre.offset_bottom = -40
	_racine.add_child(cadre)
	_options = cadre
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	cadre.add_child(col)
	var t := Label.new()
	t.text = "Options"
	t.add_theme_font_override("font", Charte.police("titre_sc"))
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", Charte.couleur("or"))
	col.add_child(t)
	var defil := ScrollContainer.new()
	defil.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defil.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(defil)
	var panneau := PanneauOptions.new()
	defil.add_child(panneau)
	var retour := _bouton(col, "Retour", _fermer_options)
	retour.grab_focus.call_deferred()


func _fermer_options() -> void:
	if _options:
		_options.queue_free()
		_options = null
	_panneau.visible = true
	_bouton_options.grab_focus.call_deferred()


func _sauver() -> void:
	var sc := get_tree().current_scene
	if sc and sc.get("heros") is Node3D:
		Partie.sauver(sc.scene_file_path, sc.heros.global_position)


func fermer() -> void:
	get_tree().paused = false
	ferme.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _options:
			_fermer_options()
		else:
			fermer()
