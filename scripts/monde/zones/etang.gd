extends "res://scripts/monde/zone_base.gd"
## Zone de chasse facultative : l'Étang aux rainettes, au sud du hameau.
## Un étang entouré de roseaux, dans la brume. Rainettes et hérons. L'eau qui suinte
## du plafond annonce l'étage 2, les Bassins.

const HAMEAU := "res://scenes/zones/souchebrune.tscn"
const CLAIRIERE := "res://scenes/zones/clairiere.tscn"
const Quetes := preload("res://scripts/systeme/quetes.gd")
## L'étang : centre et rayons (ellipse).
const EAU := Vector3(2.0, 0.0, 6.0)
const RAYON_EAU := Vector2(11.0, 8.0)


func _init() -> void:
	couleur_sol = Color(0.34, 0.47, 0.32)
	vie = {"herbes": 520, "fleurs": 60, "plantes": 50, "papillons": 4, "lucioles": 10, "betes": 4, "oiseaux": 2,
		"couleur_herbe": Color(0.34, 0.50, 0.30),
		"faune_sol": [["rainette", "proie", 4, 7], ["rainette", "proie", 4, 7], ["rainette", "proie", 4, 7],
			["ecureuil_roux", "proie", 2, 4]],
		"faune_air": [["heron_cendre", "neutre", 4, 6]]}
	points_arrivee["depart"] = Vector3(8.0, 1.0, -24.0)
	points_arrivee["depuis_hameau"] = Vector3(8.0, 1.0, -24.0)
	points_arrivee["depuis_clairiere"] = Vector3(-24.0, 1.0, 0.0)


func _construire_decor() -> void:
	var tronc_mat := _materiau(Color(0.36, 0.28, 0.22))
	var feuille_mat := _materiau(Color(0.22, 0.40, 0.30))
	var roche_mat := _materiau(Color(0.48, 0.50, 0.52))

	_etang()
	_ajouter_bande(Vector3(8.0, 0.0, -22.0), Vector2(2.5, 16.0), Color(0.54, 0.46, 0.34))

	var hasard := RandomNumberGenerator.new()
	hasard.seed = 909
	# Saules et aulnes autour de l'eau, sans fermer la rive.
	for i in 48:
		var pos := Vector3(hasard.randf_range(-27.0, 27.0), 0.0, hasard.randf_range(-27.0, 27.0))
		if _dans_eau(pos, 5.0) or (absf(pos.x - 8.0) < 3.5 and pos.z < -10.0) or (absf(pos.z) < 3.5 and pos.x < -12.0):
			continue
		_ajouter_arbre(pos, hasard.randf_range(0.8, 1.4), tronc_mat, feuille_mat)
	# Roseaux en touffes, sur la rive.
	for i in 46:
		var a := hasard.randf() * TAU
		var r := hasard.randf_range(1.0, 1.25)
		var p := EAU + Vector3(cos(a) * RAYON_EAU.x * r, 0.0, sin(a) * RAYON_EAU.y * r)
		_roseaux(p, hasard)
	# Pierres plates du gué et rochers.
	for p in [Vector3(-12.0, 0.0, -4.0), Vector3(14.0, 0.0, 12.0), Vector3(-6.0, 0.0, 17.0)]:
		_ajouter_roche(p, 0.8, roche_mat)
	_poser("fougere", Vector3(-9.0, 0.0, -6.0), 0.4)
	_poser("champignons", Vector3(12.0, 0.0, -5.0), 0.0)

	# L'eau qui suinte du plafond : de fins filets lumineux qui tombent dans l'étang.
	for k in 3:
		_filet(EAU + Vector3(-4.0 + k * 4.5, 0.0, -1.0 + k * 1.5))
	_ajouter_lieu("Filet d'eau", PackedStringArray([
		"L'eau tombe de très haut, du plafond de l'étage. Elle est tiède, et sent la pierre mouillée.",
		"Au-dessus, quelque part, il y a d'autres eaux. Beaucoup d'autres.",
	]), EAU + Vector3(-RAYON_EAU.x - 1.2, 0.0, -1.0), "E : regarder", Callable(), 1.6)

	# Le nénuphar d'aube, au bord nord de l'étang : il luit faiblement (Maëlle le cherche).
	if not Quetes.ramasse("etang_nenuphar"):
		var fleur := _nenuphar(EAU + Vector3(-1.0, 0.0, -RAYON_EAU.y + 0.5))
		var ref := {}
		ref.lieu = _ajouter_lieu("Nénuphar d'aube", PackedStringArray(), EAU + Vector3(-1.0, 0.0, -RAYON_EAU.y + 0.5), "E : cueillir", func():
			await Quetes.ramasser(self, "etang_nenuphar", "nenuphar_aube", 1, "Une fleur d'eau pâle, à portée de main. Elle luit doucement entre tes doigts.")
			fleur.queue_free()
			ref.lieu.queue_free(), 1.2)

	# Secrets : une pierre gravée à l'ouest, un coffre dans les roseaux de la rive est.
	_gravure("etang", Vector3(-15.0, 0.0, -9.0), -0.5)
	_coffre("etang", Vector3(17.5, 0.0, 13.5), {"epee_bucheronne": 1, "remede": 2}, -PI * 0.7)

	_ajouter_passage(Vector3(8.0, 1.0, -28.5), Vector3(4.0, 2.0, 2.0), HAMEAU, "depuis_etang", "Hameau de Souchebrune")
	_ajouter_passage(Vector3(-28.5, 1.0, 0.0), Vector3(2.0, 2.0, 4.0), CLAIRIERE, "depuis_etang", "Clairière des cerfs")


func _dans_eau(p: Vector3, marge := 0.0) -> bool:
	var d := Vector2((p.x - EAU.x) / (RAYON_EAU.x + marge), (p.z - EAU.z) / (RAYON_EAU.y + marge))
	return d.length() < 1.0


func _etang() -> void:
	var eau := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = 1.0
	disque.bottom_radius = 1.0
	disque.height = 0.02
	disque.radial_segments = 48
	var mat := StandardMaterial3D.new()
	# Eau sombre et calme : elle reflète peu le ciel, on devine le fond vaseux.
	mat.albedo_color = Color(0.10, 0.24, 0.27, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.35
	mat.metallic_specular = 0.35
	disque.material = mat
	eau.mesh = disque
	eau.scale = Vector3(RAYON_EAU.x, 1.0, RAYON_EAU.y)
	eau.position = EAU + Vector3(0.0, 0.03, 0.0)
	add_child(eau)
	# On n'entre pas dans l'eau : un bord invisible en ellipse.
	var bord := StaticBody3D.new()
	for i in 32:
		var a := TAU * i / 32.0
		var col := CollisionShape3D.new()
		var c := CylinderShape3D.new()
		c.radius = 1.6
		c.height = 2.0
		col.shape = c
		col.position = EAU + Vector3(cos(a) * (RAYON_EAU.x - 1.2), 1.0, sin(a) * (RAYON_EAU.y - 1.2))
		bord.add_child(col)
	var centre := CollisionShape3D.new()
	var bc := CylinderShape3D.new()
	bc.radius = RAYON_EAU.y - 1.0
	bc.height = 2.0
	centre.shape = bc
	centre.position = EAU + Vector3(0.0, 1.0, 0.0)
	centre.scale = Vector3(RAYON_EAU.x / RAYON_EAU.y, 1.0, 1.0)
	bord.add_child(centre)
	add_child(bord)
	_marquer_bati(EAU, RAYON_EAU * 2.0, Color(0.22, 0.44, 0.50), true)


func _roseaux(p: Vector3, h: RandomNumberGenerator) -> void:
	var mat := _materiau(Color(0.44, 0.52, 0.28), false)
	var brun := _materiau(Color(0.36, 0.24, 0.15), false)
	for k in 4:
		var tige := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.012
		c.bottom_radius = 0.025
		c.height = h.randf_range(0.9, 1.5)
		c.radial_segments = 4
		c.material = mat
		tige.mesh = c
		tige.position = p + Vector3(h.randf_range(-0.3, 0.3), c.height / 2.0, h.randf_range(-0.3, 0.3))
		tige.rotation = Vector3(h.randf_range(-0.12, 0.12), 0.0, h.randf_range(-0.12, 0.12))
		add_child(tige)
		if k % 2 == 0:
			var epi := MeshInstance3D.new()
			var e := CapsuleMesh.new()
			e.radius = 0.035
			e.height = 0.22
			e.radial_segments = 6
			e.rings = 2
			e.material = brun
			epi.mesh = e
			epi.position = Vector3(0.0, c.height / 2.0 - 0.05, 0.0)
			tige.add_child(epi)


func _filet(p: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.85, 0.95, 0.45)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.45, 0.70, 0.85)
	mat.emission_energy_multiplier = 0.8
	var f := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.03
	c.bottom_radius = 0.06
	c.height = 40.0
	c.radial_segments = 6
	c.material = mat
	f.mesh = c
	f.position = p + Vector3(0.0, 20.0, 0.0)
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(f)


func _nenuphar(p: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = p + Vector3(0.0, 0.05, 0.0)
	var feuille := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = 0.45
	d.bottom_radius = 0.45
	d.height = 0.02
	d.material = _materiau(Color(0.24, 0.46, 0.28), false)
	feuille.mesh = d
	n.add_child(feuille)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.96, 0.90, 0.80)
	mat.emission_enabled = true
	mat.emission = Color(0.95, 0.85, 0.65)
	mat.emission_energy_multiplier = 1.6
	for k in 6:
		var petale := MeshInstance3D.new()
		var b := PrismMesh.new()
		b.size = Vector3(0.12, 0.22, 0.05)
		b.material = mat
		petale.mesh = b
		var a := TAU * k / 6.0
		petale.position = Vector3(cos(a) * 0.08, 0.12, sin(a) * 0.08)
		petale.rotation = Vector3(sin(a) * 0.5, 0.0, -cos(a) * 0.5)
		n.add_child(petale)
	var lumiere := OmniLight3D.new()
	lumiere.light_color = Color(0.95, 0.85, 0.65)
	lumiere.light_energy = 0.8
	lumiere.omni_range = 2.5
	lumiere.position.y = 0.4
	n.add_child(lumiere)
	add_child(n)
	return n

