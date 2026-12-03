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
	# 0. Placement des deux camps : la rangée avant devant, la rangée arrière derrière.
	for x in arene.combattants:
		print("RANGEE %s (%s) : %s, x = %.1f" % [x.nom, x.camp, x.rangee, (x.noeud as Node3D).position.x if x.noeud else 0.0])
	await _capturer("placement_debut.png")
	# 0 bis. Infobulle d'une attaque au corps à corps : « Atteint : … ».
	arene._montrer_fiche(arene._fiche_competence(h, arene._comp_de(h, "attaque")) + "\n\n" + arene._fiche_combattant(h))
	arene._fiche_panneau.visible = true
	await _capturer("infobulle_atteint.png")
	arene._fiche_panneau.visible = false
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
	# 3. La touche « Changer de rangée » (G par défaut) : le héros marche jusqu'à la rangée arrière.
	var ev := InputEventAction.new()
	ev.action = "changer_rangee"
	ev.pressed = true
	Input.parse_input_event(ev)
	await create_timer(0.3).timeout
	await _capturer("changer_rangee_pendant.png")
	await create_timer(1.2).timeout
	await _capturer("changer_rangee_apres.png")
	print("RANGEE après la touche : %s en %s" % [h.nom, h.rangee])
	# 4. Son tour suivant : R (répéter le tour) rejoue « vers l'arrière » ; il y est déjà, l'ordre n'est plus possible.
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		await process_frame
		var c = arene._c_au_menu
		if c == h:
			break
		if c != null and c != h:
			arene.soumettre_action(arene._action_auto(c))
	if arene._c_au_menu == h:
		var r := InputEventAction.new()
		r.action = "repeter_tour"
		r.pressed = true
		Input.parse_input_event(r)
		await create_timer(0.6).timeout
		print("JOURNAL après R : " + " | ".join(arene._lignes_journal.slice(maxi(0, arene._lignes_journal.size() - 3))))
		await _capturer("repeter_apres_rangee.png")
	print("FIN : " + sortie)
	quit()
