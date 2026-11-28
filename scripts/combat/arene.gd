extends Node3D
## Arène de combat au tour par tour (prototype de l'étape 3).
## 4 héros contre un groupe d'ennemis. Ordre des tours selon la vitesse, formation
## avant / arrière, éléments d'après la « Boussole des éléments ».

const Elements := preload("res://scripts/combat/elements.gd")
const Combattant := preload("res://scripts/combat/combattant.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const SHADER_TOON := preload("res://shaders/toon.gdshader")
const SHADER_CONTOUR := preload("res://shaders/contour.gdshader")

## Compétences. portee : "melee" ne touche que la rangée avant tant qu'elle tient debout.
const COMPETENCES := {
	"attaque": {"nom": "Attaque", "type": "degats", "element": "neutre", "puissance": 1.0, "cible": "ennemi", "portee": "melee"},
	"defendre": {"nom": "Défendre", "type": "defense", "cible": "soi"},
	"provocation": {"nom": "Provocation", "type": "provoque", "cible": "soi"},
	"taille_ardente": {"nom": "Taille ardente", "type": "degats", "element": "feu", "puissance": 1.4, "cible": "ennemi", "portee": "melee"},
	"soin": {"nom": "Soin", "type": "soin", "element": "eau", "puissance": 1.2, "cible": "allie"},
	"rafale": {"nom": "Rafale", "type": "degats", "element": "vent", "puissance": 1.0, "cible": "ennemi", "portee": "distance"},
	"chant": {"nom": "Chant de bravoure", "type": "bonus", "cible": "allie"},
	"eclair": {"nom": "Éclair", "type": "degats", "element": "foudre", "puissance": 1.2, "cible": "ennemi", "portee": "distance"},
	"morsure": {"nom": "Morsure", "type": "degats", "element": "faune", "puissance": 1.1, "cible": "ennemi", "portee": "melee"},
}

const HEROS := [
	{"nom": "Aren", "role": "tank", "elements": ["terre"], "rangee": "avant", "pv_max": 160, "attaque": 12, "defense": 12, "vitesse": 8,
		"competences": ["attaque", "provocation", "defendre"]},
	{"nom": "Kael", "role": "degats", "elements": ["feu"], "rangee": "avant", "pv_max": 120, "attaque": 18, "defense": 7, "vitesse": 12,
		"competences": ["attaque", "taille_ardente", "defendre"]},
	{"nom": "Lys", "role": "soin", "elements": ["eau"], "rangee": "arriere", "pv_max": 95, "attaque": 9, "defense": 6, "vitesse": 10,
		"competences": ["attaque", "soin", "defendre"]},
	{"nom": "Sena", "role": "soutien", "elements": ["vent"], "rangee": "arriere", "pv_max": 90, "attaque": 11, "defense": 5, "vitesse": 14,
		"competences": ["attaque", "rafale", "chant", "defendre"]},
]

const ENNEMIS := [
	{"nom": "Loup de cendre", "elements": ["faune"], "rangee": "avant", "pv_max": 110, "attaque": 14, "defense": 6, "vitesse": 13,
		"competences": ["morsure"]},
	{"nom": "Éclaireur impérial", "elements": ["foudre"], "rangee": "avant", "pv_max": 90, "attaque": 13, "defense": 8, "vitesse": 11,
		"competences": ["attaque", "eclair"]},
	{"nom": "Arbalétrier impérial", "elements": ["foudre"], "rangee": "arriere", "pv_max": 70, "attaque": 15, "defense": 4, "vitesse": 9,
		"competences": ["eclair"]},
]

signal _choix_fait(competence: String, cible)

var combattants: Array = []
var _fini := false
var _ordre_box: HBoxContainer
var _menu: VBoxContainer
var _titre_menu: Label
var _journal: Label
var _equipe_box: VBoxContainer
var _banniere: Label
var _lignes_journal: PackedStringArray = []


func _ready() -> void:
	_creer_decor()
	_creer_equipes()
	_creer_interface()
	_maj_interface()
	_boucle_combat()


# --- Déroulement ---

func _boucle_combat() -> void:
	_ecrire("Des ennemis surgissent !")
	await get_tree().create_timer(0.8).timeout
	while not _fini:
		var ordre := _ordre_du_tour()
		for c in ordre:
			if _fini:
				break
			if not c.vivant():
				continue
			c.defend = false
			_maj_ordre(ordre, c)
			if c.camp == "heros":
				await _tour_joueur(c)
			else:
				await _tour_ennemi(c)
			_decompter(c)
			_maj_interface()
			_verifier_fin()
			await get_tree().create_timer(0.35).timeout


func _ordre_du_tour() -> Array:
	var vivants := combattants.filter(func(c): return c.vivant())
	vivants.sort_custom(func(a, b): return a.vitesse > b.vitesse)
	return vivants


func _tour_joueur(c) -> void:
	_ecrire("À %s de jouer." % c.nom)
	_surligner(c, true)
	_menu_competences(c)
	var choix: Array = await _choix_fait
	_vider_menu()
	_surligner(c, false)
	await _executer(c, choix[0], choix[1])


func _tour_ennemi(c) -> void:
	await get_tree().create_timer(0.4).timeout
	var id: String = c.competences.pick_random()
	var comp: Dictionary = COMPETENCES[id]
	var cibles := _cibles_valides(c, comp, "heros")
	if cibles.is_empty():
		return
	await _executer(c, id, cibles.pick_random())


func _decompter(c) -> void:
	if c.provoque > 0:
		c.provoque -= 1
	if c.bonus_attaque > 0:
		c.bonus_attaque -= 1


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
	_banniere.text = "Victoire !" if victoire else "Défaite…"
	_banniere.visible = true
	_ecrire("Le groupe l'emporte." if victoire else "Le groupe se replie au dernier refuge.")
	await get_tree().create_timer(2.5).timeout
	Partie.terminer_combat(get_tree(), victoire)


# --- Règles ---

func _cibles_valides(acteur, comp: Dictionary, camp_cible: String) -> Array:
	var cibles := combattants.filter(func(c): return c.camp == camp_cible and c.vivant())
	if camp_cible != acteur.camp:
		var provocateurs := cibles.filter(func(c): return c.provoque > 0)
		if not provocateurs.is_empty() and acteur.camp == "ennemis":
			return provocateurs
		if comp.get("portee", "") == "melee":
			var avant := cibles.filter(func(c): return c.rangee == "avant")
			if not avant.is_empty():
				return avant
	return cibles


func _executer(acteur, id: String, cible) -> void:
	var comp: Dictionary = COMPETENCES[id]
	_ecrire("%s utilise %s." % [acteur.nom, comp.nom])
	match comp.type:
		"degats":
			await _elan(acteur, cible)
			_infliger(acteur, cible, comp)
		"soin":
			var montant := int(acteur.attaque * comp.puissance * 2.0 + 12)
			cible.pv = mini(cible.pv_max, cible.pv + montant)
			_bulle(cible, "+%d" % montant, Color(0.4, 0.95, 0.5))
		"provoque":
			acteur.provoque = 2
			_ecrire("%s attire l'attention des ennemis." % acteur.nom)
		"bonus":
			cible.bonus_attaque = 3
			_bulle(cible, "Attaque +", Color(0.95, 0.8, 0.4))
		"defense":
			acteur.defend = true
			_bulle(acteur, "Défense", Color(0.7, 0.8, 1.0))
	await get_tree().create_timer(0.3).timeout


func _infliger(a, c, comp: Dictionary) -> void:
	var atk: float = a.attaque * (1.3 if a.bonus_attaque > 0 else 1.0)
	var base := maxf(1.0, atk * comp.puissance * 2.0 - c.defense)
	var mult := Elements.multiplicateur(comp.element, c.elements)
	if mult < 0.0:
		var soin := int(base * 0.3)
		c.pv = mini(c.pv_max, c.pv + soin)
		c.bonus_attaque = maxi(c.bonus_attaque, 1)
		_bulle(c, "+%d" % soin, Color(0.4, 0.95, 0.5))
		_ecrire("%s nourrit %s au lieu de le blesser !" % [Elements.NOMS[comp.element], c.nom])
		return
	var degats := int(round(base * mult * randf_range(0.9, 1.1)))
	if c.defend:
		degats = int(degats * 0.5)
	degats = maxi(1, degats)
	c.pv = maxi(0, c.pv - degats)
	_bulle(c, str(degats), Color(1.0, 0.9, 0.85) if mult <= 1.0 else Color(1.0, 0.55, 0.3))
	if mult > 1.0:
		_ecrire("C'est très efficace !")
	elif mult < 1.0:
		_ecrire("Peu efficace…")
	if not c.vivant():
		_ecrire("%s est vaincu." % c.nom)
		var t := create_tween()
		t.tween_property(c.noeud, "scale", Vector3(1.0, 0.05, 1.0), 0.3)
		t.tween_callback(func(): c.noeud.visible = false)


# --- Menus ---

func _menu_competences(c) -> void:
	_vider_menu()
	_titre_menu.text = "%s : que faire ?" % c.nom
	for id in c.competences:
		var comp: Dictionary = COMPETENCES[id]
		var texte: String = comp.nom
		if comp.has("element") and comp.element != "neutre":
			texte += "  (%s)" % Elements.NOMS[comp.element]
		_bouton(texte, func(): _menu_cibles(c, id))
	_focus_premier()


func _menu_cibles(c, id: String) -> void:
	var comp: Dictionary = COMPETENCES[id]
	if comp.cible == "soi":
		_choix_fait.emit(id, c)
		return
	_vider_menu()
	_titre_menu.text = "%s : sur qui ?" % comp.nom
	var camp := "heros" if comp.cible == "allie" else "ennemis"
	for cible in _cibles_valides(c, comp, camp):
		var texte := "%s  (%d/%d PV)" % [cible.nom, cible.pv, cible.pv_max]
		if camp == "ennemis":
			var m := Elements.multiplicateur(comp.get("element", "neutre"), cible.elements)
			if m > 1.0:
				texte += "  efficace"
			elif m < 0.0:
				texte += "  le nourrit !"
			elif m < 1.0:
				texte += "  peu efficace"
		_bouton(texte, func(): _choix_fait.emit(id, cible))
	_bouton("← Retour", func(): _menu_competences(c))
	_focus_premier()


func _bouton(texte: String, action: Callable) -> void:
	var b := Button.new()
	b.text = texte
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(action)
	_menu.add_child(b)


func _focus_premier() -> void:
	if _menu.get_child_count() > 0:
		(_menu.get_child(0) as Button).grab_focus.call_deferred()


func _vider_menu() -> void:
	_titre_menu.text = ""
	for enfant in _menu.get_children():
		enfant.queue_free()


# --- Visuels ---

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
	env.background_color = Color(0.32, 0.30, 0.38)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.48, 0.58)
	env.ambient_light_energy = 0.7
	var monde := WorldEnvironment.new()
	monde.environment = env
	add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-55.0, 25.0, 0.0)
	soleil.shadow_enabled = true
	add_child(soleil)
	var sol := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = 9.0
	disque.bottom_radius = 9.0
	disque.height = 0.2
	disque.material = _materiau(Color(0.42, 0.40, 0.34))
	sol.mesh = disque
	sol.position.y = -0.1
	add_child(sol)
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 6.5, 11.0)
	cam.fov = 45.0
	add_child(cam)
	cam.look_at(Vector3(0.0, 0.8, 0.0))
	cam.make_current()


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
		var x := cote * (2.5 if rangee == "avant" else 5.0)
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
	e.position.y = 2.1
	e.font_size = 40
	e.outline_size = 12
	e.pixel_size = 0.006
	n.add_child(e)
	add_child(n)
	c.noeud = n
	c.etiquette = e


func _surligner(c, actif: bool) -> void:
	if c.noeud:
		c.noeud.position.y = 0.25 if actif else 0.0


func _elan(acteur, cible) -> void:
	if acteur.noeud == null or cible.noeud == null:
		return
	var depart: Vector3 = acteur.noeud.position
	var vers: Vector3 = depart.lerp(cible.noeud.position, 0.3)
	var t := create_tween()
	t.tween_property(acteur.noeud, "position", vers, 0.15)
	t.tween_property(acteur.noeud, "position", depart, 0.15)
	await t.finished


func _bulle(c, texte: String, couleur: Color) -> void:
	if c.noeud == null:
		return
	var b := Label3D.new()
	b.text = texte
	b.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	b.font_size = 64
	b.outline_size = 16
	b.pixel_size = 0.007
	b.modulate = couleur
	b.position = c.noeud.position + Vector3(0.0, 2.4, 0.0)
	add_child(b)
	var t := create_tween()
	t.set_parallel()
	t.tween_property(b, "position:y", b.position.y + 0.8, 0.8)
	t.tween_property(b, "modulate:a", 0.0, 0.8).set_delay(0.3)
	t.chain().tween_callback(b.queue_free)


# --- Interface ---

func _creer_interface() -> void:
	var calque := CanvasLayer.new()
	add_child(calque)

	var haut := PanelContainer.new()
	haut.anchor_right = 1.0
	haut.offset_bottom = 44.0
	calque.add_child(haut)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 14)
	haut.add_child(ligne)
	var titre := Label.new()
	titre.text = "  Ordre :"
	ligne.add_child(titre)
	_ordre_box = HBoxContainer.new()
	_ordre_box.add_theme_constant_override("separation", 12)
	ligne.add_child(_ordre_box)

	_journal = Label.new()
	_journal.anchor_left = 0.25
	_journal.anchor_right = 0.75
	_journal.offset_top = 54.0
	_journal.offset_bottom = 130.0
	_journal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_journal.add_theme_font_size_override("font_size", 18)
	_journal.add_theme_color_override("font_outline_color", Color.BLACK)
	_journal.add_theme_constant_override("outline_size", 6)
	calque.add_child(_journal)

	var equipe := PanelContainer.new()
	equipe.anchor_top = 1.0
	equipe.anchor_bottom = 1.0
	equipe.offset_left = 16.0
	equipe.offset_right = 360.0
	equipe.offset_top = -170.0
	equipe.offset_bottom = -16.0
	calque.add_child(equipe)
	_equipe_box = VBoxContainer.new()
	equipe.add_child(_equipe_box)

	var menu := PanelContainer.new()
	menu.anchor_left = 1.0
	menu.anchor_right = 1.0
	menu.anchor_top = 1.0
	menu.anchor_bottom = 1.0
	menu.offset_left = -380.0
	menu.offset_right = -16.0
	menu.offset_top = -250.0
	menu.offset_bottom = -16.0
	calque.add_child(menu)
	var colonne := VBoxContainer.new()
	menu.add_child(colonne)
	_titre_menu = Label.new()
	_titre_menu.add_theme_color_override("font_color", Color(0.95, 0.8, 0.5))
	colonne.add_child(_titre_menu)
	_menu = VBoxContainer.new()
	colonne.add_child(_menu)

	_banniere = Label.new()
	_banniere.anchor_right = 1.0
	_banniere.anchor_bottom = 1.0
	_banniere.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banniere.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banniere.add_theme_font_size_override("font_size", 72)
	_banniere.add_theme_color_override("font_outline_color", Color.BLACK)
	_banniere.add_theme_constant_override("outline_size", 12)
	_banniere.visible = false
	calque.add_child(_banniere)


func _maj_interface() -> void:
	for c in combattants:
		if c.etiquette:
			c.etiquette.text = "%s\n%d/%d" % [c.nom, c.pv, c.pv_max]
	for enfant in _equipe_box.get_children():
		enfant.queue_free()
	for c in combattants:
		if c.camp != "heros":
			continue
		var l := Label.new()
		var etat := ""
		if c.provoque > 0:
			etat += "  provoque"
		if c.bonus_attaque > 0:
			etat += "  attaque+"
		l.text = "%s  %s  %s   PV %d/%d%s" % [c.nom, Elements.NOMS[c.element_principal()], "avant" if c.rangee == "avant" else "arrière", c.pv, c.pv_max, etat]
		l.add_theme_color_override("font_color", c.couleur.lightened(0.3) if c.vivant() else Color(0.5, 0.5, 0.5))
		_equipe_box.add_child(l)


func _maj_ordre(ordre: Array, actif) -> void:
	for enfant in _ordre_box.get_children():
		enfant.queue_free()
	var debut := ordre.find(actif)
	for i in range(debut, ordre.size()):
		var c = ordre[i]
		if not c.vivant():
			continue
		var l := Label.new()
		l.text = ("▶ " if c == actif else "") + c.nom
		l.add_theme_color_override("font_color", c.couleur.lightened(0.35) if c.camp == "heros" else Color(1.0, 0.55, 0.5))
		if c == actif:
			l.add_theme_font_size_override("font_size", 20)
		_ordre_box.add_child(l)


func _ecrire(texte: String) -> void:
	_lignes_journal.append(texte)
	if _lignes_journal.size() > 3:
		_lignes_journal = _lignes_journal.slice(_lignes_journal.size() - 3)
	if _journal:
		_journal.text = "\n".join(_lignes_journal)
