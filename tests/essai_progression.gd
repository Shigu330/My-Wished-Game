extends SceneTree
## Essai en jeu E-13 (P-86, P-87), joué par l'IA dans le vrai jeu : nouvelle partie (Kael seul et son
## renard roux, niveau 1), l'étage 1 joué en battant ce qu'on croise (chaque ennemi posé sur la carte,
## tronçon par tronçon, sauf le rôdeur de niveau 12), avec la vraie expérience (aucun niveau posé),
## puis la Mère-Racine. On note le niveau à son arrivée et l'état de l'équipe à la fin du combat.
## Puis : la touche du combat auto est refusée contre la Mère-Racine et contre un éveillé ; une bête
## 6 niveaux sous l'équipe est passée d'un coup (réglage par défaut), et combattue si le réglage
## « passer_combats_gagnes » est coupé.
## Les combats sont joués en automatique (forcé en mémoire, comme parcours_tour.gd, après avoir vérifié
## que la touche est refusée là où elle doit l'être), à vitesse ×4. L'équipe est soignée avant chaque
## combat (repos au Foyer entre deux sorties). Ni achat ni équipement : l'équipement de départ.
## Lancer : godot --headless --path . -s tests/essai_progression.gd -- <dossier de sortie>
## Écrit journal.txt dans le dossier. Code de sortie 1 si un essai échoue.
## Ne touche ni à la sauvegarde ni aux options : Partie.sans_sauvegarde, emplacement 9, options en mémoire.

const ETAGE := "res://scenes/etages/etage_1.tscn"
const HEROS := "kael"
const BETE := "renard_roux"
const MONTEE := "res://scenes/zones/montee.tscn"

var P
var V
var Cr
var E
var Options
var sortie := "user://essai_progression/"
var journal: FileAccess
var debut := 0
var echecs: PackedStringArray = []
var ok := 0
var combats := 0
var defaites := 0
var faits := {}
var lignes: PackedStringArray = []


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
	V = load("res://scripts/systeme/voies.gd")
	Cr = load("res://scripts/creatures/creature.gd")
	E = load("res://scripts/monde/etages.gd")
	load("res://scripts/systeme/donnees.gd").assurer()
	P.reinitialiser()
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	P.mode_solo = "seul"
	P.equipe = [HEROS]
	P.drapeaux["pacte_fait"] = true
	P.etat_heros(HEROS).creature = Cr.nouvelle(BETE)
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



func _niveaux() -> String:
	return "Kael niv %d (XP %d), %s niv %d" % [int(V.etat(HEROS).niveau), int(V.etat(HEROS).xp), BETE, int(P.creature(HEROS).get("niveau", 1))]


func _niveau_equipe() -> int:
	return int(P.creature(HEROS).get("niveau", 1))


## Le lieu où l'on joue (l'étage 1, puis la Montée) : le retour d'un combat s'y fait.
var lieu := ETAGE


func _attendre_etage() -> bool:
	return await _jusqua(func(): return current_scene != null and current_scene.scene_file_path != P.ARENE and _heros() != null, 60.0)


func _attendre_arene() -> bool:
	return await _jusqua(func(): return current_scene != null and current_scene.scene_file_path == P.ARENE and current_scene.get("combattants") != null, 60.0)


## Lance le combat comme un contact sur la carte (Zone.lancer_rencontre, sans son délai de répit).
func _lancer(id: String, groupe: String) -> bool:
	P.pv_manquants = {}
	P.combat_surprise = false
	var sc = current_scene
	# Comme au contact (Zone._contact_ennemi) : la ronde de l'ennemi s'arrête avant le combat.
	for n in sc.find_children("*", "Node3D", true, false):
		if n.has_meta("id_ennemi") and str(n.get_meta("id_ennemi")) == id and n.has_meta("ronde") and n.get_meta("ronde") is Tween:
			(n.get_meta("ronde") as Tween).kill()
	var h := _heros()
	P.lancer_combat(self, sc.chemin_scene() if sc.has_method("chemin_scene") else ETAGE, h.global_position, id, groupe)
	return await _attendre_arene()


## Relève les lignes nouvelles du journal de combat (il n'en garde que 5).
func _lire_journal(arene) -> void:
	for l in arene._lignes_journal:
		if not l in lignes:
			lignes.append(l)


## Appuie sur la touche du combat auto (action « combat_auto ») et dit si l'arène l'a refusée.
func _touche_auto_refusee(arene) -> bool:
	await _jusqua(func(): return arene._c_au_menu != null or arene._fini, 20.0)
	var avant: bool = arene._auto
	await _action("combat_auto")
	await _attendre(5)
	_lire_journal(arene)
	var dit := false
	for l in lignes:
		if "automatique interdit" in l:
			dit = true
	return not avant and not arene._auto and dit


## Joue l'arène en automatique (forcé en mémoire), ×4, 150 s au plus. Rend {fini, gagne, pv, actions}.
func _jouer(arene) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var dernier = null
	Engine.time_scale = 4.0
	while is_instance_valid(arene) and not arene._fini and Time.get_ticks_msec() - t0 < 150000:
		if not arene._auto:
			arene._auto = true
		if Engine.time_scale == 1.0:
			Engine.time_scale = 4.0
		if arene._c_au_menu != null and arene._c_au_menu != dernier:
			dernier = arene._c_au_menu
			arene.soumettre_action(arene._action_auto(dernier))
		_lire_journal(arene)
		await _attendre(1)
	Engine.time_scale = 1.0
	var r := {"fini": is_instance_valid(arene) and arene._fini, "gagne": false, "pv": "", "actions": 0, "duree": (Time.get_ticks_msec() - t0) / 1000.0}
	if not is_instance_valid(arene):
		return r
	_lire_journal(arene)
	r.actions = arene.historique.size()
	r.gagne = arene.combattants.filter(func(x): return x.camp == "ennemis" and x.vivant()).is_empty()
	r.pv = ", ".join(arene.combattants.map(func(x): return "%s %d/%d" % [x.nom, x.pv, x.pv_max]))
	return r


## Après le combat : le bilan s'affiche, puis on rend la main comme l'arène (Partie.terminer_combat).
func _rendre(gagne: bool) -> bool:
	await _secondes(1.5)
	if current_scene and current_scene.scene_file_path == P.ARENE:
		P.terminer_combat(self, gagne)
	if gagne:
		return await _attendre_etage()
	# Défaite : retour au refuge (Souchebrune, dans l'étage 1).
	return await _attendre_etage()


func _combat(id: String, groupe: String, nom: String) -> Dictionary:
	if not await _lancer(id, groupe):
		verifier("E-13 : le combat %s s'ouvre" % nom, false)
		return {}
	var arene = current_scene
	lignes = PackedStringArray()
	var r := await _jouer(arene)
	combats += 1
	if not r.get("gagne", false):
		defaites += 1
	var immediate := false
	for l in lignes:
		if "victoire immédiate" in l:
			immediate = true
	r["immediate"] = immediate
	await _rendre(r.gagne)
	_ecrire("Combat %-28s %s%s en %.1f s, %d actions · %s · après : %s" % [nom, "victoire" if r.gagne else "DÉFAITE",
		" immédiate" if immediate else "", r.duree, r.actions, r.pv, _niveaux()])
	return r


func _ennemis() -> Array:
	var l: Array = []
	for n in current_scene.find_children("*", "Node3D", true, false):
		if n.has_meta("id_ennemi") and n.is_visible_in_tree():
			var g := str(n.get_meta("groupe", n.get("groupe") if n.get("groupe") != null else ""))
			l.append([str(n.get_meta("id_ennemi")), g])
	return l


func _derouler() -> void:
	_ecrire("Essai E-13 : %s, nouvelle partie : %s" % [Time.get_datetime_string_from_system(), _niveaux()])
	P.aller(self, ETAGE, "")
	if not await _attendre_etage():
		verifier("L'étage 1 se charge", false)
		return _fin()
	await _attendre(30)
	await _finir_dialogues()
	var eveille_verifie := false
	var mere: Array = []
	for passe in 1:  # tout une fois (les bêtes qui reviennent plus tard ne sont pas recomptées)
		var nouveaux := 0
		for t in E.troncons("etage_1"):
			P.sans_rencontres = true
			var sc = current_scene
			_heros().global_position = t.origine + Vector3(0, 0.6, 0)
			await _jusqua(func(): return str(current_scene.get("troncon_actuel")) == str(t.id), 30.0)
			await _attendre(30)
			for e in _ennemis():
				var id: String = e[0]
				var g: String = e[1]
				if faits.has(id) or id in P.ennemis_vaincus or id in P.sauvages_partis:
					continue
				if g.begins_with("rodeur"):
					faits[id] = true
					_ecrire("Évité : %s (%s, rôdeur de niveau 12)" % [id, g])
					continue
				if g == "mere_racine":
					mere = [id, g]
					continue
				faits[id] = true
				nouveaux += 1
				if g.begins_with("eveille_") and not eveille_verifie:
					eveille_verifie = true
					await _combat_refus(id, g, "éveillé %s" % g)
				else:
					await _combat(id, g, "%s (%s)" % [g, t.id])
		_ecrire("Passe %d : %d combats nouveaux" % [passe + 1, nouveaux])
		if nouveaux == 0:
			break
	verifier("E-13 : l'étage 1 se joue en battant ce qu'on croise (%d combats, %d défaites)" % [combats, defaites], combats >= 20)
	verifier("E-13 : la touche du combat auto est refusée contre un éveillé", eveille_verifie and _refus.get("eveille", false))
	# La Montée (porte du Poste) : ses trois paliers, puis la Mère-Racine au sommet.
	P.sans_rencontres = true
	if not await _aller(MONTEE):
		verifier("E-13 : la Montée se charge", false)
		return _fin()
	lieu = MONTEE
	for e in _ennemis():
		if e[1] == "mere_racine":
			mere = e
		elif not faits.has(e[0]) and not e[0] in P.ennemis_vaincus:
			faits[e[0]] = true
			await _combat(e[0], e[1], "%s (montée)" % e[1])
	await _mere_racine(mere)
	await _victoire_immediate()
	_fin()


var _refus := {}


## Un combat spécial : on presse d'abord la touche du combat auto, qui doit être refusée.
func _combat_refus(id: String, groupe: String, nom: String) -> Dictionary:
	if not await _lancer(id, groupe):
		verifier("E-13 : le combat %s s'ouvre" % nom, false)
		return {}
	var arene = current_scene
	lignes = PackedStringArray()
	var refus := await _touche_auto_refusee(arene)
	_refus["eveille" if groupe.begins_with("eveille_") else "gardien"] = refus
	_ecrire("%s : touche du combat auto %s" % [nom, "refusée (« Combat automatique interdit ici »)" if refus else "ACCEPTÉE"])
	var r := await _jouer(arene)
	combats += 1
	if not r.get("gagne", false):
		defaites += 1
	await _rendre(r.gagne)
	_ecrire("Combat %-28s %s en %.1f s, %d actions · %s · après : %s" % [nom, "victoire" if r.gagne else "DÉFAITE", r.duree, r.actions, r.pv, _niveaux()])
	return r


func _mere_racine(mere: Array) -> void:
	if mere.is_empty():
		_ecrire("La Mère-Racine n'est pas sur la carte : combat lancé comme depuis la Montée (montee_mere_racine)")
		mere = ["montee_mere_racine", "mere_racine"]
	var niv := _niveau_equipe()
	var niv_heros := int(V.etat(HEROS).niveau)
	_ecrire("Arrivée à la Mère-Racine : %s" % _niveaux())
	verifier("E-13 : niveau 7 environ à la Mère-Racine (6 à 8)", niv_heros >= 6 and niv_heros <= 8 and niv >= 5 and niv <= 8, _niveaux())
	var r := await _combat_refus(mere[0], mere[1], "Mère-Racine")
	verifier("E-13 : la touche du combat auto est refusée contre la Mère-Racine", _refus.get("gardien", false))
	_ecrire("Journal du combat contre la Mère-Racine (%d lignes) :" % lignes.size())
	for l in lignes:
		_ecrire("    " + l)
	var pv := str(r.get("pv", ""))
	_ecrire("Fin du combat contre la Mère-Racine : %s, %d actions" % ["victoire" if r.get("gagne", false) else "défaite", int(r.get("actions", 0))])
	verifier("E-13 : le combat contre la Mère-Racine se finit", r.get("fini", false), pv)


## Victoire immédiate : une bête sauvage 6 niveaux ou plus sous l'équipe, puis la même chose réglage coupé.
func _victoire_immediate() -> void:
	if not await _attendre_etage():
		return
	P.sans_rencontres = true
	if not await _aller(ETAGE):
		verifier("E-13 : retour à l'étage 1", false)
		return
	lieu = ETAGE
	var niv := _niveau_equipe()
	var faibles: Array = []
	for t in E.troncons("etage_1"):
		P.sans_rencontres = true
		_heros().global_position = t.origine + Vector3(0, 0.6, 0)
		await _jusqua(func(): return str(current_scene.get("troncon_actuel")) == str(t.id), 30.0)
		await _attendre(20)
		var re := RegEx.create_from_string("^faune_[a-z_]+?_(\\d+)(_[a-z]+)?$")
		for e in _ennemis():
			var m := re.search(str(e[1]))
			if m and not e[0] in P.ennemis_vaincus and not e[0] in P.sauvages_partis:
				faibles.append([e[0], e[1], int(m.get_string(1))])
		if faibles.size() >= 2:
			break
	faibles.sort_custom(func(a, b): return a[2] < b[2])
	if faibles.size() < 2:
		verifier("E-13 : deux bêtes sauvages trouvées pour la victoire immédiate", false, str(faibles.size()))
		return
	var bas: int = faibles[0][2]
	if bas > niv - 6:
		# À la fin de l'étage 1, l'équipe n'a pas encore 6 niveaux d'avance sur les bêtes les plus faibles :
		# on monte la créature en mémoire jusqu'à cet écart (noté), comme en arrivant à l'étage 2.
		var cr = P.creature(HEROS)
		while int(cr.get("niveau", 1)) < bas + 6:
			Cr.monter_niveau(cr)
		_ecrire("Bête la plus faible niv %d, équipe niv %d : créature montée en mémoire au niveau %d pour cet essai" % [bas, niv, int(cr.niveau)])
	var r1 := await _combat(faibles[0][0], faibles[0][1], "bête faible (réglage par défaut)")
	verifier("E-13 : une bête 6 niveaux sous l'équipe est passée d'un coup (victoire immédiate)", r1.get("immediate", false) and int(r1.get("actions", 99)) == 0, "%d actions" % int(r1.get("actions", -1)))
	Options._valeurs["passer_combats_gagnes"] = false
	var r2 := await _combat(faibles[1][0], faibles[1][1], "bête faible (réglage coupé)")
	verifier("E-13 : réglage « passer_combats_gagnes » coupé : on la combat", not r2.get("immediate", true) and int(r2.get("actions", 0)) > 0, "%d actions" % int(r2.get("actions", 0)))
	Options._valeurs["passer_combats_gagnes"] = true


func _fin() -> void:
	_ecrire("%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for x in echecs:
		_ecrire("  ÉCHEC : " + x)
	print("%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
