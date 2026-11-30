extends "res://scripts/monde/zone_base.gd"
## Étage 6 · La Station de Hesk : des baraques de tôle accrochées aux tuyaux, où vivent les
## techniciens des pompes. Hesk, l'ingénieure, vient d'Ostrade ; sa fille respire grâce au
## cristal qu'on envoie là-bas. Ses relevés disent la vérité sur ce que coûtent les pompes.

const Mine := preload("res://scripts/monde/mine.gd")
const Orage := preload("res://scripts/monde/orage.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const Boutique := preload("res://scripts/systeme/boutique.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const POMPES := "res://scenes/zones/orage_pompes.tscn"
const STATION := Vector3(12.0, 0.0, -8.0)


func _init() -> void:
	couleur_sol = Color(0.43, 0.43, 0.46)
	vie = {"couleur_feuillage": Color(0.34, 0.35, 0.38), "couleur_feuillage_2": Color(0.40, 0.41, 0.44), "herbes": 0, "fleurs": 0, "plantes": 0, "papillons": 0, "lucioles": 6, "betes": 0, "oiseaux": 1,
		"faune_air": [["milan_noir", "neutre", 20, 21]]}
	points_arrivee["depart"] = Vector3(8.0, 1.0, 26.0)
	points_arrivee["depuis_passerelles"] = Vector3(8.0, 1.0, 26.0)
	points_arrivee["depuis_pompes"] = Vector3(-26.0, 1.0, -6.0)


func _choix() -> String:
	return str(Partie.drapeaux.get("dilemme_orage", ""))


func _construire_decor() -> void:
	_rumeur("station")
	var fer := _materiau(Color(0.30, 0.30, 0.33))
	var h := RandomNumberGenerator.new()
	h.seed = 6602
	_ajouter_bande(Vector3(8.0, 0.0, 12.0), Vector2(3.0, 34.0), Color(0.46, 0.44, 0.42))
	_ajouter_bande(Vector3(-8.0, 0.0, -6.0), Vector2(36.0, 3.0), Color(0.46, 0.44, 0.42))
	_ajouter_bande(STATION, Vector2(16.0, 10.0), Color(0.46, 0.44, 0.42))
	Mine.vide(self, Vector3(22.0, 0.0, 16.0), Vector2(5.0, 7.0))
	Mine.vide(self, Vector3(-14.0, 0.0, 16.0), Vector2(9.0, 6.0))
	# Les baraques de la station, en tôle grise, et la tour du relevé.
	for m in [[STATION + Vector3(-6.0, 0.0, -8.0), 0.0], [STATION + Vector3(7.0, 0.0, -7.5), -0.2], [STATION + Vector3(10.0, 0.0, 4.0), PI / 2.0]]:
		_batiment("maison_pierre", m[0], m[1], Color(0.48, 0.48, 0.50), {"hauteur": 4.0})
	_batiment("tour_cloche", STATION + Vector3(-10.0, 0.0, 3.0), 0.0, Color(0.44, 0.44, 0.47))
	Orage.tuyau(self, Vector3(-26.0, 0.0, -18.0), Vector3(26.0, 0.0, -18.0))
	Orage.tuyau(self, Vector3(-26.0, 0.0, 4.0), Vector3(2.0, 0.0, 4.0), 0.28)
	for p in [STATION + Vector3(-3.0, 0.0, 6.0), Vector3(-20.0, 0.0, -10.0), Vector3(20.0, 0.0, 2.0)]:
		Orage.pylone(self, p, h.randf_range(6.0, 9.0))
	_poser("caisse", STATION + Vector3(4.0, 0.0, 3.0), 0.3)
	_poser("caisse", STATION + Vector3(5.0, 0.0, 4.0), 1.0)
	_poser("tonneau", STATION + Vector3(-6.0, 0.0, -3.0), 0.0)
	for k in 26:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 4.0) or p.distance_to(STATION) < 13.0 or absf(p.z + 18.0) < 2.0 or absf(p.z - 4.0) < 1.5 \
				or p.distance_to(Vector3(22.0, 0.0, 16.0)) < 9.0 or p.distance_to(Vector3(-14.0, 0.0, 16.0)) < 11.0:
			continue
		_ajouter_roche(p, h.randf_range(0.5, 1.0), fer)
	Orage.eclairs(self, 6612)
	_feu_de_camp(STATION + Vector3(0.0, 0.0, 8.0))
	_hesk()
	_reserve()
	_bastien()
	if _choix() != "couper":
		_ajouter_pnj("Technicien fatigué", PackedStringArray([
			"Tu n'as pas l'uniforme. Tant mieux. Ici, les soldats gardent, nous, on répare.",
			"Les automates des bâtisseurs se sont réveillés quand on a branché les pompes. Ils croient défendre la tour. Ils n'ont peut-être pas tort.",
		]), STATION + Vector3(3.0, 0.0, -3.0), Color(0.45, 0.45, 0.42), 1.2, Personnages.apparence_combattant("technicien_imperial"))
	_elite("station_eveille", Vector3(-20.0, 0.0, -26.0), "eveille_station", {"pano_orage_tete": 1, "anneau_bobine": 1, "grand_baume": 1, "eclats": 260})
	_gravure("station", STATION + Vector3(0.0, 0.0, -4.5), 0.0)
	_coffre("station", Vector3(26.0, 0.0, -26.0), {"parchemin_bijoux": 1, "grand_baume": 2, "remede": 2, "eclats": 260}, PI)
	_ajouter_passage(Vector3(-28.5, 1.0, -6.0), Vector3(2.0, 2.0, 4.0), POMPES, "depuis_station", "Les Pompes")
	# Le passage caché de l'étage (fragment de sceau ou créature éveillée à l'élément).
	_passage_cache("etage_6", Vector3(-20.0, 0.0, 20.0), "foudre", {"animal": "anguille_electrique", "niveau": 23}, "dehors_6_journal")


# --- Hesk ---

func _hesk() -> void:
	if _choix() == "couper":
		_ajouter_lieu("Atelier de Hesk", PackedStringArray([
			"L'atelier est vide. La craie est restée sur le tableau, au milieu d'un chiffre.",
			"Sur l'établi, un petit dessin d'enfant : une maison grise, et un soleil.",
		]), STATION + Vector3(-5.0, 0.0, -2.0), "E : regarder", Callable(), 1.6)
		return
	_ajouter_pnj("Hesk, ingénieure des pompes", PackedStringArray(), STATION + Vector3(-4.0, 0.0, -2.0), Color(0.62, 0.58, 0.50), 0.0, "pnj_hesk",
		"E : parler", _parler_hesk)


func _parler_hesk() -> void:
	match _choix():
		"partager":
			await _dire("Hesk", [
				"Les pompes ne prennent plus qu'un filet. Ostrade en aura moins, mais assez pour les enfants. Et la tour guérira.",
				"Je vais devoir l'expliquer à la Légate. Elle ne comprendra pas. Mais d'autres, à Ostrade, comprendront.",
			])
			return
		"surcharger":
			await _dire("Hesk", [
				"Hesk a un bandage sur le front. Elle ne te regarde pas.",
				"« Douze techniciens étaient dans la salle des pompes. Tu le savais ? »",
				"« Ma fille va manquer d'air. La tour aussi, un peu. Tu as fait des ruines, rien d'autre. »",
			])
			return
	await Quetes.parler(self, "releves_hesk", "Hesk")
	if Quetes.finie("releves_hesk") and "lys" in Partie.equipe_active() and not Partie.drapeaux.get("lys_hesk", false):
		await _lys_et_hesk()


## Le temps fort de Lys : ce que coûte un soin.
func _lys_et_hesk() -> void:
	Partie.drapeaux["lys_hesk"] = true
	await _dire("Hesk", [
		"Lys regarde la courbe longtemps. Puis elle pose la main sur un tuyau, et ferme les yeux.",
		"« Quand je soigne, je prends aussi. Je l'ai toujours senti, au sanctuaire : un arbre qui sèche un peu à chaque fois. Je pensais que c'était normal. »",
		"Hesk hoche la tête. « Ma fille. Chaque bouffée d'air qu'elle prend, c'est un peu de cette tour. Je le savais aussi. Je ne voulais pas le voir. »",
		"« Alors qu'est-ce qu'on fait, nous, les soigneuses ? »",
	])
	var i := await BoiteChoix.demander(self, "Ce que coûte un soin",
		"Lys a compris que son soin tire sur le cœur de la tour, comme les pompes. Elle te regarde. C'est à elle de choisir, mais elle veut ton avis.",
		[
			{"texte": "Rendre autant qu'on prend", "detail": "Lys apprend à soigner en rendant à la tour ce qu'elle lui prend. Plus lent, plus juste. · Alignement de Lys : Bon +10"},
			{"texte": "Soigner, et ne pas y penser", "detail": "Les blessés d'abord. Lys reste une soignante prudente, sans changer sa façon de faire. · Alignement de Lys : 0"},
			{"texte": "Prendre ce qu'il faut", "detail": "Si la tour doit payer pour qu'on vive, qu'elle paie. Le soin de Lys devient plus fort, et plus avide. · Alignement de Lys : Chaos −10"},
		])
	var valeurs := ["rendre", "prudente", "prendre"]
	var deltas := [10, 0, -10]
	Partie.choix_heros("lys", "lys_soin", valeurs[i], deltas[i])
	match i:
		0:
			await _dire("Lys", ["« Alors je rendrai. Une goutte d'eau pour chaque goutte de sang. »", "Hesk sourit, pour la première fois. « Apprends-moi, quand tout sera fini. »"])
		1:
			await _dire("Lys", ["« Je ne sais pas faire autrement. Quelqu'un saigne, je le soigne. On verra le reste après. »"])
		2:
			await _dire("Lys", ["« La tour est grande. Les gens sont petits. Je prendrai ce qu'il faut. »", "Hesk la regarde comme on regarde quelqu'un qu'on reconnaît. Ce n'est pas un compliment."])
	Partie.sauver(chemin_scene(), heros.global_position)


func _reserve() -> void:
	_ajouter_pnj("Pell, magasinier", PackedStringArray(), STATION + Vector3(6.0, 0.0, -2.5), Color(0.50, 0.46, 0.40), 0.0, "pnj_forgeron",
		"E : parler", func():
			if _choix() == "surcharger":
				await _dire("Pell", ["… Tu as fait sauter la moitié de mes collègues. Mais l'argent n'a pas d'odeur. Fais vite."])
			await Boutique.ouvrir(self, "station"))
	_enclume_forge("Pell, magasinier", STATION + Vector3(8.5, 0.0, -1.0), 10)


func _bastien() -> void:
	var sort := str(Partie.drapeaux.get("sort_bastien", ""))
	if sort == "denonce":
		return
	_ajouter_pnj("Bastien, marchand ambulant", PackedStringArray(), STATION + Vector3(-1.0, 0.0, 9.5), Color(0.70, 0.55, 0.25), 0.0, "pnj_bastien",
		"E : parler", func():
			if sort == "pardonne":
				await _dire("Bastien", ["Personne ne vit ici, mais tout le monde achète. Les techniciens ont des salaires d'Ostrade. Ha !"])
			elif sort == "piege":
				await _dire("Bastien", ["La Légate est montée au Faîte hier. Elle ne lit plus mes rapports. Ça me vexe presque."])
			else:
				await _dire("Bastien", ["Il fait un temps de chien, mais le cuivre se vend bien."])
			if Quetes.finie("eclat_bastien"):
				await Boutique.ouvrir(self, "bastien"))
