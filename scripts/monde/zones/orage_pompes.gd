extends "res://scripts/monde/zone_base.gd"
## Étage 6 · Les Pompes : la salle où l'Empire a branché ses pompes sur le cœur de la tour.
## La Légate y passe, juge Sorin trop lent et absorbe sa créature sous nos yeux. La garnison garde
## la commande maîtresse, où se joue le dilemme de l'étage : partager, couper ou surcharger.

const Mine := preload("res://scripts/monde/mine.gd")
const Orage := preload("res://scripts/monde/orage.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const COEUR := "res://scenes/zones/orage_coeur.tscn"
const SALLE := Vector3(-4.0, 0.0, -18.0)
const SCENE_LEGATE := Vector3(10.0, 0.0, -10.0)

var _scene_lancee := false


func _init() -> void:
	couleur_sol = Color(0.42, 0.42, 0.45)
	vie = {"couleur_feuillage": Color(0.34, 0.35, 0.38), "couleur_feuillage_2": Color(0.40, 0.41, 0.44), "herbes": 0, "fleurs": 0, "plantes": 0, "papillons": 0, "lucioles": 4, "betes": 0, "oiseaux": 0}
	points_arrivee["depart"] = Vector3(26.0, 1.0, -6.0)
	points_arrivee["depuis_station"] = Vector3(26.0, 1.0, -6.0)
	points_arrivee["depuis_coeur"] = Vector3(-10.0, 1.0, 25.0)


func _choix() -> String:
	return str(Partie.drapeaux.get("dilemme_orage", ""))


func _construire_decor() -> void:
	var fer := _materiau(Color(0.28, 0.28, 0.31))
	var h := RandomNumberGenerator.new()
	h.seed = 6603
	_ajouter_bande(Vector3(8.0, 0.0, -6.0), Vector2(38.0, 3.0), Color(0.44, 0.42, 0.40))
	_ajouter_bande(Vector3(-10.0, 0.0, 11.0), Vector2(3.0, 34.0), Color(0.44, 0.42, 0.40))
	_ajouter_bande(SALLE + Vector3(0.0, 0.0, 6.0), Vector2(18.0, 6.0), Color(0.44, 0.42, 0.40))
	Mine.vide(self, Vector3(-22.0, 0.0, 12.0), Vector2(5.0, 9.0))
	Mine.vide(self, Vector3(8.0, 0.0, 14.0), Vector2(7.0, 5.0))
	_salle_des_pompes()
	for p in [Vector3(18.0, 0.0, -18.0), Vector3(-22.0, 0.0, -4.0), Vector3(2.0, 0.0, 4.0)]:
		Orage.pylone(self, p, h.randf_range(7.0, 10.0))
	for k in 24:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 4.0) or p.distance_to(SALLE) < 14.0 or absf(p.x - 18.0) < 2.0 \
				or p.distance_to(Vector3(-22.0, 0.0, 12.0)) < 10.0 or p.distance_to(Vector3(8.0, 0.0, 14.0)) < 9.0:
			continue
		_ajouter_roche(p, h.randf_range(0.5, 1.1), fer)
	if _choix() != "surcharger":
		Orage.eclairs(self, 6613)
	_feu_de_camp(Vector3(-4.0, 0.0, 20.0))
	_legate()
	_sorin()
	if not "pompes_garnison" in Partie.ennemis_vaincus and _choix() == "":
		_ajouter_ennemi("pompes_garnison", SALLE + Vector3(0.0, 0.0, 7.0), "garnison_pompes")
	Orage.capteur(self, "capteur_pompes", Vector3(-24.0, 0.0, -24.0))
	_gravure("pompes", SALLE + Vector3(-8.5, 0.0, 4.0), PI / 2.0)
	_coffre("pompes", Vector3(-26.0, 0.0, 26.0), {"pano_orage_bouclier": 1, "grand_baume": 2, "remede": 2, "eclats": 280}, PI / 2.0)
	_ajouter_passage(Vector3(-10.0, 1.0, 28.5), Vector3(4.0, 2.0, 2.0), COEUR, "depuis_pompes", "Cœur de l'orage")


## La salle des pompes : quatre cuves de fer, des pistons qui montent et descendent, et les gros
## tuyaux qui partent vers le cœur de la tour, au sud-est.
func _salle_des_pompes() -> void:
	var choix := _choix()
	var fer := _materiau(Color(0.26, 0.26, 0.29) if choix != "surcharger" else Color(0.14, 0.13, 0.13))
	var cuivre := _materiau(Color(0.62, 0.40, 0.26) if choix != "surcharger" else Color(0.22, 0.18, 0.16))
	var dalle := MeshInstance3D.new()
	var bd := BoxMesh.new()
	bd.size = Vector3(20.0, 0.2, 10.0)
	bd.material = _materiau(Color(0.36, 0.34, 0.33))
	dalle.mesh = bd
	dalle.position = SALLE + Vector3(0.0, 0.1, 0.0)
	add_child(dalle)
	for k in 4:
		var pos := SALLE + Vector3(-7.5 + k * 5.0, 0.0, -1.0)
		var corps := StaticBody3D.new()
		corps.position = pos
		if choix == "surcharger":
			corps.rotation = Vector3(0.12 * (k - 1.5), 0.0, 0.15 * (1.5 - k))
		add_child(corps)
		var cuve := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 1.6
		c.bottom_radius = 1.8
		c.height = 4.0
		c.material = fer
		cuve.mesh = c
		cuve.position.y = 2.0
		corps.add_child(cuve)
		var col := CollisionShape3D.new()
		var f := CylinderShape3D.new()
		f.radius = 1.8
		f.height = 4.0
		col.shape = f
		col.position.y = 2.0
		corps.add_child(col)
		var piston := MeshInstance3D.new()
		var p := CylinderMesh.new()
		p.top_radius = 0.4
		p.bottom_radius = 0.4
		p.height = 2.5
		p.material = cuivre
		piston.mesh = p
		piston.position.y = 5.0
		corps.add_child(piston)
		if choix == "" or choix == "partager":
			var tw := create_tween().set_loops()
			var vitesse := 0.5 if choix == "" else 1.4
			tw.tween_property(piston, "position:y", 4.0, vitesse).set_delay(k * 0.15)
			tw.tween_property(piston, "position:y", 5.2, vitesse)
	if choix != "surcharger":
		Orage.tuyau(self, SALLE + Vector3(10.0, 0.0, -1.0), Vector3(27.0, 0.0, -18.0) + Vector3(0.0, 0.0, 0.0))
		Orage.tuyau(self, Vector3(18.0, 0.0, -16.0), Vector3(18.0, 0.0, -9.0))
		Orage.tuyau(self, Vector3(18.0, 0.0, -3.0), Vector3(18.0, 0.0, 16.0))
	_marquer_bati(SALLE, Vector2(20.0, 10.0), Color(0.36, 0.34, 0.33))
	var nom := "Commande maîtresse"
	_ajouter_lieu(nom, PackedStringArray(), SALLE + Vector3(0.0, 0.0, 4.0), "E : examiner", _commande, 1.8)


# --- La Légate et Sorin ---

func _legate() -> void:
	if Partie.drapeaux.get("legate_pompes", false):
		return
	_ajouter_pnj("La Légate", PackedStringArray(), SCENE_LEGATE + Vector3(-2.0, 0.0, -2.0), Color(0.75, 0.35, 0.35), 0.0, "pnj_legate")
	var zone := Area3D.new()
	zone.position = SCENE_LEGATE + Vector3(8.0, 1.0, 4.0)
	var forme := CollisionShape3D.new()
	var bf := BoxShape3D.new()
	bf.size = Vector3(3.0, 2.0, 8.0)
	forme.shape = bf
	zone.add_child(forme)
	add_child(zone)
	zone.body_entered.connect(func(c: Node3D) -> void:
		if not c.is_in_group("heros") or _scene_lancee:
			return
		_scene_lancee = true
		_scene_legate())


func _scene_legate() -> void:
	heros.bloque = true
	await _dire("La Légate", [
		"Une femme en manteau rouge se tient devant les pompes. Les soldats se sont tous mis au garde-à-vous. Sorin est à genoux devant elle, Fané serré contre lui.",
		"« Trois étages, Sorin. Trois étages, et les Appelés sont toujours là. Le Mur, le Molosse… tu les as regardés tomber. »",
		"« Je ne peux pas me permettre la lenteur. Ostrade ne peut pas se le permettre. »",
		"Elle tend la main vers Fané. La créature grise se tord, se défait en fumée, et la fumée entre dans sa paume.",
		"Sorin crie. Puis il ne crie plus. Il regarde ses mains vides.",
		"La Légate se tourne vers toi. « Tu es donc l'Appelé. Monte au Faîte, si tu y tiens. Je t'y attends. » Elle s'en va par l'escalier des soldats, sans se presser.",
	])
	Partie.drapeaux["legate_pompes"] = true
	Partie.sauver(chemin_scene(), heros.global_position)
	heros.bloque = false
	recharger()


func _sorin() -> void:
	var etat := str(Partie.drapeaux.get("sorin_pompes", ""))
	var pos := SCENE_LEGATE + Vector3(0.0, 0.0, 0.5)
	if not Partie.drapeaux.get("legate_pompes", false):
		_ajouter_pnj("Sorin", PackedStringArray(), pos, Color(0.55, 0.55, 0.60), 0.0, "pnj_sorin")
	elif etat == "":
		_ajouter_pnj("Sorin, à terre", PackedStringArray(), pos, Color(0.55, 0.55, 0.60), 0.0, "pnj_sorin", "E : s'approcher", _parler_sorin)
	elif etat == "laisse":
		_ajouter_pnj("Sorin", PackedStringArray(["Il ne répond pas. Il regarde ses mains."]), pos, Color(0.55, 0.55, 0.60), 0.0, "pnj_sorin")


func _parler_sorin() -> void:
	var lignes := [
		"Sorin est assis contre une cuve. Il ne se relève pas quand tu approches.",
		"« Elle l'a pris. Comme ça. Fané n'avait jamais rien fait de mal, il avait juste mal, tout le temps. »",
		"« J'ai fait tout ce qu'elle voulait. Toute ma vie. »",
	]
	if "kael" in Partie.equipe_active():
		lignes.append("Kael s'accroupit devant lui. « Moi aussi, j'ai voulu être forte pour quelqu'un qui s'en fichait. Lève-toi. »")
	await _dire("Sorin", lignes)
	var i := await BoiteChoix.demander(self, "Que faire de Sorin ?",
		"Il n'a plus de créature, plus d'ordres, plus personne. Sans aide, il ne passera peut-être pas la nuit dans l'orage.",
		[
			{"texte": "L'aider à se relever", "detail": "Tu le soignes et tu lui laisses un baume. Il dit qu'il montera au Faîte, à sa façon. · Alignement : Bon +5"},
			{"texte": "Le laisser", "detail": "Il a choisi son camp il y a longtemps. Tu passes ton chemin. Attention : il pourrait ne pas survivre. · Alignement : 0"},
		])
	var valeurs := ["aide", "laisse"]
	_choix_equipe("sorin_pompes", valeurs[i], [5, 0][i])
	Partie.drapeaux["sorin_pompes"] = valeurs[i]
	Partie.drapeaux["sorin_sauve"] = i == 0
	if i == 0:
		await _dire("Sorin", [
			"Il prend ta main. Elle tremble.",
			"« Le Faîte… Je connais l'escalier des soldats, et la relève de la garde. Je te retrouverai là-haut. Ne lui laisse pas l'Aînée. »",
			"Il s'en va vers le cœur de l'orage, en boitant.",
		])
	else:
		await _dire("Sorin", ["Tu t'éloignes. Derrière toi, Sorin ne bouge pas. Un éclair frappe le pylône le plus proche, et il ne lève même pas la tête."])
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


# --- Le dilemme des pompes ---

func _commande() -> void:
	var choix := _choix()
	if choix != "":
		match choix:
			"partager":
				await _dire("Commande maîtresse", ["Les aiguilles sont dans le vert. Les pompes tournent lentement, et le cœur de la tour bat moins vite."])
			"couper":
				await _dire("Commande maîtresse", ["Les leviers sont tous en bas. Le silence est presque gênant. L'orage, dehors, s'est calmé."])
			_:
				await _dire("Commande maîtresse", ["Un tableau fondu. Les cadrans ont éclaté. Ça sent le cuivre brûlé et quelque chose de pire."])
		return
	if not "pompes_garnison" in Partie.ennemis_vaincus:
		await _dire("Commande maîtresse", ["Une rangée de leviers et de cadrans, sous la garde de la garnison. Personne n'y touche sans passer sur eux."])
		return
	var hesk := Quetes.finie("releves_hesk")
	var lignes := [
		"Des leviers, des cadrans, et une grande aiguille qui tremble dans le rouge. Elle dit ce que les pompes prennent au cœur de la tour.",
		"Une plaque : « Débit maximal. Ordre de la Légate. »",
	]
	if hesk:
		lignes.append("Hesk est arrivée derrière toi, ses relevés à la main. « On peut les régler. Une petite part, ce que la tour peut donner. Si tu veux bien. »")
	await _dire("Commande maîtresse", lignes)
	var options := []
	var ids := []
	if hesk:
		options.append({"texte": "Partager, avec Hesk", "detail": "Régler les pompes pour ne prendre qu'une petite part. Ostrade garde un peu d'air, la tour guérit lentement. · Alignement : Bon +15"})
		ids.append("partager")
	options.append({"texte": "Couper", "detail": "Tout arrêter. La tour guérit, l'orage se calme. Ostrade perd sa source, et Hesk repart. · Alignement : 0"})
	ids.append("couper")
	options.append({"texte": "Surcharger", "detail": "Faire sauter les pompes, la garnison et la flotte avec. L'étage devient une ruine, et la tour perd un peu de son cœur. +3 ATQ et +3 MAG pour chaque héros. · Alignement : Chaos −15"})
	ids.append("surcharger")
	var texte := "Les pompes boivent le cœur de la tour pour l'air d'Ostrade." + ("" if hesk else " Sans les relevés de Hesk, tu ne sais pas comment les régler : seulement les arrêter, ou les détruire.")
	var i := await BoiteChoix.demander(self, "Les pompes", texte, options)
	var id: String = ids[i]
	var delta: int = {"partager": 15, "couper": 0, "surcharger": -15}[id]
	_choix_equipe("dilemme_orage", id, delta)
	Partie.drapeaux["dilemme_orage"] = id
	var sc_ciel := get_tree().current_scene
	load("res://scripts/monde/ciel.gd").actualiser(sc_ciel, str(sc_ciel.get("id_etage")) if sc_ciel.get("id_etage") != null else "")
	match id:
		"partager":
			Partie.drapeaux["pompes_partagees"] = true
			await _dire("Commande maîtresse", [
				"Hesk règle les leviers un par un, en lisant ses courbes. L'aiguille redescend, lentement, jusqu'au vert.",
				"« Voilà. Ce que la tour peut donner, pas plus. » Elle s'essuie les yeux avec sa manche. « Ma fille aura de l'air. Moins. Mais il y aura encore une tour, après. »",
			])
		"couper":
			await _dire("Commande maîtresse", [
				"Tu baisses les leviers. Les pistons s'arrêtent l'un après l'autre. Dehors, le tonnerre se tait.",
				"Quelque part dans la station, quelqu'un pleure. Tu sais qui.",
			])
		"surcharger":
			Partie.drapeaux["flotte_detruite"] = true
			for h in Partie.equipe_active():
				_renforcer(str(h), {"attaque": 3, "magie": 3})
			await _dire("Commande maîtresse", [
				"Tu bloques les soupapes et tu pousses tout dans le rouge. L'aiguille casse.",
				"Vous courez. Derrière vous, les pompes explosent l'une après l'autre. L'éclair remonte les tuyaux et traverse ton équipe comme une fièvre.",
				"Quand le silence revient, il n'y a plus de garnison, plus de flotte au quai des soldats. Et le cœur de la tour bat un peu plus faiblement.",
			])
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


func _renforcer(id: String, bonus: Dictionary) -> void:
	Partie.renforcer(id, bonus)
