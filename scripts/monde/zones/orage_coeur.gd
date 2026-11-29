extends "res://scripts/monde/zone_base.gd"
## Étage 6 · Le Cœur de l'orage : le bord du cœur de la tour, là où les tuyaux plongent dedans.
## Le Cœur-d'Orage, créature-machine des bâtisseurs, s'y débat, rendu fou par les pompes.
## Après le combat : Libérer, Honorer ou Absorber. Puis l'escalier vers le Faîte.

const Mine := preload("res://scripts/monde/mine.gd")
const Orage := preload("res://scripts/monde/orage.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const FIN_DEMO := "res://scenes/menu/fin_demo.tscn"
const ETAGE_7 := "res://scenes/etages/etage_7.tscn"
const DAIS := Vector3(6.0, 0.0, -4.0)
const ESCALIER := Vector3(-22.0, 0.0, 18.0)

var _fin_lancee := false


func _init() -> void:
	couleur_sol = Color(0.40, 0.40, 0.45)
	vie = {"herbes": 0, "fleurs": 0, "plantes": 0, "papillons": 0, "lucioles": 8, "betes": 0, "oiseaux": 0}
	bords_fermes = ["est"]
	points_arrivee["depart"] = Vector3(-10.0, 1.0, -26.0)
	points_arrivee["depuis_pompes"] = Vector3(-10.0, 1.0, -26.0)
	points_arrivee["sommet"] = ESCALIER + Vector3(3.0, 1.0, -2.0)


func _construire_decor() -> void:
	var fer := _materiau(Color(0.28, 0.28, 0.32))
	var h := RandomNumberGenerator.new()
	h.seed = 6604
	_ajouter_bande(Vector3(-10.0, 0.0, -14.0), Vector2(3.0, 26.0), Color(0.42, 0.40, 0.40))
	_ajouter_bande(Vector3(-2.0, 0.0, -2.0), Vector2(18.0, 3.0), Color(0.42, 0.40, 0.40))
	_ajouter_bande(Vector3(-16.0, 0.0, 8.0), Vector2(3.0, 20.0), Color(0.42, 0.40, 0.40))
	Mine.vide(self, Vector3(-22.0, 0.0, -14.0), Vector2(5.0, 8.0))
	Mine.vide(self, Vector3(8.0, 0.0, 18.0), Vector2(9.0, 6.0))
	_dais()
	if str(Partie.drapeaux.get("dilemme_orage", "")) != "surcharger":
		Orage.tuyau(self, Vector3(-26.0, 0.0, -24.0), Vector3(-13.0, 0.0, -24.0))
		Orage.tuyau(self, Vector3(-7.0, 0.0, -24.0), Vector3(14.0, 0.0, -24.0))
	for p in [Vector3(-2.0, 0.0, -14.0), Vector3(16.0, 0.0, 4.0), Vector3(-4.0, 0.0, 10.0)]:
		Orage.pylone(self, p, h.randf_range(7.0, 10.0))
	for k in 24:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 4.0) or p.distance_to(DAIS) < 12.0 or p.distance_to(ESCALIER) < 6.0 or absf(p.z + 24.0) < 2.0 \
				or p.distance_to(Vector3(-22.0, 0.0, -14.0)) < 10.0 or p.distance_to(Vector3(8.0, 0.0, 18.0)) < 11.0:
			continue
		_ajouter_roche(p, h.randf_range(0.5, 1.1), fer)
	var sort := str(Partie.drapeaux.get("sort_coeur_orage", ""))
	if sort == "" or sort == "honore":
		Orage.eclairs(self, 6614)
	_feu_de_camp(ESCALIER + Vector3(4.0, 0.0, 4.0))
	Orage.capteur(self, "capteur_coeur", Vector3(20.0, 0.0, -10.0))
	_gravure("coeur", DAIS + Vector3(-7.5, 0.0, 5.0), PI / 2.0)
	_coffre("coeur", Vector3(-26.0, 0.0, 26.0), {"pano_orage_bijou": 1, "grand_baume": 3, "remede": 2, "eclats": 300}, PI / 2.0)
	_gardien()
	if Partie.drapeaux.get("sorin_sauve", false):
		_ajouter_pnj("Sorin", PackedStringArray([
			"Il a trouvé un vieux manteau de technicien. Il ne porte plus l'aigle.",
			"« L'escalier monte au Faîte. Les Faîtiers vivent sous la Légate depuis vingt ans. Ils ne se battront pas pour toi. Pas tout de suite. »",
			"« L'Aînée est enchaînée au pied de la Porte. C'est avec elle que la Légate tient les bêtes du sommet. »",
		]), ESCALIER + Vector3(4.0, 0.0, -1.0), Color(0.50, 0.50, 0.46), 0.0, "pnj_sorin")
	_escalier(str(Partie.drapeaux.get("sort_coeur_orage", "")) != "")


## Le dais du gardien : une dalle ronde de cuivre, cerclée d'électrodes.
func _dais() -> void:
	var dalle := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = 8.0
	d.bottom_radius = 8.3
	d.height = 0.2
	d.radial_segments = 32
	d.material = _materiau(Color(0.50, 0.36, 0.26))
	dalle.mesh = d
	dalle.position = DAIS + Vector3(0.0, 0.05, 0.0)
	add_child(dalle)
	for i in 8:
		var a := TAU * i / 8.0 + PI / 8.0
		Orage.pylone(self, DAIS + Vector3(cos(a), 0.0, sin(a)) * 8.6, 3.0)
	_marquer_bati(DAIS, Vector2(17.0, 17.0), Color(0.50, 0.36, 0.26), true)


func _gardien() -> void:
	var vaincu: bool = "coeur_gardien" in Partie.ennemis_vaincus
	var sort := str(Partie.drapeaux.get("sort_coeur_orage", ""))
	if not vaincu:
		var bete: Node3D = Modeles.instancier("coeur_orage", 23)
		if bete:
			bete.position.y = 0.2
			Modeles.jouer(bete, "Idle")
		_ajouter_ennemi("coeur_gardien", DAIS, "coeur_orage", bete, 3.0)
		return
	match sort:
		"":
			var bete: Node3D = Modeles.instancier("coeur_orage", 23)
			if bete:
				bete.position = DAIS + Vector3(0.0, 0.1, 0.0)
				bete.rotation = Vector3(0.0, 0.6, 0.25)
				add_child(bete)
			_ajouter_lieu("Cœur-d'Orage, vaincu", PackedStringArray(), DAIS + Vector3(2.5, 0.0, 2.5), "E : décider de son sort", _sort, 3.6)
		"honore":
			var bete: Node3D = Modeles.instancier("coeur_orage", 23)
			if bete:
				bete.position = DAIS + Vector3(0.0, 0.2, 0.0)
				add_child(bete)
				Modeles.jouer(bete, "Idle")
			_ajouter_lieu("Cœur-d'Orage", PackedStringArray(["La créature-machine veille au milieu du dais. Ses éclairs tombent régulièrement, comme un cœur qui bat au repos."]), DAIS, "E : regarder", Callable(), 3.6)
		"libere":
			_ajouter_lieu("Dais vide", PackedStringArray(["Le dais est vide. Il ne reste qu'une odeur de pluie, et le ciel, au-dessus, est presque bleu."]), DAIS, "E : regarder", Callable())
		_:
			_ajouter_lieu("Dais éteint", PackedStringArray(["Plus un éclair. Les électrodes sont froides, et le plancher ne bat plus sous tes pieds."]), DAIS, "E : regarder", Callable())


func _sort() -> void:
	var i := await BoiteChoix.demander(self, "Le sort du Cœur-d'Orage",
		"La créature-machine est vaincue. Les bâtisseurs l'ont faite pour battre avec le cœur de la tour ; les pompes l'ont rendue folle. Ta créature pose la tête contre son flanc de cuivre.",
		[
			{"texte": "Le libérer", "detail": "Il s'endort dans une étincelle et quitte le dais. L'orage se dissipe, le cœur de la tour bat seul. · Alignement : Bon +15"},
			{"texte": "L'honorer", "detail": "Il reste au dais et règle le battement du cœur. Il te laisse son noyau. · Alignement : 0"},
			{"texte": "L'absorber", "detail": "Boire sa force : +25 PV, +3 MAG et +3 VIT pour chaque héros, et une Marque du Chaos. L'orage s'éteint sur tout l'étage. · Alignement : Chaos −15"},
		])
	var sorts := ["libere", "honore", "absorbe"]
	var deltas := [15, 0, -15]
	_choix_equipe("sort_coeur_orage", sorts[i], deltas[i])
	Partie.drapeaux["sort_coeur_orage"] = sorts[i]
	match i:
		0:
			Partie.ajouter_objet("etincelle_coeur")
			await _dire("Cœur-d'Orage", ["Ses plaques de cuivre s'ouvrent une à une. Au milieu, une étincelle bleue, qui vient se loger dans un verre à tes pieds.", "Au-dessus de vous, les nuages se déchirent. Pour la première fois, l'étage a un ciel."])
		1:
			Partie.ajouter_objet("noyau_orage")
			await _dire("Cœur-d'Orage", ["Il se redresse et reprend sa place au centre du dais. Un noyau de cuivre et de cristal roule jusqu'à toi.", "Reçu : Noyau d'orage."])
		2:
			for id in Partie.equipe_active():
				_renforcer(str(id), {"pv_max": 25, "magie": 3, "vitesse": 3})
				Partie.etat_heros(str(id)).choix["marque_chaos"] = true
			await _dire("Cœur-d'Orage", ["Tu poses la main sur son flanc. L'orage entier passe dans ton bras, puis s'éteint.", "La créature n'est plus qu'une statue de cuivre vert. Ta marque monte jusqu'à ton épaule."])
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


func _renforcer(id: String, bonus: Dictionary) -> void:
	var base := Donnees.entree("combattants", "combattants", id)
	var modifs: Dictionary = Partie.modifs_combattants.get(id, {})
	for st in bonus:
		var actuel := float(modifs.get(st, base.get(st, 0)))
		Partie.modifier_stat(id, st, int(actuel) + int(bonus[st]))


## L'escalier vers le Faîte : des marches de cristal qui sortent de l'orage, fermées par un mur
## d'éclairs tant que le Cœur-d'Orage garde le dais.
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
	var m := Silhouettes.lumineux(Color(0.80, 0.95, 0.70), 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.80, 0.95, 0.70, 0.22)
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
		_ajouter_lieu("Escalier dans l'orage", PackedStringArray([
			"Des marches de cristal montent vers une lumière verte, très haut. On entend des oiseaux, là-haut.",
			"Mais un rideau d'éclairs barre la première marche. Il bat au rythme du dais.",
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
		if ResourceLoader.exists(ETAGE_7):
			Partie.changer_zone(get_tree(), ETAGE_7, "")
		else:
			Partie.zone = chemin_scene()
			get_tree().change_scene_to_file.call_deferred(FIN_DEMO))
