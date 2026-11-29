extends "res://scripts/monde/zone_base.gd"
## Étage 7 · Les Enclos : les dompteurs de la Légate y gardent les bêtes du sommet, un collier de
## fer au cou. Ouvrir trois colliers, c'est rendre aux Faîtiers leurs bêtes, et peut-être leur courage.

const Quetes := preload("res://scripts/systeme/quetes.gd")
const QG := "res://scenes/zones/faite_qg.tscn"
const ENCLOS := [
	[Vector3(-14.0, 0.0, 10.0), "cerf_elaphe", "collier_1", "Un cerf maigre, la tête basse. Le collier lui a usé le poil jusqu'à la peau."],
	[Vector3(20.0, 0.0, 6.0), "loup_gris", "collier_2", "Une louve grise, couchée contre la barrière. Elle ne grogne même plus."],
	[Vector3(-12.0, 0.0, -20.0), "bouc", "collier_3", "Un vieux bouc aux cornes cassées. Il te regarde ouvrir le collier sans bouger."],
]


func _init() -> void:
	couleur_sol = Color(0.46, 0.52, 0.31)
	vie = {"herbes": 340, "fleurs": 60, "plantes": 16, "papillons": 5, "lucioles": 2, "betes": 1, "oiseaux": 4,
		"couleur_herbe": Color(0.50, 0.58, 0.30),
		"faune_sol": [["bouc", "neutre", 22, 23]],
		"faune_air": [["milan_noir", "neutre", 22, 23]]}
	points_arrivee["depart"] = Vector3(8.0, 1.0, 26.0)
	points_arrivee["depuis_village"] = Vector3(8.0, 1.0, 26.0)
	points_arrivee["depuis_qg"] = Vector3(-26.0, 1.0, -6.0)


func _construire_decor() -> void:
	var roche_mat := _materiau(Color(0.64, 0.62, 0.56))
	var tronc_mat := _materiau(Color(0.42, 0.34, 0.24))
	var feuille_mat := _materiau(Color(0.44, 0.58, 0.30))
	var h := RandomNumberGenerator.new()
	h.seed = 7702
	_ajouter_bande(Vector3(8.0, 0.0, 12.0), Vector2(3.0, 34.0), Color(0.60, 0.54, 0.40))
	_ajouter_bande(Vector3(-8.0, 0.0, -6.0), Vector2(36.0, 3.0), Color(0.60, 0.54, 0.40))
	for e in ENCLOS:
		_enclos(e[0], e[1], e[2], e[3])
	_batiment("ecurie", Vector3(20.0, 0.0, -16.0), PI, Color(0.50, 0.40, 0.30))
	_batiment("tente", Vector3(-2.0, 0.0, -14.0), 0.3, Color(0.55, 0.30, 0.28))
	_batiment("tente", Vector3(2.5, 0.0, -15.0), -0.2, Color(0.55, 0.30, 0.28))
	for k in 30:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 4.0) or p.distance_to(Vector3(20.0, 0.0, -16.0)) < 7.0 or p.distance_to(Vector3(0.0, 0.0, -14.5)) < 6.0 \
				or ENCLOS.any(func(e): return p.distance_to(e[0]) < 8.0):
			continue
		if k % 3 == 0:
			_ajouter_arbre(p, h.randf_range(0.8, 1.2), tronc_mat, feuille_mat)
		else:
			_ajouter_roche(p, h.randf_range(0.6, 1.2), roche_mat)
	_feu_de_camp(Vector3(0.0, 0.0, -10.0))
	_ajouter_ennemi("enclos_dompteurs", Vector3(8.0, 0.0, 0.0), "dompteurs_faite")
	_ajouter_pnj("Dompteur repenti", PackedStringArray([
		"Moi, je suis d'Ostrade. Là-bas, les bêtes sont mortes avec la terre. Ici, on m'a dit : fais-les obéir, et il y aura de la viande pour tout le monde.",
		"Elles n'obéissent pas. Elles se laissent mourir. Tu sais ce que ça fait, de regarder une bête se laisser mourir ?",
	]), Vector3(14.0, 0.0, -12.0), Color(0.55, 0.30, 0.28), 1.0, Personnages.apparence_combattant("dompteur_imperial"))
	_gravure("enclos", Vector3(10.5, 0.0, -9.0), -PI / 2.0)
	_coffre("enclos", Vector3(26.0, 0.0, 26.0), {"pano_fourrure_corps": 1, "rite_purification": 1, "grand_baume": 3, "remede": 2, "eclats": 300}, -PI * 0.75)
	_ajouter_passage(Vector3(-28.5, 1.0, -6.0), Vector3(2.0, 2.0, 4.0), QG, "depuis_enclos", "Quartier de la Légate")
	# Le passage caché de l'étage (fragment de sceau ou créature éveillée à l'élément).
	_passage_cache("etage_7", Vector3(20.0, 0.0, 20.0), "faune", {"animal": "loup_gris", "niveau": 25}, "dehors_7_graine")


## Un enclos : quatre barrières, une auge, et une bête au collier (tant que le collier n'est pas ouvert).
func _enclos(centre: Vector3, animal: String, id: String, texte: String) -> void:
	for k in 3:
		_poser("barriere", centre + Vector3(-3.0 + k * 3.0, 0.0, -4.0), 0.0)
		_poser("barriere", centre + Vector3(-3.0 + k * 3.0, 0.0, 4.0), 0.0)
	_poser("barriere", centre + Vector3(-4.5, 0.0, -1.5), PI / 2.0)
	_poser("barriere", centre + Vector3(-4.5, 0.0, 1.5), PI / 2.0)
	_poser("barriere", centre + Vector3(4.5, 0.0, 1.5), PI / 2.0)
	_poser("foin", centre + Vector3(2.5, 0.0, -2.5), 0.4)
	if Quetes.ramasse(id):
		_ajouter_lieu("Enclos vide", PackedStringArray(["La barrière est ouverte. Des traces de sabots partent vers le village."]), centre, "E : regarder", Callable(), 1.6)
		return
	var bete: Node3D = Modeles.instancier(animal, 22)
	if bete:
		bete.position = centre
		bete.rotation.y = 0.8
		add_child(bete)
		Modeles.jouer(bete, "Idle")
	var ref := {}
	ref.lieu = _lieu_discret("Bête au collier", PackedStringArray(), centre + Vector3(1.0, 0.0, 1.0), "E : ouvrir le collier", func():
		await Quetes.ramasser(self, id, "collier_brise", 1, texte + " Le collier s'ouvre avec un bruit sec. La bête se relève, et s'en va vers le village.")
		ref.lieu.queue_free()
		if bete:
			var tw := create_tween()
			tw.tween_property(bete, "position", bete.position + Vector3(10.0, 0.0, 22.0), 4.0)
			tw.tween_callback(bete.queue_free), 1.8, 1.6)
