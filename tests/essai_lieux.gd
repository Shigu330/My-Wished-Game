extends SceneTree
## Essais en jeu E-12 (P-73, P-74, P-80) et E-14 (P-75, P-76, P-83), joués par l'IA dans le vrai jeu :
## - E-12 : du Poste, passer la porte de l'arbre (La Montée), puis monter l'escalier du sommet vers l'étage 2 :
##   à chaque arrivée, le héros et la caméra tournent le dos au passage ; au Gouffre (étage 2), longer le bord
##   est près du feu de camp : un muret de rochers visible arrête le héros ; menu Équipe › Voies, une Voie
##   au seuil de Maîtrise sans le niveau : « niveau N requis ».
## - E-14 : au Bois de Cendre, les buissons du décor sont sans fleurs et un sureau en fleurs se cueille ;
##   à la Montée, palier des cristaux : le coffre est au nord, loin des cristaux, et le rocher du coin arrête
##   le héros ; au Gouffre, on va à pied de la jetée à l'îlot par le ponton ; aux Galeries (étage 3), on
##   parle au prisonnier du cachot à travers la grille.
## Posés directement : Dabrel et la Mère-Racine battus (libérée), lianes de la Montée ouvertes, le serpent du
## Gouffre battu, Kael niveau 12 avec 300 de Maîtrise de Lame ; aux Galeries, les rondes sont arrêtées.
## Lancer (fenêtre ou xvfb) : godot --path . -s tests/essai_lieux.gd -- <dossier de sortie>
## Écrit journal.txt et des captures dans le dossier. Code de sortie 1 si un essai échoue.
## Ne touche ni à la sauvegarde ni aux options : Partie.sans_sauvegarde, emplacement 9, options en mémoire.

const POSTE := "res://scenes/zones/poste.tscn"
const MONTEE := "res://scenes/zones/montee.tscn"
const BASSINS := "res://scenes/zones/bassins_rives.tscn"
const GOUFFRE := "res://scenes/zones/gouffre.tscn"
const BOIS := "res://scenes/test/scene_test.tscn"
const GALERIES := "res://scenes/zones/fracture_galeries.tscn"

var P
var Options
var sortie := "user://essai_lieux/"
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
	P.drapeaux = {"pacte_fait": true, "appele_delivre": true, "lianes_montee": true, "sort_mere_racine": "libere", "sort_dabrel": "libere"}
	P.ennemis_vaincus = ["poste_dabrel", "montee_mere_racine", "gouffre_ondoire"]
	P.sans_rencontres = true
	load("res://scripts/systeme/donnees.gd").assurer()
	var V = load("res://scripts/systeme/voies.gd")
	V.etat("kael").niveau = 12
	V.etat("kael").maitrise = {"lame": 300.0}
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
	_ecrire("Essais E-12 et E-14 : %s" % Time.get_datetime_string_from_system())
	if await _aller(BOIS):
		await _essai_bois()
	if await _aller(POSTE):
		await _essai_porte_arbre()
		await _essai_palier_cristaux()
		await _essai_escalier()
	if await _aller(GOUFFRE):
		await _essai_gouffre()
	var m = await _ouvrir_menu()
	if m:
		await _essai_voies(m)
		await _action("ui_cancel")
		await _attendre(20)
	if await _aller(GALERIES):
		await _essai_cachot()
	_fin()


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


## Dos au passage : le regard du héros et celui de la caméra s'éloignent du passage le plus proche.
func _dos_au_passage(zone: Node3D, nom: String) -> void:
	await _attendre(30)
	var h := _heros()
	var plus_pres := Vector3.INF
	var texte := ""
	for e in zone.carte:
		if e is Dictionary and str(e.get("type", "")) == "passage" and e.get("pos") is Vector3:
			var g: Vector3 = zone.to_global(e.pos)
			if g.distance_to(h.global_position) < plus_pres.distance_to(h.global_position):
				plus_pres = g
				texte = str(e.get("texte", ""))
	var vers := plus_pres - h.global_position
	vers.y = 0.0
	var regard: Vector3 = h.modele.global_transform.basis.z if h.get("modele") else -h.global_transform.basis.z
	regard.y = 0.0
	var cam := get_root().get_camera_3d()
	var vue := -cam.global_transform.basis.z if cam else Vector3.ZERO
	vue.y = 0.0
	var d1 := regard.normalized().dot(vers.normalized())
	var d2 := vue.normalized().dot(vers.normalized())
	verifier("E-12 : %s : le héros tourne le dos au passage « %s » (%.1f m)" % [nom, texte, vers.length()], d1 < 0.0, "cos %.2f" % d1)
	verifier("E-12 : %s : la caméra aussi" % nom, d2 < 0.0, "cos %.2f" % d2)
	await _capture("e12_arrivee_" + nom.to_lower().replace(" ", "_").replace("é", "e").replace("'", ""))


## E-12 : Poste → La Montée par la porte de l'arbre.
func _essai_porte_arbre() -> void:
	var poste := _zone(POSTE)
	var porte := Vector3.INF
	for e in poste.carte:
		if e is Dictionary and str(e.get("type", "")) == "passage" and str(e.get("texte", "")) == "La Montée":
			porte = poste.to_global(e.pos)
	verifier("E-12 : la porte de l'arbre est ouverte au Poste, Dabrel battu", porte != Vector3.INF)
	if porte == Vector3.INF:
		return
	var dedans := (poste.global_position - porte)
	dedans.y = 0.0
	await _poser(porte + dedans.normalized() * 4.0)
	await _marcher_vers(porte, 12.0, func(): return str(P.zone).ends_with("montee.tscn"))
	await _jusqua(func(): return _zone(MONTEE) != null and _heros() != null, 20.0)
	await _attendre(40)
	await _finir_dialogues()
	verifier("E-12 : la porte mène à la Montée", _zone(MONTEE) != null, str(P.zone))
	if _zone(MONTEE):
		await _dos_au_passage(_zone(MONTEE), "Montée")


## E-14 : palier des cristaux de la Montée.
func _essai_palier_cristaux() -> void:
	var mo := _zone(MONTEE)
	if mo == null:
		return
	var palier: Vector3 = mo.to_global(mo.PALIER_3)
	var coffre: Node3D = null
	for n in mo.find_children("*", "StaticBody3D", true, false):
		if str(n.get_meta("coffre", "")) == "montee":
			coffre = n
	verifier("E-14 : le coffre du palier des cristaux est là", coffre != null)
	if coffre == null:
		return
	var loc: Vector3 = coffre.global_position - palier
	verifier("E-14 : le coffre est au nord du palier", loc.z < -2.0, "%.1f m" % loc.z)
	var d_min := 99.0
	for l in mo._cristaux:
		d_min = minf(d_min, Vector2(l.global_position.x - coffre.global_position.x, l.global_position.z - coffre.global_position.z).length())
	verifier("E-14 : loin des cristaux (au moins 1,5 m du plus proche)", d_min >= 1.5, "%.1f m" % d_min)
	await _poser(coffre.global_position + Vector3(0, 0, 3.0))
	await _marcher_vers(coffre.global_position, 6.0, func(): return _invite().begins_with("Ouvrir"))
	verifier("E-14 : on va à pied au coffre, « Ouvrir · Coffre »", _invite().begins_with("Ouvrir"), _invite())
	await _capture("e14_coffre_palier")
	# Le rocher du coin : on marche dedans, il arrête le héros.
	var rocher: Node3D = null
	for n in mo.find_children("*", "Node3D", true, false):
		if str(n.get_meta("modele", "")) == "rocher" and Vector2(n.global_position.x - palier.x, n.global_position.z - palier.z).length() < 6.5 and absf(n.global_position.y - palier.y) < 2.0:
			rocher = n
	if rocher == null:
		_ecrire("E-14 : pas de modèle de rocher au palier (modèles absents ?) : rocher non joué")
		return
	var depart := rocher.global_position + (palier - rocher.global_position).normalized() * 2.5
	depart.y = palier.y
	await _poser(depart)
	await _marcher_vers(rocher.global_position, 2.5)
	var h := _heros()
	var d := Vector2(h.global_position.x - rocher.global_position.x, h.global_position.z - rocher.global_position.z).length()
	# Taille visible du rocher (boîte de ses maillages, à plat) : le héros (rayon ~0,3 m) ne doit pas y entrer.
	var ab := AABB()
	var premier := true
	for mi in rocher.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = mi.global_transform * mi.get_aabb()
		ab = b if premier else ab.merge(b)
		premier = false
	var rv := maxf(ab.size.x, ab.size.z) / 2.0
	var cv := Vector2(ab.get_center().x, ab.get_center().z)
	var dv := Vector2(h.global_position.x, h.global_position.z).distance_to(cv)
	_ecrire("E-14 : rocher du palier en %s (palier %s) : visible %.2f × %.2f m, centre visible à %.2f m de son origine ; héros à %.2f m du centre visible" % [
		str((rocher.global_position - palier).snapped(Vector3.ONE * 0.1)), str(palier.snapped(Vector3.ONE * 0.1)), ab.size.x, ab.size.z, cv.distance_to(Vector2(rocher.global_position.x, rocher.global_position.z)), dv])
	verifier("E-14 : le rocher du coin arrête le héros (on ne le traverse plus)", d >= 0.5, "%.2f m du centre du rocher" % d)
	verifier("E-14 : le héros reste hors du rocher visible", dv >= rv + 0.1, "%.2f m du centre, rocher de %.2f m de rayon" % [dv, rv])
	await _capture("e14_rocher_palier")


## E-12 : l'escalier du sommet de la Montée → étage 2, Rives du Bas.
func _essai_escalier() -> void:
	var mo := _zone(MONTEE)
	if mo == null:
		return
	var bas: Vector3 = mo.to_global(mo.SOMMET + Vector3(-mo.TAILLE_SOMMET.x / 2.0 + 2.0, 0.0, 0.0))
	var haut: Vector3 = mo.to_global(mo.SOMMET + Vector3(-mo.TAILLE_SOMMET.x / 2.0 - 9.0, 3.5, 0.0))
	await _poser(bas)
	await _marcher_vers(haut, 15.0, func(): return str(P.zone).ends_with("bassins_rives.tscn"))
	await _jusqua(func(): return _zone(BASSINS) != null and _heros() != null and not _heros().bloque, 30.0)
	await _attendre(40)
	await _finir_dialogues()
	verifier("E-12 : l'escalier mène à l'étage 2 (Rives du Bas)", _zone(BASSINS) != null, str(P.zone))
	if _zone(BASSINS):
		await _dos_au_passage(_zone(BASSINS), "Rives du Bas")


## E-12 et E-14 : le Gouffre. Le bord est près du feu de camp, puis le ponton de la jetée à l'îlot.
func _essai_gouffre() -> void:
	var g := _zone(GOUFFRE)
	if g == null:
		verifier("Le Gouffre se charge", false)
		return
	var feu: Vector3 = g.to_global(g.JETEE + Vector3(4.0, 0.0, 6.0))
	var est := g.to_global(Vector3(g.taille_terrain / 2.0 + 3.0, 0.0, g.JETEE.z + 6.0))
	await _poser(feu + Vector3(1.5, 0, 0))
	var x0 := _heros().global_position.x
	await _marcher_vers(est, 5.0)
	var h := _heros()
	_ecrire("E-12 : vers l'est depuis le feu de camp : x %.1f → %.1f (bord du Gouffre à x %.1f)" % [x0, h.global_position.x, g.to_global(Vector3(g.taille_terrain / 2.0, 0, 0)).x])
	var bord: float = g.to_global(Vector3(g.taille_terrain / 2.0, 0, 0)).x
	verifier("E-12 : en longeant le bord est, le héros reste dans le Gouffre", h.global_position.x < bord, "x %.1f, bord %.1f" % [h.global_position.x, bord])
	var q := PhysicsRayQueryParameters3D.create(h.global_position + Vector3(0, 0.5, 0), h.global_position + Vector3(3.0, 0.5, 0))
	q.exclude = [h.get_rid()]
	var r := h.get_world_3d().direct_space_state.intersect_ray(q)
	var visible := false
	if not r.is_empty() and r.collider is Node:
		var c: Node = r.collider
		visible = not c.find_children("*", "MeshInstance3D", true, false).is_empty() or not c.find_children("*", "MultiMeshInstance3D", true, false).is_empty() or (c.get_parent() and not c.get_parent().find_children("*", "MeshInstance3D", false, false).is_empty())
	verifier("E-12 : ce qui l'arrête à l'est est un décor visible (muret de rochers)", visible, str(r.collider.name) if not r.is_empty() else "rien devant")
	h.regarder_vers(Vector3(1, 0, 0.3))
	await _attendre(40)
	await _capture("e12_gouffre_bord_est")
	# Le ponton : de la jetée à l'îlot, à pied.
	var jetee: Vector3 = g.to_global(g.JETEE)
	var ilot: Vector3 = g.to_global(g.ILOT)
	await _poser(jetee)
	await _marcher_vers(ilot, 25.0, func(): return Vector2(_heros().global_position.x - ilot.x, _heros().global_position.z - ilot.z).length() < g.RAYON_ILOT - 1.5)
	h = _heros()
	var d := Vector2(h.global_position.x - ilot.x, h.global_position.z - ilot.z).length()
	verifier("E-14 : de la jetée, on va à pied sur l'îlot par le ponton", d < g.RAYON_ILOT - 1.0 and h.global_position.y > -0.5, "%.1f m du centre, y %.1f" % [d, h.global_position.y])
	await _capture("e14_ilot_gouffre")


## E-12 : une Voie au seuil de Maîtrise sans le niveau : « niveau N requis ».
func _essai_voies(m) -> void:
	await _onglet(m, "Voies")
	var t := _labels(m._contenu) + " " + _labels(m)
	var re := RegEx.create_from_string("niveau (\\d+) requis")
	var r := re.search(t)
	verifier("E-12 : Lame (300 de Maîtrise, niveau 12) : la ligne dit « niveau N requis »", r != null and r.get_string(1) == "25", r.get_string() if r else t.left(200))
	await _capture("e12_voies_niveau_requis")


## E-14 : Galeries, cachot : on parle au prisonnier à travers la grille.
func _essai_cachot() -> void:
	var ga := _zone(GALERIES)
	if ga == null:
		verifier("Les Galeries se chargent", false)
		return
	for n in ga.find_children("*", "Node", true, false):
		if n.get_script() and str(n.get_script().resource_path).ends_with("ronde.gd"):
			n.process_mode = Node.PROCESS_MODE_DISABLED
	var p := _pnj("Prisonnier du cachot")
	verifier("E-14 : le prisonnier est au cachot", p != null)
	if p == null:
		return
	var cachot: Vector3 = ga.to_global(ga.CACHOT)
	await _poser(cachot + Vector3(0, 0, 8.0))
	await _marcher_vers(p.global_position, 10.0, func(): return _invite().contains("Prisonnier"))
	verifier("E-14 : devant la grille, l'invite parle au prisonnier", _invite().contains("Prisonnier"), _invite())
	await _capture("e14_cachot_grille")
	var lues := await _parler()
	verifier("E-14 : on lui parle à travers la grille", lues.size() >= 1, str(lues.slice(0, 2)))


## E-14 : Bois de Cendre : buissons du décor sans fleurs, un sureau en fleurs se cueille.
func _essai_bois() -> void:
	var bois := _zone(BOIS)
	var decor := 0
	var fleuris_decor := 0
	var sureaux: Array = []
	for n in bois.find_children("*", "Node3D", true, false):
		if str(n.get_meta("modele", "")) == "buisson_fleuri":
			sureaux.append(n)
	# Le décor (buissons, herbes et plantes en groupe) : aucune surface « Flowers » hors des sureaux.
	for n in bois.find_children("*", "GeometryInstance3D", true, false):
		if sureaux.any(func(x): return x == n or x.is_ancestor_of(n)):
			continue
		var me: Mesh = null
		if n is MeshInstance3D:
			me = n.mesh
		elif n is MultiMeshInstance3D and n.multimesh:
			me = n.multimesh.mesh
		if me == null:
			continue
		var nom_buisson := false
		for i in me.get_surface_count():
			var mat := me.surface_get_material(i)
			if mat and mat.resource_name == "Flowers":
				fleuris_decor += 1
			if mat and mat.resource_name.to_lower().contains("leaves"):
				nom_buisson = true
		if nom_buisson:
			decor += 1
	_ecrire("E-14 : Bois : %d maillages de feuillage du décor, %d sureaux en fleurs" % [decor, sureaux.size()])
	verifier("E-14 : les buissons du décor n'ont pas de fleurs (seuls les sureaux en ont)", fleuris_decor == 0 and decor > 0, "%d surfaces fleuries, %d maillages de feuillage" % [fleuris_decor, decor])
	if sureaux.is_empty():
		verifier("E-14 : des sureaux en fleurs au Bois (modèles présents)", false)
		return
	var s: Node3D = sureaux[0]
	await _poser(s.global_position + Vector3(0, 0, 3.0))
	await _marcher_vers(s.global_position, 6.0, func(): return _invite().begins_with("Cueillir"))
	verifier("E-14 : près du sureau en fleurs, l'invite dit « Cueillir »", _invite().begins_with("Cueillir"), _invite())
	await _capture("e14_sureau")
	var avant := int(P.inventaire.get("baie_sureau", 0))
	await _action("interagir")
	await _secondes(1.0)
	await _finir_dialogues()
	verifier("E-14 : il se cueille (une baie de sureau)", int(P.inventaire.get("baie_sureau", 0)) == avant + 1, str(P.inventaire.get("baie_sureau", 0)))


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
