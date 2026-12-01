extends SceneTree
## Essais en jeu E-18 (contact = combat, P-89), E-19 (détection par espèce, P-90) et E-22 (touche « Marcher », P-91),
## joués par l'IA dans le vrai jeu : zone sauvage « Hautes herbes » de l'étage 7 (sangliers, loups, ours).
## Lancer (fenêtre) : godot --path . -s tests/essai_combats.gd -- <dossier de sortie>
## Écrit journal.txt et des captures dans le dossier. Code de sortie 1 si un essai échoue.
## Ne touche ni à la sauvegarde ni aux options : Partie.sans_sauvegarde, emplacement 9, vsync coupée EN MÉMOIRE.

const ZONE := "res://scenes/zones/sauvage/etage_7_hautes_herbes.tscn"

var P
var sortie := "user://essai_combats/"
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
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	P.mode_solo = "seul"
	P.equipe = ["kael"]
	load("res://scripts/systeme/voies.gd").etat("kael").niveau = 20
	P.etat_heros("kael").creature = load("res://scripts/creatures/creature.gd").nouvelle("renard_roux")
	P.drapeaux["pacte_fait"] = true
	P.sans_rencontres = true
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


func _sans_vsync() -> void:
	if DisplayServer.get_name() != "headless" and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 60


func _attendre(images: int) -> void:
	for i in images:
		_sans_vsync()
		await process_frame


func _capture(nom: String) -> void:
	await _attendre(3)
	if DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(sortie + nom + ".png")
	_ecrire("Capture " + nom + ".png")


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("heros") as CharacterBody3D


func _tous(n: Node, l: Array) -> Array:
	l.append(n)
	for c in n.get_children():
		_tous(c, l)
	return l


func _derouler() -> void:
	_sans_vsync()
	_ecrire("Essais E-18, E-19, E-22 : %s, fenêtre au premier plan : %s" % [Time.get_datetime_string_from_system(), str(DisplayServer.window_is_focused())])
	P.aller(self, ZONE, "")
	var t := 0
	while (_heros() == null or current_scene == null) and t < 1200:
		await _attendre(1)
		t += 1
	await _attendre(60)
	var h := _heros()
	if h == null:
		verifier("La zone Hautes herbes se charge", false)
		return _fin()
	_ecrire("Zone chargée : %s" % current_scene.scene_file_path)
	await _essai_marcher(h)
	await _essai_detection(h)
	await _essai_contact(h)
	_fin()


## E-22 : la touche « Marcher » (Maj) fait marcher le héros, l'animation suit.
func _essai_marcher(h: CharacterBody3D) -> void:
	var C = load("res://scripts/systeme/controles.gd")
	_ecrire("E-22 : touche « Marcher » affichée « %s »" % C.texte_touches("marcher"))
	verifier("E-22 : l'action Marcher a sa touche (Maj)", C.texte_touches("marcher") != "")
	h.global_position += Vector3(0, 0.5, 0)
	h.regarder_vers(Vector3(1, 0, 0))
	Input.action_press("haut")
	await _attendre(40)
	var v_course := Vector2(h.velocity.x, h.velocity.z).length()
	Input.action_press("marcher")
	await _attendre(40)
	var v_marche := Vector2(h.velocity.x, h.velocity.z).length()
	var anim := str(h.animations.current_animation) if h.animations else "?"
	await _capture("e22_marche")
	Input.action_release("marcher")
	Input.action_release("haut")
	await _attendre(20)
	verifier("E-22 : sans Maj le héros court", v_course > 4.5, "%.2f m/s" % v_course)
	verifier("E-22 : Maj maintenue, il marche à 2 m/s", absf(v_marche - 2.0) < 0.1, "%.2f m/s, animation %s" % [v_marche, anim])


## E-19 : une bête de dos ne voit rien ; en marchant on l'approche plus près qu'en courant ; de face elle voit loin.
func _essai_detection(h: CharacterBody3D) -> void:
	var betes := _tous(current_scene, []).filter(func(n): return n.get_script() == load("res://scripts/monde/faune.gd") and n.get("temperament") == "predateur")
	_ecrire("E-19 : %d prédateurs dans la zone : %s" % [betes.size(), ", ".join(betes.map(func(b): return str(b.get("espece"))))])
	if betes.is_empty():
		verifier("E-19 : un prédateur dans la zone", false)
		return
	var b: Node3D = betes[0]
	for x in betes:
		if x.get("espece") == "sanglier":
			b = x
	var r: Dictionary = b.get("sens")
	_ecrire("E-19 : bête choisie %s, sens %s" % [b.get("espece"), str(r)])
	# Approche de dos : en marchant, puis en courant ; puis de face, immobile.
	var d_marche: float = await _approche(h, b, -1.0, true)
	var d_course: float = await _approche(h, b, -1.0, false)
	var d_face: float = await _approche(h, b, 1.0, false)
	_ecrire("E-19 : repéré de dos en marchant à %.1f m, de dos en courant à %.1f m, de face à %.1f m" % [d_marche, d_course, d_face])
	var odorat := float(r.odorat)
	var ouie := float(r.ouie)
	verifier("E-19 : de dos en marchant, repéré seulement de près (odorat %.1f m / ouïe en marchant %.1f m)" % [odorat, ouie / 2.0],
		d_marche <= maxf(odorat, ouie / 2.0) + 0.6, "%.1f m" % d_marche)
	verifier("E-19 : de dos en courant, repéré à l'ouïe (%.1f m)" % ouie, d_course <= maxf(ouie, odorat) + 0.6 and d_course >= minf(ouie, maxf(odorat, ouie)) - 1.0, "%.1f m" % d_course)
	verifier("E-19 : de face, repéré à la vue (%.1f m, au moins 7,5 m)" % float(r.vue), d_face >= 7.0, "%.1f m" % d_face)
	verifier("E-19 : de dos on s'approche plus près en marchant qu'en courant", d_marche < d_course, "%.1f < %.1f" % [d_marche, d_course])


## Pose le héros à 14 m de la bête (sens = -1 : derrière elle, 1 : devant), puis le fait avancer vers elle
## (en marchant ou en courant) jusqu'à ce qu'elle le repère. Rend la distance de repérage.
func _approche(h: CharacterBody3D, b: Node3D, sens: float, marche: bool) -> float:
	b.set("_lance", false)
	b.set("_alerte", 0.0)
	b.set("_pause", 999.0)
	b.set("_fuite", 0.0)
	await _attendre(30)
	var regard := b.global_transform.basis.z
	regard.y = 0.0
	regard = regard.normalized()
	var depart := b.global_position + regard * sens * 14.0
	h.global_position = depart + Vector3(0, 0.6, 0)
	h.velocity = Vector3.ZERO
	await _attendre(20)
	b.set("_alerte", 0.0)
	var vers := b.global_position - h.global_position
	h.regarder_vers(vers)
	if marche:
		Input.action_press("marcher")
	Input.action_press("haut")
	var d := 99.0
	for i in 600:
		await _attendre(1)
		var e := b.global_position - h.global_position
		e.y = 0.0
		d = e.length()
		if float(b.get("_alerte")) > 0.0 or d < 1.0:
			break
	Input.action_release("haut")
	Input.action_release("marcher")
	await _capture("e19_%s_%s" % ["face" if sens > 0 else "dos", "marche" if marche else "course"])
	# On s'éloigne, la bête oublie.
	h.global_position = b.global_position + Vector3(25, 0.6, 25)
	await _attendre(150)
	return d


## E-18 : contact avec un ennemi de la carte pendant le répit : pas de combat ; à la fin du répit : combat.
func _essai_contact(h: CharacterBody3D) -> void:
	var ennemis := _tous(current_scene, []).filter(func(n): return n is Node3D and n.has_meta("id_ennemi") and n.get_script() == null \
		and n.get_children().any(func(c): return c is Area3D))
	_ecrire("E-18 : %d ennemis de la carte : %s" % [ennemis.size(), ", ".join(ennemis.map(func(n): return str(n.get_meta("id_ennemi"))))])
	if ennemis.is_empty():
		verifier("E-18 : un ennemi de la carte dans la zone", false)
		return
	var e: Node3D = ennemis[0]
	var id := str(e.get_meta("id_ennemi"))
	P.sans_rencontres = false
	P.combat_ennemi = ""
	P.repit_jusqu = Time.get_ticks_msec() + 4000
	var ronde = e.get_meta("ronde") if e.has_meta("ronde") else null
	if ronde:
		ronde.pause()
	h.global_position = e.global_position + Vector3(0, 0.6, 0)
	await _attendre(60)
	verifier("E-18 : au contact pendant le répit, pas encore de combat", P.combat_ennemi == "", P.combat_ennemi)
	await _capture("e18_contact_repit")
	var t0 := Time.get_ticks_msec()
	while P.combat_ennemi == "" and Time.get_ticks_msec() - t0 < 8000:
		h.global_position = e.global_position + Vector3(0, 0.6, 0)
		await _attendre(1)
	verifier("E-18 : fin du répit, toujours au contact : le combat part", P.combat_ennemi == id, "%s, %.1f s après le contact" % [P.combat_ennemi, (Time.get_ticks_msec() - t0) / 1000.0 + 1.0])
	var t := 0
	while (current_scene == null or not current_scene.scene_file_path.contains("arene")) and t < 900:
		await _attendre(1)
		t += 1
	await _attendre(120)
	verifier("E-18 : l'arène s'ouvre", current_scene != null and current_scene.scene_file_path.contains("arene"), str(current_scene.scene_file_path if current_scene else ""))
	await _capture("e18_arene")


func _fin() -> void:
	_ecrire("%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for x in echecs:
		_ecrire("  ÉCHEC : " + x)
	print("%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
