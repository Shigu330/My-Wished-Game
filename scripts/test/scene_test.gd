extends "res://scripts/monde/zone_base.gd"
## Zone de départ : le Bois de Cendre (formes provisoires).

const ROUTE := "res://scenes/zones/route.tscn"
const PACTE := "res://scenes/pacte/pacte.tscn"
## Le Cercle du Pacte, au bout du sentier, au nord-est du bois.
const CERCLE := Vector3(7.0, 0.0, -21.0)


func _init() -> void:
	points_arrivee["depuis_route"] = Vector3(0.0, 1.0, -24.0)
	points_arrivee["cercle"] = CERCLE + Vector3(-2.5, 1.0, 1.5)


func _construire_decor() -> void:
	var tronc_mat := _materiau(Color(0.38, 0.27, 0.20))
	var feuille_mat := _materiau(Color(0.20, 0.38, 0.26))
	var roche_mat := _materiau(Color(0.50, 0.50, 0.54))

	# Chemin vers le nord, jusqu'au passage.
	_ajouter_bande(Vector3(0.0, 0.0, -15.0), Vector2(3.0, 30.0), Color(0.55, 0.45, 0.32))

	# Graine fixe : la forêt est la même à chaque lancement.
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 330
	for i in 45:
		var pos := Vector3(hasard.randf_range(-27.0, 27.0), 0.0, hasard.randf_range(-27.0, 27.0))
		if pos.length() < 5.0 or absf(pos.x) < 3.0 or pos.distance_to(CERCLE) < 5.0:
			continue  # clairière au départ, chemin et Cercle dégagés
		_ajouter_arbre(pos, hasard.randf_range(0.8, 1.5), tronc_mat, feuille_mat)
	for i in 12:
		var pos := Vector3(hasard.randf_range(-25.0, 25.0), 0.0, hasard.randf_range(-25.0, 25.0))
		if absf(pos.x) > 2.5:
			_ajouter_roche(pos, hasard.randf_range(0.3, 0.8), roche_mat)

	var pacte_fait: bool = Partie.drapeaux.get("pacte_fait", false)
	var lignes_ysolde := PackedStringArray([
		"Halte, voyageur. Peu de gens s'aventurent encore dans le Bois de Cendre.",
		"Les éclaireurs de l'Empire ont été vus au nord. Ils cherchent les anciens cristaux.",
		"Si tu comptes partir à l'aventure, il te faudra un compagnon. Une créature liée à toi.",
		"Le Cercle du Pacte se dresse au bout du sentier, au nord-est. Va y lier tes compagnons.",
	])
	if pacte_fait:
		lignes_ysolde = PackedStringArray([
			"Les pierres du Cercle ont brillé cette nuit. Le pacte est scellé, alors.",
			"Prends soin de tes compagnons. Ils grandiront avec ce que tu leur apprendras.",
			"Le chemin au nord mène à la route marchande. Bonne chance.",
		])
	_ajouter_pnj("Ysolde, garde-forestière", lignes_ysolde, Vector3(3.0, 0.0, -3.0), Color(0.30, 0.45, 0.70))

	# Le Cercle du Pacte : un anneau de pierres levées.
	for i in 7:
		var angle := TAU * i / 7.0
		var pierre := MeshInstance3D.new()
		var boite := BoxMesh.new()
		boite.size = Vector3(0.6, 1.8 + 0.3 * (i % 2), 0.5)
		boite.material = roche_mat
		pierre.mesh = boite
		pierre.position = CERCLE + Vector3(cos(angle) * 2.2, boite.size.y / 2.0, sin(angle) * 2.2)
		pierre.rotation.y = -angle
		add_child(pierre)
	_ajouter_bande(CERCLE + Vector3(0.0, 0.01, 0.0), Vector2(3.0, 3.0), Color(0.45, 0.42, 0.48) if not pacte_fait else Color(0.62, 0.52, 0.30))
	if pacte_fait:
		_ajouter_lieu("Cercle du Pacte", PackedStringArray(["Les pierres sont tièdes. Le pacte de tes quatre héros est scellé."]),
			CERCLE, "E : examiner", Callable())
	else:
		_ajouter_lieu("Cercle du Pacte", PackedStringArray([
			"Sept pierres levées, une par élément. Au centre, la terre est nue et tiède.",
			"Quand tes quatre héros entrent dans le cercle, les pierres se mettent à luire…",
		]), CERCLE, "E : entrer dans le cercle", func():
			Partie.sauver(scene_file_path, heros.global_position)
			get_tree().change_scene_to_file.call_deferred(PACTE))

	# Bêtes sauvages : on peut les apprivoiser en combat. Elles reviennent au prochain lancement.
	_ajouter_ennemi("foret_renard", Vector3(-9.0, 0.0, -9.0), "renard_sauvage")
	_ajouter_ennemi("foret_sangliers", Vector3(-11.0, 0.0, 9.0), "sangliers_sauvages")

	_ajouter_passage(Vector3(0.0, 1.0, -28.5), Vector3(4.0, 2.0, 2.0), ROUTE, "depuis_foret", "Route marchande")
