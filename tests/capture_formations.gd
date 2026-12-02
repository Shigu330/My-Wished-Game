extends SceneTree
## Captures du lot Formations (SUIVI P-151) : le choix de cible avec les cibles hors de portée grisées et leur raison,
## l'infobulle de « Changer de rangée » (vrais %), puis le héros qui marche jusqu'à la rangée arrière.
## Lancer (fenêtre) : godot --path . -s res://tests/capture_formations.gd -- <dossier de sortie>
## Le sergent Dabrel et sa patrouille (son arbalétrier est en rangée arrière), Kael et Aren niveau 6. Ne touche ni à la sauvegarde
## ni aux options (Partie.sans_sauvegarde, options en mémoire).
var P
var sortie := "user://captures_formations/"


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	var O = load("res://scripts/systeme/options.gd")
	O.sans_ecriture = true
	O._lu = true
	O._valeurs = O.DEFAUTS.duplicate(true)
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.emplacement = 9
	load("res://scripts/systeme/donnees.gd").assurer()
	P.reinitialiser()
	P.equipe = ["kael", "aren"]
	P.mode_solo = "recrutement"
	P.drapeaux["pacte_fait"] = true
	var V = load("res://scripts/systeme/voies.gd")
	for h in P.equipe:
		V.etat(h).niveau = 6
	root.size = Vector2i(1280, 720)
	_derouler.call_deferred()


func _capturer(nom: String) -> void:
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png(sortie + nom)
	print("CAPTURE ", sortie + nom)


func _derouler() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	P.combat_groupe = "sergent_dabrel"
	var arene = load("res://scenes/combat/arene.tscn").instantiate()
	root.add_child(arene)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		await process_frame
		var c = arene._c_au_menu
		if c != null and not c.creature:
			break
		if c != null:
			arene.soumettre_action(arene._action_auto(c))
	var h = arene._c_au_menu
	if h == null:
		print("FIN : pas de héros au menu")
		quit(1)
		return
	# Le groupe tire ses ennemis au hasard : s'il n'y a personne en rangée arrière, l'un d'eux y passe (l'action du lot).
	var ennemis: Array = arene.combattants.filter(func(x): return x.camp == "ennemis" and x.vivant())
	if ennemis.size() >= 2 and not ennemis.any(func(x): return x.rangee == "arriere"):
		await arene._changer_rangee(ennemis[-1], "arriere")
	# 1. Choix de cible d'un coup au corps à corps : l'arrière grisé, avec la raison.
	arene._menu_cibles(h, "attaque")
	await process_frame
	var grise: Button = null
	for b in arene.find_children("*", "Button", true, false):
		if (b as Button).disabled and (b as Button).is_visible_in_tree():
			grise = b
	if grise:
		grise.grab_focus()
		grise.focus_entered.emit()
	await _capturer("cibles_hors_portee.png")
	# 2. Infobulle de « Changer de rangée ».
	arene._menu_competences(h)
	await process_frame
	arene._montrer_fiche(arene._fiche_competence(h, arene._comp_de(h, "changer_rangee")) + "\n\n" + arene._fiche_combattant(h))
	arene._fiche_panneau.visible = true
	await _capturer("infobulle_changer_rangee.png")
	arene._fiche_panneau.visible = false
	# 3. Le héros marche jusqu'à la rangée arrière.
	arene.soumettre_action(arene._action(h, "changer_rangee", h))
	await create_timer(0.3).timeout
	await _capturer("changer_rangee_pendant.png")
	await create_timer(1.2).timeout
	await _capturer("changer_rangee_apres.png")
	print("FIN : " + sortie)
	quit()
