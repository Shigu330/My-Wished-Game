extends "res://scripts/monde/zone_base.gd"
## Étage 4 · La Fosse : l'arène que l'Empire a ouverte pour garder les Forgerons tranquilles.
## Des gradins de basalte, une foule qui hurle, Brasque le Maître de la Fosse. On s'inscrit,
## on gagne la première manche, on affronte Sorin devant tout le monde, puis Brasque propose
## un marché avant la finale contre le Molosse de braise, gardien enchaîné des Fournaises.

const Mine := preload("res://scripts/monde/mine.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const COULEES := "res://scenes/zones/fournaises_coulees.tscn"
const CHEMINEE := "res://scenes/zones/fournaises_cheminee.tscn"
const ARENE := Vector3(-6.0, 0.0, -6.0)
const RAYON := 10.0
const BRASQUE := Vector3(10.0, 0.0, -9.0)
const COMPTOIR := Vector3(13.0, 0.0, -3.0)
const Boutique := preload("res://scripts/systeme/boutique.gd")


func _init() -> void:
	couleur_sol = Color(0.36, 0.30, 0.26)
	vie = {"couleur_feuillage": Color(0.30, 0.26, 0.24), "couleur_feuillage_2": Color(0.36, 0.31, 0.28), "herbes": 0, "fleurs": 0, "plantes": 0, "lucioles": 10, "betes": 0, "oiseaux": 0}
	points_arrivee["depart"] = Vector3(26.0, 1.0, -6.0)
	points_arrivee["depuis_coulees"] = Vector3(26.0, 1.0, -6.0)
	points_arrivee["depuis_cheminee"] = Vector3(-10.0, 1.0, 25.0)


func _construire_decor() -> void:
	var roche_mat := _materiau(Color(0.22, 0.19, 0.18))
	var h := RandomNumberGenerator.new()
	h.seed = 4403
	_ajouter_bande(Vector3(14.0, 0.0, -6.0), Vector2(30.0, 3.0), Color(0.40, 0.34, 0.30))
	_ajouter_bande(Vector3(-10.0, 0.0, 16.0), Vector2(3.0, 24.0), Color(0.40, 0.34, 0.30))
	_arene()
	for k in 24:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 3.0) or p.distance_to(ARENE) < RAYON + 8.0:
			continue
		_ajouter_roche(p, h.randf_range(0.8, 1.7), roche_mat)
	_gravure("fosse", ARENE + Vector3(RAYON + 6.0, 0.0, 4.0), -PI / 2.0)
	_coffre("fosse", Vector3(-26.0, 0.0, -26.0), {"pano_braise_bijou": 1, "grand_baume": 2, "remede": 2, "eclats": 200}, PI * 0.25)
	_feu_de_camp(Vector3(20.0, 0.0, 2.0))
	_brasque()
	_comptoir()
	_deroule()
	_ajouter_passage(Vector3(28.5, 1.0, -6.0), Vector3(2.0, 2.0, 4.0), COULEES, "depuis_fosse", "Coulées ardentes")
	_ajouter_passage(Vector3(-10.0, 1.0, 28.5), Vector3(4.0, 2.0, 2.0), CHEMINEE, "depuis_fosse", "Grande Cheminée")


## La Fosse : un sol de sable noir, des gradins en couronne, ouverts à l'est (l'entrée des
## combattants) et au sud (la porte de la cheminée), et une foule tout autour.
func _arene() -> void:
	var sable := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = RAYON
	d.bottom_radius = RAYON + 0.3
	d.height = 0.12
	d.radial_segments = 40
	d.material = _materiau(Color(0.30, 0.26, 0.23))
	sable.mesh = d
	sable.position = ARENE + Vector3(0.0, 0.03, 0.0)
	add_child(sable)
	var basalte := _materiau(Color(0.20, 0.18, 0.17))
	var corps := StaticBody3D.new()
	add_child(corps)
	var n := 36
	for i in n:
		var a := TAU * i / n
		if absf(angle_difference(a, 0.0)) < 0.28 or absf(angle_difference(a, PI / 2.0)) < 0.28:
			continue
		for rang in 3:
			var bloc := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(1.9, 0.9 + rang * 0.9, 1.6)
			b.material = basalte
			bloc.mesh = b
			bloc.position = ARENE + Vector3(cos(a), 0.0, sin(a)) * (RAYON + 1.2 + rang * 1.6) + Vector3(0.0, b.size.y / 2.0, 0.0)
			bloc.rotation.y = -a + PI / 2.0
			corps.add_child(bloc)
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(1.9, 3.0, 5.0)
		col.shape = f
		col.position = ARENE + Vector3(cos(a), 0.0, sin(a)) * (RAYON + 2.8) + Vector3(0.0, 1.5, 0.0)
		col.rotation.y = -a + PI / 2.0
		corps.add_child(col)
		# La foule, debout sur le dernier gradin.
		if i % 3 == 0:
			var spectateur: Node3D = Modeles.instancier("pnj_forgeron" if i % 2 == 0 else "pnj_ardente", i)
			if spectateur:
				spectateur.position = ARENE + Vector3(cos(a), 0.0, sin(a)) * (RAYON + 4.4) + Vector3(0.0, 2.7, 0.0)
				spectateur.rotation.y = -a - PI / 2.0
				add_child(spectateur)
	_marquer_bati(ARENE, Vector2(RAYON * 2.0 + 9.0, RAYON * 2.0 + 9.0), Color(0.26, 0.22, 0.20), true)
	for t in [ARENE + Vector3(RAYON + 1.0, 0.0, -2.5), ARENE + Vector3(RAYON + 1.0, 0.0, 2.5), ARENE + Vector3(-2.5, 0.0, RAYON + 1.0), ARENE + Vector3(2.5, 0.0, RAYON + 1.0)]:
		_poser("torche", t, 0.0)
	# La loge de Brasque, à l'entrée des combattants.
	_poser("banc", BRASQUE + Vector3(1.5, 0.0, -1.5), PI / 2.0)
	_poser("tonneau", BRASQUE + Vector3(2.2, 0.0, 1.0), 0.0)


func _kael() -> bool:
	return "kael" in Partie.equipe_active()


func _brasque() -> void:
	var choix := str(Partie.drapeaux.get("dilemme_fournaises", ""))
	if choix == "retourner" and "fosse_finale" in Partie.ennemis_vaincus:
		_ajouter_lieu("Loge vide", PackedStringArray(["Le fauteuil de Brasque est renversé. La foule l'a chassé de sa propre Fosse."]), BRASQUE, "E : regarder", Callable(), 1.6)
		return
	_ajouter_pnj("Brasque, Maître de la Fosse", PackedStringArray(), BRASQUE, Color(0.65, 0.40, 0.30), 0.0, "pnj_brasque", "E : parler", _parler_brasque)


## Le comptoir de la Fosse : on y dépense les Jetons gagnés sur le sable (Voies et arsenal ›
## Boutiques). Le vieux Corne y propose aussi des combats d'exhibition, rejouables, pour en gagner.
func _comptoir() -> void:
	if not Partie.drapeaux.get("fosse_inscrit", false):
		return
	_ajouter_pnj("Corne, au comptoir", PackedStringArray(), COMPTOIR, Color(0.50, 0.38, 0.30), 0.0, "pnj_forgeron", "E : parler", _parler_corne)


func _parler_corne() -> void:
	if not Partie.drapeaux.get("corne_vu", false):
		Partie.drapeaux["corne_vu"] = true
		await _dire("Corne", ["Un vieux lutteur au nez cassé, derrière une planche posée sur deux tonneaux.", "« Chaque victoire sur le sable rapporte des Jetons. Ici, ils valent mieux que des Éclats : des pièces qu'on ne trouve nulle part ailleurs. »"])
	var options := [{"texte": "Voir le comptoir", "detail": "Accessoires de la Fosse et remèdes, contre des Jetons (tu en as %d)." % int(Partie.inventaire.get("jeton_fosse", 0))}]
	var exhibition: bool = "fosse_manche_1" in Partie.ennemis_vaincus
	if exhibition:
		options.append({"texte": "Combat d'exhibition", "detail": "Un combat pour la foule, rejouable. Rapporte 2 Jetons."})
	options.append({"texte": "Rien pour l'instant", "detail": ""})
	var i := await BoiteChoix.demander(self, "Le comptoir de la Fosse", "« Alors, champion ? »", options)
	if i == 0:
		await Boutique.ouvrir(self, "fosse")
	elif exhibition and i == 1:
		Partie.lancer_combat(get_tree(), chemin_scene(), heros.global_position, "", "fosse_exhibition")


func _parler_brasque() -> void:
	var choix := str(Partie.drapeaux.get("dilemme_fournaises", ""))
	if not Partie.drapeaux.get("fosse_inscrit", false):
		Partie.drapeaux["fosse_inscrit"] = true
		var lignes := [
			"Un géant aux bras brûlés, un tablier de cuir sur une cuirasse impériale. Il te regarde de haut en bas.",
			"« Des Appelés ! Dans ma Fosse ! Je savais que l'odeur du sang finirait par vous faire monter. »",
			"« La cheminée est fermée. Le seul laisser-passer, c'est un titre : gagne la Fosse, et les soldats s'écarteront. »",
			"« Je t'inscris. Première manche, tout de suite. La foule a faim. »",
		]
		if _kael():
			lignes.append("Kael regarde les gradins. La foule scande déjà quelque chose. Elle sourit, sans s'en rendre compte.")
		await _dire("Brasque", lignes)
		Partie.sauver(chemin_scene(), heros.global_position)
		recharger()
		return
	if not "fosse_manche_1" in Partie.ennemis_vaincus:
		await _dire("Brasque", ["Ton adversaire t'attend sur le sable. Va."])
		return
	if not Partie.drapeaux.get("sorin_fosse", false):
		await _dire("Brasque", ["Deuxième manche. Un invité d'honneur, envoyé par la Légate elle-même.", "Sur le sable. Et ne me fais pas honte."])
		return
	if choix == "":
		await _marche()
		return
	if not _finale_vaincue():
		await _dire("Brasque", ["La finale. Le Molosse attend sur le sable. Il n'a pas mangé depuis trois jours."])
		return
	match choix:
		"titre":
			await _dire("Brasque", ["Champion de la Fosse. Ton nom est sur la pierre, et la cheminée t'est ouverte.", "Reviens quand tu veux. La foule t'aime, pour l'instant."])
		"champion":
			await _dire("Brasque", ["Le champion de l'Empire ! Les soldats te saluent, maintenant. Profite.", "La Légate voudra te voir, au sommet. Elle aime les bonnes lames."])


func _finale_vaincue() -> bool:
	return "fosse_finale" in Partie.ennemis_vaincus


## Après Sorin, Brasque propose son marché : le dilemme de l'étage.
func _marche() -> void:
	await _dire("Brasque", [
		"« Tu as battu le garçon de la Légate. Devant tout le monde. Tu sais ce que ça vaut, ça ? »",
		"« Finale demain : toi contre le Molosse, le gardien de l'étage. On l'a maté, il a un collier et des dresseurs. »",
		"« Ou alors… tu deviens notre champion. Des armes forgées pour toi, les soldats qui s'écartent. Tu montes, et tu nous dois un service, plus haut. »",
		"« Et si tu gagnes, la règle veut que tu achèves le vaincu. La foule aime ça. »",
	])
	var i := await BoiteChoix.demander(self, "La finale de la Fosse",
		"Brasque attend ta réponse. La foule gronde sur les gradins. Le Molosse tire sur ses chaînes.",
		[
			{"texte": "Retourner la Fosse", "detail": "Combattre Brasque et le Molosse, refuser d'achever le vaincu et appeler la foule à se lever. Les Forgerons te rejoignent. · Alignement : Bon +10"},
			{"texte": "Gagner le titre", "detail": "Combattre Brasque et le Molosse à la loyale. Le titre ouvre la cheminée. Rien ne change pour les Forgerons. · Alignement : 0"},
			{"texte": "Devenir champion de l'Empire", "detail": "Accepter le marché : une lame impériale forgée sur mesure, Brasque à tes côtés contre le Molosse et ses dresseurs. Double jeu jusqu'au sommet. · Alignement : Chaos −10"},
		])
	var choix := ["retourner", "titre", "champion"]
	var deltas := [10, 0, -10]
	_choix_equipe("dilemme_fournaises", choix[i], deltas[i])
	Partie.drapeaux["dilemme_fournaises"] = choix[i]
	if i == 2:
		Partie.ajouter_objet("lame_imperiale")
		await _dire("Brasque", ["Il te tend une lame grise, l'aigle sur la garde. « À ta taille. Je l'avais déjà commencée. Je savais. »", "Reçu : Lame impériale sur mesure."])
	else:
		await _dire("Brasque", ["« Comme tu voudras. Je descendrai moi-même sur le sable, alors. Il y a longtemps que je n'ai pas eu un vrai combat. »"])
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


## Ce qui se passe sur le sable, selon où on en est.
func _deroule() -> void:
	var centre := ARENE
	if not Partie.drapeaux.get("fosse_inscrit", false):
		return
	if not "fosse_manche_1" in Partie.ennemis_vaincus:
		_ajouter_ennemi("fosse_manche_1", centre, "fosse_manche_1")
		return
	if not "fosse_sorin" in Partie.ennemis_vaincus:
		_ajouter_ennemi("fosse_sorin", centre, "fosse_sorin", null, 1.6)
		return
	if not Partie.drapeaux.get("sorin_fosse", false):
		_ajouter_pnj("Sorin", PackedStringArray(), centre, Color(0.55, 0.55, 0.60), 0.0, "pnj_sorin", "E : parler", _parler_sorin)
		return
	var choix := str(Partie.drapeaux.get("dilemme_fournaises", ""))
	if choix == "":
		return
	if not _finale_vaincue():
		var molosse: Node3D = Modeles.instancier("molosse_de_braise", 17)
		if molosse:
			Modeles.jouer(molosse, "Idle")
		# Même identifiant pour les deux versions de la finale : le Molosse n'est combattu qu'une fois.
		_ajouter_ennemi("fosse_finale", centre, "fosse_molosse" if choix == "champion" else "fosse_finale", molosse, 2.6)
		return
	if str(Partie.drapeaux.get("sort_molosse", "")) == "":
		var molosse: Node3D = Modeles.instancier("molosse_de_braise", 17)
		if molosse:
			molosse.position = centre + Vector3(0.0, -0.3, 0.0)
			molosse.rotation = Vector3(0.0, 0.6, 0.25)
			add_child(molosse)
		_ajouter_lieu("Le Molosse, à terre", PackedStringArray(), centre + Vector3(2.5, 0.0, 2.0), "E : décider de son sort", _sort_molosse, 3.4)
		return
	match str(Partie.drapeaux.get("sort_molosse", "")):
		"honore":
			var molosse: Node3D = Modeles.instancier("molosse_de_braise", 17)
			if molosse:
				molosse.position = centre + Vector3(-3.0, 0.0, -3.0)
				add_child(molosse)
				Modeles.jouer(molosse, "Idle")
			_ajouter_lieu("Le Molosse", PackedStringArray(["Sans collier, le gardien dort au milieu du sable. Plus personne ne descend dans la Fosse."]), centre + Vector3(-1.0, 0.0, -1.0), "E : regarder", Callable(), 3.4)
		"libere":
			_ajouter_lieu("Sable vide", PackedStringArray(["Le sable est encore chaud là où dormait le Molosse. Les chaînes sont restées, ouvertes."]), centre, "E : regarder", Callable())
		_:
			_ajouter_lieu("Sable gris", PackedStringArray(["Le sable de la Fosse est devenu gris et froid. La foule ne revient plus."]), centre, "E : regarder", Callable())


func _parler_sorin() -> void:
	Partie.drapeaux["sorin_fosse"] = true
	var lignes := [
		"Sorin est à genoux dans le sable. La foule siffle. Fané se colle à lui, plus gris que jamais.",
		"« Deux fois. Elle ne me le pardonnera pas. »",
		"« Tu sais ce qu'elle m'a promis ? Que quand elle aura assez de cristal, elle rallumera le Reliquaire des Saules. Ma tour. »",
		"« Et toi, tu crois quoi ? Qu'en libérant vos gardiens, vous sauverez la vôtre ? Il faut du cristal pour vivre, dehors. Il en faut toujours plus. »",
	]
	if _kael():
		lignes.append("Kael lui tend la main pour l'aider à se relever. Il la regarde, surpris, et ne la prend pas.")
	lignes.append("Il ramasse son épée et sort par la porte sud, sous les crachats.")
	await _dire("Sorin", lignes)
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


func _sort_molosse() -> void:
	var choix := str(Partie.drapeaux.get("dilemme_fournaises", ""))
	match choix:
		"retourner":
			await _dire("La Fosse", [
				"Brasque est à terre, le Molosse aussi. La foule hurle : « Achève ! Achève ! »",
				"Tu jettes ton arme sur le sable. Puis tu montes sur le premier gradin, et tu parles. Des forges, des cadences, de ceux qu'on envoie ici pour amuser les autres.",
				"Le silence. Puis un marteau tombe sur une enclume, dehors. Puis deux. Puis toutes les forges s'arrêtent.",
				"Les Forgerons descendent des gradins. Les soldats reculent vers la cheminée, puis s'enfuient.",
			])
			Partie.drapeaux["forgerons_allies"] = true
		"titre":
			Partie.ajouter_objet("laisser_passer")
			await _dire("La Fosse", [
				"Brasque se relève en riant, la bouche en sang. « Champion ! » La foule reprend le mot.",
				"Il te lance un jeton de fer. Reçu : Laisser-passer de la Fosse.",
			])
		"champion":
			Partie.ajouter_objet("laisser_passer")
			Partie.drapeaux["double_jeu"] = true
			await _dire("La Fosse", [
				"Les dresseurs sont à terre. Brasque lève ton bras devant la foule. « Le champion de l'Empire ! »",
				"Les Forgerons ne crient pas. Ils te regardent, c'est tout.",
				"Reçu : Laisser-passer de la Fosse.",
			])
	var i := await BoiteChoix.demander(self, "Le sort du Molosse",
		"Le gardien des Fournaises est à terre, son collier brisé. L'Empire l'a maté avec des chaînes et la faim. Ta créature gronde doucement, sans peur.",
		[
			{"texte": "Le libérer", "detail": "Il s'endort dans un croc noir et quitte la Fosse pour toujours. Les forges perdent un peu de leur chaleur. · Alignement : Bon +15"},
			{"texte": "L'honorer", "detail": "Il reste aux Fournaises, sans chaîne, et garde la chaleur. Il te laisse son collier brisé. · Alignement : 0"},
			{"texte": "L'absorber", "detail": "Boire sa force : +30 PV, +3 ATQ et +3 MAG pour chaque héros, et une Marque du Chaos. Le sable de la Fosse devient froid. · Alignement : Chaos −15"},
		])
	var sorts := ["libere", "honore", "absorbe"]
	var deltas := [15, 0, -15]
	_choix_equipe("sort_molosse", sorts[i], deltas[i])
	Partie.drapeaux["sort_molosse"] = sorts[i]
	match i:
		0:
			Partie.ajouter_objet("croc_molosse")
			await _dire("Le Molosse", ["Le chien de feu pose la tête sur ses pattes et se roule en boule, de plus en plus petit, jusqu'à n'être qu'un croc noir et chaud.", "Dans les forges, les fours baissent d'un ton."])
		1:
			Partie.ajouter_objet("collier_molosse")
			await _dire("Le Molosse", ["Il se relève, secoue les chaînes qui pendent encore, et se couche au milieu du sable.", "Il pousse vers toi son collier brisé, du bout du museau. Reçu : Collier du Molosse."])
		2:
			for id in Partie.equipe_active():
				_renforcer(str(id), {"pv_max": 30, "attaque": 3, "magie": 3})
				Partie.etat_heros(str(id)).choix["marque_chaos"] = true
			await _dire("Le Molosse", ["Tu poses la main sur son flanc. La chaleur des Fournaises te remonte dans le bras, et ne redescend pas.", "Le molosse s'éteint comme une braise. Ta marque s'étend encore."])
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


func _renforcer(id: String, bonus: Dictionary) -> void:
	Partie.renforcer(id, bonus)
