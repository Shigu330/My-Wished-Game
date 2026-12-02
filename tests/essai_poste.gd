extends SceneTree
## Essai en jeu E-9 (P-61 à P-63), joué par l'IA dans le vrai jeu au Poste de l'étage 1, Dabrel battu :
## Varn devant la tente, son nom lisible ; menu Équipe, Lys passée en rangée avant d'un clic, puis un combat
## (ronde du Poste) : Lys et sa créature combattent devant, le Serment « Jamais en arrière » tient ; le coffre
## du sergent ouvert à pied, puis la carte (Tab) : il n'est plus sur la carte ni sur la boussole.
## Posés directement : Dabrel battu (ennemis_vaincus), la carte du sergent, Kael et Lys (rainette niveau 5),
## le Serment « Jamais en arrière » prêté par Lys.
## Lancer (fenêtre ou xvfb) : godot --path . -s tests/essai_poste.gd -- <dossier de sortie>
## Écrit journal.txt et des captures dans le dossier. Code de sortie 1 si un essai échoue.
## Ne touche ni à la sauvegarde ni aux options : Partie.sans_sauvegarde, emplacement 9, options en mémoire.

const POSTE := "res://scenes/zones/poste.tscn"

var P
var Al
var Options
var sortie := "user://essai_poste/"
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
	Options._valeurs["passer_combats_gagnes"] = false
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	P.mode_solo = "compagnie"
	P.equipe = ["kael", "lys"]
	P.drapeaux = {"pacte_fait": true, "appele_delivre": true}
	P.ennemis_vaincus = ["poste_dabrel"]
	P.sans_rencontres = true
	load("res://scripts/systeme/donnees.gd").assurer()
	Al = load("res://scripts/systeme/alignement.gd")
	P.ajouter_objet("carte_dabrel", 1)
	P.etat_heros("lys").creature = load("res://scripts/creatures/creature.gd").nouvelle("rainette", 5)
	P.etat_heros("lys")["serments"] = ["jamais_en_arriere"]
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


func _texte(b: Control) -> String:
	if b is Button and str(b.text) != "":
		return str(b.text)
	return _labels(b)


func _labels(n: Node) -> String:
	return " ".join(n.find_children("*", "Label", true, false).map(func(l): return str(l.text)))


func _derouler() -> void:
	_ecrire("Essai E-9 : %s" % Time.get_datetime_string_from_system())
	if not await _aller(POSTE):
		verifier("Le Poste se charge", false)
		return _fin()
	await _essai_varn()
	await _essai_coffre()
	var m = await _ouvrir_menu()
	verifier("La touche Équipe ouvre le menu", m != null)
	if m:
		await _essai_formation(m)
		await _action("ui_cancel")
		await _attendre(20)
	await _essai_combat()
	_fin()


## Varn : debout à l'air libre (aucun corps solide autour de lui), son nom par-dessus le décor.
func _essai_varn() -> void:
	var v := _pnj("Varn")
	verifier("E-9 : Varn est au Poste, Dabrel battu", v != null)
	if v == null:
		return
	var espace := v.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.35
	q.shape = s
	q.transform = Transform3D(Basis(), v.global_position + Vector3(0, 1.0, 0))
	var autres: Array = espace.intersect_shape(q, 16).filter(func(r): return r.collider is Node and not v.is_ancestor_of(r.collider) and r.collider != v and not r.collider.is_in_group("heros"))
	verifier("E-9 : Varn n'est pris dans aucun corps solide (tente, caisse…)", autres.is_empty(), str(autres.map(func(r): return str(r.collider.name))))
	var nom: Label3D = null
	for l in v.find_children("*", "Label3D", true, false):
		if str(l.text).begins_with("Varn"):
			nom = l
	verifier("E-9 : son nom passe par-dessus le décor", nom != null and nom.no_depth_test, str(nom.text) if nom else "pas de nom")
	# On va lui parler : à portée de voix, la caméra derrière le héros.
	await _devant(v)
	var h := _heros()
	h.regarder_vers(v.global_position - h.global_position)
	await _attendre(40)
	var cam := root.get_camera_3d()
	if nom and cam:
		var d := cam.global_position.distance_to(nom.global_position)
		verifier("E-9 : devant Varn, son nom est à portée de lecture (caméra à %.1f m, affiché jusqu'à %.0f m)" % [d, nom.visibility_range_end], d <= nom.visibility_range_end, "%.1f m" % d)
	await _capture("e9_varn")


## Le coffre du sergent : sur la carte (carte du sergent) avant, plus du tout après l'avoir ouvert.
func _essai_coffre() -> void:
	var coffre: Node3D = null
	var zone: Node = null
	for n in current_scene.find_children("*", "StaticBody3D", true, false):
		if str(n.get_meta("coffre", "")) == "poste_dabrel":
			coffre = n
			zone = n.get_parent()
	verifier("E-9 : le coffre du sergent est au Poste", coffre != null)
	if coffre == null:
		return
	var avant := _reperes_coffre(zone, coffre)
	verifier("E-9 : avant, le coffre est sur la carte (repère de la carte du sergent compris)", avant >= 1, "%d repère(s)" % avant)
	var h := _heros()
	var hud = _hud()
	var dirs := [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, -1)]
	var vu := false
	for d in dirs:
		if vu:
			break
		h.global_position = coffre.global_position + d.rotated(Vector3.UP, coffre.rotation.y) * 3.0 + Vector3(0, 0.6, 0)
		h.velocity = Vector3.ZERO
		await _attendre(15)
		h.regarder_vers(coffre.global_position - h.global_position)
		await _attendre(5)
		Input.action_press("haut")
		var t := 0
		while t < 200 and not (hud and hud._action.visible and str(hud._action_texte.text).begins_with("Ouvrir")):
			await _attendre(1)
			t += 1
		Input.action_release("haut")
		vu = hud and hud._action.visible and str(hud._action_texte.text).begins_with("Ouvrir")
	verifier("E-9 : on va à pied au coffre, « Ouvrir · Coffre » apparaît", vu, str(hud._action_texte.text) if hud else "")
	await _action("interagir")
	await _jusqua(func(): return P.drapeaux.get("coffre_poste_dabrel", false), 4.0)
	await _secondes(1.5)
	await _finir_dialogues()
	verifier("E-9 : le coffre s'ouvre", P.drapeaux.get("coffre_poste_dabrel", false))
	var apres := _reperes_coffre(zone, coffre)
	verifier("E-9 : ouvert, il n'est plus sur la carte ni sur la boussole (aucun repère)", apres == 0, "%d repère(s)" % apres)
	# La grande carte (Tab), pour la capture.
	await _action("carte")
	await _attendre(20)
	await _capture("e9_carte_coffre_ouvert")
	await _action("carte")
	await _attendre(10)


## Repères du coffre dans la carte de sa zone (la carte et la boussole lisent la même liste) : le coffre
## lui-même ou son lieu « Coffre », à moins de 1,5 m.
func _reperes_coffre(zone: Node, coffre: Node3D) -> int:
	var n := 0
	for e in zone.carte:
		if not (e is Dictionary) or not e.get("type", "") in ["lieu", "pnj", "passage"]:
			continue
		var no = e.get("noeud")
		if no != null and is_instance_valid(no) and no is Node3D and not no.is_queued_for_deletion() and (no == coffre or ((no as Node3D).global_position.distance_to(coffre.global_position) < 1.5 and str(e.get("texte", no.get("nom"))).begins_with("Coffre"))):
			n += 1
	return n


## Menu Équipe : Lys, Rangée avant d'un clic.
func _essai_formation(m) -> void:
	var carte: Button = null
	for b in m._liste.find_children("*", "Button", true, false):
		if str(b.get_meta("cle", "")) == "lys":
			carte = b
	verifier("E-9 : Lys a sa carte dans le menu", carte != null)
	if carte == null:
		return
	await _cliquer(carte)
	await _attendre(10)
	await _onglet(m, "Statistiques")
	var bouton: Button = null
	for b in m.find_children("*", "Button", true, false):
		if str(b.get_meta("cle", "")) == "formation_avant":
			bouton = b
	verifier("E-9 : la fiche de Lys a « Rangée avant »", bouton != null)
	if bouton == null:
		return
	await _cliquer(bouton)
	await _attendre(15)
	# Le menu se rouvre sur Lys après le choix : on reprend le nouveau.
	m = _trouver("menu_equipe.gd")
	verifier("E-9 : Lys passe en rangée avant", str(P.etat_heros("lys").get("rangee", "")) == "avant", str(P.etat_heros("lys").get("rangee", "")))
	var texte := ""
	for l in (m.find_children("*", "Label", true, false) if m else []):
		if str(l.text).contains("Serment « Jamais en arrière »"):
			texte = str(l.text)
	verifier("E-9 : la fiche dit que le Serment est tenu en rangée avant", texte.contains("tenu en rangée avant"), texte)
	await _capture("e9_formation_lys")


## Combat contre la ronde du Poste : Lys et sa créature devant, et le Serment tient après ses tours.
func _essai_combat() -> void:
	var h := _heros()
	P.lancer_combat(self, current_scene.scene_file_path, h.global_position, "eclaireur_imperial", "ronde_poste")
	var arene = null
	var t := 0
	while t < 1500 and arene == null:
		await _attendre(1)
		t += 1
		if current_scene and current_scene.get("combattants") != null and not current_scene.combattants.is_empty():
			arene = current_scene
	verifier("Combat : l'arène s'ouvre contre la ronde du Poste", arene != null)
	if arene == null:
		return
	await _attendre(30)
	var lys = null
	var bete = null
	for c in arene.combattants:
		if c.camp == "heros" and str(c.id) == "lys":
			lys = c
		elif c.camp == "heros" and c.creature and str(c.maitre) == "lys":
			bete = c
	verifier("E-9 : Lys combat en rangée avant", lys != null and lys.rangee == "avant", lys.rangee if lys else "absente")
	verifier("E-9 : sa créature la suit devant", bete != null and bete.rangee == "avant", bete.rangee if bete else "absente")
	await _capture("e9_combat_debut")
	# Chacun se défend (comme un joueur prudent) jusqu'à ce que Lys ait joué deux tours.
	var tours_lys := 0
	var rompu := false
	t = 0
	while t < 4000 and tours_lys < 2 and not arene.get("_fini"):
		await _attendre(1)
		t += 1
		for l in arene._lignes_journal:
			if str(l).contains("rompt son Serment"):
				rompu = true
		var c = arene.get("_actif")
		if c == null or c.camp != "heros" or arene._titre_menu == null or not str(arene._titre_menu.text).ends_with("que faire ?"):
			continue
		if c == lys:
			tours_lys += 1
			_ecrire("Combat : tour %d de Lys, rangée %s" % [tours_lys, c.rangee])
		var titre := str(arene._titre_menu.text)
		if not arene.soumettre_action(arene._action(c, "defendre", c)):
			_ecrire("Combat : action refusée pour %s" % c.nom)
		await _jusqua(func(): return str(arene._titre_menu.text) != titre, 8.0)
	verifier("E-9 : Lys a joué ses tours", tours_lys >= 2, "%d tour(s)" % tours_lys)
	verifier("E-9 : le Serment « Jamais en arrière » tient (pas rompu)", not rompu and Al.rompu("lys", "jamais_en_arriere") <= 0, "rompu %d" % Al.rompu("lys", "jamais_en_arriere"))
	await _capture("e9_combat_serment")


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
