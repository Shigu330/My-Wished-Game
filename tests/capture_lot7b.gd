extends SceneTree
## Captures du lot 7b : le rôdeur de l'étage 1, le rappel « Précédemment… », la forge au-delà du rang
## et le Registre des Pactes au menu principal.
## Lancer : godot --path . -s res://tests/capture_lot7b.gd -- <dossier de sortie>
## Ne touche ni à la sauvegarde ni aux options.
var n := 0
var P
var Cam
var sortie := "user://"
var _forge = null
var _menu := false


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	Cam = load("res://scripts/joueur/camera_suivi.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["kael"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_etage_1"] = true
	P.drapeaux["quete_baies_pernelle"] = "en_cours"
	P.drapeaux["quete_lettre_odile"] = "en_cours"
	P.drapeaux["sort_mere_racine"] = "libere"
	P.drapeaux["sort_ondoire"] = "honore"
	P.temps_jeu = 3.0 * 3600 + 42 * 60
	P.aller(self, "res://scenes/etages/etage_1.tscn", "")


func _process(_d):
	n += 1
	if _menu:
		if n == 60:
			current_scene._afficher_registre()
		if n == 120:
			_shot("registre")
			quit()
		return false
	var sc = current_scene
	if sc == null or sc.get("heros") == null:
		return false
	if n == 120:
		var rod: Node3D = null
		for z in sc.find_children("*", "Node3D", true, false):
			if z.has_meta("id_ennemi") and str(z.get_meta("id_ennemi")) == "rodeur_etage_1":
				rod = z
		if rod:
			sc.heros.global_position = rod.global_position + Vector3(0, 1, 7)
		else:
			print("Rôdeur introuvable")
		Cam.inclinaison = 22.0
		Cam.angle = 0.0
	if n == 420:
		_shot("rodeur_etage_1")
		var Prec = load("res://scripts/interface/precedemment.gd")
		var p = Prec.new(Prec.rappel("Étage 1 · L'Étang"))
		root.add_child(p)
		p._scene_depart = null
	if n == 450:
		_shot("precedemment")
		for c in root.get_children():
			if c.get_script() == load("res://scripts/interface/precedemment.gd"):
				c.queue_free()
		P.drapeaux["fin_tour"] = "aube"
		P.argent = 99999
		P.inventaire["epee_fer"] = 1
		P.inventaire["cristal_pur"] = 4
		P.inventaire["poussiere_cristal"] = 30
		P.artisanat["epee_fer"] = {"forge": load("res://scripts/systeme/artisanat.gd").forge_max_rang("epee_fer")}
		_forge = load("res://scripts/systeme/forge.gd").new()
		_forge.nom_forgeron = "Orin, forgeron cavé"
		_forge.limite = 10
		sc.add_child(_forge)
	if n == 490 and _forge:
		_forge._sel = "epee_fer"
		_forge._montrer("epee_fer")
	if n == 530:
		_shot("forge_au_dela")
		paused = false
		_menu = true
		n = 0
		change_scene_to_file("res://scenes/menu/menu_principal.tscn")
	return false


func _shot(nom: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(sortie + nom + ".png")
	print("CAPTURE OK : ", nom)
