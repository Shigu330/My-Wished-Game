extends SceneTree
## Essais en jeu E-16 (qualité des objets, P-70 lot 1), E-17 (sac à sous-onglets et menu d'actions, lot 2),
## E-20 (auto-équiper avec aperçu, lot 3) et E-21 (forge avec aperçu, lot 4), joués par l'IA dans le vrai jeu
## au hameau de Souchebrune : on ouvre le menu Équipe avec sa touche, on clique les onglets, les sous-onglets
## et les lignes (clic gauche, clic droit, Entrée), on survole avec la souris, on parle à Pernelle pour sa
## boutique et on va à son enclume, puis on lit ce que montre l'écran. Posés directement : le contenu du sac,
## l'équipement de départ et la quête des baies déjà rendue (ce n'est pas l'objet de ces essais).
## Lancer (fenêtre ou xvfb) : godot --path . -s tests/essai_menus.gd -- <dossier de sortie>
## Écrit journal.txt et des captures dans le dossier. Code de sortie 1 si un essai échoue.
## Ne touche ni à la sauvegarde ni aux options : Partie.sans_sauvegarde, emplacement 9, options en mémoire.

const SOUCHEBRUNE := "res://scenes/zones/souchebrune.tscn"
const COULEURS := {"commun": "c9ced6", "soigne": "5fd36e", "rare": "4f9ef5", "epique": "b57af2", "relique": "f2a03d", "quete": "e6d3a0"}

var P
var V
var Q
var Qualite
var Options
var sortie := "user://essai_menus/"
var journal: FileAccess
var debut := 0
var echecs: PackedStringArray = []
var ok := 0
## Une pièce de chaque qualité mise au sac : {qualité: id}.
var par_qualite := {}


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
	P.drapeaux = {"pacte_fait": true, "quete_baies_pernelle": "finie"}
	P.sans_rencontres = true
	P.argent = 2000
	P.artisanat = {}
	load("res://scripts/systeme/donnees.gd").assurer()
	V = load("res://scripts/systeme/voies.gd")
	Q = load("res://scripts/systeme/quetes.gd")
	Qualite = load("res://scripts/systeme/qualite.gd")
	V.etat("aren").equipement = {"arme": "epee_fer", "main_gauche": "bouclier_bois", "corps": "tunique_lin"}
	# Le sac : 4 pièces d'une panoplie, deux pièces maudites, une pièce de chaque qualité, des objets de combat,
	# des matériaux et un objet de quête.
	P.inventaire = {"pano_ecorce_tete": 1, "pano_ecorce_corps": 1, "pano_ecorce_bouclier": 1, "pano_ecorce_bijou": 1,
		"lame_affamee": 1, "masque_sans_visage": 1, "capuche_cuir": 1, "baume": 2, "baie_sureau": 4, "poussiere_cristal": 5, "hache_tobie": 1}
	var table: Dictionary = load("res://scripts/systeme/donnees.gd").table("objets", "objets")
	for id in table:
		var o: Dictionary = table[id]
		if o.has("equipement") and not o.get("maudit", false) and str(o.get("panoplie", "")) == "" and (not o.get("unique", false) or str(Qualite.de(str(id))) == "relique"):
			var q := str(Qualite.de(str(id)))
			if q in COULEURS and not par_qualite.has(q):
				par_qualite[q] = str(id)
				P.inventaire[str(id)] = int(P.inventaire.get(str(id), 0)) + 1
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
	_ecrire("Essais E-16, E-17, E-20, E-21 : %s" % Time.get_datetime_string_from_system())
	_ecrire("Une pièce par qualité au sac : %s" % str(par_qualite))
	if not await _aller(SOUCHEBRUNE):
		verifier("Souchebrune se charge", false)
		return _fin()
	var m = await _ouvrir_menu()
	verifier("La touche Équipe ouvre le menu", m != null)
	if m:
		await _essai_sac(m)
		await _essai_auto_equiper(m)
		# P-132 : la souris sur une ligne du sac, son infobulle ouverte : un seul Échap ferme le menu.
		await _onglet(m, "Sac")
		var ls := _lignes_sac(m)
		if not ls.is_empty():
			await _survoler(ls[0])
		await _action("ui_cancel")
		await _attendre(20)
		verifier("Échap ferme le menu Équipe, même avec une infobulle ouverte sous la souris", not is_instance_valid(m) or m.is_queued_for_deletion())
		if is_instance_valid(m) and not m.is_queued_for_deletion():
			await _action("ui_cancel")
			await _attendre(20)
	await _essai_boutique()
	await _essai_forge()
	_fin()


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


func _lignes_sac(m) -> Array:
	return m._contenu.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("objet"))


func _hexa(c: Color) -> String:
	return c.to_html(false)


## E-16 et E-17 : le sac.
func _essai_sac(m) -> void:
	await _onglet(m, "Sac")
	var lignes := _lignes_sac(m)
	_ecrire("Sac : %d lignes" % lignes.size())
	# E-16 : chaque objet a la bordure et le nom de la couleur de sa qualité, et son ilvl.
	var bons := 0
	var fautes: PackedStringArray = []
	for b in lignes:
		var id := str(b.get_meta("objet"))
		var q := str(Qualite.de(id))
		var attendu: String = COULEURS.get(q, "")
		var bord := _hexa(b.get("bordure"))
		var bb := str(b.get("bb"))
		var eq: bool = V.objet(id).has("equipement")
		var nom_ok := bb.contains("[color=#%s]" % attendu)
		var ilvl_ok: bool = (not eq) or bb.contains("ilvl %d" % Qualite.ilvl(id))
		var textes: Array = b.find_children("*", "Label", true, false).filter(func(l): return l.has_theme_color_override("font_color")).map(func(l): return _hexa(l.get_theme_color("font_color")))
		if bord == attendu and nom_ok and ilvl_ok and textes.has(attendu):
			bons += 1
		else:
			fautes.append("%s (%s : bord %s, nom %s, ilvl %s, libellés %s)" % [id, q, bord, nom_ok, ilvl_ok, str(textes)])
	verifier("E-16 : chaque ligne du sac a la bordure, le nom et l'infobulle de la couleur de sa qualité, avec l'ilvl", lignes.size() >= 10 and fautes.is_empty(), "%d / %d ; %s" % [bons, lignes.size(), "; ".join(fautes)])
	var vues := {}
	for b in lignes:
		vues[str(Qualite.de(str(b.get_meta("objet"))))] = true
	verifier("E-16 : les six qualités sont au sac (Commun, Soigné, Rare, Épique, Relique, quête)", COULEURS.keys().all(func(k): return vues.has(k)), str(vues.keys()))
	await _capture("e16_sac")
	# Survol à la souris d'une pièce Rare non portée : infobulle encadrée de sa couleur, avec la comparaison.
	var cible := str(par_qualite.get("rare", par_qualite.values()[0]))
	var lr: Array = lignes.filter(func(b): return str(b.get_meta("objet")) == cible)
	if lr.size() == 1:
		await _survoler(lr[0])
		var pan = lr[0]._make_custom_tooltip(" ")
		var cadre = pan.get_theme_stylebox("panel") if pan is Control else null
		var bbr := str(lr[0].get("bb"))
		verifier("E-16 : l'infobulle d'une pièce Rare est encadrée de bleu", cadre is StyleBoxFlat and _hexa(cadre.border_color) == COULEURS.rare, _hexa(cadre.border_color) if cadre is StyleBoxFlat else "pas de cadre")
		verifier("E-16 : l'infobulle compare avec la pièce portée (« Si tu la portes »)", bbr.contains("Si tu la portes"), bbr.right(160).replace("\n", " / "))
		# Une stat par ligne : le premier mot de chaque ligne de stats (sans BBCode) n'apparaît qu'une fois.
		var rx := RegEx.new()
		rx.compile("\\[[^\\]]*\\]")
		var A = load("res://scripts/systeme/artisanat.gd")
		var bloc := str(load("res://scripts/interface/infobulle.gd")._lignes_stats(cible, V.objet(cible).equipement, A, V))
		var premiers: Array = []
		for l in bloc.split("\n", false):
			premiers.append(rx.sub(l, "", true).strip_edges().get_slice(" ", 0))
		var uniques: Array = []
		for x in premiers:
			if not x in uniques:
				uniques.append(x)
		verifier("E-16 : une stat par ligne, aucune répétée (base et affixe regroupés)", not premiers.is_empty() and premiers.size() == uniques.size() and bbr.contains(bloc), str(premiers))
		await _capture("e16_infobulle")
		if pan is Node:
			pan.queue_free()
	else:
		verifier("E-16 : la pièce Rare est au sac", false, cible)
	# E-17 : les sous-onglets montrent leur nombre et filtrent.
	var sous: Array = m._contenu.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("sous_sac"))
	verifier("E-17 : cinq sous-onglets Tout, Combat, Équipement, Matériaux, Quête", sous.map(func(b): return str(b.get_meta("sous_sac"))) == ["Tout", "Combat", "Équipement", "Matériaux", "Quête"], str(sous.map(func(b): return b.text)))
	for nom in ["Combat", "Équipement", "Matériaux", "Quête"]:
		var bs: Array = m._contenu.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("sous_sac") and str(b.get_meta("sous_sac")) == nom)
		if bs.is_empty():
			continue
		var compte := int(str(bs[0].text).get_slice("  ", 1))
		await _cliquer(bs[0])
		await _attendre(10)
		var l2 := _lignes_sac(m)
		var cats: Array = l2.map(func(b): return m.categorie_sac(str(b.get_meta("objet"))))
		verifier("E-17 : « %s » montre %d et ne liste que ses objets" % [nom, compte], l2.size() == compte and cats.all(func(c): return c == nom), "%d lignes : %s" % [l2.size(), str(l2.map(func(b): return str(b.get_meta("objet"))))])
		if nom == "Quête":
			await _capture("e17_sous_onglet_quete")
	# Un objet de quête : son menu n'a pas « Jeter ».
	var lq := _lignes_sac(m)
	if not lq.is_empty():
		await _cliquer(lq[0])
		await _attendre(10)
		var men: PopupMenu = m._menu_sac
		var items := _items(men)
		verifier("E-17 : un objet de quête ne propose pas « Jeter » (pas d'action : pas de menu)", not items.any(func(t): return t.begins_with("Jeter")), str(items) if men != null and is_instance_valid(men) and men.visible else "aucun menu")
		_fermer_menu(m)
	# Retour à « Tout » ; clic droit sur le baume, puis Entrée sur la même ligne.
	var tout: Array = m._contenu.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("sous_sac") and str(b.get_meta("sous_sac")) == "Tout")
	await _cliquer(tout[0])
	await _attendre(10)
	var lb: Array = _lignes_sac(m).filter(func(b): return str(b.get_meta("objet")) == "baume")
	if lb.size() == 1:
		await _cliquer(lb[0], MOUSE_BUTTON_RIGHT)
		await _attendre(10)
		var items_b := _items(m._menu_sac)
		verifier("E-17 : clic droit sur le baume : ses actions (besace, jeter ; Aren n'est pas blessé)", m._menu_sac and m._menu_sac.visible and items_b.any(func(t): return t.to_lower().contains("besace")) and items_b.any(func(t): return t.begins_with("Jeter")), str(items_b))
		await _capture("e17_menu_clic_droit")
		_fermer_menu(m)
		lb = _lignes_sac(m).filter(func(b): return str(b.get_meta("objet")) == "baume")
		lb[0].grab_focus()
		await _attendre(4)
		await _action("ui_accept")
		await _attendre(10)
		verifier("E-17 : Entrée sur la ligne ouvre le même menu", m._menu_sac != null and is_instance_valid(m._menu_sac) and m._menu_sac.visible and _items(m._menu_sac) == items_b, str(_items(m._menu_sac) if m._menu_sac and is_instance_valid(m._menu_sac) else []))
		# Jeter… → « combien ? » → Jeter 1.
		var i_j := _items(m._menu_sac).find("Jeter…")
		if i_j >= 0:
			m._menu_sac.id_pressed.emit(i_j)
			await _attendre(10)
			var items_j := _items(m._menu_sac)
			verifier("E-17 : « Jeter… » demande combien (1, les 2, annuler)", items_j.size() == 3 and items_j[0].begins_with("Jeter 1") and items_j[1].begins_with("Jeter les 2"), str(items_j))
			await _capture("e17_jeter_combien")
			m._menu_sac.id_pressed.emit(0)
			await _attendre(10)
			verifier("E-17 : Jeter 1 : il reste 1 baume", int(P.inventaire.get("baume", 0)) == 1, str(P.inventaire.get("baume", 0)))
	else:
		verifier("E-17 : le baume est au sac", false)
	# Équiper depuis le sac : une pièce, sur Aren.
	var cap: Array = _lignes_sac(m).filter(func(b): return str(b.get_meta("objet")) == "capuche_cuir")
	if cap.size() == 1:
		await _cliquer(cap[0])
		await _attendre(10)
		var it := _items(m._menu_sac)
		var ie := -1
		for k in it.size():
			if it[k].begins_with("Équiper") and it[k].contains("Aren"):
				ie = k
		verifier("E-17 : une pièce propose « Équiper » sur le héros", ie >= 0, str(it))
		if ie >= 0:
			m._menu_sac.id_pressed.emit(ie)
			await _attendre(10)
			verifier("E-17 : équipée depuis le sac, elle est portée et sort du sac", str(V.etat("aren").equipement.get("tete", "")) == "capuche_cuir" and int(P.inventaire.get("capuche_cuir", 0)) == 0, str(V.etat("aren").equipement))
		_fermer_menu(m)


func _items(men) -> Array:
	var l: Array = []
	if men == null or not is_instance_valid(men):
		return l
	for i in men.item_count:
		l.append(men.get_item_text(i))
	return l


func _fermer_menu(m) -> void:
	if m._menu_sac and is_instance_valid(m._menu_sac):
		m._menu_sac.hide()


## E-16 (écran Équipement) et E-20 : auto-équiper.
func _essai_auto_equiper(m) -> void:
	await _onglet(m, "Équipement")
	var ems: Array = m._contenu.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("cle") and str(b.get_meta("cle")).begins_with("em_"))
	var fautes: PackedStringArray = []
	for b in ems:
		var o := str(V.etat("aren").equipement.get(str(b.get_meta("cle")).trim_prefix("em_"), ""))
		if o != "" and _hexa(b.get("bordure")) != _hexa(Qualite.couleur(o)):
			fautes.append(o)
	verifier("E-16 : écran Équipement : chaque pièce portée a l'infobulle de la couleur de sa qualité", not ems.is_empty() and fautes.is_empty(), "; ".join(fautes))
	var avant_eq: Dictionary = V.etat("aren").equipement.duplicate()
	var avant_sac: Dictionary = P.inventaire.duplicate()
	var auto: Array = m._contenu.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("cle") and str(b.get_meta("cle")) == "auto_equiper")
	verifier("E-20 : le bouton « Auto-équiper… » est là", auto.size() == 1)
	if auto.is_empty():
		return
	await _cliquer(auto[0])
	await _attendre(15)
	var chg: Array = m._contenu.find_children("*", "RichTextLabel", true, false).filter(func(l): return l.has_meta("changement"))
	var textes: Array = m._contenu.find_children("*", "Label", true, false).map(func(l): return str(l.text))
	var riches: Array = m._contenu.find_children("*", "RichTextLabel", true, false).map(func(l): return str(l.text))
	verifier("E-20 : l'aperçu liste chaque changement (ancienne → nouvelle pièce, noms colorés)", chg.size() >= 2 and chg.all(func(l): return str(l.text).contains("→") and str(l.text).contains("[color=#")), str(chg.map(func(l): return l.get_parsed_text())))
	verifier("E-20 : l'aperçu annonce la panoplie complétée", textes.any(func(t): return t.begins_with("Panoplie") and t.contains("4 pièces")), str(textes.filter(func(t): return t.begins_with("Panoplie"))))
	verifier("E-20 : l'aperçu donne les écarts de la fiche", riches.any(func(t): return t.begins_with("Fiche : ")))
	var tout_texte := " ".join(chg.map(func(l): return l.get_parsed_text()))
	verifier("E-20 : aucune pièce maudite proposée", not tout_texte.contains(V.nom_piece("lame_affamee")) and not tout_texte.contains(V.nom_piece("masque_sans_visage")), tout_texte)
	verifier("E-20 : l'aperçu ne change rien", V.etat("aren").equipement == avant_eq and P.inventaire == avant_sac)
	await _capture("e20_apercu")
	var ann: Array = m._contenu.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("cle") and str(b.get_meta("cle")) == "auto_annuler")
	await _cliquer(ann[0])
	await _attendre(10)
	verifier("E-20 : Annuler ne change rien", V.etat("aren").equipement == avant_eq and P.inventaire == avant_sac)
	auto = m._contenu.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("cle") and str(b.get_meta("cle")) == "auto_equiper")
	await _cliquer(auto[0])
	await _attendre(15)
	var prevu: Dictionary = m._auto_apercu.tenue.duplicate()
	var val: Array = m._contenu.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("cle") and str(b.get_meta("cle")) == "auto_valider")
	await _cliquer(val[0])
	await _attendre(15)
	var eq: Dictionary = V.etat("aren").equipement
	var n_pano := eq.values().filter(func(o): return str(V.objet(str(o)).get("panoplie", "")) == "pano_ecorce").size()
	var retour := true
	for em in avant_eq:
		var o := str(avant_eq[em])
		if o != "" and not o in eq.values():
			retour = retour and int(P.inventaire.get(o, 0)) >= int(avant_sac.get(o, 0)) + 1
	verifier("E-20 : Valider pose la tenue de l'aperçu", eq == prevu or prevu.keys().all(func(k): return str(eq.get(k, "")) == str(prevu[k])), "%s / %s" % [str(eq), str(prevu)])
	verifier("E-20 : la panoplie est portée (4 pièces)", n_pano == 4, str(eq))
	verifier("E-20 : les anciennes pièces retournent au sac", retour, str(P.inventaire))
	verifier("E-20 : aucune pièce maudite portée", not eq.values().has("lame_affamee") and not eq.values().has("masque_sans_visage"))
	await _capture("e20_valide")


## E-16 : la boutique de Pernelle, ouverte en lui parlant.
func _essai_boutique() -> void:
	var pernelle := _pnj("Pernelle")
	if pernelle == null:
		verifier("E-16 : Pernelle est au hameau", false)
		return
	await _devant(pernelle)
	var hh = _hud()
	_ecrire("Devant Pernelle : pause %s, menu ouvert %s, invite « %s »" % [paused, _trouver("menu_equipe.gd") != null, str(hh._action_texte.text) if hh else "?"])
	await _parler()
	await _jusqua(func(): return _trouver("boutique.gd") != null, 10.0)
	var bq = _trouver("boutique.gd")
	verifier("E-16 : parler à Pernelle ouvre sa boutique", bq != null)
	if bq == null:
		return
	await _attendre(10)
	var ls: Array = bq._liste.find_children("*", "Button", true, false).filter(func(b): return str(b.get("bb")) != "")
	var fautes: PackedStringArray = []
	for b in ls:
		var bbx := str(b.get("bb"))
		var hx := _hexa(b.get("bordure"))
		if not bbx.contains("[color=#%s]" % hx) or not COULEURS.values().has(hx):
			fautes.append(b.text)
	verifier("E-16 : boutique : chaque ligne a le nom et l'infobulle de la couleur de sa qualité", not ls.is_empty() and fautes.is_empty(), "%d lignes ; %s" % [ls.size(), "; ".join(fautes)])
	var avec_ilvl: Array = ls.filter(func(b): return str(b.text).contains("ilvl"))
	_ecrire("Boutique : %s" % str(ls.map(func(b): return b.text)))
	var pieces: Array = ls.filter(func(b): return str(b.get("bb")).contains("ilvl"))
	verifier("E-16 : boutique : les pièces d'équipement affichent leur ilvl sur la ligne", pieces.all(func(b): return str(b.text).contains("ilvl")), "%d pièces" % pieces.size())
	if not ls.is_empty():
		await _survoler(ls[0])
	await _capture("e16_boutique")
	# La souris reste sur une ligne, son infobulle ouverte : Échap doit quand même fermer la boutique.
	await _action("ui_cancel")
	await _attendre(20)
	var ferme_survol := not paused and _trouver("boutique.gd") == null
	if not ferme_survol:
		await _capture("e16_boutique_echap_survol")
		var c0 := Vector2(5, 5)
		var mv := InputEventMouseMotion.new()
		mv.position = c0
		mv.global_position = c0
		Input.warp_mouse(c0)
		root.push_input(mv)
		await _secondes(1.0)
		await _action("ui_cancel")
		await _attendre(20)
		_ecrire("Échap avec une infobulle ouverte n'a pas fermé la boutique ; souris écartée, second Échap : %s" % ("fermée" if not paused else "toujours ouverte"))
	verifier("E-16 : Échap ferme la boutique, même avec une infobulle ouverte sous la souris", ferme_survol)


## E-21 : la forge, à l'enclume de Pernelle.
func _essai_forge() -> void:
	var enc := _pnj("Enclume de Pernelle")
	if enc == null:
		verifier("E-21 : l'enclume de Pernelle est au hameau", false)
		return
	await _devant(enc)
	await _action("interagir")
	await _jusqua(func(): return _trouver("forge.gd") != null, 10.0)
	var f = _trouver("forge.gd")
	verifier("E-21 : Interagir à l'enclume ouvre la forge", f != null)
	if f == null:
		return
	await _attendre(10)
	# Une pièce portée : la première ligne « porté par ».
	var ls: Array = f._liste.find_children("*", "Button", true, false).filter(func(b): return str(b.text).contains("porté par"))
	verifier("E-21 : la forge liste les pièces portées", not ls.is_empty(), str(f._liste.find_children("*", "Button", true, false).map(func(b): return b.text)))
	if ls.is_empty():
		return
	ls[0].grab_focus()
	await _attendre(10)
	var id := str(f._sel)
	var t := str(f._detail.text)
	var A = load("res://scripts/systeme/artisanat.gd")
	var c: Dictionary = A.cout_forge(id)
	_ecrire("Forge : pièce %s, aperçu : %s" % [id, f._detail.get_parsed_text().replace("\n", " / ")])
	verifier("E-21 : l'aperçu « Forger +1 » montre l'ilvl avant → après", t.contains("Forger +%d" % int(c.get("niveau", 1))) and t.contains("ilvl[/color] %d → [b]%d[/b]" % [Qualite.ilvl(id), Qualite.ilvl(id) + 1]))
	verifier("E-21 : chaque stat de base avant → après, au dixième", t.contains(" → [b]") and t.count("→") >= 3)
	verifier("E-21 : ce que la fiche du porteur y gagne", t.contains("qui la porte : "))
	verifier("E-21 : le coût ingrédient par ingrédient, ✓ en vert avec ce qu'on possède", t.contains("✓ ") and t.contains("(tu en as "))
	await _attendre(5)
	if DisplayServer.get_name() == "headless":
		_ecrire("E-21 : sans écran, pas de mise en page : la place de l'aperçu se vérifie avec rendu")
	else:
		verifier("E-21 : tout l'aperçu tient dans le panneau, coût compris, sans défiler", f._detail.get_content_height() <= f._detail.size.y + 1, "%d / %d px" % [f._detail.get_content_height(), f._detail.size.y])
	await _capture("e21_apercu")
	# Forger : l'aperçu disait juste.
	var eq: Dictionary = A.equipement(id)
	var stats: Dictionary = eq.get("stats", {})
	var attendu := {}
	for s in stats:
		attendu[s] = int(round(float(stats[s]) * A.mult_pour(id, int(c.niveau))))
	var ilvl_apres: int = Qualite.ilvl(id) + 1
	await _action("ui_accept")
	await _attendre(15)
	var reel := {}
	for s in stats:
		reel[s] = int(round(float(stats[s]) * A.mult_forge(id)))
	verifier("E-21 : Entrée forge la pièce (+1)", A.niveau_forge(id) == int(c.niveau), str(A.niveau_forge(id)))
	verifier("E-21 : forger donne ce que l'aperçu montrait (stats et ilvl)", reel == attendu and Qualite.ilvl(id) == ilvl_apres, "%s / %s, ilvl %d" % [str(reel), str(attendu), Qualite.ilvl(id)])
	# Sans assez de poussière : ✗ en rouge.
	P.inventaire["poussiere_cristal"] = 0
	f._remplir()
	await _attendre(5)
	var l2: Array = f._liste.find_children("*", "Button", true, false).filter(func(b): return str(b.text).contains("porté par"))
	l2[0].grab_focus()
	await _attendre(10)
	verifier("E-21 : un ingrédient manquant est en ✗ rouge, avec ce qu'on possède", str(f._detail.text).contains("[color=#f29a8f]✗ ") and str(f._detail.text).contains("(tu en as 0)"), f._detail.get_parsed_text().right(200))
	await _capture("e21_manque")
	# Onglet Recettes : mêmes coches, résultat coloré.
	f._changer(4)
	await _attendre(10)
	var rb: Array = f._liste.find_children("*", "Button", true, false).filter(func(b): return str(b.text).begins_with("Baume"))
	if rb.size() == 1:
		rb[0].grab_focus()
		await _attendre(10)
		var tr := str(f._detail.text)
		verifier("E-21 : Recettes : le baume coloré par sa qualité, ingrédients cochés", tr.contains("[color=#%s]Baume" % Qualite.hexa("baume")) and (tr.contains("✓ ") or tr.contains("✗ ")), f._detail.get_parsed_text().left(200))
		await _capture("e21_recettes")
	else:
		verifier("E-21 : Recettes : la ligne du baume", false, str(f._liste.find_children("*", "Button", true, false).map(func(b): return b.text)))
	await _action("ui_cancel")
	await _attendre(20)
	verifier("E-21 : Échap ferme la forge", not paused)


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
