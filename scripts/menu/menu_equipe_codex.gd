extends "res://scripts/menu/menu_equipe_base.gd"
## Menu Équipe, couche 2 : Journal (quêtes, rumeurs, gravures) et Codex (bêtes, ennemis, éléments). Voir menu_equipe_base.gd.


## Les gravures des bâtisseurs déjà lues (les autres restent à trouver, sans indice).
func _journal_gravures() -> void:
	var table := Donnees.table("gravures", "gravures")
	var lues: Array = table.keys().filter(func(k): return Partie.drapeaux.get("gravure_" + str(k), false))
	_contenu.add_child(_label("GRAVURES DES BÂTISSEURS · %d / %d" % [lues.size(), table.size()], 12, Charte.couleur("brume"), "chiffres"))
	for k in lues:
		var g: Dictionary = table[k]
		_contenu.add_child(_label("%s · %s" % [g.get("nom", k), g.get("zone", "")], 15, Charte.couleur("cristal")))
		var lignes: Array = g.get("lignes", [])
		var t := _label(str(lignes[-1]) if not lignes.is_empty() else "", 13, Charte.couleur("ivoire"))
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_contenu.add_child(t)
		_contenu.add_child(_espace(6))
	_contenu.add_child(_espace(8))


# --- Réserve (toujours accessible) ---


func _onglet_journal() -> void:
	var Chasses = load("res://scripts/systeme/chasses.gd")
	var Empire = load("res://scripts/systeme/empire.gd")
	var quetes := Quetes.journal()
	var chasses: Array = Chasses.journal()
	var empire: Array = Empire.journal()
	var rumeurs: Dictionary = Partie.drapeaux.get("rumeurs", {})
	var gravures := Donnees.table("gravures", "gravures").keys().filter(func(k): return Partie.drapeaux.get("gravure_" + str(k), false))
	var historique: Array = Partie.drapeaux.get("historique_dialogues", [])
	var nombres := {"Quêtes": quetes.filter(func(q): return q.etat != "finie").size(), "Chasses": chasses.filter(func(q): return q.etat != "finie").size(),
		"Empire": empire.size(), "Rumeurs": rumeurs.size(), "Gravures": gravures.size(), "Dialogues": historique.size()}
	var barre := HBoxContainer.new()
	barre.add_theme_constant_override("separation", 4)
	_contenu.add_child(barre)
	for s in SOUS_JOURNAL:
		var nom_s: String = s
		var b := Button.new()
		b.text = "%s  %d" % [nom_s, int(nombres[nom_s])] if int(nombres[nom_s]) > 0 else nom_s
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		b.add_theme_font_size_override("font_size", 15)
		b.add_theme_color_override("font_color", Charte.couleur("cristal") if nom_s == _journal_sous else Charte.couleur("brume"))
		b.add_theme_color_override("font_hover_color", Charte.couleur("ivoire"))
		if nom_s == _journal_sous:
			var st := StyleBoxFlat.new()
			st.bg_color = Color(Charte.couleur("cristal"), 0.10)
			st.border_width_bottom = 2
			st.border_color = Charte.couleur("cristal")
			st.set_content_margin_all(6)
			b.add_theme_stylebox_override("normal", st)
		b.mouse_entered.connect(func(): b.grab_focus())
		b.pressed.connect(func():
			_journal_sous = nom_s
			_maj_contenu())
		barre.add_child(b)
	_contenu.add_child(_espace(6))
	match _journal_sous:
		"Quêtes":
			_journal_quetes(quetes)
		"Chasses":
			if chasses.is_empty():
				_journal_vide("Aucune chasse. Les tableaux de chasse des hameaux en proposent.")
			for q in chasses:
				_note_journal(str(q.nom) + ("  (chassée)" if q.etat == "finie" else ""), "", [str(q.texte)], q.etat == "finie")
		"Empire":
			if empire.is_empty():
				_journal_vide("Rien de noté sur l'Empire des Cendres pour l'instant.")
			for ligne in empire:
				_note_journal("", "", [str(ligne)], false)
		"Rumeurs":
			_journal_rumeurs(rumeurs)
		"Gravures":
			_journal_gravures()
		"Dialogues":
			if historique.is_empty():
				_journal_vide("Les répliques entendues s'afficheront ici, les plus récentes en haut.")
			var dernier := ""
			for i in range(historique.size() - 1, -1, -1):
				var r: Dictionary = historique[i]
				var tete := Partie.remplacer_noms(str(r.get("nom", "")))
				if str(r.get("lieu", "")) != "":
					tete += "  ·  " + str(r.lieu)
				var l := _label(Partie.remplacer_noms(str(r.get("texte", ""))), 14, Charte.couleur("ivoire"), "histoire")
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				if tete != dernier:
					_contenu.add_child(_espace(6))
					_contenu.add_child(_label(tete, 13, load("res://scripts/systeme/boite_dialogue.gd").couleur_nom(str(r.get("nom", ""))), "titre"))
					dernier = tete
				_contenu.add_child(l)


func _journal_vide(t: String) -> void:
	var l := _label(t, 14, Charte.couleur("brume"))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(l)


## Une entrée : titre, ligne d'infos (donneur, lieu), puis les notes (les anciennes grisées).
func _note_journal(titre: String, infos: String, notes: Array, finie: bool) -> void:
	if titre != "":
		_contenu.add_child(_label(Partie.remplacer_noms(titre), 17, Charte.couleur("brume") if finie else Charte.couleur("or_pale"), "titre"))
	if infos != "":
		_contenu.add_child(_label(infos, 12, Charte.couleur("brume"), "chiffres"))
	for i in notes.size():
		var vieille := finie or i < notes.size() - 1
		var t := _label(Partie.remplacer_noms(str(notes[i])), 14, Charte.couleur("brume") if vieille else Charte.couleur("ivoire"), "histoire")
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_contenu.add_child(t)
	_contenu.add_child(_espace(10))


## Le fil principal (SUIVI P-72), en tête du journal : l'étape en cours, puis celles déjà faites.
## Ni marqueur ni distance : seulement ce que le héros a compris de la suite.
func _journal_principale() -> void:
	var P2 = load("res://scripts/systeme/principale.gd")
	if not Partie.drapeaux.get("pacte_fait", false) or P2.etapes().is_empty():
		return
	_titre_section("FIL PRINCIPAL · %d / %d" % [P2.nb_faites(), P2.etapes().size()])
	var e: Dictionary = P2.courante()
	if e.is_empty():
		_note_journal("Au bout du fil", "", ["Toutes les étapes sont faites."], true)
	else:
		_note_journal(str(e.get("titre", "")), "", [str(e.get("journal", ""))], false)
		var oui := str(Partie.drapeaux.get("quete_suivie", "")) == "principale"
		var b := _bouton_ligne("Ne plus afficher à l'écran" if oui else "Afficher à l'écran", "affiché" if oui else "",
			Charte.couleur("cristal") if oui else Charte.couleur("brume"), func():
				Partie.drapeaux["quete_suivie"] = "" if oui else "principale"
				_maj_contenu(),
			func(): _detail.text = "L'étape en cours s'affiche en exploration, sous la carte. Aucune flèche, aucune distance.")
		b.set_meta("cle", "suivre_principale")
		_contenu.add_child(b)
	var faites: Array = P2.faites()
	if not faites.is_empty():
		var noms: PackedStringArray = []
		for f in faites:
			noms.append(str(f.get("titre", "")))
		var l := _label("Fait : " + ", ".join(noms), 13, Charte.couleur("brume"))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.set_meta("principale_faites", faites.size())
		_contenu.add_child(l)
	_contenu.add_child(_espace(10))
	_titre_section("QUÊTES")


func _journal_quetes(liste: Array) -> void:
	_journal_principale()
	if liste.is_empty():
		_journal_vide("Aucune quête pour l'instant. Parlez aux gens.")
		return
	var suivie := str(Partie.drapeaux.get("quete_suivie", ""))
	var titre_fait := false
	for q in liste:
		var finie: bool = q.etat == "finie"
		if finie and not titre_fait:
			_titre_section("TERMINÉES")
			titre_fait = true
		var fiche := Quetes.quete(str(q.id))
		var notes: Array = []
		var j: Dictionary = fiche.get("journal", {})
		if finie and j.has("en_cours"):
			notes.append(str(j.en_cours))
		notes.append(str(q.texte))
		_note_journal(str(q.nom), ("Demandé par %s" % fiche.donneur) if fiche.has("donneur") else "", notes, finie)
		if not finie:
			# Le joueur choisit lui-même d'afficher une quête à l'écran (texte seul, sans flèche).
			var id := str(q.id)
			var oui := id == suivie
			_contenu.add_child(_bouton_ligne("Ne plus afficher à l'écran" if oui else "Afficher à l'écran",
				"affichée" if oui else "", Charte.couleur("cristal") if oui else Charte.couleur("brume"), func():
					Partie.drapeaux["quete_suivie"] = "" if oui else id
					_maj_contenu(),
				func(): _detail.text = "Le texte de cette quête s'affiche en exploration, sous la carte. Aucune flèche, aucune distance : seulement ce que ton héros a noté."))
			_contenu.add_child(_espace(10))


## Rumeurs : ce que les habitants ont raconté, rangé par lieu où on l'a entendu, puis par habitant.
func _journal_rumeurs(rumeurs: Dictionary) -> void:
	if rumeurs.is_empty():
		_journal_vide("Les habitants savent des choses. Ce qu'ils racontent sera noté ici.")
		return
	var par_lieu := {}
	for k in rumeurs:
		var r: Dictionary = rumeurs[k]
		var lieu := str(r.get("lieu", "")) if str(r.get("lieu", "")) != "" else "Ailleurs"
		if not par_lieu.has(lieu):
			par_lieu[lieu] = []
		par_lieu[lieu].append(r)
	for lieu in par_lieu:
		_titre_section(str(lieu).to_upper())
		var liste: Array = par_lieu[lieu]
		liste.sort_custom(func(a, b): return float(a.get("ordre", 0)) > float(b.get("ordre", 0)))
		for r in liste:
			_note_journal("", str(r.get("nom", "")), [" ".join(PackedStringArray(r.get("lignes", [])))], false)


# --- Codex (facultatif : bestiaire, éléments, règles) ---


func _onglet_codex() -> void:
	if _codex_fiche != "":
		_fiche_animal(_codex_fiche)
		return
	var animaux := Donnees.table("animaux", "animaux")
	var vus := 0
	var apprivoises := 0
	for a in animaux:
		if Partie.bestiaire.has(a):
			vus += 1
			if _captures(str(a)) > 0:
				apprivoises += 1
	_titre_section("BESTIAIRE · %d / %d VUS · %d APPRIVOISÉS" % [vus, animaux.size(), apprivoises])
	# Filtres : tous, un élément, ou les apprivoisés.
	var filtres := HBoxContainer.new()
	filtres.add_theme_constant_override("separation", 4)
	_contenu.add_child(filtres)
	for f in ["tous", "feu", "vent", "foudre", "eau", "flore", "terre", "faune", "apprivoises"]:
		var ff: String = f
		var bt := Button.new()
		bt.toggle_mode = true
		bt.button_pressed = _codex_filtre == ff
		bt.focus_mode = Control.FOCUS_ALL
		if ff == "tous":
			bt.text = "Tous"
		elif ff == "apprivoises":
			bt.icon = Icones.symbole("maitrise", 16, Charte.couleur("cristal"))
			bt.tooltip_text = "Apprivoisés seulement"
		else:
			bt.icon = Icones.element(ff, 16, Elements.couleur(ff))
			bt.tooltip_text = Elements.nom(ff)
		bt.pressed.connect(func():
			_codex_filtre = ff
			_maj_contenu())
		filtres.add_child(bt)
	var grille := HFlowContainer.new()
	grille.add_theme_constant_override("h_separation", 6)
	grille.add_theme_constant_override("v_separation", 6)
	_contenu.add_child(grille)
	var premier: Control = null
	var num := 0
	for a in animaux:
		num += 1
		var id: String = a
		var fiche: Dictionary = animaux[id]
		var el := str(fiche.get("affinite", "neutre"))
		var vu := Partie.bestiaire.has(id)
		if _codex_filtre == "apprivoises" and _captures(id) == 0:
			continue
		if _codex_filtre != "tous" and _codex_filtre != "apprivoises" and (not vu or el != _codex_filtre):
			continue
		var v := _vignette(id, num, fiche, vu)
		grille.add_child(v)
		if premier == null:
			premier = v
	var ennemis: Array = Partie.drapeaux.get("codex_ennemis", [])
	if not ennemis.is_empty():
		_titre_section("ADVERSAIRES RENCONTRÉS · %d" % ennemis.size())
		for e in ennemis:
			var eid := str(e)
			var d := Donnees.entree("combattants", "combattants", eid)
			var els: Array = d.get("elements", ["neutre"])
			var el0 := str(els[0]) if not els.is_empty() else "neutre"
			_contenu.add_child(_bouton_ligne(str(d.get("nom", eid)), faiblesses_courtes(d.get("elements", [])), Elements.couleur(el0), func(): pass,
				func(): _detail.text = _codex_ennemi(eid), Icones.element(el0, 18, Elements.couleur(el0))))
	_titre_section("ÉLÉMENTS")
	for el in ["feu", "vent", "foudre", "eau", "flore", "terre", "faune"]:
		var e: String = el
		_contenu.add_child(_bouton_ligne(Elements.nom(e), "", Elements.couleur(e), func(): pass, func(): _detail.text = _codex_element(e),
			Icones.element(e, 18, Elements.couleur(e))))
	# Lexique des altérations : chaque buff, débuff et statut avec son icône, sa règle chiffrée et son cumul.
	_titre_section("LEXIQUE DES ALTÉRATIONS · %d" % Alterations.cles_lexique().size())
	var lecture := _label(str(Donnees.valeur("alterations", "regles", {}).get("lecture", "")), 13, Charte.couleur("brume"))
	lecture.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(lecture)
	for k in Alterations.cles_lexique():
		var cle_a: String = k
		var f_a := Alterations.fiche(cle_a)
		var ex := Alterations.exemple(cle_a)
		var nat_a := str(f_a.get("nature", ""))
		var bouton := _bouton_ligne(str(f_a.get("nom", cle_a)), "stat" if nat_a == "stat" else str(Donnees.valeur("alterations", "natures", {}).get(Alterations.nature(ex), {}).get("nom", "")).to_lower(),
			Charte.couleur("ivoire"), func(): pass, func(): _detail.text = Alterations.fiche_lexique(cle_a), Alterations.texture_effet(ex, 22))
		bouton.set_meta("cle", "alteration:" + cle_a)
		_contenu.add_child(bouton)
	_titre_section("RÈGLES DU PACTE")
	for r in REGLES_CODEX:
		var regle: Array = r
		_contenu.add_child(_bouton_ligne(regle[0], "", Charte.couleur("ivoire"), func(): pass,
			func(): _detail.text = "[b]%s[/b]\n%s" % [regle[0], regle[1]]))
	if premier:
		premier.grab_focus.call_deferred()


## Nombre d'animaux de cette espèce apprivoisés.
func _captures(id: String) -> int:
	return int(Partie.bestiaire.get(id, {}).get("captures", 0))


## Une case du bestiaire : numéro, symbole de l'élément, nom ; « ??? » si jamais vu.
func _vignette(id: String, num: int, fiche: Dictionary, vu: bool) -> Button:
	var el := str(fiche.get("affinite", "neutre"))
	var coul := Elements.couleur(el) if vu else Color("4c5a66")
	var b := Button.new()
	# Infobulle de la vignette : la fiche de l'animal, comme le bas de page.
	Infobulle.dynamique(b, func(): return _detail.text)
	b.custom_minimum_size = Vector2(118, 96)
	b.focus_mode = Control.FOCUS_ALL
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("16202a") if vu else Color("11171e")
	normal.set_corner_radius_all(6)
	normal.border_width_bottom = 3
	normal.border_color = Color(coul, 0.7)
	var on := normal.duplicate() as StyleBoxFlat
	on.bg_color = Color(coul, 0.16)
	on.set_border_width_all(1)
	on.border_width_bottom = 3
	b.add_theme_stylebox_override("normal", normal)
	for etat in ["hover", "focus", "pressed"]:
		b.add_theme_stylebox_override(etat, on)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 6
	v.offset_bottom = -6
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var haut := HBoxContainer.new()
	haut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(haut)
	var n := _label("N° %02d" % num, 11, Charte.couleur("brume"), "chiffres")
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	haut.add_child(n)
	if _captures(id) > 0:
		var sc := TextureRect.new()
		sc.texture = Icones.symbole("maitrise", 12, Charte.couleur("cristal"))
		sc.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		sc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		haut.add_child(sc)
	var ic := TextureRect.new()
	ic.texture = Icones.element(el, 34, coul) if vu else Icones.element("neutre", 34, coul)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ic)
	var nom := _label(str(fiche.get("court", fiche.get("nom", id))) if vu else "???", 14, Charte.couleur("ivoire") if vu else Color("4c5a66"))
	nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nom.clip_text = true
	nom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(nom)
	b.focus_entered.connect(func(): _detail.text = _codex_animal(id))
	b.mouse_entered.connect(func(): _detail.text = _codex_animal(id))
	b.pressed.connect(func():
		if vu:
			_codex_fiche = id
			_maj_contenu())
	return b


## Fiche d'un animal : modèle 3D, puis Résumé, Stats, Éveils et Compétences.
func _fiche_animal(id: String) -> void:
	var f := Donnees.entree("animaux", "animaux", id)
	var el := str(f.get("affinite", "neutre"))
	var coul := Elements.couleur(el)
	var connu := _captures(id) > 0
	var retour := _bouton_ligne("Bestiaire", "Échap", Charte.couleur("cristal"), func():
		_codex_fiche = ""
		_maj_contenu(), func(): pass)
	retour.set_meta("cle", "codex_retour")
	_contenu.add_child(retour)
	var tete := HBoxContainer.new()
	tete.add_theme_constant_override("separation", 8)
	var ic := TextureRect.new()
	ic.texture = Icones.element(el, 26, coul)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	tete.add_child(ic)
	var nom := _label(str(f.get("nom", id)), 24, Charte.couleur("ivoire"), "titre")
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tete.add_child(nom)
	tete.add_child(_label("%s · %s" % [Elements.nom(el), ROLES_CODEX.get(str(f.get("role", "")), str(f.get("role", "")))], 14, coul.lightened(0.15), "chiffres"))
	_contenu.add_child(tete)
	# À gauche le modèle (qui se balance, ou tourne à la souris), à droite les sous-onglets.
	var corps := HBoxContainer.new()
	corps.add_theme_constant_override("separation", 14)
	_contenu.add_child(corps)
	var cadre := Panel.new()
	cadre.custom_minimum_size = Vector2(340, 330)
	cadre.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	cadre.clip_contents = true
	var st := StyleBoxFlat.new()
	st.bg_color = Color("1a2430")
	st.border_color = Color(coul, 0.8)
	st.border_width_bottom = 3
	st.set_corner_radius_all(6)
	cadre.add_theme_stylebox_override("panel", st)
	corps.add_child(cadre)
	var p3 := Portrait3D.new()
	p3.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cadre.add_child(p3)
	p3.montrer_creature(id, 1)
	# Sous-onglets : tout ce qui suit s'ajoute dans la colonne de droite.
	var droite := VBoxContainer.new()
	droite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	droite.add_theme_constant_override("separation", 4)
	corps.add_child(droite)
	var principal := _contenu
	_contenu = droite
	_fiche_animal_vues(id, f, connu)
	_contenu = principal
	retour.grab_focus.call_deferred()


func _fiche_animal_vues(id: String, f: Dictionary, connu: bool) -> void:
	var onglets := HBoxContainer.new()
	onglets.add_theme_constant_override("separation", 4)
	_contenu.add_child(onglets)
	for vue in VUES_CODEX:
		var vv: String = vue
		var bt := Button.new()
		bt.text = vv
		bt.toggle_mode = true
		bt.button_pressed = _codex_vue == vv
		bt.focus_mode = Control.FOCUS_ALL
		bt.pressed.connect(func():
			_codex_vue = vv
			_maj_contenu())
		onglets.add_child(bt)
	_contenu.add_child(_espace(4))
	if _codex_vue != "Résumé" and not connu:
		var l := _label("Apprivoise un %s pour en savoir plus : ses stats, ses éveils et ses compétences se notent ici." % str(f.get("court", f.get("nom", id))).to_lower(), 14, Charte.couleur("brume"))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_contenu.add_child(l)
		return
	match _codex_vue:
		"Résumé":
			_codex_resume(id, f)
		"Stats":
			_codex_stats(id, f)
		"Éveils":
			_codex_eveils(id, f)
		"Compétences":
			_codex_competences(id, f)


func _codex_resume(id: String, f: Dictionary) -> void:
	var info: Dictionary = Partie.bestiaire.get(id, {})
	var lieux: Array = info.get("lieux", [])
	var gris := Charte.couleur("brume").to_html(false)
	var t := "%s\n\n[color=#%s][i]%s[/i][/color]\n\n" % [f.get("nature", ""), gris, f.get("legende", "")]
	t += "[b]Vu à[/b] : %s\n" % (", ".join(PackedStringArray(lieux)) if not lieux.is_empty() else "[color=#%s]lieu non noté[/color]" % gris)
	t += "[b]Apprivoisés[/b] : %d\n" % _captures(id)
	t += "[b]Rangée[/b] : %s\n" % ("avant" if str(f.get("rangee", "avant")) == "avant" else "arrière")
	t += load("res://scripts/monde/detection.gd").texte_codex(id)
	_texte_long(t)


## Stats de l'espèce aux niveaux 1, 20, 40 et 60 (au stade Spécimen, sans amélioration), et sa pente.
func _codex_stats(id: String, f: Dictionary) -> void:
	var niveaux := [1, 20, 40, 60]
	var g := GridContainer.new()
	g.columns = niveaux.size() + 2
	g.add_theme_constant_override("h_separation", 14)
	_contenu.add_child(g)
	g.add_child(_label("STAT", 12, Charte.couleur("brume"), "chiffres"))
	for n in niveaux:
		g.add_child(_label("NIV. %d" % n, 12, Charte.couleur("brume"), "chiffres"))
	g.add_child(_label("ESPÈCE", 12, Charte.couleur("brume"), "chiffres"))
	var fiches := []
	for n in niveaux:
		var c := Creature.nouvelle(id)
		c.niveau = n
		fiches.append(Combattant.creer(Creature.fiche_combat(c, "", str(f.get("rangee", "avant")))))
	var pente: Dictionary = f.get("pente_stats", {})
	for stt in Combattant.ORDRE_STATS:
		var s: String = stt
		g.add_child(_label(str(Combattant.NOMS_STATS.get(s, s)), 14, Charte.couleur("ivoire")))
		for cb in fiches:
			var val = cb.get(s)
			g.add_child(_label(str(int(round(float(val)))) if val != null else "—", 14, Charte.couleur("ivoire"), "chiffres"))
		var pv := float(pente.get(s, 0.0))
		g.add_child(_label(("%+d %%" % int(round(pv * 100.0))) if pv != 0.0 else "", 14, Color("8fd18a") if pv > 0.0 else Color("f29a8f"), "chiffres"))
	var r := Creature.reglages()
	_contenu.add_child(_espace(6))
	_texte_long("[color=#%s]Éveil : toutes les stats (sauf les plates) +%d %%. Forme : +%d %%. Améliorations achetées à moitié prix pour ses stats fortes (pente positive). Niveau maximum %d.[/color]" % [
		Charte.couleur("brume").to_html(false), int(round(float(r.get("stade_bonus", {}).get("2", 0.1)) * 100.0)), int(round(float(r.get("stade_bonus", {}).get("3", 0.2)) * 100.0)), int(r.get("niveau_max", 60))], 13)


## Éveils (un par élément) et forme légendaire, avec leur mythe. Un éveil n'est décrit qu'une fois obtenu.
func _codex_eveils(id: String, f: Dictionary) -> void:
	var obtenus := _eveils_obtenus(id)
	var mythes: Dictionary = f.get("mythes", {})
	var eveils: Dictionary = f.get("eveils", {})
	for e in ["feu", "vent", "foudre", "eau", "flore", "terre", "faune"]:
		var el: String = e
		if not eveils.has(el):
			continue
		var connu: bool = el in obtenus
		var m: Dictionary = mythes.get(el, {})
		var titre := str(eveils[el]) if connu else "Éveil %s : ???" % Elements.nom(el)
		var txt := "[color=#93a0ab]Éveil encore jamais vu. Une créature s'éveille vers l'élément où elle a le plus de points (chaque compétence apprise en donne à son élément).[/color]"
		if connu:
			txt = "[b]%s[/b]\n%s\n\n%s\n[color=#93a0ab]%s[/color]" % [eveils[el], m.get("mythe", ""), m.get("recit", ""), m.get("source", "")]
		var b := _bouton_ligne(titre, Elements.nom(el), Elements.couleur(el) if connu else Color("4c5a66"), func(): pass,
			func(): _detail.text = txt, Icones.element(el, 18, Elements.couleur(el) if connu else Color("4c5a66")))
		_contenu.add_child(b)
	var leg: Dictionary = f.get("legendaire", {})
	if not leg.is_empty():
		var connu_l := "legendaire" in obtenus
		_titre_section("FORME LÉGENDAIRE")
		var txt_l := "[color=#93a0ab]Forme encore jamais vue.[/color]"
		if connu_l:
			txt_l = "[b]%s[/b]\n%s\n%s" % [leg.get("nom", ""), leg.get("effet", ""), leg.get("pouvoir", {}).get("texte", "")]
		_contenu.add_child(_bouton_ligne(str(leg.get("nom", "")) if connu_l else "???", "", Charte.couleur("or_pale") if connu_l else Color("4c5a66"), func(): pass,
			func(): _detail.text = txt_l, Icones.symbole("evolution", 18, Charte.couleur("or_pale") if connu_l else Color("4c5a66"))))


## Éveils déjà obtenus pour cette espèce (créatures de l'équipe, portées et en réserve), gardés dans le bestiaire.
func _eveils_obtenus(id: String) -> Array:
	var info: Dictionary = Partie.bestiaire.get(id, {})
	var l: Array = info.get("eveils", [])
	var toutes: Array = Partie.portees + Partie.reserve
	for h in Partie.equipe:
		toutes.append(Partie.creature(str(h)))
	for c in toutes:
		if c is Dictionary and str(c.get("animal", "")) == id:
			var ev := str(c.get("eveil", ""))
			if ev != "" and not ev in l:
				l.append(ev)
			if str(c.get("forme", {}).get("type", "")) == "legendaire" and not "legendaire" in l:
				l.append("legendaire")
	if Partie.bestiaire.has(id):
		Partie.bestiaire[id]["eveils"] = l
	return l


## Compétences : de départ, de son affinité (proposées en priorité), puis toutes celles qu'il peut apprendre.
func _codex_competences(id: String, f: Dictionary) -> void:
	var r := Creature.reglages()
	var el := str(f.get("affinite", "neutre"))
	_texte_long("[color=#%s]Chaque espèce apprend sa propre liste, à des niveaux fixes. %d actives au plus ; les autres restent au répertoire et se remettent actives hors combat. Chaque compétence apprise donne un point à son élément pour l'éveil.[/color]" % [
		Charte.couleur("brume").to_html(false), int(r.get("max_competences", 6))], 13)
	_titre_section("SA LISTE")
	for x in Creature.liste_apprentissage(id):
		_ligne_comp_codex(str(x[1]), "Niv. %d · " % int(x[0]))
	var toutes := Donnees.table("competences", "competences")
	var depart: Array = f.get("competences_depart", [])
	_titre_section("DE DÉPART")
	for c in depart:
		_ligne_comp_codex(str(c))
	_titre_section("AUTRES DE SON AFFINITÉ %s · PAR LES LEÇONS" % Elements.nom(el).to_upper())
	var autres: Array = []
	for c in toutes:
		var cid := str(c)
		if not toutes[cid].get("creature", false) or cid in depart or Creature.liste_apprentissage(id).any(func(x): return x[1] == cid):
			continue
		if str(toutes[cid].get("element", "")) == el:
			_ligne_comp_codex(cid)
		else:
			autres.append(cid)
	_titre_section("AUTRES · %d" % autres.size())
	autres.sort_custom(func(x, y): return [str(toutes[x].get("element", "")), str(toutes[x].get("nom", ""))] < [str(toutes[y].get("element", "")), str(toutes[y].get("nom", ""))])
	for cid in autres:
		_ligne_comp_codex(cid)


func _ligne_comp_codex(cid: String, avant := "") -> void:
	var comp := Donnees.entree("competences", "competences", cid)
	if comp.is_empty():
		return
	var el := str(comp.get("element", "neutre"))
	var coul := Elements.couleur(el) if el != "neutre" else Charte.couleur("ivoire")
	var faces: Dictionary = comp.get("faces", {})
	var droite := _genre_competence(comp) + ("  · Bon / Chaos" if not faces.is_empty() else "")
	_contenu.add_child(_bouton_ligne(avant + str(comp.get("nom", cid)), droite, coul.lightened(0.1), func(): pass,
		func(): _detail.text = Infobulle.competence(cid), Infobulle.texture_competence(cid)))


func _codex_animal(id: String) -> String:
	if not Partie.bestiaire.has(id):
		return "[color=#93a0ab]Animal encore jamais croisé. Il vit quelque part dans la Tour.[/color]"
	var f := Donnees.entree("animaux", "animaux", id)
	var el := str(f.get("affinite", "neutre"))
	var t := "[color=#%s]%s[/color] · affinité %s · %s\n" % [Elements.couleur(el).to_html(false), f.get("nom", id), Elements.nom(el),
		ROLES_CODEX.get(str(f.get("role", "")), str(f.get("role", "")))]
	var pentes: PackedStringArray = []
	var p: Dictionary = f.get("pente_stats", {})
	for st in p:
		pentes.append("%s %+d %%" % [Combattant.NOMS_STATS.get(st, st), int(round(float(p[st]) * 100.0))])
	if not pentes.is_empty():
		t += "Croissance : %s\n" % ", ".join(pentes)
	t += str(f.get("nature", "")) + "\n[color=#93a0ab]" + str(f.get("legende", "")) + "[/color]"
	t += "\n[color=#%s]Entrée ou clic : ouvrir sa fiche.[/color]" % Charte.couleur("cristal").to_html(false)
	return t


func _codex_ennemi(id: String) -> String:
	var d := Donnees.entree("combattants", "combattants", id)
	var t := "[b]%s[/b]\n" % d.get("nom", id)
	var els: PackedStringArray = []
	for e in d.get("elements", []):
		els.append(Elements.nom(str(e)))
	if not els.is_empty():
		t += "Éléments : %s\n" % ", ".join(els)
	var a := affinites(d.get("elements", []))
	if not a.craint.is_empty():
		t += "Craint : %s\n" % ", ".join(a.craint)
	if not a.resiste.is_empty():
		t += "Résiste : %s" % ", ".join(a.resiste)
	return t


func _codex_element(e: String) -> String:
	var mots := {"domine": [], "legere": [], "neprendpas": [], "nourrit": []}
	var rel: Dictionary = Donnees.table("elements", "relations").get(e, {})
	for cible in rel:
		if mots.has(str(rel[cible])):
			mots[str(rel[cible])].append(Elements.nom(str(cible)))
	var t := "[b][color=#%s]%s[/color][/b] en attaque :\n" % [Elements.couleur(e).to_html(false), Elements.nom(e)]
	var noms := {"domine": "Domine (+1 point)", "legere": "Léger avantage (+0,5)", "neprendpas": "Ne prend pas (−1)", "nourrit": "Nourrit, soigne (−2)"}
	for k in ["domine", "legere", "neprendpas", "nourrit"]:
		if not mots[k].is_empty():
			t += "%s : %s\n" % [noms[k], ", ".join(PackedStringArray(mots[k]))]
	if e == "flore":
		t += "Repousse : une créature Flore regagne %d %% de ses PV max au début de chacun de ses tours.\n" % int(round(float(Donnees.valeur("elements", "repousse_flore", {}).get("part", 0.05)) * 100.0))
	t += "[color=#93a0ab]Les points de chaque élément de la cible s'additionnent : 2 et plus ×2 · 1 ×1,5 · 0,5 ×1,2 · −0,5 ×0,8 · −1 ×0,5 · −2 la cible est soignée.[/color]"
	return t
