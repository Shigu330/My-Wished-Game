extends "res://scripts/monde/zone_base.gd"
## Étage 7 · Le Village du Faîte : on sort de l'escalier de cristal dans l'herbe haute du sommet.
## Les Faîtiers vivent sous la Légate depuis vingt ans et s'y sont habitués. Orane, leur doyenne,
## ne parle pas de liberté ; elle parle des bêtes du sommet, que les dompteurs enferment au nord.

const Quetes := preload("res://scripts/systeme/quetes.gd")
const Boutique := preload("res://scripts/systeme/boutique.gd")
const ENCLOS := "res://scenes/zones/faite_enclos.tscn"
const ESCALIER := Vector3(20.0, 0.0, 21.0)
const PLACE := Vector3(8.0, 0.0, -2.0)


func _init() -> void:
	couleur_sol = Color(0.48, 0.55, 0.32)
	vie = {"herbes": 420, "fleurs": 120, "plantes": 22, "papillons": 8, "lucioles": 4, "betes": 2, "oiseaux": 6,
		"couleur_herbe": Color(0.52, 0.62, 0.32),
		"faune_sol": [["bouc", "neutre", 21, 22], ["cerf_elaphe", "neutre", 21, 22]],
		"faune_air": [["aigle_royal", "neutre", 22, 23], ["martinet_noir", "proie", 21, 22]]}
	bords_fermes = ["ouest"]
	points_arrivee["depart"] = ESCALIER + Vector3(-3.0, 1.0, 0.0)
	points_arrivee["escalier"] = ESCALIER + Vector3(-3.0, 1.0, 0.0)


func _construire_decor() -> void:
	_rumeur("faite")
	var roche_mat := _materiau(Color(0.66, 0.64, 0.58))
	var tronc_mat := _materiau(Color(0.42, 0.34, 0.24))
	var feuille_mat := _materiau(Color(0.46, 0.60, 0.30))
	var h := RandomNumberGenerator.new()
	h.seed = 7701
	_ajouter_bande(Vector3(14.0, 0.0, 21.0), Vector2(14.0, 3.0), Color(0.62, 0.56, 0.42))
	_ajouter_bande(Vector3(8.0, 0.0, 2.0), Vector2(3.0, 40.0), Color(0.62, 0.56, 0.42))
	_ajouter_bande(PLACE, Vector2(18.0, 12.0), Color(0.62, 0.56, 0.42))
	_escalier_arrivee()
	_cristal_palier(ESCALIER + Vector3(-4.0, 0.0, -3.5))
	# Le village : des maisons basses au toit d'herbe, des enclos vides, du foin partout.
	for m in [[PLACE + Vector3(-8.0, 0.0, -9.0), 0.0], [PLACE + Vector3(9.0, 0.0, -9.0), -0.3], [PLACE + Vector3(-10.0, 0.0, 6.0), PI / 2.0], [PLACE + Vector3(12.0, 0.0, 7.0), -PI / 2.0]]:
		_batiment("maison", m[0], m[1], Color(0.62, 0.52, 0.38))
	_batiment("auberge", PLACE + Vector3(-1.0, 0.0, -12.0), 0.0, Color(0.58, 0.48, 0.36))
	for p in [PLACE + Vector3(-5.0, 0.0, 4.0), PLACE + Vector3(5.5, 0.0, 4.5), Vector3(22.0, 0.0, 8.0)]:
		_poser("foin", p, h.randf() * TAU)
	for k in 5:
		_poser("barriere", Vector3(18.0 + k * 2.0, 0.0, -4.0), PI / 2.0)
	_poser("puits", PLACE + Vector3(2.0, 0.0, 1.0), 0.0)
	_poser("etal", PLACE + Vector3(6.0, 0.0, -3.5), PI)
	# Le kiosque de la place, où les Faîtiers vendent le foin et la laine.
	_batiment("kiosque", PLACE + Vector3(-6.5, 0.0, -1.5), 0.3, Color(0.50, 0.38, 0.26))
	for k in 30:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 4.0) or p.distance_to(ESCALIER) < 6.0 or p.distance_to(PLACE) < 16.0:
			continue
		if k % 3 == 0:
			_ajouter_roche(p, h.randf_range(0.6, 1.2), roche_mat)
		else:
			_ajouter_arbre(p, h.randf_range(0.8, 1.2), tronc_mat, feuille_mat)
	_feu_de_camp(ESCALIER + Vector3(-2.0, 0.0, 5.0))
	_orane()
	_reserve()
	_bastien()
	_habitants()
	if not "village_gardes" in Partie.ennemis_vaincus:
		_ajouter_ennemi("village_gardes", PLACE + Vector3(0.0, 0.0, 9.0), "gardes_faite")
	_elite("village_eveille", Vector3(-20.0, 0.0, 22.0), "eveille_faite", {"pano_fourrure_tete": 1, "anneau_aube": 1, "grand_baume": 2, "eclats": 300})
	_gravure("village", PLACE + Vector3(-3.0, 0.0, -4.0), 0.0)
	_coffre("village", Vector3(26.0, 0.0, -26.0), {"grand_baume": 3, "remede": 2, "eclats": 300}, PI)
	_ajouter_passage(Vector3(8.0, 1.0, -28.5), Vector3(4.0, 2.0, 2.0), ENCLOS, "depuis_village", "Les Enclos")


func _escalier_arrivee() -> void:
	var pierre := _materiau(Color(0.70, 0.70, 0.66))
	var corps := StaticBody3D.new()
	corps.position = ESCALIER
	add_child(corps)
	for m in [[Vector3(0.0, 0.5, -2.2), Vector3(5.0, 1.0, 0.6)], [Vector3(0.0, 0.5, 2.2), Vector3(5.0, 1.0, 0.6)], [Vector3(2.5, 0.5, 0.0), Vector3(0.6, 1.0, 5.0)]]:
		var mi := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = m[1]
		bx.material = pierre
		mi.mesh = bx
		mi.position = m[0]
		corps.add_child(mi)
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = m[1]
		col.shape = f
		col.position = m[0]
		corps.add_child(col)
	var fond := MeshInstance3D.new()
	var bf := BoxMesh.new()
	bf.size = Vector3(3.6, 0.02, 3.6)
	bf.material = Silhouettes.lumineux(Color(0.80, 0.95, 0.70), 0.6)
	fond.mesh = bf
	fond.position = Vector3(0.6, 0.01, 0.0)
	corps.add_child(fond)
	_marquer_bati(ESCALIER, Vector2(5.0, 5.0), Color(0.70, 0.70, 0.66))
	_ajouter_lieu("Escalier de cristal", PackedStringArray([
		"Les marches descendent dans l'orage. D'ici, on l'entend à peine.",
		"L'air sent l'herbe chaude et la bête. Au-dessus, le plafond de la tour est si haut qu'on dirait un ciel.",
	]), ESCALIER + Vector3(-1.5, 0.0, 2.8), "E : regarder", Callable(), 1.4)


func _orane() -> void:
	_ajouter_pnj("Orane, doyenne des Faîtiers", PackedStringArray(), PLACE + Vector3(-2.0, 0.0, -1.5), Color(0.78, 0.66, 0.48), 0.0, "pnj_orane",
		"E : parler", func():
			if not Partie.drapeaux.get("orane_vue", false):
				Partie.drapeaux["orane_vue"] = true
				var lignes := [
					"Encore un Appelé. Le dernier est venu il y a vingt ans. Il est monté à la Porte, et on ne l'a plus revu.",
					"Ici, on ne se bat pas. La Légate prend les bêtes et le cristal. Nous, on garde nos maisons. C'est un marché.",
				]
				if str(Partie.drapeaux.get("dilemme_vents", "")) == "dire":
					lignes.append("… Il y a trois semaines, la pierre du village s'est mise à parler. Des voix très vieilles. Depuis, les jeunes regardent les soldats autrement.")
				await _dire("Orane", lignes)
			await Quetes.parler(self, "colliers_faitiers", "Orane"))


func _reserve() -> void:
	_ajouter_pnj("Tiphaine, la réserve", PackedStringArray(), PLACE + Vector3(6.0, 0.0, -2.0), Color(0.66, 0.58, 0.42), 0.0, "pnj_veilleur",
		"E : parler", func(): await Boutique.ouvrir(self, "faite"))
	_enclume_forge("Tiphaine, la réserve", PLACE + Vector3(8.5, 0.0, -1.0), 10)


func _bastien() -> void:
	var sort := str(Partie.drapeaux.get("sort_bastien", ""))
	if sort == "denonce":
		return
	_ajouter_pnj("Bastien, marchand ambulant", PackedStringArray(), PLACE + Vector3(4.0, 0.0, 6.0), Color(0.70, 0.55, 0.25), 0.0, "pnj_bastien",
		"E : parler", func():
			if not Partie.drapeaux.get("bastien_faite", false):
				Partie.drapeaux["bastien_faite"] = true
				if sort == "pardonne":
					await _dire("Bastien", [
						"Le sommet. Le dernier étage. J'ai toujours cru que je finirais ici en traître, avec un rapport dans la poche.",
						"Si tu ouvres la Porte… emmène-moi. Un marchand qui a fait toute la tour, ça doit bien valoir quelque chose, dehors.",
					])
				elif sort == "piege":
					await _dire("Bastien", ["La Légate a reçu mon dernier rapport. Il dit que tu es mort à la Fosse. Elle a ri. Elle ne rit jamais."])
				else:
					await _dire("Bastien", ["Tout en haut ! Il n'y a plus rien au-dessus, à part la Porte. Achète, c'est peut-être la dernière fois."])
			if Quetes.finie("eclat_bastien"):
				await Boutique.ouvrir(self, "bastien")
			else:
				await _dire("Bastien", ["Ma charrette est restée tout en bas. Tant pis pour le commerce."]))


func _habitants() -> void:
	var lignes_jeune := [
		"Les soldats nous paient en sel. On n'en manque plus. On manque de tout le reste.",
		"Ma grand-mère dit qu'avant, les bêtes dormaient dans les maisons. Maintenant, elles dorment dans les enclos de l'Empire.",
	]
	if Quetes.finie("colliers_faitiers"):
		lignes_jeune = ["Le grand bouc est revenu ! Il a mangé le toit de la maison de Bertil. Personne ne s'est plaint."]
	_ajouter_pnj("Jeune Faîtier", PackedStringArray(lignes_jeune), PLACE + Vector3(-6.0, 0.0, 2.0), Color(0.62, 0.55, 0.40), 2.0, "pnj_veilleur")
	_ajouter_pnj("Vieux berger", PackedStringArray([
		"Une Aînée, qu'ils l'appellent. Nous, on l'appelait la Mère. Elle descendait au village au printemps, et toutes les bêtes la suivaient.",
		"Maintenant, elle est enchaînée au pied de la Porte. Ça fait vingt ans que je n'ai pas vu un faon naître ici.",
	]), PLACE + Vector3(10.0, 0.0, 1.0), Color(0.55, 0.50, 0.40), 1.0, "pnj_veilleur")
