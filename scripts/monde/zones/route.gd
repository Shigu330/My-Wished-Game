extends "res://scripts/monde/zone_base.gd"
## Deuxième zone : la route marchande (formes provisoires).

const FORET := "res://scenes/test/scene_test.tscn"
const Quetes := preload("res://scripts/systeme/quetes.gd")
const Boutique := preload("res://scripts/systeme/boutique.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
## La charrette d'Odile, renversée en travers de la route par des pillards.
const CARAVANE := Vector3(0.0, 0.0, 12.0)


func _init() -> void:
	couleur_sol = Color(0.50, 0.55, 0.34)
	vie = {"herbes": 600, "fleurs": 110, "papillons": 7, "betes": 4, "couleur_herbe": Color(0.42, 0.52, 0.28),
		"faune_sol": [["ecureuil_roux", "proie", 2, 4], ["blaireau", "neutre", 3, 5], ["hermine", "proie", 4, 6], ["hermine", "proie", 4, 6]],
		"faune_air": [["martinet_noir", "proie", 2, 4], ["milan_noir", "predateur", 3, 5]]}
	points_arrivee["depart"] = Vector3(0.0, 1.0, 24.0)
	points_arrivee["depuis_foret"] = Vector3(0.0, 1.0, 24.0)
	points_arrivee["depuis_poste"] = Vector3(24.0, 1.0, 0.0)


func _construire_decor() -> void:
	var tronc_mat := _materiau(Color(0.40, 0.30, 0.22))
	var feuille_mat := _materiau(Color(0.32, 0.45, 0.25))
	var roche_mat := _materiau(Color(0.56, 0.54, 0.50))
	var bois_mat := _materiau(Color(0.48, 0.36, 0.24))

	# La route arrive du bois au sud et tourne vers l'est, vers le Poste :
	# elle longe la racine maîtresse, au sud-est.
	_ajouter_bande(Vector3(0.0, 0.0, 15.0), Vector2(4.0, 30.0), Color(0.62, 0.52, 0.38))
	_ajouter_bande(Vector3(15.0, 0.0, 0.0), Vector2(30.0, 4.0), Color(0.62, 0.52, 0.38))

	# Clôtures de part et d'autre de la route : [début, fin] de chaque côté.
	var clotures := [
		[Vector3(-4.0, 0.0, 28.0), Vector3(-4.0, 0.0, -4.0)], [Vector3(-4.0, 0.0, -4.0), Vector3(28.0, 0.0, -4.0)],
		[Vector3(4.0, 0.0, 28.0), Vector3(4.0, 0.0, 4.0)], [Vector3(4.0, 0.0, 4.0), Vector3(28.0, 0.0, 4.0)],
	]
	for c in clotures:
		var a: Vector3 = c[0]
		var b: Vector3 = c[1]
		# La barrière du catalogue (P-173) ; les poteaux et planches en boîtes ne restent qu'en repli.
		if _cloture("barriere", a, b, {"hauteur": 1.1}) > 0:
			continue
		var n := int(a.distance_to(b) / 4.0)
		for k in n + 1:
			var p := a.lerp(b, float(k) / maxf(n, 1))
			var poteau := MeshInstance3D.new()
			var boite := BoxMesh.new()
			boite.size = Vector3(0.2, 1.0, 0.2)
			boite.material = bois_mat
			poteau.mesh = boite
			poteau.position = p + Vector3(0.0, 0.5, 0.0)
			add_child(poteau)
			if k == n:
				continue
			var barre := MeshInstance3D.new()
			var planche := BoxMesh.new()
			planche.size = Vector3(0.1, 0.12, a.distance_to(b) / maxf(n, 1))
			planche.material = bois_mat
			barre.mesh = planche
			var suivant := a.lerp(b, float(k + 1) / maxf(n, 1))
			barre.position = (p + suivant) / 2.0 + Vector3(0.0, 0.75, 0.0)
			barre.look_at_from_position(barre.position, suivant + Vector3(0.0, 0.75, 0.0), Vector3.UP)
			add_child(barre)

	if not await souffler():
		return
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 451
	for i in 26:
		var pos := Vector3(hasard.randf_range(-27.0, 27.0), 0.0, hasard.randf_range(-27.0, 27.0))
		if (absf(pos.x) < 7.0 and pos.z > -7.0) or (absf(pos.z) < 7.0 and pos.x > -7.0):
			continue
		_ajouter_arbre(pos, hasard.randf_range(0.9, 1.4), tronc_mat, feuille_mat)
		if not await souffler():
			return
	if not await souffler():
		return
	for i in 12:
		var pos := Vector3(hasard.randf_range(-26.0, 26.0), 0.0, hasard.randf_range(-26.0, 26.0))
		if (absf(pos.x) < 6.0 and pos.z > -6.0) or (absf(pos.z) < 6.0 and pos.x > -6.0):
			continue
		_ajouter_roche(pos, hasard.randf_range(0.4, 1.0), roche_mat)

	if not await souffler():
		return
	# Bastien n'a plus rien à vendre : il demande un éclat du Poste, puis rouvre sa charrette.
	_ajouter_pnj("Bastien, marchand ambulant", PackedStringArray(), Vector3(-2.0, 0.0, 6.0), Color(0.70, 0.55, 0.25), 0.0, "pnj_bastien",
		"E : parler", func():
			if Quetes.etat("lettre_odile") == "en_cours":
				await Quetes.parler(self, "lettre_odile", "Bastien")
			await Quetes.parler(self, "eclat_bastien", "Bastien")
			if Quetes.finie("eclat_bastien"):
				await Boutique.ouvrir(self, "bastien"))
	# Sa charrette, son âne… enfin, sa charrette.
	_poser("charrette", Vector3(-4.2, 0.0, 7.2), 0.4)
	_poser("tonneau", Vector3(-3.0, 0.0, 8.4), 0.0)
	_poser("sacs", Vector3(-1.0, 0.0, 7.6), 1.2)
	_poser("caisse", Vector3(-4.6, 0.0, 5.2), 0.3)

	if not await souffler():
		return
	# La hache de Tobie, lâchée au bord de la route quand il a fui la patrouille.
	if not Quetes.ramasse("route_hache") and not Quetes.finie("hache_tobie"):
		var hache := _poser("hache", Vector3(-5.6, 0.0, 17.0), 1.9)
		if hache:
			hache.rotation.z = PI / 2.0  # couchée dans l'herbe
		var ref := {}
		ref.lieu = _ajouter_lieu("Une hache", PackedStringArray(), Vector3(-5.6, 0.0, 17.0), "E : ramasser", func():
			await Quetes.ramasser(self, "route_hache", "hache_tobie", 1, "Une hache de bûcheron, couchée dans l'herbe. Un T est gravé sur le manche.")
			if hache:
				hache.queue_free()
			ref.lieu.queue_free(), 1.2)

	if not await souffler():
		return
	_caravane()

	if not await souffler():
		return
	# Au nord-ouest, loin de la route, un ratel a fait son terrier sous la borne.
	_elite("route_eveille", Vector3(-17.0, 0.0, -15.0), "eveille_route", {"griffe_ratel": 1, "baume": 1, "eclats": 70})

	if not await souffler():
		return
	# La patrouille tient le virage, là où la route part vers le Poste.
	_ajouter_ennemi("route_patrouille_1", Vector3(9.0, 0.0, 0.0), "patrouille_imperiale")

	if not await souffler():
		return
	# Une borne des bâtisseurs, loin de la route, dans le coin nord-ouest.
	_gravure("route", Vector3(-21.0, 0.0, -20.0), 0.8)

	_ajouter_passage(Vector3(0.0, 1.0, 28.5), Vector3(5.0, 2.0, 2.0), FORET, "depuis_route", "Bois de Cendre")
	_ajouter_passage(Vector3(28.5, 1.0, 0.0), Vector3(2.0, 2.0, 5.0), "res://scenes/zones/poste.tscn", "depuis_route", "Poste impérial")


# --- La caravane attaquée ---

func _caravane() -> void:
	var choix: String = str(Partie.drapeaux.get("odile", ""))
	# La charrette renversée et ses sacs éventrés restent là, quoi qu'il arrive.
	var charrette := _poser("charrette", CARAVANE + Vector3(2.2, 0.0, 0.6), 1.2)
	if charrette:
		charrette.rotation.z = 1.25
		charrette.position.y = 0.4
	_poser("sacs", CARAVANE + Vector3(-1.4, 0.0, 1.2), 0.3)
	_poser("sacs", CARAVANE + Vector3(0.8, 0.0, -1.6), 2.1)
	_poser("caisse", CARAVANE + Vector3(-2.0, 0.0, -0.8), 0.7)
	if choix != "":
		return
	if not "route_pillards" in Partie.ennemis_vaincus:
		_ajouter_ennemi("route_pillards", CARAVANE + Vector3(0.0, 0.0, -1.5), "pillards_route")
	_ajouter_pnj("Odile, colporteuse", PackedStringArray(), CARAVANE + Vector3(2.6, 0.0, -1.4), Color(0.35, 0.55, 0.40), 0.0, "pnj_odile",
		"E : parler", func():
			if not "route_pillards" in Partie.ennemis_vaincus:
				await _dire("Odile", ["À l'aide ! Ils prennent tout ! Ma charrette, mes herbes, tout !"])
				return
			await _odile())


func _odile() -> void:
	await _dire("Odile", [
		"Ils sont partis… Merci. Sans vous, j'y laissais ma charrette, et peut-être plus.",
		"Je suis Odile. Je porte des herbes et du fil de hameau en hameau, autour de la racine.",
	])
	var i := await BoiteChoix.demander(self, "Odile, colporteuse",
		"Ses marchandises sont éparpillées dans l'herbe. Elle te regarde, inquiète, en serrant son sac contre elle.",
		[
			{"texte": "« Ramasse tes affaires, on t'escorte jusqu'au virage. »", "detail": "Elle garde tout. · Alignement : Bon +10"},
			{"texte": "« Un petit quelque chose pour la peine ? »", "detail": "Elle paie ce qu'elle peut. · Alignement : 0"},
			{"texte": "« Ce qui est par terre est à nous. »", "detail": "Tu te sers dans ses sacs. · Alignement : Chaos −10"},
		])
	var noms := ["aidee", "payee", "depouillee"]
	_choix_equipe("odile", noms[i], [10, 0, -10][i])
	Partie.drapeaux["odile"] = noms[i]
	match i:
		0:
			Partie.ajouter_objet("lettre_odile", 1)
			Partie.drapeaux["quete_lettre_odile"] = "en_cours"
			Partie.drapeaux["quete_ordre_lettre_odile"] = Time.get_unix_time_from_system()
			await _dire("Odile", ["Vous êtes de braves gens. Tenez : portez cette lettre à Bastien, le marchand, un peu plus loin.",
				"C'est un vieil ami. Il saura vous remercier mieux que moi.", "Reçu : Lettre d'Odile × 1. (Noté dans ton journal.)"])
		1:
			Partie.ajouter_argent(60)
			await _dire("Odile", ["Voilà ce que j'ai. C'est honnête, je crois.", "Reçu : 60 Éclats."])
		2:
			Partie.ajouter_argent(120)
			Partie.ajouter_objet("baume", 2)
			await _dire("Odile", ["… Vous valez à peine mieux qu'eux.", "Reçu : 120 Éclats, Baume × 2."])
	recharger()

