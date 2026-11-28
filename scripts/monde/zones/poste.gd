extends "res://scripts/monde/zone_base.gd"
## Poste impérial : un camp d'éclaireurs près d'une veine de cristal (formes provisoires).
## Garde à l'entrée (ou brèche dans la palissade pour se faufiler), le sergent Dabrel et son loup,
## le 2e Appelé prisonnier, la lettre, et le choix sur le sort de Dabrel.

const ROUTE := "res://scenes/zones/route.tscn"
const PACTE := "res://scenes/pacte/pacte.tscn"
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const CENTRE := Vector3(0.0, 0.0, -4.0)
const CAGE := Vector3(9.0, 0.0, -9.0)


func _init() -> void:
	couleur_sol = Color(0.40, 0.44, 0.30)
	vie = {"herbes": 380, "fleurs": 14, "papillons": 1, "betes": 0, "oiseaux": 2,
		"couleur_herbe": Color(0.42, 0.44, 0.34), "couleur_feuillage_2": Color(0.45, 0.45, 0.43)}
	points_arrivee["depart"] = Vector3(0.0, 1.0, 24.0)
	points_arrivee["depuis_route"] = Vector3(0.0, 1.0, 24.0)
	points_arrivee["depuis_montee"] = Vector3(0.0, 1.0, -22.0)


func _construire_decor() -> void:
	var tronc_mat := _materiau(Color(0.36, 0.27, 0.20))
	var cendre_mat := _materiau(Color(0.47, 0.47, 0.45))
	var feuille_mat := _materiau(Color(0.30, 0.42, 0.26))
	var bois_mat := _materiau(Color(0.30, 0.22, 0.15))
	var toile_mat := _materiau(Color(0.62, 0.16, 0.20))
	var fer_mat := _materiau(Color(0.18, 0.18, 0.20))

	_ajouter_bande(Vector3(0.0, 0.0, 16.5), Vector2(4.0, 27.0), Color(0.58, 0.48, 0.34))
	_ajouter_bande(CENTRE, Vector2(18.0, 16.0), Color(0.46, 0.40, 0.30))
	_ajouter_bande(Vector3(0.0, 0.0, -21.0), Vector2(4.0, 18.0), Color(0.58, 0.48, 0.34))

	# Palissade : un anneau de pieux, ouvert au sud (entrée gardée) et à l'ouest (brèche discrète).
	for i in 40:
		var a := TAU * i / 40.0
		var p := CENTRE + Vector3(cos(a) * 12.0, 0.0, sin(a) * 9.5)
		var vers_sud: bool = absf(p.x - CENTRE.x) < 2.2 and p.z > CENTRE.z
		var breche: bool = absf(p.z - CENTRE.z) < 1.2 and p.x < CENTRE.x
		if vers_sud or breche:
			continue
		var pieu := StaticBody3D.new()
		pieu.position = p
		var m := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.12
		c.bottom_radius = 0.2
		c.height = 2.6
		c.material = bois_mat
		m.mesh = c
		m.position.y = 1.3
		pieu.add_child(m)
		var col := CollisionShape3D.new()
		var f := CylinderShape3D.new()
		f.radius = 0.55
		f.height = 2.6
		col.shape = f
		col.position.y = 1.3
		pieu.add_child(col)
		add_child(pieu)
		_marquer_bati(p, Vector2(0.9, 0.9), Color(0.30, 0.22, 0.15), true)

	# Tentes rouges de l'Empire.
	for p in [CENTRE + Vector3(-6, 0, -4), CENTRE + Vector3(-5, 0, 3), CENTRE + Vector3(5, 0, 3)]:
		var tente := MeshInstance3D.new()
		var pr := PrismMesh.new()
		pr.size = Vector3(3.2, 2.2, 3.0)
		pr.material = toile_mat
		tente.mesh = pr
		tente.position = p + Vector3(0.0, 1.1, 0.0)
		add_child(tente)
		_marquer_bati(p, Vector2(3.2, 3.0), Color(0.62, 0.16, 0.20))
	# Bannière.
	var mat_b := MeshInstance3D.new()
	var mb := BoxMesh.new()
	mb.size = Vector3(0.12, 4.0, 0.12)
	mb.material = fer_mat
	mat_b.mesh = mb
	mat_b.position = CENTRE + Vector3(0.0, 2.0, -7.0)
	add_child(mat_b)
	var drapeau := MeshInstance3D.new()
	var md := BoxMesh.new()
	md.size = Vector3(1.4, 1.0, 0.05)
	md.material = toile_mat
	drapeau.mesh = md
	drapeau.position = CENTRE + Vector3(0.75, 3.4, -7.0)
	add_child(drapeau)

	# Caisses de cristal volé, et la veine de cristal au nord.
	var cristal := StandardMaterial3D.new()
	cristal.albedo_color = Color(0.62, 0.89, 0.88)
	cristal.emission_enabled = true
	cristal.emission = Color(0.62, 0.89, 0.88)
	cristal.emission_energy_multiplier = 1.4
	for i in 5:
		var caisse := MeshInstance3D.new()
		var bc := BoxMesh.new()
		bc.size = Vector3(0.9, 0.7, 0.9)
		bc.material = bois_mat
		caisse.mesh = bc
		caisse.position = CENTRE + Vector3(4.0 + (i % 3) * 1.0, 0.35 + (i / 3) * 0.7, -5.0)
		add_child(caisse)
	for i in 7:
		var eclat := MeshInstance3D.new()
		var pe := PrismMesh.new()
		pe.size = Vector3(0.5, 1.0 + (i % 3) * 0.4, 0.5)
		pe.material = cristal
		eclat.mesh = pe
		eclat.position = Vector3(-9.0 + i * 3.0 + (2.0 if i >= 3 else 0.0), 0.6, -18.0 + (i % 2) * 0.8)
		eclat.rotation.z = (i % 3 - 1) * 0.3
		add_child(eclat)

	# Arbres gris autour : le camp aspire le cristal, le bois meurt.
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 2024
	for i in 30:
		var pos := Vector3(hasard.randf_range(-27.0, 27.0), 0.0, hasard.randf_range(-27.0, 27.0))
		if Vector2(pos.x - CENTRE.x, (pos.z - CENTRE.z) * 1.25).length() < 15.0 or absf(pos.x) < 3.0:
			continue
		_ajouter_arbre(pos, hasard.randf_range(0.9, 1.5), tronc_mat, cendre_mat if hasard.randf() < 0.75 else feuille_mat)

	var dabrel_battu: bool = "poste_dabrel" in Partie.ennemis_vaincus
	_ajouter_ennemi("poste_garde", CENTRE + Vector3(0.0, 0.0, 10.5), "garde_poste")
	_ajouter_ennemi("poste_dabrel", CENTRE + Vector3(0.0, 0.0, -4.0), "sergent_dabrel")

	# Le 2e Appelé, en cage.
	_cage()
	var prisonnier := _prochain_appele()
	if not Partie.drapeaux.get("appele_delivre", false) and prisonnier != "":
		var nom_p := str(Donnees.entree("combattants", "combattants", prisonnier).get("nom", prisonnier))
		if not dabrel_battu:
			_ajouter_pnj("%s, prisonnier" % nom_p, PackedStringArray([
				"Hé ! Par ici ! Tu viens de Souchebrune, toi aussi ?",
				"Les pierres m'ont appelé cette nuit, mais les éclaireurs m'ont pris sur le chemin du Cercle.",
				"C'est le sergent Dabrel qui a la clé. Il dort à côté de ses caisses de cristal.",
			]), CAGE, Color(0.5, 0.6, 0.75))
		else:
			_ajouter_lieu("%s, prisonnier" % nom_p, PackedStringArray([
				"La clé du sergent tourne dans la serrure. La cage s'ouvre.",
			]), CAGE, "E : ouvrir la cage", func(): _delivrer(prisonnier))
			_ajouter_pnj(nom_p, PackedStringArray(["…"]), CAGE + Vector3(0.0, 0.0, -0.6), Color(0.5, 0.6, 0.75))

	if dabrel_battu:
		# La lettre, sur la table du sergent.
		var lettre_lue: bool = Partie.drapeaux.get("lettre_poste", false)
		_ajouter_lieu("Table du sergent", PackedStringArray([
			"Une lettre scellée d'un aigle, adressée au sergent Dabrel.",
			"« Le cristal de cette tour suffira pour l'hiver. Ne traînez pas : la tour suivante est plus riche, et la Légate s'impatiente. »",
			"La tour suivante ? Il y aurait donc d'autres tours… et l'Empire vient d'ailleurs.",
		]), CENTRE + Vector3(-2.0, 0.0, -6.0), "E : lire la lettre" if not lettre_lue else "E : relire la lettre",
			func(): Partie.drapeaux["lettre_poste"] = true)
		if not Partie.drapeaux.has("sort_dabrel"):
			_ajouter_lieu("Sergent Dabrel, désarmé", PackedStringArray([
				"Dabrel est à genoux, sans arme. Son loup gronde, attaché à un pieu.",
				"« Tuez-moi ou laissez-moi partir, mais décidez-vous. »",
			]), CENTRE + Vector3(1.5, 0.0, -6.0), "E : décider de son sort", _sort_dabrel)
			_ajouter_pnj("Sergent Dabrel", PackedStringArray(["« Alors ? »"]), CENTRE + Vector3(1.5, 0.0, -6.6), Color(0.65, 0.18, 0.22))

	_ajouter_passage(Vector3(0.0, 1.0, 28.5), Vector3(5.0, 2.0, 2.0), ROUTE, "depuis_poste", "Route marchande")
	_ajouter_passage(Vector3(0.0, 1.0, -28.5), Vector3(5.0, 2.0, 2.0), Partie.ZONES.get("montee", ""), "depuis_poste", "La Montée")


## Premier Appelé de l'équipe de départ qui n'est pas encore dans l'équipe ("" s'il n'y en a plus).
func _prochain_appele() -> String:
	var eq := Partie.equipe_active()
	for id in Donnees.valeur("groupes", "equipe_depart", []):
		if not str(id) in eq:
			return str(id)
	return ""


func _cage() -> void:
	var fer := _materiau(Color(0.2, 0.2, 0.22))
	for i in 8:
		var a := TAU * i / 8.0
		var barreau := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.05
		c.bottom_radius = 0.05
		c.height = 2.2
		c.material = fer
		barreau.mesh = c
		barreau.position = CAGE + Vector3(cos(a) * 1.1, 1.1, sin(a) * 1.1)
		add_child(barreau)


func _delivrer(id: String) -> void:
	Partie.drapeaux["appele_delivre"] = true
	var nom_p := str(Donnees.entree("combattants", "combattants", id).get("nom", id))
	var boite = get_tree().get_first_node_in_group("boite_dialogue")
	if Partie.mode_solo == "seul":
		boite.ouvrir(nom_p, PackedStringArray([
			"Merci. Sans toi, j'aurais fini dans leurs mines.",
			"Mais je sens que ma route est ailleurs : les pierres m'appellent plus haut. Nous nous reverrons dans la tour.",
			"Bonne chance avec la Mère-Racine.",
		]))
		Partie.sauver(chemin_scene(), heros.global_position)
		recharger()
		return
	boite.ouvrir(nom_p, PackedStringArray([
		"Merci ! Je m'appelle %s. Les pierres du Cercle m'ont appelé, moi aussi." % nom_p,
		"Mon pacte n'est pas scellé… Attends. Tu sens ? Au loin, une pierre du Cercle s'allume pour moi.",
	]))
	await boite.termine
	Partie.equipe = Partie.equipe_active().duplicate()
	Partie.equipe.append(id)
	Journal.info("%s rejoint l'équipe." % nom_p)
	Partie.retour_pacte = chemin_scene()
	Partie.sauver(chemin_scene(), heros.global_position)
	get_tree().change_scene_to_file.call_deferred(PACTE)


## Le dilemme du Poste : épargner, interroger ou livrer Dabrel à son loup.
func _sort_dabrel() -> void:
	var i := await BoiteChoix.demander(self, "Le sort du sergent Dabrel",
		"Dabrel est vaincu et désarmé. Ses éclaireurs ont fui. Son loup de cendre tire sur sa chaîne en grondant : il n'aime pas son maître.",
		[
			{"texte": "L'épargner", "detail": "On le laisse partir, sans arme. · Alignement : Bon +15"},
			{"texte": "L'interroger", "detail": "Prisonnier au hameau : il dit ce qu'il sait du chemin de la Montée. · Alignement : 0"},
			{"texte": "Le livrer à son loup", "detail": "Le loup se retourne contre lui, puis te suit. Tu peux le garder dans ta réserve. · Alignement : Chaos −15"},
		])
	var sorts := ["epargne", "interroge", "livre"]
	var deltas := [15, 0, -15]
	for id in Partie.equipe_active():
		Partie.choix_heros(str(id), "sort_dabrel", sorts[i], deltas[i])
	Partie.drapeaux["sort_dabrel"] = sorts[i]
	var boite = get_tree().get_first_node_in_group("boite_dialogue")
	match i:
		0:
			boite.ouvrir("Sergent Dabrel", PackedStringArray([
				"« …Vous êtes de drôles d'ennemis. Je n'oublierai pas. »",
				"Il s'enfonce dans le bois gris, sans se retourner.",
			]))
		1:
			boite.ouvrir("Sergent Dabrel", PackedStringArray([
				"« Le chemin de la Montée ? Il passe dans la racine maîtresse. Trois paliers, et la vieille bête tout en haut. »",
				"« Elle ne vous laissera pas passer. Elle ne laisse passer personne. » Ysolde l'emmènera au hameau.",
			]))
		2:
			var loup: Dictionary = load("res://scripts/creatures/creature.gd").nouvelle("loup_gris")
			if not loup.is_empty():
				loup.niveau = 4
				Partie.capturer(loup)
			boite.ouvrir("Loup de cendre", PackedStringArray([
				"Le loup brise sa chaîne. Dabrel s'enfuit en hurlant dans le bois, le loup sur les talons…",
				"Un peu plus tard, la bête revient seule, et vient s'asseoir à tes pieds. Elle rejoint ta réserve.",
			]))
	await boite.termine
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()
