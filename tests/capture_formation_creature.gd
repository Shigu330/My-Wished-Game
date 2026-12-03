extends SceneTree
## Capture de la Formation propre aux créatures (02/12) : fiche de la créature de Lys dans le menu Équipe,
## la souris sur « Rangée avant » (infobulle de l'effet), puis la même fiche après le choix.
## Lancer (fenêtre) : godot --path . -s res://tests/capture_formation_creature.gd -- <dossier de sortie>
## Prend formation_creature_avant_choix, formation_creature_infobulle, formation_creature_choisie (.png).
## Ne touche ni à la sauvegarde ni aux options : Partie.sans_sauvegarde, emplacement 9.

var P
var sortie := "user://captures_formation/"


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


func _menu():
	for x in root.get_children():
		if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd") and not x.is_queued_for_deletion():
			return x
	return null


func _derouler() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1280, 720)
	var m = load("res://scripts/menu/menu_equipe.gd").new()
	m.selection_depart = "creature_lys"
	root.add_child(m)
	await _attendre(1.5)
	root.get_texture().get_image().save_png(sortie + "formation_creature_avant_choix.png")
	var bouton: Button = null
	for b in m._portrait.find_children("*", "Button", true, false):
		if str(b.get_meta("cle", "")) == "formation_creature_avant":
			bouton = b
	if bouton:
		var ecran := bouton.get_global_rect().get_center() * root.content_scale_factor
		Input.warp_mouse(ecran)
		var ev := InputEventMouseMotion.new()
		ev.position = ecran
		ev.global_position = ecran
		root.push_input(ev)
		await _attendre(1.4)
		root.get_texture().get_image().save_png(sortie + "formation_creature_infobulle.png")
		bouton.pressed.emit()
		await _attendre(1.2)
		Input.warp_mouse(Vector2(20, 700))
		await _attendre(0.4)
		root.get_texture().get_image().save_png(sortie + "formation_creature_choisie.png")
	print("FORMATION rangée de la créature de Lys : %s (choisie : %s)" % [str(P.creature("lys").get("rangee", "-")), str(P.creature("lys").has("rangee"))])
	print("FORMATION OK : " + sortie)
	quit()
