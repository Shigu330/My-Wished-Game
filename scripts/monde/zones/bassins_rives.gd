extends "res://scripts/monde/zone_base.gd"
## Étage 2 · Les Rives du Bas : on sort de l'escalier de la Montée au bord des eaux basses.
## Mares et roseaux, loutres et rainettes, une patrouille d'éclaireurs. Les nasses perdues
## d'Ysé dérivent ici. Au nord, le chemin monte vers Mareuil, le village des Mareux.

const Eau := preload("res://scripts/monde/eau.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const MAREUIL := "res://scenes/zones/mareuil.tscn"
## Le haut de l'escalier qui vient de la Montée (étage 1).
const ESCALIER := Vector3(-12.0, 0.0, 6.0)
const MARE_A := Vector3(8.0, 0.0, 14.0)
const RAYONS_A := Vector2(10.0, 6.5)
const MARE_B := Vector3(15.0, 0.0, -11.0)
const RAYONS_B := Vector2(8.0, 5.5)
## Les trois nasses d'Ysé : [id de ramassage, position].
const NASSES := [["rives_nasse_1", Vector3(17.6, 0.0, 15.5)], ["rives_nasse_2", Vector3(-3.0, 0.0, -20.0)], ["rives_nasse_3", Vector3(21.5, 0.0, -10.5)]]


func _init() -> void:
	couleur_sol = Color(0.36, 0.48, 0.35)
	vie = {"herbes": 420, "fleurs": 50, "plantes": 40, "papillons": 3, "lucioles": 8, "betes": 4, "oiseaux": 2,
		"couleur_herbe": Color(0.36, 0.52, 0.34),
		"faune_sol": [["loutre", "proie", 6, 8], ["loutre", "proie", 6, 8], ["rainette", "proie", 6, 7], ["anguille_electrique", "neutre", 7, 8]],
		"faune_air": [["heron_cendre", "neutre", 7, 8], ["martinet_noir", "proie", 6, 7]]}
	points_arrivee["depart"] = ESCALIER + Vector3(3.0, 1.0, 0.0)
	points_arrivee["escalier"] = ESCALIER + Vector3(3.0, 1.0, 0.0)
	points_arrivee["depuis_mareuil"] = Vector3(10.0, 1.0, -26.0)


func _construire_decor() -> void:
	var tronc_mat := _materiau(Color(0.38, 0.30, 0.24))
	var feuille_mat := _materiau(Color(0.26, 0.46, 0.38))
	var roche_mat := _materiau(Color(0.50, 0.53, 0.55))
	var h := RandomNumberGenerator.new()
	h.seed = 2201

	# Deux mares : un ponton traverse la première, un autre s'avance dans la seconde.
	Eau.mare(self, MARE_A, RAYONS_A, [{"a": MARE_A + Vector3(-RAYONS_A.x - 1.0, 0.0, 0.0), "b": MARE_A + Vector3(RAYONS_A.x + 1.0, 0.0, 0.0), "l": 2.2}])
	Eau.ponton(self, MARE_A + Vector3(-RAYONS_A.x - 1.0, 0.0, 0.0), MARE_A + Vector3(RAYONS_A.x + 1.0, 0.0, 0.0))
	Eau.mare(self, MARE_B, RAYONS_B, [{"a": MARE_B + Vector3(RAYONS_B.x + 1.0, 0.0, 0.5), "b": Vector3(21.5, 0.0, -10.5), "l": 2.0}])
	Eau.ponton(self, MARE_B + Vector3(RAYONS_B.x + 1.0, 0.0, 0.5), Vector3(21.5, 0.0, -10.5), 2.0)
	# Une flaque au pied de l'escalier : l'eau goutte du plafond.
	Eau.mare(self, Vector3(-20.0, 0.0, -14.0), Vector2(4.5, 3.5))
	Eau.cascade(self, Vector3(-20.0, 0.0, -14.0), 0.6, 30.0)

	# Le chemin : de l'escalier vers le nord, jusqu'à Mareuil.
	_ajouter_bande(Vector3(-2.0, 0.0, 6.0), Vector2(18.0, 3.0), Color(0.55, 0.50, 0.40))
	_ajouter_bande(Vector3(6.0, 0.0, -4.0), Vector2(3.0, 18.0), Color(0.55, 0.50, 0.40))
	_ajouter_bande(Vector3(8.0, 0.0, -20.0), Vector2(3.0, 18.0), Color(0.55, 0.50, 0.40))

	_escalier_arrivee()
	_cristal_palier(ESCALIER + Vector3(4.0, 0.0, -3.5))

	# Roseaux autour des mares, saules et rochers ailleurs.
	for k in 34:
		var a := h.randf() * TAU
		var r := h.randf_range(1.02, 1.2)
		Eau.roseaux(self, MARE_A + Vector3(cos(a) * RAYONS_A.x * r, 0.0, sin(a) * RAYONS_A.y * r), h)
	for k in 24:
		var a := h.randf() * TAU
		var r := h.randf_range(1.02, 1.2)
		Eau.roseaux(self, MARE_B + Vector3(cos(a) * RAYONS_B.x * r, 0.0, sin(a) * RAYONS_B.y * r), h)
	for i in 40:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if _dans_mare(p, 3.0) or sur_chemin(p, 2.5) or pres_du_coeur(p, 4.0) or p.distance_to(ESCALIER) < 6.0:
			continue
		_ajouter_arbre(p, h.randf_range(0.8, 1.3), tronc_mat, feuille_mat)
	for p in [Vector3(-8.0, 0.0, 20.0), Vector3(24.0, 0.0, 4.0), Vector3(-24.0, 0.0, 10.0), Vector3(2.0, 0.0, -14.0)]:
		_ajouter_roche(p, 0.9, roche_mat)
	_poser("fougere", Vector3(-6.0, 0.0, 16.0), 0.3)
	_poser("champignons", Vector3(22.0, 0.0, 22.0), 0.0)

	# Tiphaine, une petite pêcheuse : elle prend les héros pour des revenants des Abysses.
	_ajouter_pnj("Tiphaine, petite pêcheuse", PackedStringArray([
		"Ah ! Un revenant ! Tu… tu es sorti du trou de pierre, je t'ai vu !",
		"Grand-mère dit que tout ce qui monte d'en bas vient des Abysses. Que ça a froid, et que ça veut prendre notre place.",
		"… Tu as l'air d'avoir chaud, toi. Et tu as une ombre.",
		"Le village est au nord, après les mares. Mais fais attention : les hommes à l'aigle rôdent sur le chemin.",
	]), ESCALIER + Vector3(7.0, 0.0, -3.0), Color(0.55, 0.65, 0.80), 1.5, "pnj_yse")

	_feu_de_camp(ESCALIER + Vector3(4.0, 0.0, 5.0))

	# Les nasses d'Ysé, échouées dans les roseaux.
	for n in NASSES:
		_nasse(str(n[0]), n[1])

	# Les éclaireurs de l'Empire patrouillent le chemin (plus nombreux si Dabrel a été livré à son loup).
	var groupe := "eclaireurs_bassins_alerte" if str(Partie.drapeaux.get("sort_dabrel", "")) == "livre" else "eclaireurs_bassins"
	_ajouter_ennemi("rives_eclaireurs", Vector3(1.5, 0.0, -6.0), groupe)
	_ajouter_ennemi("rives_eclaireurs_2", Vector3(10.0, 0.0, -24.0), "eclaireurs_bassins")

	# Au sud-ouest, une loutre éveillée par les brumes garde la berge.
	_elite("rives_eveille", Vector3(-20.0, 0.0, 22.0), "eveille_rives", {"pano_maree_bouclier": 1, "anneau_maree": 1, "grand_baume": 1, "eclats": 110})

	# Secrets : une pierre gravée près de la flaque, un coffre dans le coin sud-est.
	_gravure("rives", Vector3(-24.0, 0.0, -9.0), 0.4)
	_coffre("rives", Vector3(25.0, 0.0, 25.0), {"harpon_ancien": 1, "parchemin_soins": 1, "grand_baume": 1}, -PI * 0.75)

	_ajouter_passage(Vector3(10.0, 1.0, -28.5), Vector3(4.0, 2.0, 2.0), MAREUIL, "depuis_rives", "Mareuil")


func _dans_mare(p: Vector3, marge := 0.0) -> bool:
	for m in [[MARE_A, RAYONS_A], [MARE_B, RAYONS_B]]:
		var c: Vector3 = m[0]
		var r: Vector2 = m[1]
		if Vector2((p.x - c.x) / (r.x + marge), (p.z - c.z) / (r.y + marge)).length() < 1.0:
			return true
	return false


## Le haut de l'escalier de la Montée : une fosse de pierre dont les marches descendent vers l'étage 1.
func _escalier_arrivee() -> void:
	var pierre := _materiau(Color(0.34, 0.34, 0.33))
	var mousse := _materiau(Color(0.24, 0.36, 0.22))
	var corps := StaticBody3D.new()
	corps.position = ESCALIER
	add_child(corps)
	# Murets autour de l'ouverture (ouverte à l'est, côté chemin).
	for m in [[Vector3(0.0, 0.5, -2.2), Vector3(5.0, 1.0, 0.6)], [Vector3(0.0, 0.5, 2.2), Vector3(5.0, 1.0, 0.6)], [Vector3(-2.5, 0.5, 0.0), Vector3(0.6, 1.0, 5.0)]]:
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
	# Les marches qui s'enfoncent (décor sombre) et un rai de lumière qui monte d'en bas.
	for k in 5:
		var marche := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.7, 0.1, 3.6)
		b.material = pierre if k % 2 == 0 else mousse
		marche.mesh = b
		marche.position = Vector3(-1.8 + k * 0.7, 0.02 + (4 - k) * 0.01, 0.0)
		corps.add_child(marche)
	var fond := MeshInstance3D.new()
	var bf := BoxMesh.new()
	bf.size = Vector3(3.6, 0.02, 3.6)
	var noir := StandardMaterial3D.new()
	noir.albedo_color = Color(0.03, 0.04, 0.05)
	bf.material = noir
	fond.mesh = bf
	fond.position = Vector3(-0.6, 0.01, 0.0)
	corps.add_child(fond)
	_marquer_bati(ESCALIER, Vector2(5.0, 5.0), Color(0.45, 0.45, 0.42))
	_ajouter_lieu("Escalier de la Montée", PackedStringArray([
		"Les marches descendent dans le noir, vers la Montée et la Mère-Racine.",
		"En bas, il y a Souchebrune. Ici, l'air sent l'eau et la vase.",
	]), ESCALIER + Vector3(1.5, 0.0, 2.8), "E : regarder", Callable(), 1.4)


## Une nasse d'osier échouée dans les roseaux (quête d'Ysé).
func _nasse(id: String, pos: Vector3) -> void:
	if Quetes.ramasse(id):
		return
	var osier := _materiau(Color(0.62, 0.50, 0.30))
	var n := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.18
	c.bottom_radius = 0.32
	c.height = 0.7
	c.material = osier
	n.mesh = c
	n.position = pos + Vector3(0.0, 0.3, 0.0)
	n.rotation.z = PI / 2.2
	add_child(n)
	var ref := {}
	ref.lieu = _lieu_discret("Nasse d'osier", PackedStringArray(), pos, "E : ramasser", func():
		await Quetes.ramasser(self, id, "nasse_mareux", 1, "Une nasse d'osier, marquée de trois vagues. Elle est vide, mais intacte.")
		n.queue_free()
		ref.lieu.queue_free(), 1.4, 0.9)
