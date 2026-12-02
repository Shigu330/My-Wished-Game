extends CanvasLayer
## Menu Équipe (maquette « Fiche de personnage » de la Charte du Reliquaire).
## À gauche les héros, chacun suivi de sa créature ; au centre le portrait (élément, rangée,
## alignement, expérience) ; à droite l'onglet choisi :
## - Statistiques : les 12 stats avec leur origine (base, équipement, bonus, total) et le détail
##   de la stat choisie ;
## - Compétences ; Créature (évolution, parts d'éléments) ; Pacte (choix et alignement).
## L'onglet Équipement arrivera avec les Voies.

signal ferme

const FicheCompetence := preload("res://scripts/systeme/fiche_competence.gd")
const EffetsSpeciaux := preload("res://scripts/systeme/effets_speciaux.gd")
const Alignement := preload("res://scripts/systeme/alignement.gd")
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
const Portrait3D := preload("res://scripts/interface/portrait_3d.gd")
const Infobulle := preload("res://scripts/interface/infobulle.gd")
const Qualite := preload("res://scripts/systeme/qualite.gd")
const AutoEquiper := preload("res://scripts/systeme/auto_equiper.gd")
const Alterations := preload("res://scripts/interface/alterations.gd")
const Sons := preload("res://scripts/systeme/sons.gd")

const ONGLETS := ["Statistiques", "Compétences", "Évolution", "Voies", "Équipement", "Pacte", "Apparence", "Réserve", "Sac", "Journal", "Codex"]
## Une même fiche pour les héros et les créatures : mêmes deux premiers onglets, puis ce qui leur est propre.
const FICHE_HEROS := ["Statistiques", "Compétences", "Voies", "Équipement", "Pacte", "Apparence"]
const FICHE_CREATURE := ["Statistiques", "Compétences", "Évolution", "Équipement"]
## Onglets communs au groupe : ils prennent toute la largeur.
const GROUPE := ["Réserve", "Sac", "Journal", "Codex"]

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
	"parade": "Garde : chance de diviser par deux les dégâts d'un coup, quel qu'il soit (40 % au plus).",
	"critique": "Chance de coup critique.",
	"degats_crit": "Dégâts en plus sur un critique.",
	"volonte": "Protège le Moral : perte réelle = perte × 100 / (100 + VOL).",
}

var _c := {}           # cles (id héros ou "creature_<id>") -> combattant
var _ordre: Array = [] # [{cle, nom, niveau, creature, id_heros}]
var _sel := ""
var _echange := ""     # compétence du répertoire qui attend l'active qu'elle remplace (créature, P-79)
var _onglet := 0
var _stat_sel := "pv_max"
## Ouverture depuis le menu pause : onglet de départ (nom dans ONGLETS) et sélection d'une créature.
var onglet_depart := ""
var creature_d_abord := false
## Si renseigné : la fiche ouverte au départ (id d'un héros, ou « creature_<id> »).
var selection_depart := ""
var _titre: Label

var _liste: VBoxContainer
var _onglets: HBoxContainer
var _portrait: VBoxContainer
var _contenu: VBoxContainer
var _detail: RichTextLabel
var _panneau_liste: Control
var _panneau_portrait: Control
var _aide: Label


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


## PV actuels hors combat : héros et créatures liées dans Partie.pv_manquants, créatures portées dans leur fiche.
func _pv(e: Dictionary, pv_max: int) -> int:
	if e.has("portee"):
		return clampi(pv_max - int(_c[e.cle].etat.get("pv_manquants", 0)), 0, pv_max)
	return Partie.pv_actuels(e.cle, pv_max)


## XP actuelle et XP du niveau suivant, héros ou créature.
func _xp(e: Dictionary) -> Vector2i:
	if e.creature:
		var etat: Dictionary = _c[e.cle].etat
		return Vector2i(int(etat.xp), Creature.xp_pour_niveau_suivant(int(etat.niveau)))
	var ve := Voies.etat(str(e.id_heros))
	return Vector2i(int(ve.get("xp", 0)), Voies.xp_pour_niveau_suivant(int(ve.get("niveau", 1))))


func _couleur_pv(ratio: float) -> Color:
	return Color("7fcf8a") if ratio > 0.5 else (Color("e0b45a") if ratio > 0.25 else Color("e06a5a"))


func _barre(ratio: float, couleur: Color, hauteur: int) -> Control:
	var g := Control.new()
	g.custom_minimum_size.y = hauteur
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.draw.connect(func():
		g.draw_rect(Rect2(Vector2.ZERO, g.size), Color("0b1117"))
		g.draw_rect(Rect2(Vector2.ZERO, Vector2(g.size.x * clampf(ratio, 0.0, 1.0), g.size.y)), couleur))
	return g


## Une jauge titrée du portrait : « PV       77 / 202 » puis la barre.
func _jauge(titre: String, droite: String, ratio: float, couleur: Color) -> void:
	var l := HBoxContainer.new()
	_portrait.add_child(l)
	var la := _label(titre, 12, Charte.couleur("brume"), "chiffres")
	la.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_child(la)
	l.add_child(_label(droite, 14, Charte.couleur("ivoire"), "chiffres"))
	_portrait.add_child(_barre(ratio, couleur, 6))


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


## Titre de la barre selon l'onglet : on sait toujours où l'on est.
const TITRES := {"Statistiques": "Équipe", "Compétences": "Équipe", "Évolution": "Équipe", "Voies": "Équipe", "Équipement": "Équipe",
	"Pacte": "Équipe", "Apparence": "Équipe", "Réserve": "Réserve", "Sac": "Sac", "Journal": "Journal", "Codex": "Codex"}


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

const Personnages := preload("res://scripts/monde/personnages.gd")
var _apparence_changee := false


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


## Cadrage (02/12) : un bloc qui défile en hauteur, pour qu'une colonne longue (liste des héros, portrait)
## ne donne pas au menu une hauteur minimale plus grande que la fenêtre.
func _defilement_vertical(contenu: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	s.follow_focus = true
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(contenu)
	return s


## Hauteur du bas de page : environ un cinquième de la zone visible (entre 96 et 220), pour qu'il reste
## toujours entièrement à l'écran ; au-delà, son texte défile (et l'infobulle de la ligne le montre en entier).
func _ajuster_detail() -> void:
	if _detail == null or not is_inside_tree():
		return
	var h := get_viewport().get_visible_rect().size.y
	_detail.custom_minimum_size.y = clampf(h * 0.2, 96.0, 220.0)


## Effets de la rangée, en clair (mêmes règles que regles.gd et arene_regles.gd).
## « creature » : le même effet, dit pour la créature (elle a sa propre rangée depuis le 02/12).
static func texte_formation(rangee: String, creature := false) -> String:
	if creature:
		if rangee == "arriere":
			return "Arrière : les coups au corps à corps ne l'atteignent pas tant qu'un allié debout tient la rangée avant (sauf allonge : lance, arc, qui frappent à 100 % ou moins selon l'arme)."
		return "Avant : elle protège la rangée arrière des coups au corps à corps, mais tous les coups l'atteignent."
	if rangee == "arriere":
		return "Arrière : les coups au corps à corps ne t'atteignent pas tant qu'un allié debout tient la rangée avant (sauf allonge : lance, arc, qui frappent à 100 % ou moins selon l'arme). Ta créature a sa propre rangée (sur sa fiche)."
	return "Avant : tu protèges la rangée arrière des coups au corps à corps, mais tous les coups t'atteignent. Ta créature a sa propre rangée (sur sa fiche)."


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


## État sauvegardé d'une créature de la fiche (liée ou portée), {} pour un héros.
func _etat_creature(e: Dictionary) -> Dictionary:
	if e.has("reserve"):
		return Partie.reserve[int(e.reserve)]
	if not e.creature:
		return {}
	if e.has("portee"):
		return Partie.portees[int(e.portee)]
	return Partie.creature(str(e.id_heros))


func _nom_actuel(e: Dictionary) -> String:
	var etat := _etat_creature(e)
	if e.creature or e.has("reserve"):
		return str(etat.get("nom_donne", ""))
	return str(Partie.etat_heros(str(e.cle)).get("nom", ""))


func _nom_de_base(e: Dictionary) -> String:
	if e.creature or e.has("reserve"):
		return Creature.nom_espece(_etat_creature(e))
	return Partie.nom_origine(str(e.cle))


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


## Rouvre le menu sur la même fiche et le même onglet (les noms sont recalculés partout).
func _rouvrir_sur(cle: String) -> void:
	var parent := get_parent()
	var neuf = load("res://scripts/menu/menu_equipe.gd").new()
	neuf.onglet_depart = ONGLETS[_onglet]
	neuf.selection_depart = cle
	queue_free()
	parent.add_child(neuf)


func _bouton_lien(texte: String, cle: String) -> Button:
	var bt := Button.new()
	bt.text = texte + "  →"
	bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
	bt.add_theme_font_size_override("font_size", 14)
	bt.add_theme_color_override("font_color", Charte.couleur("cristal"))
	bt.pressed.connect(func(): _aller_a(cle))
	return bt


## Choisit un personnage en gardant l'onglet, et met le focus sur sa carte.
func _aller_a(cle: String) -> void:
	_choisir(cle)
	for b in _liste.get_children():
		if b is Button and b.get_meta("cle", "") == cle:
			b.grab_focus.call_deferred()


## Personnage suivant / précédent sans quitter l'onglet (comme les pages de résumé).
func _personnage_suivant(sens: int) -> void:
	if _ordre.is_empty():
		return
	var i := 0
	for k in _ordre.size():
		if _ordre[k].cle == _sel:
			i = k
	_aller_a(_ordre[posmod(i + sens, _ordre.size())].cle)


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

## Familles de stats (comme les fiches des grands RPG) : une couleur et une icône par stat.
const FAMILLES_STATS := [
	["VITALITÉ", "#f29a8f", ["pv_max"]],
	["ATTAQUE", "#e2b85a", ["attaque", "magie", "precision", "critique", "degats_crit"]],
	["DÉFENSE", "#9fe3e0", ["defense", "resistance", "esquive", "parade"]],
	["RYTHME ET ESPRIT", "#b89cf5", ["vitesse", "volonte"]],
]
## Largeur des colonnes chiffrées (stat, jauge, base, équip., bonus, total, amél.) : ratios d'étirement.
const COLONNES_STATS := [1.7, 1.5, 0.8, 0.8, 0.8, 1.0, 0.9]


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


func _txt(s: String, v: float, signe := false) -> String:
	var plate: bool = s in Combattant.STATS_PLATES
	var t := ("%+d" % int(round(v))) if signe else ("%d" % int(round(v)))
	return t + (" %" if plate else "")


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


## Première lettre en majuscule, le reste tel quel (capitalize() met une majuscule à chaque mot).
static func _maj1(t: String) -> String:
	return t.left(1).to_upper() + t.substr(1) if t != "" else t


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

## Recalcule la fiche d'un héros après un changement (Voie, passif, équipement).
func _recalculer(id: String) -> void:
	var d := Voies.fiche(id)
	_c[id] = {"c": Combattant.creer(d), "base": d, "modifs": Partie.modifs_combattants.get(id, {}), "origines": d._origines}
	_maj_portrait()


## Une ligne cliquable (style des lignes de stats) : texte à gauche, valeur à droite.
func _bouton_ligne(texte: String, droite: String, couleur: Color, action: Callable, survol: Callable, icone: Texture2D = null,
		texte_bb := "", filet := Color(0, 0, 0, 0)) -> Button:
	var bt := Button.new()
	Infobulle.sur_bouton(bt, texte_bb, filet)
	# Partout ailleurs, l'infobulle reprend le détail de la ligne (demande de jonathan du 02/12).
	if texte_bb == "":
		Infobulle.dynamique(bt, func(): return _detail.text)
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
	bt.focus_entered.connect(func(): Sons.jouer("ui_deplacer", 0.0))
	bt.mouse_entered.connect(func(): bt.grab_focus())
	bt.pressed.connect(func(): Sons.jouer("ui_valider", 0.0))
	bt.pressed.connect(action)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -8
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bt.add_child(h)
	if icone:
		var ic := TextureRect.new()
		ic.texture = icone
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		if icone.get_width() > 32:
			# Icône peinte (objet) : réduite à la hauteur de la ligne.
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = Vector2(28, 28)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(ic)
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

var _emplacement_choisi := ""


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


## La proposition d'auto-équiper en attente de validation (vide : pas d'aperçu).
var _auto_apercu := {}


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


## Catégories du sac (sous-onglets), comme les sacs des grands RPG.
const SOUS_SAC := ["Tout", "Combat", "Équipement", "Matériaux", "Quête"]
var _sac_sous := "Tout"
## L'objet sur lequel garder le curseur après une action.
var _sac_garder := ""
## Le menu d'actions ouvert (PopupMenu) et ses actions, dans l'ordre de ses lignes.
var _menu_sac: PopupMenu = null
var _actions_menu: Array = []


## Catégorie d'un objet : Combat (utilisable en combat), Équipement (pièce), Quête, ou Matériaux (le reste).
static func categorie_sac(id: String) -> String:
	var o := Donnees.entree("objets", "objets", id)
	if o.get("quete", false):
		return "Quête"
	if o.has("equipement"):
		return "Équipement"
	if o.get("combat", false):
		return "Combat"
	return "Matériaux"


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


func _sans_bb(t: String) -> String:
	var r := RegEx.new()
	r.compile("\\[[^\\]]*\\]")
	return r.sub(t, "", true)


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

## Sous-onglets du journal : chacun range une sorte de notes. Rien n'indique où aller :
## le journal garde ce que le héros a vu, entendu et accepté.
const SOUS_JOURNAL := ["Quêtes", "Chasses", "Empire", "Rumeurs", "Gravures", "Dialogues"]
var _journal_sous := "Quêtes"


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

const ROLES_CODEX := {"degats": "dégâts", "tank": "rempart", "soin": "soutien", "soutien": "soutien", "controle": "contrôle"}


## Codex : bestiaire façon Pokédex (grille, puis une fiche par animal), adversaires, éléments, règles.
## À la dure : un animal jamais vu reste « ??? » ; ses stats, compétences et éveils se lisent une fois apprivoisé.
var _codex_fiche := ""
var _codex_vue := "Résumé"
var _codex_filtre := "tous"
const VUES_CODEX := ["Résumé", "Stats", "Éveils", "Compétences"]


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


func _texte_long(t: String, taille := 14, couleur := Color.WHITE) -> void:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.add_theme_font_size_override("normal_font_size", taille)
	l.add_theme_color_override("default_color", couleur if couleur != Color.WHITE else Charte.couleur("ivoire"))
	l.text = t
	_contenu.add_child(l)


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


## Un multiplicateur d'élément lisible (SUIVI P-96) : « ×2 », « ×1,5 », « ×0,5 », ou « le soigne » quand le coup
## le soigne au lieu de le blesser (multiplicateur négatif). Virgule décimale, jamais « ×-1,0 ».
static func texte_mult(m: float) -> String:
	if m < 0.0:
		return "le soigne"
	var t := ("%.2f" % m).rstrip("0").rstrip(".")
	return "×" + t.replace(".", ",")


## Faiblesses et résistances en court, séparées : « Craint Feu ×2 · Résiste Eau ×0,5 · Flore le soigne ».
static func faiblesses_courtes(els: Array) -> String:
	var a := affinites(els)
	var t: PackedStringArray = []
	if not a.craint.is_empty():
		t.append("Craint " + ", ".join(a.craint))
	if not a.resiste.is_empty():
		t.append("Résiste " + ", ".join(a.resiste))
	return " · ".join(t)


## Ce qu'un adversaire craint (dégâts reçus × plus de 1) et ce à quoi il résiste (moins de 1, ou soigné).
static func affinites(els: Array) -> Dictionary:
	var craint: PackedStringArray = []
	var resiste: PackedStringArray = []
	for att in ["feu", "vent", "foudre", "eau", "flore", "terre", "faune"]:
		var m := Elements.multiplicateur(att, els)
		if m > 1.0:
			craint.append("%s %s" % [Elements.nom(att), texte_mult(m)])
		elif m < 1.0:
			resiste.append("%s %s" % [Elements.nom(att), texte_mult(m)])
	return {"craint": craint, "resiste": resiste}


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


const REGLES_CODEX := [
	["Toucher", "Chance de toucher = PRÉ de l'attaquant − ESQ de la cible (+ bonus de la compétence), entre 5 % et 100 %. Le pourcentage affiché est le vrai : aucun dé caché."],
	["Dégâts", "Puissance × ATQ (ou MAG) × 2 × 30 / (30 + DÉF (ou RÉS)) × élément, puis ±5 % de hasard. Plus la défense monte, moins chaque point compte."],
	["Critique", "Chance = CRIT de l'attaquant. Un critique multiplie les dégâts par 1 + DÉG. CRIT / 100 et fait perdre 5 de moral à la cible."],
	["Garde", "Contre tout coup qui touche : chance = GARDE de la cible (40 % au plus) de diviser les dégâts par deux."],
	["Réactions", "Un coup d'élément laisse sa trace 2 tours (icône à la couleur de l'élément : Mouillé pour l'Eau, Imprégné sinon). Le second élément d'une paire déclenche la réaction et efface la trace. Vent + Feu, Brasier : 50 % des dégâts du coup à chaque autre ennemi de la rangée. Vent + Eau, Orage : un éclair de Foudre (puissance 0,9). Eau + Feu, Vapeur : Précision −15 pour tous, 2 tours. Eau + Flore, Floraison : l'ennemi perd son prochain tour ; sur un allié soigné, +6 % des PV par tour pendant 3 tours. Foudre + Eau, Électrocution : Foudre (puissance 0,7) sur tous les mouillés, alliés compris. Feu + Flore, Incendie : brûlure de 3 % des PV, +2 % à chaque tour, 4 tours. Une créature de forme Alliée déclenche seule la réaction de ses deux éléments, une fois tous les 3 de ses tours."],
	["Statuts", "Sommeil : ne joue pas, un coup le réveille. Paralysie : 50 % de chances de perdre chaque tour. Confusion : 40 % de chances qu'une attaque frappe n'importe qui, alliés compris. Silence : ni sort (magique), ni soin, ni chant ou effet ; restent les coups physiques et les actions de base. Aveuglé : Précision −30 %. Le Remède retire tous les statuts."],
	["Alignement", "Jauge de −100 (Chaos) à +100 (Bon), Neutre entre −39 et +39. Chaos : chaque compétence de face Chaos donne de l'Emprise (1 × 100 / (100 + VOL)) ; à 25, 50 et 75, une Marque au choix parmi deux (bonus fort et défaut) ; à 100, Possédé (ATQ et MAG +20 %, 10 % de chances par tour d'agir seul). Un Rite de purification (un caché par étage) retire 25 d'Emprise. Bon : un Serment à +40, +70 et +100, bonus tant que sa règle est tenue, perdu 3 combats s'il est rompu. Neutre : pertes de Moral −10 %, une face Bon ou Chaos par combat, toutes les stats +5 % entre −20 et +20. Marchands : Bon −10 % et Offrandes, Neutre revente 40 %, Chaos Marché noir au poste de l'Empire."],
	["Butin", "Après une victoire, chaque ennemi a une vraie chance de laisser une pièce d'équipement : 12 % pour un ennemi normal (Commune 70 %, Soignée 25 %, Rare 5 %), 100 % pour l'élite d'un groupe sévère (Soignée 55 %, Rare 35 %, Épique 10 %), une Épique garantie pour un gardien. Persévérance : chaque combat sans pièce ajoute +2 points à la chance d'un ennemi normal, jusqu'à ce qu'une pièce tombe. Le niveau des pièces suit l'étage. Soignée : stats ×1,1 et 1 affixe ; Rare : ×1,2 et 2 affixes ; Épique : ×1,3 et 3 affixes, tirés entre 50 et 100 % du plafond."],
	["Familles d'armes", "Épée : PRÉ +5. Hache (2 mains) : Perforation 15 %, PRÉ −5. Masse : Garde de la cible −30 % contre ses coups. Lance (2 mains) : ses coups au corps à corps atteignent la rangée arrière, à ×0,75. Dague : CRIT +8. Arc (2 mains) : atteint la rangée arrière sans malus. Bâton (2 mains) : soins +10 %. Focus (main gauche) : dégâts de son élément +10 %. Instrument : bonus lancés +1 tour. Armures : Légère DÉF ×0,7, RÉS ×1,1, ESQ +2 ; Lourde DÉF ×1,4, RÉS ×0,8, VIT −5 % par pièce. Hors de sa Voie, une pièce perd 15 % de ses stats ; le passif Maniement l'annule."],
	["Objets et recettes", "Utiliser un objet en combat prend le tour. Baume 30 % des PV, Grand baume 50 %, Élixir 100 % et Moral +20, Remède retire les effets négatifs, Bandage panse une Blessure grave, Sel de courage Moral +30 et sort de la Panique, Tonique une stat +20 % pendant 3 tours, Phénix de cendre ranime à 25 % des PV, Bombe d'élément : 12 × niveau d'objet de dégâts fixes sur une rangée, sans DÉF ni RÉS, avec la Boussole. Essence d'élément (butin : 2 % par ennemi, 15 % pour l'élite, sûre sur un gardien) : +5 points d'évolution à une créature. Recettes à la forge : Baume et Sceau simple pour tous, les autres par parchemin ; un Alchimiste double le résultat."],
	["Repousse", "Une créature ou un ennemi Flore regagne 5 % de ses PV max au début de chacun de ses tours. Les gardiens ont leur propre repousse, affichée à chaque tour."],
	["Jauge de tour", "Chaque instant, la jauge de chacun monte de sa VIT ; à 1000, il joue. Au départ, la jauge vaut VIT × 10. Passer garde la moitié de la jauge."],
	["Moral", "Il baisse quand un allié tombe (−15, −30 de plus pour la créature de son héros), sur un critique, et si son camp est moins nombreux. Sous 50 : ébranlé (−10 % aux stats). Sous 25 : panique, 30 % de chance de perdre son tour ; une bête sauvage tente de fuir."],
	["Fortune", "Chaque héros a 1 point de Fortune par combat, partagé avec sa créature. Il relance un jet raté, un critique subi, un apprivoisement manqué ou une panique. Le nouveau jet compte, même s'il est pire. Refuser garde le point."],
	["Apprivoiser", "Chance = 10 % + 50 % × la part de PV perdus, +10 % si la bête est ébranlée, +30 % si elle panique, + le sceau, entre 5 % et 95 %. Sceaux de Pacte : à mains nues −10, Sceau simple +0, Sceau tressé +15, Sceau royal +30, Sceau d'élément +25 sur une créature de cet élément. Le sceau est consommé, réussite ou non."],
	["Améliorations", "Chaque niveau gagné donne 3 points d'amélioration à dépenser dans l'onglet Statistiques. La n-ième amélioration d'une même stat coûte n points, moitié prix (arrondi au-dessus) si une de vos Voies au rang Initié ou plus compte cette stat. On peut tout rendre hors combat."],
	["Repos", "Les PV perdus restent d'un combat à l'autre. Un feu de camp, le sanctuaire ou un remède les rend. Après une défaite, tout le groupe se relève reposé."],
]


func _espace_l(l: int) -> Control:
	var e := Control.new()
	e.custom_minimum_size = Vector2(l, 0)
	return e


func _espace(h: int) -> Control:
	var e := Control.new()
	e.custom_minimum_size = Vector2(0, h)
	return e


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
