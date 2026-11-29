extends "res://scripts/monde/zone_base.gd"
## Étage 3 · L'Antre du Mur : une salle immense taillée par personne, au fond de la Fracture.
## Sorin en garde l'entrée, avec Fané, sa créature sans couleur. Au milieu, le Mur, colosse
## de roche, tient la voûte sur ses épaules. Après le combat : Libérer, Honorer ou Absorber.
## Puis l'escalier vers l'étage 4.

const Mine := preload("res://scripts/monde/mine.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const REFUGE := "res://scenes/zones/fracture_refuge.tscn"
const FIN_DEMO := "res://scenes/menu/fin_demo.tscn"
const ETAGE_4 := "res://scenes/etages/etage_4.tscn"
const SEUIL := Vector3(-10.0, 0.0, -18.0)
const MUR := Vector3(-4.0, 0.0, 6.0)
const ESCALIER := Vector3(-24.0, 0.0, 22.0)

var _fin_lancee := false


func _init() -> void:
	couleur_sol = Color(0.34, 0.30, 0.26)
	vie = {"herbes": 0, "fleurs": 0, "plantes": 0, "lucioles": 16, "betes": 0, "oiseaux": 0}
	bords_fermes = ["est"]
	points_arrivee["depart"] = Vector3(-10.0, 1.0, -26.0)
	points_arrivee["depuis_refuge"] = Vector3(-10.0, 1.0, -26.0)
	points_arrivee["sommet"] = ESCALIER + Vector3(3.0, 1.0, -2.0)


func _construire_decor() -> void:
	var roche_mat := _materiau(Color(0.32, 0.28, 0.25))
	var h := RandomNumberGenerator.new()
	h.seed = 3304

	_ajouter_bande(Vector3(-10.0, 0.0, -22.0), Vector2(3.0, 16.0), Color(0.44, 0.38, 0.32))
	# Le seuil : une muraille de roche d'un bord à l'autre, percée d'une seule brèche.
	Mine.paroi(self, Vector3(-30.0, 0.0, -18.0), Vector3(-12.0, 0.0, -18.0), 6.0, 2.4)
	Mine.paroi(self, Vector3(-8.0, 0.0, -18.0), Vector3(30.0, 0.0, -18.0), 6.0, 2.4)
	Mine.etai(self, SEUIL, PI / 2.0 * 0.0, 3.8, 3.8)

	# La salle : une dalle ronde usée, des piliers colossaux, des veines ambrées.
	var dalle := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = 11.0
	d.bottom_radius = 11.3
	d.height = 0.2
	d.radial_segments = 40
	d.material = _materiau(Color(0.38, 0.34, 0.30))
	dalle.mesh = d
	dalle.position = MUR + Vector3(0.0, 0.05, 0.0)
	add_child(dalle)
	for i in 8:
		var a := TAU * i / 8.0 + 0.4
		var p := MUR + Vector3(cos(a), 0.0, sin(a)) * 14.0
		if p.distance_to(ESCALIER) < 7.0 or pres_du_coeur(p, 2.0) or p.z < -15.0:
			continue
		_colonne(p, roche_mat)
	for k in 30:
		var p := Vector3(h.randf_range(-28.0, 28.0), 0.0, h.randf_range(-15.0, 28.0))
		if p.distance_to(MUR) < 13.0 or pres_du_coeur(p, 3.0) or p.distance_to(ESCALIER) < 6.0:
			continue
		if k % 3 == 0:
			Mine.cristaux(self, p, h, Color(0.90, 0.70, 0.42), 4, 1.2, true)
		else:
			_ajouter_roche(p, h.randf_range(1.0, 2.2), roche_mat)
	for k in 10:
		var p := Vector3(h.randf_range(-28.0, 18.0), 0.0, h.randf_range(-29.0, -21.0))
		if absf(p.x + 10.0) < 3.0 or pres_du_coeur(p, 3.0):
			continue
		_ajouter_roche(p, h.randf_range(0.8, 1.6), roche_mat)

	_feu_de_camp(Vector3(-5.0, 0.0, -25.0))
	_gravure("antre", MUR + Vector3(8.0, 0.0, -7.0), -0.7)
	_coffre("antre", Vector3(16.0, 0.0, 24.0), {"pano_roc_bijou": 1, "grand_baume": 2, "remede": 2, "eclats": 150}, -PI * 0.75)

	_sorin()
	_le_mur()
	_escalier(str(Partie.drapeaux.get("sort_mur", "")) != "")
	_ajouter_passage(Vector3(-10.0, 1.0, -28.5), Vector3(4.0, 2.0, 2.0), REFUGE, "depuis_antre", "Refuge des Cavés")


func _colonne(p: Vector3, mat: Material) -> void:
	var corps := StaticBody3D.new()
	corps.position = p
	add_child(corps)
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 1.4
	c.bottom_radius = 1.9
	c.height = 14.0
	c.radial_segments = 8
	c.material = mat
	mi.mesh = c
	mi.position.y = 7.0
	corps.add_child(mi)
	var col := CollisionShape3D.new()
	var f := CylinderShape3D.new()
	f.radius = 1.9
	f.height = 14.0
	col.shape = f
	col.position.y = 7.0
	corps.add_child(col)
	_marquer_bati(p, Vector2(3.8, 3.8), Color(0.24, 0.22, 0.20), true)


# --- Sorin, le rival ---

func _sorin() -> void:
	if not "antre_sorin" in Partie.ennemis_vaincus:
		_ajouter_ennemi("antre_sorin", SEUIL + Vector3(0.0, 0.0, 0.5), "sorin", null, 1.8)
		return
	if Partie.drapeaux.get("sorin_fracture", false):
		return
	_ajouter_pnj("Sorin", PackedStringArray(), SEUIL + Vector3(1.5, 0.0, 3.0), Color(0.55, 0.55, 0.60), 0.0, "pnj_sorin",
		"E : parler", func():
			Partie.drapeaux["sorin_fracture"] = true
			await _dire("Sorin", [
				"Il a un genou à terre. Sa créature, Fané, se recolle à lui comme une ombre grise. Elle n'a plus de couleur du tout.",
				"« Tu te bats bien. Pour quelqu'un qui n'a jamais rien perdu. »",
				"« Moi aussi, j'ai été appelé. Le Reliquaire des Saules. Ma tour. L'Empire l'a ouverte quand j'avais douze ans. »",
				"« Ils ont pris le cristal, tout le cristal, et les gardiens. Maintenant il n'y pousse plus rien. Fané est né là-bas, à moitié. »",
				"« La Légate a promis : si je lui ouvre assez de tours, elle me rendra la mienne. Alors j'ouvre. »",
				"« Le Mur est derrière moi. Vas-y. De toute façon, il finira comme les nôtres. »",
				"Il se relève, et il s'en va vers le haut, par une fente dans la roche que tu n'avais pas vue.",
			])
			Partie.sauver(chemin_scene(), heros.global_position)
			recharger())


# --- Le Mur, gardien de la Terre ---

func _le_mur() -> void:
	var vaincu: bool = "antre_mur" in Partie.ennemis_vaincus
	var sort := str(Partie.drapeaux.get("sort_mur", ""))
	if not vaincu:
		var colosse: Node3D = Modeles.instancier("le_mur", 13)
		if colosse:
			Modeles.jouer(colosse, "Idle")
		_ajouter_ennemi("antre_mur", MUR, "le_mur", colosse, 3.2)
		return
	match sort:
		"":
			var colosse: Node3D = Modeles.instancier("le_mur", 13)
			if colosse:
				colosse.position = MUR + Vector3(0.0, -0.4, 0.0)
				colosse.rotation = Vector3(0.15, 0.4, 0.0)
				add_child(colosse)
			_ajouter_lieu("Le Mur, vaincu", PackedStringArray([
				"Le colosse s'est assis sur la dalle. La voûte, au-dessus, gronde doucement.",
				"Ses épaules ne portent plus rien. Il attend.",
			]), MUR + Vector3(3.0, 0.0, 2.5), "E : décider de son sort", _sort_mur, 4.6)
		"libere":
			_ajouter_lieu("Là où se tenait le Mur", PackedStringArray(["Une pierre tiède, ronde, posée au milieu de la dalle. Les veines du plafond se sont éteintes une à une, puis rallumées, plus calmes."]), MUR, "E : regarder", Callable())
		"honore":
			var colosse: Node3D = Modeles.instancier("le_mur", 13)
			if colosse:
				colosse.position = MUR + Vector3(0.0, 0.0, 6.0)
				add_child(colosse)
				Modeles.jouer(colosse, "Idle")
			_ajouter_lieu("Le Mur", PackedStringArray(["Le colosse a repris la voûte sur ses épaules. Il te laisse passer sans bouger. « Monte. Je tiens. »"]), MUR + Vector3(0.0, 0.0, 3.0), "E : parler", Callable(), 4.6)
		"absorbe":
			_ajouter_lieu("Dalle fendue", PackedStringArray(["La dalle est fendue en deux. De la poussière tombe du plafond, sans arrêt, comme un sablier."]), MUR, "E : regarder", Callable())


func _sort_mur() -> void:
	var i := await BoiteChoix.demander(self, "Le sort du Mur",
		"Le colosse de roche est vaincu. Les bâtisseurs l'ont lié ici pour porter la voûte de la Fracture. Ta créature pose la tête contre sa jambe de pierre.",
		[
			{"texte": "Le libérer", "detail": "Il s'endort dans une pierre et quitte l'antre. La roche se tasse, les galeries tremblent un peu, mais il est libre. · Alignement : Bon +15"},
			{"texte": "L'honorer", "detail": "Il reprend la voûte et laisse passer les Appelés. Il te confie un morceau de son cœur. · Alignement : 0"},
			{"texte": "L'absorber", "detail": "Boire sa force : +35 PV, +3 DÉF et +3 RÉS pour chaque héros, et une Marque du Chaos. La Fracture s'effrite. · Alignement : Chaos −15"},
		])
	var sorts := ["libere", "honore", "absorbe"]
	var deltas := [15, 0, -15]
	_choix_equipe("sort_mur", sorts[i], deltas[i])
	Partie.drapeaux["sort_mur"] = sorts[i]
	match i:
		0:
			Partie.ajouter_objet("pierre_du_mur")
			await _dire("Le Mur", [
				"Le colosse se replie sur lui-même, bloc après bloc, jusqu'à n'être qu'une pierre ronde et tiède.",
				"La voûte gronde, longtemps. Puis elle tient. Toute seule.",
			])
		1:
			Partie.ajouter_objet("coeur_du_mur")
			await _dire("Le Mur", [
				"Il se relève, lentement, et reprend la voûte sur ses épaules.",
				"Un bloc de roche veinée de cristal se détache de sa poitrine et roule à tes pieds. Reçu : Cœur du Mur.",
			])
		2:
			for id in Partie.equipe_active():
				_renforcer(str(id), {"pv_max": 35, "defense": 3, "resistance": 3})
				Partie.etat_heros(str(id)).choix["marque_chaos"] = true
			await _dire("Le Mur", [
				"Tu poses la main sur la roche. Le poids de toute la Fracture te traverse, puis se change en force.",
				"Le colosse s'effondre en gravats. Au plafond, une fissure s'ouvre. Ta marque s'étend encore.",
			])
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


func _renforcer(id: String, bonus: Dictionary) -> void:
	var base := Donnees.entree("combattants", "combattants", id)
	var modifs: Dictionary = Partie.modifs_combattants.get(id, {})
	for st in bonus:
		var actuel := float(modifs.get(st, base.get(st, 0)))
		Partie.modifier_stat(id, st, int(actuel) + int(bonus[st]))


## L'escalier vers l'étage 4, taillé dans la paroi sud-ouest : muré d'éboulis tant que le Mur tient l'antre.
func _escalier(ouvert: bool) -> void:
	var pierre := _materiau(Color(0.36, 0.32, 0.29))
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
	var m := Silhouettes.lumineux(Color(1.0, 0.80, 0.55), 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.80, 0.55, 0.22)
	rc.material = m
	rai.mesh = rc
	rai.position = ESCALIER + Vector3(0.0, 7.0, 4.0)
	rai.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rai)
	_marquer_bati(ESCALIER + Vector3(0.0, 0.0, 2.0), Vector2(3.0, 5.0), Color(0.45, 0.42, 0.40))
	if not ouvert:
		for k in 3:
			_ajouter_roche(ESCALIER + Vector3(-1.0 + k * 1.0, 0.0, -0.6), 1.1, _materiau(Color(0.34, 0.30, 0.27)))
		_ajouter_lieu("Escalier muré", PackedStringArray([
			"Des marches montent dans la paroi, vers une lueur rouge et chaude.",
			"Mais des blocs énormes les bouchent. Rien d'humain ne pourrait les bouger.",
		]), ESCALIER + Vector3(2.0, 0.0, -2.0), "E : examiner", Callable(), 1.6)
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(3.2, 4.0, 0.8)
		col.shape = f
		col.position = Vector3(0.0, 2.0, -0.4)
		corps.add_child(col)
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
		if ResourceLoader.exists(ETAGE_4):
			Partie.changer_zone(get_tree(), ETAGE_4, "")
		else:
			Partie.zone = chemin_scene()
			get_tree().change_scene_to_file.call_deferred(FIN_DEMO))
