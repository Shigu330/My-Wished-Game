extends "res://scripts/combat/arene_base.gd"
## Arène de combat, couche interface : écran de combat (maquette de la Charte), prévision, ordre des tours, petits outils d'interface.
## L'arène est découpée en couches qui s'étendent l'une l'autre (SUIVI P-47, audit A-12) :
## arene_base → arene_interface → arene_visuels → arene_gardiens → arene_regles → arene_menus → arene.
## Une couche n'appelle que ce qui est défini dans sa couche ou au-dessous. Les rares appels vers le
## haut passent par un « talon » vide, redéfini dans la couche du dessus (commentaire « Talon »).
## Ce fichier ne se charge pas seul : la scène et les tests chargent arene.gd.


# --- Déroulement ---

## Les n prochains tours, simulés sans rien changer (pour la barre du haut).
func _prevision_tours(n: int) -> Array:
	return moteur.prevision_tours(n)


# --- Fusion héros + créature (donnees/fusion.json) ---
# La jauge se remplit quand le héros ou sa créature frappe, est frappé ou soigne. Pleine, le héros
# fusionne au début de son tour (sans perdre le tour) : la créature se fond en lui pendant 3 actions.
# Le couple de rôles (Voie principale du héros + rôle de la créature) choisit la fusion.

func _cfg_fusion() -> Dictionary:
	return moteur.cfg_fusion()


func _creature_de(h):
	return moteur.creature_de(h)


# --- Menus ---

## Ligne de la liste d'actions : symbole (facultatif), texte coloré, valeur à droite (coût, raccourci…).
func _bouton(texte: String, couleur: Color, action: Callable, droite := "", element := "", peinte: Texture2D = null) -> Button:
	var b := Button.new()
	# Infobulle au survol : le calcul complet de la ligne (le même texte que la fiche, touche « carte »),
	# seulement quand la fiche n'est pas déjà ouverte à l'écran.
	load("res://scripts/interface/infobulle.gd").dynamique(b, func(): return "" if _fiche_panneau.visible else _fiche.text)
	b.custom_minimum_size.y = 30
	b.focus_mode = Control.FOCUS_ALL
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 10
	h.offset_right = -10
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	if peinte:
		# Icône peinte de la compétence (assets/ui/competences), dans un filet de la couleur de l'élément.
		var cadre := PanelContainer.new()
		cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cadre.add_theme_stylebox_override("panel", Charte.cadre(Color(couleur, 0.8), Charte.couleur("nuit"), 1, 0))
		var ip := TextureRect.new()
		ip.texture = peinte
		ip.custom_minimum_size = Vector2(22, 22)
		ip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ip.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cadre.add_child(ip)
		h.add_child(cadre)
	elif element != "":
		var ic := TextureRect.new()
		ic.texture = Icones.element(element, 18, couleur)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(ic)
	var l := _label(texte, 16, couleur)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	h.add_child(l)
	if droite != "":
		var d := _label(droite, 14, C_GRIS, "chiffres")
		d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(d)
	# Le texte du bouton reste lisible (tests, lecteurs d'écran), mais invisible : les labels le dessinent.
	b.text = texte
	b.clip_text = true
	for etat in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(etat, Color(0, 0, 0, 0))
	b.pressed.connect(func(): Sons.jouer("ui_valider", 0.0))
	b.pressed.connect(action)
	b.focus_entered.connect(func(): Sons.jouer("ui_deplacer", 0.0))
	# La souris donne aussi le focus : la prévision suit le survol comme au clavier.
	b.mouse_entered.connect(func(): b.grab_focus())
	b.focus_entered.connect(func(): l.add_theme_color_override("font_color", couleur.lightened(0.2)))
	b.focus_exited.connect(func(): l.add_theme_color_override("font_color", couleur))
	_menu.add_child(b)
	return b


func _couleur_comp(comp: Dictionary) -> Color:
	var e: String = comp.get("element", "neutre")
	return Elements.couleur(e) if e != "neutre" else Color(0.78, 0.76, 0.72)


func _focus_premier() -> void:
	if _menu.get_child_count() > 0:
		(_menu.get_child(0) as Button).grab_focus.call_deferred()


## Vitesse du combat : ×1, ×2 ou ×4 (option « combat_vitesse » ; l'ancienne « combat_x2 » vaut ×2).
func _vitesse() -> int:
	# « combat_x2 » reste maître (case du menu Options) : décochée, ×1 ; cochée, ×2 ou ×4.
	if not bool(Options.valeur("combat_x2", false)):
		return 1
	return 4 if int(Options.valeur("combat_vitesse", 2)) == 4 else 2


func _vider_menu() -> void:
	if _apercu_panneau:
		_apercu_panneau.visible = false
	_retour = Callable()
	_c_au_menu = null
	_titre_menu.text = ""
	for enfant in _menu.get_children():
		_menu.remove_child(enfant)
		enfant.queue_free()


# --- Fiches (stats complètes) ---

## Texte du calcul complet. Pendant un tour, il ne s'affiche que si le joueur l'ouvre (touche « carte ») ;
## « forcer » l'affiche toujours (inspection, fin de combat).
func _montrer_fiche(texte: String, forcer := false) -> void:
	_fiche.text = texte
	_fiche_panneau.visible = _details or forcer or _fini


# --- Interface (maquette « Écran de combat » de la Charte du Reliquaire) ---
#
# En haut : le lieu et le tour à gauche, les 8 prochains tours au centre, la fiche de la cible
# à droite (multiplicateurs par élément), puis les autres ennemis.
# En bas : la liste d'actions à gauche (couleur de l'élément) avec la prévision au-dessus,
# le journal au centre, l'équipe à droite. La touche « carte » (Tab) ouvre le calcul complet.

func _theme() -> Theme:
	var th := Charte.theme()
	th.default_font = Charte.police("texte")
	th.default_font_size = 16
	th.set_stylebox("panel", "PanelContainer", Charte.cadre(C_OR, C_FOND, 1, 12))
	var vide := StyleBoxEmpty.new()
	var ligne := StyleBoxFlat.new()
	ligne.bg_color = Color(C_ALLIE, 0.0)
	ligne.content_margin_left = 10
	ligne.content_margin_right = 10
	ligne.content_margin_top = 5
	ligne.content_margin_bottom = 5
	th.set_stylebox("normal", "Button", ligne)
	var on := ligne.duplicate() as StyleBoxFlat
	on.bg_color = Color(C_ALLIE, 0.16)
	on.border_width_left = 3
	on.border_color = C_ALLIE
	th.set_stylebox("focus", "Button", on)
	th.set_stylebox("hover", "Button", on)
	th.set_stylebox("pressed", "Button", on)
	th.set_stylebox("disabled", "Button", vide)
	th.set_color("font_color", "Button", C_GRIS)
	th.set_color("font_focus_color", "Button", C_TEXTE)
	th.set_color("font_hover_color", "Button", C_TEXTE)
	th.set_color("font_color", "Label", C_TEXTE)
	th.set_constant("outline_size", "Label", 0)
	th.set_color("default_color", "RichTextLabel", C_TEXTE)
	th.set_font("normal_font", "RichTextLabel", Charte.police("texte"))
	th.set_font("bold_font", "RichTextLabel", Charte.police("chiffres"))
	th.set_font_size("normal_font_size", "RichTextLabel", 15)
	th.set_font_size("bold_font_size", "RichTextLabel", 15)
	var fond_barre := StyleBoxFlat.new()
	fond_barre.bg_color = Color("0b1015")
	fond_barre.border_color = Color("2b3744")
	fond_barre.set_border_width_all(1)
	fond_barre.set_corner_radius_all(4)
	th.set_stylebox("background", "ProgressBar", fond_barre)
	return th


func _label(texte: String, taille: int, couleur: Color, police := "texte") -> Label:
	var l := Label.new()
	l.text = texte
	l.add_theme_font_override("font", Charte.police(police))
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Petit titre en capitales espacées (« ORDRE », « JOURNAL »).
func _etiquette(texte: String) -> Label:
	var l := _label(texte.to_upper(), 12, C_GRIS, "chiffres")
	l.add_theme_constant_override("outline_size", 0)
	return l


func _barre(hauteur: float, couleur: Color) -> Array:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size.y = hauteur
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r := StyleBoxFlat.new()
	r.bg_color = couleur
	r.set_corner_radius_all(4)
	b.add_theme_stylebox_override("fill", r)
	return [b, r]


func _couleur_pv(ratio: float) -> Color:
	return Color("e4f0ea") if ratio > 0.5 else (Color("eeb55b") if ratio > 0.25 else Color("d9555c"))


## Pastille : symbole d'élément (ou rien) et texte, sur fond sombre de sa couleur.
func _pastille(texte: String, couleur: Color, element := "") -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = couleur.darkened(0.78)
	s.border_color = Color(couleur, 0.45)
	s.set_border_width_all(1)
	s.set_corner_radius_all(4)
	s.content_margin_left = 6
	s.content_margin_right = 7
	s.content_margin_top = 1
	s.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	p.add_child(h)
	if element != "":
		var ic := TextureRect.new()
		ic.texture = Icones.element(element, 14, couleur)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		h.add_child(ic)
	h.add_child(_label(texte, 13, couleur, "chiffres"))
	return p


func _creer_interface() -> void:
	var calque := CanvasLayer.new()
	add_child(calque)
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.theme = _theme()
	calque.add_child(racine)

	# Lieu et tour, en haut à gauche.
	var zone := PanelContainer.new()
	zone.position = Vector2(16, 16)
	zone.add_theme_stylebox_override("panel", Charte.cadre(C_OR, C_FOND, 1, 10))
	racine.add_child(zone)
	var zc := VBoxContainer.new()
	zc.add_theme_constant_override("separation", 0)
	zone.add_child(zc)
	var lieu := Etages.nom_lieu(Partie.combat_retour_zone, Partie.combat_retour_position, Partie.NOMS_ZONES)
	zc.add_child(_label(lieu if lieu != "?" else "Arène", 20, C_TEXTE, "titre"))
	_zone_info = _label("", 13, C_GRIS)
	zc.add_child(_zone_info)

	# Ordre des tours, en haut au centre.
	var haut := PanelContainer.new()
	haut.add_theme_stylebox_override("panel", Charte.cadre(C_OR, C_FOND, 1, 8))
	haut.set_anchors_preset(Control.PRESET_CENTER_TOP)
	haut.grow_horizontal = Control.GROW_DIRECTION_BOTH
	haut.offset_top = 14.0
	racine.add_child(haut)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 8)
	ligne.alignment = BoxContainer.ALIGNMENT_CENTER
	haut.add_child(ligne)
	var titre := _etiquette("Ordre")
	_ordre_titre = titre
	titre.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ligne.add_child(titre)
	_ordre_box = HBoxContainer.new()
	_ordre_box.add_theme_constant_override("separation", 6)
	_ordre_box.alignment = BoxContainer.ALIGNMENT_CENTER
	ligne.add_child(_ordre_box)

	# Fiche de la cible, en haut à droite, puis les autres ennemis.
	var colonne_droite := VBoxContainer.new()
	colonne_droite.anchor_left = 1.0
	colonne_droite.anchor_right = 1.0
	colonne_droite.offset_left = -336.0
	colonne_droite.offset_right = -16.0
	colonne_droite.offset_top = 86.0
	# S'arrête au-dessus du bandeau de l'équipe : plus rien ne se recouvre.
	colonne_droite.anchor_bottom = 1.0
	colonne_droite.offset_bottom = -(HAUTEUR_BANDEAU + 28.0)
	colonne_droite.add_theme_constant_override("separation", 6)
	colonne_droite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.add_child(colonne_droite)
	_creer_fiche_cible(colonne_droite)
	var ennemis := PanelContainer.new()
	ennemis.add_theme_stylebox_override("panel", Charte.cadre(Color(C_ENNEMI, 0.55), C_FOND, 1, 8))
	ennemis.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	colonne_droite.add_child(ennemis)
	var defil_ennemis := ScrollContainer.new()
	defil_ennemis.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defil_ennemis.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	defil_ennemis.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ennemis.add_child(defil_ennemis)
	var liste_ennemis := VBoxContainer.new()
	liste_ennemis.add_theme_constant_override("separation", 4)
	liste_ennemis.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defil_ennemis.add_child(liste_ennemis)
	# La liste prend sa taille, sans dépasser la place laissée sous la fiche de la cible.
	liste_ennemis.resized.connect(func():
		var place := colonne_droite.size.y - _cible_panneau.size.y - 30.0
		defil_ennemis.custom_minimum_size.y = clampf(liste_ennemis.size.y, 0.0, maxf(place, 60.0)))
	_liste_ennemis = liste_ennemis

	# Équipe : un bandeau en bas, une colonne par héros (sa créature dessous), à droite du menu d'actions.
	var equipe := PanelContainer.new()
	equipe.add_theme_stylebox_override("panel", Charte.cadre(C_OR, C_FOND, 1, 8))
	equipe.anchor_right = 1.0
	equipe.anchor_top = 1.0
	equipe.anchor_bottom = 1.0
	equipe.offset_left = 372.0
	equipe.offset_right = -16.0
	equipe.offset_top = -(HAUTEUR_BANDEAU + 16.0)
	equipe.offset_bottom = -16.0
	racine.add_child(equipe)
	var colonnes := HBoxContainer.new()
	colonnes.add_theme_constant_override("separation", 8)
	equipe.add_child(colonnes)
	var places := {}
	for c in combattants:
		if c.camp == "heros" and not c.creature:
			var col := VBoxContainer.new()
			col.add_theme_constant_override("separation", 4)
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			colonnes.add_child(col)
			col.add_child(_creer_membre(c))
			places[c] = true
			var cr = _creature_de(c)
			if cr != null:
				col.add_child(_creer_membre(cr))
				places[cr] = true
	for c in combattants:
		if c.camp == "heros" and not places.has(c):
			var col := VBoxContainer.new()
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			colonnes.add_child(col)
			col.add_child(_creer_membre(c))
		elif c.camp != "heros":
			liste_ennemis.add_child(_creer_ligne_ennemi(c))

	# Journal : les deux dernières actions, en bandeau sous l'ordre des tours.
	var jp := PanelContainer.new()
	var js := Charte.cadre(Color(0, 0, 0, 0), Color(C_FOND, 0.78), 0, 6)
	js.content_margin_left = 14
	js.content_margin_right = 14
	jp.add_theme_stylebox_override("panel", js)
	jp.anchor_left = 0.5
	jp.anchor_right = 0.5
	jp.offset_left = -300.0
	jp.offset_right = 300.0
	jp.offset_top = 76.0
	jp.offset_bottom = 132.0
	jp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.add_child(jp)
	_journal = RichTextLabel.new()
	_journal.bbcode_enabled = true
	_journal.scroll_active = false
	_journal.fit_content = true
	_journal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_journal.add_theme_color_override("default_color", C_GRIS)
	_journal.add_theme_font_size_override("normal_font_size", 14)
	_journal.add_theme_font_size_override("bold_font_size", 14)
	jp.add_child(_journal)

	# Liste d'actions, en bas à gauche.
	var menu := PanelContainer.new()
	menu.add_theme_stylebox_override("panel", Charte.cadre(C_ALLIE, C_FOND, 1, 10))
	menu.anchor_top = 1.0
	menu.anchor_bottom = 1.0
	menu.offset_left = 16.0
	menu.offset_right = 356.0
	menu.offset_top = -296.0
	menu.offset_bottom = -16.0
	racine.add_child(menu)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 6)
	menu.add_child(colonne)
	_titre_menu = _label("", 16, C_OR_PALE, "titre_sc")
	_titre_menu.clip_text = true
	colonne.add_child(_titre_menu)
	var defil := ScrollContainer.new()
	defil.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defil.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defil.follow_focus = true
	colonne.add_child(defil)
	_menu = VBoxContainer.new()
	_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu.add_theme_constant_override("separation", 2)
	defil.add_child(_menu)
	_aide = _label("", 11, C_GRIS)
	_aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	colonne.add_child(_aide)
	_maj_aide()

	# Prévision, au-dessus de la liste.
	_apercu_panneau = PanelContainer.new()
	_apercu_style = Charte.cadre(C_ALLIE, C_FOND, 1, 10)
	_apercu_panneau.add_theme_stylebox_override("panel", _apercu_style)
	_apercu_panneau.anchor_top = 1.0
	_apercu_panneau.anchor_bottom = 1.0
	_apercu_panneau.offset_left = 16.0
	_apercu_panneau.offset_right = 356.0
	_apercu_panneau.offset_bottom = -306.0
	_apercu_panneau.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_apercu_panneau.visible = false
	racine.add_child(_apercu_panneau)
	var ac := VBoxContainer.new()
	ac.add_theme_constant_override("separation", 4)
	_apercu_panneau.add_child(ac)
	var at := HBoxContainer.new()
	at.add_theme_constant_override("separation", 6)
	ac.add_child(at)
	_apercu_icone = TextureRect.new()
	_apercu_icone.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	at.add_child(_apercu_icone)
	_apercu_titre = _label("", 18, C_TEXTE, "titre")
	_apercu_titre.clip_text = true
	_apercu_titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	at.add_child(_apercu_titre)
	_apercu_lignes = GridContainer.new()
	_apercu_lignes.columns = 3
	_apercu_lignes.add_theme_constant_override("h_separation", 12)
	_apercu_lignes.add_theme_constant_override("v_separation", 1)
	ac.add_child(_apercu_lignes)
	_apercu_desc = RichTextLabel.new()
	_apercu_desc.bbcode_enabled = true
	_apercu_desc.fit_content = true
	_apercu_desc.scroll_active = false
	_apercu_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apercu_desc.add_theme_color_override("default_color", C_GRIS)
	_apercu_desc.add_theme_font_size_override("normal_font_size", 13)
	ac.add_child(_apercu_desc)

	# Calcul complet (touche « carte »), et fiches de fin de combat.
	_fiche_panneau = PanelContainer.new()
	_fiche_panneau.add_theme_stylebox_override("panel", Charte.cadre(C_OR, Color(C_FOND, 0.97), 1, 14))
	_fiche_panneau.anchor_left = 0.5
	_fiche_panneau.anchor_right = 0.5
	_fiche_panneau.offset_left = -270.0
	_fiche_panneau.offset_right = 270.0
	_fiche_panneau.offset_top = 92.0
	_fiche_panneau.offset_bottom = 484.0
	_fiche_panneau.visible = false
	racine.add_child(_fiche_panneau)
	_fiche = RichTextLabel.new()
	_fiche.bbcode_enabled = true
	_fiche.scroll_active = true
	_fiche.mouse_filter = Control.MOUSE_FILTER_PASS
	_fiche_panneau.add_child(_fiche)

	_banniere = Label.new()
	_banniere.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banniere.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banniere.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banniere.add_theme_font_override("font", Charte.police("titre"))
	_banniere.add_theme_font_size_override("font_size", 84)
	_banniere.add_theme_color_override("font_outline_color", Color("0d1218"))
	_banniere.add_theme_constant_override("outline_size", 16)
	_banniere.visible = false
	racine.add_child(_banniere)


func _maj_aide() -> void:
	if _aide:
		_aide.text = "Entrée : valider · Échap / clic droit : retour · %s : se défendre · %s : passer · %s : répéter le tour · %s : calcul complet · %s : vitesse ×%d · %s : auto %s" % [
			Controles.touche("se_defendre"), Controles.touche("passer"), Controles.touche("repeter_tour"), Controles.touche("carte"),
			Controles.touche("vitesse_combat"), _vitesse(), Controles.touche("combat_auto"), "interdit" if _auto_interdit_ici() else ("oui" if _auto else "non")]


func _creer_fiche_cible(parent: Control) -> void:
	_cible_panneau = PanelContainer.new()
	_cible_style = Charte.cadre(C_ENNEMI, C_FOND, 1, 12)
	_cible_panneau.add_theme_stylebox_override("panel", _cible_style)
	_cible_panneau.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_cible_panneau)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	_cible_panneau.add_child(v)
	var t := HBoxContainer.new()
	v.add_child(t)
	_cible_nom = _label("", 19, C_TEXTE, "titre")
	_cible_nom.clip_text = true
	_cible_nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_child(_cible_nom)
	_cible_niv = _label("", 14, C_GRIS, "chiffres")
	t.add_child(_cible_niv)
	_cible_pastilles = HFlowContainer.new()
	_cible_pastilles.add_theme_constant_override("h_separation", 5)
	_cible_pastilles.add_theme_constant_override("v_separation", 4)
	v.add_child(_cible_pastilles)
	var l := HBoxContainer.new()
	v.add_child(l)
	var lpv := _etiquette("PV")
	lpv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_child(lpv)
	_cible_pv = _label("", 14, C_TEXTE, "chiffres")
	l.add_child(_cible_pv)
	var b := _barre(9, Color("e4f0ea"))
	_cible_barre = b[0]
	_cible_barre_style = b[1]
	v.add_child(_cible_barre)
	_cible_alterations = HFlowContainer.new()
	_cible_alterations.add_theme_constant_override("h_separation", 3)
	_cible_alterations.add_theme_constant_override("v_separation", 3)
	v.add_child(_cible_alterations)
	_cible_res = HFlowContainer.new()
	_cible_res.add_theme_constant_override("h_separation", 5)
	_cible_res.add_theme_constant_override("v_separation", 4)
	v.add_child(_cible_res)


## Montre un combattant dans la fiche de cible : élément, moral, PV et ce que chaque élément lui fait.
func _maj_cible(c) -> void:
	if c == null or not c.vivant():
		c = null
		for x in combattants:
			if x.camp == "ennemis" and x.vivant():
				c = x
				break
	_cible_actuelle = c
	for x in combattants:
		if x.etiquette:
			_maj_etiquette_3d(x)
	_cible_panneau.visible = c != null
	if c == null:
		return
	var ennemi: bool = c.camp == "ennemis"
	_cible_style.border_color = C_ENNEMI if ennemi else C_ALLIE
	_cible_nom.text = c.nom
	_cible_niv.text = "Niv %d" % c.niveau
	for x in _cible_pastilles.get_children():
		x.queue_free()
	for e in c.elements:
		_cible_pastilles.add_child(_pastille(Elements.nom(e), Elements.couleur(e).lightened(0.15), e))
	var em: String = c.etat_moral()
	_cible_pastilles.add_child(_pastille("%s · Moral %d" % [_texte_moral(em).capitalize(), int(round(c.moral))],
		C_MORAL if em == "normal" else C_DEBUFF))
	_cible_pv.text = "%d / %d" % [c.pv, c.pv_max]
	_cible_barre.max_value = c.pv_max
	_cible_barre.value = c.pv
	_cible_barre_style.bg_color = _couleur_pv(float(c.pv) / float(c.pv_max))
	_maj_alterations(_cible_alterations, c, 28)
	for x in _cible_res.get_children():
		x.queue_free()
	var rien := true
	for e in Elements.NOMS:
		if e == "neutre":
			continue
		var m := Elements.multiplicateur(e, c.elements)
		if is_equal_approx(m, 1.0):
			continue
		rien = false
		var txt := "soigne" if m < 0.0 else ("×%s" % _virgule(m))
		_cible_res.add_child(_pastille(txt, Elements.couleur(e).lightened(0.15), e))
	if rien:
		_cible_res.add_child(_label("Aucun élément ne lui fait plus ou moins de dégâts.", 12, C_GRIS))


func _virgule(x: float) -> String:
	var t := ("%.2f" % x).rstrip("0").rstrip(".")
	return t.replace(".", ",")


func _creer_ligne_ennemi(c) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	v.add_child(h)
	var ic := TextureRect.new()
	ic.texture = Icones.element(c.element_principal(), 14, Elements.couleur(c.element_principal()))
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	h.add_child(ic)
	var nom := _label(c.nom, 14, C_TEXTE)
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nom.clip_text = true
	h.add_child(nom)
	# Altérations : une icône par effet, le chiffre dessus, tout le détail au survol.
	var effets := HBoxContainer.new()
	effets.add_theme_constant_override("separation", 2)
	effets.alignment = BoxContainer.ALIGNMENT_END
	h.add_child(effets)
	var pv := _label("", 13, C_GRIS, "chiffres")
	h.add_child(pv)
	var b := _barre(5, Color("e4f0ea"))
	b[0].max_value = c.pv_max
	v.add_child(b[0])
	var style := StyleBoxFlat.new()
	_cartes[c] = {"panneau": v, "style": style, "barre": b[0], "remplissage": b[1], "pv": pv, "effets": effets, "ennemi": true}
	return v


## Carte compacte d'un membre de l'équipe (bandeau du bas) : nom, élément, PV, Moral, fusion, effets.
func _creer_membre(c) -> Control:
	var p := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(C_ALLIE, 0.0)
	style.content_margin_left = 8
	style.content_margin_right = 6
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", style)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	p.add_child(v)
	var el: String = c.element_principal()
	var haut := HBoxContainer.new()
	haut.add_theme_constant_override("separation", 5)
	v.add_child(haut)
	var ic := TextureRect.new()
	ic.texture = Icones.element(el, 12 if c.creature else 14, Elements.couleur(el))
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	haut.add_child(ic)
	var nom := _label(c.nom, 13 if c.creature else 15, C_TEXTE if not c.creature else C_GRIS)
	nom.clip_text = true
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nom.tooltip_text = "%s · %s" % ["Créature niv %d" % c.niveau if c.creature else ("Rangée avant" if c.rangee == "avant" else "Rangée arrière"), Elements.nom(el)]
	haut.add_child(nom)
	var pv := _label("", 13 if not c.creature else 12, C_TEXTE, "chiffres")
	haut.add_child(pv)
	var b := _barre(5 if not c.creature else 3, Color("e4f0ea"))
	b[0].max_value = c.pv_max
	v.add_child(b[0])
	# Moral (et fusion) : une ligne fine sous les PV.
	var bas := HBoxContainer.new()
	bas.add_theme_constant_override("separation", 6)
	v.add_child(bas)
	var mo := _label("", 11, C_MORAL, "chiffres")
	mo.custom_minimum_size.x = 62
	bas.add_child(mo)
	var bm := _barre(3, C_MORAL)
	bm[0].max_value = 100
	bm[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bm[0].size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bas.add_child(bm[0])
	var bf: Array = []
	var fo: Label = null
	if not c.creature and c.camp == "heros" and not c.allie and not c.invocation and _creature_de(c) != null:
		var fl := HBoxContainer.new()
		fl.add_theme_constant_override("separation", 6)
		v.add_child(fl)
		fo = _label("", 11, C_FUSION, "chiffres")
		fo.custom_minimum_size.x = 62
		fl.add_child(fo)
		bf = _barre(3, C_FUSION)
		bf[0].max_value = float(_cfg_fusion().get("max", 100))
		bf[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bf[0].size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fl.add_child(bf[0])
	# Altérations : une icône par effet, le chiffre dessus, tout le détail au survol (sur la ligne du nom).
	var effets := HBoxContainer.new()
	effets.add_theme_constant_override("separation", 3)
	haut.add_child(effets)
	haut.move_child(effets, haut.get_child_count() - 2)
	_cartes[c] = {"panneau": p, "style": style, "barre": b[0], "remplissage": b[1], "pv": pv, "effets": effets,
		"moral": bm[0], "moral_txt": mo}
	if fo:
		_cartes[c].fusion = bf[0]
		_cartes[c].fusion_txt = fo
	return p


## Refait les icônes d'altérations d'une carte, seulement si quelque chose a changé.
func _maj_alterations(boite: Container, c, taille: int) -> void:
	var moral: String = c.etat_moral() if c.vivant() else "normal"
	var sig := Alterations.signature(c.effets, moral)
	if str(boite.get_meta("signature", "#")) == sig:
		return
	boite.set_meta("signature", sig)
	for x in boite.get_children():
		x.queue_free()
	for g in Alterations.groupes(c.effets, moral):
		boite.add_child(Alterations.case(g, taille))
	boite.visible = boite.get_child_count() > 0 or boite is HBoxContainer


## Les mêmes icônes au-dessus du nom flottant (combattant actif et cible), avec leur chiffre :
## la rangée 2D est dessinée dans un petit SubViewport affiché par un Sprite3D tourné vers la caméra.
func _maj_alterations_3d(c) -> void:
	if c.noeud == null or c.etiquette == null:
		return
	var moral: String = c.etat_moral() if c.vivant() else "normal"
	var sig := Alterations.signature(c.effets, moral)
	var sp: Sprite3D = c.etiquette.get_node_or_null("Alterations")
	if sp != null and str(sp.get_meta("signature", "#")) == sig:
		return
	if sp == null:
		var vp := SubViewport.new()
		vp.name = "Vue"
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.gui_disable_input = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		sp = Sprite3D.new()
		sp.name = "Alterations"
		sp.add_child(vp)
		sp.texture = vp.get_texture()
		sp.pixel_size = 0.0075
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.no_depth_test = true
		sp.render_priority = 2
		sp.offset = Vector2(0, 0)
		sp.position.y = 0.36
		c.etiquette.add_child(sp)
	sp.set_meta("signature", sig)
	var vue: SubViewport = sp.get_node("Vue")
	for x in vue.get_children():
		x.free()
	var gs := Alterations.groupes(c.effets, moral)
	sp.visible = not gs.is_empty()
	if gs.is_empty():
		return
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	for g in gs:
		h.add_child(Alterations.case(g, 40))
	vue.add_child(h)
	vue.size = Vector2i(gs.size() * 44 + 8, 52)
	h.position = Vector2(4, 6)
	vue.render_target_update_mode = SubViewport.UPDATE_ONCE


## Étiquette 3D d'un combattant. Un ennemi montre toujours son nom et son niveau (SUIVI P-171) : en grand
## quand il agit ou qu'il est visé, plus petit sinon. Un allié : seulement quand il agit ou qu'il est visé
## (à huit, les noms se chevauchaient).
func _maj_etiquette_3d(c) -> void:
	var focal: bool = c == _actif or c == _cible_actuelle
	if c.camp == "ennemis":
		# Même couleur et même marque d'écart de niveau que dans le monde (P-171, règle au Codex).
		var Etiq = load("res://scripts/monde/etiquettes_monstres.gd")
		var palier: String = load("res://scripts/combat/rencontres.gd").palier_ecart(int(c.niveau)) if int(c.niveau) > 0 else "egal"
		c.etiquette.text = (Etiq.MARQUES[palier] + "%s · Niv %d" % [c.nom, int(c.niveau)]) if int(c.niveau) > 0 else c.nom
		c.etiquette.visible = c.vivant()
		# Taille fixe à l'écran (P-171, vu le 03/12 : au fond de l'arène, « Sanglier · Niv 23 » faisait 9 px) :
		# au moins la taille des noms des alliés, quel que soit l'éloignement, contour sombre épais sur le sable clair.
		c.etiquette.fixed_size = true
		c.etiquette.pixel_size = Etiq.PIXEL_COMBAT
		c.etiquette.font_size = 36 if focal else 30
		c.etiquette.outline_size = 14
		c.etiquette.outline_modulate = Color(0.05, 0.05, 0.07, 0.95)
		c.etiquette.modulate = Etiq.COULEURS[palier]
	else:
		c.etiquette.text = c.nom
		c.etiquette.visible = c.vivant() and focal
		c.etiquette.font_size = 36


func _maj_interface() -> void:
	for c in combattants:
		# Étiquette 3D : nom, PV, effets.
		if c.etiquette:
			_maj_etiquette_3d(c)
			_maj_alterations_3d(c)
		var carte: Dictionary = _cartes.get(c, {})
		if carte.is_empty():
			continue
		var ratio := float(c.pv) / float(c.pv_max)
		var barre: ProgressBar = carte.barre
		create_tween().tween_property(barre, "value", float(c.pv), 0.25)
		(carte.remplissage as StyleBoxFlat).bg_color = _couleur_pv(ratio)
		(carte.pv as Label).text = "%d / %d" % [c.pv, c.pv_max]
		if carte.has("moral"):
			(carte.moral as ProgressBar).value = c.moral
			(carte.moral_txt as Label).text = ("Moral %d" if not carte.get("ennemi", false) and (carte.moral_txt as Label).custom_minimum_size.x > 40 else "%d") % int(round(c.moral))
		if carte.has("fusion"):
			var fu: float = float(_jauge_fusion.get(str(c.id), 0.0))
			var en_fusion := _fusions.has(str(c.id))
			(carte.fusion as ProgressBar).value = (carte.fusion as ProgressBar).max_value if en_fusion else fu
			(carte.fusion_txt as Label).text = str(_fusions[str(c.id)].nom) if en_fusion else ("Fusion prête" if fu >= (carte.fusion as ProgressBar).max_value else "Fusion %d %%" % int(fu))
		_maj_alterations(carte.effets, c, 20 if carte.get("ennemi", false) else (18 if c.creature else 22))
		var style: StyleBoxFlat = carte.style
		var actif: bool = c == _actif and not _fini
		style.bg_color = Color(C_ALLIE, 0.12 if actif else 0.0)
		style.border_width_left = 3 if actif else 0
		style.border_color = C_ALLIE
		(carte.panneau as Control).modulate = Color(1, 1, 1, 1.0 if c.vivant() else 0.4)
	if _zone_info:
		var groupe: String = Donnees.entree("groupes", "groupes", Partie.combat_groupe).get("nom", "Rencontre")
		_zone_info.text = "%s · tour %d" % [groupe, maxi(_nb_tours, 1)]
	if _cible_panneau:
		_maj_cible(_cible_actuelle)


func _texte_moral(etat: String) -> String:
	return {"normal": "serein", "ebranle": "Ébranlé", "panique": "Panique"}.get(etat, etat)


func _shader_rond() -> Shader:
	if _rond == null:
		_rond = Shader.new()
		_rond.code = "shader_type canvas_item;\nvoid fragment() { vec4 c = texture(TEXTURE, UV); float d = distance(UV, vec2(0.5)); c.a *= 1.0 - smoothstep(0.47, 0.5, d); COLOR = c; }"
	return _rond


## Le visage d'un humanoïde pour sa miniature : [point visé, recul de la caméra].
## Par l'os « Head » du squelette quand il existe (P-207, 04/12 : l'épée et le bouclier d'Aren, encore pendus
## au repos, étiraient sa boîte de -0,46 à 1,85 m ; « 85 % de la boîte » tombait au-dessus de la tête, et le
## jeton ne montrait qu'un bout d'épaule). Sans squelette : le haut de la boîte, comme avant.
static func cadrage_visage(modele: Node3D, b: AABB) -> Array:
	for s in modele.find_children("*", "Skeleton3D", true, false):
		var sq := s as Skeleton3D
		var i := sq.find_bone("Head")
		if i < 0:
			continue
		var os := sq.global_transform * sq.get_bone_global_pose(i).origin
		var hauteur := maxf(os.y - modele.global_position.y, 0.3)
		# L'os part de la nuque : le milieu du visage est un peu au-dessus.
		return [os + Vector3.UP * hauteur * 0.06, maxf(hauteur * 0.42, 0.4)]
	var haut := b.size.y
	return [Vector3(b.get_center().x, b.position.y + haut * 0.85, b.get_center().z), maxf(haut * 0.36, 0.4)]


## Une miniature par combattant, prise sur son propre modèle 3D (le visage d'un humain, la bête de trois quarts).
func _generer_miniatures(liste: Array = []) -> void:
	if Partie.simulation or DisplayServer.get_name() == "headless":
		return
	var vues: Array = []
	for c in (combattants if liste.is_empty() else liste):
		if c.noeud == null or not c.noeud.has_meta("modele"):
			continue
		var source: Node3D = c.noeud.get_meta("modele")
		var vp := SubViewport.new()
		vp.size = Vector2i(96, 96)
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var monde := Node3D.new()
		vp.add_child(monde)
		var copie := source.duplicate() as Node3D
		copie.position = Vector3.ZERO  # garde son orientation : il regarde le centre de l'arène
		var orn := copie.get_node_or_null("Evolution")
		if orn:
			copie.remove_child(orn)
			orn.free()
		for x in copie.find_children("*", "", true, false):
			if x is CPUParticles3D or x is Light3D or x is Label3D or (x is MeshInstance3D and x.mesh is TorusMesh):
				x.get_parent().remove_child(x)
				x.free()
		monde.add_child(copie)
		var anims := Personnages.animations_de(copie) if not c.noeud.has_meta("bete") else null
		if anims and anims.has_animation("Idle"):
			anims.play("Idle")
			anims.seek(0.4, true)
		var l1 := DirectionalLight3D.new()
		l1.rotation_degrees = Vector3(-30.0, 25.0, 0.0)
		monde.add_child(l1)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.75, 0.72, 0.8)
		env.environment.background_mode = Environment.BG_CLEAR_COLOR
		monde.add_child(env)
		var cam := Camera3D.new()
		monde.add_child(cam)
		var b := Modeles.englobant(copie)
		var haut := b.size.y
		# Il regarde vers le centre de l'arène : la caméra se place devant lui.
		var devant := Vector3(-signf(c.noeud.position.x), 0.0, 0.0)
		if devant == Vector3.ZERO:
			devant = Vector3.FORWARD
		var cote := devant.cross(Vector3.UP)
		if c.noeud.has_meta("bete"):
			# La tête de la bête est devant, en haut : on la prend de trois quarts.
			var long := maxf(b.size.x, b.size.z)
			var centre := b.get_center() + Vector3(0.0, b.size.y * 0.15, 0.0) + devant * long * 0.25
			var r := maxf(b.size.length() * 0.42, 0.25)
			cam.position = centre + devant * r * 0.85 + cote * r * 0.55 + Vector3.UP * r * 0.25
			cam.look_at(centre)
		else:
			var visage := cadrage_visage(copie, b)
			cam.position = visage[0] + devant * float(visage[1])
			cam.look_at(visage[0])
			cam.fov = 40.0
		vues.append([c, vp])
	if vues.is_empty():
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for v in vues:
		var img: Image = v[1].get_texture().get_image()
		_miniatures[v[0]] = ImageTexture.create_from_image(img)
		v[1].queue_free()
	if _actif and liste.is_empty():
		_nb_tours -= 1
		if _actif.camp == "ennemis" and not _actif.gardien.is_empty():
			_echo_tours -= 1
		_maj_ordre(_actif)


func _initiales(c) -> String:
	var nom: String = c.nom
	var suffixe := ""
	if nom.length() > 2 and nom[nom.length() - 2] == " " and nom[nom.length() - 1] == nom[nom.length() - 1].to_upper():
		suffixe = nom[nom.length() - 1]
		nom = nom.left(nom.length() - 2)
	var t := nom.left(2) if c.creature else nom.left(1)
	return t + suffixe


func _apercu_ordre(c, comp: Dictionary) -> void:
	var delta := float(comp.get("jauge_lanceur", 0.0))
	if comp.get("lourde", false):
		delta -= 300.0 * (1.0 - clampf(float(c.speciaux.get("lourde_reduite", 0.0)), 0.0, 1.0))
	if is_zero_approx(delta) or c != _actif:
		_fin_apercu_ordre()
		return
	var garde: float = c.jauge
	c.jauge = delta
	_dessiner_ordre(_actif)
	c.jauge = garde
	_ordre_apercu = true
	if _ordre_titre:
		_ordre_titre.text = "SI %s" % str(comp.get("nom", "")).to_upper()
		_ordre_titre.add_theme_color_override("font_color", C_OR)


func _fin_apercu_ordre() -> void:
	if not _ordre_apercu:
		return
	_ordre_apercu = false
	if _ordre_titre:
		_ordre_titre.text = "ORDRE"
		_ordre_titre.remove_theme_color_override("font_color")
	if _actif:
		_dessiner_ordre(_actif)


## État montré par la ligne d'aide (auto, auto interdit, vitesse) : P-33.
var _aide_etat := ""


func _process(_delta: float) -> void:
	# Le survol a quitté les compétences : la barre reprend l'ordre réel.
	if _ordre_apercu and _apercu_panneau and not _apercu_panneau.visible:
		_fin_apercu_ordre()
	# P-33 : l'aide suit l'état réel, même quand l'auto change sans la touche (arrêt faute de progrès,
	# gardien arrivé en cours de combat, outil qui le force) ; on ne réécrit le texte que s'il change.
	var etat := "%s|%s|%d" % [str(_auto), str(_auto_interdit_ici()), _vitesse()]
	if etat != _aide_etat:
		_aide_etat = etat
		_maj_aide()


func _maj_ordre(actif) -> void:
	_nb_tours += 1
	if actif != null and actif.camp == "ennemis" and not actif.gardien.is_empty():
		_echo_tours += 1
	_ordre_apercu = false
	if _ordre_titre:
		_ordre_titre.text = "ORDRE"
		_ordre_titre.remove_theme_color_override("font_color")
	_dessiner_ordre(actif)


func _dessiner_ordre(actif) -> void:
	for enfant in _ordre_box.get_children():
		enfant.queue_free()
	var liste: Array = [actif]
	var vision := 7
	for x in combattants:
		if x.camp == "heros" and x.vivant():
			vision = maxi(vision, int(x.speciaux.get("vision", 0)) - 1)
	liste.append_array(_prevision_tours(vision))
	for i in liste.size():
		var c = liste[i]
		var est_actif := i == 0
		var cote: Color = C_ALLIE if c.camp == "heros" else C_ENNEMI
		var d := 46.0 if est_actif else 34.0
		# Jeton survolable : infobulle riche du combattant (PV, VIT, rangée, Moral, altérations, place dans l'ordre).
		var jeton: PanelContainer = PanneauInfobulle.new()
		jeton.custom_minimum_size = Vector2(d, d)
		jeton.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var s := StyleBoxFlat.new()
		s.bg_color = Color("1f2a36")
		s.border_color = cote
		s.set_border_width_all(3 if est_actif else 2)
		s.set_corner_radius_all(int(d / 2.0))
		s.anti_aliasing = true
		if est_actif:
			s.shadow_color = Color(cote, 0.55)
			s.shadow_size = 8
		jeton.add_theme_stylebox_override("panel", s)
		var mini: Texture2D = _miniatures.get(c, null)
		if mini:
			# Miniature du combattant, découpée en rond dans le jeton.
			var tr := TextureRect.new()
			tr.texture = mini
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.custom_minimum_size = Vector2(d - 6.0, d - 6.0)
			var m := ShaderMaterial.new()
			m.shader = _shader_rond()
			tr.material = m
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			jeton.add_child(tr)
		else:
			var l := _label(_initiales(c), 17 if est_actif else 13, C_TEXTE, "chiffres")
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			jeton.add_child(l)
		jeton.tooltip_text = "%s · VIT %d" % [c.nom, int(c.stat("vitesse"))]
		jeton.fournisseur = _infobulle_jeton.bind(c, i)
		_ordre_box.add_child(jeton)



## Infobulle riche d'un jeton de l'ordre des tours (02/12) : nom et camp, place dans l'ordre en grand,
## PV (couleur selon la part restante), VIT, rangée, Moral, puis ses altérations avec leur durée.
func _infobulle_jeton(c, rang: int) -> Control:
	var cote: Color = C_ALLIE if c.camp == "heros" else C_ENNEMI
	var pv_max := maxi(1, int(c.stat("pv_max")))
	var lignes: Array = [
		["PV", "%d / %d" % [int(c.pv), pv_max], _couleur_pv(float(c.pv) / float(pv_max))],
		["Vitesse", str(int(c.stat("vitesse"))), C_TEXTE],
		["Rangée", ("avant" if str(c.rangee) == "avant" else "arrière") + (" (couverte)" if c.couvert else ""), C_TEXTE],
		["Moral", "%d · %s" % [int(c.moral), _texte_moral(c.etat_moral() if c.vivant() else "normal")], C_TEXTE],
	]
	var alt: PackedStringArray = []
	for g in Alterations.groupes(c.effets, c.etat_moral() if c.vivant() else "normal"):
		var nom := str(Alterations.fiche(str(g.cle)).get("nom", g.cle))
		var ch := Alterations.chiffre(g)
		alt.append("%s %s%s" % [Alterations.bb(g.effets[0], 14), nom, (" · %s" % ch) if ch != "" else ""])
	return InfobulleRiche.riche({
		"titre": str(c.nom),
		"sous_titre": ("allié" if c.camp == "heros" else "ennemi").to_upper() + (" · NIV %d" % int(c.niveau) if int(c.niveau) > 0 else ""),
		"couleur": cote,
		"valeur": "maintenant" if rang == 0 else "%dᵉ" % (rang + 1),
		"lignes": lignes,
		"effet": "\n".join(alt) if not alt.is_empty() else "",
		"note": "Joue maintenant." if rang == 0 else "Joue dans %d tour%s (ordre prévu selon la Vitesse)." % [rang, "" if rang == 1 else "s"],
	})


func _ecrire(texte: String) -> void:
	_lignes_journal.append(texte)
	if _lignes_journal.size() > 5:
		_lignes_journal = _lignes_journal.slice(_lignes_journal.size() - 5)
	if _journal:
		# Le bandeau montre les deux dernières lignes, la plus récente en clair.
		var fin := _lignes_journal.slice(maxi(0, _lignes_journal.size() - 2))
		if fin.size() == 2:
			fin[0] = "[color=#%s]%s[/color]" % [Color(C_GRIS, 0.7).to_html(true), fin[0]]
		_journal.text = "[center]%s[/center]" % "\n".join(fin)


# --- Prévision (au-dessus de la liste d'actions) ---

func _apercu_ligne(cle: String, valeur: String, couleur: Color, pourquoi := "") -> void:
	_apercu_lignes.add_child(_label(cle, 13, C_GRIS))
	var v := _label(valeur, 16, couleur, "chiffres")
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_apercu_lignes.add_child(v)
	_apercu_lignes.add_child(_label(pourquoi, 12, C_GRIS, "chiffres"))


func _apercu_debut(comp: Dictionary, titre: String) -> void:
	_apercu_panneau.visible = true
	var e: String = comp.get("element", "neutre")
	var coul := _couleur_comp(comp)
	_apercu_style.border_color = coul
	_apercu_icone.texture = Icones.element(e, 18, coul)
	_apercu_titre.text = titre
	_apercu_titre.add_theme_color_override("font_color", coul.lightened(0.15) if e != "neutre" else C_TEXTE)
	for x in _apercu_lignes.get_children():
		_apercu_lignes.remove_child(x)
		x.queue_free()
	_apercu_desc.text = ""


## Compétence choisie, pas encore de cible : nature, puissance, portée et description.
func _apercu_competence(c, comp: Dictionary) -> void:
	_apercu_ordre(c, comp)
	_apercu_debut(comp, comp.nom)
	match comp.type:
		"degats":
			var magique: bool = comp.get("nature", "physique") == "magique"
			_apercu_ligne("Nature", "Magique" if magique else "Physique", C_TEXTE, "MAG contre RÉS" if magique else "ATQ contre DÉF")
			_apercu_ligne("Puissance", "×%s" % _virgule(float(comp.puissance)), C_TEXTE,
				"%s %d" % ["MAG" if magique else "ATQ", int(c.stat("magie" if magique else "attaque"))] if c else "")
		"soin":
			_apercu_ligne("Soin", "×%s" % _virgule(float(comp.puissance)), C_TEXTE, "MAG %d" % int(c.stat("magie")) if c else "")
		"capture":
			_apercu_ligne("Apprivoiser", "Bête sauvage", C_TEXTE, "plus elle est blessée, mieux c'est")
	# Toutes les règles chiffrées de la compétence (portée, effets, bonus…), rien à deviner.
	_apercu_desc.text = "\n".join(FicheCompetence.regles(comp)) + "\n" + str(comp.get("desc", ""))


## Compétence et cible : toucher, dégâts, critique, parade, avec d'où vient chaque chiffre.
func _apercu_cible(c, cible, comp: Dictionary, r: Dictionary) -> void:
	_apercu_debut(comp, "%s → %s" % [comp.nom, cible.nom])
	var coul := _couleur_comp(comp).lightened(0.15)
	match comp.type:
		"degats":
			if r.nourrit:
				_apercu_ligne("Effet", "+%d PV" % r.min, C_BUFF, "%s le nourrit" % Elements.nom(comp.element))
			else:
				_apercu_ligne("Toucher", "%d %%" % int(r.touche), C_TEXTE, "PRÉ %d − ESQ %d" % [int(c.stat("precision")), int(cible.stat("esquive"))])
				var pourquoi := "élément neutre"
				if comp.get("element", "neutre") != "neutre":
					pourquoi = "×%s %s" % [_virgule(r.mult), Elements.nom(comp.element)]
				_apercu_ligne("Dégâts", "%d–%d" % [r.min, r.max], coul, pourquoi)
				_apercu_ligne("Critique", "%d %%" % int(r.crit), C_TEXTE,
					"→ %d–%d" % [int(r.min * r.mult_crit), int(r.max * r.mult_crit)])
				if r.get("parade", 0.0) > 0.0:
					_apercu_ligne("Garde", "%d %%" % int(r.parade), C_DEBUFF, "dégâts divisés par deux" + (" (−%d %% par la masse)" % int(round(float(c.speciaux.garde_adverse) * 100.0)) if float(c.speciaux.get("garde_adverse", 0.0)) > 0.0 else ""))
				if float(r.get("allonge", 1.0)) < 1.0:
					_apercu_ligne("Allonge", "×%s" % _virgule(r.allonge), C_DEBUFF, "rangée arrière, la rangée avant est debout")
		"soin":
			_apercu_ligne("Soin", "+%d PV" % r.min, C_BUFF, "%d / %d PV" % [cible.pv, cible.pv_max])
		"capture":
			_apercu_ligne("Réussite", "%d %%" % int(round(r.touche)), C_BUFF if r.touche >= 50.0 else C_TEXTE,
				"PV perdus %d %%" % int(round(r.get("part_pv", 0.0) * 100.0)))
			_apercu_ligne("Sceau", "%+d" % int(r.get("bonus_sceau", 0)), C_TEXTE,
				"à mains nues" if str(r.get("sceau", "")) == "" else str(Donnees.entree("objets", "objets", str(r.sceau)).get("nom", "")))
			if str(r.get("refus", "")) != "":
				_apercu_ligne("Refus", "0 %", C_DEBUFF, str(r.refus))
		"effet":
			for e in comp.get("effets", []):
				_apercu_ligne("Effet", Combattant.texte_effet(e), C_BUFF if float(e.get("valeur", 0.0)) >= 0.0 else C_DEBUFF)
	_apercu_desc.text = "%s : calcul complet" % Controles.touche("carte")


## Attente du combat. Si l'arène a quitté l'arbre (retour au monde, menu, outil), la coroutine
## s'arrête ici pour de bon : elle attend un retour qui ne vient pas et meurt avec l'arène.
## Mêmes paramètres que SceneTree.create_timer (ignore_time_scale sert pendant le ralenti des coups).
func _attendre(secondes: float, toujours := true, physique := false, sans_echelle := false) -> void:
	if not is_inside_tree():
		await tree_entered
		return
	await get_tree().create_timer(secondes, toujours, physique, sans_echelle).timeout
	if not is_inside_tree():
		await tree_entered


## Talon : redéfini dans arene_gardiens.gd (combat automatique interdit, P-86).
func _auto_interdit_ici() -> bool:
	return false
