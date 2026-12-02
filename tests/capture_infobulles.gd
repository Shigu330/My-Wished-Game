extends SceneTree
## Captures des infobulles du menu Équipe (demande de jonathan du 02/12) : la souris posée sur une stat,
## un effet spécial, une ligne « par élément » et une ligne de Voies de Lys ; l'infobulle s'ouvre,
## le bas de page reste visible. Fenêtre à la résolution et à la taille de texte des options du joueur
## (lues sans les écrire).
## Lancer (fenêtre, il faut le vrai rendu) : godot --path . -s res://tests/capture_infobulles.gd -- <dossier de sortie>
## Prend infobulle_stat, infobulle_effet, infobulle_element, infobulle_voie, infobulle_voie_fermee, voies_page (.png).
## Ne touche ni à la sauvegarde ni aux options : Partie.sans_sauvegarde, emplacement 9.

var P
var m = null
var sortie := "user://captures_infobulles/"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/combat/elements.gd").charger()
	P.reinitialiser()
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	var Creature = load("res://scripts/creatures/creature.gd")
	var betes := {"aren": "renard_roux", "kael": "ours_brun", "lys": "rainette", "sena": "chouette_effraie"}
	for h in betes:
		var cr: Dictionary = Creature.nouvelle(betes[h])
		if not cr.is_empty():
			P.etat_heros(h).creature = cr
	_derouler.call_deferred()


func _attendre(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0:
		await process_frame


## Résolution et taille de texte du joueur, lues dans ses options (jamais écrites).
func _reglages() -> Array:
	var O = load("res://scripts/systeme/options.gd")
	var r := str(O.valeur("resolution")).split("x")
	var taille := Vector2i(1280, 720)
	if r.size() == 2:
		taille = Vector2i(int(r[0]), int(r[1]))
	return [taille, clampf(float(O.valeur("taille_texte")) / 100.0, 1.0, 1.3)]


func _derouler() -> void:
	var rg := _reglages()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_size(rg[0])
	root.size = rg[0]
	root.content_scale_factor = rg[1]
	print("INFOBULLES fenêtre %s, texte %d %%" % [str(rg[0]), int(rg[1] * 100)])
	m = load("res://scripts/menu/menu_equipe.gd").new()
	m.selection_depart = "lys"
	root.add_child(m)
	await _attendre(1.5)
	m._choisir_onglet(m.ONGLETS.find("Statistiques"))
	await _attendre(0.6)
	await _survoler(_ligne_stat(func(st): return st != "" and not st.contains(":")), "infobulle_stat")
	await _survoler(_ligne_stat(func(st): return st.begins_with("sp:")), "infobulle_effet")
	await _survoler(_ligne_stat(func(st): return st.begins_with("el:")), "infobulle_element")
	m._choisir_onglet(m.ONGLETS.find("Voies"))
	await _attendre(0.6)
	var voie: Button = null
	for b in m._contenu.find_children("*", "Button", true, false):
		if b.visible and b.has_method("_make_custom_tooltip"):
			voie = b
			break
	await _survoler(voie, "infobulle_voie")
	var fermee: Button = null
	for b in m._contenu.find_children("*", "Button", true, false):
		if not b.visible:
			continue
		for l in b.find_children("*", "Label", true, false):
			if (l as Label).text.contains("fermée"):
				fermee = b
		if fermee:
			break
	await _survoler(fermee, "infobulle_voie_fermee")
	# La page Voies sans infobulle : marge du cadre du bas et ligne d'aide (touches).
	Input.warp_mouse(Vector2(4, 4))
	await _attendre(0.8)
	root.get_texture().get_image().save_png(sortie + "voies_page.png")
	print("INFOBULLES OK : " + sortie)
	quit()


func _ligne_stat(filtre: Callable) -> Button:
	for b in m._contenu.find_children("*", "Button", true, false):
		if b.visible and filtre.call(str(b.get_meta("stat", ""))):
			return b
	return null


## Pose la souris au milieu de la ligne (comme un joueur), attend l'infobulle, capture.
func _survoler(b: Button, nom: String) -> void:
	if b == null:
		print("INFOBULLES pas de ligne pour " + nom)
		return
	# La ligne bien à l'écran d'abord (la liste défile).
	b.grab_focus()
	await _attendre(0.3)
	var centre: Vector2 = b.get_global_rect().get_center()
	var ecran := centre * root.content_scale_factor
	Input.warp_mouse(ecran)
	var ev := InputEventMouseMotion.new()
	ev.position = ecran
	ev.global_position = ecran
	root.push_input(ev)
	await _attendre(1.4)
	root.get_texture().get_image().save_png(sortie + nom + ".png")
	print("INFOBULLES capture %s (ligne « %s »)" % [nom, str(b.get_meta("stat", b.text))])
