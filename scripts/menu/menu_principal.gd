extends Control
## Menu principal : Continuer, Nouvelle partie, Charger, Options, Mods, Crédits, Quitter.
## Visuel : Charte du Reliquaire (pierre et cristal), voir donnees/charte.json.

const Partie := preload("res://scripts/systeme/partie.gd")
const Sons := preload("res://scripts/systeme/sons.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Charte := preload("res://scripts/systeme/charte.gd")
const Options := preload("res://scripts/systeme/options.gd")
const Controles := preload("res://scripts/systeme/controles.gd")
const Outils := preload("res://scripts/systeme/outils.gd")
const Plateforme := preload("res://scripts/plateforme/plateforme.gd")
const Elements := preload("res://scripts/combat/elements.gd")

const SHADER_FOND := """
shader_type canvas_item;
uniform vec4 haut : source_color = vec4(0.07, 0.13, 0.16, 1.0);
uniform vec4 bas : source_color = vec4(0.05, 0.07, 0.09, 1.0);
uniform vec4 cristal : source_color = vec4(0.62, 0.89, 0.88, 1.0);
void fragment() {
	vec2 uv = UV;
	vec3 c = mix(haut.rgb, bas.rgb, uv.y);
	// Facettes du ciel de cristal : deux réseaux de lignes à 60°.
	vec2 p = uv * vec2(16.0, 9.0) * 1.6;
	float l1 = abs(fract(p.x * 0.866 + p.y * 0.5) - 0.5);
	float l2 = abs(fract(p.x * 0.866 - p.y * 0.5) - 0.5);
	float lignes = smoothstep(0.49, 0.5, max(l1, l2));
	float halo = smoothstep(0.75, 0.0, distance(uv, vec2(0.72, 0.2)));
	c += cristal.rgb * (lignes * 0.05 * (0.4 + halo) + halo * 0.10);
	c += cristal.rgb * 0.015 * sin(TIME * 0.6 + uv.x * 6.0) * halo;
	COLOR = vec4(c, 1.0);
}
"""

var _boutons: VBoxContainer
var _panneau: PanelContainer
var _contenu: VBoxContainer
var _titre_section: Label
var _bouton_retour_focus: Button = null
## Action en attente d'une touche (remappage), sinon "".
var _remap_action := ""
var _remap_bouton: Button = null
## Emplacement à écraser ou effacer : demande de confirmation (deuxième appui).
var _confirmer := ""
## L'intro se joue une fois par lancement du jeu (on peut la revoir depuis les Crédits).
static var _intro_vue := false


func _ready() -> void:
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	get_tree().root.content_scale_size = Vector2i(1280, 720)
	get_tree().paused = false
	# Les modèles 3D se lisent en arrière-plan pendant qu'on est au menu.
	load("res://scripts/monde/modeles.gd").prechauffer()
	load("res://scripts/monde/personnages.gd").prechauffer()
	Outils.installer(get_tree())
	Elements.charger()
	Sons.musique("titre")
	set_anchors_preset(PRESET_FULL_RECT)
	theme = Charte.theme()
	_construire()
	_afficher_accueil()
	if not _intro_vue:
		_intro_vue = true
		_jouer_intro()


func _jouer_intro() -> void:
	var intro = load("res://scripts/menu/intro.gd").new()
	add_child(intro)
	await intro.fini
	_focus_menu()


func _construire() -> void:
	var fond := ColorRect.new()
	fond.set_anchors_preset(PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_FOND
	mat.shader = sh
	mat.set_shader_parameter("cristal", Charte.couleur("cristal"))
	fond.material = mat
	fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fond)

	var gauche := VBoxContainer.new()
	gauche.position = Vector2(64, 56)
	gauche.size = Vector2(380, 620)
	gauche.add_theme_constant_override("separation", 6)
	add_child(gauche)
	var titre := Label.new()
	titre.text = ProjectSettings.get_setting("application/config/name", "Le Pacte De Cendre")
	titre.add_theme_font_override("font", Charte.police("titre"))
	titre.add_theme_font_size_override("font_size", 52)
	titre.add_theme_color_override("font_color", Charte.couleur("or_pale"))
	titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gauche.add_child(titre)
	var sous := Label.new()
	sous.text = "DÉMO · VERSION %s" % Partie.VERSION_JEU
	sous.add_theme_font_override("font", Charte.police("titre_sc"))
	sous.add_theme_font_size_override("font_size", 16)
	sous.add_theme_color_override("font_color", Charte.couleur("brume"))
	gauche.add_child(sous)
	var esp := Control.new()
	esp.custom_minimum_size.y = 28
	gauche.add_child(esp)

	_boutons = VBoxContainer.new()
	_boutons.add_theme_constant_override("separation", 8)
	_boutons.custom_minimum_size.x = 300
	gauche.add_child(_boutons)
	var dernier := Partie.dernier_emplacement()
	var b_cont := _bouton_menu("Continuer", func(): Partie.continuer(get_tree(), dernier))
	if dernier == 0:
		b_cont.disabled = true
		b_cont.tooltip_text = "Aucune sauvegarde pour l'instant."
	elif Partie.resume(dernier).get("pacte_rompu", false):
		b_cont.disabled = true
		b_cont.tooltip_text = "Le Pacte est rompu (mode Exigeant) : cette partie est finie."
	else:
		b_cont.tooltip_text = _texte_emplacement(dernier, Partie.resume(dernier))
	_bouton_menu("Nouvelle partie", _afficher_nouvelle_partie)
	_bouton_menu("Charger", _afficher_charger)
	_bouton_menu("Options", _afficher_options)
	_bouton_menu("Mods", _afficher_mods)
	_bouton_menu("Crédits", _afficher_credits)
	if not Plateforme.est_mobile():
		_bouton_menu("Quitter", func(): get_tree().quit())

	var pied := Label.new()
	pied.text = "Entrée / A : valider  ·  Échap / B : retour"
	pied.add_theme_font_size_override("font_size", 14)
	pied.add_theme_color_override("font_color", Charte.couleur("brume"))
	pied.position = Vector2(64, 680)
	add_child(pied)

	_panneau = PanelContainer.new()
	_panneau.position = Vector2(470, 56)
	_panneau.size = Vector2(746, 608)
	add_child(_panneau)
	var defile := ScrollContainer.new()
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panneau.add_child(defile)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 10)
	defile.add_child(col)
	_titre_section = Label.new()
	_titre_section.add_theme_font_override("font", Charte.police("titre_sc"))
	_titre_section.add_theme_font_size_override("font_size", 26)
	_titre_section.add_theme_color_override("font_color", Charte.couleur("or"))
	col.add_child(_titre_section)
	_contenu = VBoxContainer.new()
	_contenu.add_theme_constant_override("separation", 10)
	_contenu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(_contenu)
	_focus_menu.call_deferred()


func _bouton_menu(texte: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = texte
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", Charte.police("titre"))
	b.add_theme_font_size_override("font_size", 24)
	b.custom_minimum_size.y = 46
	b.pressed.connect(func():
		_bouton_retour_focus = b
		action.call())
	b.mouse_entered.connect(func(): b.grab_focus())
	_boutons.add_child(b)
	return b


func _focus_menu() -> void:
	if _bouton_retour_focus and is_instance_valid(_bouton_retour_focus):
		_bouton_retour_focus.grab_focus()
		return
	for b in _boutons.get_children():
		if b is Button and not b.disabled:
			b.grab_focus()
			return


func _unhandled_input(event: InputEvent) -> void:
	if _remap_action != "":
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_afficher_accueil()
		_focus_menu()


func _input(event: InputEvent) -> void:
	# Remappage : la prochaine touche appuyée devient la touche de l'action.
	if _remap_action == "" or not (event is InputEventKey and event.pressed and not event.echo):
		return
	get_viewport().set_input_as_handled()
	var k := event as InputEventKey
	if k.keycode != KEY_ESCAPE:
		Controles.remapper(_remap_action, k.physical_keycode)
	_remap_action = ""
	_afficher_options()


# --- Petits éléments ---

func _vider(titre: String) -> void:
	_confirmer = ""
	_titre_section.text = titre
	for e in _contenu.get_children():
		_contenu.remove_child(e)
		e.queue_free()


func _texte(t: String, taille := 18, couleur := Color()) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = t
	r.add_theme_font_size_override("normal_font_size", taille)
	r.add_theme_font_size_override("bold_font_size", taille)
	if couleur != Color():
		r.add_theme_color_override("default_color", couleur)
	_contenu.add_child(r)
	return r


func _sous_titre(t: String) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Charte.police("titre"))
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Charte.couleur("or_pale"))
	_contenu.add_child(l)


func _bouton(texte: String, action: Callable, parent: Control = null) -> Button:
	var b := Button.new()
	b.text = texte
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if action.is_valid():
		b.pressed.connect(action)
	b.mouse_entered.connect(func(): b.grab_focus())
	(parent if parent else _contenu).add_child(b)
	return b


func _ligne() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	_contenu.add_child(h)
	return h


func _hex(c: Color) -> String:
	return c.to_html(false)


# --- Accueil ---

func _afficher_accueil() -> void:
	_vider("Le Reliquaire t'attend")
	var dernier := Partie.dernier_emplacement()
	if dernier > 0:
		_texte("[b]Dernière partie[/b]\n" + _texte_emplacement(dernier, Partie.resume(dernier)))
	else:
		_texte("Aucune partie sauvegardée. Choisis [b]Nouvelle partie[/b] pour commencer.")
	_texte("\n[color=#%s]Démo : le premier étage, en solo. La coop à quatre et le PvP arriveront plus tard.[/color]" % _hex(Charte.couleur("brume")), 16)


func _texte_emplacement(n: int, r: Dictionary) -> String:
	if r.is_empty():
		return "Emplacement %d · vide" % n
	if r.has("illisible"):
		return "Emplacement %d · fichier illisible" % n
	var t := int(float(r.get("temps_jeu", 0.0)))
	var equipe: Array = r.get("equipe", [])
	var noms := ", ".join(equipe.map(func(id): return str(Donnees.entree("combattants", "combattants", str(id)).get("nom", id))))
	var date := str(r.get("date", "")).replace("T", " ").left(16)
	var mode := "Solitaire" if str(r.get("mode_solo", "recrutement")) == "seul" else "Compagnie"
	if r.get("exigeant", false):
		mode += " · Exigeant, Destin %d" % int(r.get("destin", 0))
	if r.get("pacte_rompu", false):
		return "Emplacement %d · Pacte rompu (Exigeant) · %s · %dh%02d · %s" % [n, noms, t / 3600, (t / 60) % 60, date]
	return "Emplacement %d · %s · %s · %dh%02d · %s · %s" % [n, str(r.get("lieu", Partie.NOMS_ZONES.get(str(r.get("zone", "")), "?"))),
		noms if noms != "" else "héros pas encore choisi", t / 3600, (t / 60) % 60, mode, date]


# --- Nouvelle partie ---

var _np_emplacement := 0
var _np_mode := "recrutement"
var _np_heros := ""
var _np_exigeant := false


func _afficher_nouvelle_partie(focus := "") -> void:
	_vider("Nouvelle partie")
	if _np_emplacement == 0:
		_np_emplacement = 1
		for n in range(1, Partie.NB_EMPLACEMENTS + 1):
			if Partie.resume(n).is_empty():
				_np_emplacement = n
				break
	_texte("[color=#%s]Ce qui est choisi est [color=#%s]doré[/color] ; le curseur est le [color=#%s]contour clair[/color].[/color]" % [
		_hex(Charte.couleur("brume")), _hex(Charte.couleur("or_pale")), _hex(Charte.couleur("cristal"))], 15)
	_sous_titre("Comment veux-tu voyager ?")
	var modes := [
		["recrutement", "Compagnie", "Tu commences seul avec ta créature. Les trois autres héros te rejoignent en chemin ; les combats s'ajustent à chaque arrivée."],
		["seul", "Solitaire", "Un seul héros et sa créature du début à la fin, avec les bêtes que tu apprivoises. Les combats restent calibrés pour toi seul."],
	]
	for m in modes:
		var choisi: bool = _np_mode == m[0]
		var cle: String = "mode_" + str(m[0])
		var b := _bouton("%s %s%s\n%s" % ["◆" if choisi else "◇", m[1], "   · choisi" if choisi else "", m[2]], func():
			_np_mode = m[0]
			_afficher_nouvelle_partie(cle))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.set_meta("cle", cle)
		if choisi:
			Charte.marquer_choisi(b)
		else:
			Charte.marquer_autre(b)
	_sous_titre("Difficulté")
	var difs := [
		[false, "Normal", "Une défaite ramène au dernier refuge, soigné. On peut toujours réessayer."],
		[true, "Exigeant", "Mort définitive : un héros à terre en fin de combat meurt pour de bon, sauf si un point de Destin le retient. Une défaite coûte un point de Destin ; sans Destin, le Pacte est rompu et la partie s'arrête. 3 points au départ, +1 par gardien (5 au plus). Se choisit maintenant, et seulement maintenant."],
	]
	for dv in difs:
		var choisi_d: bool = _np_exigeant == dv[0]
		var cle_d: String = "dif_" + ("exigeant" if dv[0] else "normal")
		var bd := _bouton("%s %s%s\n%s" % ["◆" if choisi_d else "◇", dv[1], "   · choisi" if choisi_d else "", dv[2]], func():
			_np_exigeant = dv[0]
			_afficher_nouvelle_partie(cle_d))
		bd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bd.set_meta("cle", cle_d)
		if choisi_d:
			Charte.marquer_choisi(bd)
		else:
			Charte.marquer_autre(bd)
	_sous_titre("Ton Appelé")
	var depart: Array = Donnees.valeur("groupes", "equipe_depart", [])
	if _np_heros == "" and not depart.is_empty():
		_np_heros = str(depart[0])
	var q := Donnees.table("questionnaire", "heros")
	var lh := _ligne()
	for id in depart:
		var f := Donnees.entree("combattants", "combattants", str(id))
		var elem: String = (f.get("elements", ["neutre"]) as Array)[0]
		var choisi: bool = _np_heros == str(id)
		var cle: String = "heros_" + str(id)
		var bh := _bouton("%s %s\n%s · %s" % ["◆" if choisi else "◇", f.get("nom", id), q.get(id, {}).get("titre", ""), Elements.nom(elem)], func():
			_np_heros = str(id)
			_afficher_nouvelle_partie(cle), lh)
		bh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bh.set_meta("cle", cle)
		if choisi:
			Charte.marquer_choisi(bh)
		else:
			Charte.marquer_autre(bh)
		# Un filet de la couleur de son élément, en bas : on reconnaît chaque héros d'un coup d'œil.
		var filet := ColorRect.new()
		filet.color = Elements.couleur(elem)
		filet.custom_minimum_size.y = 3
		filet.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		filet.offset_top = -5
		filet.offset_bottom = -2
		filet.offset_left = 8
		filet.offset_right = -8
		filet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bh.add_child(filet)
		bh.tooltip_text = "%s · %s · PV %d · ATQ %d · MAG %d · VIT %d" % [str(f.get("role", "")).capitalize(), Elements.nom(elem),
			int(f.get("pv_max", 0)), int(f.get("attaque", 0)), int(f.get("magie", 0)), int(f.get("vitesse", 0))]
	_sous_titre("Joueurs")
	var lj := _ligne()
	var j1 := _bouton("◆ 1 joueur", func(): pass, lj)
	Charte.marquer_choisi(j1)
	for n in [2, 3, 4]:
		var bj := _bouton("%d joueurs" % n, func(): pass, lj)
		bj.disabled = true
		bj.tooltip_text = "Coop en ligne : prévue après la démo."
	_texte("[color=#%s]La coop (un joueur par héros) viendra après la démo.[/color]" % _hex(Charte.couleur("brume")), 15)
	_sous_titre("Emplacement")
	for n in range(1, Partie.NB_EMPLACEMENTS + 1):
		var r := Partie.resume(n)
		var choisi: bool = _np_emplacement == n
		var cle := "emplacement_%d" % n
		var b := _bouton("%s %s" % ["◆" if choisi else "◇", _texte_emplacement(n, r)], func():
			_np_emplacement = n
			_afficher_nouvelle_partie(cle))
		b.set_meta("cle", cle)
		if choisi:
			Charte.marquer_choisi(b)
		else:
			Charte.marquer_autre(b)
	var occupe := not Partie.resume(_np_emplacement).is_empty()
	var go := _bouton("", Callable())
	go.text = ("Écraser l'emplacement %d et commencer" % _np_emplacement) if occupe else "Commencer l'aventure"
	go.add_theme_font_override("font", Charte.police("titre"))
	go.add_theme_font_size_override("font_size", 22)
	go.pressed.connect(func():
		if occupe and _confirmer != "ecraser":
			_confirmer = "ecraser"
			go.text = "Sûr ? L'emplacement %d sera effacé. Appuie encore pour confirmer." % _np_emplacement
			go.add_theme_color_override("font_color", Charte.couleur("empire"))
			return
		Partie.nouvelle_partie(get_tree(), _np_emplacement, _np_mode, _np_heros, _np_exigeant))
	# Le curseur reste sur l'option qu'on vient de choisir (sinon il saute au bouton du bas).
	var cible: Control = go
	if focus != "":
		for x in _contenu.find_children("*", "Button", true, false):
			if x.has_meta("cle") and str(x.get_meta("cle")) == focus:
				cible = x
	cible.grab_focus.call_deferred()


# --- Charger ---

func _afficher_charger() -> void:
	_vider("Charger")
	var premier: Button = null
	for n in range(1, Partie.NB_EMPLACEMENTS + 1):
		var r := Partie.resume(n)
		var l := _ligne()
		var b := _bouton(_texte_emplacement(n, r), func(): Partie.continuer(get_tree(), n), l)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.disabled = r.is_empty() or r.has("illisible") or r.get("pacte_rompu", false)
		if not b.disabled and premier == null:
			premier = b
		if not r.is_empty():
			var eff := _bouton("Effacer", Callable(), l)
			eff.pressed.connect(func():
				if _confirmer != "effacer_%d" % n:
					_confirmer = "effacer_%d" % n
					eff.text = "Confirmer ?"
					eff.add_theme_color_override("font_color", Charte.couleur("empire"))
					return
				Partie.effacer_emplacement(n)
				_afficher_charger())
	if premier:
		premier.grab_focus.call_deferred()
	_texte("[color=#%s]Le jeu sauvegarde tout seul à chaque passage, combat et dialogue important.[/color]" % _hex(Charte.couleur("brume")), 15)


# --- Options ---

func _afficher_options() -> void:
	_vider("Options")
	_sous_titre("Graphismes")
	if not Plateforme.est_mobile():
		_case("Plein écran", "plein_ecran")
	_case("Synchronisation verticale (évite les déchirures d'image)", "vsync")
	_choix("Qualité 3D", "echelle_3d", [[0, "Automatique"], [100, "100 %"], [85, "85 %"], [75, "75 %"], [50, "50 % (appareils modestes)"]])
	_sous_titre("Interface")
	_choix("Taille du texte", "taille_texte", [[100, "100 %"], [115, "115 %"], [130, "130 %"]])
	_choix("Langue", "langue", Options.LANGUES.keys().map(func(k): return [k, Options.LANGUES[k]]), ["en"])
	_sous_titre("Audio")
	_curseur("Volume général", "volume_general")
	_curseur("Musique", "volume_musique")
	_curseur("Effets sonores", "volume_effets")
	_sous_titre("Contrôles (clavier)")
	_texte("[color=#%s]Choisis une action, puis appuie sur la nouvelle touche (Échap pour annuler). La manette garde ses boutons.[/color]" % _hex(Charte.couleur("brume")), 15)
	for nom in Controles.ACTIONS:
		var l := _ligne()
		var lab := Label.new()
		lab.text = Controles.ACTIONS[nom].nom
		lab.custom_minimum_size.x = 300
		l.add_child(lab)
		var b := _bouton(Controles.texte_touches(nom), Callable(), l)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", Charte.police("chiffres"))
		b.pressed.connect(func():
			_remap_action = nom
			_remap_bouton = b
			b.text = "Appuie sur une touche…")
	_bouton("Remettre les touches par défaut", func():
		Controles.reinitialiser()
		_afficher_options())


func _appliquer_options() -> void:
	Options.appliquer(get_tree().root)


func _case(texte: String, cle: String) -> void:
	var c := CheckButton.new()
	c.text = texte
	c.button_pressed = bool(Options.valeur(cle))
	c.toggled.connect(func(v):
		Options.changer(cle, v)
		_appliquer_options())
	c.mouse_entered.connect(func(): c.grab_focus())
	_contenu.add_child(c)


func _choix(texte: String, cle: String, valeurs: Array, inactifs: Array = []) -> void:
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
		_appliquer_options())
	o.mouse_entered.connect(func(): o.grab_focus())
	l.add_child(o)


func _curseur(texte: String, cle: String) -> void:
	var l := _ligne()
	var lab := Label.new()
	lab.text = texte
	lab.custom_minimum_size.x = 300
	l.add_child(lab)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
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
		_appliquer_options())


# --- Mods ---

func _afficher_mods() -> void:
	_vider("Mods")
	var mods := Donnees.tous_les_mods()
	var dossier := ProjectSettings.globalize_path("user://mods")
	_texte("Un mod est un dossier avec un fichier [b]mod.json[/b] et ses fichiers [b]donnees/*.json[/b]. Place-le dans :\n[color=#%s]%s[/color]\nou dans le dossier « mods » à côté du jeu. Guide complet : docs/MODDING.md." % [_hex(Charte.couleur("cristal")), dossier], 16)
	if not Plateforme.est_mobile():
		_bouton("Ouvrir le dossier des mods", func():
			DirAccess.make_dir_recursive_absolute("user://mods")
			OS.shell_open(dossier))
	if mods.is_empty():
		_texte("[color=#%s]Aucun mod installé.[/color]" % _hex(Charte.couleur("brume")))
		return
	_sous_titre("Installés (%d)" % mods.size())
	for m in mods:
		var c := CheckButton.new()
		c.text = "%s %s%s" % [m.nom, m.version, (" · " + m.auteur) if m.auteur != "" else ""]
		c.button_pressed = m.actif
		c.tooltip_text = str(m.description)
		c.toggled.connect(func(v):
			Donnees.activer_mod(m.dossier, v)
			Donnees.recharger())
		c.mouse_entered.connect(func(): c.grab_focus())
		_contenu.add_child(c)
		if str(m.description) != "":
			_texte("[color=#%s]%s[/color]" % [_hex(Charte.couleur("brume")), m.description], 15)
	_texte("[color=#%s]Un changement vaut tout de suite pour les prochains combats et dialogues.[/color]" % _hex(Charte.couleur("brume")), 15)


# --- Crédits ---

func _afficher_credits() -> void:
	_vider("Crédits")
	_bouton("Revoir l'intro", _jouer_intro)
	for s in Donnees.valeur("credits", "sections", []):
		_sous_titre(str(s.get("titre", "")))
		_texte("\n".join(s.get("lignes", [])), 17)
