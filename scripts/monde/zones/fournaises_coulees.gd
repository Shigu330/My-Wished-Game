extends "res://scripts/monde/zone_base.gd"
## Étage 4 · Les Coulées ardentes : des rivières de lave descendent du cœur entre des îlots de
## basalte reliés par des passerelles de fer. Les braises vives d'Ardente brillent au bord.
## Le capitaine des coulées tient le bureau de l'Empire, et ses papiers.

const Mine := preload("res://scripts/monde/mine.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const FORGES := "res://scenes/zones/fournaises_forges.tscn"
const FOSSE := "res://scenes/zones/fournaises_fosse.tscn"
const BUREAU := Vector3(20.0, 0.0, -18.0)
## Deux coulées : [centre, rayons, passerelle a, passerelle b].
const COULEES := [
	[Vector3(4.0, 0.0, 6.0), Vector2(16.0, 3.0), Vector3(8.0, 0.0, 1.5), Vector3(8.0, 0.0, 10.5)],
	[Vector3(-4.0, 0.0, -12.0), Vector2(3.0, 9.0), Vector3(-8.5, 0.0, -6.0), Vector3(0.5, 0.0, -6.0)],
]
const BRAISES := [["coulees_braise_1", Vector3(-10.0, 0.0, 9.5)], ["coulees_braise_2", Vector3(19.0, 0.0, 2.0)], ["coulees_braise_3", Vector3(-8.0, 0.0, -20.0)], ["coulees_braise_4", Vector3(1.0, 0.0, -2.0)]]


func _init() -> void:
	couleur_sol = Color(0.26, 0.23, 0.22)
	vie = {"couleur_feuillage": Color(0.30, 0.26, 0.24), "couleur_feuillage_2": Color(0.36, 0.31, 0.28), "herbes": 0, "fleurs": 0, "plantes": 0, "lucioles": 20, "betes": 1, "oiseaux": 0,
		"faune_sol": [["sanglier", "neutre", 14, 15], ["bouc", "proie", 13, 14]]}
	points_arrivee["depart"] = Vector3(8.0, 1.0, 26.0)
	points_arrivee["depuis_forges"] = Vector3(8.0, 1.0, 26.0)
	points_arrivee["depuis_fosse"] = Vector3(-26.0, 1.0, -6.0)


func _construire_decor() -> void:
	var roche_mat := _materiau(Color(0.20, 0.18, 0.17))
	var h := RandomNumberGenerator.new()
	h.seed = 4402
	_ajouter_bande(Vector3(8.0, 0.0, 16.0), Vector2(3.0, 26.0), Color(0.34, 0.30, 0.27))
	_ajouter_bande(Vector3(-6.0, 0.0, -6.0), Vector2(30.0, 3.0), Color(0.34, 0.30, 0.27))
	for c in COULEES:
		Mine.coulee(self, c[0], c[1], [{"a": c[2], "b": c[3], "l": 2.2}])
		Mine.passerelle(self, c[2], c[3], 2.2)
	for k in 30:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 3.0) or _dans_coulee(p, 2.0) or p.distance_to(BUREAU) < 7.0:
			continue
		if k % 4 == 0:
			Mine.cristaux(self, p, h, Color(1.0, 0.55, 0.25), 3, 0.9, true)
		else:
			_ajouter_roche(p, h.randf_range(0.8, 1.8), roche_mat)

	# Le bureau de l'Empire : une tente, une table, des caisses de lames marquées de l'aigle.
	_batiment("tente", BUREAU + Vector3(2.0, 0.0, -3.0), PI, Color(0.45, 0.25, 0.22))
	_poser("caisse", BUREAU + Vector3(-3.0, 0.0, -1.0), 0.2)
	_poser("caisse", BUREAU + Vector3(-3.5, 0.0, 0.4), 0.9)
	_poser("torche", BUREAU + Vector3(-1.0, 0.0, 3.0), 0.0)
	_poser("torche", BUREAU + Vector3(3.0, 0.0, 3.0), 0.0)
	if not "coulees_capitaine" in Partie.ennemis_vaincus:
		_ajouter_ennemi("coulees_capitaine", BUREAU, "capitaine_coulees")
	elif not Partie.drapeaux.get("bureau_fouille", false):
		_ajouter_lieu("Bureau du capitaine", PackedStringArray(), BUREAU + Vector3(0.0, 0.0, -1.0), "E : fouiller", _fouiller, 1.6)

	for b in BRAISES:
		_braise(str(b[0]), b[1])

	_ajouter_ennemi("coulees_gardes", Vector3(-12.0, 0.0, -6.0), "garde_coulees")
	_elite("coulees_eveille", Vector3(20.0, 0.0, 22.0), "eveille_coulees", {"pano_braise_tete": 1, "grand_baume": 1, "eclats": 190, "dague_scorie": 1})
	_ajouter_pnj("Forgeron enchaîné", PackedStringArray([
		"On nous fait casser la scorie au bord de la lave. Ceux qui tombent, on ne les repêche pas.",
		"La stèle, là-bas ? Elle parle des soupapes de la Grande Cheminée. Les vieux savaient la faire respirer.",
	]), Vector3(14.0, 0.0, 14.0), Color(0.55, 0.42, 0.32), 0.0, "pnj_forgeron")
	_gravure("coulees", Vector3(-20.0, 0.0, 14.0), 0.5)
	_coffre("coulees", Vector3(-24.0, 0.0, -25.0), {"parchemin_toniques": 1, "grand_baume": 2, "eclats": 180}, PI * 0.25)
	_feu_de_camp(Vector3(14.0, 0.0, 22.0))

	_ajouter_passage(Vector3(8.0, 1.0, 28.5), Vector3(4.0, 2.0, 2.0), FORGES, "depuis_coulees", "Forges des Braisiers")
	_ajouter_passage(Vector3(-28.5, 1.0, -6.0), Vector3(2.0, 2.0, 4.0), FOSSE, "depuis_coulees", "La Fosse")
	# Le passage caché de l'étage (fragment de sceau ou créature éveillée à l'élément).
	_passage_cache("etage_4", Vector3(-20.0, 0.0, -20.0), "feu", {"animal": "taureau", "niveau": 18}, "dehors_4_piece")


func _dans_coulee(p: Vector3, marge := 0.0) -> bool:
	for c in COULEES:
		var ct: Vector3 = c[0]
		var r: Vector2 = c[1]
		if Vector2((p.x - ct.x) / (r.x + marge), (p.z - ct.z) / (r.y + marge)).length() < 1.0:
			return true
	return false


## Une braise vive au bord d'une coulée (quête d'Ardente).
func _braise(id: String, pos: Vector3) -> void:
	if Quetes.ramasse(id):
		return
	var h := RandomNumberGenerator.new()
	h.seed = hash(id)
	var grappe := Mine.cristaux(self, pos, h, Color(1.0, 0.45, 0.15), 3, 0.4, true)
	var ref := {}
	ref.lieu = _lieu_discret("Braise vive", PackedStringArray(), pos, "E : ramasser", func():
		await Quetes.ramasser(self, id, "braise_vive", 1, "Une braise qui palpite comme un cœur. Elle ne brûle pas la main qui la prend.")
		grappe.queue_free()
		ref.lieu.queue_free(), 1.4, 0.8)


func _fouiller() -> void:
	Partie.drapeaux["bureau_fouille"] = true
	Partie.ajouter_objet("rapport_bastien")
	await _dire("Bureau du capitaine", [
		"Sous les ordres de route, une liasse de rapports, tenue par une ficelle.",
		"« Trois Appelés du hameau de Souchebrune. Le grand est prudent, la fille est en colère, le petit lit l'écriture ancienne. » Signé : B.",
		"Plus bas, un rapport plus vieux : « Le chemin des Racines passe par le Bois de Cendre. Pas de garde l'hiver. » Signé : B.",
		"Tu connais cette écriture. Tu l'as vue sur chaque étiquette de la charrette de Bastien.",
		"Reçu : Rapport signé « B. ».",
	])
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()
