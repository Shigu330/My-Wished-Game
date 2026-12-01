extends SceneTree
## Essais en jeu E-23 (fil principal, P-72), E-24 (marques de quête, P-78), E-25 (boussole et repères, P-81)
## et E-26 (scènes à écouter, P-82), joués par l'IA dans le vrai jeu : on va dans les zones par Partie.aller,
## on ouvre les menus et on parle aux gens avec les vraies actions (Équipe, Interagir, Échap), et on lit ce
## que montrent l'écran, le HUD et les dialogues. Seule la capture d'une bête est posée directement (un
## combat entier n'est pas l'objet de ces essais).
## Lancer (fenêtre ou xvfb) : godot --path . -s tests/essai_interface.gd -- <dossier de sortie>
## Écrit journal.txt et des captures dans le dossier. Code de sortie 1 si un essai échoue.
## Ne touche ni à la sauvegarde ni aux options : Partie.sans_sauvegarde, emplacement 9, options en mémoire.

const SOUCHEBRUNE := "res://scenes/zones/souchebrune.tscn"
const ETAGE_2 := "res://scenes/etages/etage_2.tscn"

var P
var Q
var F
var R
var Options
var sortie := "user://essai_interface/"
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
	P.equipe = ["aren"]
	P.drapeaux = {"pacte_fait": true}
	P.inventaire = {}
	P.sans_rencontres = true
	load("res://scripts/systeme/donnees.gd").assurer()
	Q = load("res://scripts/systeme/quetes.gd")
	F = load("res://scripts/systeme/principale.gd")
	R = load("res://scripts/interface/reperes.gd")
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
	_ecrire("Essais E-23 à E-26 : %s" % Time.get_datetime_string_from_system())
	if not await _aller(SOUCHEBRUNE):
		verifier("Souchebrune se charge", false)
		return _fin()
	_ecrire("Zone chargée : %s" % current_scene.scene_file_path)
	await _essai_fil_principal_et_marques()
	await _essai_boussole()
	await _essai_scene_palier()
	_fin()


## E-23 et E-24, au hameau.
func _essai_fil_principal_et_marques() -> void:
	# E-23 : le journal, ouvert avec la touche Équipe.
	await _action("equipe")
	await _attendre(20)
	var m = null
	for x in current_scene.get_children():
		if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
			m = x
	verifier("E-23 : la touche Équipe ouvre le menu", m != null)
	if m:
		for b in m.find_children("*", "Button", true, false):
			if (b as Button).text == "Journal":
				b.pressed.emit()
		await _attendre(20)
		var textes: Array = m._contenu.find_children("*", "Label", true, false).map(func(l): return l.text)
		verifier("E-23 : Journal › Quêtes : « FIL PRINCIPAL · 0 / %d » en tête" % F.etapes().size(), textes.size() > 0 and str(textes[0]).begins_with("FIL PRINCIPAL · 0 /"), str(textes.slice(0, 3)))
		verifier("E-23 : l'étape en cours est « Un compagnon de route »", textes.has("Un compagnon de route"))
		await _capture("e23_journal")
		await _action("ui_cancel")
		await _attendre(20)
		verifier("E-23 : Échap ferme le menu", not is_instance_valid(m) or m.is_queued_for_deletion())
	# E-24 : les marques au-dessus des gens.
	var pernelle := _pnj("Pernelle")
	var hulotte := _pnj("Mère Hulotte")
	verifier("E-24 : Pernelle et Mère Hulotte sont au hameau", pernelle != null and hulotte != null)
	if pernelle == null or hulotte == null:
		return
	await _secondes(0.6)
	verifier("E-24 : « ! » doré au-dessus de Pernelle", pernelle._marque.visible and pernelle._marque.text == "!", pernelle._marque.text)
	verifier("E-24 : « … » au-dessus de Mère Hulotte (un mot sur le fil principal)", hulotte._marque.visible and hulotte._marque.text == "…", hulotte._marque.text)
	for nom in ["Tobie", "Maëlle"]:
		var p := _pnj(nom)
		verifier("E-24 : « ! » au-dessus de %s" % nom, p != null and p._marque.text == "!", p._marque.text if p else "absent")
	# E-23 : Mère Hulotte en dit un mot d'abord.
	await _devant(hulotte)
	var h = _hud()
	verifier("E-23 : en bas, une seule invite : « Parler · Mère Hulotte, l'ancienne »", h and h._action.visible and str(h._action_texte.text) == "Parler · Mère Hulotte, l'ancienne", str(h._action_texte.text) if h else "")
	await _capture("e24_marques_hulotte")
	var lues: Array = await _parler()
	var indice: Array = F.etapes()[0].indices["Mère Hulotte"]
	verifier("E-23 : Mère Hulotte dit d'abord son mot sur le compagnon", lues.size() > 0 and lues[0] == indice[0], str(lues.slice(0, 2)))
	# Une bête suit le héros (capture posée directement) : le HUD valide seul et le dit.
	P.bestiaire = {"cerf": {"vu": true, "captures": 1}}
	var toasts := func() -> String:
		return str(h._toasts.find_children("*", "Label", true, false).map(func(t): return t.text))
	var vu: bool = await _jusqua(func(): return toasts.call().contains("Fil principal : Un compagnon de route"))
	verifier("E-23 : notification « Fil principal : Un compagnon de route »", vu, toasts.call())
	verifier("E-23 : elle ne bloque rien (le héros peut bouger)", not _heros().bloque)
	await _capture("e23_notification")
	verifier("E-24 : Mère Hulotte n'a plus de marque", await _jusqua(func(): return not hulotte._marque.visible))
	# E-24 : Pernelle. Son mot sur la besace, puis son service.
	await _devant(pernelle)
	lues = await _parler()
	verifier("E-23 : Pernelle parle maintenant de la besace", lues.size() > 0 and str(lues[0]).contains("besace") or str(lues).contains("besace"), str(lues.slice(0, 2)))
	verifier("E-24 : parler à Pernelle commence sa quête", Q.etat("baies_pernelle") == "en_cours")
	await _jusqua(func(): return pernelle._marque.text == "?")
	verifier("E-24 : « ? » gris au-dessus de Pernelle", pernelle._marque.visible and pernelle._marque.text == "?" and pernelle._marque.modulate.is_equal_approx(Color.html("#9aa3ad")), pernelle._marque.text)
	await _capture("e24_pernelle_en_cours")
	P.inventaire["baie_sureau"] = 3
	var dore: bool = await _jusqua(func(): return pernelle._marque.text == "?" and pernelle._marque.modulate.is_equal_approx(Color.html("#f2c14e")))
	verifier("E-24 : 3 baies au sac : « ? » doré", dore, "%s %s, état %s" % [pernelle._marque.text, pernelle._marque.modulate.to_html(false), pernelle.marque_etat])
	await _capture("e24_pernelle_a_rendre")
	await _parler()
	# Sa boutique s'ouvre après : Échap la ferme.
	await _attendre(20)
	var boutiques: Array = current_scene.find_children("*", "", true, false).filter(func(x): return x.get_script() and str(x.get_script().resource_path).ends_with("boutique.gd"))
	verifier("E-24 : sa boutique s'ouvre ensuite", boutiques.size() == 1)
	await _capture("e24_boutique")
	await _action("ui_cancel")
	await _attendre(20)
	verifier("E-24 : Échap ferme la boutique et rend la main", not paused and boutiques.all(func(b): return not is_instance_valid(b) or b.is_queued_for_deletion()))
	verifier("E-24 : les baies rendues, la quête est finie", Q.finie("baies_pernelle"))
	# Sa quête finie, il ne lui reste que son mot sur l'étape en cours (la besace) : « … », plus de « ? ».
	verifier("E-24 : quête rendue, plus de « ? » : Pernelle n'a plus que son mot sur la besace (« … »)", await _jusqua(func(): return pernelle.marque_etat == "fil" and pernelle._marque.text == "…"), "%s, état %s" % [pernelle._marque.text, pernelle.marque_etat])
	await _capture("e24_pernelle_rendue")
	P.etat_heros("aren")["besace"] = ["baume"]
	var valide: bool = await _jusqua(func(): return F.nb_faites() >= 2, 15.0)
	var hh = _hud()
	verifier("E-23 : la besace réglée, l'étape se valide seule", valide, "étape en cours : %s ; remplie %s ; équipe %s ; besace %s ; pause %s ; HUD actif %s, attente %.2f" % [
		F.courante().get("id", ""), F.remplie(F.courante()), P.equipe_active(), P.etat_heros("aren").get("besace"), paused,
		hh.can_process() if hh else "pas de HUD", float(hh.get("_fil_attente")) if hh else -1.0])
	# Pernelle garde « … » seulement si l'étape en cours parle d'elle (la forge, par exemple).
	var parle: bool = (F.courante().get("indices", {}) as Dictionary).has("Pernelle")
	verifier("E-24 : la marque de Pernelle suit l'étape en cours (%s)" % F.courante().get("id", ""), await _jusqua(func(): return pernelle._marque.visible == parle), "%s, état %s" % [pernelle._marque.text, pernelle.marque_etat])


## E-25 : la boussole par défaut, puis les Options.
func _essai_boussole() -> void:
	var h = _hud()
	var heros := _heros()
	var depart := heros.global_position
	# On fait le tour du hameau : chaque lieu se découvre.
	# Les points d'abord (une zone lointaine peut se décharger pendant le tour).
	var points: Array = []
	for z in h.source.zones_carte():
		if not is_instance_valid(z):
			continue
		for e in z.carte:
			if e is Dictionary and e.get("type", "") in ["lieu", "passage"]:
				if e.has("noeud") and is_instance_valid(e.noeud):
					points.append(e.noeud.global_position)
				elif e.has("pos"):
					points.append(z.global_position + e.pos)
	_ecrire("E-25 : tour du hameau, %d lieux" % points.size())
	for p in points:
		heros.global_position = p + Vector3(0, 0.5, 0)
		await _attendre(18)
	heros.global_position = depart
	await _secondes(0.5)
	var cats: Array = h._reperes.map(func(r): return R.categorie(r))
	verifier("E-25 : la boussole ne montre que des quêtes et des sorties", cats.all(func(c): return c in ["quetes", "sorties"]) and not cats.is_empty(), str(cats))
	await _capture("e25_boussole")
	var pan = load("res://scripts/menu/panneau_options.gd").new()
	var couche := CanvasLayer.new()
	couche.layer = 90
	root.add_child(couche)
	couche.add_child(pan)
	await _attendre(5)
	for c in pan.find_children("*", "CheckButton", true, false):
		if str(c.get_meta("repere", "")) == "boussole|coffres":
			c.button_pressed = true
		if str(c.get_meta("repere", "")) == "carte|habitants":
			c.button_pressed = false
	couche.queue_free()
	var coffres_connus: int = (P.drapeaux.get("lieux_connus", {}) as Dictionary).keys().filter(func(k): return str(k).to_lower().contains("coffre")).size()
	var revenu: bool = await _jusqua(func(): return h._reperes.any(func(r): return R.categorie(r) == "coffres"))
	cats = h._reperes.map(func(r): return R.categorie(r))
	verifier("E-25 : « Coffres » allumé pour la boussole : les coffres y reviennent", revenu, "%s ; %d coffre(s) découvert(s) ; boussole %s" % [str(cats), coffres_connus, str(R.montrees("boussole"))])
	verifier("E-25 : « Habitants » éteint pour la carte", not R.montrees("carte").has("habitants"))
	await _capture("e25_boussole_coffres")
	_ecrire("E-25 : « relancer le jeu → le choix est gardé » n'est pas joué ici (les essais n'écrivent pas options.json) ; Options.changer écrit le fichier hors essai")


## E-26 : au palier de l'étage 2, en Compagnie.
func _essai_scene_palier() -> void:
	P.mode_solo = "compagnie"
	P.equipe = ["aren", "kael"]
	if not await _aller(ETAGE_2):
		verifier("E-26 : l'étage 2 se charge", false)
		return
	var t := 0
	while get_nodes_in_group("scene_a_ecouter").is_empty() and t < 600:
		await _attendre(1)
		t += 1
	var l := get_nodes_in_group("scene_a_ecouter").filter(func(x): return current_scene.is_ancestor_of(x))
	verifier("E-26 : au palier, une scène à écouter", l.size() == 1)
	if l.is_empty():
		return
	var lieu: Node3D = l[0]
	var sp: Array = lieu.get_children().filter(func(c): return c.is_in_group("spectre") and c is Node3D and not c is Light3D and not c is Label3D)
	verifier("E-26 : deux silhouettes lumineuses", sp.size() == 2)
	var titre: Label3D = lieu.get_node_or_null("TitreScene")
	verifier("E-26 : « Aren et Kael » au-dessus, en grand", titre != null and titre.text == "Aren et Kael", titre.text if titre else "")
	await _devant(lieu)
	var h = _hud()
	await _jusqua(func(): return h._action.visible)
	verifier("E-26 : une seule invite en bas, « Écouter · Aren et Kael »", h and h._action.visible and str(h._action_texte.text) == "Écouter · Aren et Kael", "%s (bloqué %s)" % [str(h._action_texte.text) if h else "", _heros().bloque])
	verifier("E-26 : pas d'invite 3D au-dessus en plus", not lieu._invite.visible)
	await _capture("e26_scene")
	var lues: Array = await _parler()
	verifier("E-26 : la scène se joue", lues.size() >= 2, "%d répliques" % lues.size())
	await _secondes(1.5)
	sp = lieu.get_children().filter(func(c): return c.is_in_group("spectre") and is_instance_valid(c) and not c.is_queued_for_deletion())
	verifier("E-26 : les silhouettes se sont effacées", sp.is_empty())
	await _capture("e26_apres")


func _fin() -> void:
	_ecrire("%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for x in echecs:
		_ecrire("  ÉCHEC : " + x)
	print("%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
