extends "res://scripts/monde/zone_base.gd"
## Étage 4 · Les Forges des Braisiers : on sort de l'escalier de l'antre au milieu des forges.
## Les Forgerons de braise martèlent des armes pour l'Empire, sous la garde de soldats.
## Ardente veut rallumer les fours sacrés ; Bastien est là, comme toujours… et cette fois,
## on peut découvrir pour qui il travaille vraiment.

const Mine := preload("res://scripts/monde/mine.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const Boutique := preload("res://scripts/systeme/boutique.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const COULEES := "res://scenes/zones/fournaises_coulees.tscn"
const ESCALIER := Vector3(20.0, 0.0, 21.0)
const PLACE := Vector3(10.0, 0.0, 2.0)


func _init() -> void:
	couleur_sol = Color(0.32, 0.28, 0.26)
	vie = {"couleur_feuillage": Color(0.30, 0.26, 0.24), "couleur_feuillage_2": Color(0.36, 0.31, 0.28), "herbes": 0, "fleurs": 0, "plantes": 0, "lucioles": 12, "betes": 1, "oiseaux": 0,
		"faune_sol": [["bouc", "neutre", 13, 14], ["taureau", "neutre", 13, 14]]}
	bords_fermes = ["ouest"]
	points_arrivee["depart"] = ESCALIER + Vector3(-3.0, 1.0, 0.0)
	points_arrivee["escalier"] = ESCALIER + Vector3(-3.0, 1.0, 0.0)


func _construire_decor() -> void:
	_rumeur("forges")
	var roche_mat := _materiau(Color(0.24, 0.21, 0.20))
	var h := RandomNumberGenerator.new()
	h.seed = 4401
	var libres := str(Partie.drapeaux.get("dilemme_fournaises", "")) == "retourner"

	_ajouter_bande(Vector3(14.0, 0.0, 21.0), Vector2(14.0, 3.0), Color(0.40, 0.34, 0.30))
	_ajouter_bande(Vector3(8.0, 0.0, 0.0), Vector2(3.5, 40.0), Color(0.40, 0.34, 0.30))
	_ajouter_bande(PLACE, Vector2(16.0, 10.0), Color(0.40, 0.34, 0.30))

	_escalier_arrivee()
	_cristal_palier(ESCALIER + Vector3(-4.0, 0.0, -3.5))

	# Les forges : bâtiments de pierre, cheminées qui fument, enclumes en plein air.
	for f in [[Vector3(-2.0, 0.0, -8.0), 0.2], [Vector3(20.0, 0.0, -6.0), -0.2], [Vector3(-4.0, 0.0, 12.0), PI / 2.0]]:
		_batiment("forge", f[0], f[1], Color(0.36, 0.28, 0.24))
		_fumee(f[0] + Vector3(0.0, 4.5, 0.0))
	for m in [[Vector3(24.0, 0.0, 10.0), PI], [Vector3(-14.0, 0.0, -2.0), PI / 2.0], [Vector3(22.0, 0.0, -18.0), 0.0]]:
		_batiment("maison_pierre", m[0], m[1], Color(0.34, 0.30, 0.28), {"hauteur": 4.5})
	for k in 4:
		_enclume(PLACE + Vector3(-6.0 + k * 4.0, 0.0, 3.5))
	_enclume_forge("Les Braisiers", PLACE + Vector3(0.0, 0.0, 6.5), 10)
	_poser("chaudron", PLACE + Vector3(-4.0, 0.0, -3.5), 0.0)
	_poser("caisse", PLACE + Vector3(6.0, 0.0, -3.0), 0.4)
	_poser("caisse", PLACE + Vector3(7.0, 0.0, -2.0), 1.1)
	_poser("tonneau", PLACE + Vector3(-7.5, 0.0, -2.0), 0.0)
	_poser("ratelier", PLACE + Vector3(-8.6, 0.0, 1.5), PI / 2.0, {}, true)
	_poser("pierre_a_aiguiser", PLACE + Vector3(8.4, 0.0, 1.2), -PI / 2.0, {}, true)
	_poser("etabli", PLACE + Vector3(-1.0, 0.0, -5.2), 0.0, {}, true)
	_poser("seau", PLACE + Vector3(-5.2, 0.0, -2.4), 0.0)
	_poser("mannequin", PLACE + Vector3(9.6, 0.0, 4.6), -PI / 2.0, {}, true)
	# P-154 lot 4 : le stock des forges (KayKit Resource Bits et RPG Tools Bits, CC0).
	_poser("lingots", PLACE + Vector3(2.6, 0.0, -4.2), 0.3)
	_poser("minerai", PLACE + Vector3(4.4, 0.0, -4.6), 0.0)
	_poser("minerai", PLACE + Vector3(-9.6, 0.0, -1.0), 1.2, {}, false)
	_poser("pile_bois", PLACE + Vector3(-9.8, 0.0, -4.6), PI / 2.0, {}, true)
	_poser("meule", PLACE + Vector3(10.4, 0.0, -1.6), -PI / 2.0, {}, true)
	_poser("seau_fer", PLACE + Vector3(-3.0, 0.0, -2.2), 0.0)
	for t in [Vector3(4.0, 0.0, -20.0), Vector3(12.0, 0.0, -20.0), Vector3(16.0, 0.0, 16.0)]:
		_poser("torche", t, 0.0)
	# Une coulée qui descend du cœur et refroidit en noir au bord des forges.
	Mine.coulee(self, Vector3(-16.0, 0.0, 16.0), Vector2(5.0, 3.5))
	for k in 26:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 3.0) or p.distance_to(ESCALIER) < 6.0 or p.distance_to(Vector3(-16.0, 0.0, 16.0)) < 7.0:
			continue
		_ajouter_roche(p, h.randf_range(0.7, 1.5), roche_mat)

	_feu_de_camp(ESCALIER + Vector3(-2.0, 0.0, 5.0))

	_ardente()
	_atelier()
	_bastien()
	_habitants(libres)

	if not libres:
		var groupe := "patrouille_forges_alerte" if Partie.drapeaux.get("represailles_etage_4", false) else "patrouille_forges"
		_ajouter_ennemi("forges_patrouille", Vector3(8.0, 0.0, -14.0), groupe)
	_elite("forges_eveille", Vector3(-20.0, 0.0, 24.0), "eveille_forges", {"pano_braise_bouclier": 1, "anneau_braise": 1, "grand_baume": 1, "eclats": 180})
	_gravure("forges", PLACE + Vector3(2.0, 0.0, -4.5), 0.0)
	_coffre("forges", Vector3(27.0, 0.0, -26.0), {"grand_baume": 2, "remede": 1, "eclats": 160}, PI)
	_ajouter_passage(Vector3(8.0, 1.0, -28.5), Vector3(4.0, 2.0, 2.0), COULEES, "depuis_forges", "Coulées ardentes")


func _enclume(pos: Vector3) -> void:
	if _poser("enclume", pos, 0.0, {}, true) != null:
		return
	var fer := _materiau(Color(0.20, 0.20, 0.22))
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	var socle := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.6, 0.6, 0.6)
	b.material = _materiau(Color(0.36, 0.27, 0.18))
	socle.mesh = b
	socle.position.y = 0.3
	corps.add_child(socle)
	var e := MeshInstance3D.new()
	var be := BoxMesh.new()
	be.size = Vector3(1.0, 0.3, 0.4)
	be.material = fer
	e.mesh = be
	e.position.y = 0.75
	corps.add_child(e)
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = Vector3(1.0, 0.9, 0.6)
	col.shape = f
	col.position.y = 0.45
	corps.add_child(col)


func _fumee(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.amount = 14
	p.lifetime = 5.0
	p.direction = Vector3.UP
	p.spread = 10.0
	p.gravity = Vector3(0.0, 0.6, 0.0)
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 1.4
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.2
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.25, 0.22, 0.21, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s.material = m
	p.mesh = s
	p.position = pos
	add_child(p)


func _ardente() -> void:
	_ajouter_pnj("Ardente, maîtresse de forge", PackedStringArray(), PLACE + Vector3(-2.0, 0.0, -1.0), Color(0.70, 0.45, 0.35), 0.0, "pnj_ardente",
		"E : parler", func():
			await Quetes.parler(self, "braises_ardente", "Ardente")
			if "kael" in Partie.equipe_active() and not Partie.drapeaux.get("kael_ardente", false):
				Partie.drapeaux["kael_ardente"] = true
				await _dire("Ardente", [
					"Toi, la fille à la lame. Tu as le regard de ma fille avant qu'elle descende à la Fosse.",
					"Là-bas, on te donnera tout ce que tu veux : la foule, les cris, ton nom sur la pierre. Fais attention à ce que tu prends.",
				]))


func _atelier() -> void:
	_ajouter_pnj("Gaspard, l'atelier", PackedStringArray(), PLACE + Vector3(7.5, 0.0, 1.0), Color(0.55, 0.42, 0.32), 0.0, "pnj_forgeron",
		"E : parler", func():
			if not Partie.drapeaux.has("dilemme_fournaises") and not Partie.drapeaux.get("gaspard_vu", false):
				Partie.drapeaux["gaspard_vu"] = true
				await _dire("Gaspard", ["Les lames de l'aigle partent en haut. Celles-là, je les fais le soir, pour qui paie en Éclats.", "Ne le dis pas aux soldats."])
			await Boutique.ouvrir(self, "forges"))


# --- Bastien : le marchand qui vendait des renseignements ---

func _bastien() -> void:
	var sort := str(Partie.drapeaux.get("sort_bastien", ""))
	if sort == "denonce":
		return
	_ajouter_pnj("Bastien, marchand ambulant", PackedStringArray(), Vector3(15.0, 0.0, 16.0), Color(0.70, 0.55, 0.25), 0.0, "pnj_bastien",
		"E : parler", func():
			if sort == "" and Partie.inventaire.has("rapport_bastien"):
				await _confronter_bastien()
				return
			if sort == "pardonne":
				await _dire("Bastien", ["Je t'ai gardé ce que j'ai de mieux. Pour une fois, je le vends à quelqu'un que j'aime bien."])
			elif sort == "piege":
				await _dire("Bastien", ["J'ai envoyé mon rapport. Faux du début à la fin. Ils attendent les Appelés à la cheminée… demain.", "Achète vite, je n'aime pas rester au même endroit, maintenant."])
			elif not Partie.drapeaux.get("bastien_fournaises", false):
				Partie.drapeaux["bastien_fournaises"] = true
				await _dire("Bastien", [
					"Les Fournaises ! Ici, tout le monde a chaud et personne ne parle. Parfait pour le commerce.",
					"La Fosse est au nord-ouest. Si tu veux passer la cheminée, il te faudra un titre, ou des amis.",
				])
			if Quetes.finie("eclat_bastien"):
				await Boutique.ouvrir(self, "bastien")
			else:
				await _dire("Bastien", ["Ma charrette est restée tout en bas, à la route. Revenez me voir là-bas d'abord."]))


func _confronter_bastien() -> void:
	await _dire("Bastien", [
		"Tu poses le rapport sur sa charrette. Il le regarde longtemps, sans le toucher.",
		"« … Oui. C'est mon écriture. »",
		"« Ça fait douze ans. Ils m'ont attrapé dans la Fracture, au début. Ils m'ont dit : tu passes partout, alors tu nous dis ce que tu vois. Ou tu ne passes plus nulle part. »",
		"« C'est moi qui ai montré aux éclaireurs le chemin des Racines. L'hiver dernier. »",
	])
	if "kael" in Partie.equipe_active():
		await _dire("Kael", ["« L'hiver dernier. Ma mère est morte l'hiver dernier, sur ce chemin-là. »", "Bastien baisse la tête. Il ne trouve rien à répondre."])
	var i := await BoiteChoix.demander(self, "Bastien a vendu les Racines",
		"Le marchand qui vous a aidés à chaque étage renseigne l'Empire depuis douze ans. Il attend ta décision.",
		[
			{"texte": "Lui pardonner", "detail": "Il brûle ses rapports et redevient un marchand fidèle. Il te vendra des objets rares. · Alignement : Bon +10"},
			{"texte": "S'en servir", "detail": "Il continue d'écrire à l'Empire, mais ce que tu lui dictes : la garnison de la cheminée ira t'attendre ailleurs, et la porte restera sans garde. · Alignement : 0"},
			{"texte": "Le dénoncer à la foule", "detail": "Les Forgerons le traînent hors des forges. Il disparaît de la tour, avec sa charrette. · Alignement : Chaos −10"},
		])
	var sorts := ["pardonne", "piege", "denonce"]
	var deltas := [10, 0, -10]
	_choix_equipe("sort_bastien", sorts[i], deltas[i])
	Partie.drapeaux["sort_bastien"] = sorts[i]
	Partie.ajouter_objet("rapport_bastien", -1)
	match i:
		0:
			Partie.ajouter_objet("enclume_batisseurs")
			await _dire("Bastien", [
				"Il jette les rapports dans le premier four venu. Ils brûlent vite.",
				"« Tiens. Je le gardais pour le jour où j'aurais besoin d'acheter ma vie. Je crois que c'est aujourd'hui, mais autrement. »",
				"Reçu : Gantelets des bâtisseurs.",
			])
		1:
			await _dire("Bastien", [
				"« Tu veux que je leur mente. D'accord. Je sais faire, figure-toi. »",
				"Il prend une plume. Ses mains ne tremblent plus.",
			])
		2:
			await _dire("Bastien", [
				"Tu montes sur une enclume et tu lis le rapport, à voix haute. Les marteaux s'arrêtent un par un.",
				"Les Forgerons l'entourent. Bastien ne se défend pas. On l'emmène vers la cheminée, et on ne le revoit plus.",
				"Sa charrette reste là. Personne n'ose y toucher.",
			])
			Partie.argent += 200
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


func _habitants(libres: bool) -> void:
	var lignes: PackedStringArray
	if libres:
		lignes = PackedStringArray(["Les marteaux se sont arrêtés pour l'Empire. On forge des socs, maintenant. Et des lames pour nous.", "Tu étais dans la Fosse ce jour-là ? On en parlera encore dans cent ans."])
	else:
		lignes = PackedStringArray(["Baisse la voix. Le garde compte les coups de marteau.", "Ceux qui ne tiennent pas la cadence, on les envoie à la Fosse. Pour amuser les autres."])
	_ajouter_pnj("Forgeron", lignes, PLACE + Vector3(-5.0, 0.0, 4.5), Color(0.55, 0.42, 0.32), 0.0, "pnj_forgeron")
	_ajouter_pnj("Apprentie", PackedStringArray([
		"Un jour, je descendrai dans la Fosse. Et je gagnerai, et on écrira mon nom sur la pierre des vainqueurs.",
		"Ma mère dit que la pierre est pleine de noms de morts. Elle ne comprend rien.",
	]), PLACE + Vector3(4.0, 0.0, 6.0), Color(0.65, 0.48, 0.38), 1.5, "pnj_ardente")


func _escalier_arrivee() -> void:
	var pierre := _materiau(Color(0.26, 0.23, 0.22))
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
	noir.albedo_color = Color(0.03, 0.03, 0.03)
	bf.material = noir
	fond.mesh = bf
	fond.position = Vector3(0.6, 0.01, 0.0)
	corps.add_child(fond)
	_marquer_bati(ESCALIER, Vector2(5.0, 5.0), Color(0.36, 0.33, 0.31))
	_ajouter_lieu("Escalier de l'antre", PackedStringArray([
		"Les marches descendent vers l'antre du Mur, dans la Fracture.",
		"Ici, l'air brûle la gorge et sent le métal chaud.",
	]), ESCALIER + Vector3(-1.5, 0.0, 2.8), "E : regarder", Callable(), 1.4)
