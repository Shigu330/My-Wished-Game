extends SceneTree
## Essai en jeu E-8 (P-58, P-59), joué par l'IA dans le vrai jeu sur la Route marchande de l'étage 1 :
## la caméra tourne avec A et E (touches physiques Q et E du clavier), clic droit maintenu + souris (gauche,
## droite, haut, bas), molette ; axes inversés et sensibilité souris (réglés en mémoire comme le fait
## Options) ; puis la niche aux ronces de la route sans la créature qui l'ouvre : le coffre ne s'ouvre pas.
## On mesure à chaque image : la caméra reste à la même distance du héros et tourne sans à-coup.
## Lancer (fenêtre ou xvfb) : godot --path . -s tests/essai_camera.gd -- <dossier de sortie>
## Écrit journal.txt et des captures dans le dossier. Code de sortie 1 si un essai échoue.
## Ne touche ni à la sauvegarde ni aux options : Partie.sans_sauvegarde, emplacement 9, options en mémoire.

const ROUTE := "res://scenes/zones/route.tscn"

var P
var Options
var Cam
var sortie := "user://essai_camera/"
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
	Cam = load("res://scripts/joueur/camera_suivi.gd")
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
	# Rien ne doit traverser le corps du héros sur une capture.
	var h := _heros()
	var colles: PackedStringArray = []
	for n in current_scene.find_children("*", "Node3D", true, false):
		var sc = n.get_script()
		if n != h and sc and str(sc.resource_path).ends_with("faune.gd"):
			var d: Vector3 = n.global_position - h.global_position
			d.y = 0.0
			if d.length() < 1.0:
				colles.append("%s à %.2f m" % [n.name, d.length()])
	verifier("Capture %s : aucune bête dans le corps du héros" % nom, colles.is_empty(), ", ".join(colles))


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
	_ecrire("Essai E-8 : %s" % Time.get_datetime_string_from_system())
	if not await _aller(ROUTE):
		verifier("La Route se charge", false)
		return _fin()
	# Les rencontres sont coupées pour l'essai : on fige aussi les bêtes de la carte, sinon l'une
	# d'elles vient se coller au héros immobile (dans le jeu, ce contact lance le combat).
	var figees := 0
	for n in current_scene.find_children("*", "Node3D", true, false):
		var sc = n.get_script()
		if (sc and str(sc.resource_path).ends_with("faune.gd")) or n.has_meta("id_ennemi"):
			if n.has_meta("ronde") and n.get_meta("ronde") is Tween:
				(n.get_meta("ronde") as Tween).kill()
			n.process_mode = Node.PROCESS_MODE_DISABLED
			figees += 1
	_ecrire("Bêtes et ennemis figés pour l'essai : %d" % figees)
	await _essai_touches()
	await _essai_souris()
	await _essai_molette()
	await _essai_inversion()
	await _essai_niche()
	_fin()


func _cam() -> Camera3D:
	return root.get_camera_3d()


## Direction du regard de la caméra, à plat.
func _regard() -> Vector3:
	var f := -_cam().global_transform.basis.z
	f.y = 0.0
	return f.normalized()


## Angle signé (degrés) du regard entre deux directions : positif = vers la droite (vu de dessus).
func _virage(avant: Vector3, apres: Vector3) -> float:
	return -rad_to_deg(atan2(avant.cross(apres).y, avant.dot(apres)))


func _touche(code: Key, appui: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = appui
	Input.parse_input_event(e)


## Tient une touche « s » secondes en mesurant à chaque image la distance caméra-héros et le pas de rotation.
## Tient la touche pendant s secondes de temps de jeu (somme des delta) : le rendu lent du
## cloud (5 à 8 images/s) ne change pas la mesure. pas_max est le plus grand virage d'une image
## rapporté à sa durée (°/s) : sans à-coup, il ne dépasse pas la vitesse de rotation réglée.
func _tenir(code: Key, s: float) -> Dictionary:
	var h := _heros()
	var mes := {"d_min": 99.0, "d_max": 0.0, "pas_max": 0.0, "duree": 0.0}
	var avant := _regard()
	_touche(code, true)
	var prec := avant
	var t0 := Time.get_ticks_msec()
	while mes.duree < s and Time.get_ticks_msec() - t0 < 20000:
		await _attendre(1)
		var dt := root.get_process_delta_time()
		mes.duree += dt
		var d := _cam().global_position.distance_to(h.global_position)
		mes.d_min = minf(mes.d_min, d)
		mes.d_max = maxf(mes.d_max, d)
		var r := _regard()
		if dt > 0.0:
			mes.pas_max = maxf(mes.pas_max, absf(_virage(prec, r)) / dt)
		prec = r
	_touche(code, false)
	await _attendre(10)
	mes.virage = _virage(avant, _regard())
	return mes


## A (Q physique) et E : tourner la vue à gauche et à droite.
func _essai_touches() -> void:
	await _capture("e8_avant")
	var droite := await _tenir(KEY_E, 0.6)
	# Vitesse réglée : VITESSE_ROTATION rad/s × sensibilité.
	var vitesse := rad_to_deg(2.0 * Options.sensibilite())
	_ecrire("E-8 : E tenu %.2f s : virage %+.0f°, distance %.2f à %.2f m, pas max %.0f°/s (réglée %.0f°/s)" % [droite.duree, droite.virage, droite.d_min, droite.d_max, droite.pas_max, vitesse])
	verifier("E-8 : E tourne la vue vers la droite", droite.virage > 20.0, "%+.0f°" % droite.virage)
	verifier("E-8 : en tournant, la caméra reste à la même distance du héros", droite.d_max - droite.d_min < 0.3, "%.2f à %.2f m" % [droite.d_min, droite.d_max])
	verifier("E-8 : sans à-coup (aucune image ne tourne plus vite que la vitesse réglée)", droite.pas_max < vitesse * 1.25, "%.0f°/s pour %.0f°/s" % [droite.pas_max, vitesse])
	await _capture("e8_apres_E")
	var gauche := await _tenir(KEY_Q, 0.6)
	_ecrire("E-8 : A (Q physique) tenu %.2f s : virage %+.0f°" % [gauche.duree, gauche.virage])
	verifier("E-8 : A tourne la vue vers la gauche", gauche.virage < -20.0, "%+.0f°" % gauche.virage)


func _souris_bouton(bouton: MouseButton, appui: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = bouton
	e.pressed = appui
	e.button_mask = MOUSE_BUTTON_MASK_RIGHT if (bouton == MOUSE_BUTTON_RIGHT and appui) else 0
	e.position = Vector2(640, 360)
	e.global_position = e.position
	Input.parse_input_event(e)


func _souris_mouvement(rel: Vector2, n: int) -> void:
	for i in n:
		var e := InputEventMouseMotion.new()
		e.relative = rel
		e.button_mask = MOUSE_BUTTON_MASK_RIGHT
		e.position = Vector2(640, 360)
		e.global_position = e.position
		Input.parse_input_event(e)
		await _attendre(1)


## Clic droit maintenu + souris : droite = regarder à droite, haut = vers l'horizon ; sans curseur.
func _essai_souris() -> void:
	var avant := _regard()
	var incl0: float = Cam.inclinaison
	_souris_bouton(MOUSE_BUTTON_RIGHT, true)
	await _attendre(3)
	if DisplayServer.get_name() != "headless":
		verifier("E-8 : clic droit maintenu : le curseur disparaît", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, str(Input.mouse_mode))
	await _souris_mouvement(Vector2(12, 0), 10)
	var v1 := _virage(avant, _regard())
	verifier("E-8 : souris vers la droite : la vue tourne à droite", v1 > 10.0, "%+.0f°" % v1)
	avant = _regard()
	await _souris_mouvement(Vector2(-12, 0), 10)
	var v2 := _virage(avant, _regard())
	verifier("E-8 : souris vers la gauche : la vue tourne à gauche", v2 < -10.0, "%+.0f°" % v2)
	await _souris_mouvement(Vector2(0, -6), 10)
	verifier("E-8 : souris vers le haut : la vue descend vers l'horizon", Cam.inclinaison < incl0 - 5.0, "%.0f° → %.0f°" % [incl0, Cam.inclinaison])
	await _attendre(20)
	await _capture("e8_souris_horizon")
	var incl1: float = Cam.inclinaison
	await _souris_mouvement(Vector2(0, 6), 10)
	verifier("E-8 : souris vers le bas : la vue remonte (de plus haut)", Cam.inclinaison > incl1 + 5.0, "%.0f° → %.0f°" % [incl1, Cam.inclinaison])
	_souris_bouton(MOUSE_BUTTON_RIGHT, false)
	await _attendre(3)
	verifier("E-8 : clic droit relâché : le curseur revient", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, str(Input.mouse_mode))


func _essai_molette() -> void:
	var h := _heros()
	await _attendre(30)
	var d0 := _cam().global_position.distance_to(h.global_position)
	for i in 5:
		_souris_bouton(MOUSE_BUTTON_WHEEL_UP, true)
		_souris_bouton(MOUSE_BUTTON_WHEEL_UP, false)
		await _attendre(2)
	await _attendre(60)
	var d1 := _cam().global_position.distance_to(h.global_position)
	verifier("E-8 : molette vers l'avant : la caméra se rapproche", d1 < d0 - 0.5, "%.1f → %.1f m" % [d0, d1])
	await _capture("e8_molette_pres")
	for i in 10:
		_souris_bouton(MOUSE_BUTTON_WHEEL_DOWN, true)
		_souris_bouton(MOUSE_BUTTON_WHEEL_DOWN, false)
		await _attendre(2)
	await _attendre(60)
	var d2 := _cam().global_position.distance_to(h.global_position)
	verifier("E-8 : molette vers soi : elle s'éloigne", d2 > d1 + 1.0, "%.1f → %.1f m" % [d1, d2])


## Options : inverser les axes, sensibilité souris (en mémoire, comme la case et le curseur d'Options).
func _essai_inversion() -> void:
	Options._valeurs["inverser_camera_x"] = true
	Options._valeurs["inverser_camera_y"] = true
	var avant := _regard()
	var incl0: float = Cam.inclinaison
	_souris_bouton(MOUSE_BUTTON_RIGHT, true)
	await _souris_mouvement(Vector2(12, 0), 10)
	var v := _virage(avant, _regard())
	await _souris_mouvement(Vector2(0, -6), 6)
	_souris_bouton(MOUSE_BUTTON_RIGHT, false)
	verifier("E-8 : axe horizontal inversé : souris à droite = vue à gauche", v < -10.0, "%+.0f°" % v)
	verifier("E-8 : axe vertical inversé : souris en haut = vue de plus haut", Cam.inclinaison > incl0, "%.0f° → %.0f°" % [incl0, Cam.inclinaison])
	var e := await _tenir(KEY_E, 0.4)
	verifier("E-8 : axe horizontal inversé : E tourne aussi la vue à gauche", e.virage < -10.0, "%+.0f°" % e.virage)
	Options._valeurs["inverser_camera_x"] = false
	Options._valeurs["inverser_camera_y"] = false
	# Sensibilité souris : 50 % puis 200 %, même geste.
	var virages := []
	for s in [50, 200]:
		Options._valeurs["sensibilite_souris"] = s
		avant = _regard()
		_souris_bouton(MOUSE_BUTTON_RIGHT, true)
		await _souris_mouvement(Vector2(8, 0), 5)
		_souris_bouton(MOUSE_BUTTON_RIGHT, false)
		virages.append(_virage(avant, _regard()))
	Options._valeurs["sensibilite_souris"] = 100
	verifier("E-8 : sensibilité souris : 200 % tourne bien plus que 50 %", virages[1] > virages[0] * 2.5, "%+.1f° contre %+.1f°" % [virages[1], virages[0]])


## La niche aux ronces de la route, sans créature qui parle la Flore : le coffre reste fermé.
func _essai_niche() -> void:
	var zone := _zone(ROUTE)
	var coffre: Node3D = null
	for n in zone.find_children("*", "StaticBody3D", true, false):
		if str(n.get_meta("coffre", "")) == "terrain_ronces_route":
			coffre = n
	verifier("E-8 : la niche aux ronces de la route a son coffre", coffre != null)
	if coffre == null:
		return
	var devant: Vector3 = coffre.global_position + coffre.global_transform.basis.z * 4.0
	await _poser(devant)
	await _marcher_vers(coffre.global_position, 4.0, func(): return _invite() != "")
	await _attendre(10)
	_ecrire("E-8 : devant la niche, invite « %s »" % _invite())
	verifier("E-8 : devant la niche, on peut examiner les ronces, pas ouvrir le coffre", _invite() != "" and not _invite().begins_with("Ouvrir"), _invite())
	await _capture("e8_niche_ronces")
	var lues := await _parler()
	_ecrire("E-8 : examen : %s" % str(lues))
	await _marcher_vers(coffre.global_position, 2.0)
	verifier("E-8 : les ronces arrêtent le héros devant la niche", _heros().global_position.distance_to(coffre.global_position) > 1.0, "%.1f m" % _heros().global_position.distance_to(coffre.global_position))
	verifier("E-8 : sans la créature qui parle la Flore, aucune invite « Ouvrir » au coffre", not _invite().begins_with("Ouvrir"), _invite())
	await _action("interagir")
	await _secondes(1.0)
	await _finir_dialogues()
	verifier("E-8 : le coffre de la niche ne s'ouvre pas", not P.drapeaux.get("coffre_terrain_ronces_route", false))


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
