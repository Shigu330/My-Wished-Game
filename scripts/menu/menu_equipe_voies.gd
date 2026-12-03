extends "res://scripts/menu/menu_equipe_objets.gd"
## Menu Équipe, couche 4 : Compétences, Évolution, Pacte et Voies (avec leurs infobulles riches). Voir menu_equipe_base.gd.


func _onglet_competences() -> void:
	var e := _entree()
	var toutes: Array = _c[_sel].base.get("competences_toutes", _c[_sel].c.competences)
	var rangees := _rangees(e)
	var au_combat := toutes.filter(func(x): return not x in rangees and x != "defendre").size()
	_contenu.add_child(_label("COMPÉTENCES · %d CONNUES · %d DANS LE MENU DE COMBAT" % [toutes.filter(func(x): return x != "defendre").size(), au_combat],
		12, Charte.couleur("brume"), "chiffres"))
	var aide := _label("Entrée ou clic : ranger une compétence (elle reste connue, mais n'encombre plus le menu de combat) ou la remettre.", 13, Charte.couleur("brume"))
	aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(aide)
	_contenu.add_child(_espace(4))
	var premier: Button = null
	for id in toutes:
		if id == "defendre":
			continue
		var brute := Donnees.entree("competences", "competences", str(id))
		if brute.is_empty():
			continue
		var cid := str(id)
		# Telle que ce combattant la lance : élément du héros, Lame vive, arme gravée (mêmes règles qu'en combat).
		var comp: Dictionary = FicheCompetence.pour_lanceur(_c[_sel].c, cid, brute)
		var rangee: bool = cid in rangees
		var el: String = comp.get("element", "neutre")
		var coul := Elements.couleur(el) if el != "neutre" else Charte.couleur("ivoire")
		var plus_forte := _version_plus_forte(cid, toutes) if el == str(brute.get("element", "neutre")) else ""
		var droite := ("rangée · " if rangee else "") + ("plus faible que %s · " % Donnees.entree("competences", "competences", plus_forte).get("nom", plus_forte) if plus_forte != "" else "") + _genre_competence(comp)
		var b := _bouton_ligne(str(comp.get("nom", id)), droite, Color("4c5a66") if rangee else coul.lightened(0.1),
			func():
				# Créature : une compétence du répertoire attend sa place, elle prend celle-ci (P-79).
				if e.creature and _echange != "":
					var nouvelle := _echange
					_echange = ""
					Creature.activer(_c[e.cle].etat, nouvelle, cid)
					_apres_changement_creature(e, nouvelle)
					return
				_basculer_rangee(e, cid)
				_rafraichir_competences(cid),
			func(): _detail.text = (_texte_attente(cid) + "\n\n" if e.creature and _echange != "" else "") + _texte_competence(comp, e.creature, plus_forte, rangee, cid, str(e.id_heros)), Infobulle.texture_competence(cid))
		b.set_meta("cle", "comp_" + cid)
		_contenu.add_child(b)
		if premier == null:
			premier = b
			_detail.text = (_texte_attente(cid) + "\n\n" if e.creature and _echange != "" else "") + _texte_competence(comp, e.creature, plus_forte, rangee, cid, str(e.id_heros))
		if e.creature:
			_brancher_active(b, e, cid)
	if e.creature:
		_repertoire_creature(e)


# --- Répertoire et liste de l'espèce (créature, P-79) ---


## Sur une compétence active d'une créature : clic droit ou Suppr la renvoie au répertoire.
## (Le clic, quand une compétence du répertoire attend sa place, est géré par l'action du bouton.)
func _brancher_active(b: Button, e: Dictionary, cid: String) -> void:
	b.gui_input.connect(func(ev):
		var retirer: bool = (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT) or (
			ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_DELETE)
		if not retirer:
			return
		b.accept_event()
		var etat: Dictionary = _c[e.cle].etat
		if not Creature.desactiver(etat, cid):
			_detail.text = "[color=#f29a8f]Il lui faut au moins une compétence active.[/color]"
		else:
			_apres_changement_creature(e, cid))


func _apres_changement_creature(e: Dictionary, garder: String) -> void:
	var etat: Dictionary = _c[e.cle].etat
	var fc := Creature.fiche_combat(etat, str(e.id_heros), Creature.animal(etat.animal).get("rangee", "avant"))
	_c[e.cle].c = Combattant.creer(fc)
	_c[e.cle].base = fc
	_rafraichir_competences(garder)


## Répertoire (connues, pas actives) et liste de l'espèce (ce qu'elle apprend, à quel niveau).
func _repertoire_creature(e: Dictionary) -> void:
	var etat: Dictionary = _c[e.cle].etat
	var maxi := int(Creature.reglages().get("max_competences", 6))
	var gris := Charte.couleur("brume")
	var reserve: Array = Creature.repertoire(etat).filter(func(x): return not x in etat.competences)
	_contenu.add_child(_espace(6))
	_titre_section("RÉPERTOIRE · %d · ACTIVES %d / %d" % [reserve.size(), etat.competences.size(), maxi])
	var aide := _label("Entrée ou clic : la rendre active (si les %d places sont prises, choisis ensuite l'active qu'elle remplace). Clic droit ou Suppr sur une active : la renvoyer au répertoire. Rien ne s'oublie." % maxi, 13, gris)
	aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(aide)
	for id in reserve:
		var cid := str(id)
		var comp := Donnees.entree("competences", "competences", cid)
		if comp.is_empty():
			continue
		var el := str(comp.get("element", "neutre"))
		var coul := Elements.couleur(el) if el != "neutre" else Charte.couleur("ivoire")
		var b := _bouton_ligne(str(comp.get("nom", cid)), ("à placer · " if _echange == cid else "") + _genre_competence(comp), coul.darkened(0.15),
			func():
				if etat.competences.size() < maxi:
					Creature.activer(etat, cid)
					_apres_changement_creature(e, cid)
				else:
					_echange = cid
					# Le curseur va sur la première active : c'est elle qu'on choisit maintenant (P-134).
					var premiere := str(etat.competences[0]) if not etat.competences.is_empty() else cid
					_rafraichir_competences(premiere),
			func(): _detail.text = (_texte_attente() + "\n\n" if _echange == cid else "") + Infobulle.competence(cid), Infobulle.texture_competence(cid))
		b.set_meta("cle", "comp_" + cid)
		_contenu.add_child(b)
	# La liste de l'espèce : tout est visible d'avance (vrais niveaux, rien de caché).
	var liste := Creature.liste_apprentissage(str(etat.animal))
	if liste.is_empty():
		return
	_contenu.add_child(_espace(6))
	_titre_section("LISTE DE L'ESPÈCE · CE QU'ELLE APPREND")
	for x in liste:
		var cid := str(x[1])
		var comp := Donnees.entree("competences", "competences", cid)
		if comp.is_empty():
			continue
		var connue: bool = cid in Creature.repertoire(etat)
		var el := str(comp.get("element", "neutre"))
		var coul := Elements.couleur(el) if el != "neutre" else Charte.couleur("ivoire")
		_contenu.add_child(_bouton_ligne("Niv. %d · %s" % [int(x[0]), str(comp.get("nom", cid))], ("connue · " if connue else "") + _genre_competence(comp),
			coul if connue else Color("6b7884"), func(): pass, func(): _detail.text = Infobulle.competence(cid), Infobulle.texture_competence(cid)))


## Une compétence du répertoire attend sa place (P-134) : la consigne reste à l'écran tant qu'on n'a pas choisi.
## « sur » : l'active sous le curseur, qu'Entrée remplacerait.
func _texte_attente(sur := "") -> String:
	var nom := str(Donnees.entree("competences", "competences", _echange).get("nom", _echange))
	if sur == "":
		return "[color=#e0b45a][b]%s[/b] attend sa place : choisis l'active qu'elle remplace (l'autre retourne au répertoire).[/color]" % nom
	return "[color=#e0b45a][b]%s[/b] attend sa place : Entrée ou clic ici et elle remplace %s, qui retourne au répertoire.[/color]" % [nom,
		str(Donnees.entree("competences", "competences", sur).get("nom", sur))]


## Compétences rangées du personnage choisi (héros : son état ; créature : sa fiche).
func _rangees(e: Dictionary) -> Array:
	if e.creature:
		return _c[e.cle].etat.get("rangees", [])
	return Partie.etat_heros(str(e.id_heros)).get("rangees", [])


func _basculer_rangee(e: Dictionary, id: String) -> void:
	var cible: Dictionary = _c[e.cle].etat if e.creature else Partie.etat_heros(str(e.id_heros))
	var l: Array = cible.get("rangees", [])
	if id in l:
		l.erase(id)
	else:
		l.append(id)
	cible["rangees"] = l
	if e.creature:
		var fc := Creature.fiche_combat(cible, str(e.id_heros), Creature.animal(cible.animal).get("rangee", "avant"))
		_c[e.cle].c = Combattant.creer(fc)
		_c[e.cle].base = fc
	else:
		_recalculer(str(e.id_heros))


func _rafraichir_competences(garder: String) -> void:
	_maj_contenu()
	for b in _contenu.get_children():
		if b is Button and b.get_meta("cle", "") == "comp_" + garder:
			b.grab_focus.call_deferred()
			# La ligne choisie se montre même si elle est plus haut que la fenêtre (P-134).
			var sc := _contenu.get_parent()
			while sc and not sc is ScrollContainer:
				sc = sc.get_parent()
			if sc:
				_montrer_ligne.call_deferred(sc, b)
			break


func _montrer_ligne(sc: ScrollContainer, b: Control) -> void:
	if is_instance_valid(sc) and is_instance_valid(b) and b.is_inside_tree():
		await get_tree().process_frame
		if is_instance_valid(sc) and is_instance_valid(b):
			sc.ensure_control_visible(b)


## Une compétence connue qui fait la même chose en plus fort (même type, élément, nature, cible, zone et portée).
func _version_plus_forte(id: String, toutes: Array) -> String:
	var a := Donnees.entree("competences", "competences", id)
	if not a.has("puissance"):
		return ""
	var meilleure := ""
	var p := float(a.puissance)
	for autre in toutes:
		if str(autre) == id:
			continue
		var b := Donnees.entree("competences", "competences", str(autre))
		if not b.has("puissance") or float(b.puissance) <= p:
			continue
		var pareil := true
		for k in ["type", "element", "nature", "cible", "zone", "portee"]:
			if a.get(k) != b.get(k):
				pareil = false
		if pareil and b.get("effets", []).is_empty() and a.get("effets", []).is_empty() and not b.has("drain") and not a.has("drain"):
			meilleure = str(autre)
			p = float(b.puissance)
	return meilleure


func _genre_competence(comp: Dictionary) -> String:
	var genre: String = {"degats": "Dégâts %s" % ("magiques" if comp.get("nature", "") == "magique" else "physiques"),
		"soin": "Soin", "effet": "Effet", "capture": "Apprivoiser", "passer": "Passer"}.get(str(comp.get("type", "")), "")
	var el := str(comp.get("element", "neutre"))
	if el != "neutre" and el != "heros" and comp.get("type", "") in ["degats", "soin"]:
		genre += " · " + Elements.nom(el)
	if comp.has("puissance"):
		genre += " · ×%s" % str(comp.puissance).replace(".", ",")
	return genre


## Fiche complète d'une compétence : tout ce qui compte pour choisir, en clair.
func _texte_competence(comp: Dictionary, pour_creature: bool, plus_forte := "", rangee := false, cid := "", id_heros := "") -> String:
	var el: String = comp.get("element", "neutre")
	var coul := Elements.couleur(el) if el != "neutre" else Charte.couleur("ivoire")
	var t := "[b][color=#%s]%s[/color][/b] · %s · %s\n" % [coul.to_html(false), comp.get("nom", "?"), Elements.nom(el), FicheCompetence.genre(comp)]
	for regle in FicheCompetence.regles(comp):
		t += "[color=#%s]· %s[/color]\n" % [Charte.couleur("ivoire").to_html(false), regle]
	t += str(comp.get("desc", ""))
	if plus_forte != "":
		t += "\n[color=#e0b45a]Tu connais déjà %s, qui fait la même chose en plus fort : tu peux ranger celle-ci.[/color]" % Donnees.entree("competences", "competences", plus_forte).get("nom", plus_forte)
	t += "\n[color=#%s]%s[/color]" % [Charte.couleur("cristal").to_html(false), "Rangée : absente du menu de combat. Entrée pour la remettre." if rangee else "Dans le menu de combat. Entrée pour la ranger."]
	if pour_creature and comp.get("creature", false) and el != "neutre":
		t += "\n[color=#%s]Apprise : +%d point %s pour l'évolution.[/color]" % [Charte.couleur("cristal").to_html(false), int(comp.get("points", 1)), Elements.nom(el)]
	if cid != "":
		t += "\n" + Infobulle._faces(cid, id_heros)
	return t


# --- Évolution (créatures) ---


func _onglet_evolution() -> void:
	var e := _entree()
	var cle: String = str(e.cle) if e.creature else "creature_" + str(e.id_heros)
	if not _c.has(cle):
		_contenu.add_child(_label("Pas encore de créature : le Pacte se scelle au Cercle, dans le Bois de Cendre.", 15, Charte.couleur("brume")))
		return
	var etat: Dictionary = _c[cle].etat
	_contenu.add_child(_label(Creature.nom(etat), 22, Charte.couleur("ivoire"), "titre"))
	var a := Creature.animal(etat.animal)
	_contenu.add_child(_label("%s · niveau %d · stade %d · affinité %s" % [a.get("nom", etat.animal), int(etat.niveau), Creature.stade(etat),
		Elements.nom(str(a.get("affinite", "neutre")))], 14, Charte.couleur("brume")))
	var traits_ev := Creature.description_traits(etat)
	if traits_ev != "":
		_contenu.add_child(_label(traits_ev, 14, Charte.couleur("cristal")))
	var desc := _label(Creature.description_evolution(etat), 15, Charte.couleur("or_pale"))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(desc)
	_contenu.add_child(_label("PARTS D'ÉLÉMENTS (apprises avec les compétences)", 12, Charte.couleur("brume"), "chiffres"))
	var parts := Creature.parts(etat)
	if parts.is_empty():
		_contenu.add_child(_label("Aucune : elle prendra la couleur de ce que tu lui apprendras.", 14, Charte.couleur("brume")))
	for p in parts:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = Icones.element(p[0], 16, Elements.couleur(p[0]))
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		h.add_child(ic)
		var n := _label(Elements.nom(p[0]), 15, Elements.couleur(p[0]).lightened(0.1))
		n.custom_minimum_size.x = 90
		h.add_child(n)
		var b := ProgressBar.new()
		b.show_percentage = false
		b.custom_minimum_size = Vector2(0, 8)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.max_value = 1.0
		b.step = 0.0
		b.value = float(p[1])
		var f := StyleBoxFlat.new()
		f.bg_color = Elements.couleur(p[0])
		f.set_corner_radius_all(4)
		b.add_theme_stylebox_override("fill", f)
		h.add_child(b)
		h.add_child(_label("%d %%" % int(round(float(p[1]) * 100)), 14, Charte.couleur("ivoire"), "chiffres"))
		_contenu.add_child(h)
	_apercu_evolution(etat)


## Le mythe derrière une forme (animaux.json › mythes), en gris sous le détail.
func _ligne_mythe(a: Dictionary, cle: String) -> String:
	var m: Dictionary = a.get("mythes", {}).get(cle, {})
	if m.is_empty():
		return ""
	return "\n[color=#93a0ab][i]%s[/i] : %s[/color]" % [m.get("mythe", ""), m.get("recit", "")]


## Où mène l'évolution : les sept éveils de l'animal, et ce qu'elle deviendrait si elle passait le cap maintenant.
func _apercu_evolution(etat: Dictionary) -> void:
	var a := Creature.animal(etat.animal)
	var r := Creature.regles()
	if Creature.est_unique(etat):
		# Légendaire unique : pas d'évolution, ses Échos à venir et son pouvoir selon l'alignement.
		_titre_section("ÉCHOS · UN PAR GARDIEN DONT LE SORT EST RÉGLÉ")
		var n := Creature.echos()
		var i := 0
		for e in a.get("echos", []):
			i += 1
			var acquis := i <= n
			var l := _label(("✓ " if acquis else "○ ") + str(e.get("texte", "")), 14, Charte.couleur("or_pale") if acquis else Charte.couleur("brume"))
			_contenu.add_child(l)
		_titre_section("POUVOIR SELON L'ALIGNEMENT DE SON HÉROS")
		for al in ["bon", "neutre", "chaos"]:
			var pw: Dictionary = a.get("pouvoir", {}).get(al, {})
			var lp := _label("%s : %s" % [{"bon": "Bon", "neutre": "Neutre", "chaos": "Chaos"}[al], pw.get("texte", "")], 14, Charte.couleur("ivoire"))
			lp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_contenu.add_child(lp)
		var lg := _label(str(a.get("legende", "")), 13, Charte.couleur("brume"))
		lg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_contenu.add_child(lg)
		return
	_titre_section("LES SEPT ÉVEILS · STADE 2, NIVEAU %d" % int(r.get("niveau_eveil", 15)))
	var parts := {}
	for p in Creature.parts(etat):
		parts[p[0]] = p[1]
	for el in ["feu", "vent", "foudre", "eau", "flore", "terre", "faune"]:
		var nom_e: String = a.get("eveils", {}).get(el, "?")
		var actuel: bool = etat.eveil == el
		var part := float(parts.get(el, 0.0))
		var droite := ("actuel" if actuel else ("%d %%" % int(round(part * 100)) if part > 0.0 else ""))
		var ee: String = el
		_contenu.add_child(_bouton_ligne(nom_e + ("  · affinité" if el == a.get("affinite", "") else ""), droite,
			Elements.couleur(el).lightened(0.1) if (actuel or part >= float(r.get("part_eveil", 0.4))) else Color("6b7884"), func(): pass,
			func(): _detail.text = "[b]%s[/b] · éveil %s\nIl faut qu'au niveau %d, %s pèse au moins %d %% des points d'élément de la créature (aujourd'hui : %d %%)." % [
				nom_e, Elements.nom(ee), int(r.get("niveau_eveil", 15)), Elements.nom(ee), int(float(r.get("part_eveil", 0.4)) * 100), int(round(part * 100))] + _ligne_mythe(a, ee),
			Icones.element(el, 16, Elements.couleur(el))))
	_titre_section("STADE 3 · NIVEAU %d" % int(r.get("niveau_forme", 35)))
	var copie := etat.duplicate(true)
	if copie.eveil == "":
		var p := Creature.parts(copie)
		copie.eveil = p[0][0] if not p.is_empty() and p[0][1] >= float(r.get("part_eveil", 0.4)) else "neutre"
	copie.forme = Creature.calculer_forme(copie)
	var t := _label("Si elle passait le cap aujourd'hui : %s. %s" % [Creature.nom_espece(copie), Creature.description_evolution(copie)], 14, Charte.couleur("ivoire"))
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(t)
	var leg := _label("Forme légendaire (%s pur, l'élément d'affinité) : %s. %s" % [Elements.nom(str(a.get("affinite", ""))),
		a.get("legendaire", {}).get("nom", "?"), a.get("legendaire", {}).get("effet", "")], 13, Charte.couleur("or_pale"))
	leg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(leg)


# --- Pacte ---


func _onglet_pacte() -> void:
	var e := _entree()
	if e.has("portee"):
		_contenu.add_child(_label("Pas de Pacte : cette créature attend dans la réserve.", 15, Charte.couleur("brume")))
		return
	var id: String = e.id_heros
	var etat := Partie.etat_heros(id)
	_contenu.add_child(_label("Alignement %+d · %s" % [Partie.jauge_alignement(id), Partie.alignement(id).capitalize()], 20, Charte.couleur("or_pale"), "titre"))
	var exp := _label("Bon donne, Neutre équilibre, Chaos prend : l'alignement change la nature des compétences (un soin du Chaos devient un drain).", 14, Charte.couleur("brume"))
	exp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(exp)
	var choix: Dictionary = etat.get("choix", {})
	_contenu.add_child(_label("CHOIX DU RÉCIT", 12, Charte.couleur("brume"), "chiffres"))
	var noms := {"sort_dabrel": "Sort du sergent Dabrel", "pacte_coeur": "Cœur du Pacte"}
	var vus := 0
	for k in choix:
		if k == "pacte_reponses":
			continue
		vus += 1
		var v = choix[k]
		var texte := str(v)
		if k == "pacte_coeur":
			texte = Elements.nom(str(v))
		_contenu.add_child(_label("%s : %s" % [noms.get(k, str(k).capitalize()), texte], 15, Charte.couleur("ivoire")))
	if vus == 0:
		_contenu.add_child(_label("Aucun grand choix pour l'instant.", 14, Charte.couleur("brume")))


# --- Voies ---


func _texte_voie(id: String, k: String) -> String:
	var v := Voies.voie(k)
	var mods: PackedStringArray = []
	for st in v.get("mods", {}):
		var val := float(v.mods[st])
		if st in Combattant.STATS_PLATES:
			mods.append("%s %+d" % [Voies.NOMS_STATS_COURTS.get(st, st), int(val)])
		else:
			mods.append("%s %+d %%" % [Voies.NOMS_STATS_COURTS.get(st, st), int(round(val * 100.0))])
	var t := "[b][color=#%s]%s[/color][/b] · %s\n%s\n" % [Charte.couleur("ivoire").to_html(false), v.get("nom", k), v.get("role", ""), v.get("desc", "")]
	if Voies.en_sommeil(id, k):
		t += "[color=#f29a8f]En sommeil : cette Voie du Pacte demande l'alignement %s. Sa Maîtrise et son rang restent acquis, mais ses compétences et passifs dorment.[/color]\n" % str(v.get("condition", {}).get("alignement", "")).capitalize()
	t += "Stats (Voie principale) : %s\n" % ", ".join(mods)
	var fam: PackedStringArray = []
	for f in v.get("armes", []) + v.get("armures", []):
		fam.append(str(Voies.NOMS_FAMILLES.get(f, f)))
	t += "Porte sans perte : %s\n" % ", ".join(fam)
	t += _rangs_voie_bb(id, k)
	return t


## Les rangs d'une Voie en BBCode, une ligne par rang : atteints en ivoire, à venir en gris.
func _rangs_voie_bb(id: String, k: String) -> String:
	var v := Voies.voie(k)
	var t := ""
	var rangs: Array = Voies.regles().get("rangs", [])
	var r := Voies.rang(id, k)
	for i in rangs.size():
		var bloc: Dictionary = v.get("rangs", {}).get(str(rangs[i].id), {})
		if bloc.is_empty():
			continue
		var cs: PackedStringArray = []
		for a in bloc.get("actives", []):
			var ca := Donnees.entree("competences", "competences", Voies.face(a, id))
			var ela := str(ca.get("element", "neutre"))
			cs.append(Icones.bb(ela, 14, Elements.couleur(ela) if ela != "neutre" else Charte.couleur("ivoire")) + str(ca.get("nom", a)))
		if bloc.has("passif"):
			cs.append("passif " + str(Voies.passif(bloc.passif).get("nom", bloc.passif)))
		var col := Charte.couleur("ivoire") if i <= r else Color("4c5a66")
		t += "[color=#%s]%s (%d Maîtrise, niv. %d) : %s[/color]\n" % [col.to_html(false), rangs[i].nom, int(rangs[i].maitrise), int(rangs[i].niveau), ", ".join(cs)]
	return t.trim_suffix("
") + "
"


## Infobulle riche d'une Voie (02/12) : nom et rôle, rang en grand, stats de Voie en colonnes (vert / rouge),
## Maîtrise, puis ce qu'elle fait, les armes portées sans perte et les rangs atteints / à venir.
## « cond » : la condition d'ouverture d'une Voie fermée (en tête, en rouge).
func _infobulle_voie(id: String, k: String, role := "", cond := "") -> Control:
	var v := Voies.voie(k)
	var col := Charte.couleur("or_pale") if role == "principale" else (Charte.couleur("cristal") if role == "secondaire" else Charte.couleur("ivoire"))
	if cond != "":
		col = Color("8a96a1")
	var lignes: Array = []
	for st in v.get("mods", {}):
		var val := float(v.mods[st])
		var txt := ("%+d" % int(val)) if st in Combattant.STATS_PLATES else ("%+d %%" % int(round(val * 100.0)))
		lignes.append([str(Infobulle.NOMS_STATS.get(st, Voies.NOMS_STATS_COURTS.get(st, st))), txt, Color("9ee6b0") if val > 0 else Color("f29a8f")])
	if cond == "":
		var suiv := Voies.rang_suivant(id, k)
		lignes.append(["Maîtrise", ("%d / %d" % [int(Voies.maitrise(id, k)), int(suiv.maitrise)]) if not suiv.is_empty() else "%d (rang max)" % int(Voies.maitrise(id, k)), Charte.couleur("ivoire")])
	var fam: PackedStringArray = []
	for f in v.get("armes", []) + v.get("armures", []):
		fam.append(str(Voies.NOMS_FAMILLES.get(f, f)))
	var effet := ""
	if cond != "":
		effet += "[color=#f29a8f]Pour l'ouvrir : %s[/color]
" % cond
	if cond == "" and Voies.en_sommeil(id, k):
		effet += "[color=#f29a8f]En sommeil : demande l'alignement %s. Maîtrise et rang restent acquis.[/color]
" % _maj1(str(v.get("condition", {}).get("alignement", "")))
	effet += str(v.get("desc", "")) + "
[color=#%s]Porte sans perte : %s[/color]" % [Charte.couleur("brume").to_html(false), ", ".join(fam)]
	return Infobulle.riche({
		"titre": str(v.get("nom", k)),
		"sous_titre": (str(v.get("role", "")) + ((" · Voie " + role) if role != "" else (" · fermée" if cond != "" else ""))).to_upper(),
		"couleur": col,
		"icone": Icones.symbole("rang", 26, col),
		"valeur": "fermée" if cond != "" else Voies.nom_rang(Voies.rang(id, k)),
		"lignes": lignes,
		"effet": effet,
		"note": _rangs_voie_bb(id, k).strip_edges(),
	})


## Noms des titres de Défis de Maîtrise gagnés par un héros (defis.json › defis › id › titre).
func _noms_titres(id: String) -> Array:
	var noms: Array = []
	for t in Voies.etat(id).get("titres", []):
		noms.append(str(Donnees.entree("defis", "defis", str(t)).get("titre", t)))
	return noms


## Les titres en pastilles, chacune avec le défi qui l'a donné en infobulle.
func _titres_defis(id: String) -> void:
	var titres: Array = Voies.etat(id).get("titres", [])
	if titres.is_empty():
		return
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 4)
	f.add_child(_label("TITRES", 12, Charte.couleur("brume"), "chiffres"))
	for t in titres:
		var d := Donnees.entree("defis", "defis", str(t))
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Charte.cadre(Color(Charte.couleur("or"), 0.6), Color(Charte.couleur("pierre_claire"), 0.95), 1, 4))
		p.mouse_filter = Control.MOUSE_FILTER_PASS
		var voie := str(d.get("voie", ""))
		p.tooltip_text = "%s%s" % [str(d.get("desc", "")), ("\nDéfi de la Voie : " + str(Voies.voie(voie).get("nom", voie))) if voie != "" else ""]
		var l := _label(str(d.get("titre", t)), 13, Charte.couleur("or_pale"), "titre")
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(l)
		f.add_child(p)
	_contenu.add_child(f)


func _onglet_voies() -> void:
	var id := _heros_sel()
	if id == "":
		_contenu.add_child(_label("Les Voies sont celles des héros. Choisis un héros à gauche.", 15, Charte.couleur("brume")))
		return
	var e := Voies.etat(id)
	var nb := Voies.nb_secondaires()
	# En-tête : niveau et XP en jauge, aide en une ligne d'icônes.
	var tete := HBoxContainer.new()
	tete.add_theme_constant_override("separation", 8)
	tete.add_child(Infobulle.icone(Icones.symbole("niveau", 22, Charte.couleur("or_pale")), "[b]Niveau du héros[/b]\nXP %d / %d pour le niveau suivant." % [int(e.xp), Voies.xp_pour_niveau_suivant(int(e.niveau))], 22))
	tete.add_child(_label("Niveau %d" % int(e.niveau), 18, Charte.couleur("or_pale"), "titre"))
	var bx := _barre(float(e.xp) / float(maxi(1, Voies.xp_pour_niveau_suivant(int(e.niveau)))), Color("6fd0cb"), 6)
	bx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bx.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tete.add_child(bx)
	tete.add_child(_label("%d / %d" % [int(e.xp), Voies.xp_pour_niveau_suivant(int(e.niveau))], 13, Charte.couleur("brume"), "chiffres"))
	tete.add_child(_espace_l(14))
	_contenu.add_child(tete)
	var aide := HBoxContainer.new()
	aide.add_theme_constant_override("separation", 6)
	aide.add_child(Infobulle.icone(Icones.symbole("rang", 16, Charte.couleur("or_pale")), "[b]Voie principale[/b] (Entrée ou clic)\nSes stats, ses passifs gratuits et toute la Maîtrise gagnée.", 16))
	aide.add_child(_label("principale", 12, Charte.couleur("brume")))
	aide.add_child(Infobulle.icone(Icones.symbole("rang", 16, Charte.couleur("cristal")), "[b]Voie secondaire[/b] (clic droit ou %s)\nSes compétences seulement, et 25 %% de la Maîtrise. Places : %d." % [Controles.touche("voie_secondaire"), nb], 16))
	aide.add_child(_label("secondaire · %d / %d" % [(e.secondaires as Array).size(), nb], 12, Charte.couleur("brume")))
	aide.add_child(Infobulle.icone(Icones.symbole("maitrise", 16, Charte.couleur("ivoire")), "[b]Passif[/b]\nEffet permanent. Ceux de la Voie principale sont gratuits ; ceux des autres Voies coûtent des points de passif.", 16))
	aide.add_child(_label("passif", 12, Charte.couleur("brume")))
	_contenu.add_child(aide)
	_titres_defis(id)
	_titre_section("VOIES")
	var premier: Button = null
	for k in Voies.voies():
		var v := Voies.voie(k)
		var kv: String = k
		if not Voies.disponible(k, id):
			# Voie secrète : invisible tant qu'on ne l'a pas trouvée.
			if v.get("secrete", false):
				continue
			# Voie pas encore ouverte : on la montre, grisée, avec ce qui l'ouvre.
			var cond: Dictionary = v.get("condition", {})
			# Le nom reste entier ; la condition (souvent longue) va dans le bas de page et l'infobulle, avec un
			# résumé court à droite (avant : elle chevauchait le nom, « Briseur · fe… »).
			var cond_txt := str(cond.get("texte", "Pas encore ouverte."))
			var bv := _bouton_ligne("%s  · fermée" % v.get("nom", k), "à débloquer (survol)", Charte.couleur("brume"),
				func(): _detail.text = "[color=#f29a8f]Pour l'ouvrir : %s[/color]\n\n%s" % [cond_txt, _texte_voie(id, kv)],
				func(): _detail.text = "[color=#f29a8f]Pour l'ouvrir : %s[/color]\n\n%s" % [cond_txt, _texte_voie(id, kv)], Icones.symbole("rang", 18, Color("4c5a66")))
			Infobulle.dynamique(bv, func(): return _infobulle_voie(id, kv, "", cond_txt))
			bv.set_meta("cle", "voie_" + kv)
			_contenu.add_child(bv)
			_contenu.add_child(_chemin_voie(id, kv, true))
			continue
		var role := "principale" if k == e.voie else ("secondaire" if k in e.secondaires else "")
		var suiv := Voies.rang_suivant(id, k)
		var sommeil := Voies.en_sommeil(id, k)
		var droite := "%s · %d%s" % [Voies.nom_rang(Voies.rang(id, k)), int(Voies.maitrise(id, k)), (" / %d" % int(suiv.maitrise)) if not suiv.is_empty() else ""]
		# Le rang suivant demande la Maîtrise ET un niveau : si la Maîtrise est là, on dit ce qui manque.
		var attente := Voies.attente_niveau(id, k)
		if attente > 0:
			droite = "%s · %d · niveau %d requis" % [Voies.nom_rang(Voies.rang(id, k)), int(Voies.maitrise(id, k)), attente]
		if sommeil:
			droite = "en sommeil · " + droite
		var col := Charte.couleur("or_pale") if role == "principale" else (Charte.couleur("cristal") if role == "secondaire" else Charte.couleur("ivoire"))
		var kk: String = k
		var b := _bouton_ligne(str(v.get("nom", k)), droite, Color("8a96a1") if sommeil else col,
			func():
				Voies.choisir_voie(id, kk)
				_rafraichir(id, "voie_" + kk),
			func(): _detail.text = _texte_voie(id, kk),
			Icones.symbole("rang", 18, col if role != "" else Color("4c5a66")))
		b.set_meta("cle", "voie_" + kk)
		Infobulle.dynamique(b, func(): return _infobulle_voie(id, kk, role))
		b.gui_input.connect(func(ev):
			var sec: bool = (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT) or (
				ev is InputEventKey and not ev.echo and ev.is_action_pressed("voie_secondaire"))
			if sec:
				b.accept_event()
				if not Voies.basculer_secondaire(id, kk):
					_detail.text = "[color=#f29a8f]Impossible : c'est la Voie principale, ou les %d place(s) de secondaire sont prises.[/color]" % nb
				else:
					_rafraichir(id, "voie_" + kk))
		_contenu.add_child(b)
		# Maîtrise vers le rang suivant, en jauge.
		if not suiv.is_empty():
			var prec := float(Voies.regles().get("rangs", [])[Voies.rang(id, k)].maitrise)
			var bm := _barre((Voies.maitrise(id, k) - prec) / maxf(1.0, float(suiv.maitrise) - prec), col.darkened(0.25), 3)
			_contenu.add_child(bm)
		_contenu.add_child(_chemin_voie(id, kk, false))
		if premier == null:
			premier = b
	# Passifs.
	_titre_section("PASSIFS · %d / %d POINTS" % [Voies.cout_passifs(id), Voies.budget_passifs(id)])
	for p in Voies.ouvert(id, str(e.voie)).passifs:
		var ps := Voies.passif(str(p))
		var pp := str(p)
		var b := _bouton_ligne(str(ps.get("nom", p)), "de la Voie · gratuit", Charte.couleur("or_pale"), func(): pass,
			func(): _detail.text = _texte_passif(pp, "Passif de la Voie principale : gratuit, toujours actif."), Icones.symbole("maitrise", 18, Charte.couleur("or_pale")))
		_contenu.add_child(b)
	var dispo := Voies.passifs_disponibles(id)
	# Un passif déjà porté mais plus ouvert (partie d'avant P-138) reste affiché, pour pouvoir le retirer.
	for p in e.passifs:
		if not p in dispo:
			dispo.append(p)
	if dispo.is_empty():
		_contenu.add_child(_label("Aucun autre passif ouvert pour l'instant.", 13, Charte.couleur("brume")))
	for p in dispo:
		var ps := Voies.passif(str(p))
		var pp := str(p)
		var porte: bool = pp in e.passifs
		var cout := int(ps.get("cout", 1))
		var b := _bouton_ligne(str(ps.get("nom", p)), "%s · %s" % [Voies.voie(str(ps.get("voie", ""))).get("nom", ""), "●".repeat(cout)],
			Charte.couleur("cristal") if porte else Charte.couleur("ivoire"),
			func():
				if not Voies.basculer_passif(id, pp):
					_detail.text = "[color=#f29a8f]Pas assez de points de passif (%d / %d).[/color]" % [Voies.cout_passifs(id), Voies.budget_passifs(id)]
				else:
					_rafraichir(id, "passif_" + pp),
			func(): _detail.text = _texte_passif(pp, "Coûte %d point%s de passif (%d / %d utilisés). Entrée : %s." % [cout, "s" if cout > 1 else "", Voies.cout_passifs(id), Voies.budget_passifs(id), "retirer" if porte else "équiper"]),
			Icones.symbole("maitrise", 18, Charte.couleur("cristal") if porte else Color("4c5a66")))
		b.set_meta("cle", "passif_" + pp)
		_contenu.add_child(b)
	if premier:
		premier.grab_focus.call_deferred()


## Le chemin d'une Voie, en icônes : pour chaque rang, ses compétences et son passif.
## Ce qui n'est pas encore atteint (ou dort) est grisé ; chaque icône a sa fiche complète au survol.
func _chemin_voie(id: String, k: String, fermee: bool) -> Control:
	var v := Voies.voie(k)
	var rangs: Array = Voies.regles().get("rangs", [])
	var r := -1 if fermee else Voies.rang(id, k)
	var sommeil := Voies.en_sommeil(id, k)
	var marge := MarginContainer.new()
	marge.add_theme_constant_override("margin_left", 30)
	marge.add_theme_constant_override("margin_bottom", 6)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	marge.add_child(h)
	for i in rangs.size():
		var bloc: Dictionary = v.get("rangs", {}).get(str(rangs[i].id), {})
		if bloc.is_empty():
			continue
		var atteint := i <= r and not sommeil
		if i > 0:
			var sep := _label("›", 14, Color("4c5a66"))
			h.add_child(sep)
		var col_rang := Charte.couleur("or_pale") if atteint else Color("4c5a66")
		var t_rang := "[b]%s[/b]\nMaîtrise %d et niveau %d du héros.\n%s" % [rangs[i].nom, int(rangs[i].maitrise), int(rangs[i].niveau),
			"[color=#8fd18a]Atteint.[/color]" if i <= r else "[color=#93a0ab]Pas encore atteint.[/color]"]
		h.add_child(Infobulle.icone(Icones.symbole("rang", 14, col_rang), t_rang, 14))
		for a in bloc.get("actives", []):
			var cid: String = Voies.face(str(a), id)
			var t := Infobulle.competence(cid, id)
			if not atteint:
				t += "\n[color=#f29a8f]%s[/color]" % ("En sommeil : cette Voie du Pacte demande l'alignement %s." % str(v.get("condition", {}).get("alignement", "")).capitalize() if sommeil else "Au rang %s de la Voie." % rangs[i].nom)
			h.add_child(Infobulle.icone(Infobulle.texture_competence(cid), t, 26, not atteint))
		if bloc.has("passif"):
			h.add_child(Infobulle.icone(Icones.symbole("maitrise", 22, Charte.couleur("ivoire")), _texte_passif(str(bloc.passif), "Passif du rang %s." % rangs[i].nom), 22, not atteint))
	if sommeil:
		var al := str(v.get("condition", {}).get("alignement", ""))
		var seuil := int(Partie.SEUIL_ALIGNEMENT)
		var quoi: String = {"bon": "redevenir Bon (+%d) pour la réveiller" % seuil, "chaos": "redevenir Chaos (−%d) pour la réveiller" % seuil,
			"neutre": "revenir Neutre (entre −%d et +%d) pour la réveiller" % [seuil - 1, seuil - 1]}.get(al, "retrouver son alignement")
		h.add_child(_label("  en sommeil : " + quoi, 12, Color("f29a8f")))
	return marge


## Fiche d'un passif : nom, effet, et une ligne de contexte (coût, origine).
func _texte_passif(id_passif: String, contexte: String) -> String:
	var ps := Voies.passif(id_passif)
	var t := "[b]%s[/b]" % ps.get("nom", id_passif)
	var vv := str(ps.get("voie", ""))
	if vv != "":
		t += " · [color=#93a0ab]%s[/color]" % Voies.voie(vv).get("nom", vv)
	t += "\n%s" % ps.get("desc", "")
	if contexte != "":
		t += "\n[color=#%s]%s[/color]" % [Charte.couleur("cristal").to_html(false), contexte]
	return t


# --- Équipement ---
