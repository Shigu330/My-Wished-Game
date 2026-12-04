extends SceneTree
## Captures des gestes de combat des héros (SUIVI P-48) : un combat de l'étage 1 (patrouille impériale), Kael
## joue l'attaque à l'arme, le sort, le coup reçu, l'esquive et le K.O., vus de la caméra du combat et de près
## (trois quarts). La capture est prise au milieu du geste.
## Lancer (fenêtre, il faut le vrai rendu) : godot --path . -s res://tests/capture_gestes_combat.gd -- <dossier de sortie> [héros] [arme]
## Par défaut Kael et son arme de départ ; ex. « sena arc_corne » : Sena, un arc équipé (P-153).
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde, options en mémoire).

const GESTES := [["Attack", "attaque"], ["Sort", "sort"], ["Hit", "coup_recu"], ["Esquive", "esquive"], ["Death", "ko"]]

var P
var arene
var sortie := "user://captures_gestes/"
var heros := "kael"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		heros = args[1]
	DirAccess.make_dir_recursive_absolute(sortie)
	var O = load("res://scripts/systeme/options.gd")
	O.sans_ecriture = true
	O._lu = true
	O._valeurs = O.DEFAUTS.duplicate(true)
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/combat/elements.gd").charger()
	P.reinitialiser()
	P.equipe = [heros]
	if args.size() > 2:
		var V = load("res://scripts/systeme/voies.gd")
		V.etat(heros).niveau = 13
		V.etat(heros).equipement["arme"] = args[2]
	root.size = Vector2i(1280, 720)
	_derouler.call_deferred()


func _attendre(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0:
		await process_frame


func _derouler() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	P.combat_groupe = "patrouille_imperiale"
	arene = load("res://scenes/combat/arene.tscn").instantiate()
	root.add_child(arene)
	# Le combat attend Kael : le menu ouvert, le temps est suspendu, on joue les gestes à la main.
	var t0 := Time.get_ticks_msec()
	while arene._c_au_menu == null and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	var kael = null
	for x in arene.combattants:
		if x.camp == "heros" and not x.creature:
			kael = x
	if kael == null or kael.noeud == null:
		print("GESTES pas de Kael")
		quit(1)
		return
	var cam: Camera3D = root.get_camera_3d()
	var vue_combat := cam.global_transform
	var k: Vector3 = kael.noeud.global_position
	for g in GESTES:
		for vue in ["combat", "pres"]:
			if vue == "combat":
				cam.global_transform = vue_combat
			else:
				cam.global_position = k + Vector3(2.2 * signf(-k.x if absf(k.x) > 0.1 else 1.0), 1.5, 2.4)
				cam.look_at(k + Vector3(0, 1.0, 0))
			# Grand lot v20 : de près, le nom au-dessus de la tête (Label3D) sortait de l'image par le haut.
			# La vue « pres » montre le geste : on cache les noms, la vue « combat » les garde.
			for l in kael.noeud.find_children("*", "Label3D", true, false):
				(l as Label3D).visible = vue == "combat"
			arene._animer(kael, g[0], false)
			await _attendre(0.45 if g[0] != "Death" else 1.2)
			root.get_texture().get_image().save_png(sortie + "geste_%s%s_%s.png" % ["" if heros == "kael" else heros + "_", g[1], vue])
			print("GESTES %s (%s) : %s" % [g[1], vue, str(kael.noeud.get_meta("geste", "?"))])
			arene._animer(kael, "Idle", false)
			await _attendre(0.3)
	cam.global_transform = vue_combat
	print("GESTES OK : " + sortie)
	quit()
