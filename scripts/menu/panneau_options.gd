extends VBoxContainer
## Contenu de l'écran Options, partagé par le menu principal et le menu pause :
## graphismes, interface et confort, audio (6 volumes), contrôles (touches remappables).
## Chaque changement est gardé tout de suite (user://options.json) et appliqué.

const Options := preload("res://scripts/systeme/options.gd")
const Controles := preload("res://scripts/systeme/controles.gd")
const Charte := preload("res://scripts/systeme/charte.gd")
const Plateforme := preload("res://scripts/plateforme/plateforme.gd")

## Action en attente d'une touche (remappage), sinon "".
var _remap_action := ""


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_construire()


func _construire() -> void:
	for e in get_children():
		remove_child(e)
		e.queue_free()
	_sous_titre("Graphismes")
	_prereglage()
	if not Plateforme.est_mobile():
		_case("Plein écran", "plein_ecran")
		_choix("Taille de la fenêtre", "resolution", Options.RESOLUTIONS.map(func(r): return [r, r.replace("x", " × ")]))
	_case("Synchronisation verticale (évite les déchirures d'image)", "vsync")
	_choix("Images par seconde (limite)", "images_max", [[30, "30"], [60, "60"], [120, "120"], [144, "144"], [0, "Sans limite"]])
	_choix("Qualité 3D", "echelle_3d", [[0, "Automatique"], [100, "100 %"], [85, "85 %"], [75, "75 %"], [50, "50 % (appareils modestes)"]], [], true)
	_choix("Ombres", "ombres", [[2, "Nettes"], [1, "Légères"], [0, "Aucune (appareils modestes)"]], [], true)
	_choix("Effets et végétation", "effets", [[2, "Hauts (occlusion, éclat, végétation dense)"], [1, "Moyens (sans occlusion)"], [0, "Bas (végétation clairsemée)"]], [], true)
	_sous_titre("Interface et confort")
	_choix("Interface en exploration", "hud", [["complet", "Complète"], ["epure", "Épurée (sans boussole, carte ni équipe)"], ["aucun", "Aucune (seulement les invites d'action)"]])
	_reperes()
	_choix("Taille du texte", "taille_texte", [[100, "100 %"], [115, "115 %"], [130, "130 %"]])
	_choix("Vitesse du texte des dialogues", "vitesse_texte", [[25, "Lente"], [45, "Normale"], [90, "Rapide"], [0, "Instantanée"]])
	_case("Passer les combats gagnés d'avance (ennemis ordinaires 6 niveaux ou plus sous l'équipe)", "passer_combats_gagnes")
	_case("Contraste élevé (textes plus clairs, fonds opaques)", "contraste_eleve")
	_choix("Couleurs des éléments (daltonisme)", "daltonisme", [["aucun", "Normales"], ["protanopie", "Protanopie (rouge)"], ["deuteranopie", "Deutéranopie (vert)"], ["tritanopie", "Tritanopie (bleu)"]])
	# Une langue est proposée dès qu'une traduction existe (res://traductions ou un mod).
	var Donnees = load("res://scripts/systeme/donnees.gd")
	var langues := Options.LANGUES.duplicate()
	for l in Donnees.langues_traduites:
		if not langues.has(l):
			langues[l] = str(l)
	_choix("Langue", "langue", langues.keys().map(func(k): return [k, langues[k]]), langues.keys().filter(func(k): return k != "fr" and not k in Donnees.langues_traduites))
	_case("Symboles d'élément à côté des dégâts", "symboles_elements")
	_case("Animations réduites (pas d'élan en combat, dialogues affichés d'un coup)", "animations_reduites")
	_case("Tremblements réduits (les coups ne secouent plus les combattants)", "tremblements_reduits")
	_curseur("Sensibilité de la caméra (clavier, manette)", "sensibilite_camera", 25, 300)
	_curseur("Sensibilité de la caméra (souris)", "sensibilite_souris", 25, 300)
	_case("Inverser l'axe horizontal de la caméra", "inverser_camera_x")
	_case("Inverser l'axe vertical de la caméra", "inverser_camera_y")
	_case("Marcher : un appui bascule entre marche et course (sinon, maintenir la touche)", "marche_bascule")
	_sous_titre("Audio")
	_curseur("Volume général", "volume_general")
	_curseur("Musique", "volume_musique")
	_curseur("Effets sonores", "volume_effets")
	_curseur("Ambiance", "volume_ambiance")
	_curseur("Interface", "volume_interface")
	_curseur("Créatures", "volume_creatures")
	_sous_titre("Contrôles (clavier)")
	_texte("Choisis une action, puis appuie sur la nouvelle touche (Échap pour annuler). La manette garde ses boutons. Clic droit maintenu + souris oriente la caméra ; la molette la rapproche ou l'éloigne.")
	for nom in Controles.ACTIONS:
		var l := _ligne()
		var lab := Label.new()
		lab.text = Controles.ACTIONS[nom].nom
		lab.custom_minimum_size.x = 300
		l.add_child(lab)
		var b := Button.new()
		b.text = Controles.texte_touches(nom)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", Charte.police("chiffres"))
		b.mouse_entered.connect(func(): b.grab_focus())
		b.pressed.connect(func():
			_remap_action = nom
			b.text = "Appuie sur une touche…")
		l.add_child(b)
	var r := Button.new()
	r.text = "Remettre les touches par défaut"
	r.alignment = HORIZONTAL_ALIGNMENT_LEFT
	r.mouse_entered.connect(func(): r.grab_focus())
	r.pressed.connect(func():
		Controles.reinitialiser()
		_construire())
	add_child(r)


## Repères (SUIVI P-81) : pour chaque catégorie, la montrer sur la boussole et sur la carte (minicarte et grande carte).
func _reperes() -> void:
	var Reperes = load("res://scripts/interface/reperes.gd")
	_texte("Repères : choisis ce que montrent la boussole et la carte. Les lieux restent découverts même cachés.")
	for c in Reperes.categories():
		var id := str(c.id)
		var l := _ligne()
		var lab := Label.new()
		lab.text = str(c.get("nom", id))
		lab.custom_minimum_size.x = 300
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_child(lab)
		for ou in ["boussole", "carte"]:
			var o: String = ou
			var cb := CheckButton.new()
			cb.text = "Boussole" if o == "boussole" else "Carte"
			cb.custom_minimum_size.x = 150
			cb.button_pressed = Reperes.montrees(o).has(id)
			cb.set_meta("repere", "%s|%s" % [o, id])
			cb.toggled.connect(func(v):
				var liste: Array = Reperes.montrees(o).duplicate()
				liste.erase(id)
				if v:
					liste.append(id)
				Options.changer(o + "_reperes", liste))
			cb.mouse_entered.connect(func(): cb.grab_focus())
			l.add_child(cb)


## Premier élément qui peut prendre le focus (manette).
func premier() -> Control:
	for e in find_children("*", "BaseButton", true, false):
		return e
	return null


func _input(event: InputEvent) -> void:
	# Remappage : la prochaine touche appuyée devient la touche de l'action.
	if _remap_action == "" or not (event is InputEventKey and event.pressed and not event.echo):
		return
	get_viewport().set_input_as_handled()
	var k := event as InputEventKey
	if k.keycode != KEY_ESCAPE:
		Controles.remapper(_remap_action, k.physical_keycode)
	_remap_action = ""
	_construire()


func en_attente_de_touche() -> bool:
	return _remap_action != ""


func _appliquer() -> void:
	Options.appliquer(get_tree().root)


func _sous_titre(t: String) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Charte.police("titre"))
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Charte.couleur("or_pale"))
	add_child(l)


func _texte(t: String) -> void:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = "[color=#%s]%s[/color]" % [Charte.couleur("brume").to_html(false), t]
	r.add_theme_font_size_override("normal_font_size", 15)
	add_child(r)


func _ligne() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	add_child(h)
	return h


func _case(texte: String, cle: String) -> void:
	var c := CheckButton.new()
	c.text = texte
	c.button_pressed = bool(Options.valeur(cle))
	c.toggled.connect(func(v):
		Options.changer(cle, v)
		_appliquer())
	c.mouse_entered.connect(func(): c.grab_focus())
	add_child(c)


## Préréglage graphique : Bas, Moyen ou Haut règle d'un coup la qualité 3D, les ombres et les effets.
func _prereglage() -> void:
	var noms := [["bas", "Bas (appareils modestes)"], ["moyen", "Moyen"], ["haut", "Haut"], ["perso", "Personnalisé"]]
	var l := _ligne()
	var lab := Label.new()
	lab.text = "Préréglage"
	lab.custom_minimum_size.x = 300
	l.add_child(lab)
	var o := OptionButton.new()
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var actuel := Options.prereglage_actuel()
	for i in noms.size():
		o.add_item(noms[i][1], i)
		if noms[i][0] == actuel:
			o.select(i)
	o.set_item_disabled(noms.size() - 1, true)
	o.item_selected.connect(func(i):
		Options.appliquer_prereglage(noms[i][0])
		_appliquer()
		_construire.call_deferred())
	o.mouse_entered.connect(func(): o.grab_focus())
	l.add_child(o)


func _choix(texte: String, cle: String, valeurs: Array, inactifs: Array = [], maj_prereglage := false) -> void:
	var l := _ligne()
	var lab := Label.new()
	lab.text = texte
	lab.custom_minimum_size.x = 300
	l.add_child(lab)
	var o := OptionButton.new()
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var actuel = Options.valeur(cle)
	for i in valeurs.size():
		o.add_item(str(valeurs[i][1]), i)
		if valeurs[i][0] in inactifs:
			o.set_item_disabled(i, true)
		if str(valeurs[i][0]) == str(actuel):
			o.select(i)
	o.item_selected.connect(func(i):
		Options.changer(cle, valeurs[i][0])
		_appliquer()
		if maj_prereglage:
			_construire.call_deferred())
	o.mouse_entered.connect(func(): o.grab_focus())
	l.add_child(o)


func _curseur(texte: String, cle: String, mini := 0, maxi := 100) -> void:
	var l := _ligne()
	var lab := Label.new()
	lab.text = texte
	lab.custom_minimum_size.x = 300
	l.add_child(lab)
	var s := HSlider.new()
	s.min_value = mini
	s.max_value = maxi
	s.step = 5
	s.value = float(Options.valeur(cle))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.add_child(s)
	var val := Label.new()
	val.text = "%d %%" % int(s.value)
	val.custom_minimum_size.x = 64
	val.add_theme_font_override("font", Charte.police("chiffres"))
	l.add_child(val)
	s.value_changed.connect(func(v):
		val.text = "%d %%" % int(v)
		Options.changer(cle, int(v))
		_appliquer())
