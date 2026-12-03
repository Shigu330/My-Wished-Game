extends "res://scripts/menu/menu_equipe_fiche.gd"
## Menu Équipe, couche 7 (le haut) : ouverture, liste des personnages, onglets, rafraîchissement, navigation au clavier
## et fermeture. C'est ce fichier que chargent la scène et les tests. Voir menu_equipe_base.gd pour les couches.


func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Échap ferme l'écran même quand une infobulle ouverte prend la touche (P-132).
	load("res://scripts/interface/garde_echap.gd").ajouter(self)
	Elements.charger()
	_preparer()
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.theme = Charte.theme()
	add_child(racine)
	var fond := ColorRect.new()
	fond.color = Color(Charte.couleur("nuit"), 0.94)
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.add_child(fond)

	var marge := MarginContainer.new()
	marge.set_anchors_preset(Control.PRESET_FULL_RECT)
	for cote in ["left", "right", "top", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, 20)
	racine.add_child(marge)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	marge.add_child(col)

	# Barre de titre et onglets.
	var barre := PanelContainer.new()
	barre.add_theme_stylebox_override("panel", Charte.cadre(Charte.couleur("or"), Color(), 1, 12))
	col.add_child(barre)
	var bh := HBoxContainer.new()
	barre.add_child(bh)
	_titre = _label("Équipe", 26, Charte.couleur("ivoire"), "titre_sc")
	_titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Cadrage (02/12) : le titre et les onglets ne poussent plus le menu hors d'une petite fenêtre
	# (taille du texte 130 %) : le titre se coupe, les onglets défilent en largeur si besoin.
	_titre.clip_text = true
	_titre.custom_minimum_size.x = 60
	bh.add_child(_titre)
	var defil_onglets := ScrollContainer.new()
	defil_onglets.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defil_onglets.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	defil_onglets.follow_focus = true
	defil_onglets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defil_onglets.size_flags_stretch_ratio = 6.0
	bh.add_child(defil_onglets)
	_onglets = HBoxContainer.new()
	_onglets.add_theme_constant_override("separation", 18)
	_onglets.alignment = BoxContainer.ALIGNMENT_END
	_onglets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defil_onglets.add_child(_onglets)
	for i in ONGLETS.size():
		if ONGLETS[i] == GROUPE[0]:
			var sep := VSeparator.new()
			sep.add_theme_constant_override("separation", 10)
			_onglets.add_child(sep)
		var b := Button.new()
		b.text = ONGLETS[i]
		b.flat = true
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", 17)
		b.pressed.connect(func(): _choisir_onglet(i))
		b.set_meta("onglet", ONGLETS[i])
		_onglets.add_child(b)

	var corps := HBoxContainer.new()
	corps.size_flags_vertical = Control.SIZE_EXPAND_FILL
	corps.add_theme_constant_override("separation", 12)
	col.add_child(corps)

	var pl := PanelContainer.new()
	pl.custom_minimum_size.x = 210
	pl.add_theme_stylebox_override("panel", Charte.cadre(Charte.couleur("or"), Color(), 1, 10))
	corps.add_child(pl)
	_panneau_liste = pl
	_liste = VBoxContainer.new()
	_liste.add_theme_constant_override("separation", 2)
	_liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Cadrage (02/12) : la liste et le portrait défilent en hauteur au lieu d'agrandir le menu
	# au-delà de la fenêtre (c'est ce qui poussait le bas de page hors de l'écran).
	pl.add_child(_defilement_vertical(_liste))

	var pp := PanelContainer.new()
	# 280 + la place de la barre de défilement (sinon elle recouvre « Rangée arrière »).
	pp.custom_minimum_size.x = 294
	pp.add_theme_stylebox_override("panel", Charte.cadre(Charte.couleur("or"), Color(), 1, 14))
	corps.add_child(pp)
	_panneau_portrait = pp
	_portrait = VBoxContainer.new()
	_portrait.add_theme_constant_override("separation", 8)
	_portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Une réserve de 12 px à droite : le texte du portrait ne touche plus sa barre de défilement.
	var marge_portrait := MarginContainer.new()
	marge_portrait.add_theme_constant_override("margin_right", 12)
	marge_portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	marge_portrait.add_child(_portrait)
	pp.add_child(_defilement_vertical(marge_portrait))

	var ps := PanelContainer.new()
	ps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ps.add_theme_stylebox_override("panel", Charte.cadre(Charte.couleur("or"), Color(), 1, 14))
	corps.add_child(ps)
	var cc := VBoxContainer.new()
	cc.add_theme_constant_override("separation", 8)
	ps.add_child(cc)
	var defil := ScrollContainer.new()
	defil.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Auto en largeur : une ligne trop large défile au lieu d'élargir le menu hors de la fenêtre.
	defil.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	defil.follow_focus = true
	cc.add_child(defil)
	_contenu = VBoxContainer.new()
	_contenu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contenu.add_theme_constant_override("separation", 0)
	# Une gouttière de 8 px entre la liste et sa barre de défilement (avant : « AMÉL. » et la légende
	# « bonus » collaient à la barre).
	var gouttiere := MarginContainer.new()
	gouttiere.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gouttiere.add_theme_constant_override("margin_right", 8)
	gouttiere.add_child(_contenu)
	defil.add_child(gouttiere)
	# Le bas de page : un cadre de hauteur bornée qui défile si le texte est long (avant : il grandissait
	# avec son texte et sortait de l'écran). Le même texte s'affiche aussi dans l'infobulle de la ligne.
	_detail = RichTextLabel.new()
	_detail.bbcode_enabled = true
	_detail.fit_content = false
	_detail.scroll_active = true
	_detail.size_flags_vertical = Control.SIZE_SHRINK_END
	# Marges propres au cadre du bas de page : la dernière ligne ne touche plus la bordure du panneau.
	var marges_detail := StyleBoxEmpty.new()
	marges_detail.content_margin_top = 4
	marges_detail.content_margin_bottom = 10
	marges_detail.content_margin_right = 6
	_detail.add_theme_stylebox_override("normal", marges_detail)
	_detail.add_theme_color_override("default_color", Charte.couleur("brume"))
	_detail.add_theme_font_override("normal_font", Charte.police("chiffres"))
	_detail.add_theme_font_size_override("normal_font_size", 15)
	_detail.add_theme_font_size_override("bold_font_size", 15)
	cc.add_child(_detail)
	_ajuster_detail()
	get_viewport().size_changed.connect(_ajuster_detail)

	_aide = _label("", 13, Charte.couleur("brume"))
	col.add_child(_aide)

	var entete_reserve := false
	for e in _ordre:
		if e.has("portee") and not entete_reserve:
			entete_reserve = true
			var sep := _label("CRÉATURES PORTÉES · %d / %d" % [Partie.portees.size(), Partie.MAX_PORTEES], 12, Charte.couleur("brume"), "chiffres")
			sep.custom_minimum_size.y = 30
			sep.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			_liste.add_child(sep)
		_liste.add_child(_carte(e))
	get_tree().paused = true
	if not _ordre.is_empty():
		var depart: String = _ordre[0].cle
		if creature_d_abord:
			for e in _ordre:
				if e.creature:
					depart = e.cle
					break
		for e in _ordre:
			if e.cle == selection_depart:
				depart = e.cle
		_choisir(depart)
		for b in _liste.get_children():
			if b is Button and b.get_meta("cle", "") == depart:
				b.grab_focus.call_deferred()
	if onglet_depart == "Créature":
		onglet_depart = "Évolution"  # ancien nom de l'onglet
	_choisir_onglet(maxi(0, ONGLETS.find(onglet_depart)))


## Une carte de l'équipe (façon écran d'équipe) : nom, niveau, PV et XP d'un coup d'œil.
## La créature d'un héros est collée sous lui, en retrait.
func _carte(e: Dictionary) -> Button:
	var b := Button.new()
	var lie: bool = e.creature and not e.has("portee")
	b.custom_minimum_size.y = 50 if not e.creature else 44
	b.set_meta("cle", e.cle)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("16202a") if not e.creature else Color("131b24")
	normal.set_corner_radius_all(6)
	normal.content_margin_left = 22 if lie else 10
	var on := normal.duplicate() as StyleBoxFlat
	on.bg_color = Color(Charte.couleur("cristal"), 0.14)
	on.border_width_left = 3
	on.border_color = Charte.couleur("cristal")
	b.add_theme_stylebox_override("normal", normal)
	b.set_meta("style_normal", normal)
	b.set_meta("style_on", on)
	# Survol et focus clavier : un simple liseré. La fiche ne change qu'au clic ou à la validation.
	var survol := normal.duplicate() as StyleBoxFlat
	survol.bg_color = normal.bg_color.lightened(0.06)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_border_width_all(1)
	focus.border_color = Color(Charte.couleur("cristal"), 0.55)
	focus.set_corner_radius_all(6)
	b.set_meta("style_survol", survol)
	b.add_theme_stylebox_override("hover", survol)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("focus", focus)
	b.pressed.connect(func():
		Sons.jouer("ui_valider", 0.0)
		_choisir(e.cle))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 22 if lie else 10
	v.offset_right = -8
	v.offset_top = 5
	v.offset_bottom = -5
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	var c = _c[e.cle].c
	var el: String = c.element_principal()
	var ic := TextureRect.new()
	ic.texture = Icones.element(el, 14, Elements.couleur(el))
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var n := _label(("↳ " if lie else "") + str(e.nom), 14 if e.creature else 17, Charte.couleur("ivoire"), "titre" if not e.creature else "texte")
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	# Un nom trop long finit par « … » au lieu d'être coupé net (« Chouette effrai ») ; il est entier sur la fiche.
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.name = "Nom"
	h.add_child(n)
	# Rangée lisible d'un coup d'œil dans la liste (héros et créatures) : « Av. » ou « Arr. ».
	var rg := _label("Av." if str(c.rangee) == "avant" else "Arr.", 11, Charte.couleur("cristal") if str(c.rangee) == "avant" else Charte.couleur("brume"), "chiffres")
	rg.name = "Rangee"
	rg.tooltip_text = "Rangée avant" if str(c.rangee) == "avant" else "Rangée arrière"
	rg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(rg)
	var niv := _label("Niv %d" % e.niveau, 12, Charte.couleur("brume"), "chiffres")
	niv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(niv)
	var pv := _pv(e, c.pv_max)
	v.add_child(_barre(float(pv) / float(maxi(1, c.pv_max)), _couleur_pv(float(pv) / float(maxi(1, c.pv_max))), 4))
	var xp := _xp(e)
	v.add_child(_barre(float(xp.x) / float(maxi(1, xp.y)), Color("6fd0cb"), 2))
	return b


## Combattants de l'équipe, calculés comme en combat (données + progression).
func _preparer() -> void:
	for id in Partie.equipe_active():
		id = str(id)
		var d := Voies.fiche(id)
		if d.is_empty():
			continue
		var modifs: Dictionary = Partie.modifs_combattants.get(id, {})
		var h = Combattant.creer(d)
		_c[id] = {"c": h, "base": d, "modifs": modifs, "origines": d._origines}
		_ordre.append({"cle": id, "nom": str(d.get("nom", id)), "niveau": int(d.get("niveau", 1)), "creature": false, "id_heros": id})
		var cr := Partie.creature(id)
		if not cr.is_empty() and not Creature.animal(cr.animal).is_empty():
			# La créature du Pacte : sa rangée choisie (Formation), sinon celle de son héros (comme en combat).
			var fc := Creature.fiche_combat(cr, id, Creature.rangee(cr, str(d.get("rangee", "avant"))))
			var cle: String = "creature_" + str(id)
			_c[cle] = {"c": Combattant.creer(fc), "base": fc, "modifs": {}, "etat": cr}
			_ordre.append({"cle": cle, "nom": Creature.nom(cr), "niveau": int(cr.niveau), "creature": true, "id_heros": id})

	# Les créatures portées (en plus de celle de chaque héros) : mêmes fiches, sans héros lié.
	for i in Partie.portees.size():
		var rc: Dictionary = Partie.portees[i]
		if rc.is_empty() or Creature.animal(str(rc.get("animal", ""))).is_empty():
			continue
		var fr := Creature.fiche_combat(rc, "", Creature.rangee(rc, str(Creature.animal(rc.animal).get("rangee", "avant"))))
		var cle_r := "portee_%d" % i
		_c[cle_r] = {"c": Combattant.creer(fr), "base": fr, "modifs": {}, "etat": rc}
		_ordre.append({"cle": cle_r, "nom": Creature.nom(rc), "niveau": int(rc.niveau), "creature": true, "id_heros": "", "portee": i})


func _choisir(cle: String) -> void:
	if cle == _sel:
		return
	_sel = cle
	_emplacement_choisi = ""
	_auto_apercu = {}
	if _liste:
		for b in _liste.get_children():
			if b is Button and b.has_meta("style_on"):
				var choisi: bool = b.get_meta("cle", "") == cle
				b.add_theme_stylebox_override("normal", b.get_meta("style_on") if choisi else b.get_meta("style_normal"))
				b.add_theme_stylebox_override("hover", b.get_meta("style_on") if choisi else b.get_meta("style_survol"))
	_maj_portrait()
	_maj_onglets()
	if _onglets and not _onglet_visible(ONGLETS[_onglet]):
		_choisir_onglet(0)
		return
	_maj_contenu()


## Onglets de la fiche choisie (héros ou créature), puis ceux du groupe.
func _onglets_de(e: Dictionary) -> Array:
	if e.is_empty():
		return GROUPE
	return (FICHE_CREATURE if e.creature else FICHE_HEROS) + GROUPE


func _onglet_visible(nom: String) -> bool:
	return nom in _onglets_de(_entree())


func _maj_onglets() -> void:
	if _onglets == null:
		return
	for b in _onglets.get_children():
		if b.has_meta("onglet"):
			b.visible = _onglet_visible(str(b.get_meta("onglet")))


func _choisir_onglet(i: int) -> void:
	if not _onglet_visible(ONGLETS[i]):
		i = 0
	_onglet = i
	_auto_apercu = {}
	var nom: String = ONGLETS[i]
	var groupe: bool = nom in GROUPE
	if _titre:
		_titre.text = TITRES.get(nom, nom)
	_emplacement_choisi = ""
	_maj_onglets()
	for b in _onglets.get_children():
		if b is Button:
			var on: bool = b.get_meta("onglet", "") == nom
			b.button_pressed = on
			b.add_theme_color_override("font_color", Charte.couleur("or_pale") if on else Charte.couleur("brume"))
	# Sac, Journal et Codex ne dépendent pas d'un personnage : pleine largeur.
	if _panneau_liste:
		_panneau_liste.visible = not groupe
		_panneau_portrait.visible = not groupe
	if _aide:
		var t := "Échap ou %s : fermer · %s / Maj+%s : onglet suivant / précédent" % [Controles.touche("equipe"), Controles.touche("carte"), Controles.touche("carte")]
		if not groupe:
			t += " · %s / %s : personnage précédent / suivant · survoler une ligne : son détail en bas" % [
				Controles.touche("personnage_precedent"), Controles.touche("personnage_suivant")]
		_aide.text = t
	_maj_contenu()


func _entree() -> Dictionary:
	for e in _ordre:
		if e.cle == _sel:
			return e
	return {}


## Rouvre le menu sur la même fiche et le même onglet (les noms sont recalculés partout).
func _rouvrir_sur(cle: String) -> void:
	var parent := get_parent()
	var neuf = load("res://scripts/menu/menu_equipe.gd").new()
	neuf.onglet_depart = ONGLETS[_onglet]
	neuf.selection_depart = cle
	queue_free()
	parent.add_child(neuf)


## Personnage suivant / précédent sans quitter l'onglet (comme les pages de résumé).
func _personnage_suivant(sens: int) -> void:
	if _ordre.is_empty():
		return
	var i := 0
	for k in _ordre.size():
		if _ordre[k].cle == _sel:
			i = k
	_aller_a(_ordre[posmod(i + sens, _ordre.size())].cle)


## Échange une créature de la réserve avec celle d'un héros, puis rouvre le menu à jour.
func _echanger(i_reserve: int, id_heros: String) -> void:
	if i_reserve < 0 or i_reserve >= Partie.portees.size():
		return
	var nouvelle: Dictionary = Partie.portees[i_reserve]
	var ancienne := Partie.creature(id_heros)
	Partie.etat_heros(id_heros).creature = nouvelle
	if ancienne.is_empty():
		Partie.portees.remove_at(i_reserve)
	else:
		Partie.portees[i_reserve] = ancienne
	Journal.info("%s prend %s comme créature." % [id_heros, Creature.nom(nouvelle)])
	_rouvrir(ONGLETS[_onglet])


## Rouvre le menu à jour (la liste a changé), sur l'onglet demandé.
func _rouvrir(onglet: String) -> void:
	var parent := get_parent()
	var neuf = load("res://scripts/menu/menu_equipe.gd").new()
	neuf.onglet_depart = onglet
	queue_free()
	parent.add_child(neuf)


func _maj_contenu() -> void:
	if _contenu == null:
		return
	for x in _contenu.get_children():
		_contenu.remove_child(x)
		x.queue_free()
	_detail.text = ""
	if _sel == "":
		return
	match ONGLETS[_onglet]:
		"Statistiques":
			_onglet_stats()
		"Compétences":
			_onglet_competences()
		"Évolution":
			_onglet_evolution()
		"Pacte":
			_onglet_pacte()
		"Voies":
			_onglet_voies()
		"Équipement":
			_onglet_equipement()
		"Apparence":
			_onglet_apparence()
		"Réserve":
			_onglet_reserve()
		"Sac":
			_onglet_sac()
		"Journal":
			_onglet_journal()
		"Codex":
			_onglet_codex()


# --- Statistiques ---


## Recalcule la fiche d'un héros après un changement (Voie, passif, équipement).
func _recalculer(id: String) -> void:
	var d := Voies.fiche(id)
	_c[id] = {"c": Combattant.creer(d), "base": d, "modifs": Partie.modifs_combattants.get(id, {}), "origines": d._origines}
	_maj_portrait()


## Rouvre l'onglet en gardant le focus sur la ligne de même clé.
func _rafraichir(id: String, garder := "") -> void:
	_recalculer(id)
	_maj_contenu()
	if garder != "":
		for b in _contenu.get_children():
			if b is Button and b.get_meta("cle", "") == garder:
				b.grab_focus.call_deferred()
				return


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _codex_fiche != "" and ONGLETS[_onglet] == "Codex":
		get_viewport().set_input_as_handled()
		_codex_fiche = ""
		_maj_contenu()
	elif event.is_action_pressed("ui_cancel") and not _auto_apercu.is_empty() and ONGLETS[_onglet] == "Équipement":
		get_viewport().set_input_as_handled()
		_auto_apercu = {}
		_maj_contenu()
	elif event.is_action_pressed("ui_cancel") and _emplacement_choisi != "" and ONGLETS[_onglet] == "Équipement":
		get_viewport().set_input_as_handled()
		_retour_emplacements(_emplacement_choisi)
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("equipe") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		fermer()
	elif (event.is_action_pressed("personnage_precedent") or event.is_action_pressed("personnage_suivant")) \
			and not event.is_echo() and not ONGLETS[_onglet] in GROUPE and _emplacement_choisi == "":
		get_viewport().set_input_as_handled()
		_personnage_suivant(-1 if event.is_action_pressed("personnage_precedent") else 1)
	elif event.is_action_pressed("carte"):
		var sens := -1 if Input.is_key_pressed(KEY_SHIFT) else 1
		var i := _onglet
		for k in ONGLETS.size():
			i = posmod(i + sens, ONGLETS.size())
			if _onglet_visible(ONGLETS[i]):
				break
		_choisir_onglet(i)
		get_viewport().set_input_as_handled()


func fermer() -> void:
	get_tree().paused = false
	# L'apparence a changé : le héros sur la carte la prend tout de suite.
	if _apparence_changee:
		var zone := get_parent()
		if zone and zone.has_method("rafraichir_apparence_heros"):
			zone.rafraichir_apparence_heros()
	ferme.emit()
	queue_free()
