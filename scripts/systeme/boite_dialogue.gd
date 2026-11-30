extends CanvasLayer
## Boîte de dialogue en bas de l'écran. Le texte s'écrit lettre par lettre ;
## la touche « interagir » affiche tout, puis passe à la réplique suivante.
## Charte : cadre biseauté, police Alegreya, nom à la couleur de l'élément du personnage
## (or s'il n'en a pas), mots d'élément colorés dans le texte.

signal termine

## Garder « interagir » appuyé fait défiler vite les répliques déjà lues (pas les nouvelles).
const ATTENTE_DEFILEMENT := 0.35
const PAS_DEFILEMENT := 0.09
## Répliques déjà lues gardées dans la sauvegarde (empreintes), au plus :
const MAX_LUES := 6000
const Charte := preload("res://scripts/systeme/charte.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Creature := preload("res://scripts/creatures/creature.gd")
const Options := preload("res://scripts/systeme/options.gd")
const Sons := preload("res://scripts/systeme/sons.gd")
const Controles := preload("res://scripts/systeme/controles.gd")

var _nom: Label
var _texte: RichTextLabel
var _indice: Label
var _voix := ""
var _derniere_voix := 0
var _lignes: PackedStringArray = []
## Nom du personnage tel qu'écrit dans les données (voix, répliques déjà lues), même si
## le joueur a renommé cet Appelé : l'écran montre le nom donné.
var _nom_origine := ""
var _index := 0
var _lettres := 0.0
## Animal déjà vu nommé dans la réplique : la touche « équipe » ouvre sa fiche du Codex (façon FF XVI).
var _terme_codex := ""
var _lue := false
var _tenu := 0.0


func _ready() -> void:
	add_to_group("boite_dialogue")
	layer = 10
	var panneau := PanelContainer.new()
	panneau.anchor_left = 0.08
	panneau.anchor_right = 0.92
	panneau.anchor_top = 1.0
	panneau.anchor_bottom = 1.0
	panneau.offset_top = -170.0
	panneau.offset_bottom = -24.0
	panneau.add_theme_stylebox_override("panel", Charte.cadre(Charte.couleur("or"), Color(), 1, 18))
	add_child(panneau)

	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 6)
	panneau.add_child(colonne)

	_nom = Label.new()
	_nom.add_theme_color_override("font_color", Charte.couleur("or"))
	_nom.add_theme_font_override("font", Charte.police("titre"))
	_nom.add_theme_font_size_override("font_size", 22)
	colonne.add_child(_nom)

	_texte = RichTextLabel.new()
	_texte.bbcode_enabled = true
	_texte.scroll_active = false
	_texte.fit_content = true
	_texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_texte.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_texte.add_theme_font_override("normal_font", Charte.police("histoire"))
	_texte.add_theme_color_override("default_color", Charte.couleur("ivoire"))
	_texte.add_theme_font_size_override("normal_font_size", 22)
	colonne.add_child(_texte)

	_indice = Label.new()
	_indice.text = "▼"
	_indice.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_indice.add_theme_color_override("font_color", Charte.couleur("cristal"))
	colonne.add_child(_indice)

	visible = false


## Historique des dialogues (journal › Dialogues) : les dernières répliques entendues, gardées
## dans la sauvegarde. Un jeu qui ne répète pas ses indices doit permettre de les relire.
const MAX_HISTORIQUE := 80


static func noter_historique(nom: String, lignes: PackedStringArray) -> void:
	var h: Array = Partie.drapeaux.get("historique_dialogues", [])
	var lieu := ""
	var arbre := Engine.get_main_loop() as SceneTree
	if arbre and arbre.current_scene and arbre.current_scene.has_method("nom_lieu"):
		lieu = str(arbre.current_scene.nom_lieu())
	for l in lignes:
		h.append({"nom": nom, "texte": str(l), "lieu": lieu})
	if h.size() > MAX_HISTORIQUE:
		h = h.slice(h.size() - MAX_HISTORIQUE)
	Partie.drapeaux["historique_dialogues"] = h


func est_ouverte() -> bool:
	return visible


func ouvrir(nom: String, lignes: PackedStringArray) -> void:
	if lignes.is_empty():
		return
	nom = nom_origine(nom)
	_nom_origine = nom
	_nom.text = Partie.remplacer_noms(nom)
	_nom.add_theme_color_override("font_color", couleur_nom(nom))
	_voix = voix(nom)
	noter_historique(nom, lignes)
	_lignes = lignes
	_index = 0
	_afficher_ligne()
	visible = true


## Le nom d'origine d'un Appelé renommé (« Brindille » → « Lys ») ; les autres noms restent tels quels.
static func nom_origine(nom: String) -> String:
	for id in Partie.heros:
		if str(Partie.heros[id].get("nom", "")) == nom:
			return Partie.nom_origine(str(id))
	return nom


## Couleur du nom : l'élément du personnage (créature liée d'un Appelé, ou charte.json
## › noms_elements pour les autres), l'or sinon.
static func couleur_nom(nom: String) -> Color:
	nom = nom_origine(nom)
	var el := ""
	var table: Dictionary = Donnees.valeur("charte", "noms_elements", {})
	if table.has(nom):
		el = str(table[nom])
	else:
		for id in ["aren", "kael", "lys", "sena"]:
			if Partie.nom_origine(str(id)) == nom and Partie.a_une_creature(id):
				var els: Array = Creature.elements(Partie.creature(id))
				if not els.is_empty():
					el = str(els[0])
	if el == "" or el == "neutre":
		return Charte.couleur("or")
	return load("res://scripts/combat/elements.gd").couleur(el)


## Mots d'élément colorés (« Feu », « Eau »…), et crochets neutralisés pour le BBCode.
static func colorer(ligne: String) -> String:
	var t := ligne.replace("[", "[lb]")
	var Elements = load("res://scripts/combat/elements.gd")
	for id in Donnees.table("elements", "elements"):
		if id == "neutre":
			continue
		var e: Dictionary = Donnees.entree("elements", "elements", id)
		var mot := str(e.get("nom", ""))
		if mot == "":
			continue
		var re := RegEx.create_from_string("(?<![\\p{L}])(%s)(?![\\p{L}])" % mot)
		t = re.sub(t, "[color=#%s]$1[/color]" % Elements.couleur(str(id)).to_html(false), true)
	return t


## Petit son de voix du personnage (sons.json › voix : nom -> id d'effet), « voix » par défaut.
static func voix(nom: String) -> String:
	var table: Dictionary = Donnees.valeur("sons", "voix", {})
	return str(table.get(nom, table.get("_defaut", "")))


func _afficher_ligne() -> void:
	_texte.text = colorer(Partie.remplacer_noms(_lignes[_index]))
	_terme_codex = terme_codex(_lignes[_index])
	_indice.text = "▼"
	if _terme_codex != "" and InputMap.has_action("equipe"):
		_indice.text = "%s : Codex · %s      ▼" % [Controles.touche("equipe"), Donnees.entree("animaux", "animaux", _terme_codex).get("nom", _terme_codex)]
	_lettres = 0.0
	_derniere_voix = 0
	_texte.visible_characters = 0
	_lue = deja_lue(_nom_origine, _lignes[_index])
	if _lue:
		_indice.text = "»  " + _indice.text  # déjà lue : garder la touche fait défiler
	if Options.vitesse_texte() <= 0.0:
		_texte.visible_characters = -1
		_indice.visible = true
		marquer_lue(_nom_origine, _lignes[_index])
		return
	_indice.visible = false


static func _empreinte(nom: String, ligne: String) -> String:
	return str(hash(nom + "|" + ligne))


static func deja_lue(nom: String, ligne: String) -> bool:
	return Partie.drapeaux.get("repliques_lues", {}).has(_empreinte(nom, ligne))


static func marquer_lue(nom: String, ligne: String) -> void:
	var lues: Dictionary = Partie.drapeaux.get("repliques_lues", {})
	if lues.size() >= MAX_LUES:
		return
	lues[_empreinte(nom, ligne)] = 1
	Partie.drapeaux["repliques_lues"] = lues


func _process(delta: float) -> void:
	if not visible:
		return
	_defilement(delta)
	if _texte.visible_characters == -1:
		return
	_lettres += Options.vitesse_texte() * delta
	_texte.visible_characters = int(_lettres)
	if _voix != "" and _texte.visible_characters - _derniere_voix >= 4:
		_derniere_voix = _texte.visible_characters
		Sons.jouer(_voix, 0.1, "Interface")
	if _texte.visible_characters >= _texte.get_total_character_count():
		_texte.visible_characters = -1
		_indice.visible = true
		marquer_lue(_nom_origine, _lignes[_index])


## Touche « interagir » gardée : après un court temps, les répliques déjà lues passent vite.
## On s'arrête sur une réplique nouvelle et sur la dernière (rien ne se ferme tout seul).
func _defilement(delta: float) -> void:
	if not InputMap.has_action("interagir") or not Input.is_action_pressed("interagir"):
		_tenu = 0.0
		return
	_tenu += delta
	if _tenu < ATTENTE_DEFILEMENT or not _lue or _index >= _lignes.size() - 1:
		return
	_tenu = ATTENTE_DEFILEMENT - PAS_DEFILEMENT
	_index += 1
	_afficher_ligne()
	if _lue:
		_texte.visible_characters = -1
		_indice.visible = true


## Le premier animal déjà vu (bestiaire) dont la réplique dit le nom ou le nom court, ou "".
static func terme_codex(ligne: String) -> String:
	var bas := ligne.to_lower()
	for id in Partie.bestiaire:
		var a := Donnees.entree("animaux", "animaux", str(id))
		for mot in [str(a.get("nom", "")), str(a.get("court", ""))]:
			if mot.length() < 3:
				continue
			var re := RegEx.create_from_string("(?<![\\p{L}])%s(?![\\p{L}])" % mot.to_lower())
			if re.search(bas):
				return str(id)
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if visible and _terme_codex != "" and InputMap.has_action("equipe") and event.is_action_pressed("equipe"):
		get_viewport().set_input_as_handled()
		var arbre := get_tree()
		if arbre.current_scene:
			var menu = load("res://scripts/menu/menu_equipe.gd").new()
			menu.onglet_depart = "Codex"
			menu.set("_codex_fiche", _terme_codex)
			arbre.current_scene.add_child(menu)
		return
	if not visible or not event.is_action_pressed("interagir"):
		return
	get_viewport().set_input_as_handled()
	if _texte.visible_characters != -1:
		_texte.visible_characters = -1  # afficher toute la réplique d'un coup
		_indice.visible = true
		marquer_lue(_nom_origine, _lignes[_index])
		return
	_index += 1
	if _index < _lignes.size():
		_afficher_ligne()
	else:
		visible = false
		termine.emit()
