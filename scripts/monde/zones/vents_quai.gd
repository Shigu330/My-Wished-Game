extends "res://scripts/monde/zone_base.gd"
## Étage 5 · Le Quai des nuées : on sort de la Grande Cheminée sur une île qui flotte dans le vent.
## L'Empire y a amarré sa barge volante, commandée par la capitaine Hald. La prendre, c'est
## gagner le seul moyen d'atteindre le nid de Haute-Aile, de l'autre côté du cyclone.

const Mine := preload("res://scripts/monde/mine.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const VEILLEURS := "res://scenes/zones/vents_veilleurs.tscn"
const ESCALIER := Vector3(20.0, 0.0, 21.0)
const BARGE := Vector3(22.0, 0.0, -12.0)
const VIDE_A := Vector3(-12.0, 0.0, 14.0)
const VIDE_B := Vector3(25.0, 0.0, 7.0)


func _init() -> void:
	couleur_sol = Color(0.48, 0.54, 0.42)
	vie = {"herbes": 260, "fleurs": 30, "plantes": 10, "papillons": 2, "lucioles": 0, "betes": 1, "oiseaux": 4,
		"couleur_herbe": Color(0.50, 0.58, 0.40),
		"faune_sol": [["bouc", "proie", 16, 17]],
		"faune_air": [["milan_noir", "neutre", 16, 17], ["martinet_noir", "proie", 16, 17]]}
	bords_fermes = ["ouest"]
	points_arrivee["depart"] = ESCALIER + Vector3(-3.0, 1.0, 0.0)
	points_arrivee["escalier"] = ESCALIER + Vector3(-3.0, 1.0, 0.0)
	points_arrivee["retour_barge"] = BARGE + Vector3(-6.0, 1.0, 2.0)


func _construire_decor() -> void:
	var roche_mat := _materiau(Color(0.66, 0.66, 0.64))
	var tronc_mat := _materiau(Color(0.42, 0.34, 0.26))
	var feuille_mat := _materiau(Color(0.42, 0.56, 0.38))
	var h := RandomNumberGenerator.new()
	h.seed = 5501
	_ajouter_bande(Vector3(13.0, 0.0, 21.0), Vector2(14.0, 3.0), Color(0.62, 0.58, 0.48))
	_ajouter_bande(Vector3(8.0, 0.0, 2.0), Vector2(3.0, 40.0), Color(0.62, 0.58, 0.48))
	_ajouter_bande(Vector3(15.0, 0.0, -12.0), Vector2(14.0, 3.0), Color(0.62, 0.58, 0.48))
	Mine.vide(self, VIDE_A, Vector2(9.0, 7.0))
	Mine.vide(self, VIDE_B, Vector2(3.5, 5.0))
	_escalier_arrivee()
	_cristal_palier(ESCALIER + Vector3(-4.0, 0.0, -3.5))
	_barge()
	for k in 34:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 4.0) or p.distance_to(ESCALIER) < 6.0 or p.distance_to(VIDE_A) < 11.0 or p.distance_to(VIDE_B) < 8.0 or p.distance_to(BARGE) < 9.0:
			continue
		if k % 3 == 0:
			_ajouter_arbre(p, h.randf_range(0.7, 1.1), tronc_mat, feuille_mat)
		else:
			_ajouter_roche(p, h.randf_range(0.6, 1.3), roche_mat)
	_feu_de_camp(ESCALIER + Vector3(-2.0, 0.0, 5.0))
	_ajouter_pnj("Mousse de la barge", PackedStringArray([
		"Moi ? Je lave le pont. Je suis né à Ostrade, je n'avais jamais vu d'arbre avant de monter ici.",
		"La capitaine dit que la barge peut aller partout, même de l'autre côté du cyclone. Là où dort l'oiseau.",
		"Sans la barge, personne ne va au nid. Le vent jette tout le monde dans le vide.",
	]), BARGE + Vector3(-7.0, 0.0, 5.0), Color(0.55, 0.30, 0.28), 1.5, Personnages.apparence_combattant("matelot_imperial"))
	_ajouter_ennemi("quai_matelots", Vector3(8.0, 0.0, -2.0), "matelots_quai")
	_champion_service()
	_plume("quai_plume", Vector3(-22.0, 0.0, 4.0))
	_gravure("quai", BARGE + Vector3(-4.0, 0.0, -5.0), 0.0)
	_coffre("quai", Vector3(26.0, 0.0, 26.0), {"pano_plume_corps": 1, "grand_baume": 2, "remede": 1, "eclats": 220}, -PI * 0.75)
	_ajouter_passage(Vector3(8.0, 1.0, -28.5), Vector3(4.0, 2.0, 2.0), VEILLEURS, "depuis_quai", "Sanctuaire des Veilleurs")


## Champion de l'Empire (choix de la Fosse) : l'Empire réclame le service promis.
const OFFICIER := Vector3(14.0, 0.0, 15.0)


func _champion_service() -> void:
	if str(Partie.drapeaux.get("dilemme_fournaises", "")) != "champion":
		return
	var service := str(Partie.drapeaux.get("champion_service", ""))
	if service == "rompu":
		if not "quai_officier" in Partie.ennemis_vaincus:
			_ajouter_ennemi("quai_officier", OFFICIER, "matelots_quai")
		return
	if service == "rendu":
		_ajouter_pnj("Officier de la Légate", PackedStringArray([
			"« Le chemin de l'Archive. La Légate n'oubliera pas, champion. »",
			"Les matelots s'écartent sur ton passage, et te saluent du poing sur la poitrine.",
		]), OFFICIER, Color(0.65, 0.18, 0.22), 0.0, Personnages.apparence_combattant("matelot_imperial"))
		return
	_ajouter_pnj("Officier de la Légate", PackedStringArray(), OFFICIER, Color(0.65, 0.18, 0.22), 0.0, Personnages.apparence_combattant("matelot_imperial"),
		"E : écouter", _service_demande)


func _service_demande() -> void:
	heros.bloque = true
	await _dire("Officier de la Légate", [
		"« Champion. Brasque disait que tu tiens parole. Voici le service. »",
		"« Les Veilleurs cachent une Archive au-dessus du sanctuaire. La Légate veut le chemin, et le mot qui ouvre la porte. »",
		"« Donne-les, et ces matelots te saluent jusqu'au sommet. Refuse… et tu n'es plus champion de rien. »",
	])
	var i := await BoiteChoix.demander(self, "Le service promis à l'Empire",
		"Le double jeu de la Fosse arrive à son terme : l'Empire réclame sa dette.",
		[
			{"texte": "Rendre le service", "detail": "Donner le chemin de l'Archive. L'Empire paie bien, les matelots du quai te laissent passer, mais les Veilleurs le sauront. · Alignement : Chaos −5"},
			{"texte": "Rompre le marché", "detail": "Tu n'as jamais été leur champion. L'officier et ses matelots t'attaquent sur-le-champ. · Alignement : Bon +5"},
		])
	var v: String = ["rendu", "rompu"][i]
	_choix_equipe("champion_service", v, [-5, 5][i])
	Partie.drapeaux["champion_service"] = v
	if i == 0:
		if not "quai_matelots" in Partie.ennemis_vaincus:
			Partie.ennemis_vaincus.append("quai_matelots")
		Partie.argent += 300
		Partie.ajouter_objet("grand_baume", 2)
		await _dire("Officier de la Légate", ["Il note tout, sans un mot de trop. Puis il compte trois cents Éclats dans ta main.", "Reçu : 300 Éclats, Grand baume × 2."])
	else:
		await _dire("Officier de la Légate", ["« Alors c'était ça, depuis la Fosse. » Il tire son sabre. « À moi, le quai ! »"])
	Partie.sauver(chemin_scene(), heros.global_position)
	heros.bloque = false
	recharger()


func _plume(id: String, pos: Vector3) -> void:
	if Quetes.ramasse(id):
		return
	var p := MeshInstance3D.new()
	var b := PrismMesh.new()
	b.size = Vector3(0.12, 0.6, 0.04)
	b.material = Silhouettes.lumineux(Color(1.0, 0.82, 0.35), 1.4)
	p.mesh = b
	p.position = pos + Vector3(0.0, 0.35, 0.0)
	p.rotation.z = 0.5
	add_child(p)
	var ref := {}
	ref.lieu = _lieu_discret("Plume d'or", PackedStringArray(), pos, "E : ramasser", func():
		await Quetes.ramasser(self, id, "plume_or", 1, "Une plume de migrateur, dorée au bout. Le vent essaie de te la reprendre.")
		p.queue_free()
		ref.lieu.queue_free(), 1.4, 0.8)


## La barge volante : une coque de bois et de fer, un mât, une voile grise frappée de l'aigle.
func _barge() -> void:
	var bois := _materiau(Color(0.40, 0.30, 0.22))
	var corps := StaticBody3D.new()
	corps.position = BARGE + Vector3(3.0, 0.0, 0.0)
	add_child(corps)
	var coque := MeshInstance3D.new()
	var bc := BoxMesh.new()
	bc.size = Vector3(4.5, 1.6, 11.0)
	bc.material = bois
	coque.mesh = bc
	coque.position.y = 1.4
	corps.add_child(coque)
	var mat := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.12
	cm.bottom_radius = 0.16
	cm.height = 8.0
	cm.material = bois
	mat.mesh = cm
	mat.position.y = 6.0
	corps.add_child(mat)
	var voile := MeshInstance3D.new()
	var bv := BoxMesh.new()
	bv.size = Vector3(0.05, 4.0, 5.0)
	bv.material = _materiau(Color(0.62, 0.58, 0.55), false)
	voile.mesh = bv
	voile.position = Vector3(0.3, 6.5, 0.0)
	corps.add_child(voile)
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = Vector3(4.5, 3.0, 11.0)
	col.shape = f
	col.position.y = 1.5
	corps.add_child(col)
	_marquer_bati(BARGE + Vector3(3.0, 0.0, 0.0), Vector2(4.5, 11.0), Color(0.40, 0.30, 0.22))
	if not "quai_hald" in Partie.ennemis_vaincus:
		_ajouter_ennemi("quai_hald", BARGE + Vector3(-1.5, 0.0, 0.0), "barge_hald")
		return
	_ajouter_lieu("Barge volante", PackedStringArray(), BARGE + Vector3(-1.0, 0.0, 0.0), "E : embarquer", func():
		if not Partie.drapeaux.get("barge_prise", false):
			Partie.drapeaux["barge_prise"] = true
			Partie.ajouter_objet("sabre_hald")
			await _dire("Capitaine Hald", [
				"La capitaine est assise contre le bastingage, une main sur une côte cassée.",
				"« Prends-la, ta barge. Elle ira où tu veux, même au nid. Mais elle ne t'aimera jamais comme elle m'aimait. »",
				"« Tu sais ce qu'il y a dans les cales ? Du cristal pour Ostrade. Pour que des gamins comme mon mousse respirent. Pense à ça, quand tu voleras avec. »",
				"Elle te jette son sabre aux pieds. Reçu : Sabre de la capitaine.",
			])
		if etage_parent and etage_parent.has_method("teleporter"):
			await _dire("Barge volante", ["Les voiles se gonflent. La barge quitte le quai et contourne le cyclone, au ras des nuages."])
			etage_parent.teleporter("nid", "depuis_barge"), 2.6)


func _escalier_arrivee() -> void:
	var pierre := _materiau(Color(0.62, 0.62, 0.60))
	var corps := StaticBody3D.new()
	corps.position = ESCALIER
	add_child(corps)
	for m in [[Vector3(0.0, 0.5, -2.2), Vector3(5.0, 1.0, 0.6)], [Vector3(0.0, 0.5, 2.2), Vector3(5.0, 1.0, 0.6)], [Vector3(2.5, 0.5, 0.0), Vector3(0.6, 1.0, 5.0)]]:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = m[1]
		b.material = pierre
		mi.mesh = b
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
	var noir := StandardMaterial3D.new()
	noir.albedo_color = Color(0.10, 0.06, 0.05)
	bf.material = noir
	fond.mesh = bf
	fond.position = Vector3(0.6, 0.01, 0.0)
	corps.add_child(fond)
	_marquer_bati(ESCALIER, Vector2(5.0, 5.0), Color(0.60, 0.60, 0.58))
	_ajouter_lieu("Escalier de la cheminée", PackedStringArray([
		"Les marches descendent dans la chaleur rouge des Fournaises.",
		"Ici, le vent te coupe le souffle. Il sent la pluie, et l'herbe.",
	]), ESCALIER + Vector3(-1.5, 0.0, 2.8), "E : regarder", Callable(), 1.4)
