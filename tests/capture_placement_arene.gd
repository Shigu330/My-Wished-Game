extends SceneTree
## Captures du placement dans l'arène (SUIVI P-148) : l'équipe complète (4 héros et leurs créatures) contre
## quelques groupes de l'étage 1 et des étages suivants, vus de la caméra du combat. Aucun corps ne doit en
## traverser ni en cacher un autre, et tout le monde doit rester dans l'arène.
## Lancer (fenêtre, il faut le vrai rendu) : godot --path . -s res://tests/capture_placement_arene.gd -- <dossier de sortie>
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde, options en mémoire).

const GROUPES := ["patrouille_imperiale", "garnison_carreau", "garnison_qg", "legate_morne"]
## La plus grosse espèce pour les 4 créatures (cas le plus large) si « ours » est donné en 2e argument.
var ours := false

var P
var sortie := "user://captures_placement/"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	ours = args.size() > 1 and args[1] == "ours"
	DirAccess.make_dir_recursive_absolute(sortie)
	var O = load("res://scripts/systeme/options.gd")
	O.sans_ecriture = true
	O._lu = true
	O._valeurs = O.DEFAUTS.duplicate(true)
	if args.size() > 2 and args[2].contains("x"):
		O._valeurs["resolution"] = args[2]  # en mémoire seulement : le jeu remet la fenêtre à cette taille
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/combat/elements.gd").charger()
	root.size = Vector2i(1280, 720)
	_derouler.call_deferred()


func _attendre(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0:
		await process_frame


func _derouler() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# 3e argument : taille de fenêtre (ex. 1280x800 pour le 16:10).
	var args := OS.get_cmdline_user_args()
	if args.size() > 2 and args[2].contains("x"):
		var t := Vector2i(int(args[2].get_slice("x", 0)), int(args[2].get_slice("x", 1)))
		DisplayServer.window_set_size(t)
		root.size = t
		await _attendre(0.5)
	var Creature = load("res://scripts/creatures/creature.gd")
	for g in GROUPES:
		P.reinitialiser()
		P.equipe = ["aren", "kael", "lys", "sena"]
		var betes := {"aren": "renard_roux", "kael": "ours_brun", "lys": "rainette", "sena": "chouette_effraie"}
		if ours:
			betes = {"aren": "ours_brun", "kael": "ours_brun", "lys": "ours_brun", "sena": "ours_brun"}
		for h in betes:
			var cr: Dictionary = Creature.nouvelle(betes[h])
			if not cr.is_empty():
				P.etat_heros(h).creature = cr
		P.combat_groupe = g
		# Grand lot v20 : la Garde de la Légate (VIT 20) ouvrait le combat du QG et avait déjà frappé à la
		# capture (Renard roux vaincu, menu vide). Le placement se voit avant tout coup : attaque surprise,
		# le groupe ouvre, et on attend le menu du premier héros (20 s au plus).
		P.combat_surprise = true
		var arene = load("res://scenes/combat/arene.tscn").instantiate()
		root.add_child(arene)
		await _attendre(2.5)
		var t0 := Time.get_ticks_msec()
		while arene._c_au_menu == null and Time.get_ticks_msec() - t0 < 20000:
			await process_frame
		await _attendre(0.3)
		var taille := DisplayServer.window_get_size()
		root.get_texture().get_image().save_png(sortie + "placement_%s%s_%dx%d.png" % [g, "_ours" if ours else "", taille.x, taille.y])
		print("PLACEMENT %s : mal cadrés %s" % [g, str(arene.cadrage_libre())])
		print("PLACEMENT %s : %s" % [g, ", ".join(arene.combattants.map(func(c): return "%s %s" % [c.nom, str((c.noeud as Node3D).position.snapped(Vector3(0.1, 0.1, 0.1))) if c.noeud else "-"]))])
		arene.queue_free()
		await _attendre(0.3)
	print("PLACEMENT OK : " + sortie)
	quit()
