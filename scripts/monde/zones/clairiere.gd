extends "res://scripts/monde/zone_base.gd"
## Zone de chasse facultative : la Clairière des cerfs, au sud du Bois de Cendre.
## Un grand pré fleuri ceint d'arbres, où paissent les cerfs. Aucun passage obligé :
## on y vient pour chasser, apprivoiser, et trouver les cerfs sylvestres (forme Flore).

const BOIS := "res://scenes/test/scene_test.tscn"
const ETANG := "res://scenes/zones/etang.tscn"
## Le centre du pré, dégagé.
const PRE := Vector3(0.0, 0.0, 2.0)
const CerfBlanc := preload("res://scripts/monde/cerf_blanc.gd")
## Les coins du pré où le cerf blanc se réfugie quand il voit quelqu'un.
const REFUGES_CERF := [Vector3(-8.0, 0.0, -4.0), Vector3(9.0, 0.0, -6.0), Vector3(8.0, 0.0, 10.0), Vector3(-9.0, 0.0, 9.0)]


func _init() -> void:
	couleur_sol = Color(0.40, 0.54, 0.30)
	vie = {"herbes": 640, "fleurs": 150, "plantes": 30, "papillons": 8, "betes": 5, "oiseaux": 2,
		"couleur_herbe": Color(0.40, 0.56, 0.28),
		"faune_sol": [["cerf_elaphe", "proie", 4, 6], ["cerf_elaphe", "proie", 4, 6], ["cerf_elaphe", "proie", 4, 6],
			["sanglier", "predateur", 3, 5], ["ecureuil_roux", "proie", 3, 4]],
		"faune_air": [["chouette_effraie", "neutre", 3, 6], ["martinet_noir", "proie", 3, 4]]}
	points_arrivee["depart"] = Vector3(0.0, 1.0, -24.0)
	points_arrivee["depuis_bois"] = Vector3(0.0, 1.0, -24.0)
	points_arrivee["depuis_etang"] = Vector3(24.0, 1.0, 0.0)


func _construire_decor() -> void:
	var tronc_mat := _materiau(Color(0.40, 0.29, 0.21))
	var feuille_mat := _materiau(Color(0.24, 0.44, 0.26))
	var roche_mat := _materiau(Color(0.55, 0.55, 0.57))

	# Un sentier à peine marqué descend du bois jusqu'au pré.
	# Il part du bord nord (P-229 : il s'arrêtait 2 m avant, et la sente du bois ne le rejoignait pas).
	_ajouter_bande(Vector3(0.0, 0.0, -19.0), Vector2(2.5, 22.0), Color(0.55, 0.47, 0.33))

	# Une couronne d'arbres autour du pré, plus dense vers les bords.
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 707
	for i in 70:
		var pos := Vector3(hasard.randf_range(-27.0, 27.0), 0.0, hasard.randf_range(-27.0, 27.0))
		var d := Vector2(pos.x - PRE.x, (pos.z - PRE.z) * 1.2).length()
		if d < 15.0 or (absf(pos.x) < 3.0 and pos.z < -6.0) or (absf(pos.z) < 3.5 and pos.x > 12.0):
			continue  # pré, sentier du bois et sortie vers l'étang dégagés
		_ajouter_arbre(pos, hasard.randf_range(0.9, 1.6), tronc_mat, feuille_mat)
	# Quelques rochers moussus dans l'herbe haute.
	for p in [Vector3(-8.0, 0.0, 6.0), Vector3(7.0, 0.0, 9.0), Vector3(-3.0, 0.0, -6.0), Vector3(10.0, 0.0, -3.0)]:
		_ajouter_roche(p, 0.7 + absf(p.x) * 0.03, roche_mat)
	# Un vieux tronc couché et des souches : les cerfs y frottent leurs bois.
	_poser("rondin", Vector3(-5.0, 0.0, 10.0), 0.6)
	_poser("champignons", Vector3(-4.0, 0.0, 10.8), 0.0)
	_poser("buisson", Vector3(5.0, 0.0, 12.0), 1.1)
	_poser("fougere", Vector3(-10.0, 0.0, -2.0), 0.0)
	_poser("fougere", Vector3(11.0, 0.0, 5.0), 2.0)

	# Une stèle des bâtisseurs, au milieu du pré : un indice, pas une explication.
	_objet_a_lire("stele", PRE + Vector3(0.0, 0.0, 4.0))
	_ajouter_lieu("Stèle moussue", PackedStringArray([
		"Une pierre dressée, couverte de mousse. Des runes de cristal y dessinent un cerf aux bois feuillus.",
		"Dessous, gravé plus petit : « Celui qui porte la forêt sur sa tête guérit ce qu'il touche. »",
		"Griffé dans la mousse, d'une main plus récente : « Le blanc ne voit pas derrière lui. »",
	]), PRE + Vector3(0.0, 0.0, 5.2), "E : lire", Callable(), 1.6)

	# Secrets : une gravure au bord du pré, un coffre caché dans le coin sud-ouest, derrière les rochers.
	_gravure("clairiere", Vector3(-9.0, 0.0, -6.0), 0.6)
	_coffre("clairiere", Vector3(-24.5, 0.0, 24.0), {"pano_ecorce_corps": 1, "manteau_veilleur": 1, "baume": 2}, PI * 0.75)
	_poser("rocher", Vector3(-21.5, 0.0, 22.5), 0.4, {}, true)
	_poser("rocher", Vector3(-23.0, 0.0, 20.8), 1.7, {}, true)

	# Le cerf blanc : on ne l'approche que dans son dos.
	if not Partie.drapeaux.get("cerf_blanc", false):
		var cerf := CerfBlanc.new()
		cerf.zone = self
		cerf.points = REFUGES_CERF
		add_child(cerf)

	# Au nord-ouest, sous les arbres, le cerf sylvestre garde son coin d'ombre.
	_elite("clairiere_eveille", Vector3(-15.0, 0.0, -13.0), "eveille_clairiere", {"pano_ecorce_tete": 1, "ramure_sylvestre": 1, "baume": 1, "eclats": 70})

	_ajouter_passage(Vector3(0.0, 1.0, -28.5), Vector3(4.0, 2.0, 2.0), BOIS, "depuis_clairiere", "Bois de Cendre")
	_ajouter_passage(Vector3(28.5, 1.0, 0.0), Vector3(2.0, 2.0, 4.0), ETANG, "depuis_clairiere", "Étang aux rainettes")
	# Le passage caché de l'étage (fragment de sceau ou créature éveillée à l'élément).
	_passage_cache("etage_1", Vector3(-20.0, 0.0, -20.0), "flore", {"animal": "hermine", "niveau": 7}, "dehors_1_carte_marchand")


## Le héros a touché le cerf blanc sans être vu.
func cerf_blanc_approche(cerf: Node3D) -> void:
	heros.bloque = true
	Partie.drapeaux["cerf_blanc"] = true
	Partie.ajouter_objet("ramure_blanche", 1)
	Journal.info("Cerf blanc approché.")
	await _dire("Le cerf blanc", [
		"Le cerf blanc ne bouge plus. Il tourne la tête, lentement, et te regarde sans peur.",
		"Il pose son museau contre ta main. Son souffle est tiède. Puis il secoue la tête, et quelque chose tombe dans l'herbe.",
		"Reçu : Ramure blanche × 1.",
	])
	heros.bloque = false
	cerf.s_en_aller()

