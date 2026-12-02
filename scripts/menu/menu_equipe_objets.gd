extends "res://scripts/menu/menu_equipe_codex.gd"
## Menu Équipe, couche 3 : Équipement (héros et créature), Réserve et Sac (objets, besace, actions). Voir menu_equipe_base.gd.


func _onglet_equipement() -> void:
	var id := _heros_sel()
	if id == "":
		_equipement_creature()
		return
	if _emplacement_choisi != "":
		_liste_pieces(id, _emplacement_choisi)
		return
	if not _auto_apercu.is_empty():
		_apercu_auto(id)
		return
	var e := Voies.etat(id)
	_contenu.add_child(_label("Voie principale : %s" % Voies.voie(str(e.voie)).get("nom", ""), 16, Charte.couleur("or_pale"), "titre"))
	var aide := _label("Hors de sa Voie, une pièce perd 15 % de ses stats de base (un passif Maniement l'évite). Entrée : changer.", 13, Charte.couleur("brume"))
	aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(aide)
	var auto := _bouton_ligne("Auto-équiper…", "aperçu avant de valider", Charte.couleur("cristal"),
		func():
			_auto_apercu = AutoEquiper.proposer(id)
			_maj_contenu(),
		func(): _detail.text = "Cherche la meilleure tenue parmi ce que %s porte et ce qu'il y a dans le sac, pour son rôle (%s) et sa rangée, panoplies comprises. Rien ne change avant que tu valides. Les pièces maudites ne sont jamais proposées." % [Partie.nom_heros(id), Voies.voie(str(e.voie)).get("role", "")])
	auto.set_meta("cle", "auto_equiper")
	_contenu.add_child(auto)
	_contenu.add_child(_espace(6))
	var premier: Button = null
	for em in Voies.EMPLACEMENTS:
		var o := str(e.equipement.get(em, ""))
		var nom := Voies.nom_piece(o) if o != "" else "—"
		var perte := o != "" and not Voies.manie(id, o)
		var emm: String = em
		var b := _bouton_ligne("%s : %s" % [Voies.NOMS_EMPLACEMENTS[em], nom], ("hors Voie −15 %  · " if perte else "") + (("ilvl %d" % Qualite.ilvl(o)) if o != "" else ""),
			Qualite.couleur(o) if o != "" else Charte.couleur("brume"),
			func():
				_emplacement_choisi = emm
				_maj_contenu(),
			func(): _detail.text = _texte_piece(id, o) if o != "" else "Emplacement vide. Entrée : choisir une pièce du sac.",
			Icones.objet(o) if o != "" else null,
			Infobulle.objet(o, id, em) if o != "" else "", Qualite.couleur(o) if o != "" else Color(0, 0, 0, 0))
		b.set_meta("cle", "em_" + em)
		_contenu.add_child(b)
		if premier == null:
			premier = b
	if premier:
		premier.grab_focus.call_deferred()


## Aperçu de l'auto-équiper : chaque changement (ancienne → nouvelle pièce), les écarts de la fiche,
## les panoplies complétées ; Valider pose la tenue, Annuler ne change rien.
func _apercu_auto(id: String) -> void:
	var pr := _auto_apercu
	var e := Voies.etat(id)
	var rangee := str(e.get("rangee", "avant"))
	_contenu.add_child(_label("Auto-équiper — aperçu", 18, Charte.couleur("or_pale"), "titre"))
	var info := _label("Rôle %s, rangée %s : la tenue qui donne la meilleure fiche pour ce rôle, panoplies comprises (poids dans donnees/auto_equiper.json)." % [
		Voies.voie(str(e.voie)).get("role", ""), "avant" if rangee == "avant" else "arrière"], 13, Charte.couleur("brume"))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(info)
	var premier: Button = null
	if (pr.changements as Array).is_empty():
		_contenu.add_child(_label("Rien à changer : la tenue portée est déjà la meilleure trouvée.", 15, Charte.couleur("ivoire")))
	else:
		for c in pr.changements:
			var av: String = c.avant
			var ap: String = c.apres
			# Chaque nom dans la couleur de sa propre qualité.
			var nom_bb := func(o: String) -> String:
				return ("[color=#%s]%s[/color]" % [Qualite.hexa(o), Voies.nom_piece(o)]) if o != "" else "[color=#%s]—[/color]" % Charte.couleur("brume").to_html(false)
			var l := RichTextLabel.new()
			l.bbcode_enabled = true
			l.fit_content = true
			l.scroll_active = false
			l.add_theme_font_size_override("normal_font_size", 15)
			l.text = "[color=#%s]%s :[/color] %s  →  %s" % [Charte.couleur("brume").to_html(false), Voies.NOMS_EMPLACEMENTS[c.em], nom_bb.call(av), nom_bb.call(ap)]
			l.set_meta("changement", c.em)
			_contenu.add_child(l)
		var panos := {}
		for em in pr.tenue:
			var pn := str(Voies.objet(str(pr.tenue[em])).get("panoplie", ""))
			if pn != "":
				panos[pn] = int(panos.get(pn, 0)) + 1
		for pn in panos:
			if int(panos[pn]) >= 2:
				_contenu.add_child(_label("Panoplie %s : %d pièces" % [Donnees.entree("artisanat", "panoplies", pn).get("nom", pn), int(panos[pn])], 14, Charte.couleur("cristal")))
		var d := RichTextLabel.new()
		d.bbcode_enabled = true
		d.fit_content = true
		d.scroll_active = false
		d.text = "Fiche : " + Voies.texte_deltas(pr.deltas)
		d.add_theme_font_size_override("normal_font_size", 15)
		_contenu.add_child(d)
		var v := _bouton_ligne("Valider", "%d changement%s" % [(pr.changements as Array).size(), "s" if (pr.changements as Array).size() > 1 else ""], Charte.couleur("cristal"),
			func():
				if not AutoEquiper.appliquer(id, pr):
					Journal.info("Le sac a changé depuis l'aperçu : relance l'auto-équiper.")
				_auto_apercu = {}
				_recalculer(id)
				_maj_contenu(),
			func(): pass)
		v.set_meta("cle", "auto_valider")
		_contenu.add_child(v)
		premier = v
	var a := _bouton_ligne("Annuler", "", Charte.couleur("brume"), func():
		_auto_apercu = {}
		_maj_contenu(), func(): pass)
	a.set_meta("cle", "auto_annuler")
	_contenu.add_child(a)
	if premier == null:
		premier = a
	premier.grab_focus.call_deferred()


## Créature : deux emplacements, Harnais et Charme.
func _equipement_creature() -> void:
	var etat: Dictionary = _c[_sel].get("etat", {})
	if etat.is_empty():
		return
	var aide := _label("Une créature porte un Harnais (DÉF, RÉS, PV) et un Charme (évolution, fusion, dégâts d'un élément). Entrée : changer.", 13, Charte.couleur("brume"))
	aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(aide)
	var premier: Button = null
	if _emplacement_choisi != "":
		var em_c := _emplacement_choisi
		_contenu.add_child(_label("%s — choisir" % Creature.NOMS_EMPLACEMENTS.get(em_c, em_c), 18, Charte.couleur("or_pale"), "titre"))
		for o in Partie.inventaire.keys():
			var oo := str(o)
			if str(Voies.objet(oo).get("equipement", {}).get("emplacement", "")) != em_c or int(Partie.inventaire[o]) <= 0:
				continue
			var b := _bouton_ligne("%s ×%d" % [Voies.nom_piece(oo), int(Partie.inventaire[o])], "ilvl %d" % Qualite.ilvl(oo), Qualite.couleur(oo),
				func():
					Creature.equiper(etat, em_c, oo)
					_emplacement_choisi = ""
					_recalculer_creature()
					_maj_contenu(),
				func(): _detail.text = "[b][color=#%s]%s[/color][/b]\n%s\n%s" % [Qualite.hexa(oo), Voies.objet(oo).get("nom", oo), Voies.resume_piece(oo) + _texte_charme(oo), Voies.objet(oo).get("desc", "")],
				Icones.objet(oo), Infobulle.objet(oo) + _charme_bb(oo), Qualite.couleur(oo))
			_contenu.add_child(b)
			if premier == null:
				premier = b
		if str(Creature.equipement(etat).get(em_c, "")) != "":
			_contenu.add_child(_bouton_ligne("Retirer", "", Charte.couleur("brume"), func():
				Creature.equiper(etat, em_c, "")
				_emplacement_choisi = ""
				_recalculer_creature()
				_maj_contenu(), func(): pass))
		_contenu.add_child(_bouton_ligne("← Retour", "", Charte.couleur("brume"), func():
			_emplacement_choisi = ""
			_maj_contenu(), func(): pass))
		if premier == null:
			_detail.text = "Rien dans le sac pour cet emplacement. Les boutiques en ont."
	else:
		for em in Creature.EMPLACEMENTS:
			var o := str(Creature.equipement(etat).get(em, ""))
			var emm: String = em
			var b := _bouton_ligne("%s : %s" % [Creature.NOMS_EMPLACEMENTS[em], Voies.nom_piece(o) if o != "" else "—"], ("ilvl %d" % Qualite.ilvl(o)) if o != "" else "",
				Qualite.couleur(o) if o != "" else Charte.couleur("brume"),
				func():
					_emplacement_choisi = emm
					_maj_contenu(),
				func(): _detail.text = ("[b][color=#%s]%s[/color][/b]\n%s" % [Qualite.hexa(o), Voies.objet(o).get("nom", o), Voies.resume_piece(o) + _texte_charme(o)]) if o != "" else "Emplacement vide. Entrée : choisir une pièce du sac.",
				Icones.objet(o) if o != "" else null, (Infobulle.objet(o) + _charme_bb(o)) if o != "" else "", Qualite.couleur(o) if o != "" else Color(0, 0, 0, 0))
			_contenu.add_child(b)
			if premier == null:
				premier = b
	if premier:
		premier.grab_focus.call_deferred()


## Effets propres aux créatures d'un charme, en clair.
func _texte_charme(o: String) -> String:
	var cr: Dictionary = Voies.objet(o).get("equipement", {}).get("creature", {})
	var t: PackedStringArray = []
	if cr.has("points_evolution"):
		t.append("points d'évolution +%d %%" % int(round(float(cr.points_evolution) * 100.0)))
	if cr.has("jauge_fusion"):
		t.append("jauge de fusion +%d %%" % int(round(float(cr.jauge_fusion) * 100.0)))
	for el in cr.get("degats_element", {}):
		t.append("dégâts %s +%d %%" % [Elements.nom(str(el)), int(round(float(cr.degats_element[el]) * 100.0))])
	return (" · " + ", ".join(t)) if not t.is_empty() else ""


## Les effets de créature d'un charme, en fin d'infobulle.
func _charme_bb(o: String) -> String:
	var t := _texte_charme(o).trim_prefix(" · ")
	return ("\n[color=#%s]Sur une créature : %s[/color]" % [Charte.couleur("cristal").to_html(false), t]) if t != "" else ""


## Recalcule la fiche de la créature choisie après un changement d'équipement.
func _recalculer_creature() -> void:
	var entree := _entree()
	var etat: Dictionary = _c[_sel].etat
	var fc := Creature.fiche_combat(etat, str(entree.get("id_heros", "")), Creature.animal(etat.animal).get("rangee", "avant"))
	_c[_sel] = {"c": Combattant.creer(fc), "base": fc, "modifs": {}, "etat": etat}
	_maj_portrait()


func _texte_piece(id: String, o: String) -> String:
	var ob := Voies.objet(o)
	var t := Icones.bb_objet(o, 72)
	t += "[b][color=#%s]%s[/color][/b] · ilvl %d\n%s\n%s" % [Qualite.hexa(o), Voies.nom_piece(o), Qualite.ilvl(o), Voies.resume_piece(o), ob.get("desc", "")]
	if not Voies.manie(id, o):
		t += "\n[color=#f29a8f]Hors de la Voie principale : −15 % des stats de base.[/color]"
	var pano := str(ob.get("panoplie", ""))
	if pano != "":
		var n := 0
		for em in Voies.EMPLACEMENTS:
			if str(Voies.objet(str(Voies.etat(id).equipement.get(em, ""))).get("panoplie", "")) == pano:
				n += 1
		t += "\n\n" + Voies.texte_panoplie(pano, n)
	return t


func _retour_emplacements(em: String) -> void:
	_emplacement_choisi = ""
	_maj_contenu()
	for b in _contenu.get_children():
		if b is Button and b.get_meta("cle", "") == "em_" + em:
			b.grab_focus.call_deferred()


func _liste_pieces(id: String, em: String) -> void:
	_contenu.add_child(_label("%s — choisir" % Voies.NOMS_EMPLACEMENTS[em], 18, Charte.couleur("or_pale"), "titre"))
	var premier: Button = null
	var e := Voies.etat(id)
	for o in Partie.inventaire.keys():
		if not em in Voies.emplacements_de(str(o)):
			continue
		var oo := str(o)
		var deltas := Voies.comparer_sur(id, oo, em)
		var b := _bouton_ligne("%s ×%d" % [Voies.nom_piece(oo), int(Partie.inventaire[o])], ("hors Voie −15 %  · " if not Voies.manie(id, oo) else "") + "ilvl %d" % Qualite.ilvl(oo),
			Qualite.couleur(oo),
			func():
				Voies.equiper(id, em, oo)
				_recalculer(id)
				_retour_emplacements(em),
			func(): _detail.text = _texte_piece(id, oo) + "\nSi tu la portes : " + Voies.texte_deltas(deltas),
			Icones.objet(oo), Infobulle.objet(oo, id, em), Qualite.couleur(oo))
		_contenu.add_child(b)
		if premier == null:
			premier = b
	if e.equipement.has(em):
		var b := _bouton_ligne("Retirer %s" % Voies.objet(str(e.equipement[em])).get("nom", ""), "", Charte.couleur("brume"),
			func():
				Voies.equiper(id, em, "")
				_recalculer(id)
				_retour_emplacements(em),
			func(): _detail.text = "La pièce retourne dans le sac.")
		_contenu.add_child(b)
		if premier == null:
			premier = b
	var r := _bouton_ligne("← Retour", "", Charte.couleur("brume"), func(): _retour_emplacements(em), func(): _detail.text = "")
	_contenu.add_child(r)
	if premier == null:
		premier = r
		_detail.text = "Rien dans le sac pour cet emplacement. Les boutiques et les coffres en ont."
	premier.grab_focus.call_deferred()


func _onglet_reserve() -> void:
	var pleines := Partie.portees.size() >= Partie.MAX_PORTEES
	_contenu.add_child(_label("CRÉATURES PORTÉES · %d / %d   ·   RÉSERVE · %d" % [Partie.portees.size(), Partie.MAX_PORTEES, Partie.reserve.size()],
		12, Charte.couleur("brume"), "chiffres"))
	var aide := _label("On ne porte que %d créatures en plus de celle de chaque héros. Les autres attendent ici, disponibles partout et à tout moment. Entrée : emporter. Une créature portée se renvoie ici depuis sa fiche." % Partie.MAX_PORTEES, 13, Charte.couleur("brume"))
	aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(aide)
	_contenu.add_child(_espace(4))
	if Partie.reserve.is_empty():
		_contenu.add_child(_label("La réserve est vide. Quand les créatures portées sont au complet, les nouvelles captures arrivent ici.", 14, Charte.couleur("brume")))
		return
	# Triée par niveau, puis par nom.
	var ordre: Array = range(Partie.reserve.size())
	ordre.sort_custom(func(a, b):
		var ca: Dictionary = Partie.reserve[a]
		var cb: Dictionary = Partie.reserve[b]
		return int(ca.niveau) > int(cb.niveau) if int(ca.niveau) != int(cb.niveau) else Creature.nom(ca) < Creature.nom(cb))
	var premier: Button = null
	for i in ordre:
		var rc: Dictionary = Partie.reserve[i]
		if Creature.animal(str(rc.get("animal", ""))).is_empty():
			continue
		var els := Creature.elements(rc)
		var el := str(els[0])
		var ii: int = i
		var b := _bouton_ligne(Creature.nom(rc), "niv %d · stade %d · %s" % [int(rc.niveau), Creature.stade(rc), Elements.nom(el)],
			Elements.couleur(el).lightened(0.1) if el != "neutre" else Charte.couleur("ivoire"),
			func():
				if Partie.portees.size() >= Partie.MAX_PORTEES:
					_detail.text = "[color=#f29a8f]Les créatures portées sont au complet (%d / %d) : renvoie d'abord l'une d'elles en réserve, depuis sa fiche.[/color]" % [Partie.portees.size(), Partie.MAX_PORTEES]
					return
				Partie.portees.append(Partie.reserve[ii])
				Partie.reserve.remove_at(ii)
				_rouvrir("Réserve"),
			func(): _detail.text = _texte_reserve(rc, pleines), Icones.element(el, 16, Elements.couleur(el)))
		var rangee_r := HBoxContainer.new()
		rangee_r.add_theme_constant_override("separation", 4)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rangee_r.add_child(b)
		var br := Button.new()
		br.text = "✎"
		br.tooltip_text = "Renommer %s" % Creature.nom(rc)
		br.flat = true
		br.add_theme_font_size_override("font_size", 15)
		br.add_theme_color_override("font_color", Charte.couleur("brume"))
		var er := {"cle": "reserve_%d" % ii, "creature": true, "reserve": ii, "id_heros": ""}
		br.pressed.connect(func():
			br.visible = false
			b.visible = false
			rangee_r.add_child(_editeur_nom(_nom_actuel(er), _nom_de_base(er), func(n: String) -> String: return _renommer(er, n), func(): _rouvrir("Réserve"))))
		rangee_r.add_child(br)
		_contenu.add_child(rangee_r)
		if premier == null:
			premier = b
	if premier:
		premier.grab_focus.call_deferred()


## Fiche résumée d'une créature de la réserve : stats, compétences, évolution.
func _texte_reserve(rc: Dictionary, pleines: bool) -> String:
	var f := Creature.fiche_combat(rc, "", Creature.animal(rc.animal).get("rangee", "avant"))
	var a := Creature.animal(rc.animal)
	var t := "[b][color=#%s]%s[/color][/b] · %s · niveau %d · rangée %s\n" % [Charte.couleur("ivoire").to_html(false), Creature.nom(rc), a.get("nom", rc.animal),
		int(rc.niveau), "avant" if str(a.get("rangee", "avant")) == "avant" else "arrière"]
	var st: PackedStringArray = []
	for s in ["pv_max", "attaque", "defense", "magie", "resistance", "vitesse"]:
		st.append("%s %d" % [Voies.NOMS_STATS_COURTS.get(s, s), int(f.get(s, 0))])
	t += " · ".join(st) + "\n"
	var cs: PackedStringArray = []
	for c in f.get("competences_toutes", []):
		cs.append(str(Donnees.entree("competences", "competences", str(c)).get("nom", c)))
	t += "Compétences : %s\n" % ", ".join(cs)
	t += Creature.description_evolution(rc)
	t += "\n[color=#%s]%s[/color]" % [Charte.couleur("cristal").to_html(false), "Portées au complet : renvoie d'abord une créature en réserve." if pleines else "Entrée : l'emporter avec toi."]
	return t


# --- Sac (commun au groupe) ---


func _onglet_sac() -> void:
	_contenu.add_child(_label("Éclats : %d" % Partie.argent, 20, Charte.couleur("or_pale"), "titre"))
	var Butin := load("res://scripts/systeme/butin.gd")
	_contenu.add_child(_label("Persévérance : +%d · chance d'une pièce par ennemi normal : %d %%" % [Butin.perseverance(), int(Butin.chance("ennemi"))], 14, Charte.couleur("brume"), "chiffres"))
	if Partie.exigeant:
		_contenu.add_child(_label("Mode Exigeant · Destin : %d / %d" % [Partie.destin, Partie.DESTIN_MAX], 16, Charte.couleur("empire"), "chiffres"))
	var table := Donnees.table("objets", "objets")
	# Besace de combat du héros choisi : ce qu'il peut sortir en combat.
	var hb := _heros_besace()
	var br := Voies.besace_regles()
	if hb != "":
		var noms_b: PackedStringArray = []
		for ob in Voies.besace(hb):
			noms_b.append(str(table.get(ob, {}).get("nom", ob)))
		var lb := _label("Besace de %s (%d / %d) : %s" % [Partie.nom_heros(str(hb)), noms_b.size(), int(br.get("emplacements", 6)),
			", ".join(noms_b) if not noms_b.is_empty() else "vide, il n'aura aucun objet en combat"], 14, Charte.couleur("cristal"), "chiffres")
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_contenu.add_child(lb)
		_contenu.add_child(_label("En combat, chaque héros n'utilise que les objets de sa besace, %d de chacun au plus. Change de personnage pour régler la besace d'un autre." % int(br.get("par_emplacement", 5)), 13, Charte.couleur("brume")))
	_sac_categories()
	var ids: Array = Partie.inventaire.keys().filter(func(i): return int(Partie.inventaire[i]) > 0 and (_sac_sous == "Tout" or categorie_sac(str(i)) == _sac_sous))
	if ids.is_empty():
		_contenu.add_child(_label("Le sac est vide." if Partie.inventaire.is_empty() else "Rien dans cette catégorie.", 14, Charte.couleur("brume")))
		return
	_contenu.add_child(_label("Clic, clic droit, Entrée ou bouton A sur un objet : ses actions. Survol : sa fiche complète.", 13, Charte.couleur("brume")))
	# Par catégorie (combat, équipement, matériaux, quête), puis de la meilleure qualité à la plus simple, puis par nom.
	ids.sort_custom(func(a, b):
		var ca := SOUS_SAC.find(categorie_sac(str(a)))
		var cb := SOUS_SAC.find(categorie_sac(str(b)))
		if ca != cb:
			return ca < cb
		if Qualite.rang(str(a)) != Qualite.rang(str(b)):
			return Qualite.rang(str(a)) > Qualite.rang(str(b))
		return str(table.get(a, {}).get("nom", a)) < str(table.get(b, {}).get("nom", b)))
	var garde: Button = null
	var premier: Button = null
	for id in ids:
		var b := _ligne_sac(str(id), hb)
		_contenu.add_child(b)
		if premier == null:
			premier = b
		if str(id) == _sac_garder:
			garde = b
	(garde if garde else premier).grab_focus.call_deferred()


func _sac_categories() -> void:
	var barre := HBoxContainer.new()
	barre.add_theme_constant_override("separation", 4)
	_contenu.add_child(barre)
	for s in SOUS_SAC:
		var nom_s: String = s
		var nb := 0
		for i in Partie.inventaire:
			if int(Partie.inventaire[i]) > 0 and (nom_s == "Tout" or categorie_sac(str(i)) == nom_s):
				nb += 1
		var b := Button.new()
		b.text = "%s  %d" % [nom_s, nb]
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		b.set_meta("sous_sac", nom_s)
		b.add_theme_font_size_override("font_size", 15)
		b.add_theme_color_override("font_color", Charte.couleur("cristal") if nom_s == _sac_sous else Charte.couleur("brume"))
		b.add_theme_color_override("font_hover_color", Charte.couleur("ivoire"))
		if nom_s == _sac_sous:
			var st := StyleBoxFlat.new()
			st.bg_color = Color(Charte.couleur("cristal"), 0.10)
			st.border_width_bottom = 2
			st.border_color = Charte.couleur("cristal")
			st.set_content_margin_all(6)
			b.add_theme_stylebox_override("normal", st)
		b.mouse_entered.connect(func(): b.grab_focus())
		b.pressed.connect(func():
			_sac_sous = nom_s
			_sac_garder = ""
			_maj_contenu())
		barre.add_child(b)
	_contenu.add_child(_espace(4))


## Une ligne d'objet du sac : case colorée par la qualité, nom, ilvl, description courte ;
## infobulle complète au survol ; clic (gauche ou droit), Entrée ou A : le menu de ses actions.
func _ligne_sac(id: String, hb: String) -> Button:
	var o := Donnees.entree("objets", "objets", id)
	var bt := Button.new()
	Infobulle.sur_bouton(bt, Infobulle.objet(id, hb if hb != "" else _heros_sel()), Qualite.couleur(id))
	bt.focus_mode = Control.FOCUS_ALL
	bt.set_meta("objet", id)
	bt.custom_minimum_size.y = 58
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.border_width_bottom = 1
	normal.border_color = Color("1f2a35")
	var on := normal.duplicate() as StyleBoxFlat
	on.bg_color = Color(Qualite.couleur(id), 0.10)
	on.border_width_left = 3
	on.border_color = Qualite.couleur(id)
	bt.add_theme_stylebox_override("normal", normal)
	for etat in ["focus", "hover", "pressed"]:
		bt.add_theme_stylebox_override(etat, on)
	bt.mouse_entered.connect(func(): bt.grab_focus())
	bt.focus_entered.connect(func(): Sons.jouer("ui_deplacer", 0.0))
	bt.pressed.connect(func(): ouvrir_actions(id, bt))
	bt.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			bt.accept_event()
			ouvrir_actions(id, bt))
	var rang := HBoxContainer.new()
	rang.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rang.offset_left = 6
	rang.offset_right = -8
	rang.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rang.add_theme_constant_override("separation", 10)
	rang.add_child(Icones.case_objet(id, 44, int(Partie.inventaire.get(id, 0))))
	var textes := VBoxContainer.new()
	textes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	textes.alignment = BoxContainer.ALIGNMENT_CENTER
	textes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	textes.add_theme_constant_override("separation", 0)
	var ilvl := Qualite.ilvl(id)
	var titre := _label(Voies.nom_piece(id) if o.has("equipement") else str(o.get("nom", id)), 16, Qualite.couleur(id))
	titre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	textes.add_child(titre)
	var d := _label(str(o.get("desc", "")), 13, Charte.couleur("brume"))
	d.clip_text = true
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	textes.add_child(d)
	rang.add_child(textes)
	var dr := _label(("ilvl %d" % ilvl) if ilvl >= 0 else (categorie_sac(id).to_lower() if categorie_sac(id) != "Matériaux" else ""), 14, Charte.couleur("brume"), "chiffres")
	if hb != "" and id in Voies.besace(hb):
		dr.text = "besace  " + dr.text
		dr.add_theme_color_override("font_color", Charte.couleur("cristal"))
	dr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dr.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rang.add_child(dr)
	bt.add_child(rang)
	return bt


## Les actions possibles sur un objet du sac : [{texte, action: Callable}]. Le menu les montre dans cet ordre.
func actions_objet(id: String, hb := "") -> Array:
	var l: Array = []
	var o := Donnees.entree("objets", "objets", id)
	if int(Partie.inventaire.get(id, 0)) <= 0:
		return l
	if hb == "":
		hb = _heros_besace()
	# Objet de combat : dans la besace du héros choisi, ou non.
	if o.get("combat", false) and hb != "":
		var dedans := id in Voies.besace(hb)
		var br := Voies.besace_regles()
		l.append({"texte": ("Retirer de la besace de %s" if dedans else "Mettre dans la besace de %s (%d / %d)") % ([Partie.nom_heros(hb)] if dedans else
			[Partie.nom_heros(hb), Voies.besace(hb).size(), int(br.get("emplacements", 6))]), "action": func(): _basculer_besace(hb, id)})
	# Hors combat, un soin se donne à un membre blessé du groupe.
	var soin := float(o.get("effet", {}).get("soin_pct", 0.0))
	if soin > 0.0:
		for e in _ordre:
			var cle: String = e.cle
			if not _c.has(cle):
				continue
			var pvm: int = _c[cle].c.pv_max
			var pv := _pv(e, pvm)
			if pv >= pvm:
				continue
			var gain := mini(pvm - pv, int(round(pvm * soin / 100.0)))
			l.append({"texte": "Donner à %s (+%d PV, %d / %d)" % [e.nom, gain, pv, pvm], "action": func(): _soigner_hors_combat(id, cle, gain)})
	# Essence d'élément : sur une créature.
	var es: Dictionary = o.get("essence", {})
	if not es.is_empty():
		for e in _ordre:
			if not e.creature or not _c.has(e.cle) or not _c[e.cle].has("etat"):
				continue
			var cle_e: String = e.cle
			var avant := float(_c[cle_e].etat.get("points", {}).get(es.element, 0.0))
			l.append({"texte": "Donner à %s (%s %s → %s)" % [e.nom, Elements.nom(str(es.element)), Voies._fmt("", avant), Voies._fmt("", avant + float(es.get("points", 5)))],
				"action": func(): _essence(id, cle_e)})
	# Rite de purification, Cierge de serment : sur un héros.
	var ef: Dictionary = o.get("effet", {})
	if ef.has("emprise") or ef.get("serments_repares", false):
		for h in Partie.equipe_active():
			var hid := str(h)
			if ef.has("emprise") and Alignement.emprise(hid) <= 0.0:
				continue
			if not ef.has("emprise") and Alignement.serments(hid).filter(func(x): return Alignement.rompu(hid, str(x)) > 0).is_empty():
				continue
			l.append({"texte": "Utiliser sur %s" % Partie.nom_heros(hid), "action": func(): _objet_sur_heros(id, hid)})
	# Pièce d'équipement : l'équiper sur un héros (à l'emplacement que montre la comparaison), ou sur une créature.
	if o.has("equipement"):
		var em_o := str(o.equipement.get("emplacement", ""))
		if em_o in Creature.EMPLACEMENTS:
			for e in _ordre:
				if not e.creature or not _c.has(e.cle) or not _c[e.cle].has("etat"):
					continue
				var etat_c: Dictionary = _c[e.cle].etat
				var cle_c: String = e.cle
				l.append({"texte": "Équiper sur %s (%s)" % [e.nom, Creature.NOMS_EMPLACEMENTS.get(em_o, em_o)], "action": func():
					Creature.equiper(etat_c, em_o, id)
					var garde_sel := _sel
					_sel = cle_c
					_recalculer_creature()
					_sel = garde_sel
					_maj_contenu()})
		else:
			for h in Partie.equipe_active():
				var hid2 := str(h)
				var cmp := Voies.comparer(hid2, id)
				if cmp.is_empty():
					continue
				var em2: String = cmp.emplacement
				l.append({"texte": "Équiper sur %s (%s) : %s" % [Partie.nom_heros(hid2), Voies.NOMS_EMPLACEMENTS.get(em2, em2), _sans_bb(Voies.texte_deltas(cmp.deltas))],
					"action": func():
						Voies.equiper(hid2, em2, id)
						_recalculer(hid2)
						_maj_contenu()})
	# Jeter : jamais un objet de quête ni une pièce unique. Le menu demande de confirmer.
	if not o.get("quete", false) and not o.get("unique", false):
		l.append({"texte": "Jeter…", "jeter": true, "action": func(): ouvrir_jeter(id)})
	return l


## Ouvre le menu des actions d'un objet, sous sa ligne (ou à la souris).
func ouvrir_actions(id: String, depuis: Control = null) -> void:
	_sac_garder = id
	var acts := actions_objet(id)
	if acts.is_empty():
		return
	_montrer_menu(acts, depuis)


## Le menu « Jeter » : un, ou tout, ou annuler.
func ouvrir_jeter(id: String) -> void:
	var n := int(Partie.inventaire.get(id, 0))
	var nom := str(Donnees.entree("objets", "objets", id).get("nom", id))
	var acts: Array = [{"texte": "Jeter 1 %s" % nom, "action": func(): jeter(id, 1)}]
	if n > 1:
		acts.append({"texte": "Jeter les %d" % n, "action": func(): jeter(id, n)})
	acts.append({"texte": "Annuler", "action": func(): _maj_contenu()})
	_montrer_menu(acts, null)


func jeter(id: String, n: int) -> void:
	var o := Donnees.entree("objets", "objets", id)
	if o.get("quete", false) or o.get("unique", false):
		return
	n = mini(n, int(Partie.inventaire.get(id, 0)))
	if n <= 0:
		return
	Partie.ajouter_objet(id, -n)
	for h in Partie.equipe_active():
		if int(Partie.inventaire.get(id, 0)) <= 0 and id in Voies.besace(str(h)):
			Voies.basculer_besace(str(h), id)
	Journal.info("Jeté : %s ×%d." % [o.get("nom", id), n])
	_maj_contenu()


func _montrer_menu(acts: Array, depuis: Control) -> void:
	if _menu_sac and is_instance_valid(_menu_sac):
		_menu_sac.queue_free()
	_actions_menu = acts
	var m := PopupMenu.new()
	m.add_theme_font_size_override("font_size", 16)
	m.add_theme_font_override("font", Charte.police("texte"))
	m.add_theme_color_override("font_color", Charte.couleur("ivoire"))
	m.add_theme_color_override("font_hover_color", Charte.couleur("cristal"))
	m.add_theme_stylebox_override("hover", Charte.cadre(Charte.couleur("cristal"), Color(Charte.couleur("cristal"), 0.12), 0, 4))
	m.add_theme_stylebox_override("panel", Charte.cadre(Color(Charte.couleur("or"), 0.7), Color("0f161d"), 1, 8))
	for i in acts.size():
		m.add_item(str(acts[i].texte), i)
	m.id_pressed.connect(func(i: int):
		Sons.jouer("ui_valider", 0.0)
		(_actions_menu[i].action as Callable).call())
	add_child(m)
	_menu_sac = m
	var pos := get_viewport().get_mouse_position()
	if depuis and depuis.is_inside_tree() and not depuis.get_global_rect().has_point(pos):
		pos = depuis.get_global_rect().position + Vector2(60, depuis.size.y)
	m.position = Vector2i(pos) + (get_window().position if not get_viewport().gui_embed_subwindows else Vector2i.ZERO)
	m.popup()


## Le héros dont on règle la besace : le personnage choisi, ou le maître de la créature choisie.
func _heros_besace() -> String:
	for e in _ordre:
		if e.cle == _sel and str(e.get("id_heros", "")) != "":
			return str(e.id_heros)
	var eq: Array = Partie.equipe_active()
	return str(eq[0]) if not eq.is_empty() else ""


func _basculer_besace(hid: String, objet: String) -> void:
	if not Voies.basculer_besace(hid, objet):
		Journal.info("Besace pleine : retire d'abord un objet.")
	_maj_contenu()


func _essence(objet: String, cle: String) -> void:
	if int(Partie.inventaire.get(objet, 0)) <= 0 or not _c.has(cle):
		return
	var es: Dictionary = Donnees.entree("objets", "objets", objet).get("essence", {})
	var cr: Dictionary = _c[cle].etat
	Partie.ajouter_objet(objet, -1)
	if not cr.has("points"):
		cr.points = {}
	cr.points[str(es.element)] = float(cr.points.get(str(es.element), 0.0)) + float(es.get("points", 5))
	_maj_portrait()
	_maj_contenu()


func _objet_sur_heros(objet: String, hid: String) -> void:
	if int(Partie.inventaire.get(objet, 0)) <= 0:
		return
	var ef: Dictionary = Donnees.entree("objets", "objets", objet).get("effet", {})
	Partie.ajouter_objet(objet, -1)
	if ef.has("emprise"):
		Alignement.ajouter_emprise(hid, float(ef.emprise))
	if ef.get("serments_repares", false):
		Partie.etat_heros(hid).serments_rompus = {}
	_maj_portrait()
	_maj_contenu()


func _soigner_hors_combat(objet: String, cle: String, gain: int) -> void:
	if int(Partie.inventaire.get(objet, 0)) <= 0:
		return
	Partie.ajouter_objet(objet, -1)
	if cle.begins_with("portee_"):
		# Créature portée : ses blessures sont rangées dans sa fiche.
		var etat: Dictionary = _c[cle].etat
		var reste := int(etat.get("pv_manquants", 0)) - gain
		if reste > 0:
			etat["pv_manquants"] = reste
		else:
			etat.erase("pv_manquants")
		_maj_portrait()
		_maj_contenu()
		return
	var manque := int(Partie.pv_manquants.get(cle, 0)) - gain
	if manque > 0:
		Partie.pv_manquants[cle] = manque
	else:
		Partie.pv_manquants.erase(cle)
	_maj_portrait()
	_maj_contenu()


# --- Journal des quêtes ---
