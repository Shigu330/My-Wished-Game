extends "res://scripts/monde/zone_base.gd"
## Étage 5 · Le Nid de Haute-Aile : une île à part, de l'autre côté du cyclone. On n'y vient
## qu'en barge. Un nid immense de branches mortes et de câbles, et l'oiseau-tempête qui garde
## le ciel de la tour. Après le combat : Libérer, Honorer ou Absorber. Puis l'escalier vers l'étage 6.

const Mine := preload("res://scripts/monde/mine.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const FIN_DEMO := "res://scenes/menu/fin_demo.tscn"
const ETAGE_6 := "res://scenes/etages/etage_6.tscn"
const QUAI_BARGE := Vector3(18.0, 0.0, 20.0)
const NID := Vector3(-4.0, 0.0, 2.0)
const ESCALIER := Vector3(-22.0, 0.0, 18.0)

var _fin_lancee := false


func _init() -> void:
	couleur_sol = Color(0.52, 0.52, 0.46)
	vie = {"herbes": 120, "fleurs": 10, "plantes": 4, "lucioles": 0, "betes": 0, "oiseaux": 4,
		"couleur_herbe": Color(0.50, 0.54, 0.40),
		"faune_air": [["aigle_royal", "neutre", 18, 19], ["milan_noir", "neutre", 18, 19]]}
	bords_fermes = ["nord", "est"]
	points_arrivee["depart"] = QUAI_BARGE + Vector3(-3.0, 1.0, -3.0)
	points_arrivee["depuis_barge"] = QUAI_BARGE + Vector3(-3.0, 1.0, -3.0)
	points_arrivee["sommet"] = ESCALIER + Vector3(3.0, 1.0, -2.0)


func _construire_decor() -> void:
	var roche_mat := _materiau(Color(0.66, 0.66, 0.64))
	var h := RandomNumberGenerator.new()
	h.seed = 5504
	Mine.vide(self, Vector3(-18.0, 0.0, -18.0), Vector2(10.0, 8.0))
	Mine.vide(self, Vector3(20.0, 0.0, -4.0), Vector2(6.0, 9.0))
	_nid()
	for k in 24:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if pres_du_coeur(p, 4.0) or p.distance_to(NID) < 13.0 or p.distance_to(ESCALIER) < 6.0 or p.distance_to(QUAI_BARGE) < 6.0 or p.distance_to(Vector3(-18.0, 0.0, -18.0)) < 12.0 or p.distance_to(Vector3(20.0, 0.0, -4.0)) < 10.0:
			continue
		_ajouter_roche(p, h.randf_range(0.6, 1.4), roche_mat)
	# La barge, amarrée au bord de l'île.
	_poser("barque", QUAI_BARGE + Vector3(3.0, 0.1, 2.0), 0.6, {"hauteur": 1.2})
	_ajouter_lieu("Barge volante", PackedStringArray(), QUAI_BARGE + Vector3(1.0, 0.0, 1.0), "E : rentrer au quai", func():
		if etage_parent and etage_parent.has_method("teleporter"):
			etage_parent.teleporter("quai", "retour_barge"), 2.6)
	_feu_de_camp(QUAI_BARGE + Vector3(-5.0, 0.0, 3.0))
	_plume("nid_plume", Vector3(24.0, 0.0, 26.0))
	_gravure("nid", NID + Vector3(9.0, 0.0, 6.0), -0.7)
	_coffre("nid", Vector3(-26.0, 0.0, 4.0), {"pano_plume_bijou": 1, "rite_purification": 1, "grand_baume": 3, "remede": 2, "eclats": 260}, PI / 2.0)
	_haute_aile()
	_escalier(str(Partie.drapeaux.get("sort_haute_aile", "")) != "")


## Le nid : une couronne de troncs morts et de câbles arrachés à l'Empire.
func _nid() -> void:
	var h := RandomNumberGenerator.new()
	h.seed = 5520
	for i in 22:
		var a := TAU * i / 22.0
		if absf(angle_difference(a, atan2(QUAI_BARGE.z - NID.z, QUAI_BARGE.x - NID.x))) < 0.3:
			continue
		var p := NID + Vector3(cos(a), 0.0, sin(a)) * h.randf_range(9.0, 10.5)
		var r := _poser("rondin", p, a + PI / 2.0 + h.randf_range(-0.4, 0.4), {"hauteur": 1.4}, true)
		if r == null:
			var b := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.6, 0.6, 3.0)
			bm.material = _materiau(Color(0.42, 0.34, 0.26))
			b.mesh = bm
			b.position = p + Vector3(0.0, 0.3, 0.0)
			b.rotation.y = a
			add_child(b)
	var fond := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = 8.5
	d.bottom_radius = 8.8
	d.height = 0.2
	d.radial_segments = 32
	d.material = _materiau(Color(0.46, 0.38, 0.28))
	fond.mesh = d
	fond.position = NID + Vector3(0.0, 0.05, 0.0)
	add_child(fond)
	_marquer_bati(NID, Vector2(21.0, 21.0), Color(0.46, 0.38, 0.28), true)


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


func _haute_aile() -> void:
	var vaincu: bool = "nid_haute_aile" in Partie.ennemis_vaincus
	var sort := str(Partie.drapeaux.get("sort_haute_aile", ""))
	if not vaincu:
		var oiseau: Node3D = Modeles.instancier("haute_aile", 20)
		if oiseau:
			oiseau.position.y = 1.0
			Modeles.jouer(oiseau, "Idle")
		_ajouter_ennemi("nid_haute_aile", NID, "haute_aile", oiseau, 3.0)
		return
	match sort:
		"":
			var oiseau: Node3D = Modeles.instancier("haute_aile", 20)
			if oiseau:
				oiseau.position = NID + Vector3(0.0, 0.2, 0.0)
				oiseau.rotation = Vector3(0.0, 0.5, 0.3)
				add_child(oiseau)
			_ajouter_lieu("Haute-Aile, vaincue", PackedStringArray(), NID + Vector3(2.5, 0.0, 2.5), "E : décider de son sort", _sort, 3.6)
		"honore":
			var oiseau: Node3D = Modeles.instancier("haute_aile", 20)
			if oiseau:
				oiseau.position = NID + Vector3(-3.0, 4.0, -3.0)
				add_child(oiseau)
				Modeles.jouer(oiseau, "Idle")
			_ajouter_lieu("Haute-Aile", PackedStringArray(["L'oiseau-tempête plane au-dessus du nid. Le vent se calme quand tu passes."]), NID, "E : regarder", Callable(), 3.6)
		"libere":
			_ajouter_lieu("Nid vide", PackedStringArray(["Le nid est vide. Une seule plume grise tourne au milieu, portée par un vent qui ne retombe jamais."]), NID, "E : regarder", Callable())
		_:
			_ajouter_lieu("Nid immobile", PackedStringArray(["Plus un souffle. Les branches du nid ne bougent plus, et les migrateurs ne se posent plus sur l'île."]), NID, "E : regarder", Callable())


func _sort() -> void:
	var i := await BoiteChoix.demander(self, "Le sort de Haute-Aile",
		"L'oiseau-tempête est vaincu. Les bâtisseurs l'ont liée ici pour garder le ciel de la tour. Ta créature s'est couchée contre son aile.",
		[
			{"texte": "La libérer", "detail": "Elle s'endort dans une plume et quitte le nid. Le cyclone s'apaise, les migrateurs entrent plus nombreux. · Alignement : Bon +15"},
			{"texte": "L'honorer", "detail": "Elle reste au nid et garde le ciel. Elle te laisse l'œil de sa tempête. · Alignement : 0"},
			{"texte": "L'absorber", "detail": "Boire sa force : +25 PV, +3 VIT et +3 PRÉ pour chaque héros, et une Marque du Chaos. Le vent tombe sur tout l'étage. · Alignement : Chaos −15"},
		])
	var sorts := ["libere", "honore", "absorbe"]
	var deltas := [15, 0, -15]
	_choix_equipe("sort_haute_aile", sorts[i], deltas[i])
	Partie.drapeaux["sort_haute_aile"] = sorts[i]
	match i:
		0:
			Partie.ajouter_objet("plume_haute_aile")
			await _dire("Haute-Aile", ["Elle déploie ses ailes une dernière fois, puis se replie, plume après plume, jusqu'à n'en laisser qu'une.", "Le cyclone ralentit. Par la brèche du plafond, une nuée de migrateurs entre en criant."])
		1:
			Partie.ajouter_objet("oeil_tempete")
			await _dire("Haute-Aile", ["Elle reprend son vol au-dessus du nid. Un cristal rond tombe à tes pieds, avec un petit nuage dedans.", "Reçu : Œil de tempête."])
		2:
			for id in Partie.equipe_active():
				_renforcer(str(id), {"pv_max": 25, "vitesse": 3, "precision": 3})
				Partie.etat_heros(str(id)).choix["marque_chaos"] = true
			await _dire("Haute-Aile", ["Tu poses la main sur son aile. Tout le vent de l'étage te traverse, puis se tait.", "L'oiseau devient de pierre grise. Ta marque s'étend encore."])
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


func _renforcer(id: String, bonus: Dictionary) -> void:
	var base := Donnees.entree("combattants", "combattants", id)
	var modifs: Dictionary = Partie.modifs_combattants.get(id, {})
	for st in bonus:
		var actuel := float(modifs.get(st, base.get(st, 0)))
		Partie.modifier_stat(id, st, int(actuel) + int(bonus[st]))


## L'escalier vers l'étage 6 : une rampe de cristal qui monte dans l'orage, fermée par le vent
## tant que Haute-Aile garde le nid.
func _escalier(ouvert: bool) -> void:
	var pierre := _materiau(Color(0.62, 0.64, 0.66))
	var corps := StaticBody3D.new()
	corps.position = ESCALIER
	add_child(corps)
	for k in 6:
		var marche := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(3.0, 0.3 * (k + 1), 0.8)
		b.material = pierre
		marche.mesh = b
		marche.position = Vector3(0.0, 0.15 * (k + 1), 0.8 * k)
		corps.add_child(marche)
	var rai := MeshInstance3D.new()
	var rc := CylinderMesh.new()
	rc.top_radius = 1.0
	rc.bottom_radius = 1.6
	rc.height = 14.0
	var m := Silhouettes.lumineux(Color(0.70, 0.75, 1.0), 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.70, 0.75, 1.0, 0.22)
	rc.material = m
	rai.mesh = rc
	rai.position = ESCALIER + Vector3(0.0, 7.0, 4.0)
	rai.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rai)
	_marquer_bati(ESCALIER + Vector3(0.0, 0.0, 2.0), Vector2(3.0, 5.0), Color(0.62, 0.64, 0.66))
	if not ouvert:
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(3.2, 4.0, 0.8)
		col.shape = f
		col.position = Vector3(0.0, 2.0, -0.6)
		corps.add_child(col)
		_ajouter_lieu("Escalier dans le vent", PackedStringArray([
			"Des marches de cristal montent vers un plafond d'orage. Des éclairs y courent sans bruit.",
			"Mais un mur de vent te repousse à chaque pas. Il vient du nid.",
		]), ESCALIER + Vector3(2.0, 0.0, -2.0), "E : examiner", Callable(), 1.6)
		return
	carte.append({"type": "passage", "pos": ESCALIER, "texte": "Escalier", "ouvert": true})
	var zone := Area3D.new()
	zone.position = ESCALIER + Vector3(0.0, 1.0, -0.6)
	var forme := CollisionShape3D.new()
	var bf := BoxShape3D.new()
	bf.size = Vector3(3.0, 2.0, 1.4)
	forme.shape = bf
	zone.add_child(forme)
	add_child(zone)
	zone.body_entered.connect(func(c: Node3D) -> void:
		if not c.is_in_group("heros") or _fin_lancee:
			return
		_fin_lancee = true
		c.bloque = true
		Partie.sauver(chemin_scene(), points_arrivee["sommet"] + global_position)
		if ResourceLoader.exists(ETAGE_6):
			Partie.changer_zone(get_tree(), ETAGE_6, "")
		else:
			Partie.zone = chemin_scene()
			get_tree().change_scene_to_file.call_deferred(FIN_DEMO))
