extends "res://scripts/menu/menu_equipe_stats.gd"
## Menu Équipe, couche 6 : la fiche du personnage choisi (portrait, formation du héros et de sa créature, nom, alignement, stade, apparence). Voir menu_equipe_base.gd.


func _maj_portrait() -> void:
	for x in _portrait.get_children():
		x.queue_free()
	var e := _entree()
	if e.is_empty():
		return
	var c = _c[_sel].c
	var el: String = c.element_principal()
	var coul := Elements.couleur(el)
	var t := HBoxContainer.new()
	_portrait.add_child(t)
	var nom := _label(e.nom, 24, Charte.couleur("ivoire"), "titre")
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nom.clip_text = true
	t.add_child(nom)
	var ic := TextureRect.new()
	ic.texture = Icones.element(el, 20, coul)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	t.add_child(ic)
	t.add_child(_label(Elements.nom(el), 15, coul.lightened(0.15), "chiffres"))
	_portrait.add_child(_ligne_renommer(e))
	var rangee := "avant" if c.rangee == "avant" else "arrière"
	var sous := ""
	if e.has("portee"):
		sous = "Portée · niveau %d · rangée %s" % [e.niveau, rangee]
	elif e.creature:
		sous = "Créature · niveau %d · rangée %s" % [e.niveau, rangee]
	else:
		sous = "%s · niveau %d · rangée %s" % [str(c.role).capitalize(), e.niveau, rangee]
	# Renommé : on garde sous les yeux ce qu'il est vraiment (espèce et stade, ou nom d'Appelé).
	if e.creature and _c[e.cle].has("etat") and str(_c[e.cle].etat.get("nom_donne", "")) != "":
		sous = Creature.nom_espece(_c[e.cle].etat) + " · " + sous
	elif not e.creature and Partie.nom_heros(str(e.cle)) != Partie.nom_origine(str(e.cle)):
		sous = "Appelé %s · %s" % [Partie.nom_origine(str(e.cle)), sous]
	_portrait.add_child(_label(sous, 14, Charte.couleur("brume")))
	if not e.creature and not e.has("portee"):
		_portrait.add_child(_ligne_formation(str(e.cle), str(c.rangee)))
	elif e.creature and _c[e.cle].has("etat"):
		# Formation propre aux créatures (demande de jonathan du 02/12) : liée ou portée.
		_portrait.add_child(_ligne_formation_creature(e, str(c.rangee)))
	# Titres gagnés aux Défis de Maîtrise.
	if not e.creature and not e.has("portee"):
		var noms_t := _noms_titres(str(e.cle))
		if not noms_t.is_empty():
			var ltt := _label("Titres : " + " · ".join(noms_t), 14, Charte.couleur("or_pale"))
			ltt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_portrait.add_child(ltt)
	# Traits individuels de la créature (et variante de pelage), s'il y en a.
	if e.creature and _c[e.cle].has("etat"):
		var traits := Creature.description_traits(_c[e.cle].etat)
		if traits != "":
			var lt := _label(traits, 14, Charte.couleur("cristal"))
			lt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_portrait.add_child(lt)
	# Les mêmes jauges pour tous : PV (les blessures restent entre les combats), puis XP.
	var pv := _pv(e, c.pv_max)
	var ratio := float(pv) / float(maxi(1, c.pv_max))
	_jauge("PV", "%d / %d" % [pv, c.pv_max], ratio, _couleur_pv(ratio))
	var xp := _xp(e)
	_jauge("EXPÉRIENCE", "%d / %d" % [xp.x, xp.y], float(xp.x) / float(maxi(1, xp.y)), Color("6fd0cb"))
	# Portrait : le modèle 3D du jeu, qui tourne (ou à la souris), liseré à la couleur de l'élément.
	var silh := Panel.new()
	silh.custom_minimum_size = Vector2(0, 150)
	silh.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var s := StyleBoxFlat.new()
	s.bg_color = Color("1f2a36")
	s.border_color = coul
	s.border_width_right = 4
	s.set_corner_radius_all(6)
	silh.add_theme_stylebox_override("panel", s)
	silh.clip_contents = true
	_portrait.add_child(silh)
	var p3 := Portrait3D.new()
	p3.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p3.offset_right = -4
	silh.add_child(p3)
	if e.creature:
		var cc = _c[_sel].c
		p3.montrer_creature(cc.modele if cc.modele != "" else cc.animal, hash(_sel), int(cc.stade))
	else:
		p3.montrer_heros(_sel)
	if not e.creature:
		_bloc_alignement(e.cle)
	else:
		_bloc_stade(_c[_sel].etat)
	# Le lien héros ↔ créature : un clic pour passer de l'un à l'autre.
	if e.creature and not e.has("portee"):
		var hid: String = e.id_heros
		_portrait.add_child(_bouton_lien("Liée à %s" % _c[hid].base.get("nom", hid), hid))
	elif not e.creature and _c.has("creature_" + str(e.id_heros)):
		var cc: String = "creature_" + str(e.id_heros)
		_portrait.add_child(_bouton_lien("Créature : %s" % Creature.nom(_c[cc].etat), cc))
	# Une créature portée peut prendre la place de celle d'un héros, ou partir en réserve.
	if e.has("portee"):
		var i_r: int = e.portee
		for id in Partie.equipe_active():
			var nom_h := Partie.nom_heros(str(id))
			var bt := Button.new()
			bt.text = "Confier à %s" % nom_h
			bt.add_theme_font_size_override("font_size", 15)
			bt.tooltip_text = "Elle devient la créature de %s ; l'actuelle prend sa place parmi les portées." % nom_h
			bt.pressed.connect(func(): _echanger(i_r, str(id)))
			_portrait.add_child(bt)
		var br := Button.new()
		br.text = "Envoyer en réserve"
		br.add_theme_font_size_override("font_size", 15)
		br.tooltip_text = "Elle reste disponible à tout moment dans l'onglet Réserve."
		br.pressed.connect(func():
			Partie.reserve.append(Partie.portees[i_r])
			Partie.portees.remove_at(i_r)
			_rouvrir("Réserve"))
		_portrait.add_child(br)


# --- Apparence (héros) : couleurs choisies dans les palettes de apparences.json › personnalisation ---


func _onglet_apparence() -> void:
	var id := _heros_sel()
	if id == "":
		return
	var regles := Personnages.regles_personnalisation()
	var parties: Dictionary = regles.get("parties", {})
	var choix := Partie.apparence_heros(id)
	var aide := _label("Couleurs des cheveux, des yeux et de la tenue de %s. Rien ne change en combat : c'est l'apparence seulement. Le portrait montre le résultat tout de suite." % Partie.nom_heros(id), 13, Charte.couleur("brume"))
	aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(aide)
	var premier: Button = null
	for p in Personnages.parties_personnalisables(Personnages.apparence_combattant(id)):
		var partie: String = str(p)
		var def: Dictionary = parties[partie]
		_contenu.add_child(_espace(6))
		var tete := HBoxContainer.new()
		tete.add_child(_label(str(def.get("nom", partie)).to_upper(), 12, Charte.couleur("brume"), "chiffres"))
		var actuel := _nom_couleur(id, partie)
		var la := _label("  ·  " + actuel, 12, Charte.couleur("or_pale"), "chiffres")
		tete.add_child(la)
		_contenu.add_child(tete)
		var ligne := HFlowContainer.new()
		ligne.add_theme_constant_override("h_separation", 6)
		ligne.add_theme_constant_override("v_separation", 6)
		_contenu.add_child(ligne)
		if bool(def.get("interrupteur", false)):
			var visible_ : bool = not (typeof(choix.get(partie, true)) == TYPE_BOOL and choix.get(partie, true) == false)
			for v in [true, false]:
				var val: bool = v
				var b := _bouton_choix("Visible" if val else "Caché", visible_ == val, null)
				b.tooltip_text = str(def.get("desc", ""))
				b.pressed.connect(func(): _choisir_apparence(id, partie, val))
				ligne.add_child(b)
				if premier == null:
					premier = b
			continue
		var origine := _bouton_choix("D'origine", str(choix.get(partie, "")) == "", null)
		origine.tooltip_text = "La couleur du modèle de départ."
		origine.pressed.connect(func(): _choisir_apparence(id, partie, ""))
		ligne.add_child(origine)
		if premier == null:
			premier = origine
		for c in regles.get("palettes", {}).get(str(def.get("palette", "")), []):
			var id_c := str(c.get("id", ""))
			var b := _bouton_choix("", str(choix.get(partie, "")) == id_c, Color(str(c.get("couleur", "#ffffff"))))
			b.tooltip_text = str(c.get("nom", id_c))
			b.focus_entered.connect(func(): _detail.text = "%s : %s" % [str(def.get("nom", partie)), str(c.get("nom", id_c))])
			b.mouse_entered.connect(func(): _detail.text = "%s : %s" % [str(def.get("nom", partie)), str(c.get("nom", id_c))])
			b.pressed.connect(func(): _choisir_apparence(id, partie, id_c))
			ligne.add_child(b)
	_contenu.add_child(_espace(10))
	var tout := _bouton_choix("Tout remettre d'origine", choix.is_empty(), null)
	tout.pressed.connect(func():
		for p in parties:
			Partie.changer_apparence(id, str(p), "")
		_apparence_changee = true
		_maj_portrait()
		_maj_contenu())
	_contenu.add_child(tout)
	_detail.text = "Survoler une couleur : son nom. Les choix sont gardés dans la sauvegarde."
	if premier:
		premier.grab_focus.call_deferred()


## Nom de la couleur choisie pour une partie (ou « D'origine », « Visible », « Caché »).
func _nom_couleur(id: String, partie: String) -> String:
	var r := Personnages.regles_personnalisation()
	var def: Dictionary = r.get("parties", {}).get(partie, {})
	var v = Partie.apparence_heros(id).get(partie, "")
	if bool(def.get("interrupteur", false)):
		return "Caché" if typeof(v) == TYPE_BOOL and v == false else "Visible"
	for c in r.get("palettes", {}).get(str(def.get("palette", "")), []):
		if str(c.get("id", "")) == str(v):
			return str(c.get("nom", v))
	return "D'origine"


## Bouton d'un choix : une pastille de couleur, ou un texte ; liseré or s'il est choisi.
func _bouton_choix(texte: String, choisi: bool, couleur) -> Button:
	var b := Button.new()
	b.text = texte
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 13)
	var st := StyleBoxFlat.new()
	st.set_corner_radius_all(5)
	st.set_content_margin_all(6)
	st.bg_color = couleur if couleur is Color else Color("1f2a36")
	st.border_color = Charte.couleur("or") if choisi else Color(1, 1, 1, 0.18)
	st.set_border_width_all(3 if choisi else 1)
	var survol := st.duplicate() as StyleBoxFlat
	survol.border_color = Charte.couleur("ivoire")
	survol.set_border_width_all(3 if choisi else 2)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("pressed", st)
	b.add_theme_stylebox_override("hover", survol)
	b.add_theme_stylebox_override("focus", survol)
	b.add_theme_color_override("font_color", Charte.couleur("or_pale") if choisi else Charte.couleur("ivoire"))
	if couleur is Color:
		b.custom_minimum_size = Vector2(34, 28)
	return b


func _choisir_apparence(id: String, partie: String, valeur) -> void:
	Partie.changer_apparence(id, partie, valeur)
	_apparence_changee = true
	Sons.jouer("ui_valider", 0.0)
	_maj_portrait()
	_maj_contenu()


# --- Renommer (héros, créature liée, créature portée ou en réserve) ---


## Ligne « Renommer » sous le nom de la fiche : un bouton, qui devient un champ de saisie.
## Formation (SUIVI P-62) : la rangée du héros, et de sa créature, avant ou arrière.
## Les effets sont écrits en clair à côté du choix.
func _ligne_formation(id: String, rangee: String) -> Control:
	var v := VBoxContainer.new()
	var l := HBoxContainer.new()
	l.add_theme_constant_override("separation", 6)
	v.add_child(l)
	l.add_child(_label("Formation :", 14, Charte.couleur("brume")))
	for r in [["avant", "Rangée avant"], ["arriere", "Rangée arrière"]]:
		var b := _bouton_choix(r[1], rangee == r[0], null)
		b.set_meta("cle", "formation_" + r[0])
		Infobulle.sur_bouton(b, texte_formation(r[0]))
		b.pressed.connect(func():
			if rangee == r[0]:
				# Confirmer la rangée par défaut compte aussi comme un choix (fil principal, « Trouver sa place »).
				Partie.etat_heros(id)["rangee"] = r[0]
				return
			Partie.etat_heros(id)["rangee"] = r[0]
			Journal.info("Formation : %s passe en %s." % [Partie.nom_heros(id), r[1].to_lower()])
			_rouvrir_sur(id))
		l.add_child(b)
	var txt := texte_formation(rangee)
	if "jamais_en_arriere" in Alignement.serments(id):
		txt += " Serment « Jamais en arrière » : %s" % ("tenu en rangée avant." if rangee == "avant" else "il se romprait dès ton premier tour en rangée arrière.")
	var expl := _label(txt, 13, Charte.couleur("brume"))
	expl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(expl)
	return v


## Formation propre aux créatures (demande de jonathan du 02/12) : la rangée de la créature, liée ou portée,
## gardée dans son état (champ « rangee », dans la sauvegarde). Sans choix, elle suit son héros.
func _ligne_formation_creature(e: Dictionary, rangee: String) -> Control:
	var etat: Dictionary = _c[e.cle].etat
	var choisie := Creature.rangee_choisie(etat)
	var v := VBoxContainer.new()
	var l := HBoxContainer.new()
	l.add_theme_constant_override("separation", 6)
	v.add_child(l)
	l.add_child(_label("Formation :", 14, Charte.couleur("brume")))
	for r in [["avant", "Rangée avant"], ["arriere", "Rangée arrière"]]:
		var b := _bouton_choix(r[1], rangee == r[0], null)
		b.set_meta("cle", "formation_creature_" + r[0])
		Infobulle.sur_bouton(b, texte_formation(r[0], true))
		b.pressed.connect(func():
			var deja: bool = Creature.rangee_choisie(etat) and str(etat.get("rangee", "")) == r[0]
			etat["rangee"] = r[0]
			if deja:
				return
			Journal.info("Formation : %s passe en %s." % [Creature.nom(etat), r[1].to_lower()])
			_rouvrir_sur(str(e.cle)))
		l.add_child(b)
	var txt := texte_formation(rangee, true)
	if not choisie:
		txt += " Pas encore choisie : %s." % ("elle suit son héros" if not e.has("portee") else "la rangée de son espèce ; en relais, celle du héros qu'elle rejoint")
	var expl := _label(txt, 13, Charte.couleur("brume"))
	expl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(expl)
	return v


func _ligne_renommer(e: Dictionary) -> Control:
	var boite := HBoxContainer.new()
	boite.add_theme_constant_override("separation", 6)
	var bt := Button.new()
	bt.name = "Renommer"
	bt.text = "✎ Renommer"
	bt.flat = true
	bt.add_theme_font_size_override("font_size", 13)
	bt.add_theme_color_override("font_color", Charte.couleur("brume"))
	bt.add_theme_color_override("font_hover_color", Charte.couleur("ivoire"))
	if e.creature:
		bt.tooltip_text = "Donner un nom à cette créature (%d caractères au plus). Il tient à travers l'Éveil et la Forme ; un nom vide rend celui de son espèce." % Partie.NOM_MAX
	else:
		bt.tooltip_text = "Donner un nom à cet Appelé (%d caractères au plus). Les dialogues l'appelleront ainsi ; un nom vide rend le nom d'origine." % Partie.NOM_MAX
	bt.pressed.connect(func():
		bt.visible = false
		boite.add_child(_editeur_nom(_nom_actuel(e), _nom_de_base(e), func(n: String) -> String: return _renommer(e, n), func(): _rouvrir_sur(e.cle))))
	boite.add_child(bt)
	return boite


## Champ de saisie d'un nom : Entrée valide, Échap annule, « D'origine » efface le nom donné.
## valider(nom) renvoie un message d'erreur, ou « » si le nom est pris.
func _editeur_nom(actuel: String, origine: String, valider: Callable, annuler: Callable) -> Control:
	var ligne := HBoxContainer.new()
	ligne.name = "EditeurNom"
	ligne.add_theme_constant_override("separation", 6)
	ligne.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var champ := LineEdit.new()
	champ.name = "Champ"
	champ.text = actuel
	champ.placeholder_text = origine
	champ.max_length = Partie.NOM_MAX
	champ.custom_minimum_size = Vector2(170, 0)
	champ.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	champ.select_all_on_focus = true
	champ.add_theme_font_override("font", Charte.police("titre"))
	champ.add_theme_font_size_override("font_size", 16)
	ligne.add_child(champ)
	var ok := Button.new()
	ok.text = "Valider"
	ok.add_theme_font_size_override("font_size", 13)
	ligne.add_child(ok)
	var base := Button.new()
	base.text = "D'origine"
	base.tooltip_text = "Rendre le nom d'origine : " + origine
	base.add_theme_font_size_override("font_size", 13)
	ligne.add_child(base)
	var essayer := func(n: String):
		var erreur: String = valider.call(n)
		if erreur != "":
			_detail.text = "[color=#f29a8f]%s[/color]" % erreur
			champ.grab_focus.call_deferred()
	champ.text_submitted.connect(func(n): essayer.call(n))
	ok.pressed.connect(func(): essayer.call(champ.text))
	base.pressed.connect(func(): essayer.call(""))
	champ.gui_input.connect(func(ev: InputEvent):
		if ev.is_action_pressed("ui_cancel"):
			champ.accept_event()
			annuler.call())
	champ.grab_focus.call_deferred()
	_detail.text = "Entrée : valider · Échap : annuler · %d caractères au plus. Un nom vide rend le nom d'origine (%s)." % [Partie.NOM_MAX, origine]
	return ligne


## Applique un nom ; renvoie l'erreur à afficher, ou « » (et la fiche se rouvre, à jour).
func _renommer(e: Dictionary, n: String) -> String:
	if e.creature or e.has("reserve"):
		Creature.renommer(_etat_creature(e), n)
	else:
		var refus := Partie.nom_refuse(str(e.cle), n)
		if refus != "":
			return refus
		Partie.renommer_heros(str(e.cle), n)
	Sons.jouer("ui_valider", 0.0)
	if e.has("reserve"):
		_rouvrir("Réserve")
	else:
		_rouvrir_sur(e.cle)
	return ""


func _bloc_alignement(id: String) -> void:
	var j := Partie.jauge_alignement(id)
	var l := HBoxContainer.new()
	_portrait.add_child(l)
	var la := _label("ALIGNEMENT", 12, Charte.couleur("brume"), "chiffres")
	la.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_child(la)
	l.add_child(_label("%+d · %s" % [j, Partie.alignement(id).capitalize()], 14, Charte.couleur("or_pale"), "chiffres"))
	var g := Control.new()
	g.custom_minimum_size.y = 18
	g.draw.connect(func():
		var w := g.size.x
		var cols := [Color("6b2a4f"), Color("3a3346"), Color("3b4048"), Color("3d4a3c"), Charte.couleur("or")]
		for k in 4:
			var x0 := w * k / 4.0
			g.draw_rect(Rect2(x0, 5, w / 4.0, 8), cols[k].lerp(cols[k + 1], 0.5))
		var x := w * (j + 100) / 200.0
		g.draw_rect(Rect2(x - 2, 0, 4, 18), Charte.couleur("ivoire")))
	_portrait.add_child(g)
	var bouts := HBoxContainer.new()
	_portrait.add_child(bouts)
	var b1 := _label("−100 Chaos", 12, Charte.couleur("brume"), "chiffres")
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bouts.add_child(b1)
	bouts.add_child(_label("Bon +100", 12, Charte.couleur("brume"), "chiffres"))
	# Ce que l'alignement donne, en clair : Emprise et Marques, Serments, Équilibre.
	for ligne in _lignes_alignement(id):
		var la2 := _label(ligne[0], 13, ligne[1], "texte")
		la2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_portrait.add_child(la2)


func _lignes_alignement(id: String) -> Array:
	var l: Array = []
	var violet := Color("b98be0")
	var em := Alignement.emprise(id)
	if em > 0.0 or Partie.alignement(id) == "chaos":
		var paliers: Array = Alignement.regles("emprise").get("paliers", [])
		var prochain := ""
		for p in paliers:
			if em < float(p):
				prochain = " · Marque à %d" % int(p)
				break
		if prochain == "" and not Alignement.possede(id):
			prochain = " · Possédé à %d" % int(Alignement.regles("emprise").get("possede", 100))
		l.append(["Emprise %d / 100%s" % [int(em), prochain], violet])
		for m in Alignement.marques(id):
			var fm := Alignement.marque(str(m))
			l.append(["Marque %s : %s" % [fm.get("nom", m), fm.get("texte", "")], violet])
		if Alignement.possede(id):
			l.append(["Possédé : ATQ et MAG +20 %%, %d %% de chances par tour d'agir seul" % int(Alignement.bonus(id).speciaux.get("possede", 10)), Charte.couleur("empire")])
	for sm in Alignement.serments(id):
		var fs := Alignement.serment(str(sm))
		var r := Alignement.rompu(id, str(sm))
		l.append(["Serment %s : %s · règle : %s%s" % [fs.get("nom", sm), fs.get("bonus", ""), fs.get("regle", ""),
			(" · ROMPU, encore %d combat%s" % [r, "s" if r > 1 else ""]) if r > 0 else ""], Charte.couleur("empire") if r > 0 else Charte.couleur("or_pale")])
	if Partie.alignement(id) == "bon" and Alignement.serments(id).is_empty():
		l.append(["Un Serment se prête à +40, +70 et +100 (après un combat).", Charte.couleur("brume")])
	if Partie.alignement(id) == "neutre":
		var z := int(Alignement.regles("equilibre").get("zone", 20))
		l.append(["Équilibre : pertes de Moral −10 %%, une face Bon ou Chaos par combat%s" % (
			", toutes les stats +5 %% (entre −%d et +%d)" % [z, z] if Alignement.dans_equilibre(id) else " (stats +5 %% entre −%d et +%d)" % [z, z]), Charte.couleur("cristal")])
	return l


## Les trois stades de la créature (Spécimen, Éveil, Forme), et le prochain palier.
func _bloc_stade(etat: Dictionary) -> void:
	var r := Creature.regles()
	var st := Creature.stade(etat)
	var l := HBoxContainer.new()
	_portrait.add_child(l)
	var la := _label("STADE", 12, Charte.couleur("brume"), "chiffres")
	la.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_child(la)
	l.add_child(_label("%d / 3 · %s" % [st, ["Spécimen", "Éveil", "Forme"][st - 1]], 14, Charte.couleur("or_pale"), "chiffres"))
	var paliers := [1, int(r.get("niveau_eveil", 15)), int(r.get("niveau_forme", 35))]
	var els := Creature.elements(etat)
	var coul := Elements.couleur(str(els[0])) if str(els[0]) != "neutre" else Charte.couleur("or")
	var g := Control.new()
	g.custom_minimum_size.y = 18
	g.draw.connect(func():
		var w := g.size.x
		for k in 3:
			var x0 := w * k / 3.0 + 2.0
			g.draw_rect(Rect2(x0, 5, w / 3.0 - 4.0, 8), coul if k < st else Color("2a3440")))
	_portrait.add_child(g)
	var bouts := HBoxContainer.new()
	_portrait.add_child(bouts)
	for k in 3:
		var lb := _label("niv %d" % paliers[k], 12, Charte.couleur("ivoire") if k < st else Charte.couleur("brume"), "chiffres")
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.horizontal_alignment = [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_RIGHT][k]
		bouts.add_child(lb)
