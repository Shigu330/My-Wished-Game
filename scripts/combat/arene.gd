extends Node3D
## Arène de combat au tour par tour (prototype de l'étape 3).
## 4 héros contre un groupe d'ennemis. Ordre des tours selon la vitesse, formation
## avant / arrière, éléments d'après la « Boussole des éléments ».
## Toutes les stats, les effets et les prévisions de dégâts sont affichés.

const Elements := preload("res://scripts/combat/elements.gd")
const Combattant := preload("res://scripts/combat/combattant.gd")
const Regles := preload("res://scripts/combat/regles.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const SHADER_TOON := preload("res://shaders/toon.gdshader")
const SHADER_CONTOUR := preload("res://shaders/contour.gdshader")

## Compétences.
## type : degats, soin, effet. nature : physique (ATQ contre DÉF) ou magique (MAG contre RÉS).
## portee « melee » : ne touche que la rangée avant tant qu'elle tient debout.
const COMPETENCES := {
	"attaque": {"nom": "Attaque", "type": "degats", "nature": "physique", "element": "neutre", "puissance": 1.0,
		"cible": "ennemi", "portee": "melee", "desc": "Coup simple au corps à corps."},
	"taille_ardente": {"nom": "Taille ardente", "type": "degats", "nature": "physique", "element": "feu", "puissance": 1.4,
		"cible": "ennemi", "portee": "melee", "desc": "Lame enflammée, puissante au contact."},
	"morsure": {"nom": "Morsure", "type": "degats", "nature": "physique", "element": "faune", "puissance": 1.1,
		"cible": "ennemi", "portee": "melee", "desc": "Crocs de la bête."},
	"carreau": {"nom": "Carreau", "type": "degats", "nature": "physique", "element": "neutre", "puissance": 1.1,
		"cible": "ennemi", "portee": "distance", "desc": "Tir d'arbalète, atteint la rangée arrière."},
	"fleche": {"nom": "Fléchette", "type": "degats", "nature": "physique", "element": "neutre", "puissance": 0.9,
		"cible": "ennemi", "portee": "distance", "desc": "Lancer précis, sans élément : utile quand le Vent nourrit l'ennemi."},
	"rafale": {"nom": "Rafale", "type": "degats", "nature": "magique", "element": "vent", "puissance": 1.0,
		"cible": "ennemi", "portee": "distance", "desc": "Lames d'air à distance."},
	"onde": {"nom": "Onde", "type": "degats", "nature": "magique", "element": "eau", "puissance": 1.0,
		"cible": "ennemi", "portee": "distance", "desc": "Vague d'eau à distance."},
	"eclair": {"nom": "Éclair", "type": "degats", "nature": "magique", "element": "foudre", "puissance": 1.2,
		"cible": "ennemi", "portee": "distance", "desc": "Foudre tombée du ciel."},
	"soin": {"nom": "Soin", "type": "soin", "element": "eau", "puissance": 1.2, "cible": "allie",
		"desc": "Rend des PV à un allié. Dépend de la MAG."},
	"chant": {"nom": "Chant de bravoure", "type": "effet", "element": "vent", "cible": "allie",
		"effets": [{"id": "chant", "stat": "attaque", "valeur": 0.30, "tours": 3},
			{"id": "chant_crit", "stat": "critique", "valeur": 10.0, "tours": 3}],
		"desc": "Galvanise un allié."},
	"affaiblir": {"nom": "Affaiblir", "type": "effet", "element": "vent", "cible": "ennemi", "portee": "distance",
		"effets": [{"id": "affaiblir_atq", "stat": "attaque", "valeur": -0.25, "tours": 3},
			{"id": "affaiblir_def", "stat": "defense", "valeur": -0.20, "tours": 3}],
		"desc": "Ronge la force et l'armure d'un ennemi. Ne rate jamais."},
	"provocation": {"nom": "Provocation", "type": "effet", "element": "terre", "cible": "soi",
		"effets": [{"id": "provoque", "stat": "provoque", "valeur": 1.0, "tours": 2},
			{"id": "provoque_def", "stat": "defense", "valeur": 0.30, "tours": 2}],
		"desc": "Force les ennemis à le viser."},
	"defendre": {"nom": "Défendre", "type": "effet", "element": "neutre", "cible": "soi",
		"effets": [{"id": "defendre_def", "stat": "defense", "valeur": 1.0, "tours": 1, "jusqu_au_tour": true},
			{"id": "defendre_res", "stat": "resistance", "valeur": 1.0, "tours": 1, "jusqu_au_tour": true}],
		"desc": "Se protège jusqu'à son prochain tour."},
}

const HEROS := [
	{"nom": "Aren", "role": "tank", "elements": ["terre"], "rangee": "avant", "pv_max": 160, "attaque": 12, "defense": 14,
		"magie": 6, "resistance": 10, "vitesse": 8, "precision": 95.0, "esquive": 3.0, "critique": 5.0, "degats_crit": 50.0,
		"competences": ["attaque", "provocation", "defendre"]},
	{"nom": "Kael", "role": "dégâts", "elements": ["feu"], "rangee": "avant", "pv_max": 120, "attaque": 18, "defense": 7,
		"magie": 8, "resistance": 6, "vitesse": 12, "precision": 95.0, "esquive": 8.0, "critique": 15.0, "degats_crit": 60.0,
		"competences": ["attaque", "taille_ardente", "defendre"]},
	{"nom": "Lys", "role": "soin", "elements": ["eau"], "rangee": "arriere", "pv_max": 95, "attaque": 8, "defense": 6,
		"magie": 16, "resistance": 12, "vitesse": 10, "precision": 95.0, "esquive": 6.0, "critique": 5.0, "degats_crit": 50.0,
		"competences": ["onde", "soin", "defendre"]},
	{"nom": "Sena", "role": "soutien", "elements": ["vent"], "rangee": "arriere", "pv_max": 90, "attaque": 10, "defense": 5,
		"magie": 13, "resistance": 9, "vitesse": 14, "precision": 95.0, "esquive": 12.0, "critique": 8.0, "degats_crit": 50.0,
		"competences": ["fleche", "rafale", "chant", "affaiblir", "defendre"]},
]

const ENNEMIS := [
	{"nom": "Loup de cendre", "role": "bête", "elements": ["faune"], "rangee": "avant", "pv_max": 110, "attaque": 14, "defense": 6,
		"magie": 4, "resistance": 5, "vitesse": 13, "precision": 92.0, "esquive": 10.0, "critique": 10.0, "degats_crit": 50.0,
		"competences": ["morsure"]},
	{"nom": "Éclaireur impérial", "role": "soldat", "elements": ["foudre"], "rangee": "avant", "pv_max": 90, "attaque": 13, "defense": 9,
		"magie": 10, "resistance": 7, "vitesse": 11, "precision": 92.0, "esquive": 5.0, "critique": 5.0, "degats_crit": 50.0,
		"competences": ["attaque", "eclair"]},
	{"nom": "Arbalétrier impérial", "role": "tireur", "elements": ["foudre"], "rangee": "arriere", "pv_max": 70, "attaque": 15, "defense": 4,
		"magie": 12, "resistance": 6, "vitesse": 9, "precision": 95.0, "esquive": 5.0, "critique": 12.0, "degats_crit": 50.0,
		"competences": ["carreau", "eclair"]},
]

# Palette de l'interface.
const C_FOND := Color(0.075, 0.065, 0.09, 0.90)
const C_FOND_CLAIR := Color(0.14, 0.12, 0.16, 0.95)
const C_BRONZE := Color(0.56, 0.43, 0.25)
const C_OR := Color(0.93, 0.76, 0.42)
const C_TEXTE := Color(0.93, 0.90, 0.84)
const C_GRIS := Color(0.62, 0.59, 0.66)
const C_ALLIE := Color(0.45, 0.68, 0.95)
const C_ENNEMI := Color(0.92, 0.38, 0.33)
const C_BUFF := Color(0.50, 0.90, 0.55)
const C_DEBUFF := Color(1.0, 0.50, 0.45)

signal _choix_fait(competence: String, cible)

var combattants: Array = []
var _fini := false
var _actif = null
var _ordre_box: HBoxContainer
var _menu: VBoxContainer
var _titre_menu: Label
var _journal: RichTextLabel
var _fiche: RichTextLabel
var _fiche_panneau: PanelContainer
var _banniere: Label
var _lignes_journal: PackedStringArray = []
var _cartes := {}  # combattant -> {panneau, barre, pv, effets}
var _anneau_actif: MeshInstance3D
var _anneau_cible: MeshInstance3D


func _ready() -> void:
	# L'interface est dessinée pour 1280×720 et s'agrandit avec la fenêtre.
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	get_tree().root.content_scale_size = Vector2i(1280, 720)
	_creer_decor()
	_creer_equipes()
	_creer_interface()
	_maj_interface()
	_boucle_combat()


# --- Déroulement ---

func _boucle_combat() -> void:
	_ecrire("[color=#%s]Des ennemis surgissent ![/color]" % C_ENNEMI.to_html(false))
	await get_tree().create_timer(0.8).timeout
	while not _fini:
		var ordre := _ordre_du_tour()
		for c in ordre:
			if _fini:
				break
			if not c.vivant():
				continue
			c.debut_tour()
			_actif = c
			_maj_ordre(ordre, c)
			_maj_interface()
			_placer_anneau(_anneau_actif, c)
			if c.camp == "heros":
				await _tour_joueur(c)
			else:
				await _tour_ennemi(c)
			c.fin_tour()
			_maj_interface()
			_verifier_fin()
			await get_tree().create_timer(0.35).timeout


func _ordre_du_tour() -> Array:
	var vivants := combattants.filter(func(c): return c.vivant())
	vivants.sort_custom(func(a, b): return a.stat("vitesse") > b.stat("vitesse"))
	return vivants


func _tour_joueur(c) -> void:
	_menu_competences(c)
	var choix: Array = await _choix_fait
	_vider_menu()
	_fiche_panneau.visible = false
	_anneau_cible.visible = false
	await _executer(c, choix[0], choix[1])


func _tour_ennemi(c) -> void:
	await get_tree().create_timer(0.5).timeout
	var id: String = c.competences.pick_random()
	var comp: Dictionary = COMPETENCES[id]
	var camp := "ennemis" if comp.cible == "allie" else "heros"
	var cibles := _cibles_valides(c, comp, camp)
	if comp.cible == "soi":
		cibles = [c]
	if cibles.is_empty():
		return
	# Évite de nourrir une cible si une autre est possible.
	if comp.type == "degats":
		var utiles := cibles.filter(func(x): return not Regles.prevoir(c, x, comp).nourrit)
		if not utiles.is_empty():
			cibles = utiles
	await _executer(c, id, cibles.pick_random())


func _verifier_fin() -> void:
	if _fini:
		return
	var heros_debout := combattants.any(func(c): return c.camp == "heros" and c.vivant())
	var ennemis_debout := combattants.any(func(c): return c.camp == "ennemis" and c.vivant())
	if not ennemis_debout:
		_fin_combat(true)
	elif not heros_debout:
		_fin_combat(false)


func _fin_combat(victoire: bool) -> void:
	_fini = true
	_vider_menu()
	_anneau_actif.visible = false
	_banniere.text = "Victoire" if victoire else "Défaite"
	_banniere.add_theme_color_override("font_color", C_OR if victoire else C_ENNEMI)
	_banniere.visible = true
	_banniere.modulate.a = 0.0
	create_tween().tween_property(_banniere, "modulate:a", 1.0, 0.4)
	_ecrire("Le groupe l'emporte." if victoire else "Le groupe se replie au dernier refuge.")
	await get_tree().create_timer(2.5).timeout
	Partie.terminer_combat(get_tree(), victoire)


# --- Règles ---

func _cibles_valides(acteur, comp: Dictionary, camp_cible: String) -> Array:
	var cibles := combattants.filter(func(c): return c.camp == camp_cible and c.vivant())
	if camp_cible != acteur.camp:
		var provocateurs := cibles.filter(func(c): return c.provoque())
		if not provocateurs.is_empty() and acteur.camp == "ennemis":
			return provocateurs
		if comp.get("portee", "") == "melee":
			var avant := cibles.filter(func(c): return c.rangee == "avant")
			if not avant.is_empty():
				return avant
	return cibles


func _executer(acteur, id: String, cible) -> void:
	var comp: Dictionary = COMPETENCES[id]
	var coul := _couleur_comp(comp).to_html(false)
	var r := Regles.prevoir(acteur, cible, comp)
	match comp.type:
		"degats":
			await _elan(acteur, cible)
			var res := Regles.resoudre(r)
			if not res.touche:
				_bulle(cible, "Raté", C_GRIS)
				_ecrire("%s · [color=#%s]%s[/color] → %s : raté." % [acteur.nom, coul, comp.nom, cible.nom])
			elif r.nourrit:
				cible.pv = mini(cible.pv_max, cible.pv + res.montant)
				_bulle(cible, "+%d" % res.montant, C_BUFF)
				_ecrire("%s · [color=#%s]%s[/color] → %s : [color=#%s]l'élément le nourrit, +%d PV[/color]." % [
					acteur.nom, coul, comp.nom, cible.nom, C_BUFF.to_html(false), res.montant])
			else:
				cible.pv = maxi(0, cible.pv - res.montant)
				var texte := str(res.montant)
				var col := C_TEXTE
				if r.mult > 1.0:
					col = Color(1.0, 0.62, 0.30)
				elif r.mult < 1.0:
					col = C_GRIS
				if res.critique:
					texte = "%d !" % res.montant
					col = C_OR
					_bulle(cible, "CRITIQUE", C_OR, 0.9)
				_bulle(cible, texte, col)
				_secouer(cible)
				var note := ""
				if r.mult > 1.0:
					note = " · efficace ×%.1f" % r.mult
				elif r.mult < 1.0:
					note = " · résisté ×%.1f" % r.mult
				if res.critique:
					note += " · critique"
				_ecrire("%s · [color=#%s]%s[/color] → %s : [b]%d[/b] dégâts%s." % [acteur.nom, coul, comp.nom, cible.nom, res.montant, note])
				if not cible.vivant():
					_ecrire("[color=#%s]%s est vaincu.[/color]" % [C_GRIS.to_html(false), cible.nom])
					var t := create_tween()
					t.tween_property(cible.noeud, "scale", Vector3(1.0, 0.05, 1.0), 0.3)
					t.tween_callback(func(): cible.noeud.visible = false)
		"soin":
			cible.pv = mini(cible.pv_max, cible.pv + r.min)
			_bulle(cible, "+%d" % r.min, C_BUFF)
			_ecrire("%s · [color=#%s]%s[/color] → %s : [color=#%s]+%d PV[/color]." % [
				acteur.nom, coul, comp.nom, cible.nom, C_BUFF.to_html(false), r.min])
		"effet":
			var textes: PackedStringArray = []
			for e in comp.effets:
				cible.ajouter_effet(e, cible == acteur)
				var positif: bool = e.valeur > 0.0
				textes.append(Combattant.texte_effet(e))
				_bulle(cible, _tag_effet(e), C_BUFF if positif else C_DEBUFF, 0.6 + textes.size() * 0.35)
			_ecrire("%s · [color=#%s]%s[/color] → %s : %s." % [acteur.nom, coul, comp.nom, cible.nom, ", ".join(textes)])
	_maj_interface()
	await get_tree().create_timer(0.45).timeout


# --- Menus ---

func _menu_competences(c) -> void:
	_vider_menu()
	_titre_menu.text = "%s — que faire ?" % c.nom
	for id in c.competences:
		var comp: Dictionary = COMPETENCES[id]
		var b := _bouton_competence(comp, func(): _menu_cibles(c, id))
		b.focus_entered.connect(func():
			_anneau_cible.visible = false
			_montrer_fiche(_fiche_competence(c, comp) + "\n\n" + _fiche_combattant(c)))
	var ins := _bouton("Inspecter les combattants", C_GRIS, func(): _menu_inspecter(c))
	ins.focus_entered.connect(func():
		_anneau_cible.visible = false
		_montrer_fiche("[b]Inspecter[/b]\nVoir toutes les stats de chaque combattant, effets compris."))
	_focus_premier()


func _menu_cibles(c, id: String) -> void:
	var comp: Dictionary = COMPETENCES[id]
	if comp.cible == "soi":
		_choix_fait.emit(id, c)
		return
	_vider_menu()
	_titre_menu.text = "%s — sur qui ?" % comp.nom
	var camp := "heros" if comp.cible == "allie" else "ennemis"
	for cible in _cibles_valides(c, comp, camp):
		var r := Regles.prevoir(c, cible, comp)
		var texte: String = cible.nom
		var col := C_TEXTE
		match comp.type:
			"degats":
				if r.nourrit:
					texte += "   le soigne +%d" % r.min
					col = C_BUFF
				else:
					texte += "   %d–%d · %d %%" % [r.min, r.max, int(r.touche)]
					if r.mult > 1.0:
						col = Color(1.0, 0.70, 0.40)
					elif r.mult < 1.0:
						col = C_GRIS
			"soin":
				texte += "   +%d  (%d/%d)" % [r.min, cible.pv, cible.pv_max]
		var b := _bouton(texte, col, func(): _choix_fait.emit(id, cible))
		b.focus_entered.connect(func():
			_placer_anneau(_anneau_cible, cible)
			_montrer_fiche(Regles.detail(c, cible, comp, r) + "\n\n" + _fiche_combattant(cible)))
	var retour := _bouton("← Retour", C_GRIS, func(): _menu_competences(c))
	retour.focus_entered.connect(func(): _anneau_cible.visible = false)
	_focus_premier()


func _menu_inspecter(c) -> void:
	_vider_menu()
	_titre_menu.text = "Inspecter"
	for x in combattants:
		if not x.vivant():
			continue
		var b := _bouton(x.nom, C_ALLIE if x.camp == "heros" else C_ENNEMI, func(): pass)
		b.focus_entered.connect(func():
			_placer_anneau(_anneau_cible, x)
			_montrer_fiche(_fiche_combattant(x)))
	var retour := _bouton("← Retour", C_GRIS, func(): _menu_competences(c))
	retour.focus_entered.connect(func(): _anneau_cible.visible = false)
	_focus_premier()


func _bouton(texte: String, couleur: Color, action: Callable) -> Button:
	var b := Button.new()
	b.text = texte
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_color_override("font_color", couleur)
	b.add_theme_color_override("font_focus_color", couleur.lightened(0.25))
	b.add_theme_color_override("font_hover_color", couleur.lightened(0.25))
	b.pressed.connect(action)
	_menu.add_child(b)
	return b


## Bouton de compétence : pastille et liseré à la couleur de son élément.
func _bouton_competence(comp: Dictionary, action: Callable) -> Button:
	var coul := _couleur_comp(comp)
	var texte: String = comp.nom
	if comp.get("element", "neutre") != "neutre":
		texte = "%s   ·  %s" % [comp.nom, Elements.NOMS[comp.element]]
	var b := _bouton("●  " + texte, coul.lightened(0.35), action)
	for etat in ["normal", "hover", "focus", "pressed"]:
		var s := (b.get_theme_stylebox(etat) as StyleBoxFlat).duplicate() as StyleBoxFlat
		s.border_width_left = 5
		s.border_color = coul if etat != "normal" else coul.darkened(0.25)
		if etat == "focus" or etat == "hover":
			s.bg_color = coul.darkened(0.55)
			s.bg_color.a = 0.95
		else:
			s.bg_color = coul.darkened(0.78)
			s.bg_color.a = 0.95
		b.add_theme_stylebox_override(etat, s)
	return b


func _couleur_comp(comp: Dictionary) -> Color:
	var e: String = comp.get("element", "neutre")
	return Elements.COULEURS[e] if e != "neutre" else Color(0.78, 0.76, 0.72)


func _focus_premier() -> void:
	if _menu.get_child_count() > 0:
		(_menu.get_child(0) as Button).grab_focus.call_deferred()


func _vider_menu() -> void:
	_titre_menu.text = ""
	for enfant in _menu.get_children():
		_menu.remove_child(enfant)
		enfant.queue_free()


# --- Fiches (stats complètes) ---

func _montrer_fiche(texte: String) -> void:
	_fiche_panneau.visible = true
	_fiche.text = texte


func _fiche_competence(c, comp: Dictionary) -> String:
	var coul := _couleur_comp(comp).to_html(false)
	var t := "[color=#%s][b]● %s[/b][/color]   " % [coul, comp.nom]
	var morceaux: PackedStringArray = []
	match comp.type:
		"degats":
			morceaux.append("Dégâts %s" % ("magiques (MAG / RÉS)" if comp.nature == "magique" else "physiques (ATQ / DÉF)"))
			morceaux.append("Puissance %.1f" % comp.puissance)
		"soin":
			morceaux.append("Soin, puissance %.1f" % comp.puissance)
		"effet":
			morceaux.append("Effet")
	if comp.get("element", "neutre") != "neutre":
		morceaux.append("Élément %s" % Elements.NOMS[comp.element])
	if comp.has("portee"):
		morceaux.append("Corps à corps (rangée avant)" if comp.portee == "melee" else "Distance (toute rangée)")
	t += "\n" + " · ".join(morceaux)
	t += "\n[color=#%s]%s[/color]" % [C_GRIS.to_html(false), comp.desc]
	if comp.type == "effet":
		for e in comp.effets:
			t += "\n• " + Combattant.texte_effet(e)
	return t


func _fiche_combattant(c) -> String:
	var titre_col := (C_ALLIE if c.camp == "heros" else C_ENNEMI).to_html(false)
	var elems := ", ".join(c.elements.map(func(e): return "[color=#%s]%s[/color]" % [Elements.COULEURS[e].to_html(false), Elements.NOMS[e]]))
	var t := "[color=#%s][b]%s[/b][/color]  %s · %s · rangée %s\n" % [
		titre_col, c.nom, c.role.capitalize(), elems, "avant" if c.rangee == "avant" else "arrière"]
	t += "[table=4]"
	t += "[cell][color=#%s]Stat   [/color][/cell][cell][color=#%s]Base   [/color][/cell][cell][color=#%s]Effets   [/color][/cell][cell][color=#%s]Final[/color][/cell]" % [
		C_GRIS.to_html(false), C_GRIS.to_html(false), C_GRIS.to_html(false), C_GRIS.to_html(false)]
	for s in Combattant.ORDRE_STATS:
		var nom: String = Combattant.NOMS_STATS[s]
		var b: float = c.base(s)
		var m: float = c.modificateur(s)
		var f: float = c.stat(s)
		var plate: bool = s in Combattant.STATS_PLATES
		var suffixe := " %" if plate else ""
		var mod_txt := "—"
		var col := C_TEXTE.to_html(false)
		if m != 0.0:
			mod_txt = ("%+d pts" % int(m)) if plate else ("%+d %%" % int(round(m * 100.0)))
			col = (C_BUFF if m > 0.0 else C_DEBUFF).to_html(false)
		var base_txt := "%d/%d" % [c.pv, c.pv_max] if s == "pv_max" else "%d%s" % [int(b), suffixe]
		var fin_txt := "%d/%d" % [c.pv, c.pv_max] if s == "pv_max" else "%d%s" % [int(round(f)), suffixe]
		t += "[cell]%s[/cell][cell]%s[/cell][cell][color=#%s]%s[/color][/cell][cell][color=#%s][b]%s[/b][/color][/cell]" % [
			nom, base_txt, col, mod_txt, col, fin_txt]
	t += "[/table]"
	if c.effets.is_empty():
		t += "\n[color=#%s]Aucun effet actif.[/color]" % C_GRIS.to_html(false)
	else:
		for e in c.effets:
			var col := (C_BUFF if e.valeur > 0.0 else C_DEBUFF).to_html(false)
			t += "\n[color=#%s]• %s[/color]" % [col, Combattant.texte_effet(e)]
	return t


# --- Visuels 3D ---

func _materiau(couleur: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_TOON
	mat.set_shader_parameter("couleur", couleur)
	var contour := ShaderMaterial.new()
	contour.shader = SHADER_CONTOUR
	mat.next_pass = contour
	return mat


func _creer_decor() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.14, 0.19)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.48, 0.58)
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_light_color = Color(0.22, 0.19, 0.25)
	env.fog_density = 0.02
	var monde := WorldEnvironment.new()
	monde.environment = env
	add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-55.0, 25.0, 0.0)
	soleil.light_color = Color(1.0, 0.93, 0.82)
	soleil.shadow_enabled = true
	add_child(soleil)
	var sol := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = 9.0
	disque.bottom_radius = 9.0
	disque.height = 0.2
	disque.material = _materiau(Color(0.40, 0.37, 0.31))
	sol.mesh = disque
	sol.position.y = -0.1
	add_child(sol)
	var cam := Camera3D.new()
	cam.position = Vector3(1.0, 9.0, 15.0)
	cam.fov = 42.0
	add_child(cam)
	cam.look_at(Vector3(1.0, 0.3, 0.0))
	cam.make_current()
	_anneau_actif = _creer_anneau(C_OR)
	_anneau_cible = _creer_anneau(C_ENNEMI)


func _creer_anneau(couleur: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var tore := TorusMesh.new()
	tore.inner_radius = 0.55
	tore.outer_radius = 0.72
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = couleur
	tore.material = mat
	m.mesh = tore
	m.visible = false
	add_child(m)
	var t := create_tween().set_loops()
	t.tween_property(m, "scale", Vector3(1.1, 1.0, 1.1), 0.5)
	t.tween_property(m, "scale", Vector3.ONE, 0.5)
	return m


func _placer_anneau(anneau: MeshInstance3D, c) -> void:
	if c == null or c.noeud == null:
		anneau.visible = false
		return
	anneau.visible = true
	anneau.position = c.noeud.position + Vector3(0.0, 0.04, 0.0)
	(anneau.mesh.material as StandardMaterial3D).albedo_color = C_OR if anneau == _anneau_actif else (
		C_ALLIE if c.camp == "heros" else C_ENNEMI)


func _creer_equipes() -> void:
	_placer_camp(HEROS, "heros", 1.0)
	_placer_camp(ENNEMIS, "ennemis", -1.0)


func _placer_camp(liste: Array, camp: String, cote: float) -> void:
	var par_rangee := {"avant": [], "arriere": []}
	for d in liste:
		var c = Combattant.creer(d)
		c.camp = camp
		c.couleur = Elements.COULEURS[c.element_principal()]
		par_rangee[c.rangee].append(c)
		combattants.append(c)
	for rangee in par_rangee:
		var groupe: Array = par_rangee[rangee]
		var x := cote * (2.0 if rangee == "avant" else 4.0)
		for i in groupe.size():
			var z := (i - (groupe.size() - 1) / 2.0) * 2.4
			_creer_visuel(groupe[i], Vector3(x, 0.0, z))


func _creer_visuel(c, pos: Vector3) -> void:
	var n := Node3D.new()
	n.position = pos
	var corps := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.35
	capsule.height = 1.6 if c.camp == "heros" else 1.4
	capsule.material = _materiau(c.couleur)
	corps.mesh = capsule
	corps.position.y = capsule.height / 2.0
	n.add_child(corps)
	var e := Label3D.new()
	e.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	e.position.y = 2.15
	e.font_size = 36
	e.outline_size = 12
	e.pixel_size = 0.006
	e.modulate = C_TEXTE
	n.add_child(e)
	add_child(n)
	c.noeud = n
	c.etiquette = e


func _elan(acteur, cible) -> void:
	if acteur.noeud == null or cible.noeud == null:
		return
	var depart: Vector3 = acteur.noeud.position
	var vers: Vector3 = depart.lerp(cible.noeud.position, 0.3)
	var t := create_tween()
	t.tween_property(acteur.noeud, "position", vers, 0.15)
	t.tween_property(acteur.noeud, "position", depart, 0.15)
	await t.finished


func _secouer(c) -> void:
	if c.noeud == null:
		return
	var p: Vector3 = c.noeud.position
	var t := create_tween()
	for i in 3:
		t.tween_property(c.noeud, "position", p + Vector3(0.0, 0.0, 0.12 * (1 if i % 2 == 0 else -1)), 0.04)
	t.tween_property(c.noeud, "position", p, 0.04)


func _bulle(c, texte: String, couleur: Color, hauteur := 0.0) -> void:
	if c.noeud == null:
		return
	var b := Label3D.new()
	b.text = texte
	b.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	b.font_size = 64
	b.outline_size = 18
	b.pixel_size = 0.007
	b.modulate = couleur
	b.no_depth_test = true
	b.position = c.noeud.position + Vector3(0.0, 2.6 + hauteur, 0.0)
	add_child(b)
	var t := create_tween()
	t.set_parallel()
	t.tween_property(b, "position:y", b.position.y + 0.8, 0.9)
	t.tween_property(b, "modulate:a", 0.0, 0.5).set_delay(0.5)
	t.chain().tween_callback(b.queue_free)


## Étiquette courte d'un effet pour le dessus de la tête : « ▲ATQ 3 ».
func _tag_effet(e: Dictionary) -> String:
	var fleche := "▲" if e.valeur > 0.0 else "▼"
	var nom: String = Combattant.NOMS_STATS.get(e.stat, e.stat)
	if e.stat == "provoque":
		return "◆Provoc %d" % e.tours
	if e.get("jusqu_au_tour", false):
		return "%s%s" % [fleche, nom]
	return "%s%s %d" % [fleche, nom, e.tours]


# --- Interface ---

func _theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 16
	var panneau := StyleBoxFlat.new()
	panneau.bg_color = C_FOND
	panneau.border_color = C_BRONZE
	panneau.set_border_width_all(2)
	panneau.set_corner_radius_all(6)
	panneau.set_content_margin_all(10)
	panneau.shadow_color = Color(0, 0, 0, 0.45)
	panneau.shadow_size = 6
	th.set_stylebox("panel", "PanelContainer", panneau)
	var bouton := StyleBoxFlat.new()
	bouton.bg_color = C_FOND_CLAIR
	bouton.border_color = Color(0.30, 0.25, 0.20)
	bouton.set_border_width_all(1)
	bouton.set_corner_radius_all(4)
	bouton.content_margin_left = 12
	bouton.content_margin_right = 12
	bouton.content_margin_top = 6
	bouton.content_margin_bottom = 6
	th.set_stylebox("normal", "Button", bouton)
	var actif := bouton.duplicate() as StyleBoxFlat
	actif.bg_color = Color(0.30, 0.22, 0.13, 0.95)
	actif.border_color = C_OR
	actif.set_border_width_all(2)
	th.set_stylebox("focus", "Button", actif)
	th.set_stylebox("hover", "Button", actif)
	th.set_stylebox("pressed", "Button", actif)
	th.set_color("font_color", "Button", C_TEXTE)
	th.set_color("font_color", "Label", C_TEXTE)
	th.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.8))
	th.set_constant("outline_size", "Label", 4)
	th.set_color("default_color", "RichTextLabel", C_TEXTE)
	th.set_font_size("normal_font_size", "RichTextLabel", 15)
	th.set_font_size("bold_font_size", "RichTextLabel", 15)
	var fond_barre := StyleBoxFlat.new()
	fond_barre.bg_color = Color(0.05, 0.04, 0.06)
	fond_barre.set_corner_radius_all(3)
	th.set_stylebox("background", "ProgressBar", fond_barre)
	return th


func _creer_interface() -> void:
	var calque := CanvasLayer.new()
	add_child(calque)
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.theme = _theme()
	calque.add_child(racine)

	# Ordre des tours, en haut.
	var haut := PanelContainer.new()
	haut.anchor_right = 1.0
	haut.offset_left = 16.0
	haut.offset_right = -16.0
	haut.offset_top = 10.0
	haut.offset_bottom = 54.0
	haut.clip_contents = true
	racine.add_child(haut)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 8)
	haut.add_child(ligne)
	var titre := Label.new()
	titre.text = "TOUR"
	titre.add_theme_color_override("font_color", C_OR)
	ligne.add_child(titre)
	_ordre_box = HBoxContainer.new()
	_ordre_box.add_theme_constant_override("separation", 6)
	ligne.add_child(_ordre_box)

	# Journal, sous l'ordre.
	_journal = RichTextLabel.new()
	_journal.bbcode_enabled = true
	_journal.fit_content = true
	_journal.scroll_active = false
	_journal.anchor_left = 0.27
	_journal.anchor_right = 0.73
	_journal.offset_top = 62.0
	_journal.offset_bottom = 150.0
	_journal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_journal.add_theme_constant_override("outline_size", 5)
	_journal.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	racine.add_child(_journal)

	# Ennemis, en haut à gauche.
	var colonne_ennemis := VBoxContainer.new()
	colonne_ennemis.offset_left = 16.0
	colonne_ennemis.offset_top = 64.0
	colonne_ennemis.offset_right = 266.0
	colonne_ennemis.add_theme_constant_override("separation", 6)
	racine.add_child(colonne_ennemis)

	# Héros, en bas à gauche.
	var rangee_heros := HBoxContainer.new()
	rangee_heros.anchor_top = 1.0
	rangee_heros.anchor_bottom = 1.0
	rangee_heros.offset_left = 16.0
	rangee_heros.offset_top = -132.0
	rangee_heros.offset_bottom = -16.0
	rangee_heros.offset_right = 916.0
	rangee_heros.add_theme_constant_override("separation", 8)
	racine.add_child(rangee_heros)

	for c in combattants:
		if c.camp == "heros":
			rangee_heros.add_child(_creer_carte(c, 216.0))
		else:
			colonne_ennemis.add_child(_creer_carte(c, 250.0))

	# Fiche détaillée, à droite.
	_fiche_panneau = PanelContainer.new()
	_fiche_panneau.anchor_left = 1.0
	_fiche_panneau.anchor_right = 1.0
	_fiche_panneau.offset_left = -384.0
	_fiche_panneau.offset_right = -16.0
	_fiche_panneau.offset_top = 64.0
	_fiche_panneau.offset_bottom = 424.0
	_fiche_panneau.visible = false
	racine.add_child(_fiche_panneau)
	_fiche = RichTextLabel.new()
	_fiche.bbcode_enabled = true
	_fiche.scroll_active = true
	_fiche.mouse_filter = Control.MOUSE_FILTER_PASS
	_fiche_panneau.add_child(_fiche)

	# Menu de commandes, en bas à droite.
	var menu := PanelContainer.new()
	menu.anchor_left = 1.0
	menu.anchor_right = 1.0
	menu.anchor_top = 1.0
	menu.anchor_bottom = 1.0
	menu.offset_left = -344.0
	menu.offset_right = -16.0
	menu.offset_top = -284.0
	menu.offset_bottom = -16.0
	racine.add_child(menu)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 6)
	menu.add_child(colonne)
	_titre_menu = Label.new()
	_titre_menu.add_theme_color_override("font_color", C_OR)
	_titre_menu.add_theme_font_size_override("font_size", 18)
	colonne.add_child(_titre_menu)
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 4)
	colonne.add_child(_menu)

	_banniere = Label.new()
	_banniere.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banniere.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banniere.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banniere.add_theme_font_size_override("font_size", 84)
	_banniere.add_theme_constant_override("outline_size", 16)
	_banniere.visible = false
	racine.add_child(_banniere)


## Carte d'un combattant : nom, élément, rangée, barre de PV, effets actifs.
func _creer_carte(c, largeur: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size.x = largeur
	var style := StyleBoxFlat.new()
	style.bg_color = C_FOND
	style.border_color = C_BRONZE
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	p.add_child(col)

	var entete := HBoxContainer.new()
	col.add_child(entete)
	var nom := Label.new()
	nom.text = c.nom
	nom.add_theme_font_size_override("font_size", 17)
	nom.add_theme_color_override("font_color", C_ALLIE.lightened(0.3) if c.camp == "heros" else C_ENNEMI.lightened(0.2))
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nom.clip_text = true
	entete.add_child(nom)
	var pastille := Label.new()
	pastille.text = "● %s" % Elements.NOMS[c.element_principal()]
	pastille.add_theme_font_size_override("font_size", 13)
	pastille.add_theme_color_override("font_color", c.couleur.lightened(0.25))
	entete.add_child(pastille)

	var info := Label.new()
	info.text = "%s · %s" % [c.role.capitalize(), "avant" if c.rangee == "avant" else "arrière"]
	info.add_theme_font_size_override("font_size", 12)
	info.add_theme_color_override("font_color", C_GRIS)
	col.add_child(info)

	var barre := ProgressBar.new()
	barre.show_percentage = false
	barre.custom_minimum_size.y = 12
	barre.max_value = c.pv_max
	var remplissage := StyleBoxFlat.new()
	remplissage.set_corner_radius_all(3)
	barre.add_theme_stylebox_override("fill", remplissage)
	col.add_child(barre)
	var pv := Label.new()
	pv.add_theme_font_size_override("font_size", 13)
	col.add_child(pv)

	var effets := RichTextLabel.new()
	effets.bbcode_enabled = true
	effets.fit_content = true
	effets.scroll_active = false
	effets.custom_minimum_size.y = 18
	effets.add_theme_font_size_override("normal_font_size", 12)
	col.add_child(effets)

	_cartes[c] = {"panneau": p, "style": style, "barre": barre, "remplissage": remplissage, "pv": pv, "effets": effets}
	return p


func _maj_interface() -> void:
	for c in combattants:
		# Étiquette 3D : nom, PV, effets.
		if c.etiquette:
			var tags: PackedStringArray = []
			for e in c.effets:
				tags.append(_tag_effet(e))
			c.etiquette.text = c.nom + ("\n" + "  ".join(tags) if not tags.is_empty() else "")
			c.etiquette.visible = c.vivant()
		var carte: Dictionary = _cartes.get(c, {})
		if carte.is_empty():
			continue
		var ratio := float(c.pv) / float(c.pv_max)
		var barre: ProgressBar = carte.barre
		create_tween().tween_property(barre, "value", float(c.pv), 0.25)
		(carte.remplissage as StyleBoxFlat).bg_color = Color(0.35, 0.80, 0.42) if ratio > 0.5 else (
			Color(0.92, 0.72, 0.25) if ratio > 0.25 else Color(0.90, 0.30, 0.25))
		(carte.pv as Label).text = "PV %d / %d" % [c.pv, c.pv_max]
		var morceaux: PackedStringArray = []
		for e in c.effets:
			var coul := (C_BUFF if e.valeur > 0.0 else C_DEBUFF).to_html(false)
			morceaux.append("[color=#%s]%s[/color]" % [coul, Combattant.texte_effet(e)])
		(carte.effets as RichTextLabel).text = "  ".join(morceaux) if not morceaux.is_empty() else "[color=#%s]—[/color]" % C_GRIS.to_html(false)
		var style: StyleBoxFlat = carte.style
		style.border_color = C_OR if c == _actif and not _fini else C_BRONZE
		style.set_border_width_all(3 if c == _actif else 2)
		(carte.panneau as Control).modulate = Color(1, 1, 1, 1.0 if c.vivant() else 0.4)


func _maj_ordre(ordre: Array, actif) -> void:
	for enfant in _ordre_box.get_children():
		enfant.queue_free()
	var suite: Array = ordre.slice(ordre.find(actif))
	suite = suite.filter(func(c): return c.vivant())
	var prochain := _ordre_du_tour()
	for i in suite.size() + prochain.size():
		if i == suite.size():
			var sep := Label.new()
			sep.text = "  tour suivant :"
			sep.add_theme_font_size_override("font_size", 12)
			sep.add_theme_color_override("font_color", C_GRIS)
			_ordre_box.add_child(sep)
		var c = suite[i] if i < suite.size() else prochain[i - suite.size()]
		var est_actif := i == 0
		var puce := PanelContainer.new()
		var s := StyleBoxFlat.new()
		var cote: Color = C_ALLIE if c.camp == "heros" else C_ENNEMI
		s.bg_color = cote.darkened(0.6) if not est_actif else cote.darkened(0.3)
		s.border_color = C_OR if est_actif else cote.darkened(0.2)
		s.set_border_width_all(2 if est_actif else 1)
		s.set_corner_radius_all(4)
		s.content_margin_left = 8
		s.content_margin_right = 8
		s.content_margin_top = 1
		s.content_margin_bottom = 1
		puce.add_theme_stylebox_override("panel", s)
		var l := Label.new()
		l.text = "%s  %d" % [c.nom, int(c.stat("vitesse"))]
		l.add_theme_font_size_override("font_size", 15 if est_actif else 13)
		puce.add_child(l)
		_ordre_box.add_child(puce)


func _ecrire(texte: String) -> void:
	_lignes_journal.append(texte)
	if _lignes_journal.size() > 4:
		_lignes_journal = _lignes_journal.slice(_lignes_journal.size() - 4)
	if _journal:
		_journal.text = "[center]" + "\n".join(_lignes_journal) + "[/center]"
