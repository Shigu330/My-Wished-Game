extends "res://scripts/monde/zone_base.gd"
## Deuxième zone : la route marchande (formes provisoires).

const FORET := "res://scenes/test/scene_test.tscn"


func _init() -> void:
	couleur_sol = Color(0.50, 0.55, 0.34)
	vie = {"herbes": 600, "fleurs": 110, "papillons": 7, "betes": 3, "couleur_herbe": Color(0.42, 0.52, 0.28)}
	points_arrivee["depart"] = Vector3(0.0, 1.0, 24.0)
	points_arrivee["depuis_foret"] = Vector3(0.0, 1.0, 24.0)
	points_arrivee["depuis_poste"] = Vector3(0.0, 1.0, -24.0)


func _construire_decor() -> void:
	var tronc_mat := _materiau(Color(0.40, 0.30, 0.22))
	var feuille_mat := _materiau(Color(0.32, 0.45, 0.25))
	var roche_mat := _materiau(Color(0.56, 0.54, 0.50))
	var bois_mat := _materiau(Color(0.48, 0.36, 0.24))

	# La route traverse la zone du sud au nord.
	_ajouter_bande(Vector3.ZERO, Vector2(4.0, 60.0), Color(0.62, 0.52, 0.38))

	# Clôtures de part et d'autre de la route.
	for z in range(-26, 27, 4):
		for x in [-4.0, 4.0]:
			var poteau := MeshInstance3D.new()
			var boite := BoxMesh.new()
			boite.size = Vector3(0.2, 1.0, 0.2)
			boite.material = bois_mat
			poteau.mesh = boite
			poteau.position = Vector3(x, 0.5, z)
			add_child(poteau)
			var barre := MeshInstance3D.new()
			var planche := BoxMesh.new()
			planche.size = Vector3(0.1, 0.12, 4.0)
			planche.material = bois_mat
			barre.mesh = planche
			barre.position = Vector3(x, 0.75, z + 2.0)
			add_child(barre)

	var hasard := RandomNumberGenerator.new()
	hasard.seed = 451
	for i in 18:
		var cote := -1.0 if i % 2 == 0 else 1.0
		var pos := Vector3(cote * hasard.randf_range(8.0, 27.0), 0.0, hasard.randf_range(-27.0, 27.0))
		_ajouter_arbre(pos, hasard.randf_range(0.9, 1.4), tronc_mat, feuille_mat)
	for i in 10:
		var cote := -1.0 if i % 2 == 0 else 1.0
		_ajouter_roche(Vector3(cote * hasard.randf_range(6.0, 26.0), 0.0, hasard.randf_range(-26.0, 26.0)), hasard.randf_range(0.4, 1.0), roche_mat)

	_ajouter_pnj("Bastien, marchand ambulant", PackedStringArray([
		"Ah, un client ! Enfin, un voyageur, en tout cas.",
		"Depuis que l'Empire tient le chemin de la Montée, plus personne ne passe par ici.",
		"Je n'ai rien à vendre pour l'instant. Mais repasse plus tard, qui sait ?",
	]), Vector3(-2.0, 0.0, 6.0), Color(0.70, 0.55, 0.25))

	_ajouter_ennemi("route_patrouille_1", Vector3(0.0, 0.0, -6.0), "patrouille_imperiale")

	_ajouter_passage(Vector3(0.0, 1.0, 28.5), Vector3(5.0, 2.0, 2.0), FORET, "depuis_route", "Bois de Cendre")
	_ajouter_passage(Vector3(0.0, 1.0, -28.5), Vector3(5.0, 2.0, 2.0), "res://scenes/zones/poste.tscn", "depuis_route", "Poste impérial")
