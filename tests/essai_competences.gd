extends SceneTree
## Essai en jeu E-15 (compétences des créatures, P-79 lot 1), joué par l'IA dans le vrai jeu au hameau : menu
## Équipe ouvert avec sa touche, carte de la créature, onglet Compétences ; on lit les actives, le répertoire
## et la liste de l'espèce, on renvoie une active au répertoire (clic droit), on la remet (clic), et avec
## 6 actives on fait l'échange. Posés directement : Kael et sa créature (renard roux niveau 20, telle qu'une
## bête capturée à ce niveau : Creature.nouvelle). Pas joués ici : la fenêtre « oublier quelle compétence ? »
## d'une montée de niveau en fin de combat et la capture elle-même (tests/test_competences_creatures.gd).
## Lancer (fenêtre ou xvfb) : godot --path . -s tests/essai_competences.gd -- <dossier de sortie>
## Écrit journal.txt et des captures dans le dossier. Code de sortie 1 si un essai échoue.
## Ne touche ni à la sauvegarde ni aux options : Partie.sans_sauvegarde, emplacement 9, options en mémoire.

const SOUCHEBRUNE := "res://scenes/zones/souchebrune.tscn"
const NIVEAU := 20

var P
var C
var Options
var sortie := "user://essai_competences/"
var journal: FileAccess
var debut := 0
var echecs: PackedStringArray = []
var ok := 0
var etat: Dictionary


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
	C = load("res://scripts/creatures/creature.gd")
	load("res://scripts/systeme/voies.gd").etat("kael").niveau = 20
	etat = C.nouvelle("renard_roux", NIVEAU)
	P.etat_heros("kael").creature = etat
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
	_ecrire("Essai E-15 : %s" % Time.get_datetime_string_from_system())
	if not await _aller(SOUCHEBRUNE):
		verifier("Souchebrune se charge", false)
		return _fin()
	var m = await _ouvrir_menu()
	verifier("La touche Équipe ouvre le menu", m != null)
	if m:
		await _essai(m)
		await _action("ui_cancel")
		await _attendre(20)
	_fin()


func _boutons_comp(m) -> Dictionary:
	# Dans l'ordre de l'écran : les actives, puis (après le titre RÉPERTOIRE) le répertoire, puis la liste.
	var r := {"actives": [], "repertoire": [], "liste": [], "titres": []}
	var partie := "actives"
	for x in m._contenu.find_children("*", "", true, false):
		if x is Label:
			var t := str(x.text)
			if t.begins_with("RÉPERTOIRE"):
				partie = "repertoire"
				r.titres.append(t)
			elif t.begins_with("LISTE DE L'ESPÈCE"):
				partie = "liste"
				r.titres.append(t)
		elif x is Button and (x.has_meta("cle") and str(x.get_meta("cle")).begins_with("comp_") or partie == "liste"):
			if partie == "liste" and not x.text.begins_with("Niv. ") and not _texte(x).begins_with("Niv. "):
				continue
			r[partie].append(x)
	return r


func _texte(b: Control) -> String:
	if b is Button and str(b.text) != "":
		return str(b.text)
	var ls: Array = b.find_children("*", "Label", true, false)
	return " ".join(ls.map(func(l): return str(l.text)))


func _essai(m) -> void:
	# La carte de la créature, puis l'onglet Compétences.
	var carte: Button = null
	for b in m._liste.find_children("*", "Button", true, false):
		if b.has_meta("cle") and str(b.get_meta("cle")) == "creature_kael":
			carte = b
	verifier("E-15 : la créature a sa carte sous Kael", carte != null)
	if carte == null:
		return
	await _cliquer(carte)
	await _attendre(10)
	await _onglet(m, "Compétences")
	var r := _boutons_comp(m)
	var liste: Array = C.liste_apprentissage("renard_roux")
	var attendues: Array = liste.filter(func(x): return int(x[0]) <= NIVEAU).map(func(x): return str(x[1]))
	var futures: Array = liste.filter(func(x): return int(x[0]) > NIVEAU).map(func(x): return str(x[1]))
	var rep: Array = C.repertoire(etat)
	_ecrire("E-15 : liste de l'espèce %s ; connues %s ; actives %s" % [str(liste), str(rep), str(etat.competences)])
	verifier("E-15 : la créature connaît sa liste jusqu'à son niveau (%d)" % NIVEAU, attendues.all(func(x): return x in rep) and futures.all(func(x): return not x in rep), "%d connues, %d à venir" % [attendues.size(), futures.size()])
	verifier("E-15 : le répertoire et la liste de l'espèce s'affichent", r.titres.size() == 2, str(r.titres))
	var textes: Array = r.liste.map(func(b): return _texte(b))
	var bonnes := 0
	for k in liste.size():
		if k < textes.size() and str(textes[k]).begins_with("Niv. %d" % int(liste[k][0])) and (str(textes[k]).contains("connue") == (int(liste[k][0]) <= NIVEAU)):
			bonnes += 1
	verifier("E-15 : la liste de l'espèce donne chaque niveau, « connue » jusqu'au niveau %d" % NIVEAU, bonnes == liste.size() and liste.size() > 0, "%d / %d : %s" % [bonnes, liste.size(), str(textes)])
	verifier("E-15 : les actives affichées sont celles de la créature", r.actives.map(func(b): return str(b.get_meta("cle")).trim_prefix("comp_")) == etat.competences.filter(func(x): return x != "defendre"), "%s / %s" % [str(r.actives.map(func(b): return str(b.get_meta("cle")))), str(etat.competences)])
	await _capture("e15_competences")
	if r.actives.size() < 2:
		verifier("E-15 : au moins deux actives pour l'essai", false)
		return
	# Clic droit sur une active : elle retourne au répertoire.
	var cid := str(r.actives[-1].get_meta("cle")).trim_prefix("comp_")
	await _cliquer(r.actives[-1], MOUSE_BUTTON_RIGHT)
	await _attendre(10)
	r = _boutons_comp(m)
	verifier("E-15 : clic droit : l'active retourne au répertoire", not cid in etat.competences and cid in C.repertoire(etat) and r.repertoire.any(func(b): return str(b.get_meta("cle")) == "comp_" + cid), "%s ; actives %s" % [cid, str(etat.competences)])
	await _capture("e15_renvoyee")
	# Clic sur elle dans le répertoire : elle redevient active.
	var dans_rep: Array = r.repertoire.filter(func(b): return str(b.get_meta("cle")) == "comp_" + cid)
	if not dans_rep.is_empty():
		await _cliquer(dans_rep[0])
		await _attendre(10)
		verifier("E-15 : clic dans le répertoire : elle redevient active", cid in etat.competences, str(etat.competences))
	# Six actives : une compétence du répertoire prend la place d'une active choisie.
	var maxi := int(C.reglages().get("max_competences", 6))
	r = _boutons_comp(m)
	var garde := 0
	while etat.competences.size() < maxi and not r.repertoire.is_empty() and garde < 8:
		await _cliquer(r.repertoire[0])
		await _attendre(8)
		r = _boutons_comp(m)
		garde += 1
	_ecrire("E-15 : actives %d / %d, répertoire %d" % [etat.competences.size(), maxi, r.repertoire.size()])
	if etat.competences.size() >= maxi and not r.repertoire.is_empty():
		var neuve := str(r.repertoire[0].get_meta("cle")).trim_prefix("comp_")
		await _cliquer(r.repertoire[0])
		await _attendre(8)
		await _attendre(4)
		var f = root.gui_get_focus_owner()
		var premiere := "comp_" + str(etat.competences[0])
		verifier("E-15 : 6 actives : elle attend sa place, la consigne reste affichée et le curseur va sur la première active", str(m._echange) == neuve and str(m._detail.text).contains("attend sa place") and f != null and f.has_meta("cle") and str(f.get_meta("cle")) == premiere,
			"%s ; curseur %s ; « %s »" % [str(m._echange), str(f.get_meta("cle")) if f and f.has_meta("cle") else "?", m._detail.get_parsed_text().left(120)])
		if DisplayServer.get_name() != "headless" and f is Control:
			# La zone visible est celle du ScrollContainer qui porte la liste (la liste est dans une gouttière depuis le 02/12).
			var sc_vue: Node = m._contenu.get_parent()
			while sc_vue and not sc_vue is ScrollContainer:
				sc_vue = sc_vue.get_parent()
			var vue: Rect2 = (sc_vue as Control).get_global_rect() if sc_vue is Control else Rect2()
			verifier("E-15 : la première active est à l'écran (la liste remonte jusqu'à elle)", vue.has_point((f as Control).get_global_rect().get_center()), "%s dans %s" % [str((f as Control).get_global_rect()), str(vue)])
		await _capture("e15_attend_sa_place")
		r = _boutons_comp(m)
		var sortante := str(r.actives[0].get_meta("cle")).trim_prefix("comp_")
		await _cliquer(r.actives[0])
		await _attendre(8)
		verifier("E-15 : choisir l'active qu'elle remplace : échange fait, rien d'oublié", neuve in etat.competences and not sortante in etat.competences and sortante in C.repertoire(etat), "%s ↔ %s ; actives %s" % [neuve, sortante, str(etat.competences)])
		await _capture("e15_echange")
	else:
		_ecrire("E-15 : pas assez de compétences connues pour remplir les %d places : échange non joué" % maxi)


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
