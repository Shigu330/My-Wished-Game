extends "res://scripts/monde/zone_base.gd"
## Étage 5 · L'Archive des bâtisseurs : des ruines au bout de l'île, où cinq cristaux gardent les
## voix de ceux qui ont bâti la tour. Écoutées toutes les cinq, elles disent la vieille faute :
## le cristal est la sève du monde, et c'est leur machine qui a causé la Grande Cendrée.
## Le dilemme de l'étage se joue au cœur de l'Archive : que faire de la vérité ?

## Le coffre, contre la paroi ouest : aucun rocher dessus (SUIVI P-75).
const COFFRE := Vector3(-26.0, 0.0, -12.0)
const Mine := preload("res://scripts/monde/mine.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const VEILLEURS := "res://scenes/zones/vents_veilleurs.tscn"
const CERCLE := Vector3(-8.0, 0.0, -6.0)
const VOIX := [
	["Nous avons trouvé la sève de la terre, figée en pierre claire, sous les racines du monde. Nous l'avons appelée cristal.", "Un peu de cristal, et les champs donnaient deux fois. L'air des villes redevenait doux."],
	["Chaque saison, nous en avons pris un peu plus. Il le fallait : nous étions de plus en plus nombreux.", "Les ouvriers creusaient. Nous, nous comptions."],
	["Au sud, la terre a séché d'abord. Puis le ciel a noirci. Les ouvriers disaient que c'était le cristal qu'on arrachait.", "Ils avaient raison. Nous le savions. Nous avons continué."],
	["Nous avons bâti les tours pour garder ce qui restait de vivant. Sept étages, un gardien à chaque étage, et le Pacte pour que les bêtes vivent sans cristal.", "Mais une tour ne tient pas tout le monde."],
	["Nous avons choisi qui entrerait. Nous avons fermé les portes sur ceux qui les avaient construites.", "S'ils survivent, dehors, dans la cendre… qu'ils nous pardonnent, un jour. Nous, nous ne le pourrons pas."],
]


func _init() -> void:
	couleur_sol = Color(0.50, 0.52, 0.48)
	vie = {"herbes": 160, "fleurs": 20, "plantes": 10, "lucioles": 0, "betes": 0, "oiseaux": 3,
		"couleur_herbe": Color(0.48, 0.54, 0.42),
		"faune_air": [["milan_noir", "neutre", 17, 18]]}
	bords_fermes = ["sud"]
	points_arrivee["depart"] = Vector3(26.0, 1.0, -6.0)
	points_arrivee["depuis_veilleurs"] = Vector3(26.0, 1.0, -6.0)


func _construire_decor() -> void:
	var roche_mat := _materiau(Color(0.66, 0.66, 0.64))
	var h := RandomNumberGenerator.new()
	h.seed = 5503
	_ajouter_bande(Vector3(10.0, 0.0, -6.0), Vector2(34.0, 3.0), Color(0.62, 0.60, 0.54))
	Mine.vide(self, Vector3(-20.0, 0.0, 18.0), Vector2(9.0, 7.0))
	Mine.vide(self, Vector3(14.0, 0.0, 16.0), Vector2(6.0, 5.0))
	_ruines()
	for k in 28:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 4.0) or p.distance_to(CERCLE) < 12.0 or p.distance_to(Vector3(-20.0, 0.0, 18.0)) < 11.0 or p.distance_to(Vector3(14.0, 0.0, 16.0)) < 8.0 or p.distance_to(COFFRE) < 3.0:
			continue
		if k % 3 == 0:
			_poser("pierre_taillee", p, h.randf() * TAU)
		else:
			_ajouter_roche(p, h.randf_range(0.6, 1.3), roche_mat)
	if not "archive_archivistes" in Partie.ennemis_vaincus and str(Partie.drapeaux.get("dilemme_vents", "")) == "":
		_ajouter_ennemi("archive_archivistes", Vector3(8.0, 0.0, -6.0), "archivistes")
	_plume("archive_plume", Vector3(-26.0, 0.0, -26.0))
	_elite("archive_eveille", Vector3(-24.0, 0.0, 4.0), "eveille_archive", {"pano_plume_tete": 1, "grand_baume": 2, "eclats": 240, "arc_nuages": 1})
	_gravure("archive", CERCLE + Vector3(10.0, 0.0, 0.5), -PI / 2.0)
	_coffre("archive", COFFRE, {"parchemin_phenix": 1, "grand_baume": 2, "remede": 2, "eclats": 240}, PI / 2.0)
	_feu_de_camp(Vector3(20.0, 0.0, 2.0))
	_ajouter_passage(Vector3(28.5, 1.0, -6.0), Vector3(2.0, 2.0, 4.0), VEILLEURS, "depuis_archive", "Sanctuaire des Veilleurs")
	# Le passage caché de l'étage (fragment de sceau ou créature éveillée à l'élément).
	_passage_cache("etage_5", Vector3(20.0, 0.0, 20.0), "vent", {"animal": "chouette_effraie", "niveau": 21}, "dehors_5_plume")


## Les ruines : une salle ronde sans toit, des colonnes brisées, cinq cristaux de voix en couronne
## et le cœur de l'Archive au milieu.
func _ruines() -> void:
	var pierre := _materiau(Color(0.74, 0.72, 0.68))
	var dalle := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = 9.0
	d.bottom_radius = 9.2
	d.height = 0.15
	d.radial_segments = 40
	d.material = pierre
	dalle.mesh = d
	dalle.position = CERCLE + Vector3(0.0, 0.05, 0.0)
	add_child(dalle)
	for i in 12:
		var a := TAU * i / 12.0
		if absf(angle_difference(a, 0.0)) < 0.3:
			continue
		var corps := StaticBody3D.new()
		corps.position = CERCLE + Vector3(cos(a), 0.0, sin(a)) * 10.0
		add_child(corps)
		var col_m := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.6
		c.bottom_radius = 0.7
		c.height = 2.0 + float((i * 7) % 5)
		c.material = pierre
		col_m.mesh = c
		col_m.position.y = c.height / 2.0
		corps.add_child(col_m)
		var col := CollisionShape3D.new()
		var f := CylinderShape3D.new()
		f.radius = 0.7
		f.height = c.height
		col.shape = f
		col.position.y = c.height / 2.0
		corps.add_child(col)
	_marquer_bati(CERCLE, Vector2(20.0, 20.0), Color(0.62, 0.60, 0.56), true)
	var choix := str(Partie.drapeaux.get("dilemme_vents", ""))
	var h := RandomNumberGenerator.new()
	h.seed = 5510
	for i in VOIX.size():
		var a := TAU * i / VOIX.size() + PI
		var pos := CERCLE + Vector3(cos(a), 0.0, sin(a)) * 6.0
		var ecoutee: bool = Partie.drapeaux.get("voix_%d" % (i + 1), false)
		Mine.cristaux(self, pos, h, Color(0.75, 0.88, 1.0) if not ecoutee else Color(0.95, 0.90, 0.70), 3, 0.7, true)
		var idx := i
		_ajouter_lieu("Voix %d" % (i + 1), PackedStringArray(), pos + Vector3(0.0, 0.0, 0.0), "E : écouter", func(): _ecouter(idx), 1.6)
	var coeur := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.7
	s.height = 1.4
	s.material = Silhouettes.lumineux(Color(0.85, 0.92, 1.0) if choix != "pomper" else Color(0.45, 0.45, 0.48), 1.8)
	coeur.mesh = s
	coeur.position = CERCLE + Vector3(0.0, 1.4, 0.0)
	add_child(coeur)
	_ajouter_lieu("Cœur de l'Archive", PackedStringArray(), CERCLE, "E : toucher", _coeur, 2.4)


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


func _ecouter(i: int) -> void:
	var nouvelle: bool = not Partie.drapeaux.get("voix_%d" % (i + 1), false)
	Partie.drapeaux["voix_%d" % (i + 1)] = true
	var lignes: Array = ["Tu poses la main sur le cristal. Une voix sort de la pierre, calme, très vieille."]
	lignes.append_array(VOIX[i])
	if nouvelle and "sena" in Partie.equipe_active() and i == 2:
		lignes.append("Sena a cessé de prendre des notes. Il regarde le cristal sans rien dire.")
	await _dire("Voix %d" % (i + 1), lignes)
	if nouvelle:
		Partie.sauver(chemin_scene(), heros.global_position)
		recharger()


func _voix_entendues() -> int:
	var n := 0
	for i in VOIX.size():
		if Partie.drapeaux.get("voix_%d" % (i + 1), false):
			n += 1
	return n


func _coeur() -> void:
	var choix := str(Partie.drapeaux.get("dilemme_vents", ""))
	if choix != "":
		match choix:
			"dire":
				await _dire("Cœur de l'Archive", ["Le cœur bat doucement. Par lui, les cinq voix passent dans les cristaux de chaque palier de la tour."])
			"garder":
				await _dire("Cœur de l'Archive", ["Le cœur dort. Les voix restent ici, entre les Veilleurs et toi."])
			_:
				await _dire("Cœur de l'Archive", ["Le cœur est gris. Tu lui as pris ce qu'il savait de plus dangereux."])
		return
	var n := _voix_entendues()
	if n < VOIX.size():
		await _dire("Cœur de l'Archive", [
			"Une sphère de cristal flotte au-dessus de la dalle. Elle reste muette.",
			"« Cinq voix, une vérité. » Tu en as écouté %d." % n,
		])
		return
	if not "archive_archivistes" in Partie.ennemis_vaincus:
		Partie.ennemis_vaincus.append("archive_archivistes")
	var lignes := [
		"La sphère s'allume. Les cinq voix parlent ensemble, puis se taisent.",
		"Le cristal, c'est la sève du monde. Les bâtisseurs l'ont arrachée jusqu'à tuer la terre. La Grande Cendrée, c'est eux.",
		"Et ceux qu'on appelle l'Empire des Cendres, les Restés… ce sont les enfants des ouvriers qu'on a laissés dehors.",
		"L'Empire a raison d'être en colère. Mais en brûlant le cristal des tours, il refait la même faute.",
	]
	if "sena" in Partie.equipe_active():
		lignes.append("Sena referme son carnet. « Mère Hulotte nous racontait que les bâtisseurs étaient des sages. Elle ne savait pas. Personne ne savait. »")
	await _dire("Cœur de l'Archive", lignes)
	var i := await BoiteChoix.demander(self, "Que faire de la vérité ?",
		"Le cœur de l'Archive peut faire passer les voix dans les cristaux de chaque palier. Ou se taire. Ou te donner la méthode des bâtisseurs.",
		[
			{"texte": "La dire à toute la tour", "detail": "Les voix passent par les cristaux de chaque palier. Les étages se révoltent à moitié : la honte, la colère, la pitié pour les Restés. · Alignement : Bon +10"},
			{"texte": "La garder", "detail": "Les Veilleurs gardent le secret, et toi aussi. La tour reste calme. Le sanctuaire des Veilleurs devient ton refuge. · Alignement : 0"},
			{"texte": "Apprendre à pomper", "detail": "Voler la méthode des bâtisseurs pour tirer le cristal : chaque héros apprend Pompe de cristal (un drain) et gagne +4 MAG. Les Veilleurs te bannissent. · Alignement : Chaos −10"},
		])
	var choix_ids := ["dire", "garder", "pomper"]
	var deltas := [10, 0, -10]
	_choix_equipe("dilemme_vents", choix_ids[i], deltas[i])
	Partie.drapeaux["dilemme_vents"] = choix_ids[i]
	match i:
		0:
			await _dire("Cœur de l'Archive", ["Tu poses les deux mains sur la sphère. Elle chante. Loin en dessous, sur chaque palier, un cristal se met à parler.", "À Souchebrune, à Mareuil, au refuge des Cavés, dans les forges, des gens s'arrêtent et écoutent."])
		1:
			await _dire("Cœur de l'Archive", ["Tu retires ta main. La sphère s'éteint doucement.", "Quand tu reviendras au sanctuaire, Aïla saura. Elle te fera une place près du feu."])
		2:
			Partie.ajouter_objet("methode_pompe")
			for id in Partie.equipe_active():
				Partie.renforcer(str(id), {"magie": 4})
				var e_h := Partie.etat_heros(str(id))
				var ap: Array = e_h.get("competences_apprises", [])
				if not "pompe_de_cristal" in ap:
					ap.append("pompe_de_cristal")
				e_h.competences_apprises = ap
			await _dire("Cœur de l'Archive", ["Tu fouilles la sphère comme on fouille une poche. Elle se défend, puis cède : des gestes, des chiffres, des schémas de machines.", "La sphère devient grise. Reçu : Méthode des bâtisseurs. Chaque héros apprend Pompe de cristal."])
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()
