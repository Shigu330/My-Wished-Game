extends CanvasLayer
## « Précédemment… » (audit face aux meilleurs RPG, lot 7b) : au chargement d'une partie, un court rappel
## de là où on en était (lieu, gardiens, quêtes en cours). Rien de bloquant : il s'efface seul
## au bout de quelques secondes, ou dès qu'on bouge. Posé sur la racine par Partie.continuer,
## il survit au changement de scène et attend que le lieu soit chargé.

const Charte := preload("res://scripts/systeme/charte.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const Options := preload("res://scripts/systeme/options.gd")

const DUREE := 9.0

var _texte := ""
var _attente := 0.0
var _scene_depart: Node = null
var _cadre: PanelContainer
var _affiche := false
var _fin := false


## Le texte du rappel, d'après la partie chargée. "" s'il n'y a rien à rappeler (début de partie).
static func rappel(lieu: String) -> String:
	var lignes: PackedStringArray = []
	var brume := Charte.couleur("brume").to_html(false)
	var or_p := Charte.couleur("or_pale").to_html(false)
	if lieu != "":
		lignes.append("[color=#%s]%s[/color]" % [or_p, lieu])
	var t := int(Partie.temps_jeu)
	var sorts := {"libere": Partie.compter_sorts("libere"), "honore": Partie.compter_sorts("honore"), "absorbe": Partie.compter_sorts("absorbe")}
	var n_g: int = sorts.libere + sorts.honore + sorts.absorbe
	if n_g > 0:
		var parts: PackedStringArray = []
		for k in [["libere", "libéré"], ["honore", "honoré"], ["absorbe", "absorbé"]]:
			if int(sorts[k[0]]) > 0:
				parts.append("%d %s%s" % [sorts[k[0]], k[1], "s" if int(sorts[k[0]]) > 1 else ""])
		lignes.append("Gardiens : %d sur 7 (%s)." % [n_g, ", ".join(parts)])
	if Partie.drapeaux.has("fin_tour"):
		lignes.append("La tour est terminée, mais elle s'est réveillée.")
	var en_cours := Quetes.journal().filter(func(q): return str(q.etat) != "finie")
	for q in en_cours.slice(0, 2):
		var txt := str(q.texte)
		lignes.append("[b]%s[/b]%s" % [q.nom, (" : [color=#%s]%s[/color]" % [brume, txt]) if txt != "" else ""])
	if lignes.size() <= 1 and n_g == 0 and en_cours.is_empty():
		return ""
	lignes.append("[color=#%s]Temps de jeu %dh%02d[/color]" % [brume, t / 3600, (t / 60) % 60])
	return "\n".join(lignes)


func _init(texte := "") -> void:
	_texte = texte
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_scene_depart = get_tree().current_scene


func _process(delta: float) -> void:
	if _texte == "":
		queue_free()
		return
	if not _affiche:
		# Attendre que la nouvelle scène soit là et posée (fondu fini).
		var sc := get_tree().current_scene
		if sc == null or sc == _scene_depart:
			return
		_attente += delta
		if _attente >= 1.2:
			_montrer()
		return
	_attente += delta
	if _attente >= DUREE:
		_effacer()


func _input(event: InputEvent) -> void:
	# On bouge, on ouvre un menu : le rappel s'efface (sans prendre la touche).
	if _affiche and not _fin and _attente > 1.0 and (event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed():
		_effacer()


func _montrer() -> void:
	_affiche = true
	_attente = 0.0
	_cadre = PanelContainer.new()
	_cadre.add_theme_stylebox_override("panel", Charte.cadre(Color(Charte.couleur("or"), 0.5), Color(Charte.couleur("nuit"), 0.86), 1, 16))
	_cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cadre.custom_minimum_size = Vector2(440, 0)
	_cadre.position = Vector2(26, 120)
	add_child(_cadre)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_cadre.add_child(col)
	var titre := Label.new()
	titre.text = "Précédemment…"
	titre.add_theme_font_override("font", Charte.police("titre"))
	titre.add_theme_font_size_override("font_size", 24)
	titre.add_theme_color_override("font_color", Charte.couleur("or"))
	col.add_child(titre)
	var corps := RichTextLabel.new()
	corps.bbcode_enabled = true
	corps.fit_content = true
	corps.scroll_active = false
	corps.custom_minimum_size = Vector2(420, 0)
	corps.add_theme_font_override("normal_font", Charte.police("texte"))
	corps.add_theme_font_size_override("normal_font_size", 16)
	corps.add_theme_font_size_override("bold_font_size", 16)
	corps.add_theme_color_override("default_color", Charte.couleur("ivoire"))
	corps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corps.text = _texte
	col.add_child(corps)
	_cadre.modulate.a = 0.0
	var duree := 0.05 if Options.valeur("animations_reduites", false) else 0.5
	create_tween().tween_property(_cadre, "modulate:a", 1.0, duree)


func _effacer() -> void:
	if _fin:
		return
	_fin = true
	var duree := 0.05 if Options.valeur("animations_reduites", false) else 0.6
	var tw := create_tween()
	tw.tween_property(_cadre, "modulate:a", 0.0, duree)
	tw.tween_callback(queue_free)
