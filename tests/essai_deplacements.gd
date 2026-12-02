extends SceneTree
## Essai en jeu E-4 (branche murs-deplacements), joué par l'IA dans le vrai jeu : au hameau de Souchebrune,
## au Bois de Cendre et au Poste (Dabrel pas battu : les rondes tournent), on laisse vivre le monde
## (vitesse ×4) et on regarde chaque PNJ qui se promène, chaque ronde, chaque bête de la carte et chaque
## ennemi : aucun ne doit passer à travers une maison, un arbre, une palissade ou un rocher.
## Mesure : toutes les 3 images, une petite boule (rayon 0,2 m, à 0,8 m du sol) au centre de chacun ;
## si elle touche un corps solide du décor, il est dedans (un corps qui longe un mur ne la touche pas).
## Le héros est mis à l'écart, immobile, pour ne lancer ni combat ni dialogue.
## Lancer (fenêtre ou xvfb) : godot --path . -s tests/essai_deplacements.gd -- <dossier de sortie>
## Écrit journal.txt et des captures dans le dossier. Code de sortie 1 si un essai échoue.
## Ne touche ni à la sauvegarde ni aux options : Partie.sans_sauvegarde, emplacement 9, options en mémoire.

const ZONES := [["res://scenes/zones/souchebrune.tscn", "Souchebrune"], ["res://scenes/test/scene_test.tscn", "Bois de Cendre"], ["res://scenes/zones/poste.tscn", "Poste"]]
const DUREE := 20.0  # secondes réelles, à ×4 : 80 s de jeu par lieu

var P
var Options
var sortie := "user://essai_deplacements/"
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
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	P.mode_solo = "seul"
	P.equipe = ["kael"]
	P.drapeaux = {"pacte_fait": true}
	P.sans_rencontres = true
	load("res://scripts/systeme/donnees.gd").assurer()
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


## La zone (tronçon) d'une scène dans le monde ouvert.
func _zone(chemin: String) -> Node3D:
	if current_scene == null:
		return null
	if current_scene.scene_file_path == chemin:
		return current_scene
	for n in current_scene.find_children("*", "Node3D", true, false):
		if n.scene_file_path == chemin:
			return n
	return null


## Le héros regarde « cible » et marche (touche Haut) jusqu'à « cond » ou « s » secondes.
func _marcher_vers(cible: Vector3, s: float, cond := Callable()) -> void:
	var h := _heros()
	h.regarder_vers(cible - h.global_position)
	await _attendre(8)
	Input.action_press("haut")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await _attendre(1)
		if cond.is_valid() and cond.call():
			break
		h = _heros()
		if h == null:
			break
		if not h.bloque:
			h.regarder_vers(cible - h.global_position)
	Input.action_release("haut")
	await _attendre(5)


func _poser(p: Vector3) -> void:
	var h := _heros()
	h.global_position = p + Vector3(0, 0.6, 0)
	h.velocity = Vector3.ZERO
	await _attendre(15)


func _invite() -> String:
	var hud = _hud()
	return str(hud._action_texte.text) if hud and hud._action.visible else ""


func _derouler() -> void:
	_ecrire("Essai E-4 : %s" % Time.get_datetime_string_from_system())
	for z in ZONES:
		if not await _aller(z[0]):
			verifier("%s se charge" % z[1], false)
			continue
		await _observer(z[0], z[1])
	Engine.time_scale = 1.0
	_fin()


func _acteurs(zone: Node) -> Array:
	var l: Array = []
	for n in zone.find_children("*", "Node3D", true, false):
		var s = n.get_script()
		var chemin := str(s.resource_path) if s else ""
		if n.has_meta("id_ennemi") or chemin.ends_with("pnj.gd") or chemin.ends_with("ronde.gd") or chemin.ends_with("faune.gd"):
			l.append(n)
	return l


func _nom(n: Node) -> String:
	if n.get("nom") != null and str(n.get("nom")) != "":
		return str(n.get("nom"))
	if n.has_meta("groupe"):
		return "ennemi " + str(n.get_meta("groupe"))
	return str(n.name)


func _observer(chemin: String, lieu: String) -> void:
	var zone := _zone(chemin)
	var h := _heros()
	# Le héros à l'écart (coin de la zone), immobile.
	h.global_position = zone.global_position + Vector3(zone.taille_terrain / 2.0 - 2.0, 0.6, zone.taille_terrain / 2.0 - 2.0)
	h.bloque = true
	var acteurs := _acteurs(zone)
	var bougent := {}
	var depart := {}
	for a in acteurs:
		depart[a] = (a as Node3D).global_position
	_ecrire("E-4 : %s : %d personnages, rondes, bêtes et ennemis" % [lieu, acteurs.size()])
	var espace := h.get_world_3d().direct_space_state
	var boule := SphereShape3D.new()
	boule.radius = 0.2
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = boule
	q.collide_with_areas = false
	var dedans := {}
	var mesures := 0
	# Témoin : la même boule posée au centre d'une caisse ou d'un mur de la zone le voit bien.
	var temoin := false
	for c in zone.find_children("*", "CollisionShape3D", true, false):
		if temoin or not (c.shape is BoxShape3D) or not (c.get_parent() is StaticBody3D) or (c.shape as BoxShape3D).size.y < 1.2:
			continue
		q.transform = Transform3D(Basis(), c.global_position)
		temoin = espace.intersect_shape(q, 8).any(func(r): return r.collider == c.get_parent())
	verifier("E-4 : %s : la mesure voit bien un corps solide (témoin posé dans un mur)" % lieu, temoin)
	Engine.time_scale = 4.0
	var t0 := Time.get_ticks_msec()
	var i := 0
	while Time.get_ticks_msec() - t0 < int(DUREE * 1000.0):
		await _attendre(1)
		i += 1
		if current_scene == null or not is_instance_valid(zone) or not zone.is_inside_tree():
			_ecrire("E-4 : %s : la scène a changé (combat ou dialogue ?), observation arrêtée" % lieu)
			break
		if i % 3 != 0:
			continue
		for a in acteurs:
			if not is_instance_valid(a) or not a.is_inside_tree() or not a.is_visible_in_tree():
				continue
			var p: Vector3 = a.global_position
			if p.distance_to(depart[a]) > 0.5:
				bougent[a] = true
			# Seuls ceux qui se déplacent : un lieu immobile (enclume, poteau…) porte son propre socle.
			if not bougent.has(a):
				continue
			q.transform = Transform3D(Basis(), p + Vector3(0, 0.8, 0))
			mesures += 1
			for r in espace.intersect_shape(q, 8):
				var c = r.collider
				if not (c is StaticBody3D) or a.is_ancestor_of(c) or c == a:
					continue
				var cle := "%s|%s" % [_nom(a), str(c.name)]
				if not dedans.has(cle):
					dedans[cle] = "%s dans %s (%s) en %s" % [_nom(a), str(c.name), str(c.get_parent().name) if c.get_parent() else "", str(p.round())]
	Engine.time_scale = 1.0
	h.bloque = false
	_ecrire("E-4 : %s : %d mesures, %d acteurs ont bougé" % [lieu, mesures, bougent.size()])
	for k in dedans:
		_ecrire("E-4 :   " + str(dedans[k]))
	verifier("E-4 : %s : des PNJ, rondes ou bêtes se déplacent" % lieu, bougent.size() > 0, "%d" % bougent.size())
	verifier("E-4 : %s : aucun ne passe à travers le décor" % lieu, dedans.is_empty(), "%d cas" % dedans.size())
	# Une capture près du plus mobile, pour voir.
	for a in bougent:
		if is_instance_valid(a) and a.is_inside_tree():
			h.global_position = a.global_position + Vector3(0, 0.6, 4.0)
			break
	await _attendre(40)
	await _capture("e4_" + lieu.to_lower().replace(" ", "_"))


func _fin() -> void:
	_ecrire("%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for x in echecs:
		_ecrire("  ÉCHEC : " + x)
	print("%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
