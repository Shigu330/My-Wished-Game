extends CanvasLayer
## « Donner mon avis » : une note de 1 à 5, ce qui a plu, ce qui a gêné, les bugs.
## L'avis est enregistré dans user://retours/ (avec la version, le temps de jeu par lieu et
## les dernières lignes du journal), copié dans le presse-papiers, et un bouton ouvre la page
## de retours si donnees/liens.json en donne une. Rien n'est envoyé sans le joueur.

signal ferme

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Charte := preload("res://scripts/systeme/charte.gd")
const Plateforme := preload("res://scripts/plateforme/plateforme.gd")
const DOSSIER := "user://retours"

var _note := 0
var _boutons_note: Array = []
var _champs := {}
var _info: Label


func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.theme = Charte.theme()
	add_child(racine)
	var voile := ColorRect.new()
	voile.color = Color(Charte.couleur("nuit"), 0.85)
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.add_child(voile)
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 160
	p.offset_right = -160
	p.offset_top = 30
	p.offset_bottom = -30
	racine.add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	p.add_child(col)
	var t := Label.new()
	t.text = "Donner mon avis"
	t.add_theme_font_override("font", Charte.police("titre_sc"))
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", Charte.couleur("or"))
	col.add_child(t)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 6)
	col.add_child(ligne)
	var lab := Label.new()
	lab.text = "Ta note"
	lab.custom_minimum_size.x = 120
	ligne.add_child(lab)
	for i in range(1, 6):
		var b := Button.new()
		b.text = "%d" % i
		b.custom_minimum_size = Vector2(48, 0)
		b.add_theme_font_override("font", Charte.police("chiffres"))
		var n := i
		b.pressed.connect(func(): _noter(n))
		b.mouse_entered.connect(func(): b.grab_focus())
		ligne.add_child(b)
		_boutons_note.append(b)
	_champ(col, "plu", "Ce qui t'a plu")
	_champ(col, "gene", "Ce qui t'a gêné ou paru trop dur / trop facile")
	_champ(col, "bugs", "Bugs rencontrés (où, et ce que tu faisais)")
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_font_size_override("font_size", 15)
	_info.add_theme_color_override("font_color", Charte.couleur("brume"))
	_info.text = "Ton avis reste sur ton ordinateur tant que tu ne l'envoies pas toi-même. Le temps de jeu par lieu et la version du jeu y sont ajoutés pour aider à équilibrer."
	col.add_child(_info)
	var bas := HBoxContainer.new()
	bas.add_theme_constant_override("separation", 10)
	col.add_child(bas)
	var enr := _bouton(bas, "Enregistrer mon avis", _enregistrer)
	var url := str(Donnees.valeur("liens", "retours", ""))
	if url != "":
		_bouton(bas, "Ouvrir la page des retours", func(): OS.shell_open(url))
	if not Plateforme.est_mobile():
		_bouton(bas, "Ouvrir le dossier des avis", func():
			DirAccess.make_dir_recursive_absolute(DOSSIER)
			OS.shell_open(ProjectSettings.globalize_path(DOSSIER)))
	_bouton(bas, "Fermer", fermer)
	enr.grab_focus.call_deferred()


func _champ(col: VBoxContainer, cle: String, titre: String) -> void:
	var l := Label.new()
	l.text = titre
	l.add_theme_color_override("font_color", Charte.couleur("or_pale"))
	col.add_child(l)
	var e := TextEdit.new()
	e.custom_minimum_size.y = 90
	e.size_flags_vertical = Control.SIZE_EXPAND_FILL
	e.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	col.add_child(e)
	_champs[cle] = e


func _bouton(parent: Control, texte: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = texte
	b.pressed.connect(action)
	b.mouse_entered.connect(func(): b.grab_focus())
	parent.add_child(b)
	return b


func _noter(n: int) -> void:
	_note = n
	for i in _boutons_note.size():
		(_boutons_note[i] as Button).add_theme_color_override("font_color", Charte.couleur("or") if i < n else Charte.couleur("brume"))


## Texte complet de l'avis (aussi utilisé par les tests).
func texte() -> String:
	var t := int(Partie.temps_jeu)
	var l: PackedStringArray = []
	l.append("Pacte de Cendre %s — avis du %s" % [Partie.VERSION_JEU, Time.get_datetime_string_from_system(false, true)])
	l.append("Plateforme : %s" % OS.get_name())
	l.append("Note : %s" % ("%d / 5" % _note if _note > 0 else "non donnée"))
	l.append("Temps de jeu : %d h %02d" % [t / 3600, (t / 60) % 60])
	var secs: Array = Partie.temps_sections.keys()
	secs.sort_custom(func(a, b): return float(Partie.temps_sections[a]) > float(Partie.temps_sections[b]))
	for s in secs:
		l.append("  %s : %d min" % [s, int(float(Partie.temps_sections[s]) / 60.0)])
	l.append("Lieu : %s" % Partie.zone)
	l.append("")
	l.append("Ce qui a plu :\n" + (_champs.plu as TextEdit).text)
	l.append("")
	l.append("Ce qui a gêné :\n" + (_champs.gene as TextEdit).text)
	l.append("")
	l.append("Bugs :\n" + (_champs.bugs as TextEdit).text)
	return "\n".join(l)


func _enregistrer() -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	var nom := "%s/avis_%s.txt" % [DOSSIER, Time.get_datetime_string_from_system(false, false).replace(":", "-").replace("T", "_")]
	var f := FileAccess.open(nom, FileAccess.WRITE)
	if f == null:
		_info.text = "Impossible d'écrire le fichier de l'avis."
		return
	f.store_string(texte())
	f.close()
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(texte())
	var url := str(Donnees.valeur("liens", "retours", ""))
	_info.text = "Merci ! Ton avis est enregistré dans %s et copié dans le presse-papiers. %s" % [ProjectSettings.globalize_path(nom),
		"Colle-le sur la page des retours." if url != "" else "Tu peux l'envoyer à l'auteur du jeu, ou le coller sur la page itch.io du jeu."]


func fermer() -> void:
	ferme.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		fermer()
