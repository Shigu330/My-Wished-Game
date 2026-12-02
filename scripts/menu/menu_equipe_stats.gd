extends "res://scripts/menu/menu_equipe_voies.gd"
## Menu Équipe, couche 5 : Statistiques (tableau, par élément, effets spéciaux, améliorations, infobulles riches). Voir menu_equipe_base.gd.


func _ligne_stats(cells: Array, entete := false, stat := "", icone: Texture2D = null, jauge: Control = null) -> Control:
	var b: Control
	if entete:
		b = PanelContainer.new()
		b.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		var bt := Button.new()
		# Infobulle riche de la stat (titre, valeur, calcul en colonnes, effet) ; le bas de page garde la version courte.
		Infobulle.dynamique(bt, func():
			var riche := _infobulle_riche(stat)
			return riche if riche != null else _detail.text)
		bt.focus_mode = Control.FOCUS_ALL
		bt.custom_minimum_size.y = 32
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color(0, 0, 0, 0)
		normal.border_width_bottom = 1
		normal.border_color = Color("1f2a35")
		var on := normal.duplicate() as StyleBoxFlat
		on.bg_color = Color(Charte.couleur("cristal"), 0.10)
		on.border_width_left = 3
		on.border_color = Charte.couleur("cristal")
		bt.add_theme_stylebox_override("normal", normal)
		for etat in ["focus", "hover", "pressed"]:
			bt.add_theme_stylebox_override(etat, on)
		bt.focus_entered.connect(func(): _detail_stat(stat))
		bt.mouse_entered.connect(func(): bt.grab_focus())
		bt.set_meta("stat", stat)
		b = bt
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -8
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	for i in cells.size():
		var cell: Array = cells[i]
		var l := _label(cell[0], 11 if entete else (19 if i == 4 else (15 if i == 0 else 13)), cell[1], "chiffres" if (entete or i > 0) else "texte")
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.clip_text = true
		var place: Control = l
		if i == 0 and not entete:
			# L'icône de la stat devant son nom.
			var nom_h := HBoxContainer.new()
			nom_h.add_theme_constant_override("separation", 8)
			nom_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ic := TextureRect.new()
			ic.texture = icone
			ic.custom_minimum_size = Vector2(22, 22)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			nom_h.add_child(ic)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nom_h.add_child(l)
			place = nom_h
		place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		place.size_flags_stretch_ratio = COLONNES_STATS[mini(i + (1 if i > 0 else 0), COLONNES_STATS.size() - 1)]
		h.add_child(place)
		if i == 0:
			# Colonne de la jauge (vide dans l'en-tête).
			var j: Control = jauge if jauge != null else Control.new()
			j.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			j.size_flags_stretch_ratio = COLONNES_STATS[1]
			j.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(j)
	if entete:
		b.custom_minimum_size.y = 22
	return b


## Jauge d'une stat en trois segments : base (ivoire), équipement (or), bonus (vert ; un malus raccourcit).
## « reference » est la valeur d'une jauge pleine.
func _jauge_stat(o: Dictionary, reference: float) -> Control:
	var j := Control.new()
	j.custom_minimum_size = Vector2(60, 10)
	j.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var parts := [[maxf(0.0, float(o.base)), Color("cfc8b6")], [maxf(0.0, float(o.equip)), Charte.couleur("or")], [maxf(0.0, float(o.bonus)), Color("9ee6b0")]]
	var malus := minf(0.0, float(o.equip)) + minf(0.0, float(o.bonus))
	j.draw.connect(func():
		var hauteur := 6.0
		var y := (j.size.y - hauteur) / 2.0
		j.draw_rect(Rect2(0, y, j.size.x, hauteur), Color("0d1218"))
		var x := 0.0
		var reste := malus
		for p in parts:
			var v: float = p[0]
			if reste < 0.0:
				var r := minf(v, -reste)
				v -= r
				reste += r
			var w := j.size.x * clampf(v / maxf(reference, 1.0), 0.0, 1.0)
			w = minf(w, j.size.x - x)
			if w > 0.0:
				j.draw_rect(Rect2(x, y, w, hauteur), p[1])
			x += w
		j.draw_rect(Rect2(0, y, j.size.x, hauteur), Color(Charte.couleur("or"), 0.25), false, 1.0))
	return j


## Base, équipement et bonus d'une stat : {base, equip, bonus, total}.
func _origine(s: String) -> Dictionary:
	var e: Dictionary = _c[_sel]
	if e.has("origines") and e.origines.has(s):
		return e.origines[s]
	var c = e.c
	var total: float = c.base(s)
	var depart := total
	if e.modifs.has(s):
		var defaut = load("res://scripts/combat/combattant.gd").new().get(s)
		depart = float(Donnees.entree("combattants", "combattants", _sel).get(s, defaut))
	return {"base": depart, "equip": 0.0, "bonus": total - depart, "total": total}


func _onglet_stats() -> void:
	var gris := Charte.couleur("brume")
	var hid := _heros_sel()
	var am := _am_possible()
	if am:
		# Les points libres en grand, avec leur symbole : la première chose à voir.
		var libres := _am_libres()
		var tete := HBoxContainer.new()
		tete.add_theme_constant_override("separation", 10)
		var coul_p := Charte.couleur("cristal") if libres > 0 else gris
		tete.add_child(Infobulle.icone(Icones.symbole("niveau", 30, coul_p),
			"[b]Points d'amélioration[/b]\n3 par niveau gagné. La n-ième amélioration d'une même stat coûte n points (moitié prix, arrondi au-dessus, si une Voie au rang Initié ou plus compte la stat). Tout se rend hors combat.", 30))
		var nb := _label("%d" % libres, 30, coul_p, "chiffres")
		tete.add_child(nb)
		var sous := _label("POINT%s D'AMÉLIORATION LIBRE%s · %d GAGNÉS" % ["S" if libres > 1 else "", "S" if libres > 1 else "", _am_gagnes()], 12, gris, "chiffres")
		sous.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tete.add_child(sous)
		var legende := RichTextLabel.new()
		legende.bbcode_enabled = true
		legende.fit_content = true
		legende.scroll_active = false
		legende.autowrap_mode = TextServer.AUTOWRAP_OFF
		legende.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		legende.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		legende.add_theme_font_size_override("normal_font_size", 12)
		legende.text = "[right][color=#cfc8b6]■[/color] base  [color=#%s]■[/color] équipement  [color=#9ee6b0]■[/color] bonus[/right]" % Charte.couleur("or").to_html(false)
		tete.add_child(legende)
		_contenu.add_child(tete)
	# Même tableau pour un héros et une créature (mêmes règles d'amélioration), rangé par familles.
	var entete := [["STAT", gris], ["BASE", gris], ["ÉQUIP.", gris], ["BONUS", gris], ["TOTAL", gris], ["AMÉL.", gris]]
	_contenu.add_child(_ligne_stats(entete, true))
	# Jauges : les stats en % sur 100 (Garde sur 40, son plafond) ; les autres sur la plus forte du personnage,
	# pour lire son profil d'un coup d'œil ; les PV sur eux-mêmes.
	var ref_brute := 1.0
	for s0 in ["attaque", "defense", "magie", "resistance", "vitesse", "volonte"]:
		ref_brute = maxf(ref_brute, float(_origine(s0).total))
	var premier: Control = null
	var vert := Color("9ee6b0")
	var eteint := Color("4c5a66")
	var rouge := Color("f29a8f")
	for fam in FAMILLES_STATS:
		var coul_f := Color(str(fam[1]))
		var titre := _label(str(fam[0]), 11, coul_f.darkened(0.1), "chiffres")
		_contenu.add_child(_espace(2))
		_contenu.add_child(titre)
		for s in fam[2]:
			if not s in Combattant.ORDRE_STATS:
				continue
			var o := _origine(s)
			var cells := [
				[Combattant.NOMS_STATS[s], Charte.couleur("ivoire")],
				[_txt(s, o.base), Color("cfc8b6")],
				[_txt(s, o.equip, true) if o.equip != 0.0 else "·", (Charte.couleur("or") if o.equip > 0.0 else rouge) if o.equip != 0.0 else eteint],
				[_txt(s, o.bonus, true) if o.bonus != 0.0 else "·", (vert if o.bonus > 0.0 else rouge) if o.bonus != 0.0 else eteint],
				[_txt(s, o.total), Charte.couleur("ivoire")],
			]
			cells.append(_cellule_amelio(hid, s) if am else ["—", eteint])
			var reference := ref_brute
			if s in Combattant.STATS_PLATES:
				reference = 40.0 if s == "parade" else (200.0 if s == "degats_crit" else 100.0)
			elif s == "pv_max":
				reference = maxf(1.0, float(o.total))
			var ic := Alterations.glyphe(str(Alterations.fiche(s).get("icone", "")), 44, coul_f)
			var l := _ligne_stats(cells, false, s, ic, _jauge_stat(o, reference))
			if am and Voies.ameliorable(s):
				_brancher_amelio(l as Button, hid, s)
			_contenu.add_child(l)
			if premier == null:
				premier = l
	_stats_par_element()
	_stats_speciales()
	_detail_stat(_stat_sel)


## Fiche complète (SUIVI P-69) : les 7 éléments, toujours, même sans bonus. Dégâts infligés
## (bonus d'élément) et dégâts reçus (faiblesses et résistances de ses éléments).
func _stats_par_element() -> void:
	var gris := Charte.couleur("brume")
	var c = _c[_sel].c
	_contenu.add_child(_espace(6))
	_contenu.add_child(_ligne_stats([["PAR ÉLÉMENT", gris], ["", gris], ["", gris], ["INFLIGÉS", gris], ["REÇUS", gris], ["", gris]], true))
	for el in Elements.NOMS:
		if str(el) == "neutre":
			continue
		var bonus := float(c.bonus_elements.get(el, 0.0))
		var recus := Elements.multiplicateur(str(el), c.elements)
		var coul := Elements.couleur(str(el))
		var cells := [
			[Elements.nom(str(el)), coul.lightened(0.15)],
			["", gris], ["", gris],
			["%+d %%" % int(round(bonus * 100.0)) if bonus != 0.0 else "0 %", Color("9ee6b0") if bonus > 0.0 else (Color("f29a8f") if bonus < 0.0 else Color("4c5a66"))],
			[_texte_recus(recus), Color("f29a8f") if recus > 1.0 else (Color("9ee6b0") if recus < 1.0 else Charte.couleur("ivoire"))],
			["", gris],
		]
		_contenu.add_child(_ligne_stats(cells, false, "el:" + str(el), Icones.element(str(el), 44, coul)))


## Dégâts reçus d'un élément : « ×1,5 », ou « nourri » quand le coup le soigne au lieu de le blesser.
func _texte_recus(m: float, long := false) -> String:
	if m < 0.0:
		return ("ils le nourrissent : il est soigné, et sa prochaine action fait +%d %%" % int(round(float(Donnees.valeur("elements", "nourri_elan", {}).get("bonus", 0.15)) * 100.0))) if long else "nourri"
	return "×" + ("%.1f" % m).replace(".", ",")


## Les effets spéciaux (passifs, objets, panoplies, alignement), chacun avec sa valeur. Rien de caché.
func _stats_speciales() -> void:
	var gris := Charte.couleur("brume")
	var c = _c[_sel].c
	var cles: Array = c.speciaux.keys()
	cles.sort_custom(func(a, b): return EffetsSpeciaux.nom(str(a)) < EffetsSpeciaux.nom(str(b)))
	_contenu.add_child(_espace(6))
	_contenu.add_child(_ligne_stats([["EFFETS SPÉCIAUX · %d" % cles.size(), gris], ["", gris], ["", gris], ["", gris], ["VALEUR", gris], ["", gris]], true))
	if cles.is_empty():
		_contenu.add_child(_label("Aucun pour l'instant : ils viennent des passifs, des objets, des panoplies et de l'alignement.", 12, gris))
		return
	for k in cles:
		var v := float(c.speciaux[k])
		_contenu.add_child(_ligne_stats([[EffetsSpeciaux.nom(str(k)), Charte.couleur("ivoire")], ["", gris], ["", gris], ["", gris],
			[EffetsSpeciaux.valeur(str(k), v), Color("9ee6b0")], ["", gris]], false, "sp:" + str(k)))


## Détail d'une ligne « par élément » ou « effet spécial », avec ses sources.
func _detail_special(cle: String) -> void:
	var c = _c[_sel].c
	var sources: Dictionary = _c[_sel].base.get("_sources", {})
	var ivoire := Charte.couleur("ivoire").to_html(false)
	var brume := Charte.couleur("brume").to_html(false)
	var t := ""
	var src_cle := ""
	if cle.begins_with("el:"):
		var el := cle.trim_prefix("el:")
		var bonus := float(c.bonus_elements.get(el, 0.0))
		var recus := Elements.multiplicateur(el, c.elements)
		t = "[b][color=#%s]%s[/color][/b] : ses coups de cet élément font %+d %% ; ceux qu'il reçoit de cet élément : %s (ses éléments : %s)." % [
			Elements.couleur(el).to_html(false), Elements.nom(el), int(round(bonus * 100.0)), _texte_recus(recus, true),
			", ".join(c.elements.map(func(x): return Elements.nom(str(x))))]
		src_cle = "el_" + el
	else:
		var k := cle.trim_prefix("sp:")
		t = "[b][color=#%s]%s %s[/color][/b] : %s." % [ivoire, EffetsSpeciaux.nom(k), EffetsSpeciaux.valeur(k, float(c.speciaux.get(k, 0.0))), EffetsSpeciaux.sens(k)]
		src_cle = k
	var lignes: PackedStringArray = []
	for x in sources.get(src_cle, []):
		lignes.append("%s par %s" % [EffetsSpeciaux.valeur(src_cle if not src_cle.begins_with("el_") else "degats_bonus", float(x[0])), str(x[1])])
	if not lignes.is_empty():
		t += "\n[color=#%s]%s[/color]" % [brume, " · ".join(lignes)]
	elif cle.begins_with("el:"):
		t += "\n[color=#%s]Aucun bonus de cet élément pour l'instant (affixes « Dégâts de … », focus en main gauche, créature liée).[/color]" % brume
	_detail.text = t


## Case « AMÉL. » : nombre d'améliorations achetées et coût de la suivante.
func _cellule_amelio(hid: String, s: String) -> Array:
	if not Voies.ameliorable(s):
		return ["—", Color("4c5a66")]
	var nb := _am_nb(s)
	var cout := _am_cout(s)
	var peut := cout <= _am_libres()
	var t := ("%d ▲ · " % nb if nb > 0 else "") + "+ %d pt" % cout
	return [t, Charte.couleur("cristal") if peut else Color("4c5a66")]


## Valider (clic, Entrée) achète une amélioration ; clic droit ou Retour arrière la rend.
func _brancher_amelio(b: Button, hid: String, s: String) -> void:
	b.set_meta("cle", "stat_" + s)
	b.pressed.connect(func():
		if _am_ameliorer(s):
			_am_rafraichir("stat_" + s)
		else:
			_detail.text += "\n[color=#f29a8f]Pas assez de points libres (il en faut %d).[/color]" % _am_cout(s))
	b.gui_input.connect(func(ev):
		var rendre: bool = (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT) or (
			ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_BACKSPACE)
		if rendre:
			b.accept_event()
			if _am_annuler(s):
				_am_rafraichir("stat_" + s))


func _detail_stat(s: String) -> void:
	if s.begins_with("el:") or s.begins_with("sp:"):
		_detail_special(s)
		return
	_stat_sel = s
	var o := _origine(s)
	var nom: String = Combattant.NOMS_STATS[s]
	var morceaux: PackedStringArray = ["%s de base" % _txt(s, o.base)]
	if o.equip != 0.0:
		morceaux.append("%s d'équipement" % _txt(s, o.equip, true))
	if o.bonus != 0.0:
		morceaux.append("%s de bonus" % _txt(s, o.bonus, true))
	var t := "[b][color=#%s]%s %s[/color][/b] = %s." % [Charte.couleur("ivoire").to_html(false), nom, _txt(s, o.total), " ".join(morceaux)]
	if o.has("lignes"):
		t += "\n[color=#%s]%s[/color]" % [Charte.couleur("brume").to_html(false), " · ".join(PackedStringArray(o.lignes))]
	t += "\n" + str(SENS.get(s, ""))
	if s == "volonte":
		t += " Ici : chaque perte réduite de %d %%." % int(round(100.0 - 10000.0 / (100.0 + o.total)))
	elif s == "defense" or s == "resistance":
		t += " Ici : dégâts reçus ×%s." % ("%.2f" % (30.0 / (30.0 + o.total))).replace(".", ",")
	var hid := _heros_sel()
	if _am_possible() and Voies.ameliorable(s):
		var taille := float(Voies.regles_amelio().get("taille", {}).get(s, 0.0))
		var nb := _am_nb(s)
		var moitie := ""
		if hid != "" and Voies.moitie_prix(hid, s):
			moitie = " (moitié prix grâce à une Voie au rang Initié)"
		elif hid == "" and Creature.moitie_prix(_c[_sel].etat, s):
			moitie = " (moitié prix : une stat forte de son espèce)"
		t += "\n[color=#%s]Amélioration : %s par achat (%d acheté%s). Prochaine : %d point%s%s. Valider pour acheter, clic droit ou Retour arrière pour rendre.[/color]" % [
			Charte.couleur("cristal").to_html(false), _txt(s, taille, true), nb, "s" if nb > 1 else "",
			_am_cout(s), "s" if _am_cout(s) > 1 else "", moitie]
	_detail.text = t


## Infobulle riche d'une ligne du tableau (02/12) : titre (icône, couleur de la famille), valeur en grand,
## calcul ligne par ligne en colonnes, effet en jeu chiffré, amélioration. Le bas de page garde la version courte.
func _infobulle_riche(s: String) -> Control:
	if not _c.has(_sel):
		return null
	var ivoire := Charte.couleur("ivoire")
	var vert := Color("9ee6b0")
	var rouge := Color("f29a8f")
	var gris := Charte.couleur("brume")
	var c = _c[_sel].c
	var d := {}
	if s.begins_with("el:"):
		var el := s.trim_prefix("el:")
		var bonus := float(c.bonus_elements.get(el, 0.0))
		var recus := Elements.multiplicateur(el, c.elements)
		var coul := Elements.couleur(el)
		d = {"titre": Elements.nom(el), "couleur": coul, "icone": Icones.element(el, 26, coul),
			"sous_titre": "PAR ÉLÉMENT · ses éléments : %s" % ", ".join(c.elements.map(func(x): return Elements.nom(str(x)))),
			"valeur": _texte_recus(recus)}
		var lignes := [["Dégâts infligés de cet élément", "%+d %%" % int(round(bonus * 100.0)), vert if bonus > 0.0 else (rouge if bonus < 0.0 else gris)],
			["Dégâts reçus de cet élément", _texte_recus(recus), rouge if recus > 1.0 else (vert if recus < 1.0 else ivoire)]]
		for x in _c[_sel].base.get("_sources", {}).get("el_" + el, []):
			lignes.append(["  par " + str(x[1]), EffetsSpeciaux.valeur("degats_bonus", float(x[0])), vert])
		d.lignes = lignes
		d.effet = "Un coup d'élément %s qui le touche : dégâts ×%s." % [Elements.nom(el), ("%.2f" % recus).replace(".", ",")] if recus >= 0.0 else _maj1(_texte_recus(recus, true)) + "."
		if bonus == 0.0:
			d.note = "Aucun bonus de cet élément pour l'instant (affixes « Dégâts de … », focus en main gauche, créature liée)."
		return Infobulle.riche(d)
	if s.begins_with("sp:"):
		var k := s.trim_prefix("sp:")
		var v := float(c.speciaux.get(k, 0.0))
		d = {"titre": EffetsSpeciaux.nom(k), "couleur": Color("9ee6b0"), "sous_titre": "EFFET SPÉCIAL", "valeur": EffetsSpeciaux.valeur(k, v)}
		var lignes2 := []
		for x in _c[_sel].base.get("_sources", {}).get(k, []):
			lignes2.append([_maj1(str(x[1])), EffetsSpeciaux.valeur(k, float(x[0])), vert])
		if not lignes2.is_empty():
			lignes2.append(["Total", EffetsSpeciaux.valeur(k, v), ivoire])
		d.lignes = lignes2
		d.effet = _maj1(EffetsSpeciaux.sens(k)) + "."
		return Infobulle.riche(d)
	if not s in Combattant.NOMS_STATS:
		return null
	var o := _origine(s)
	var coul_f := Charte.couleur("or")
	var fam_nom := ""
	for fam in FAMILLES_STATS:
		if s in fam[2]:
			coul_f = Color(str(fam[1]))
			fam_nom = str(fam[0])
	d = {"titre": str(Combattant.NOMS_STATS[s]), "couleur": coul_f, "sous_titre": fam_nom,
		"icone": Alterations.glyphe(str(Alterations.fiche(s).get("icone", "")), 26, coul_f), "valeur": _txt(s, o.total)}
	# Le calcul, une source par ligne : « +14 par Tunique de lin » devient [Tunique de lin | +14].
	var lignes3 := [["Base", _txt(s, o.base), Color("cfc8b6")]]
	for brut in o.get("lignes", []):
		var t := str(brut)
		if t.ends_with(" de départ"):
			continue
		var i := t.find(" par ")
		if i > 0:
			var val := t.substr(0, i)
			lignes3.append([_maj1(t.substr(i + 5)), val, rouge if val.begins_with("-") or val.begins_with("−") else vert])
		else:
			lignes3.append([t, "", gris])
	if o.equip != 0.0 and o.get("lignes", []).is_empty():
		lignes3.append(["Équipement", _txt(s, o.equip, true), Charte.couleur("or")])
	if o.bonus != 0.0 and o.get("lignes", []).is_empty():
		lignes3.append(["Bonus", _txt(s, o.bonus, true), vert if o.bonus > 0.0 else rouge])
	lignes3.append(["Total", _txt(s, o.total), ivoire])
	d.lignes = lignes3
	var effet := str(SENS.get(s, ""))
	if s == "volonte":
		effet += " Ici : chaque perte réduite de %d %%." % int(round(100.0 - 10000.0 / (100.0 + o.total)))
	elif s == "defense" or s == "resistance":
		effet += " Ici : dégâts reçus ×%s." % ("%.2f" % (30.0 / (30.0 + o.total))).replace(".", ",")
	d.effet = effet
	if _am_possible() and Voies.ameliorable(s):
		var taille := float(Voies.regles_amelio().get("taille", {}).get(s, 0.0))
		var nb := _am_nb(s)
		d.note = "[color=#%s]Amélioration : %s par achat · %d acheté%s · prochaine : %d point%s (libres : %d).[/color]" % [
			Charte.couleur("cristal").to_html(false), _txt(s, taille, true), nb, "s" if nb > 1 else "", _am_cout(s), "s" if _am_cout(s) > 1 else "", _am_libres()]
	return Infobulle.riche(d)


# --- Améliorations : un héros (voies.gd) ou une créature (creature.gd), mêmes règles ---


func _am_possible() -> bool:
	return _heros_sel() != "" or (_c.has(_sel) and _c[_sel].has("etat"))


func _am_libres() -> int:
	return Voies.points_libres(_heros_sel()) if _heros_sel() != "" else Creature.points_libres(_c[_sel].etat)


func _am_gagnes() -> int:
	return Voies.points_gagnes(_heros_sel()) if _heros_sel() != "" else Creature.points_gagnes(_c[_sel].etat)


func _am_nb(s: String) -> int:
	return int(Voies.ameliorations(_heros_sel()).get(s, 0)) if _heros_sel() != "" else int(_c[_sel].etat.get("ameliorations", {}).get(s, 0))


func _am_cout(s: String) -> int:
	return Voies.cout_amelio(_heros_sel(), s) if _heros_sel() != "" else Creature.cout_amelio(_c[_sel].etat, s)


func _am_ameliorer(s: String) -> bool:
	return Voies.ameliorer(_heros_sel(), s) if _heros_sel() != "" else Creature.ameliorer(_c[_sel].etat, s)


func _am_annuler(s: String) -> bool:
	return Voies.annuler_amelio(_heros_sel(), s) if _heros_sel() != "" else Creature.annuler_amelio(_c[_sel].etat, s)


func _am_rafraichir(garder: String) -> void:
	if _heros_sel() != "":
		_rafraichir(_sel, garder)
		return
	_recalculer_creature()
	_maj_contenu()
	for b in _contenu.get_children():
		if b is Button and b.get_meta("cle", "") == garder:
			b.grab_focus.call_deferred()
			return


# --- Compétences ---
