extends SceneTree
## Essai en jeu E-6 (P-30, zones sauvages), joué par l'IA dans le vrai jeu : chaque zone sauvage des
## 7 étages (6 à l'étage 1, 4 aux étages 2 à 7). Dans chacune : les bêtes et groupes de la carte sont de
## l'élément de l'étage ; chaque mur du labyrinthe est plein (trois rayons à travers, à 0,5 et 1,2 m :
## aucun trou) ; le héros marche de son arrivée jusqu'à chaque impasse en suivant les couloirs, et
## chaque impasse a son coffre (« Ouvrir · Coffre ») ; un bord fermé exprès (palissade du Poste, Nid des
## Hauts-Vents) est un mur plein. Une capture de haut par zone, pour voir les modèles qui flottent.
## Les groupes de la carte sont retirés après le relevé de leur élément (sinon, leur contact lance un combat).
## Lancer (fenêtre ou xvfb) : godot --path . -s tests/essai_sauvages.gd -- <dossier de sortie> [etage_1 …]
## Écrit journal.txt et des captures dans le dossier. Code de sortie 1 si un essai échoue.
## Ne touche ni à la sauvegarde ni aux options : Partie.sans_sauvegarde, emplacement 9, options en mémoire.

const ELEMENT_ETAGE := {"etage_1": "flore", "etage_2": "eau", "etage_3": "terre", "etage_4": "feu",
	"etage_5": "vent", "etage_6": "foudre", "etage_7": "faune"}

var P
var Options
var D
var L
var sortie := "user://essai_sauvages/"
var journal: FileAccess
var debut := 0
var echecs: PackedStringArray = []
var ok := 0
var etages_voulus: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	etages_voulus = Array(args.slice(1))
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
	D = load("res://scripts/systeme/donnees.gd")
	D.assurer()
	L = load("res://scripts/monde/labyrinthe.gd")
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
## Marche vers « cible » comme un joueur au clavier : à chaque image, les touches de direction
## sont dosées d'après la caméra du moment (le héros va où la caméra regarde, et celle-ci se
## décale près des murs). « s » : durée en temps de jeu (somme des delta), plafonnée à 60 s réelles.
func _marcher_vers(cible: Vector3, s: float, cond := Callable()) -> void:
	var duree := 0.0
	var t0 := Time.get_ticks_msec()
	while duree < s and Time.get_ticks_msec() - t0 < 60000:
		var h := _heros()
		if h == null:
			break
		var cam := root.get_camera_3d()
		var dir := cible - h.global_position
		dir.y = 0.0
		var x := 0.0
		var y := 0.0
		if cam and dir.length() > 0.05:
			dir = dir.normalized()
			var avant := -cam.global_transform.basis.z
			avant.y = 0.0
			avant = avant.normalized()
			var cote := cam.global_transform.basis.x
			cote.y = 0.0
			cote = cote.normalized()
			x = dir.dot(cote)
			y = dir.dot(avant)
		_doser("droite", x)
		_doser("gauche", -x)
		_doser("haut", y)
		_doser("bas", -y)
		await _attendre(1)
		duree += root.get_process_delta_time()
		if cond.is_valid() and cond.call():
			break
	for a in ["droite", "gauche", "haut", "bas"]:
		Input.action_release(a)
	await _attendre(5)


func _doser(action: String, force: float) -> void:
	if force > 0.05:
		Input.action_press(action, clampf(force, 0.0, 1.0))
	else:
		Input.action_release(action)


func _poser(p: Vector3) -> void:
	var h := _heros()
	h.global_position = p + Vector3(0, 0.6, 0)
	h.velocity = Vector3.ZERO
	await _attendre(15)


func _invite() -> String:
	var hud = _hud()
	return str(hud._action_texte.text) if hud and hud._action.visible else ""


func _derouler() -> void:
	_ecrire("Essai E-6 : %s" % Time.get_datetime_string_from_system())
	var zones: Dictionary = D.table("zones_sauvages", "zones")
	var Et = load("res://scripts/monde/etages.gd")
	var cles: Array = zones.keys()
	cles.sort()
	for cle in cles:
		var id_etage := str(cle).get_slice("/", 0)
		if not etages_voulus.is_empty() and not id_etage in etages_voulus:
			continue
		var id_t := str(cle).get_slice("/", 1)
		var scene := ""
		for x in Et.troncons(id_etage):
			if x.id == id_t:
				scene = str(x.scene)
		if scene == "" or not await _aller(scene):
			verifier("%s se charge" % cle, false)
			continue
		await _essai_zone(str(cle), scene, id_etage)
	_fin()


func _essai_zone(cle: String, scene: String, id_etage: String) -> void:
	var z := _zone(scene)
	if z == null or z.plan.is_empty():
		verifier("%s : zone sauvage construite" % cle, false)
		return
	var nom := str(z.def.get("nom", cle))
	var el := str(ELEMENT_ETAGE.get(id_etage, ""))
	# 1. Les groupes de la carte : de l'élément de l'étage. Puis on les retire (pas de combat en marchant).
	var hors: PackedStringArray = []
	var nb_groupes := 0
	for n in z.find_children("*", "Node3D", true, false):
		if not n.has_meta("groupe"):
			continue
		nb_groupes += 1
		var g: Dictionary = D.entree("groupes", "groupes", str(n.get_meta("groupe")))
		for e in g.get("ennemis", []):
			var a := str(e.get("animal", "")) if e is Dictionary else ""
			if a != "" and str(D.entree("animaux", "animaux", a).get("affinite", "")) != el:
				hors.append("%s (%s)" % [a, n.get_meta("groupe")])
		# Comme le jeu : on arrête la ronde avant de retirer l'ennemi.
		if n.has_meta("ronde") and n.get_meta("ronde") is Tween:
			(n.get_meta("ronde") as Tween).kill()
		n.queue_free()
	for n in z.find_children("*", "Node3D", true, false):
		var s = n.get_script()
		if s and str(s.resource_path).ends_with("faune.gd") and n.get("espece") != null:
			var a := str(n.get("espece"))
			if a != "" and D.entree("animaux", "animaux", a).has("affinite") and str(D.entree("animaux", "animaux", a).affinite) != el:
				hors.append(a)
	verifier("E-6 : %s (%s) : seulement des bêtes %s (%d groupes)" % [nom, cle, el, nb_groupes], hors.is_empty(), ", ".join(hors))
	await _attendre(5)
	# 2. Les murs : pleins, sans trou (3 rayons à travers chaque mur, à deux hauteurs).
	var espace := z.get_world_3d().direct_space_state
	var trous: PackedStringArray = []
	for e in z.plan.fermes:
		var a: Vector3 = z.to_global(z.centre_cellule(e[0]))
		var b: Vector3 = z.to_global(z.centre_cellule(e[1]))
		var lat := (b - a).cross(Vector3.UP).normalized()
		for dec in [-0.35, 0.0, 0.35]:
			for haut in [0.5, 1.2]:
				var o: Vector3 = lat * dec * z.cote_cellule + Vector3(0, haut, 0)
				var q := PhysicsRayQueryParameters3D.create(a + o, b + o)
				q.exclude = [_heros().get_rid()]
				if espace.intersect_ray(q).is_empty():
					trous.append("%s-%s (%+.2f, %.1f m)" % [str(e[0]), str(e[1]), dec, haut])
	verifier("E-6 : %s : murs du labyrinthe sans trou (%d murs)" % [nom, z.plan.fermes.size()], trous.is_empty(), ", ".join(trous.slice(0, 6)))
	# Bords fermés exprès : un mur plein sur toute la longueur.
	for cote in z.bords_fermes:
		var demi: float = z.taille_terrain / 2.0
		var fuites := 0
		for k in 9:
			var t: float = -demi + (k + 0.5) * z.taille_terrain / 9.0
			var dedans: Vector3 = {"nord": Vector3(t, 1.0, -demi + 4.0), "sud": Vector3(t, 1.0, demi - 4.0), "ouest": Vector3(-demi + 4.0, 1.0, t), "est": Vector3(demi - 4.0, 1.0, t)}[str(cote)]
			var dehors: Vector3 = {"nord": Vector3(t, 1.0, -demi - 2.0), "sud": Vector3(t, 1.0, demi + 2.0), "ouest": Vector3(-demi - 2.0, 1.0, t), "est": Vector3(demi + 2.0, 1.0, t)}[str(cote)]
			var q := PhysicsRayQueryParameters3D.create(z.to_global(dedans), z.to_global(dehors))
			if espace.intersect_ray(q).is_empty():
				fuites += 1
		verifier("E-6 : %s : le bord %s, fermé exprès, est un mur plein" % [nom, cote], fuites == 0, "%d passages sur 9" % fuites)
	# 3. À pied jusqu'à chaque impasse : son coffre.
	var h := _heros()
	var depart := _cellule(z, h.global_position)
	var coffres := 0
	var sans_coffre: PackedStringArray = []
	var non_atteintes: PackedStringArray = []
	for imp in z.plan.impasses:
		var chemin := _chemin(z.plan, depart, imp)
		for c in chemin.slice(1):
			var cible: Vector3 = z.to_global(z.centre_cellule(c))
			await _marcher_vers(cible, 6.0, func(): return Vector2(_heros().global_position.x - cible.x, _heros().global_position.z - cible.z).length() < 2.0)
		var arrive: bool = _cellule(z, _heros().global_position) == imp
		if not arrive:
			non_atteintes.append(str(imp))
		depart = _cellule(z, _heros().global_position)
		var coffre: Node3D = null
		for n in z.find_children("*", "StaticBody3D", true, false):
			if n.has_meta("coffre") and _cellule(z, n.global_position) == imp:
				coffre = n
		if coffre == null:
			sans_coffre.append(str(imp))
			continue
		await _marcher_vers(coffre.global_position, 4.0, func(): return _invite().begins_with("Ouvrir"))
		if _invite().begins_with("Ouvrir"):
			coffres += 1
	_ecrire("E-6 : %s : %d impasses, %d récompenses prévues, %d coffres ouvrables à pied" % [nom, z.plan.impasses.size(), z.def.get("recompenses", []).size(), coffres])
	verifier("E-6 : %s : on va à pied à chaque impasse" % nom, non_atteintes.is_empty(), ", ".join(non_atteintes))
	verifier("E-6 : %s : chaque impasse a son coffre, qu'on peut ouvrir" % nom, sans_coffre.is_empty() and coffres == z.plan.impasses.size(), "sans coffre : %s ; ouvrables %d / %d" % [", ".join(sans_coffre), coffres, z.plan.impasses.size()])
	# 4. Vue de haut, pour l'œil (modèles qui flottent, trous visibles).
	var cam := root.get_camera_3d()
	if cam and DisplayServer.get_name() != "headless":
		var garde := Camera3D.new()
		z.add_child(garde)
		garde.global_position = z.global_position + Vector3(0, 70, 0.1)
		garde.look_at(z.global_position)
		garde.fov = 50.0
		garde.make_current()
		await _attendre(20)
		await _capture("e6_%s_haut" % cle.replace("/", "_"))
		cam.make_current()
		garde.queue_free()
	await _capture("e6_%s_sol" % cle.replace("/", "_"))


func _cellule(z, p: Vector3) -> Vector2i:
	var l: Vector3 = z.to_local(p)
	var demi: float = z.taille_terrain / 2.0
	return Vector2i(clampi(int(floor((l.x + demi) / z.cote_cellule)), 0, z.plan.n - 1), clampi(int(floor((l.z + demi) / z.cote_cellule)), 0, z.plan.n - 1))


## Plus court chemin de cellule en cellule par les passages ouverts (largeur d'abord).
func _chemin(plan: Dictionary, a: Vector2i, b: Vector2i) -> Array:
	var voisins := {}
	for o in plan.ouverts:
		for k in 2:
			var x: Vector2i = o[k]
			var y: Vector2i = o[1 - k]
			if not voisins.has(x):
				voisins[x] = []
			voisins[x].append(y)
	var prec := {a: a}
	var file: Array = [a]
	while not file.is_empty():
		var c: Vector2i = file.pop_front()
		if c == b:
			break
		for v in voisins.get(c, []):
			if not prec.has(v):
				prec[v] = c
				file.append(v)
	if not prec.has(b):
		return [a]
	var l: Array = [b]
	while l[0] != a:
		l.push_front(prec[l[0]])
	return l


func _fin() -> void:
	_ecrire("%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for x in echecs:
		_ecrire("  ÉCHEC : " + x)
	print("%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
