extends CanvasLayer
## Menu Équipe (maquette « Fiche de personnage » de la Charte du Reliquaire).
## À gauche les héros, chacun suivi de sa créature ; au centre le portrait (élément, rangée,
## alignement, expérience) ; à droite l'onglet choisi :
## - Statistiques : les 12 stats avec leur origine (base, équipement, bonus, total) et le détail
##   de la stat choisie ;
## - Compétences ; Créature (évolution, parts d'éléments) ; Pacte (choix et alignement).
## L'onglet Équipement arrivera avec les Voies.

signal ferme

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Charte := preload("res://scripts/systeme/charte.gd")
const Icones := preload("res://scripts/interface/icones.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const Combattant := preload("res://scripts/combat/combattant.gd")
const Creature := preload("res://scripts/creatures/creature.gd")
const Controles := preload("res://scripts/systeme/controles.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const Voies := preload("res://scripts/systeme/voies.gd")

const ONGLETS := ["Statistiques", "Compétences", "Voies", "Équipement", "Créature", "Pacte", "Sac", "Journal", "Codex"]

## Ce que veut dire chaque stat, pour la ligne de détail.
const SENS := {
	"pv_max": "Points de vie. À 0, le personnage est hors de combat.",
	"attaque": "Force des attaques physiques, comparée à la DÉF de la cible.",
	"defense": "Réduit les dégâts physiques : ×30 / (30 + DÉF).",
	"magie": "Force des sorts et des soins, comparée à la RÉS de la cible.",
	"resistance": "Réduit les dégâts magiques : ×30 / (30 + RÉS).",
	"vitesse": "Remplit la jauge de tour : chaque instant, jauge + VIT, on joue à 1 000.",
	"precision": "Chance de toucher = Précision − Esquive de la cible (5 à 100 %).",
	"esquive": "Retirée à la Précision de l'attaquant.",
	"parade": "Chance d'annuler un coup physique au corps à corps.",
	"critique": "Chance de coup critique.",
	"degats_crit": "Dégâts en plus sur un critique.",
	"volonte": "Protège le Moral : perte réelle = perte × 100 / (100 + VOL).",
}

var _c := {}           # cles (id héros ou "creature_<id>") -> combattant
var _ordre: Array = [] # [{cle, nom, niveau, creature, id_heros}]
var _sel := ""
var _onglet := 0
var _stat_sel := "pv_max"
## Ouverture depuis le menu pause : onglet de départ (nom dans ONGLETS) et sélection d'une créature.
var onglet_depart := ""
var creature_d_abord := false
var _titre: Label

var _liste: VBoxContainer
var _onglets: HBoxContainer
var _portrait: VBoxContainer
var _contenu: VBoxContainer
var _detail: RichTextLabel


func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	_titre = _label("Héros", 26, Charte.couleur("ivoire"), "titre_sc")
	_titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(_titre)
	_onglets = HBoxContainer.new()
	_onglets.add_theme_constant_override("separation", 18)
	bh.add_child(_onglets)
	for i in ONGLETS.size():
		var b := Button.new()
		b.text = ONGLETS[i]
		b.flat = true
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", 17)
		b.pressed.connect(func(): _choisir_onglet(i))
		_onglets.add_child(b)

	var corps := HBoxContainer.new()
	corps.size_flags_vertical = Control.SIZE_EXPAND_FILL
	corps.add_theme_constant_override("separation", 12)
	col.add_child(corps)

	var pl := PanelContainer.new()
	pl.custom_minimum_size.x = 210
	pl.add_theme_stylebox_override("panel", Charte.cadre(Charte.couleur("or"), Color(), 1, 10))
	corps.add_child(pl)
	_liste = VBoxContainer.new()
	_liste.add_theme_constant_override("separation", 2)
	pl.add_child(_liste)

	var pp := PanelContainer.new()
	pp.custom_minimum_size.x = 280
	pp.add_theme_stylebox_override("panel", Charte.cadre(Charte.couleur("or"), Color(), 1, 14))
	corps.add_child(pp)
	_portrait = VBoxContainer.new()
	_portrait.add_theme_constant_override("separation", 8)
	pp.add_child(_portrait)

	var ps := PanelContainer.new()
	ps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ps.add_theme_stylebox_override("panel", Charte.cadre(Charte.couleur("or"), Color(), 1, 14))
	corps.add_child(ps)
	var cc := VBoxContainer.new()
	cc.add_theme_constant_override("separation", 8)
	ps.add_child(cc)
	var defil := ScrollContainer.new()
	defil.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defil.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defil.follow_focus = true
	cc.add_child(defil)
	_contenu = VBoxContainer.new()
	_contenu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contenu.add_theme_constant_override("separation", 0)
	defil.add_child(_contenu)
	_detail = RichTextLabel.new()
	_detail.bbcode_enabled = true
	_detail.fit_content = true
	_detail.scroll_active = false
	_detail.add_theme_color_override("default_color", Charte.couleur("brume"))
	_detail.add_theme_font_override("normal_font", Charte.police("chiffres"))
	_detail.add_theme_font_size_override("normal_font_size", 15)
	_detail.add_theme_font_size_override("bold_font_size", 15)
	cc.add_child(_detail)

	var aide := _label("Échap ou %s : fermer · %s : onglet suivant · ↑/↓ : personnage · → : détail des stats" % [Controles.touche("equipe"), Controles.touche("carte")], 13, Charte.couleur("brume"))
	col.add_child(aide)

	var entete_reserve := false
	for e in _ordre:
		if e.has("reserve") and not entete_reserve:
			entete_reserve = true
			var sep := _label("RÉSERVE · %d" % Partie.reserve.size(), 12, Charte.couleur("brume"), "chiffres")
			sep.custom_minimum_size.y = 30
			sep.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			_liste.add_child(sep)
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = ("    " if e.creature and not e.has("reserve") else "") + e.nom
		b.add_theme_font_size_override("font_size", 15 if e.creature else 18)
		b.set_meta("cle", e.cle)
		b.pressed.connect(func(): _choisir(e.cle))
		b.focus_entered.connect(func(): _choisir(e.cle))
		b.mouse_entered.connect(func(): b.grab_focus())
		var niv := _label("Niv %d" % e.niveau, 13, Charte.couleur("brume"), "chiffres")
		niv.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		niv.offset_left = -60
		niv.offset_right = -8
		niv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		niv.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(niv)
		_liste.add_child(b)
	get_tree().paused = true
	if not _ordre.is_empty():
		var depart: String = _ordre[0].cle
		if creature_d_abord:
			for e in _ordre:
				if e.creature:
					depart = e.cle
					break
		_choisir(depart)
		for b in _liste.get_children():
			if b is Button and b.get_meta("cle", "") == depart:
				b.grab_focus.call_deferred()
	_choisir_onglet(maxi(0, ONGLETS.find(onglet_depart)))


func _label(texte: String, taille: int, couleur: Color, police := "texte") -> Label:
	var l := Label.new()
	l.text = texte
	l.add_theme_font_override("font", Charte.police(police))
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	return l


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
			var fc := Creature.fiche_combat(cr, id, Creature.animal(cr.animal).get("rangee", "avant"))
			var cle: String = "creature_" + str(id)
			_c[cle] = {"c": Combattant.creer(fc), "base": fc, "modifs": {}, "etat": cr}
			_ordre.append({"cle": cle, "nom": Creature.nom(cr), "niveau": int(cr.niveau), "creature": true, "id_heros": id})

	# Les créatures apprivoisées, en réserve : mêmes fiches, sans héros lié.
	for i in Partie.reserve.size():
		var rc: Dictionary = Partie.reserve[i]
		if rc.is_empty() or Creature.animal(str(rc.get("animal", ""))).is_empty():
			continue
		var fr := Creature.fiche_combat(rc, "", Creature.animal(rc.animal).get("rangee", "avant"))
		var cle_r := "reserve_%d" % i
		_c[cle_r] = {"c": Combattant.creer(fr), "base": fr, "modifs": {}, "etat": rc}
		_ordre.append({"cle": cle_r, "nom": Creature.nom(rc), "niveau": int(rc.niveau), "creature": true, "id_heros": "", "reserve": i})


func _choisir(cle: String) -> void:
	if cle == _sel:
		return
	_sel = cle
	_emplacement_choisi = ""
	if _liste:
		for b in _liste.get_children():
			if b is Button:
				b.add_theme_color_override("font_color", Charte.couleur("ivoire") if b.get_meta("cle", "") == cle else Charte.couleur("brume"))
	_maj_portrait()
	_maj_contenu()


## Titre de la barre selon l'onglet : on sait toujours où l'on est.
const TITRES := {"Statistiques": "Héros", "Compétences": "Héros", "Voies": "Voies", "Équipement": "Équipement",
	"Créature": "Créatures", "Pacte": "Pacte", "Sac": "Sac", "Journal": "Journal", "Codex": "Codex"}


func _choisir_onglet(i: int) -> void:
	_onglet = i
	if _titre:
		_titre.text = TITRES.get(ONGLETS[i], ONGLETS[i])
	_emplacement_choisi = ""
	for j in _onglets.get_child_count():
		var b: Button = _onglets.get_child(j)
		b.button_pressed = j == i
		b.add_theme_color_override("font_color", Charte.couleur("or_pale") if j == i else Charte.couleur("brume"))
	_maj_contenu()


func _entree() -> Dictionary:
	for e in _ordre:
		if e.cle == _sel:
			return e
	return {}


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
	var sous := ("En réserve · rangée %s" % ("avant" if c.rangee == "avant" else "arrière")) if e.has("reserve") \
		else ("Créature de %s · %s" % [_c[e.id_heros].base.get("nom", e.id_heros), "avant" if c.rangee == "avant" else "arrière"]) if e.creature \
		else "%s · rangée %s" % [str(c.role).capitalize(), "avant" if c.rangee == "avant" else "arrière"]
	_portrait.add_child(_label(sous, 14, Charte.couleur("brume")))
	if not e.has("reserve"):
		# Les blessures restent entre les combats : PV actuels / PV max.
		var pv := Partie.pv_actuels(_sel, c.pv_max)
		var ratio := float(pv) / float(maxi(1, c.pv_max))
		_portrait.add_child(_label("PV  %d / %d" % [pv, c.pv_max], 16,
			Charte.couleur("ivoire") if ratio > 0.5 else (Color("e0b45a") if ratio > 0.25 else Color("e06a5a")), "chiffres"))
	# Silhouette provisoire (en attendant les portraits), liseré à la couleur de l'élément.
	var silh := Panel.new()
	silh.custom_minimum_size = Vector2(0, 200)
	var s := StyleBoxFlat.new()
	s.bg_color = Color("1f2a36")
	s.border_color = coul
	s.border_width_right = 4
	s.set_corner_radius_all(6)
	silh.add_theme_stylebox_override("panel", s)
	_portrait.add_child(silh)
	if not e.creature:
		var j := Partie.jauge_alignement(e.cle)
		var l := HBoxContainer.new()
		_portrait.add_child(l)
		var la := _label("ALIGNEMENT", 12, Charte.couleur("brume"), "chiffres")
		la.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_child(la)
		l.add_child(_label("%+d · %s" % [j, Partie.alignement(e.cle).capitalize()], 14, Charte.couleur("or_pale"), "chiffres"))
		var g := Control.new()
		g.custom_minimum_size.y = 18
		g.draw.connect(func():
			var w := g.size.x
			var cols := [Color("6b2a4f"), Color("3a3346"), Color("3b4048"), Color("3d4a3c"), Charte.couleur("or")]
			for k in 4:
				var x0 := w * k / 4.0
				var r := Rect2(x0, 5, w / 4.0, 8)
				g.draw_rect(r, cols[k].lerp(cols[k + 1], 0.5))
			var x := w * (j + 100) / 200.0
			g.draw_rect(Rect2(x - 2, 0, 4, 18), Charte.couleur("ivoire")))
		_portrait.add_child(g)
		var bouts := HBoxContainer.new()
		_portrait.add_child(bouts)
		var b1 := _label("−100 Chaos", 12, Charte.couleur("brume"), "chiffres")
		b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bouts.add_child(b1)
		bouts.add_child(_label("Bon +100", 12, Charte.couleur("brume"), "chiffres"))
	else:
		var etat: Dictionary = _c[_sel].etat
		var suivant := Creature.xp_pour_niveau_suivant(int(etat.niveau))
		var l := HBoxContainer.new()
		_portrait.add_child(l)
		var lx := _label("EXPÉRIENCE", 12, Charte.couleur("brume"), "chiffres")
		lx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_child(lx)
		l.add_child(_label("%d / %d" % [int(etat.xp), suivant], 14, Charte.couleur("ivoire"), "chiffres"))
		var b := ProgressBar.new()
		b.show_percentage = false
		b.custom_minimum_size.y = 8
		b.max_value = maxi(suivant, 1)
		b.value = int(etat.xp)
		var f := StyleBoxFlat.new()
		f.bg_color = Color("6fd0cb")
		f.set_corner_radius_all(4)
		b.add_theme_stylebox_override("fill", f)
		_portrait.add_child(b)
	# Une créature de la réserve peut prendre la place de celle d'un héros.
	if e.has("reserve"):
		for id in Partie.equipe_active():
			var nom_h := str(Donnees.entree("combattants", "combattants", str(id)).get("nom", id))
			var bt := Button.new()
			bt.text = "Confier à %s" % nom_h
			bt.tooltip_text = "Elle devient la créature de %s ; l'actuelle passe en réserve." % nom_h
			var i_r: int = e.reserve
			bt.pressed.connect(func(): _echanger(i_r, str(id)))
			_portrait.add_child(bt)


## Échange une créature de la réserve avec celle d'un héros, puis rouvre le menu à jour.
func _echanger(i_reserve: int, id_heros: String) -> void:
	if i_reserve < 0 or i_reserve >= Partie.reserve.size():
		return
	var nouvelle: Dictionary = Partie.reserve[i_reserve]
	var ancienne := Partie.creature(id_heros)
	Partie.etat_heros(id_heros).creature = nouvelle
	if ancienne.is_empty():
		Partie.reserve.remove_at(i_reserve)
	else:
		Partie.reserve[i_reserve] = ancienne
	Journal.info("%s prend %s comme créature." % [id_heros, Creature.nom(nouvelle)])
	var parent := get_parent()
	var neuf = load("res://scripts/menu/menu_equipe.gd").new()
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
		"Créature":
			_onglet_creature()
		"Pacte":
			_onglet_pacte()
		"Voies":
			_onglet_voies()
		"Équipement":
			_onglet_equipement()
		"Sac":
			_onglet_sac()
		"Journal":
			_onglet_journal()
		"Codex":
			_onglet_codex()


# --- Statistiques ---

func _ligne_stats(cells: Array, entete := false, stat := "") -> Control:
	var b: Control
	if entete:
		b = PanelContainer.new()
		b.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		var bt := Button.new()
		bt.focus_mode = Control.FOCUS_ALL
		bt.custom_minimum_size.y = 28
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
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	for i in cells.size():
		var cell: Array = cells[i]
		var l := _label(cell[0], 12 if entete else (17 if i == 4 else 15), cell[1], "chiffres" if (entete or i > 0) else "texte")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_stretch_ratio = 1.6 if i == 0 else 1.0
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(l)
	if entete:
		b.custom_minimum_size.y = 24
	return b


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


func _txt(s: String, v: float, signe := false) -> String:
	var plate: bool = s in Combattant.STATS_PLATES
	var t := ("%+d" % int(round(v))) if signe else ("%d" % int(round(v)))
	return t + (" %" if plate else "")


func _onglet_stats() -> void:
	var gris := Charte.couleur("brume")
	var hid := _heros_sel()
	if hid != "":
		var libres := Voies.points_libres(hid)
		_contenu.add_child(_label("POINTS D'AMÉLIORATION · %d LIBRE%s SUR %d" % [libres, "S" if libres > 1 else "", Voies.points_gagnes(hid)], 12,
			Charte.couleur("cristal") if libres > 0 else gris, "chiffres"))
	var entete := [["STAT", gris], ["BASE", gris], ["ÉQUIP.", gris], ["BONUS", gris], ["TOTAL", gris]]
	if hid != "":
		entete.append(["AMÉL.", gris])
	_contenu.add_child(_ligne_stats(entete, true))
	var premier: Control = null
	for s in Combattant.ORDRE_STATS:
		var o := _origine(s)
		var vert := Color("9ee6b0")
		var eteint := Color("4c5a66")
		var rouge := Color("f29a8f")
		var cells := [
			[Combattant.NOMS_STATS[s], Charte.couleur("ivoire")],
			[_txt(s, o.base), Charte.couleur("ivoire")],
			[_txt(s, o.equip, true) if o.equip != 0.0 else "0", vert if o.equip > 0.0 else eteint],
			[_txt(s, o.bonus, true) if o.bonus != 0.0 else "0", (vert if o.bonus > 0.0 else rouge) if o.bonus != 0.0 else eteint],
			[_txt(s, o.total), Charte.couleur("ivoire")],
		]
		if hid != "":
			cells.append(_cellule_amelio(hid, s))
		var l := _ligne_stats(cells, false, s)
		if hid != "" and Voies.ameliorable(s):
			_brancher_amelio(l as Button, hid, s)
		_contenu.add_child(l)
		if premier == null:
			premier = l
	_detail_stat(_stat_sel)


## Case « AMÉL. » : nombre d'améliorations achetées et coût de la suivante.
func _cellule_amelio(hid: String, s: String) -> Array:
	if not Voies.ameliorable(s):
		return ["—", Color("4c5a66")]
	var nb := int(Voies.ameliorations(hid).get(s, 0))
	var cout := Voies.cout_amelio(hid, s)
	var peut := cout <= Voies.points_libres(hid)
	var t := ("%d · " % nb if nb > 0 else "") + "%d pt" % cout
	return [t, Charte.couleur("cristal") if peut else Color("4c5a66")]


## Valider (clic, Entrée) achète une amélioration ; clic droit ou Retour arrière la rend.
func _brancher_amelio(b: Button, hid: String, s: String) -> void:
	b.set_meta("cle", "stat_" + s)
	b.pressed.connect(func():
		if Voies.ameliorer(hid, s):
			_rafraichir(_sel, "stat_" + s)
		else:
			_detail.text += "\n[color=#f29a8f]Pas assez de points libres (il en faut %d).[/color]" % Voies.cout_amelio(hid, s))
	b.gui_input.connect(func(ev):
		var rendre: bool = (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT) or (
			ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_BACKSPACE)
		if rendre:
			b.accept_event()
			if Voies.annuler_amelio(hid, s):
				_rafraichir(_sel, "stat_" + s))


func _detail_stat(s: String) -> void:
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
		t += " Ici : dégâts reçus ×%.2f." % (30.0 / (30.0 + o.total))
	var hid := _heros_sel()
	if hid != "" and Voies.ameliorable(s):
		var taille := float(Voies.regles_amelio().get("taille", {}).get(s, 0.0))
		var nb := int(Voies.ameliorations(hid).get(s, 0))
		t += "\n[color=#%s]Amélioration : %s par achat (%d acheté%s). Prochaine : %d point%s%s. Valider pour acheter, clic droit ou Retour arrière pour rendre.[/color]" % [
			Charte.couleur("cristal").to_html(false), _txt(s, taille, true), nb, "s" if nb > 1 else "",
			Voies.cout_amelio(hid, s), "s" if Voies.cout_amelio(hid, s) > 1 else "",
			" (moitié prix grâce à une Voie au rang Initié)" if Voies.moitie_prix(hid, s) else ""]
	_detail.text = t


# --- Compétences ---

func _onglet_competences() -> void:
	var c = _c[_sel].c
	for id in c.competences:
		var comp := Donnees.entree("competences", "competences", str(id))
		if comp.is_empty():
			continue
		var el: String = comp.get("element", "neutre")
		var coul := Elements.couleur(el) if el != "neutre" else Charte.couleur("ivoire")
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		v.add_child(h)
		var ic := TextureRect.new()
		ic.texture = Icones.element(el, 18, coul)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		h.add_child(ic)
		var n := _label(str(comp.get("nom", id)), 17, coul.lightened(0.1))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(n)
		var genre: String = {"degats": "Dégâts %s" % ("magiques" if comp.get("nature", "") == "magique" else "physiques"),
			"soin": "Soin", "effet": "Effet", "capture": "Apprivoiser", "passer": "Passer"}.get(str(comp.get("type", "")), "")
		if comp.has("puissance"):
			genre += " · ×%s" % str(comp.puissance).replace(".", ",")
		h.add_child(_label(genre, 13, Charte.couleur("brume"), "chiffres"))
		var d := _label(str(comp.get("desc", "")), 14, Charte.couleur("brume"))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(d)
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_bottom", 10)
		m.add_child(v)
		_contenu.add_child(m)


# --- Créature ---

func _onglet_creature() -> void:
	var e := _entree()
	var cle: String = str(e.cle) if e.has("reserve") else "creature_" + str(e.id_heros)
	if not _c.has(cle):
		_contenu.add_child(_label("Pas encore de créature : le Pacte se scelle au Cercle, dans le Bois de Cendre.", 15, Charte.couleur("brume")))
		return
	var etat: Dictionary = _c[cle].etat
	_contenu.add_child(_label(Creature.nom(etat), 22, Charte.couleur("ivoire"), "titre"))
	var a := Creature.animal(etat.animal)
	_contenu.add_child(_label("%s · niveau %d · stade %d · affinité %s" % [a.get("nom", etat.animal), int(etat.niveau), Creature.stade(etat),
		Elements.nom(str(a.get("affinite", "neutre")))], 14, Charte.couleur("brume")))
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


# --- Pacte ---

func _onglet_pacte() -> void:
	var e := _entree()
	if e.has("reserve"):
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

## Recalcule la fiche d'un héros après un changement (Voie, passif, équipement).
func _recalculer(id: String) -> void:
	var d := Voies.fiche(id)
	_c[id] = {"c": Combattant.creer(d), "base": d, "modifs": Partie.modifs_combattants.get(id, {}), "origines": d._origines}
	_maj_portrait()


## Une ligne cliquable (style des lignes de stats) : texte à gauche, valeur à droite.
func _bouton_ligne(texte: String, droite: String, couleur: Color, action: Callable, survol: Callable) -> Button:
	var bt := Button.new()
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
	bt.focus_entered.connect(survol)
	bt.mouse_entered.connect(func(): bt.grab_focus())
	bt.pressed.connect(action)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -8
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bt.add_child(h)
	var g := _label(texte, 16, couleur)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.clip_text = true
	h.add_child(g)
	var dr := _label(droite, 14, Charte.couleur("brume"), "chiffres")
	dr.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(dr)
	return bt


func _titre_section(t: String) -> void:
	_contenu.add_child(_espace(6))
	_contenu.add_child(_label(t, 12, Charte.couleur("brume"), "chiffres"))


func _heros_sel() -> String:
	var e := _entree()
	if e.is_empty() or e.creature:
		return ""
	return str(e.id_heros)


## Rouvre l'onglet en gardant le focus sur la ligne de même clé.
func _rafraichir(id: String, garder := "") -> void:
	_recalculer(id)
	_maj_contenu()
	if garder != "":
		for b in _contenu.get_children():
			if b is Button and b.get_meta("cle", "") == garder:
				b.grab_focus.call_deferred()
				return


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
	t += "Stats (Voie principale) : %s\n" % ", ".join(mods)
	var fam: PackedStringArray = []
	for f in v.get("armes", []) + v.get("armures", []):
		fam.append(str(Voies.NOMS_FAMILLES.get(f, f)))
	t += "Porte sans perte : %s\n" % ", ".join(fam)
	var rangs: Array = Voies.regles().get("rangs", [])
	var r := Voies.rang(id, k)
	for i in rangs.size():
		var bloc: Dictionary = v.get("rangs", {}).get(str(rangs[i].id), {})
		if bloc.is_empty():
			continue
		var cs: PackedStringArray = []
		for a in bloc.get("actives", []):
			cs.append(str(Donnees.entree("competences", "competences", Voies.face(a, id)).get("nom", a)))
		if bloc.has("passif"):
			cs.append("passif " + str(Voies.passif(bloc.passif).get("nom", bloc.passif)))
		var col := Charte.couleur("ivoire") if i <= r else Color("4c5a66")
		t += "[color=#%s]%s (%d Maîtrise, niv. %d) : %s[/color]\n" % [col.to_html(false), rangs[i].nom, int(rangs[i].maitrise), int(rangs[i].niveau), ", ".join(cs)]
	return t


func _onglet_voies() -> void:
	var id := _heros_sel()
	if id == "":
		_contenu.add_child(_label("Les Voies sont celles des héros. Choisis un héros à gauche.", 15, Charte.couleur("brume")))
		return
	var e := Voies.etat(id)
	var nb := Voies.nb_secondaires()
	_contenu.add_child(_label("Niveau %d · XP %d / %d" % [int(e.niveau), int(e.xp), Voies.xp_pour_niveau_suivant(int(e.niveau))], 18, Charte.couleur("or_pale"), "titre"))
	var aide := _label("Entrée : Voie principale (ses stats, ses passifs, toute la Maîtrise). Clic droit ou S : Voie secondaire (ses compétences seulement, 25 %% de la Maîtrise). Secondaires possibles : %d." % nb, 13, Charte.couleur("brume"))
	aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(aide)
	_titre_section("VOIES")
	var premier: Button = null
	for k in Voies.voies():
		var v := Voies.voie(k)
		var role := "principale" if k == e.voie else ("secondaire" if k in e.secondaires else "")
		var suiv := Voies.rang_suivant(id, k)
		var droite := "%s · Maîtrise %d%s" % [Voies.nom_rang(Voies.rang(id, k)), int(Voies.maitrise(id, k)), (" / %d" % int(suiv.maitrise)) if not suiv.is_empty() else ""]
		var col := Charte.couleur("or_pale") if role == "principale" else (Charte.couleur("cristal") if role == "secondaire" else Charte.couleur("ivoire"))
		var kk: String = k
		var b := _bouton_ligne("%s%s" % [v.get("nom", k), ("  · " + role) if role != "" else ""], droite, col,
			func():
				Voies.choisir_voie(id, kk)
				_rafraichir(id, "voie_" + kk),
			func(): _detail.text = _texte_voie(id, kk))
		b.set_meta("cle", "voie_" + kk)
		b.gui_input.connect(func(ev):
			var sec: bool = (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT) or (
				ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_S)
			if sec:
				b.accept_event()
				if not Voies.basculer_secondaire(id, kk):
					_detail.text = "[color=#f29a8f]Impossible : c'est la Voie principale, ou les %d place(s) de secondaire sont prises.[/color]" % nb
				else:
					_rafraichir(id, "voie_" + kk))
		_contenu.add_child(b)
		if premier == null:
			premier = b
	# Passifs.
	_titre_section("PASSIFS · %d / %d POINTS" % [Voies.cout_passifs(id), Voies.budget_passifs(id)])
	for p in Voies.ouvert(id, str(e.voie)).passifs:
		var ps := Voies.passif(str(p))
		var pp := str(p)
		var b := _bouton_ligne(str(ps.get("nom", p)), "de la Voie · gratuit", Charte.couleur("or_pale"), func(): pass,
			func(): _detail.text = "[b]%s[/b] (passif de la Voie principale, gratuit)\n%s" % [ps.get("nom", pp), ps.get("desc", "")])
		_contenu.add_child(b)
	var dispo := Voies.passifs_disponibles(id)
	if dispo.is_empty():
		_contenu.add_child(_label("Aucun autre passif ouvert pour l'instant.", 13, Charte.couleur("brume")))
	for p in dispo:
		var ps := Voies.passif(str(p))
		var pp := str(p)
		var porte: bool = pp in e.passifs
		var b := _bouton_ligne(("Équipé : " if porte else "") + str(ps.get("nom", p)), "%s · %d pt" % [Voies.voie(str(ps.get("voie", ""))).get("nom", ""), int(ps.get("cout", 1))],
			Charte.couleur("cristal") if porte else Charte.couleur("ivoire"),
			func():
				if not Voies.basculer_passif(id, pp):
					_detail.text = "[color=#f29a8f]Pas assez de points de passif (%d / %d).[/color]" % [Voies.cout_passifs(id), Voies.budget_passifs(id)]
				else:
					_rafraichir(id, "passif_" + pp),
			func(): _detail.text = "[b]%s[/b] · coûte %d point(s)\n%s\nEntrée : %s." % [ps.get("nom", pp), int(ps.get("cout", 1)), ps.get("desc", ""), "retirer" if porte else "équiper"])
		b.set_meta("cle", "passif_" + pp)
		_contenu.add_child(b)
	if premier:
		premier.grab_focus.call_deferred()


# --- Équipement ---

var _emplacement_choisi := ""


func _onglet_equipement() -> void:
	var id := _heros_sel()
	if id == "":
		_contenu.add_child(_label("Une créature ne porte pas d'équipement (harnais et charmes : plus tard).", 15, Charte.couleur("brume")))
		return
	if _emplacement_choisi != "":
		_liste_pieces(id, _emplacement_choisi)
		return
	var e := Voies.etat(id)
	_contenu.add_child(_label("Voie principale : %s" % Voies.voie(str(e.voie)).get("nom", ""), 16, Charte.couleur("or_pale"), "titre"))
	var aide := _label("Hors de sa Voie, une pièce perd 15 % de ses stats de base (un passif Maniement l'évite). Entrée : changer.", 13, Charte.couleur("brume"))
	aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contenu.add_child(aide)
	_contenu.add_child(_espace(6))
	var premier: Button = null
	for em in Voies.EMPLACEMENTS:
		var o := str(e.equipement.get(em, ""))
		var nom := str(Voies.objet(o).get("nom", o)) if o != "" else "—"
		var perte := o != "" and not Voies.manie(id, o)
		var emm: String = em
		var b := _bouton_ligne("%s : %s" % [Voies.NOMS_EMPLACEMENTS[em], nom], ("hors Voie −15 %" if perte else ""),
			Charte.couleur("ivoire") if o != "" else Charte.couleur("brume"),
			func():
				_emplacement_choisi = emm
				_maj_contenu(),
			func(): _detail.text = _texte_piece(id, o) if o != "" else "Emplacement vide. Entrée : choisir une pièce du sac.")
		b.set_meta("cle", "em_" + em)
		_contenu.add_child(b)
		if premier == null:
			premier = b
	if premier:
		premier.grab_focus.call_deferred()


func _texte_piece(id: String, o: String) -> String:
	var ob := Voies.objet(o)
	var t := "[b][color=#%s]%s[/color][/b]\n%s\n%s" % [Charte.couleur("ivoire").to_html(false), ob.get("nom", o), Voies.resume_piece(o), ob.get("desc", "")]
	if not Voies.manie(id, o):
		t += "\n[color=#f29a8f]Hors de la Voie principale : −15 % des stats de base.[/color]"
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
		var b := _bouton_ligne("%s ×%d" % [Voies.objet(oo).get("nom", oo), int(Partie.inventaire[o])], ("hors Voie −15 %" if not Voies.manie(id, oo) else ""),
			Charte.couleur("ivoire"),
			func():
				Voies.equiper(id, em, oo)
				_recalculer(id)
				_retour_emplacements(em),
			func(): _detail.text = _texte_piece(id, oo) + "\nSi tu la portes : " + Voies.texte_deltas(deltas))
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
	_contenu.add_child(_label("QUÊTES", 12, Charte.couleur("brume"), "chiffres"))


# --- Sac (commun au groupe) ---

func _onglet_sac() -> void:
	_contenu.add_child(_label("Éclats : %d" % Partie.argent, 20, Charte.couleur("or_pale"), "titre"))
	var table := Donnees.table("objets", "objets")
	var ids: Array = Partie.inventaire.keys()
	if ids.is_empty():
		_contenu.add_child(_label("Le sac est vide.", 14, Charte.couleur("brume")))
		return
	# Consommables d'abord, puis le reste, puis les objets de quête.
	ids.sort_custom(func(a, b):
		var oa: Dictionary = table.get(a, {})
		var ob: Dictionary = table.get(b, {})
		var ra := 0 if oa.get("combat", false) else (2 if oa.get("quete", false) else 1)
		var rb := 0 if ob.get("combat", false) else (2 if ob.get("quete", false) else 1)
		return ra < rb if ra != rb else str(a) < str(b))
	for id in ids:
		var o: Dictionary = table.get(id, {})
		var genre := "combat" if o.get("combat", false) else ("quête" if o.get("quete", false) else "divers")
		var titre := _label("%s ×%d  · %s" % [o.get("nom", id), int(Partie.inventaire[id]), genre], 16,
			Charte.couleur("or_pale") if o.get("quete", false) else Charte.couleur("ivoire"))
		_contenu.add_child(titre)
		var d := _label(o.get("desc", ""), 13, Charte.couleur("brume"))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_contenu.add_child(d)
		# Hors combat, un soin se donne à un membre blessé du groupe.
		var soin := float(o.get("effet", {}).get("soin_pct", 0.0))
		if soin > 0.0:
			for e in _ordre:
				if e.has("reserve"):
					continue
				var cle: String = e.cle
				var pvm: int = _c[cle].c.pv_max
				var pv := Partie.pv_actuels(cle, pvm)
				if pv >= pvm:
					continue
				var gain := mini(pvm - pv, int(round(pvm * soin / 100.0)))
				var objet: String = id
				var bt := _bouton_ligne("    Donner à %s  (+%d PV)" % [e.nom, gain], "%d / %d" % [pv, pvm], Charte.couleur("ivoire"),
					func(): _soigner_hors_combat(objet, cle, gain), func(): pass)
				bt.set_meta("cle", objet + ":" + cle)
				_contenu.add_child(bt)
		_contenu.add_child(_espace(8))


func _soigner_hors_combat(objet: String, cle: String, gain: int) -> void:
	if int(Partie.inventaire.get(objet, 0)) <= 0:
		return
	Partie.ajouter_objet(objet, -1)
	var manque := int(Partie.pv_manquants.get(cle, 0)) - gain
	if manque > 0:
		Partie.pv_manquants[cle] = manque
	else:
		Partie.pv_manquants.erase(cle)
	_maj_portrait()
	_maj_contenu()


# --- Journal des quêtes ---

func _onglet_journal() -> void:
	_journal_gravures()
	var liste := Quetes.journal()
	if liste.is_empty():
		_contenu.add_child(_label("Aucune quête pour l'instant. Parlez aux gens.", 14, Charte.couleur("brume")))
		return
	for q in liste:
		var finie: bool = q.etat == "finie"
		_contenu.add_child(_label(str(q.nom) + ("  (terminée)" if finie else ""), 17,
			Charte.couleur("brume") if finie else Charte.couleur("or_pale"), "titre"))
		var t := _label(str(q.texte), 14, Charte.couleur("brume") if finie else Charte.couleur("ivoire"))
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_contenu.add_child(t)
		_contenu.add_child(_espace(10))


# --- Codex (facultatif : bestiaire, éléments, règles) ---

const ROLES_CODEX := {"degats": "dégâts", "tank": "rempart", "soin": "soutien", "soutien": "soutien", "controle": "contrôle"}


func _onglet_codex() -> void:
	var animaux := Donnees.table("animaux", "animaux")
	var vus := 0
	for a in animaux:
		if Partie.bestiaire.has(a):
			vus += 1
	_titre_section("BESTIAIRE · %d / %d ANIMAUX VUS" % [vus, animaux.size()])
	var premier: Control = null
	for a in animaux:
		var id: String = a
		var fiche: Dictionary = animaux[id]
		var vu := Partie.bestiaire.has(id)
		var el := str(fiche.get("affinite", "neutre"))
		var droite := ""
		if vu:
			var cap := int(Partie.bestiaire[id].get("captures", 0))
			droite = Elements.nom(el) + (" · %d apprivoisé%s" % [cap, "s" if cap > 1 else ""] if cap > 0 else "")
		var b := _bouton_ligne(str(fiche.get("nom", id)) if vu else "???", droite,
			Elements.couleur(el) if vu else Color("4c5a66"), func(): pass, func(): _detail.text = _codex_animal(id))
		_contenu.add_child(b)
		if premier == null:
			premier = b
	var ennemis: Array = Partie.drapeaux.get("codex_ennemis", [])
	if not ennemis.is_empty():
		_titre_section("ADVERSAIRES RENCONTRÉS · %d" % ennemis.size())
		for e in ennemis:
			var eid := str(e)
			var d := Donnees.entree("combattants", "combattants", eid)
			var els: Array = d.get("elements", ["neutre"])
			var el0 := str(els[0]) if not els.is_empty() else "neutre"
			_contenu.add_child(_bouton_ligne(str(d.get("nom", eid)), Elements.nom(el0), Elements.couleur(el0), func(): pass,
				func(): _detail.text = _codex_ennemi(eid)))
	_titre_section("ÉLÉMENTS")
	for el in ["feu", "vent", "foudre", "eau", "flore", "terre", "faune"]:
		var e: String = el
		_contenu.add_child(_bouton_ligne(Elements.nom(e), "", Elements.couleur(e), func(): pass, func(): _detail.text = _codex_element(e)))
	_titre_section("RÈGLES DU PACTE")
	for r in REGLES_CODEX:
		var regle: Array = r
		_contenu.add_child(_bouton_ligne(regle[0], "", Charte.couleur("ivoire"), func(): pass,
			func(): _detail.text = "[b]%s[/b]\n%s" % [regle[0], regle[1]]))
	if premier:
		premier.grab_focus.call_deferred()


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
	return t


func _codex_ennemi(id: String) -> String:
	var d := Donnees.entree("combattants", "combattants", id)
	var t := "[b]%s[/b]\n" % d.get("nom", id)
	var els: PackedStringArray = []
	for e in d.get("elements", []):
		els.append(Elements.nom(str(e)))
	if not els.is_empty():
		t += "Éléments : %s\n" % ", ".join(els)
	var faibles: PackedStringArray = []
	var forts: PackedStringArray = []
	for att in ["feu", "vent", "foudre", "eau", "flore", "terre", "faune"]:
		var m := Elements.multiplicateur(att, d.get("elements", []))
		if m > 1.0:
			faibles.append("%s ×%s" % [Elements.nom(att), str(m)])
		elif m < 1.0:
			forts.append("%s %s" % [Elements.nom(att), "le soigne" if m < 0.0 else "×" + str(m)])
	if not faibles.is_empty():
		t += "Craint : %s\n" % ", ".join(faibles)
	if not forts.is_empty():
		t += "Résiste : %s" % ", ".join(forts)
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
	t += "[color=#93a0ab]Les points de chaque élément de la cible s'additionnent : 2 et plus ×2 · 1 ×1,5 · 0,5 ×1,2 · −0,5 ×0,8 · −1 ×0,5 · −2 la cible est soignée.[/color]"
	return t


const REGLES_CODEX := [
	["Toucher", "Chance de toucher = PRÉ de l'attaquant − ESQ de la cible (+ bonus de la compétence), entre 5 % et 100 %. Le pourcentage affiché est le vrai : aucun dé caché."],
	["Dégâts", "Puissance × ATQ (ou MAG) × 2 × 30 / (30 + DÉF (ou RÉS)) × élément, puis ±5 % de hasard. Plus la défense monte, moins chaque point compte."],
	["Critique", "Chance = CRIT de l'attaquant. Un critique multiplie les dégâts par 1 + DÉG. CRIT / 100 et fait perdre 5 de moral à la cible."],
	["Parade", "Contre une attaque physique au corps à corps seulement : chance = PARADE de la cible (95 % au plus). Une parade annule le coup et coûte 5 de moral à l'attaquant."],
	["Jauge de tour", "Chaque instant, la jauge de chacun monte de sa VIT ; à 1000, il joue. Au départ, la jauge vaut VIT × 10. Passer garde la moitié de la jauge."],
	["Moral", "Il baisse quand un allié tombe (−15, −30 de plus pour la créature de son héros), sur un critique ou une parade, et si son camp est moins nombreux. Sous 50 : ébranlé (−10 % aux stats). Sous 25 : panique, 30 % de chance de perdre son tour ; une bête sauvage tente de fuir."],
	["Fortune", "Chaque héros a 1 point de Fortune par combat, partagé avec sa créature. Il relance un jet raté ou paré, un critique subi, un apprivoisement manqué ou une panique. Le nouveau jet compte, même s'il est pire. Refuser garde le point."],
	["Apprivoiser", "Chance = 10 % + 50 % × la part de PV perdus, +10 % si la bête est ébranlée, +30 % si elle panique, entre 5 % et 95 %."],
	["Améliorations", "Chaque niveau gagné donne 3 points d'amélioration à dépenser dans l'onglet Statistiques. La n-ième amélioration d'une même stat coûte n points, moitié prix (arrondi au-dessus) si une de vos Voies au rang Initié ou plus compte cette stat. On peut tout rendre hors combat."],
	["Repos", "Les PV perdus restent d'un combat à l'autre. Un feu de camp, le sanctuaire ou un remède les rend. Après une défaite, tout le groupe se relève reposé."],
]


func _espace(h: int) -> Control:
	var e := Control.new()
	e.custom_minimum_size = Vector2(0, h)
	return e


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _emplacement_choisi != "" and ONGLETS[_onglet] == "Équipement":
		get_viewport().set_input_as_handled()
		_retour_emplacements(_emplacement_choisi)
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("equipe") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		fermer()
	elif event.is_action_pressed("carte"):
		var sens := -1 if Input.is_key_pressed(KEY_SHIFT) else 1
		var i := _onglet
		i = posmod(i + sens, ONGLETS.size())
		_choisir_onglet(i)
		get_viewport().set_input_as_handled()


func fermer() -> void:
	get_tree().paused = false
	ferme.emit()
	queue_free()
