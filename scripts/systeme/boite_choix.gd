extends CanvasLayer
## Choix d'histoire : une question, de 2 à 4 réponses, chacune avec son effet affiché
## en clair (ex. « Bon +15 »). Usage : var i = await BoiteChoix.demander(self, titre, texte, options)
## options = [{texte, detail}]. Le jeu est en pause pendant le choix.
## annulable : Échap ferme la boîte et rend -1 (jamais pour un choix d'histoire).

signal choisi(index: int)

const Charte := preload("res://scripts/systeme/charte.gd")

var titre := ""
var texte := ""
var options: Array = []
var annulable := false


static func demander(parent: Node, t: String, txt: String, opts: Array, peut_annuler := false) -> int:
	var b = load("res://scripts/systeme/boite_choix.gd").new()
	b.annulable = peut_annuler
	b.titre = t
	b.texte = txt
	b.options = opts
	parent.add_child(b)
	var i: int = await b.choisi
	return i


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.theme = Charte.theme()
	add_child(racine)
	var voile := ColorRect.new()
	voile.color = Color(Charte.couleur("nuit"), 0.6)
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.add_child(voile)
	var p := PanelContainer.new()
	p.anchor_left = 0.18
	p.anchor_right = 0.82
	p.anchor_top = 0.16
	p.anchor_bottom = 0.84
	racine.add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	p.add_child(col)
	var t := Label.new()
	t.text = titre
	t.add_theme_font_override("font", Charte.police("titre_sc"))
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_color_override("font_color", Charte.couleur("or"))
	col.add_child(t)
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.text = texte
	r.add_theme_font_override("normal_font", Charte.police("histoire"))
	r.add_theme_font_size_override("normal_font_size", 21)
	col.add_child(r)
	var premier: Button = null
	for i in options.size():
		var o: Dictionary = options[i] if options[i] is Dictionary else {"texte": str(options[i])}
		var b := Button.new()
		b.text = "%s\n%s" % [o.get("texte", ""), o.get("detail", "")]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.pressed.connect(func():
			get_tree().paused = false
			choisi.emit(i)
			queue_free())
		b.mouse_entered.connect(func(): b.grab_focus())
		col.add_child(b)
		if premier == null:
			premier = b
	if premier:
		premier.grab_focus.call_deferred()


func _input(event: InputEvent) -> void:
	if annulable and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		get_tree().paused = false
		choisi.emit(-1)
		queue_free()
