extends "res://scripts/monde/zone_base.gd"
## Zone de départ : le Bois de Cendre (formes provisoires).

const ROUTE := "res://scenes/zones/route.tscn"


func _init() -> void:
	points_arrivee["depuis_route"] = Vector3(0.0, 1.0, -24.0)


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
		if pos.length() < 5.0 or absf(pos.x) < 3.0:
			continue  # clairière au départ et chemin dégagé
		_ajouter_arbre(pos, hasard.randf_range(0.8, 1.5), tronc_mat, feuille_mat)
	for i in 12:
		var pos := Vector3(hasard.randf_range(-25.0, 25.0), 0.0, hasard.randf_range(-25.0, 25.0))
		if absf(pos.x) > 2.5:
			_ajouter_roche(pos, hasard.randf_range(0.3, 0.8), roche_mat)

	_ajouter_pnj("Ysolde, garde-forestière", PackedStringArray([
		"Halte, voyageur. Peu de gens s'aventurent encore dans le Bois de Cendre.",
		"Les éclaireurs de l'Empire ont été vus au nord. Ils cherchent les anciens cristaux.",
		"Si tu comptes partir à l'aventure, il te faudra un compagnon. Une créature liée à toi.",
		"Le chemin au nord mène à la route marchande. Bonne chance.",
	]), Vector3(3.0, 0.0, -3.0), Color(0.30, 0.45, 0.70))

	_ajouter_passage(Vector3(0.0, 1.0, -28.5), Vector3(4.0, 2.0, 2.0), ROUTE, "depuis_foret", "Route marchande")
