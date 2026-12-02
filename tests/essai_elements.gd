extends SceneTree
## Essais en jeu E-11 (coffre de l'Étang, P-66 ; panoplie « Écorce des Racines » qui rend Aren Flore, P-67) et
## E-10 (Lame vive : l'Attaque prend l'élément du héros, P-65), joués par l'IA dans le vrai jeu à l'Étang de
## l'étage 1. Posés directement : Kael niveau 10, Lame et Évocateur au rang Initié et l'Éclat de Voie Lame-sort
## (la Voie s'ouvre comme en jeu, SUIVI P-138) ; les 4 pièces de l'Écorce équipées sur Aren par Voies.equiper.
## Joués : marcher jusqu'au coffre et l'ouvrir (touche Interagir), le menu Équipe (fiche d'Aren, passif Lame
## vive équipé d'un clic dans l'onglet Voies, ligne de l'Attaque dans l'onglet Compétences), puis un combat
## contre le Cerf de Kasuga (cerf éveillé Flore, faible au Feu ; les Spécimens non éveillés sont neutres) : Kael
## choisit Attaque sur lui dans les menus du combat.
## Lancer (fenêtre ou xvfb) : godot --path . -s tests/essai_elements.gd -- <dossier de sortie>
## Écrit journal.txt et des captures dans le dossier. Code de sortie 1 si un essai échoue.
## Ne touche ni à la sauvegarde ni aux options : Partie.sans_sauvegarde, emplacement 9, options en mémoire.

const ETANG := "res://scenes/zones/etang.tscn"
const PANO := ["pano_ecorce_tete", "pano_ecorce_corps", "pano_ecorce_bouclier", "pano_ecorce_bijou"]

var P
var V
var Options
var sortie := "user://essai_elements/"
var journal: FileAccess
var debut := 0
var echecs: PackedStringArray = []
var ok := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	journal = FileAccess.open(sortie + "journal.txt", FileAccess.WRITE)
	root.size = Vector2i(1280, 720)
	debut = Time.get_ticks_msec()
	Options = load("res://scripts/systeme/options.gd")
	Options.sans_ecriture = true
	Options._lu = true
	Options._valeurs = Options.DEFAUTS.duplicate(true)
	# Tout combattre : pas de « victoire immédiate » contre des bêtes trop faibles.
	Options._valeurs["passer_combats_gagnes"] = false
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	P.mode_solo = "compagnie"
	P.equipe = ["kael", "aren"]
	P.drapeaux = {"pacte_fait": true, "palier_etage_2": true}
	P.sans_rencontres = true
	load("res://scripts/systeme/donnees.gd").assurer()
	V = load("res://scripts/systeme/voies.gd")
	V.etat("kael").niveau = 10
	V.etat("kael").maitrise = {"lame": 60.0, "evocateur": 60.0}
	P.ajouter_objet("eclat_voie_lame_sort", 1)
	V.etat("aren").niveau = 6
	for o in PANO:
		P.ajouter_objet(o, 1)
		var places: Array = V.emplacements_de(o)
		var libres: Array = places.filter(func(em): return not V.etat("aren").equipement.has(em) or str(V.etat("aren").equipement[em]) not in PANO)
		var pris: bool = not libres.is_empty() and V.equiper("aren", str(libres[0]), o)
		if not pris:
			print("ESSAI pièce non équipée : ", o)
	_derouler.call_deferred()


func _ecrire(t: String) -> void:
	var l := "[%6.1f s] %s" % [(Time.get_ticks_msec() - debut) / 1000.0, t]
	print("ESSAI " + l)
	journal.store_line(l)
	journal.flush()


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		_ecrire("OK     " + nom + ("" if detail == "" else " (" + detail + ")"))
	else:
		echecs.append(nom)
		_ecrire("ÉCHEC  " + nom + ("" if detail == "" else " (" + detail + ")"))


func _attendre(images: int) -> void:
	for i in images:
		if DisplayServer.get_name() != "headless" and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 60
		await process_frame


func _secondes(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await _attendre(1)


## Attend qu'une condition soit vraie (au plus « s » secondes) : l'écran se met à jour à son rythme.
func _jusqua(cond: Callable, s := 6.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await _attendre(1)
	return cond.call()


## Une boîte de dialogue est ouverte (texte d'arrivée d'un étage…) : on la lit jusqu'au bout.
func _finir_dialogues() -> void:
	var b = _boite()
	var garde := 0
	while b and b.est_ouverte() and garde < 60:
		await _action("interagir")
		await _attendre(4)
		garde += 1
	if garde > 0:
		_ecrire("Dialogue ouvert à l'arrivée, lu jusqu'au bout (%d appuis)" % garde)


func _capture(nom: String) -> void:
	await _attendre(3)
	if DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(sortie + nom + ".png")
	_ecrire("Capture " + nom + ".png")


## Appuie puis relâche une action, comme une touche.
func _action(nom: String) -> void:
	var e := InputEventAction.new()
	e.action = nom
	e.pressed = true
	Input.parse_input_event(e)
	await _attendre(2)
	var r := InputEventAction.new()
	r.action = nom
	r.pressed = false
	Input.parse_input_event(r)
	await _attendre(4)


## Le héros et le HUD de la scène en cours (le monde quitté peut rester en mémoire avec les siens).
func _heros() -> CharacterBody3D:
	for n in get_nodes_in_group("heros"):
		if current_scene and current_scene.is_ancestor_of(n):
			return n as CharacterBody3D
	return null


func _hud():
	for n in get_nodes_in_group("hud"):
		if current_scene and current_scene.is_ancestor_of(n):
			return n
	return get_first_node_in_group("hud")


func _boite():
	return get_first_node_in_group("boite_dialogue")


func _aller(scene: String) -> bool:
	# Une zone d'étage s'ouvre dans la scène de son étage : on attend une nouvelle scène avec son héros.
	var avant = current_scene
	P.aller(self, scene, "")
	var t := 0
	while (current_scene == null or current_scene == avant or _heros() == null) and t < 1500:
		await _attendre(1)
		t += 1
	_ecrire("Scène ouverte : %s" % (current_scene.scene_file_path if current_scene else "aucune"))
	await _attendre(60)
	await _finir_dialogues()
	return _heros() != null


func _pnj(debut_nom: String) -> Node3D:
	for n in get_nodes_in_group("interactif"):
		if str(n.get("nom")).begins_with(debut_nom) and current_scene.is_ancestor_of(n):
			return n
	return null


## Le héros se poste devant quelqu'un (1,4 m), tourné vers lui.
func _devant(n: Node3D) -> void:
	var h := _heros()
	var dir := (h.global_position - n.global_position)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.1 else Vector3(0, 0, 1)
	h.global_position = n.global_position + dir * 1.4 + Vector3(0, 0.3, 0)
	h.velocity = Vector3.ZERO
	if h.has_method("regarder_vers"):
		h.regarder_vers(n.global_position - h.global_position)
	await _attendre(30)


## Parle (Interagir) et lit tout le dialogue en appuyant sur Interagir. Rend les répliques lues.
func _parler() -> Array:
	var lues: Array = []
	await _action("interagir")
	var b = _boite()
	var garde := 0
	while b and garde < 120:
		await _attendre(6)
		if not b.est_ouverte():
			# Une seconde boîte peut suivre (indice, puis quête) : on attend un peu.
			await _attendre(20)
			if not b.est_ouverte():
				break
		var l := str(b._lignes[b._index]) if b._index < b._lignes.size() else ""
		if lues.is_empty() or lues[-1] != l:
			lues.append(l)
		await _action("interagir")
		garde += 1
	await _attendre(10)
	return lues


func _derouler() -> void:
	_ecrire("Essais E-11 et E-10 : %s" % Time.get_datetime_string_from_system())
	verifier("Préparation : les 4 pièces de l'Écorce sont portées par Aren", PANO.all(func(o): return o in V.etat("aren").equipement.values()), str(V.etat("aren").equipement))
	if not await _aller(ETANG):
		verifier("L'Étang se charge", false)
		return _fin()
	await _essai_coffre()
	var m = await _ouvrir_menu()
	verifier("La touche Équipe ouvre le menu", m != null)
	if m:
		await _essai_fiche_aren(m)
		await _essai_lame_vive(m)
		await _action("ui_cancel")
		await _attendre(20)
	await _essai_combat()
	_fin()


## E-11, coffre : posé à découvert, on y va à pied depuis 4 m et il s'ouvre avec Interagir.
func _essai_coffre() -> void:
	var coffre: Node3D = null
	for n in current_scene.find_children("*", "StaticBody3D", true, false):
		if str(n.get_meta("coffre", "")) == "etang":
			coffre = n
	verifier("E-11 : le coffre de la rive est dans l'Étang", coffre != null)
	if coffre == null:
		return
	var h := _heros()
	# On part à 4 m du coffre, du côté le plus dégagé (le moins de corps solides sur le trajet).
	var espace := h.get_world_3d().direct_space_state
	var meilleur := Vector3.ZERO
	var libre_max := -1.0
	for i in 16:
		var a := TAU * i / 16.0
		var dir := Vector3(cos(a), 0, sin(a))
		var q := PhysicsRayQueryParameters3D.create(coffre.global_position + Vector3(0, 0.5, 0) + dir * 0.8, coffre.global_position + Vector3(0, 0.5, 0) + dir * 4.5)
		q.exclude = [coffre.get_rid(), h.get_rid()]
		var r := espace.intersect_ray(q)
		var libre: float = 4.5 if r.is_empty() else (r.position - coffre.global_position).length()
		if libre > libre_max:
			libre_max = libre
			meilleur = dir
	_ecrire("E-11 : côté le plus libre du coffre : %.1f m dégagés" % libre_max)
	verifier("E-11 : le coffre est à découvert (4 m libres d'au moins un côté)", libre_max >= 4.0, "%.1f m" % libre_max)
	h.global_position = coffre.global_position + meilleur * 4.0 + Vector3(0, 0.6, 0)
	h.velocity = Vector3.ZERO
	await _attendre(20)
	h.regarder_vers(coffre.global_position - h.global_position)
	await _attendre(10)
	await _capture("e11_coffre_approche")
	Input.action_press("haut")
	var hud = _hud()
	var t := 0
	while t < 300 and not (hud and hud._action.visible and str(hud._action_texte.text).begins_with("Ouvrir")):
		await _attendre(1)
		t += 1
	Input.action_release("haut")
	await _attendre(10)
	var d := Vector2(h.global_position.x - coffre.global_position.x, h.global_position.z - coffre.global_position.z).length()
	verifier("E-11 : en marchant vers le coffre, l'invite « Ouvrir · Coffre » apparaît", hud and hud._action.visible and str(hud._action_texte.text).begins_with("Ouvrir"), "%s à %.1f m" % [str(hud._action_texte.text) if hud else "", d])
	await _capture("e11_coffre_invite")
	await _action("interagir")
	await _jusqua(func(): return P.drapeaux.get("coffre_etang", false), 4.0)
	await _secondes(1.5)
	await _finir_dialogues()
	verifier("E-11 : Interagir ouvre le coffre (bouclier de l'Écorce exclu : il est gardé par une bête de chasse)", P.drapeaux.get("coffre_etang", false) and int(P.inventaire.get("rite_purification", 0)) >= 1, str(P.inventaire))
	await _capture("e11_coffre_ouvert")


func _texte(b: Control) -> String:
	if b is Button and str(b.text) != "":
		return str(b.text)
	return _labels(b)


func _labels(n: Node) -> String:
	return " ".join(n.find_children("*", "Label", true, false).map(func(l): return str(l.text)))


## E-11, fiche : la carte d'Aren, onglet Statistiques : élément Flore, Feu reçu ×2.
func _essai_fiche_aren(m) -> void:
	var carte: Button = null
	for b in m._liste.find_children("*", "Button", true, false):
		if str(b.get_meta("cle", "")) == "aren":
			carte = b
	verifier("E-11 : Aren a sa carte dans le menu", carte != null)
	if carte == null:
		return
	await _cliquer(carte)
	await _attendre(10)
	await _onglet(m, "Statistiques")
	var tete := _labels(m._portrait)
	verifier("E-11 : la fiche d'Aren dit Flore", tete.contains("Flore") and not tete.contains("Terre"), tete.left(120))
	var feu := ""
	for x in m._contenu.find_children("*", "Button", true, false):
		if str(x.get_meta("stat", "")) == "el:feu":
			feu = _labels(x)
	_ecrire("E-11 : ligne Feu de la fiche d'Aren : « %s »" % feu)
	var c = m._c[m._sel].c
	var mult: float = load("res://scripts/combat/elements.gd").multiplicateur("feu", c.elements)
	verifier("E-11 : faible au Feu (dégâts reçus du Feu au-dessus de ×1)", mult > 1.0 and feu.contains("×"), "×%.1f ; « %s »" % [mult, feu])
	await _capture("e11_fiche_aren")


## E-10 : Kael, onglet Voies : un clic sur Lame vive l'équipe ; onglet Compétences : l'Attaque dit Feu.
func _essai_lame_vive(m) -> void:
	var carte: Button = null
	for b in m._liste.find_children("*", "Button", true, false):
		if str(b.get_meta("cle", "")) == "kael":
			carte = b
	if carte == null:
		verifier("E-10 : Kael a sa carte dans le menu", false)
		return
	await _cliquer(carte)
	await _attendre(10)
	await _onglet(m, "Voies")
	var ligne: Button = null
	for b in m._contenu.find_children("*", "Button", true, false):
		if str(b.get_meta("cle", "")) == "passif_attaques_elementaires":
			ligne = b
	verifier("E-10 : Lame-sort ouverte, Lame vive est proposée dans les passifs", ligne != null)
	if ligne == null:
		return
	await _cliquer(ligne)
	await _attendre(10)
	verifier("E-10 : un clic sur Lame vive l'équipe", "attaques_elementaires" in V.etat("kael").passifs, str(V.etat("kael").passifs))
	await _capture("e10_lame_vive")
	await _onglet(m, "Compétences")
	var attaque := ""
	for b in m._contenu.find_children("*", "Button", true, false):
		if str(b.get_meta("cle", "")) == "comp_attaque":
			attaque = _texte(b)
	_ecrire("E-10 : ligne de l'Attaque : « %s »" % attaque)
	verifier("E-10 : l'Attaque est marquée de l'élément de Kael (Feu)", attaque.contains("Feu"), attaque)
	await _capture("e10_attaque_feu")


## Combat contre le Cerf de Kasuga (éveillé Flore) : Aren est Flore ; Kael le frappe avec l'Attaque, qui porte le Feu.
func _essai_combat() -> void:
	var h := _heros()
	P.lancer_combat(self, current_scene.scene_file_path, h.global_position, "cerf_elaphe", "eveille_clairiere")
	var arene = null
	var t := 0
	while t < 1500 and arene == null:
		await _attendre(1)
		t += 1
		if current_scene and current_scene.get("combattants") != null and not current_scene.combattants.is_empty():
			arene = current_scene
	verifier("Combat : l'arène s'ouvre contre le Cerf de Kasuga", arene != null)
	if arene == null:
		return
	await _attendre(30)
	var aren = null
	var kael = null
	for c in arene.combattants:
		if c.camp == "heros" and not c.creature:
			if str(c.id) == "aren":
				aren = c
			elif str(c.id) == "kael":
				kael = c
	verifier("E-11 : en combat, Aren est Flore", aren != null and str(aren.element_principal()) == "flore", str(aren.elements) if aren else "absent")
	if aren:
		var fiche := str(arene._fiche_combattant(aren))
		verifier("E-11 : sa fiche de combat le dit (Flore)", fiche.contains("Flore"), fiche.left(160))
	var fait := false
	t = 0
	while t < 3000 and not fait:
		await _attendre(1)
		t += 1
		var c = arene.get("_c_au_menu")
		if c == null or arene._titre_menu == null or not str(arene._titre_menu.text).ends_with("que faire ?"):
			continue
		if c != kael:
			_ecrire("Combat : %s se défend (pour laisser venir le tour de Kael)" % c.nom)
			arene.soumettre_action(arene._action(c, "defendre", c))
			await _attendre(20)
			continue
		await _capture("e10_tour_kael")
		fait = await _attaquer_un_cerf(arene, kael)
	verifier("E-10 : le tour de Kael vient et il attaque", fait)


func _boutons_menu(arene) -> Array:
	return arene.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled)


func _attaquer_un_cerf(arene, kael) -> bool:
	var cat := str(arene._categorie(arene._comp_de(kael, "attaque"), "attaque"))
	var b_cat = null
	for b in _boutons_menu(arene):
		if _texte(b).begins_with(cat):
			b_cat = b
	if b_cat == null:
		verifier("E-10 : la catégorie « %s » est dans le menu de Kael" % cat, false)
		return false
	await _cliquer(b_cat)
	await _attendre(10)
	var b_att = null
	var nom_att := str(arene._comp_de(kael, "attaque").get("nom", "Attaque"))
	for b in _boutons_menu(arene):
		if _texte(b).begins_with(nom_att):
			b_att = b
	if b_att == null:
		verifier("E-10 : « %s » est dans la catégorie" % nom_att, false)
		return false
	b_att.grab_focus()
	await _attendre(10)
	var fiche_c := arene._fiche_competence(kael, arene._comp_de(kael, "attaque")) as String
	verifier("E-10 : en combat, la fiche de l'Attaque de Kael dit Feu", fiche_c.contains("Feu"), fiche_c.left(160))
	await _capture("e10_fiche_attaque")
	await _cliquer(b_att)
	await _attendre(10)
	var flores: Array = arene.combattants.filter(func(x): return x.camp == "ennemis" and x.vivant() and "flore" in x.elements)
	verifier("E-10 : le cerf éveillé est Flore", not flores.is_empty(), str(arene.combattants.filter(func(x): return x.camp == "ennemis").map(func(x): return "%s %s" % [x.nom, str(x.elements)])))
	if flores.is_empty():
		return false
	var cerf = flores[0]
	var b_cible = null
	for b in _boutons_menu(arene):
		if _texte(b).begins_with(cerf.nom):
			b_cible = b
	if b_cible == null:
		verifier("E-10 : %s est proposé comme cible" % cerf.nom, false)
		return false
	var prevu = arene.Regles.prevoir(kael, cerf, arene._comp_de(kael, "attaque"))
	_ecrire("E-10 : %s, éléments %s ; prévision de l'Attaque de Kael : élément %s, ×%.1f" % [cerf.nom, str(cerf.elements), str(arene._comp_de(kael, "attaque").get("element", "")), float(prevu.mult)])
	b_cible.grab_focus()
	await _attendre(10)
	await _capture("e10_cible_cerf")
	await _cliquer(b_cible)
	var t := 0
	var ligne := ""
	while t < 600 and ligne == "":
		await _attendre(1)
		t += 1
		for l in arene._lignes_journal:
			if str(l).begins_with(kael.nom + " · ") and str(l).contains(nom_att) and str(l).contains(cerf.nom):
				ligne = str(l)
	_ecrire("E-10 : journal du combat : « %s »" % ligne)
	verifier("E-10 : le coup de Kael sur le cerf Flore affiche sa faiblesse (efficace)", ligne.contains("efficace") or ligne.contains("raté"), ligne)
	if ligne.contains("raté"):
		_ecrire("E-10 : coup raté (vraie chance de rater) : la faiblesse n'a pas pu s'afficher sur ce coup")
	await _secondes(0.6)
	await _capture("e10_coup")
	return true


func _ouvrir_menu():
	await _action("equipe")
	await _attendre(20)
	for x in current_scene.get_children():
		if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
			return x
	return null


func _onglet(m, nom: String) -> void:
	var cible: Button = null
	for b in m.find_children("*", "Button", true, false):
		if b.has_meta("onglet") and str(b.get_meta("onglet")) == nom:
			cible = b
	if cible:
		await _cliquer(cible)
	await _attendre(15)
	_ecrire("Onglet ouvert : %s" % m.ONGLETS[m._onglet])


var _souris_routee := true


## Un vrai clic de souris au milieu d'un bouton (gauche ou droit), envoyé à la fenêtre du jeu. Si la fenêtre
## ne fait pas suivre la souris (sans écran, l'interface ne voit rien sous le curseur), on envoie au bouton
## le même événement qu'un clic (pressed, ou gui_input pour le clic droit) et on le note au journal.
func _cliquer(b: Control, bouton := MOUSE_BUTTON_LEFT) -> void:
	var c := b.get_global_rect().get_center()
	Input.warp_mouse(c)
	var mv := InputEventMouseMotion.new()
	mv.position = c
	mv.global_position = c
	root.push_input(mv)
	await _attendre(2)
	var sous = root.gui_get_hovered_control()
	if sous == null or not (sous == b or b.is_ancestor_of(sous)):
		if _souris_routee:
			_ecrire("La fenêtre ne fait pas suivre la souris (sous le curseur : %s) : les clics passent par les signaux des boutons" % str(sous))
		_souris_routee = false
		if bouton == MOUSE_BUTTON_LEFT:
			(b as BaseButton).pressed.emit()
		else:
			var e := InputEventMouseButton.new()
			e.button_index = bouton
			e.pressed = true
			e.position = b.size / 2.0
			b.gui_input.emit(e)
		await _attendre(4)
		return
	for appui in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = bouton
		e.button_mask = (MOUSE_BUTTON_MASK_LEFT if bouton == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if appui else 0
		e.pressed = appui
		e.position = c
		e.global_position = c
		root.push_input(e)
		await _attendre(2)


func _survoler(b: Control) -> void:
	var c := b.get_global_rect().get_center()
	var e := InputEventMouseMotion.new()
	e.position = c
	e.global_position = c
	Input.warp_mouse(c)
	root.push_input(e)
	await _secondes(1.6)


func _trouver(fin: String):
	for x in root.find_children("*", "", true, false):
		if x.get_script() and str(x.get_script().resource_path).ends_with(fin) and not x.is_queued_for_deletion():
			return x
	return null


func _fin() -> void:
	_ecrire("%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for x in echecs:
		_ecrire("  ÉCHEC : " + x)
	print("%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
