extends "res://scripts/monde/zone_base.gd"
## Étage 2 · Mareuil, le village des Mareux, au bord du grand lac.
## Les Mareux se croient seuls au monde : ce qui monte d'en bas vient « des Abysses ».
## Ysé (les nasses) ouvre la confiance, la Doyenne Gué reçoit les héros, le 3e Appelé est
## enfermé sur le lac comme un mauvais présage. Le dilemme de l'étage se joue ici :
## la Doyenne a promis les héros à l'Empire contre la paix du village.

const Eau := preload("res://scripts/monde/eau.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const Boutique := preload("res://scripts/systeme/boutique.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const PACTE := "res://scenes/pacte/pacte.tscn"
const RIVES := "res://scenes/zones/bassins_rives.tscn"
const LACS := "res://scenes/zones/bassins_lacs.tscn"
## Le grand lac, au nord du village.
const LAC := Vector3(0.0, 0.0, -17.0)
const TAILLE_LAC := Vector2(58.0, 24.0)
## Plates-formes sur pilotis, reliées à la rive par des pontons.
const DOYENNE := Vector3(0.0, 0.0, -17.0)
const CAGE := Vector3(15.0, 0.0, -18.0)
const EMBARCADERE := Vector3(-15.0, 0.0, -14.0)
const PLACE := Vector3(0.0, 0.0, 6.0)


func _init() -> void:
	couleur_sol = Color(0.40, 0.48, 0.36)
	vie = {"herbes": 260, "fleurs": 40, "betes": 1, "oiseaux": 2,
		"couleur_herbe": Color(0.38, 0.50, 0.32),
		"faune_sol": [["rainette", "proie", 6, 7]],
		"faune_air": [["heron_cendre", "neutre", 7, 8], ["martinet_noir", "proie", 6, 7]]}
	points_arrivee["depart"] = Vector3(10.0, 1.0, 25.0)
	points_arrivee["depuis_rives"] = Vector3(10.0, 1.0, 25.0)
	points_arrivee["depuis_lacs"] = Vector3(-25.0, 1.0, 8.0)
	points_arrivee["retour_barque"] = EMBARCADERE + Vector3(0.0, 1.0, 9.0)


func _construire_decor() -> void:
	_rumeur("mareuil")
	var tronc_mat := _materiau(Color(0.38, 0.30, 0.24))
	var feuille_mat := _materiau(Color(0.27, 0.46, 0.36))
	var roche_mat := _materiau(Color(0.52, 0.54, 0.56))
	var h := RandomNumberGenerator.new()
	h.seed = 2202

	# Le grand lac, et les trois pontons qui mènent aux plates-formes.
	var libres := [
		{"a": Vector3(DOYENNE.x, 0.0, -4.0), "b": DOYENNE, "l": 2.4}, {"c": DOYENNE, "r": 5.0},
		{"a": Vector3(CAGE.x, 0.0, -4.0), "b": CAGE, "l": 2.2}, {"c": CAGE, "r": 3.2},
		{"a": Vector3(EMBARCADERE.x, 0.0, -4.0), "b": EMBARCADERE, "l": 2.2}, {"c": EMBARCADERE, "r": 2.6},
	]
	Eau.lac(self, LAC, TAILLE_LAC, libres)
	Eau.ponton(self, Vector3(DOYENNE.x, 0.0, -4.5), DOYENNE + Vector3(0.0, 0.0, 4.0), 2.4)
	Eau.pilotis(self, DOYENNE, Vector2(10.0, 8.0))
	Eau.ponton(self, Vector3(CAGE.x, 0.0, -4.5), CAGE + Vector3(0.0, 0.0, 2.5), 2.2)
	Eau.pilotis(self, CAGE, Vector2(6.0, 5.0))
	Eau.ponton(self, Vector3(EMBARCADERE.x, 0.0, -4.5), EMBARCADERE + Vector3(0.0, 0.0, 2.0), 2.2)
	Eau.pilotis(self, EMBARCADERE, Vector2(5.0, 4.0))
	# Maisons sur pilotis au bord de l'eau, et quelques-unes sur la rive.
	for m in [[Vector3(-24.0, 0.0, -1.0), 0.2], [Vector3(24.0, 0.0, -1.0), -0.2], [Vector3(-8.0, 0.0, 16.0), PI], [Vector3(18.0, 0.0, 14.0), PI + 0.3], [Vector3(-21.0, 0.0, 18.0), PI * 0.8]]:
		Eau.pilotis(self, m[0], Vector2(7.0, 6.5), Color(0.42, 0.32, 0.22))
		_batiment("maison", m[0] + Vector3(0.0, 0.25, 0.0), m[1], Color(0.45, 0.36, 0.26), {"hauteur": 5.0})
	# La place du village : filets qui sèchent, tonneaux de poisson salé.
	_ajouter_bande(PLACE, Vector2(14.0, 8.0), Color(0.56, 0.50, 0.40))
	_ajouter_bande(Vector3(10.0, 0.0, 18.0), Vector2(3.0, 18.0), Color(0.56, 0.50, 0.40))
	_ajouter_bande(Vector3(0.0, 0.0, -1.0), Vector2(36.0, 3.0), Color(0.56, 0.50, 0.40))
	_ajouter_bande(Vector3(-20.0, 0.0, 8.0), Vector2(20.0, 3.0), Color(0.56, 0.50, 0.40))
	for k in 3:
		_sechoir(PLACE + Vector3(-5.0 + k * 5.0, 0.0, 4.5))
	_poser("tonneau", PLACE + Vector3(6.5, 0.0, -2.0), 0.0)
	_poser("tonneau", PLACE + Vector3(7.3, 0.0, -1.4), 0.6)
	_poser("caisse", PLACE + Vector3(-7.0, 0.0, -2.2), 0.2)
	_poser("sacs", PLACE + Vector3(-6.0, 0.0, -1.0), 1.0)
	for k in 40:
		var p := Vector3(h.randf_range(-28.0, 28.0), 0.0, h.randf_range(-3.0, 28.0))
		if sur_chemin(p, 2.0) or pres_du_coeur(p, 4.0) or p.distance_to(PLACE) < 9.0:
			continue
		if k % 3 == 0:
			_ajouter_arbre(p, h.randf_range(0.8, 1.2), tronc_mat, feuille_mat)
		else:
			Eau.roseaux(self, Vector3(p.x, 0.0, minf(p.z, 0.0) - 1.6) if p.z < 2.0 else p, h)
	for p in [Vector3(26.0, 0.0, 24.0), Vector3(-26.0, 0.0, 26.0)]:
		_ajouter_roche(p, 1.0, roche_mat)

	_gravure("mareuil", Vector3(-27.0, 0.0, -2.5), 0.3)
	_feu_de_camp(PLACE + Vector3(0.0, 0.0, 9.0))

	_yse()
	_marchands()
	_doyenne()
	_presage()
	_barque()
	_villageois()
	if Partie.drapeaux.get("dilemme_bassins", "") == "dire" and not "mareuil_assaut" in Partie.ennemis_vaincus:
		# Les éclaireurs arrivent par la rive est : on défend le village.
		_ajouter_ennemi("mareuil_assaut", PLACE + Vector3(14.0, 0.0, 2.0), "assaut_mareuil")
		rebatir_apres.append("mareuil_assaut")

	_ajouter_passage(Vector3(10.0, 1.0, 28.5), Vector3(4.0, 2.0, 2.0), RIVES, "depuis_mareuil", "Rives du Bas")
	_ajouter_passage(Vector3(-28.5, 1.0, 8.0), Vector3(2.0, 2.0, 4.0), LACS, "depuis_mareuil", "Lacs en escalier")


## Un séchoir à filets : deux perches et un filet tendu.
func _sechoir(pos: Vector3) -> void:
	var bois := _materiau(Color(0.42, 0.32, 0.22))
	var filet := _materiau(Color(0.70, 0.66, 0.52), false)
	for s in [-1.0, 1.0]:
		var perche := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.05
		c.bottom_radius = 0.06
		c.height = 2.0
		c.material = bois
		perche.mesh = c
		perche.position = pos + Vector3(s * 1.4, 1.0, 0.0)
		add_child(perche)
	var f := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(2.7, 1.2, 0.03)
	b.material = filet
	f.mesh = b
	f.position = pos + Vector3(0.0, 1.3, 0.0)
	add_child(f)


func _confiance() -> bool:
	return Quetes.finie("nasses_yse")


# --- Les gens du village ---

func _yse() -> void:
	_ajouter_pnj("Ysé, pêcheuse", PackedStringArray(), PLACE + Vector3(-3.0, 0.0, 2.5), Color(0.40, 0.60, 0.75), 0.0, "pnj_yse",
		"E : parler", func():
			await Quetes.parler(self, "nasses_yse", "Ysé")
			if _confiance() and not Partie.inventaire.has("lettre_doyenne") and not Partie.drapeaux.has("dilemme_bassins"):
				await _dire("Ysé", [
					"Autre chose. Un homme à l'aigle est venu se noyer dans les lacs du haut, à l'ouest. Il flotte contre la vanne.",
					"Personne n'ose le toucher. Les morts portent malheur. Mais toi, tu viens d'en bas… tu ne crains rien, hein ?",
				])
			elif Partie.drapeaux.get("dilemme_bassins", "") == "ecluse":
				await _dire("Ysé", ["Mes champs de roseaux sont sous l'eau. Tout le bas du village.", "Va-t'en, revenant. S'il te plaît."]))


func _marchands() -> void:
	# Bastien, le marchand qu'on retrouve à chaque étage : il est passé avant nous.
	_ajouter_pnj("Bastien, marchand ambulant", PackedStringArray(), PLACE + Vector3(5.5, 0.0, -3.0), Color(0.70, 0.55, 0.25), 0.0, "pnj_bastien",
		"E : parler", func():
			if not Partie.drapeaux.get("bastien_bassins", false):
				Partie.drapeaux["bastien_bassins"] = true
				await _dire("Bastien", [
					"Ha ! Je savais que vous monteriez. On dit « revenants » ici, ne le prenez pas mal.",
					"Comment je suis arrivé avant vous ? Un marchand connaît des passages que les héros ignorent.",
					"Les Mareux achètent mes couteaux et me vendent leur poisson. Tout le monde y gagne.",
				])
			if Quetes.finie("eclat_bastien"):
				await Boutique.ouvrir(self, "bastien")
			else:
				await _dire("Bastien", ["Ma charrette est restée en bas, à la route. Revenez me voir là-bas d'abord."]))
	# L'étal des Mareux : il n'ouvre qu'aux vivants (après les nasses), et ferme si le village a peur.
	_ajouter_pnj("Corentin, étal des Mareux", PackedStringArray(), PLACE + Vector3(-6.5, 0.0, -0.5), Color(0.45, 0.55, 0.62), 0.0, "pnj_mareux",
		"E : parler", func():
			if Partie.drapeaux.get("dilemme_bassins", "") == "ecluse":
				await _dire("Corentin", ["Mon étal est fermé. Pour toi, il le restera."])
			elif not _confiance():
				await _dire("Corentin", ["Je ne vends rien aux revenants. Va voir Ysé, si tu veux qu'on te croie vivant."])
			else:
				await Boutique.ouvrir(self, "mareuil"))
	_enclume_forge("Corentin, des Mareux", PLACE + Vector3(-7.0, 0.0, -3.0), 5, func():
		if Partie.drapeaux.get("dilemme_bassins", "") == "ecluse":
			return "Mon enclume est froide. Pour toi, elle le restera."
		return "" if _confiance() else "Je ne travaille pas pour les revenants.")


func _villageois() -> void:
	var peur := str(Partie.drapeaux.get("dilemme_bassins", "")) == "ecluse"
	var allies := "mareuil_assaut" in Partie.ennemis_vaincus
	var lignes: PackedStringArray
	if allies:
		lignes = PackedStringArray(["Vous vous êtes battus pour nous. Des revenants qui se battent pour les vivants…", "Quand vous monterez, des Mareux vous suivront. C'est décidé."])
	elif peur:
		lignes = PackedStringArray(["N'approche pas ! L'eau a tout pris, à cause de toi !"])
	elif _confiance():
		lignes = PackedStringArray(["Ysé dit que tu as une ombre. Alors tu n'es pas un revenant ?", "Mais d'où tu viens, si ce n'est pas des Abysses ? Il n'y a rien sous l'eau… si ?"])
	else:
		lignes = PackedStringArray(["Un revenant ! Rentrez les enfants !", "Ne lui parle pas, il va te prendre ton souffle."])
	_ajouter_pnj("Villageois mareux", lignes, PLACE + Vector3(3.0, 0.0, 9.0), Color(0.45, 0.55, 0.62), 2.5, "pnj_mareux")
	_ajouter_pnj("Vieux pêcheur", PackedStringArray([
		"Les lacs montent en escalier jusqu'au plafond. Au-dessus du dernier, il n'y a que la pierre.",
		"Au-dessous du premier, il y a le Gouffre. Ondoire y dort. C'est lui qui garde l'eau propre.",
		"On ne va au Gouffre qu'en barque, et seule la Doyenne la donne.",
	]), Vector3(-17.0, 0.0, -3.0), Color(0.40, 0.48, 0.56), 0.0, "pnj_mareux")


# --- La Doyenne Gué ---

func _doyenne() -> void:
	var choix := str(Partie.drapeaux.get("dilemme_bassins", ""))
	if choix == "dire":
		# Démasquée devant tous : elle est enfermée chez elle. Une autre parle pour le village.
		_ajouter_pnj("Ysaure, porte-parole", PackedStringArray([
			"La Doyenne reste chez elle, sous la garde de ses propres fils. Le village décidera de son sort.",
			"La barque est à toi, revenant. Ondoire t'attend au fond du Gouffre.",
		]), DOYENNE + Vector3(0.0, 0.0, 1.0), Color(0.55, 0.62, 0.72), 0.0, "pnj_doyenne")
		return
	_ajouter_pnj("Doyenne Gué", PackedStringArray(), DOYENNE + Vector3(0.0, 0.0, -1.5), Color(0.55, 0.62, 0.72), 0.0, "pnj_doyenne",
		"E : parler", _parler_doyenne)


func _parler_doyenne() -> void:
	var choix := str(Partie.drapeaux.get("dilemme_bassins", ""))
	if choix == "partir":
		await _dire("Doyenne Gué", ["La barque a disparu, et le présage avec. Je ne te demanderai pas où.", "Va. Et ne remonte jamais par ici."])
		return
	if choix == "ecluse":
		await _dire("Doyenne Gué", ["Tu as noyé nos champs pour noyer leur camp. Tu ne vaux pas mieux qu'eux.", "Prends la barque. Prends tout ce que tu veux. Mais pars."])
		return
	if not _confiance():
		await _dire("Doyenne Gué", ["La Doyenne ne parle pas aux revenants.", "Si tu respires vraiment, prouve-le au village. Ysé a toujours besoin de bras."])
		return
	if not Partie.drapeaux.get("audience_doyenne", false):
		Partie.drapeaux["audience_doyenne"] = true
		await _dire("Doyenne Gué", [
			"Alors c'est toi, le revenant qui rapporte les nasses. Assieds-toi.",
			"Il y a sept jours, un autre est sorti du trou de pierre, comme toi. Il avait les yeux qui brillent. Nous l'avons enfermé sur le lac, en attendant que le présage passe.",
			"Toi, tu es différent, peut-être. Repose-toi au village. La barque passe dans deux jours, et alors… nous verrons ce que l'eau décide.",
			"Ne va pas trop près des lacs du haut. Les hommes à l'aigle y ont un camp. Ils nous laissent en paix tant que nous les laissons en paix.",
		])
		return
	if not Partie.inventaire.has("lettre_doyenne"):
		await _dire("Doyenne Gué", ["Patience, revenant. Deux jours, et la barque passera.", "Mange. Dors. Ne pose pas tant de questions."])
		return
	await _confrontation()


## La lettre trouvée sur l'éclaireur noyé : la Doyenne a vendu les héros à l'Empire.
func _confrontation() -> void:
	await _dire("Doyenne Gué", [
		"… Cette lettre. Où l'as-tu trouvée ?",
		"Oui. Je leur ai promis les revenants. Le premier, et toi, quand tu viendrais. Contre la paix pour Mareuil.",
		"Ils sont des centaines, là-haut. Nous, nous sommes trois cents, avec nos barques et nos filets. Qu'aurais-tu fait ?",
	])
	var i := await BoiteChoix.demander(self, "La Doyenne a vendu les revenants",
		"Elle a promis les héros à l'Empire contre la paix du village. Le présage est toujours dans sa cage, et la barque attend à l'embarcadère.",
		[
			{"texte": "Le dire au village", "detail": "Révéler le marché devant tous, et défendre Mareuil quand les éclaireurs viendront chercher leur dû. Les Mareux deviendront des alliés. · Alignement : Bon +10"},
			{"texte": "Partir en bateau", "detail": "Délivrer le présage cette nuit et prendre la barque, sans scandale. Le village reste neutre, la Doyenne garde sa place. · Alignement : 0"},
			{"texte": "Ouvrir l'écluse", "detail": "Lâcher le lac du haut sur le camp impérial. Le camp sera noyé, mais les champs des Mareux aussi. Le village aura peur de toi. · Alignement : Chaos −10"},
		])
	var choix := ["dire", "partir", "ecluse"]
	var deltas := [10, 0, -10]
	_choix_equipe("dilemme_bassins", choix[i], deltas[i])
	Partie.drapeaux["dilemme_bassins"] = choix[i]
	Partie.drapeaux["barque_mareux"] = true
	Partie.ajouter_objet("lettre_doyenne", -1)
	match i:
		0:
			await _dire("Doyenne Gué", [
				"Tu montes sur la grande plate-forme. Le village se rassemble. Tu lis la lettre, à voix haute.",
				"Un silence. Puis la voix d'Ysé : « Elle nous aurait vendus aussi, un jour. »",
				"Au loin, sur la rive est, des torches. Les éclaireurs viennent chercher leur dû.",
			])
		1:
			await _dire("Doyenne Gué", [
				"Tu replies la lettre et tu la glisses dans ta manche. La Doyenne te regarde longtemps.",
				"« La clé de la cage est sous la troisième planche. La barque n'est pas gardée la nuit. Je n'ai rien dit. »",
			])
		2:
			await _dire("Doyenne Gué", [
				"Tu montes aux lacs du haut, jusqu'à la vanne. Le levier est rouillé, mais il cède.",
				"L'eau descend en grondant. Le camp de l'aigle disparaît sous une vague brune… et les champs de roseaux des Mareux avec lui.",
				"Quand tu redescends, les portes de Mareuil se ferment une à une sur ton passage.",
			])
			Partie.drapeaux["ecluse_ouverte"] = true
			if not "lacs_camp" in Partie.ennemis_vaincus:
				Partie.ennemis_vaincus.append("lacs_camp")
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


# --- Le 3e Appelé, enfermé sur le lac ---

func _prochain_appele() -> String:
	var eq := Partie.equipe_active()
	for id in Donnees.valeur("groupes", "equipe_depart", []):
		if not str(id) in eq:
			return str(id)
	return ""


func _presage() -> void:
	var fer := _materiau(Color(0.22, 0.24, 0.26))
	for k in 10:
		var a := TAU * k / 10.0
		var barreau := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.05
		c.bottom_radius = 0.05
		c.height = 2.2
		c.material = fer
		barreau.mesh = c
		barreau.position = CAGE + Vector3(cos(a) * 1.3, 1.35, sin(a) * 1.3 - 0.5)
		add_child(barreau)
	var prisonnier := _prochain_appele()
	if Partie.drapeaux.get("appele_bassins", false) or prisonnier == "":
		_ajouter_lieu("Cage vide", PackedStringArray(["La cage est ouverte. Des algues sèchent sur les barreaux."]), CAGE + Vector3(0.0, 0.0, 1.6), "E : regarder", Callable(), 2.2)
		return
	var nom_p := str(Donnees.entree("combattants", "combattants", prisonnier).get("nom", prisonnier))
	if not Partie.drapeaux.has("dilemme_bassins"):
		_ajouter_pnj("%s, le « présage »" % nom_p, PackedStringArray([
			"Toi aussi, tu es monté par l'escalier ? Alors je ne suis pas fou.",
			"Ils disent que mes yeux brillent comme ceux des Abysses. C'est le Cercle qui m'a fait ça, comme à toi.",
			"La Doyenne a la clé. Mais j'ai entendu les gardes : des hommes à l'aigle viennent la voir, la nuit.",
		]), CAGE + Vector3(0.0, 0.0, -0.5), Color(0.5, 0.6, 0.75), 0.0, Personnages.apparence_combattant(prisonnier))
	else:
		_ajouter_pnj("%s, le « présage »" % nom_p, PackedStringArray(["La clé tourne. La cage s'ouvre."]), CAGE + Vector3(0.0, 0.0, -0.5),
			Color(0.5, 0.6, 0.75), 0.0, Personnages.apparence_combattant(prisonnier), "E : ouvrir la cage", func(): _delivrer(prisonnier))


func _delivrer(id: String) -> void:
	Partie.drapeaux["appele_bassins"] = true
	var nom_p := str(Donnees.entree("combattants", "combattants", id).get("nom", id))
	if Partie.mode_solo == "seul":
		await _dire(nom_p, [
			"Merci. Sept jours sur l'eau, j'ai cru que j'allais devenir un poisson.",
			"Mais ma route n'est pas la tienne. Les pierres m'appellent plus haut, vers la roche. Nous nous reverrons.",
		])
		Partie.sauver(chemin_scene(), heros.global_position)
		recharger()
		return
	await _dire(nom_p, [
		"Merci ! Je m'appelle %s. Le Cercle m'a appelé, et j'ai monté l'escalier tout seul, comme un idiot." % nom_p,
		"Attends… tu sens ? En bas, très loin, une pierre du Cercle s'allume pour moi.",
	])
	Partie.equipe = Partie.equipe_active().duplicate()
	Partie.equipe.append(id)
	Journal.info("%s rejoint l'équipe." % nom_p)
	Partie.retour_pacte = chemin_scene()
	Partie.sauver(chemin_scene(), heros.global_position)
	get_tree().change_scene_to_file.call_deferred(PACTE)


# --- La barque, vers le Gouffre d'Ondoire ---

func _barque() -> void:
	var barque := _poser("barque", EMBARCADERE + Vector3(0.0, 0.05, -3.2), 0.0)
	if barque == null:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.4, 0.4, 3.0)
		bm.material = _materiau(Color(0.45, 0.32, 0.20))
		b.mesh = bm
		b.position = EMBARCADERE + Vector3(0.0, 0.2, -3.2)
		add_child(b)
	_ajouter_lieu("Barque des Mareux", PackedStringArray(), EMBARCADERE + Vector3(0.0, 0.0, -1.0), "E : embarquer", func():
		if not Partie.drapeaux.get("barque_mareux", false):
			await _dire("Barque des Mareux", ["Une barque à fond plat, amarrée par une chaîne et un cadenas.", "Seule la Doyenne la donne. Et seulement à ceux en qui le village a confiance."])
			return
		if etage_parent and etage_parent.has_method("teleporter"):
			await _dire("Barque des Mareux", ["Tu détaches la barque et tu rames vers l'ouest, au-dessus des eaux profondes.", "Le lac descend, en paliers, jusqu'au Gouffre."])
			etage_parent.teleporter("gouffre", "depuis_barque"), 1.4)
