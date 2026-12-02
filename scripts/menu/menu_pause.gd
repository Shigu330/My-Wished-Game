extends CanvasLayer
## Menu pause en exploration (Échap / Start) : Reprendre, Équipe, Réserve, Sac, Journal, Codex (mêmes noms
## que les onglets du menu du groupe), puis Options, Sauvegarder, Menu principal, Quitter le jeu.
## À droite, l'équipe en 3D (vrais modèles, PV, niveau, créature) ; un clic ouvre sa fiche.
## En bas : le lieu, le temps de jeu et les éclats.

signal ferme

const Partie := preload("res://scripts/systeme/partie.gd")
const Sons := preload("res://scripts/systeme/sons.gd")
const Charte := preload("res://scripts/systeme/charte.gd")
const Plateforme := preload("res://scripts/plateforme/plateforme.gd")
const PanneauOptions := preload("res://scripts/menu/panneau_options.gd")
const Portrait3D := preload("res://scripts/interface/portrait_3d.gd")
const Elements := preload("res://scripts/combat/elements.gd")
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
var _equipe: HBoxContainer
var _pied: Label


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.theme = Charte.theme()
	add_child(racine)
	_racine = racine
	# Le monde reste visible derrière : voile léger, plus sombre à gauche sous le menu.
	var voile := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(Charte.couleur("nuit"), 0.88))
	grad.set_color(1, Color(Charte.couleur("nuit"), 0.78))
	grad.add_point(0.38, Color(Charte.couleur("nuit"), 0.82))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 256
	gt.height = 4
	voile.texture = gt
	voile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	voile.stretch_mode = TextureRect.STRETCH_SCALE
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.add_child(voile)
	var p := PanelContainer.new()
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.custom_minimum_size = Vector2(340, 0)
	p.position = Vector2(56, -345)
	p.add_theme_stylebox_override("panel", Charte.cadre(Color(Charte.couleur("or"), 0.7), Color(Charte.couleur("pierre"), 0.98), 1, 14))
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
	_creer_pied(racine)
	get_tree().paused = true
	_premier.grab_focus.call_deferred()
	# L'équipe en 3D : une carte par héros, ajoutées une à une pour ne pas figer l'ouverture.
	_creer_equipe(racine, sc0)


# --- L'équipe en 3D ---

func _creer_equipe(racine: Control, sc0: Node) -> void:
	_equipe = HBoxContainer.new()
	_equipe.anchor_left = 0.0
	_equipe.anchor_right = 1.0
	_equipe.anchor_top = 0.1
	_equipe.anchor_bottom = 0.86
	_equipe.offset_left = 440
	_equipe.offset_right = -48
	_equipe.alignment = BoxContainer.ALIGNMENT_CENTER
	_equipe.add_theme_constant_override("separation", 14)
	_equipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.add_child(_equipe)
	var ids: Array = []
	for id in Partie.equipe_active():
		ids.append(str(id))
	for id in ids:
		if not is_inside_tree():
			return
		_carte_heros(str(id), sc0, ids.size())
		await get_tree().process_frame


func _carte_heros(id: String, sc0: Node, nb: int) -> void:
	var Voies = load("res://scripts/systeme/voies.gd")
	var Combattant = load("res://scripts/combat/combattant.gd")
	var Creature = load("res://scripts/creatures/creature.gd")
	var d: Dictionary = Voies.fiche(id)
	if d.is_empty():
		return
	var h = Combattant.creer(d)
	var els: Array = d.get("elements", ["neutre"])
	var el := str(els[0]) if not els.is_empty() else "neutre"
	var teinte: Color = Elements.couleur(el) if el != "neutre" else Charte.couleur("or")
	var carte := VBoxContainer.new()
	carte.add_theme_constant_override("separation", 0)
	carte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	carte.custom_minimum_size.x = 150
	if nb <= 2:
		carte.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		carte.custom_minimum_size.x = 250
	_equipe.add_child(carte)
	# Le portrait : le vrai modèle du héros, sa créature en petit dans le coin.
	var cadre := PanelContainer.new()
	var s := StyleBoxFlat.new()
	# Fond plein : on ne voit pas le hameau à travers la carte.
	s.bg_color = Color(Charte.couleur("pierre"), 0.97)
	s.border_color = Color(teinte, 0.55)
	s.border_width_top = 2
	s.set_corner_radius_all(4)
	s.corner_radius_bottom_left = 0
	s.corner_radius_bottom_right = 0
	cadre.add_theme_stylebox_override("panel", s)
	cadre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cadre.clip_contents = true
	carte.add_child(cadre)
	var p3 := Portrait3D.new()
	p3.poids_largeur = 0.55
	p3.recul = 1.2
	p3.remonter = 0.10
	cadre.add_child(p3)
	p3.montrer_heros(id)
	var cr: Dictionary = Partie.creature(id)
	var ligne_cr := ""
	if not cr.is_empty() and not Creature.animal(str(cr.get("animal", ""))).is_empty():
		var fc: Dictionary = Creature.fiche_combat(cr, id, Creature.animal(str(cr.animal)).get("rangee", "avant"))
		var cc = Combattant.creer(fc)
		# La créature dans un médaillon à part, en bas à droite du portrait.
		var coin := Control.new()
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cadre.add_child(coin)
		var med := PanelContainer.new()
		var sm := StyleBoxFlat.new()
		sm.bg_color = Color(Charte.couleur("nuit"), 0.98)
		sm.border_color = Color(Charte.couleur("cristal"), 0.6)
		sm.set_border_width_all(1)
		sm.set_corner_radius_all(4)
		med.add_theme_stylebox_override("panel", sm)
		med.clip_contents = true
		med.anchor_left = 1.0
		med.anchor_top = 1.0
		med.anchor_right = 1.0
		med.anchor_bottom = 1.0
		med.offset_left = -92
		med.offset_top = -80
		med.offset_right = -6
		med.offset_bottom = -6
		med.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coin.add_child(med)
		var pc := Portrait3D.new()
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.recul = 1.1
		pc.poids_largeur = 1.1
		med.add_child(pc)
		pc.montrer_creature(cc.modele if cc.modele != "" else cc.animal, hash(id), int(cc.stade))
		ligne_cr = "%s · niv. %d" % [Creature.nom(cr), int(cr.get("niveau", 1))]
	# Le bandeau : nom, niveau, PV, créature. Un clic ouvre la fiche du héros.
	var bandeau := Button.new()
	# Infobulle chiffrée : PV, rangée, stats principales et créature (calculée au survol).
	load("res://scripts/interface/infobulle.gd").dynamique(bandeau, func(): return _texte_bandeau(id))
	bandeau.focus_mode = Control.FOCUS_ALL
	bandeau.custom_minimum_size.y = 96 if ligne_cr != "" else 76
	var sb := Charte.cadre(Color(teinte, 0.5), Color(Charte.couleur("pierre"), 0.94), 1, 10)
	var sf := Charte.cadre(Charte.couleur("or"), Color(Charte.couleur("pierre_claire"), 0.97), 2, 10)
	bandeau.add_theme_stylebox_override("normal", sb)
	bandeau.add_theme_stylebox_override("hover", sf)
	bandeau.add_theme_stylebox_override("pressed", sf)
	bandeau.add_theme_stylebox_override("focus", sf)
	carte.add_child(bandeau)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 10
	v.offset_right = -10
	v.offset_top = 7
	v.offset_bottom = -7
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bandeau.add_child(v)
	var haut := HBoxContainer.new()
	haut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(haut)
	var nom := _petit(str(d.get("nom", id)), 18, Charte.couleur("ivoire"), "titre")
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nom.clip_text = true
	haut.add_child(nom)
	haut.add_child(_petit("Niv %d" % int(d.get("niveau", 1)), 14, Charte.couleur("or_pale"), "chiffres"))
	var mx := int(h.pv_max)
	var pv := Partie.pv_actuels(id, mx)
	var frac := float(pv) / float(maxi(1, mx))
	var fond := ColorRect.new()
	fond.color = Color(0.04, 0.06, 0.08, 0.95)
	fond.custom_minimum_size.y = 5
	fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(fond)
	var barre := ColorRect.new()
	barre.anchor_bottom = 1.0
	barre.anchor_right = frac
	barre.color = Charte.couleur("empire") if frac < 0.25 else (Charte.couleur("moral") if frac < 0.5 else teinte.lerp(Charte.couleur("ivoire"), 0.35))
	barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fond.add_child(barre)
	var al := Partie.alignement(id)
	var col_al := Charte.couleur("cristal") if al == "bon" else (Charte.couleur("empire") if al == "chaos" else Charte.couleur("brume"))
	var bas := HBoxContainer.new()
	bas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(bas)
	var t_pv := _petit("PV %d / %d" % [pv, mx], 13, Charte.couleur("brume"), "chiffres")
	t_pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bas.add_child(t_pv)
	bas.add_child(_petit({"bon": "Bon", "chaos": "Chaos"}.get(al, "Neutre"), 13, col_al, "texte"))
	if ligne_cr != "":
		var lc := _petit(ligne_cr, 13, Charte.couleur("cristal"), "texte")
		lc.clip_text = true
		v.add_child(lc)
	bandeau.focus_entered.connect(func(): Sons.jouer("ui_deplacer", 0.0))
	bandeau.mouse_entered.connect(func(): bandeau.grab_focus())
	if sc0 and sc0.has_method("ouvrir_equipe"):
		bandeau.pressed.connect(func():
			Sons.jouer("ui_valider", 0.0)
			fermer()
			var m = load("res://scripts/menu/menu_equipe.gd").new()
			m.onglet_depart = "Statistiques"
			m.selection_depart = id
			sc0.add_child(m))


## Texte de l'infobulle d'une carte de héros : tous les chiffres de la carte, plus les stats principales.
func _texte_bandeau(id: String) -> String:
	var Voies = load("res://scripts/systeme/voies.gd")
	var Combattant = load("res://scripts/combat/combattant.gd")
	var Creature = load("res://scripts/creatures/creature.gd")
	var d: Dictionary = Voies.fiche(id)
	if d.is_empty():
		return ""
	var h = Combattant.creer(d)
	var mx := int(h.pv_max)
	var pv := Partie.pv_actuels(id, mx)
	var t := "[b]%s[/b] · niveau %d\nPV %d / %d (%d %%)" % [str(d.get("nom", id)), int(d.get("niveau", 1)), pv, mx, int(round(100.0 * pv / maxi(1, mx)))]
	t += "\nAttaque %d · Défense %d · Magie %d · Résistance %d · Vitesse %d" % [int(h.stat("attaque")), int(h.stat("defense")), int(h.stat("magie")), int(h.stat("resistance")), int(h.stat("vitesse"))]
	t += "\nPrécision %d %% · Esquive %d %% · Critique %d %%" % [int(h.stat("precision")), int(h.stat("esquive")), int(h.stat("critique"))]
	var cr: Dictionary = Partie.creature(id)
	if not cr.is_empty() and not Creature.animal(str(cr.get("animal", ""))).is_empty():
		t += "\nCréature : %s · niveau %d" % [Creature.nom(cr), int(cr.get("niveau", 1))]
	t += "\n[color=#8fa3b5]Clic : ouvrir sa fiche (Équipe › Statistiques).[/color]"
	return t


func _petit(texte: String, taille: int, couleur: Color, police: String) -> Label:
	var l := Label.new()
	l.text = texte
	l.add_theme_font_override("font", Charte.police(police))
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## En bas à droite : où l'on est, depuis combien de temps on joue, ce qu'on a en poche.
func _creer_pied(racine: Control) -> void:
	var sc := get_tree().current_scene
	var lieu := str(sc.nom_lieu()) if sc and sc.has_method("nom_lieu") else ""
	var t := int(Partie.temps_jeu)
	var morceaux: Array = []
	if lieu != "":
		morceaux.append(lieu)
	morceaux.append("%d h %02d" % [t / 3600, (t / 60) % 60])
	morceaux.append("%d éclats" % Partie.argent)
	_pied = _petit("   ·   ".join(morceaux), 16, Charte.couleur("or_pale"), "titre")
	_pied.anchor_left = 1.0
	_pied.anchor_right = 1.0
	_pied.anchor_top = 1.0
	_pied.anchor_bottom = 1.0
	_pied.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_pied.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_pied.offset_right = -52
	_pied.offset_bottom = -34
	_pied.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	racine.add_child(_pied)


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
	_equipe.visible = false
	_pied.visible = false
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
	_equipe.visible = true
	_pied.visible = true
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
