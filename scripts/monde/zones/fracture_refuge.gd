extends "res://scripts/monde/zone_base.gd"
## Étage 3 · Le Refuge des Cavés : une grotte habitée, loin des galeries, où se cachent ceux qui
## ont fui la mine. Huttes de pierre, lampes de cristal pâle, dessins d'enfants sur les murs.
## Mère Brune soigne, l'atelier forge en secret, un soldat impérial prisonnier raconte le Dehors.
## Le dilemme de l'étage se joue ici : les Cavés sont prêts à se révolter.

const Mine := preload("res://scripts/monde/mine.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const Boutique := preload("res://scripts/systeme/boutique.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const GALERIES := "res://scenes/zones/fracture_galeries.tscn"
const ANTRE := "res://scenes/zones/fracture_antre.tscn"
const PLACE := Vector3(-6.0, 0.0, -4.0)


func _init() -> void:
	couleur_sol = Color(0.36, 0.32, 0.28)
	vie = {"couleur_feuillage": Color(0.37, 0.34, 0.31), "couleur_feuillage_2": Color(0.42, 0.39, 0.35), "herbes": 40, "fleurs": 0, "plantes": 14, "lucioles": 22, "betes": 0, "oiseaux": 0,
		"couleur_herbe": Color(0.34, 0.38, 0.28)}
	points_arrivee["depart"] = Vector3(26.0, 1.0, -6.0)
	points_arrivee["depuis_galeries"] = Vector3(26.0, 1.0, -6.0)
	points_arrivee["depuis_antre"] = Vector3(-10.0, 1.0, 25.0)


func _lampes_allumees() -> bool:
	return Quetes.finie("lampes_caves")


func _confiance() -> bool:
	return Partie.drapeaux.get("joran_libre", false) or "galeries_varn" in Partie.ennemis_vaincus or _lampes_allumees()


func _construire_decor() -> void:
	_rumeur("refuge")
	var roche_mat := _materiau(Color(0.34, 0.30, 0.27))
	var h := RandomNumberGenerator.new()
	h.seed = 3303

	_ajouter_bande(Vector3(10.0, 0.0, -6.0), Vector2(36.0, 3.0), Color(0.46, 0.40, 0.34))
	_ajouter_bande(PLACE, Vector2(14.0, 10.0), Color(0.46, 0.40, 0.34))
	_ajouter_bande(Vector3(-10.0, 0.0, 14.0), Vector2(3.0, 28.0), Color(0.46, 0.40, 0.34))

	# Les huttes de pierre, adossées à la roche, autour de la place.
	for m in [[Vector3(-20.0, 0.0, -14.0), 0.3], [Vector3(-8.0, 0.0, -18.0), 0.0], [Vector3(6.0, 0.0, -17.0), -0.3], [Vector3(-22.0, 0.0, 2.0), PI / 2.0], [Vector3(6.0, 0.0, 6.0), PI]]:
		_batiment("maison_pierre", m[0], m[1], Color(0.40, 0.36, 0.32), {"hauteur": 4.5})
	_poser("foyer", PLACE + Vector3(0.0, 0.0, 1.0), 0.0)
	_poser("marmite", PLACE + Vector3(1.2, 0.0, 1.6), 0.0)
	_poser("banc", PLACE + Vector3(-2.5, 0.0, 2.5), 0.4)
	_poser("banc", PLACE + Vector3(2.5, 0.0, 3.5), -0.4)
	_poser("forge", Vector3(12.0, 0.0, 4.0), PI, {}, true)
	# L'enclume d'Orin (interactive) est devant la forge ; à côté, son seau et son râtelier.
	_poser("seau", Vector3(12.2, 0.0, 8.8), 0.0)
	_poser("ratelier", Vector3(17.2, 0.0, 8.6), PI, {}, true)
	_poser("tonnelet", Vector3(-3.0, 0.0, -12.0), 0.2)
	# P-154 lot 4 : la table des mineurs (KayKit Furniture Bits) et le stock de la forge d'Orin.
	_poser("table", PLACE + Vector3(-5.4, 0.0, -4.6), 0.2, {}, true)
	_poser("chaise", PLACE + Vector3(-5.2, 0.0, -5.8), 0.2)
	_poser("chaise", PLACE + Vector3(-5.6, 0.0, -3.4), PI + 0.2)
	_poser("minerai", Vector3(9.4, 0.0, 8.2), 0.4)
	_poser("lingots", Vector3(15.0, 0.0, 9.0), 0.0)
	_poser("pile_bois", Vector3(-5.2, 0.0, -12.6), 0.3, {}, true)
	_poser("gravats", Vector3(-17.0, 0.0, -10.0), 0.6)
	# Les lampes : éteintes, ou rallumées si Mère Brune a reçu ses cristaux.
	var lampes := [Vector3(-14.0, 0.0, -8.0), Vector3(2.0, 0.0, -10.0), Vector3(-12.0, 0.0, 4.0), Vector3(2.0, 0.0, 2.0), Vector3(14.0, 0.0, -10.0)]
	for i in lampes.size():
		if _lampes_allumees() or i < 2:
			Mine.cristaux(self, lampes[i], h, Color(0.80, 0.95, 0.90), 3, 0.6, true)
		else:
			_poser("torche", lampes[i], 0.0)

	for k in 36:
		var p := Vector3(h.randf_range(-28.0, 28.0), 0.0, h.randf_range(-28.0, 28.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 3.0) or p.distance_to(PLACE) < 10.0 or p.distance_to(Vector3(14.0, 0.0, 7.0)) < 5.5:
			continue
		if k % 5 == 0:
			Mine.cristaux(self, p, h, Color(0.62, 0.89, 0.88), 3, 0.8, false)
		else:
			_ajouter_roche(p, h.randf_range(0.8, 1.8), roche_mat)

	_feu_de_camp(PLACE + Vector3(4.0, 0.0, 6.0))
	_gravure("refuge", Vector3(-26.0, 0.0, -4.0), PI / 2.0)
	_coffre("refuge", Vector3(-26.0, 0.0, -26.0), {"parchemin_sceaux": 1, "remede": 2, "grand_baume": 1, "eclats": 100}, PI * 0.25)

	_brune()
	_atelier()
	_prisonnier()
	_meneur()
	_habitants()

	_ajouter_passage(Vector3(28.5, 1.0, -6.0), Vector3(2.0, 2.0, 4.0), GALERIES, "depuis_refuge", "Galeries de cristal")
	_ajouter_passage(Vector3(-10.0, 1.0, 28.5), Vector3(4.0, 2.0, 2.0), ANTRE, "depuis_refuge", "Antre du Mur")


func _brune() -> void:
	_ajouter_pnj("Mère Brune, guérisseuse", PackedStringArray(), PLACE + Vector3(-3.0, 0.0, -1.5), Color(0.55, 0.45, 0.40), 0.0, "pnj_brune",
		"E : parler", func():
			await Quetes.parler(self, "lampes_caves", "Mère Brune")
			if Quetes.finie("lampes_caves"):
				Partie.pv_manquants = {}
				await _dire("Mère Brune", ["Assieds-toi près du feu. Je refais tes bandages.", "Voilà. Toute l'équipe est soignée."]))


func _atelier() -> void:
	_ajouter_pnj("Orin, forgeron cavé", PackedStringArray(), Vector3(12.0, 0.0, 6.5), Color(0.50, 0.42, 0.36), 0.0, "pnj_cave",
		"E : parler", func():
			if not _confiance():
				await _dire("Orin", ["Je ne te connais pas. Et ici, ceux qu'on ne connaît pas, on les prend pour des espions.", "Fais quelque chose pour nous, et on parlera fer."])
				return
			if str(Partie.drapeaux.get("dilemme_fracture", "")) == "effondrer":
				await _dire("Orin", ["Mon fils travaillait dans la galerie que tu as fait tomber.", "Prends ce que tu veux et paie. Ne me parle pas."])
			await Boutique.ouvrir(self, "caves"))
	_enclume_forge("Orin, forgeron cavé", Vector3(14.0, 0.0, 7.5), 7, func():
		return "" if _confiance() else "Fais quelque chose pour nous, et on parlera fer.")


## Le soldat impérial capturé par les Cavés : il parle du Dehors, et personne ne le croit.
func _prisonnier() -> void:
	_ajouter_pnj("Soldat prisonnier", PackedStringArray(), Vector3(-18.0, 0.0, -4.0), Color(0.55, 0.30, 0.28), 0.0, Personnages.apparence_combattant("eclaireur_imperial"),
		"E : parler", func():
			if not Partie.drapeaux.get("carte_dehors", false):
				Partie.drapeaux["carte_dehors"] = true
				Partie.ajouter_objet("carte_du_dehors")
				await _dire("Soldat prisonnier", [
					"Ah. Un de ceux qui sont nés dans la tour. Ils m'ont attaché ici il y a dix jours. Je leur raconte, et ils rient.",
					"Dehors, il y a des villes. Des mers grises. Ostrade, ma ville, est bâtie au pied d'une tour comme celle-ci, ouverte de force il y a cent ans.",
					"Et il y a d'autres tours. Beaucoup. Certaines sont mortes : on les a vidées, et plus rien n'y pousse.",
					"Tiens, j'ai dessiné une carte, avec un clou, sur un bout de cuir. Personne n'en veut. Toi, peut-être.",
					"Reçu : Carte du Dehors.",
				])
				return
			await _dire("Soldat prisonnier", ["Le garçon aux yeux gris, Sorin… il vient d'une de ces tours mortes. C'est pour ça qu'il est comme ça.", "Il croit que s'il sert bien la Légate, on lui rendra la sienne."]))


func _meneur() -> void:
	var joran: bool = Partie.drapeaux.get("joran_libre", false)
	var mort: bool = Partie.drapeaux.get("joran_mort", false)
	var choix := str(Partie.drapeaux.get("dilemme_fracture", ""))
	if mort:
		_ajouter_lieu("Pierre de Joran", PackedStringArray([
			"Une pierre levée, au bord de la place. Les Cavés y ont gravé un nom : Joran, de Souchebrune.",
			"Quelqu'un y a posé une petite hache de bois.",
		]), PLACE + Vector3(6.0, 0.0, -4.0), "E : se recueillir", Callable(), 1.8)
	var nom := "Joran" if joran else "Garance, meneuse des Cavés"
	var modele := "pnj_joran" if joran else "pnj_cave"
	if mort:
		nom = "Garance, meneuse des Cavés"
		modele = "pnj_cave"
	_ajouter_pnj(nom, PackedStringArray(), PLACE + Vector3(3.5, 0.0, -2.5), Color(0.52, 0.44, 0.38), 0.0, modele,
		"E : parler", func():
			if choix != "":
				await _apres_dilemme(nom, choix)
				return
			if not "galeries_varn" in Partie.ennemis_vaincus:
				await _dire(nom, [
					"Les Cavés sont prêts. Il nous manque une chose : que Varn tombe. Tant qu'il tient les clés et les gardes, personne ne bougera.",
					"Sa loge est au nord-est des galeries. Fais ça, et on parlera de la suite.",
				])
				return
			await _dilemme(nom))


func _dilemme(nom: String) -> void:
	var joran: bool = Partie.drapeaux.get("joran_libre", false)
	await _dire(nom, [
		"Varn est tombé. Les gardes ont peur. C'est maintenant ou jamais.",
		"On peut tout reprendre, la mine entière. Ou négocier avec Sorin : il préfère une mine qui tourne à une mine qui brûle.",
		"Ou… il y a la vieille galerie, sous leur caserne. Deux étais à faire sauter, et toute la garnison est dessous.",
	])
	var detail_effondrer := "Faire sauter les étais sous la caserne. La garnison est écrasée, et des mineurs avec elle. Gros butin de cristal. · Alignement : Chaos −10"
	if not joran:
		detail_effondrer = "Faire sauter les étais sous la caserne. La garnison est écrasée, et des mineurs avec elle. Joran est encore au cachot, juste à côté : il mourra. Gros butin de cristal. · Alignement : Chaos −10"
	var i := await BoiteChoix.demander(self, "Les Cavés sont prêts à se révolter",
		"La garnison est sans chef. Les Cavés attendent ta réponse.",
		[
			{"texte": "Les libérer tous", "detail": "Mener la révolte jusqu'au bout : un dernier combat contre la garnison dans les galeries. Tous sortent vivants, mais l'Empire renforcera l'étage 4. · Alignement : Bon +10"},
			{"texte": "Négocier", "detail": "Une trêve avec Sorin : moins d'heures, plus de vivres. Les mines tournent encore, mais l'Empire relâche Joran. · Alignement : 0"},
			{"texte": "Effondrer la galerie", "detail": detail_effondrer},
		])
	var choix := ["liberer", "negocier", "effondrer"]
	var deltas := [10, 0, -10]
	_choix_equipe("dilemme_fracture", choix[i], deltas[i])
	Partie.drapeaux["dilemme_fracture"] = choix[i]
	match i:
		0:
			Partie.drapeaux["represailles_etage_4"] = true
			await _dire(nom, [
				"Les Cavés prennent leurs pics. Les enfants sont mis à l'abri au fond du refuge.",
				"« Ils se massent dans la grande galerie. On y va ensemble. »",
			])
		1:
			Partie.drapeaux["joran_libre"] = true
			await _dire(nom, [
				"Un messager part vers les galeries, un chiffon blanc au bout d'un pic.",
				"Il revient le soir. Sorin accepte : dix heures au lieu de seize, des vivres chaque semaine. Et les prisonniers du cachot sont relâchés.",
				"« Ce n'est pas la liberté. Mais personne ne mourra ce soir. »",
			])
		2:
			if not joran:
				Partie.drapeaux["joran_mort"] = true
			for id in ["galeries_ronde_1", "galeries_ronde_2", "carreau_garnison"]:
				if not id in Partie.ennemis_vaincus:
					Partie.ennemis_vaincus.append(id)
			Partie.argent += 450
			Partie.ajouter_objet("grand_baume", 3)
			var lignes := [
				"La nuit, deux Cavés descendent dans la vieille galerie avec des pics et de l'huile.",
				"Un grondement. La roche tremble jusqu'au refuge. Une poussière grise tombe du plafond pendant une heure.",
				"Au matin, la caserne n'existe plus. Les Cavés ramènent des caisses de cristal ambré, et ne disent rien des leurs.",
				"Reçu : 450 Éclats, Grand baume × 3.",
			]
			if not joran:
				lignes.append("Plus tard, quelqu'un vient te dire que le cachot s'est effondré aussi.")
			await _dire(nom, lignes)
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


func _apres_dilemme(nom: String, choix: String) -> void:
	match choix:
		"liberer":
			if "galeries_revolte" in Partie.ennemis_vaincus:
				await _dire(nom, ["La mine est à nous. On creusera ce qu'il faut, pas plus. Comme les bâtisseurs l'avaient écrit.", "Sorin s'est retiré vers l'antre du Mur. Il t'attend là-bas, je crois."])
			else:
				await _dire(nom, ["La garnison s'est massée dans la grande galerie. On n'attend plus que toi."])
		"negocier":
			await _dire(nom, ["Les wagonnets roulent encore, mais plus lentement. On dort, maintenant.", "Sorin est parti vers l'antre du Mur. Il dit qu'il a un ordre à exécuter."])
		_:
			await _dire(nom, ["Ne parle pas trop fort. Il y a des familles ici qui ne savent pas encore.", "Sorin est vivant. Il était dans l'antre, pas à la caserne."])
	if nom == "Joran" and "aren" in Partie.equipe_active() and not Partie.drapeaux.has("joran_aren"):
		var j := await BoiteChoix.demander(self, "Aren et Joran",
			"Joran a retrouvé sa place : les Cavés l'écoutent. Aren n'a pas lâché son frère des yeux depuis le cachot.",
			[
				{"texte": "Le laisser mener les Cavés", "detail": "Aren laisse son frère choisir sa route. Il repart l'esprit léger. · Aren : Bon"},
				{"texte": "Le ramener à Souchebrune", "detail": "Joran redescend au hameau avec une escorte de Cavés. Aren devient le mur des siens. · Aren : Neutre"},
				{"texte": "Le ramener de force", "detail": "Aren ne demande pas. Il attache son frère et le ramène au hameau, malgré les Cavés. Joran ne le lui pardonnera pas. · Aren : Chaos −10"},
			])
		var val: String = ["mener", "rentrer", "forcer"][j]
		Partie.choix_heros("aren", "joran_aren", val, [10, 0, -10][j])
		Partie.drapeaux["joran_aren"] = val
		await _dire("Joran", [
			["« Tu as grandi, petit frère. Va. Je tiendrai la roche. »",
			"« D'accord. Je rentre voir mère. Mais je reviendrai, Aren. Ils ont besoin de moi ici. »",
			"« Lâche-moi ! … Six ans au cachot, et c'est mon propre frère qui me met une corde au cou. »"][j],
		])


func _habitants() -> void:
	var lignes: PackedStringArray
	match str(Partie.drapeaux.get("dilemme_fracture", "")):
		"liberer":
			lignes = PackedStringArray(["On a vu le ciel de cristal, au carreau. Il est beau, quand on n'a pas un garde dans le dos."])
		"negocier":
			lignes = PackedStringArray(["Dix heures. C'est encore trop. Mais c'est moins."])
		"effondrer":
			lignes = PackedStringArray(["Mon oncle était à la caserne, ce soir-là. Il réparait leurs chariots.", "… Va-t'en."])
		_:
			lignes = PackedStringArray(["Chut. Si les gardes nous trouvent, ils nous renvoient tous à la mine.", "Le soldat attaché là-bas raconte qu'il y a des mers. Des mers ! Il est fou."])
	_ajouter_pnj("Cavé du refuge", lignes, PLACE + Vector3(-1.0, 0.0, 5.0), Color(0.50, 0.44, 0.38), 2.5, "pnj_cave")
	_ajouter_pnj("Enfant cavé", PackedStringArray([
		"Tu viens d'en bas ? Il y a de l'eau en bas, c'est vrai ? Et un serpent ?",
		"J'ai dessiné la tour sur le mur. Avec une porte tout en haut. Maman dit que la porte n'existe pas.",
	]), Vector3(-22.0, 0.0, -7.0), Color(0.60, 0.50, 0.42), 1.5, "pnj_cave")
