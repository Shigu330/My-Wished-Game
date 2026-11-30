extends Control
## Le Pacte (Bestiaire du Pacte) : pour chaque héros, trois scènes de conscience,
## la question de cœur, puis le choix de l'animal lié.
## Les textes viennent de donnees/questionnaire.json et donnees/animaux.json.
## À la fin : alignement de départ de chaque héros, créature de niveau 1, retour au Cercle.

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const Creature := preload("res://scripts/creatures/creature.gd")
const Outils := preload("res://scripts/systeme/outils.gd")
const Sons := preload("res://scripts/systeme/sons.gd")

const RETOUR := "res://scenes/test/scene_test.tscn"

const C_FOND := Color(0.075, 0.065, 0.09, 0.94)
const C_BRONZE := Color(0.56, 0.43, 0.25)
const C_OR := Color(0.93, 0.76, 0.42)
const C_TEXTE := Color(0.93, 0.90, 0.84)
const C_GRIS := Color(0.62, 0.59, 0.66)
const NOMS_STATS := {"pv_max": "PV", "attaque": "ATQ", "defense": "DÉF", "magie": "MAG", "resistance": "RÉS", "vitesse": "VIT"}
const ROLES := {"tank": "Tank", "soin": "Soin", "degats": "Attaque", "soutien": "Soutien"}

signal _choisi(valeur)

var _surtitre: Label
var _titre: Label
var _texte: RichTextLabel
var _boutons: VBoxContainer
var _fiche: RichTextLabel
var _fiche_panneau: PanelContainer
var _rng := RandomNumberGenerator.new()
## Animaux déjà liés pendant ce Pacte (quatre animaux différents).
var _pris: Array = []


func _ready() -> void:
	Sons.musique_parmi(["pacte"])
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	get_tree().root.content_scale_size = Vector2i(1280, 720)
	Outils.installer(get_tree())
	Partie.charger()
	Elements.charger()
	_rng.randomize()
	_construire()
	_deroule()


func _deroule() -> void:
	var q := Donnees.table("questionnaire", "heros")
	var equipe: Array = Partie.equipe_active()
	if Partie.equipe.is_empty() and Partie.nb_joueurs == 1:
		# Solo : on joue un seul héros, choisi ici.
		var depart: Array = Donnees.valeur("groupes", "equipe_depart", [])
		var fiches: Array = depart.map(func(id): return Donnees.entree("combattants", "combattants", id))
		var choix_h = await _ecran("Le Cercle du Pacte", "Qui entre dans le cercle ?",
			"Tu voyages seul : choisis le héros que tu incarnes. Il répondra aux questions de conscience, puis choisira l'animal qui marchera à ses côtés.",
			depart.map(func(id): return "%s — %s" % [Donnees.entree("combattants", "combattants", id).get("nom", id), q.get(id, {}).get("titre", "")]),
			fiches.map(func(f): return Elements.couleur((f.get("elements", ["neutre"]) as Array)[0])),
			func(i): return _fiche_heros(depart[i]))
		Partie.equipe = [depart[choix_h]]
		equipe = Partie.equipe
	await _ecran("Le Cercle du Pacte", "Les pierres s'éveillent",
		(("Ton héros va répondre" if equipe.size() == 1 else "Chaque héros va répondre") + " à trois questions de conscience, puis dire où son cœur se sent chez lui. Ensuite, il choisira l'animal qui marchera à ses côtés.\n\n[color=#%s]Réponds d'instinct : tes réponses fixent l'alignement de départ de chaque héros, que le récit fera évoluer ensuite.[/color]" % C_GRIS.to_html(false)),
		["Commencer"])
	var resultats: Array = []
	for id in equipe:
		if Partie.etat_heros(str(id)).choix.has("pacte_coeur"):
			continue  # a déjà passé le Pacte (Appelé qui rejoint en cours de route : seul le nouveau le passe)
		var fiche := Donnees.entree("combattants", "combattants", id)
		var infos: Dictionary = q.get(id, {})
		var nom_heros: String = fiche.get("nom", id)
		var score := 0
		var reponses: Array = []
		var scenes: Array = infos.get("scenes", [])
		for i in scenes.size():
			var sc: Dictionary = scenes[i]
			var options: Array = sc.reponses.duplicate()
			_melanger(options)
			var choix = await _ecran("%s · %s" % [infos.get("titre", ""), nom_heros], "Scène %d sur %d" % [i + 1, scenes.size()],
				sc.texte, options.map(func(o): return o.texte))
			var v := int(options[choix].valeur)
			score += v
			reponses.append(v)
		var paysages := Donnees.valeur("questionnaire", "paysages", {}) as Dictionary
		var elems: Array = paysages.keys()
		var choix_p = await _ecran("%s · %s" % [infos.get("titre", ""), nom_heros], "Le paysage du cœur",
			"Où %s se sent-il chez lui ?" % nom_heros,
			elems.map(func(e): return "%s — %s" % [Elements.nom(e), paysages[e]]),
			elems.map(func(e): return Elements.couleur(e)))
		var element_coeur: String = elems[choix_p]
		var animal := await _choisir_animal(nom_heros, infos.get("titre", ""), element_coeur)
		_pris.append(animal)
		var jauge := clampi(score * int(Donnees.valeur("questionnaire", "facteur_jauge", 20)), -100, 100)
		resultats.append({"id": id, "nom": nom_heros, "score": score, "jauge": jauge, "reponses": reponses,
			"coeur": element_coeur, "animal": animal})
	# Récapitulatif, puis on scelle.
	var t := ""
	for r in resultats:
		var a := Creature.animal(r.animal)
		var al := "Bon" if r.jauge >= Partie.SEUIL_ALIGNEMENT else ("Chaos" if r.jauge <= -Partie.SEUIL_ALIGNEMENT else "Neutre")
		t += "[b]%s[/b] · %s (%+d) · lié à [color=#%s]%s[/color] (affinité %s)\n" % [r.nom, al, r.jauge,
			Elements.couleur(a.affinite).lightened(0.2).to_html(false), a.nom, Elements.nom(a.affinite)]
	t += "\n[color=#%s]Bon donne, Neutre équilibre, Chaos prend. Les grands choix du récit déplaceront chaque jauge.[/color]" % C_GRIS.to_html(false)
	await _ecran("Le Pacte", "Récapitulatif", t, ["Sceller le pacte"])
	for r in resultats:
		var e := Partie.etat_heros(r.id)
		e.alignement = r.jauge
		e.choix["pacte_reponses"] = r.reponses
		e.choix["pacte_coeur"] = r.coeur
		# Une bête apprivoisée avant le Pacte rejoint la réserve : le Pacte donne la créature liée.
		if Partie.a_une_creature(str(r.id)):
			Partie.reserve.append(e.creature)
		e.creature = Creature.nouvelle(r.animal)
		var de := RandomNumberGenerator.new()
		de.randomize()
		Creature.tirer_traits(e.creature, de)
	Partie.drapeaux["pacte_fait"] = true
	Partie.Plateforme.debloquer_succes("pacte_scelle")
	Journal.info("Pacte scellé : " + ", ".join(resultats.map(func(r): return "%s + %s (%+d)" % [r.id, r.animal, r.jauge])))
	if Partie.retour_pacte != "":
		# Pacte lancé ailleurs (Appelé délivré) : retour à l'endroit sauvegardé juste avant.
		var z := Partie.retour_pacte
		Partie.retour_pacte = ""
		Partie.zone = z
		Partie.a_une_position = true
		Partie.sauver(z, Partie.position)
		Partie.aller(get_tree(), z)
		return
	Partie.zone = RETOUR
	Partie.a_une_position = false
	Partie.aller(get_tree(), RETOUR, "cercle")


## Les 3 animaux du paysage choisi en tête, puis « voir tous les animaux ».
func _choisir_animal(nom_heros: String, titre: String, element: String) -> String:
	var tous := Donnees.table("animaux", "animaux")
	var libres: Array = tous.keys().filter(func(id): return not id in _pris)
	libres.sort_custom(func(a, b): return _ordre_element(tous[a].affinite) < _ordre_element(tous[b].affinite) or (
		tous[a].affinite == tous[b].affinite and a < b))
	var proposes: Array = libres.filter(func(id): return tous[id].affinite == element)
	var liste: Array = proposes if not proposes.is_empty() else libres
	while true:
		var libelles: Array = liste.map(func(id): return "%s   ·  %s · %s" % [tous[id].nom, Elements.nom(tous[id].affinite), ROLES.get(tous[id].role, tous[id].role)])
		var couleurs: Array = liste.map(func(id): return Elements.couleur(tous[id].affinite))
		var avec_tous := liste.size() < libres.size()
		if avec_tous:
			libelles.append("Voir tous les animaux")
			couleurs.append(C_GRIS)
		var choix = await _ecran("%s · %s" % [titre, nom_heros], "Le pacte",
			"Quel animal se liera à %s ? Il naît Neutre et garde un penchant pour son élément." % nom_heros,
			libelles, couleurs, func(i): return _fiche_animal(liste[i]) if i < liste.size() else "[b]Tous les animaux[/b]\nAffiche les %d animaux encore libres, classés par élément. Chaque héros a un animal différent." % libres.size())
		if avec_tous and choix == liste.size():
			liste = libres
			continue
		return liste[choix]
	return ""


func _ordre_element(e: String) -> int:
	return ["feu", "vent", "foudre", "eau", "flore", "terre", "faune"].find(e)


func _fiche_heros(id: String) -> String:
	var f := Donnees.entree("combattants", "combattants", id)
	var elems: Array = f.get("elements", [])
	var t := "[font_size=20][b]%s[/b][/font_size]\n%s · %s · rangée %s\n\n" % [f.get("nom", id), str(f.get("role", "")).capitalize(),
		", ".join(elems.map(func(e): return "[color=#%s]%s[/color]" % [Elements.couleur(e).lightened(0.2).to_html(false), Elements.nom(e)])),
		"avant" if f.get("rangee", "avant") == "avant" else "arrière"]
	for st in ["pv_max", "attaque", "defense", "magie", "resistance", "vitesse", "volonte"]:
		t += "%s %d   " % [NOMS_STATS.get(st, "VOL" if st == "volonte" else st), int(f.get(st, 0))]
	return t


## Le mythe de la forme légendaire (animaux.json › mythes › legendaire).
func _mythe_legendaire(a: Dictionary) -> String:
	var m: Dictionary = a.get("mythes", {}).get("legendaire", {})
	if m.is_empty():
		return ""
	return "\n[color=#93a0ab][i]%s[/i] : %s[/color]" % [m.get("mythe", ""), m.get("recit", "")]


func _fiche_animal(id: String) -> String:
	var a := Creature.animal(id)
	var coul := Elements.couleur(a.affinite).lightened(0.2).to_html(false)
	var t := "[font_size=20][b]%s[/b][/font_size]\nAffinité [color=#%s]%s[/color] · rôle conseillé %s\n" % [a.nom, coul, Elements.nom(a.affinite), ROLES.get(a.role, a.role)]
	var pente: PackedStringArray = []
	for s in a.get("pente_stats", {}):
		pente.append("%s %+d %%" % [NOMS_STATS.get(s, s), int(round(float(a.pente_stats[s]) * 100))])
	t += "Pente de stats : %s\n\n" % ", ".join(pente)
	t += "[color=#%s]Dans la nature[/color]\n%s\n\n" % [C_OR.to_html(false), a.get("nature", "")]
	t += "[color=#%s]Dans les légendes[/color]\n%s\n\n" % [C_OR.to_html(false), a.get("legende", "")]
	t += "[color=#%s]Forme légendaire[/color] (%s pur) : [b]%s[/b]\n%s\n\n" % [C_OR.to_html(false), Elements.nom(a.affinite),
		a.get("legendaire", {}).get("nom", ""), a.get("legendaire", {}).get("effet", "") + _mythe_legendaire(a)]
	var f := Creature.fiche_combat(Creature.nouvelle(id), "", "avant")
	t += "[color=#%s]Niveau 1 : PV %d · ATQ %d · DÉF %d · MAG %d · RÉS %d · VIT %d[/color]" % [C_GRIS.to_html(false),
		f.pv_max, f.attaque, f.defense, f.magie, f.resistance, f.vitesse]
	return t


func _melanger(liste: Array) -> void:
	for i in range(liste.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = liste[i]
		liste[i] = liste[j]
		liste[j] = tmp


## Affiche un écran et attend le choix (index du bouton).
## detail(i) -> texte BBCode affiché à droite quand le bouton i a le focus.
func _ecran(surtitre: String, titre: String, texte: String, options: Array, couleurs: Array = [], detail: Callable = Callable()) -> int:
	_surtitre.text = surtitre
	_titre.text = titre
	_texte.text = texte
	_fiche_panneau.visible = detail.is_valid()
	for b in _boutons.get_children():
		_boutons.remove_child(b)
		b.queue_free()
	for i in options.size():
		var b := Button.new()
		b.text = options[i]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_boutons.add_child(b)
		var coul: Color = couleurs[i] if i < couleurs.size() else C_TEXTE
		if i < couleurs.size():
			var s := (b.get_theme_stylebox("normal") as StyleBoxFlat).duplicate() as StyleBoxFlat
			s.border_width_left = 5
			s.border_color = coul
			b.add_theme_stylebox_override("normal", s)
			b.add_theme_color_override("font_color", coul.lightened(0.35))
		var index := i
		b.pressed.connect(func(): _choisi.emit(index))
		b.mouse_entered.connect(func(): b.grab_focus())
		if detail.is_valid():
			b.focus_entered.connect(func(): _fiche.text = detail.call(index))
	if _boutons.get_child_count() > 0:
		(_boutons.get_child(0) as Button).grab_focus.call_deferred()
	return await _choisi


func _construire() -> void:
	theme = _theme()
	var fond := ColorRect.new()
	fond.color = Color(0.09, 0.08, 0.11)
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var p := PanelContainer.new()
	p.anchor_left = 0.0
	p.anchor_right = 1.0
	p.anchor_bottom = 1.0
	p.offset_left = 60.0
	p.offset_top = 40.0
	p.offset_bottom = -40.0
	p.offset_right = -460.0
	add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	p.add_child(col)
	_surtitre = Label.new()
	_surtitre.add_theme_color_override("font_color", C_GRIS)
	_surtitre.add_theme_font_size_override("font_size", 14)
	col.add_child(_surtitre)
	_titre = Label.new()
	_titre.add_theme_color_override("font_color", C_OR)
	_titre.add_theme_font_size_override("font_size", 30)
	col.add_child(_titre)
	_texte = RichTextLabel.new()
	_texte.bbcode_enabled = true
	_texte.fit_content = true
	_texte.add_theme_font_size_override("normal_font_size", 19)
	_texte.add_theme_font_size_override("bold_font_size", 19)
	col.add_child(_texte)
	var defil := ScrollContainer.new()
	defil.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defil.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(defil)
	_boutons = VBoxContainer.new()
	_boutons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boutons.add_theme_constant_override("separation", 6)
	defil.add_child(_boutons)

	_fiche_panneau = PanelContainer.new()
	_fiche_panneau.anchor_left = 1.0
	_fiche_panneau.anchor_right = 1.0
	_fiche_panneau.anchor_bottom = 1.0
	_fiche_panneau.offset_left = -440.0
	_fiche_panneau.offset_right = -40.0
	_fiche_panneau.offset_top = 40.0
	_fiche_panneau.offset_bottom = -40.0
	_fiche_panneau.visible = false
	add_child(_fiche_panneau)
	_fiche = RichTextLabel.new()
	_fiche.bbcode_enabled = true
	_fiche.add_theme_font_size_override("normal_font_size", 15)
	_fiche.add_theme_font_size_override("bold_font_size", 15)
	_fiche_panneau.add_child(_fiche)


func _theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 17
	var panneau := StyleBoxFlat.new()
	panneau.bg_color = C_FOND
	panneau.border_color = C_BRONZE
	panneau.set_border_width_all(2)
	panneau.set_corner_radius_all(6)
	panneau.set_content_margin_all(20)
	th.set_stylebox("panel", "PanelContainer", panneau)
	var bouton := StyleBoxFlat.new()
	bouton.bg_color = Color(0.14, 0.12, 0.16, 0.95)
	bouton.border_color = Color(0.30, 0.25, 0.20)
	bouton.set_border_width_all(1)
	bouton.set_corner_radius_all(4)
	bouton.content_margin_left = 14
	bouton.content_margin_right = 14
	bouton.content_margin_top = 8
	bouton.content_margin_bottom = 8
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
	th.set_color("default_color", "RichTextLabel", C_TEXTE)
	return th
