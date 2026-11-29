extends "res://scripts/monde/zone_base.gd"
## Étage 2 · Le Gouffre d'Ondoire : on n'y vient qu'en barque. Un lac profond et sombre,
## un îlot de pierre au milieu, et le serpent des profondeurs qui garde l'eau propre.
## Après le combat : Libérer, Honorer ou Absorber. Puis l'escalier vers l'étage 3.

const Eau := preload("res://scripts/monde/eau.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const FIN_DEMO := "res://scenes/menu/fin_demo.tscn"
const ETAGE_3 := "res://scenes/etages/etage_3.tscn"
const LAC := Vector3(-2.0, 0.0, -2.0)
const TAILLE_LAC := Vector2(46.0, 40.0)
## L'îlot du combat, la jetée d'arrivée (barque) et le rocher de l'escalier.
const ILOT := Vector3(-3.0, 0.0, -4.0)
const RAYON_ILOT := 6.5
const JETEE := Vector3(17.0, 0.0, 17.0)
const ESCALIER := Vector3(-24.5, 0.0, -4.0)

var _fin_lancee := false


func _init() -> void:
	couleur_sol = Color(0.30, 0.38, 0.36)
	# Rien ne pousse ici, ou presque : de la roche et des algues.
	vie = {"herbes": 80, "fleurs": 0, "plantes": 10, "lucioles": 14, "betes": 0, "oiseaux": 1,
		"couleur_herbe": Color(0.30, 0.42, 0.34), "faune_air": [["heron_cendre", "neutre", 9, 10]]}
	bords_fermes = ["nord", "est"]
	points_arrivee["depart"] = JETEE + Vector3(2.0, 1.0, 4.0)
	points_arrivee["depuis_barque"] = JETEE + Vector3(2.0, 1.0, 4.0)
	points_arrivee["sommet"] = ESCALIER + Vector3(3.0, 1.0, 0.0)


func _construire_decor() -> void:
	var roche_mat := _materiau(Color(0.36, 0.40, 0.42))
	var roche_claire := _materiau(Color(0.34, 0.37, 0.38))
	var libres := [
		{"a": JETEE, "b": ILOT, "l": 2.4},
		{"c": ILOT, "r": RAYON_ILOT},
		{"a": ILOT, "b": ESCALIER, "l": 2.4},
		{"c": ESCALIER, "r": 3.5},
	]
	Eau.lac(self, LAC, TAILLE_LAC, libres, Color(0.08, 0.26, 0.36, 0.92))
	# Pontons de pierre plate : de la jetée à l'îlot, de l'îlot au rocher de l'escalier.
	Eau.ponton(self, JETEE, ILOT + (JETEE - ILOT).normalized() * RAYON_ILOT, 2.4, Color(0.30, 0.32, 0.32))
	Eau.ponton(self, ILOT + (ESCALIER - ILOT).normalized() * RAYON_ILOT, ESCALIER + Vector3(2.5, 0.0, 0.0), 2.4, Color(0.30, 0.32, 0.32))
	# L'îlot : une dalle ronde, cerclée de pierres levées.
	var dalle := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = RAYON_ILOT
	d.bottom_radius = RAYON_ILOT + 0.4
	d.height = 0.3
	d.radial_segments = 32
	d.material = roche_claire
	dalle.mesh = d
	dalle.position = ILOT + Vector3(0.0, 0.1, 0.0)
	add_child(dalle)
	for i in 8:
		var a := TAU * i / 8.0 + 0.2
		if absf(angle_difference(a, atan2(JETEE.z - ILOT.z, JETEE.x - ILOT.x))) < 0.45 or absf(angle_difference(a, atan2(ESCALIER.z - ILOT.z, ESCALIER.x - ILOT.x))) < 0.45:
			continue
		var pierre := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.7, 1.8 + (i % 3) * 0.5, 0.7)
		b.material = roche_mat
		pierre.mesh = b
		pierre.position = ILOT + Vector3(cos(a), 0.0, sin(a)) * (RAYON_ILOT - 0.4) + Vector3(0.0, b.size.y / 2.0, 0.0)
		add_child(pierre)
	# Rochers et parois tout autour : on est au fond de la tour.
	var h := RandomNumberGenerator.new()
	h.seed = 2204
	for k in 26:
		var a := h.randf() * TAU
		var p := LAC + Vector3(cos(a) * (TAILLE_LAC.x / 2.0 + 2.5), 0.0, sin(a) * (TAILLE_LAC.y / 2.0 + 2.5))
		if p.distance_to(JETEE) < 6.0 or p.distance_to(ESCALIER) < 5.0 or absf(p.x) > 28.0 or absf(p.z) > 28.0:
			continue
		_ajouter_roche(p, h.randf_range(1.0, 2.0), roche_mat)
	Eau.cascade(self, Vector3(-14.0, 0.0, -20.0), 2.5, 40.0)
	Eau.cascade(self, Vector3(12.0, 0.0, -19.0), 1.4, 40.0)

	# La jetée : la barque, le feu de camp, le sceau des bâtisseurs.
	Eau.pilotis(self, JETEE, Vector2(5.0, 5.0), Color(0.40, 0.31, 0.22))
	_poser("barque", JETEE + Vector3(3.5, 0.05, -1.5), 0.6)
	_feu_de_camp(JETEE + Vector3(4.0, 0.0, 6.0))
	_ajouter_lieu("Barque", PackedStringArray(), JETEE + Vector3(2.5, 0.0, -0.5), "E : rentrer à Mareuil", func():
		if etage_parent and etage_parent.has_method("teleporter"):
			etage_parent.teleporter("mareuil", "retour_barque"), 1.2)
	_gravure("gouffre", JETEE + Vector3(-2.5, 0.0, 4.5), -0.8)
	_coffre("gouffre", JETEE + Vector3(7.0, 0.0, 2.0), {"pano_maree_bijou": 1, "rite_purification": 1, "grand_baume": 2, "eclats": 80}, -PI * 0.6)

	_ondoire()
	_escalier(str(Partie.drapeaux.get("sort_ondoire", "")) != "")


func _ondoire() -> void:
	var vaincu: bool = "gouffre_ondoire" in Partie.ennemis_vaincus
	var sort := str(Partie.drapeaux.get("sort_ondoire", ""))
	var place := ILOT + Vector3(-2.0, 0.0, -1.0)
	if not vaincu:
		var serpent: Node3D = Modeles.instancier("ondoire", 11)
		if serpent:
			serpent.rotation.y = PI * 0.25
			Modeles.jouer(serpent, "Idle")
		_ajouter_ennemi("gouffre_ondoire", place, "ondoire", serpent, 2.8)
		return
	match sort:
		"":
			var serpent: Node3D = Modeles.instancier("ondoire", 11)
			if serpent:
				serpent.position = place + Vector3(0.0, -0.6, 0.0)
				serpent.rotation = Vector3(0.0, PI * 0.25, 0.2)
				add_child(serpent)
			_ajouter_lieu("Ondoire, vaincu", PackedStringArray([
				"Le serpent s'est couché sur la pierre, la moitié du corps dans l'eau noire.",
				"Il respire lentement. L'eau du gouffre se trouble à chaque souffle.",
			]), place + Vector3(2.5, 0.0, 1.5), "E : décider de son sort", _sort_ondoire, 3.6)
		"libere":
			var perle := MeshInstance3D.new()
			var s := SphereMesh.new()
			s.radius = 0.3
			s.height = 0.6
			s.material = Silhouettes.lumineux(Color(0.55, 0.80, 0.98), 2.0)
			perle.mesh = s
			perle.position = place + Vector3(0.0, 0.6, 0.0)
			add_child(perle)
			_ajouter_lieu("Là où dormait Ondoire", PackedStringArray(["L'eau du gouffre s'éclaircit. On voit le fond, très loin, et des poissons pâles qui remontent."]), place, "E : regarder", Callable())
		"honore":
			var serpent: Node3D = Modeles.instancier("ondoire", 11)
			if serpent:
				serpent.position = ILOT + Vector3(-6.0, -0.4, -6.0)
				add_child(serpent)
				Modeles.jouer(serpent, "Idle")
			_ajouter_lieu("Ondoire", PackedStringArray(["Le serpent te regarde passer. « Monte, Appelé. L'eau restera propre. »"]), ILOT + Vector3(-3.0, 0.0, -3.0), "E : parler", Callable(), 3.6)
		"absorbe":
			_ajouter_lieu("Gouffre", PackedStringArray(["L'eau est devenue grise et immobile. Plus rien ne bouge au fond."]), place, "E : regarder", Callable())


func _sort_ondoire() -> void:
	var i := await BoiteChoix.demander(self, "Le sort d'Ondoire",
		"Le serpent des profondeurs est vaincu. Les bâtisseurs l'ont lié ici pour garder l'eau propre. Ta créature s'approche de lui, sans peur.",
		[
			{"texte": "Le libérer", "detail": "Il s'endort dans une perle et quitte le gouffre. L'eau des Bassins s'éclaircit, mais plus personne ne la garde. · Alignement : Bon +15"},
			{"texte": "L'honorer", "detail": "Il reste au fond du gouffre, à son poste, et laisse passer les Appelés. Il te donne une de ses écailles. · Alignement : 0"},
			{"texte": "L'absorber", "detail": "Boire sa force : +25 PV, +3 MAG et +3 RÉS pour chaque héros, et une Marque du Chaos. L'eau du gouffre devient grise. · Alignement : Chaos −15"},
		])
	var sorts := ["libere", "honore", "absorbe"]
	var deltas := [15, 0, -15]
	_choix_equipe("sort_ondoire", sorts[i], deltas[i])
	Partie.drapeaux["sort_ondoire"] = sorts[i]
	match i:
		0:
			Partie.ajouter_objet("perle_ondoire")
			await _dire("Ondoire", [
				"Le serpent se love sur lui-même, de plus en plus petit, jusqu'à n'être qu'une perle bleue qui roule sur la pierre.",
				"Le gouffre s'apaise. Au loin, en haut, quelqu'un rit dans les lacs.",
			])
		1:
			Partie.ajouter_objet("ecaille_ondoire")
			await _dire("Ondoire", [
				"Il glisse dans l'eau noire et s'écarte de l'escalier.",
				"Une écaille large comme une main remonte à la surface et vient contre la pierre. Reçu : Écaille d'Ondoire.",
			])
		2:
			for id in Partie.equipe_active():
				_renforcer(str(id), {"pv_max": 25, "magie": 3, "resistance": 3})
				Partie.etat_heros(str(id)).choix["marque_chaos"] = true
			await _dire("Ondoire", [
				"Tu poses la main sur ses écailles. Le froid du gouffre te remonte dans le bras, puis la force.",
				"Le serpent se fige. L'eau devient grise. Ta marque s'étend d'un doigt.",
			])
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


func _renforcer(id: String, bonus: Dictionary) -> void:
	var base := Donnees.entree("combattants", "combattants", id)
	var modifs: Dictionary = Partie.modifs_combattants.get(id, {})
	for st in bonus:
		var actuel := float(modifs.get(st, base.get(st, 0)))
		Partie.modifier_stat(id, st, int(actuel) + int(bonus[st]))


## L'escalier vers l'étage 3, taillé dans le rocher ouest : fermé par l'eau tant qu'Ondoire garde le passage.
func _escalier(ouvert: bool) -> void:
	var pierre := _materiau(Color(0.33, 0.35, 0.35))
	var corps := StaticBody3D.new()
	corps.position = ESCALIER
	add_child(corps)
	for k in 6:
		var marche := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.8, 0.3 * (k + 1), 3.0)
		b.material = pierre
		marche.mesh = b
		marche.position = Vector3(-0.8 * k, 0.15 * (k + 1), 0.0)
		corps.add_child(marche)
	var rai := MeshInstance3D.new()
	var rc := CylinderMesh.new()
	rc.top_radius = 1.0
	rc.bottom_radius = 1.6
	rc.height = 14.0
	var m := Silhouettes.lumineux(Color(0.85, 0.95, 1.0), 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.85, 0.95, 1.0, 0.22)
	rc.material = m
	rai.mesh = rc
	rai.position = ESCALIER + Vector3(-4.0, 7.0, 0.0)
	rai.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rai)
	_marquer_bati(ESCALIER + Vector3(-2.0, 0.0, 0.0), Vector2(5.0, 3.0), Color(0.45, 0.47, 0.48))
	if not ouvert:
		_ajouter_lieu("Escalier du rocher", PackedStringArray([
			"Des marches taillées montent dans le rocher, vers une fente de lumière.",
			"Mais un rideau d'eau tombe du plafond juste devant, et il ne s'écarte pour personne.",
		]), ESCALIER + Vector3(2.0, 0.0, 0.0), "E : examiner", Callable(), 1.6)
		Eau.cascade(self, ESCALIER + Vector3(0.8, 0.0, 0.0), 3.0, 14.0)
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(0.6, 4.0, 3.2)
		col.shape = f
		col.position = Vector3(0.8, 2.0, 0.0)
		corps.add_child(col)
		return
	carte.append({"type": "passage", "pos": ESCALIER, "texte": "Escalier", "ouvert": true})
	var zone := Area3D.new()
	zone.position = ESCALIER + Vector3(0.9, 1.0, 0.0)
	var forme := CollisionShape3D.new()
	var bf := BoxShape3D.new()
	bf.size = Vector3(1.4, 2.0, 3.0)
	forme.shape = bf
	zone.add_child(forme)
	add_child(zone)
	zone.body_entered.connect(func(c: Node3D) -> void:
		if not c.is_in_group("heros") or _fin_lancee:
			return
		_fin_lancee = true
		c.bloque = true
		Partie.sauver(chemin_scene(), points_arrivee["sommet"] + global_position)
		if ResourceLoader.exists(ETAGE_3):
			Partie.changer_zone(get_tree(), ETAGE_3, "")
		else:
			Partie.zone = chemin_scene()
			get_tree().change_scene_to_file.call_deferred(FIN_DEMO))
