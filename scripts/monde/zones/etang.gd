extends "res://scripts/monde/zone_base.gd"
## Zone de chasse facultative : l'Étang aux rainettes, au sud du hameau.
## Un étang entouré de roseaux, dans la brume. Rainettes et hérons. L'eau qui suinte
## du plafond annonce l'étage 2, les Bassins.

const Eau := preload("res://scripts/monde/eau.gd")
const HAMEAU := "res://scenes/zones/souchebrune.tscn"
const CLAIRIERE := "res://scenes/zones/clairiere.tscn"
const Quetes := preload("res://scripts/systeme/quetes.gd")
## L'étang : centre et rayons (ellipse).
const EAU := Vector3(2.0, 0.0, 6.0)
const RAYON_EAU := Vector2(11.0, 8.0)
## Le gué : trois pierres plates, de la rive nord à l'îlot du vieux saule (au centre de l'étang).
const ILOT := 2.6
## Le nénuphar d'aube, au bord nord (é19, 05/12 : 0,4 m plus à l'ouest pour ne plus passer sous la 1re pierre du gué).
const NENUPHAR_AUBE := EAU + Vector3(-1.4, 0.0, -RAYON_EAU.y + 0.5)
const GUE := [Vector3(2.0, 0.0, -0.9), Vector3(2.0, 0.0, 1.1), Vector3(2.0, 0.0, 3.0)]
## Les pierres emportées par la crue, sur les rives.
const PIERRES := [Vector3(21.0, 0.0, -5.5), Vector3(-17.5, 0.0, 17.0), Vector3(-2.5, 0.0, 21.5)]


## Place du coffre de la rive, loin de la Racine creuse (SUIVI P-66 : il était pris dans ses racines) ; les arbres tirés au hasard l'évitent.
const COFFRE := Vector3(16.5, 0.0, 10.0)
## Vieux moulin à eau, sur la rive sud-ouest, sa roue côté étang.
const MOULIN := Vector3(-9.3, 0.0, 14.2)
const MOULIN_ANGLE := 0.63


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
		# Pas d'arbre sur le coffre ni devant lui.
		if pos.distance_to(COFFRE) < 3.0 or pos.distance_to(MOULIN) < 6.0:
			continue
		_ajouter_arbre(pos, hasard.randf_range(0.8, 1.4), tronc_mat, feuille_mat)
	# Roseaux en touffes, sur la rive.
	for i in 46:
		var a := hasard.randf() * TAU
		var r := hasard.randf_range(1.0, 1.25)
		var p := EAU + Vector3(cos(a) * RAYON_EAU.x * r, 0.0, sin(a) * RAYON_EAU.y * r)
		if p.distance_to(MOULIN) < 4.0:
			continue
		_roseaux(p, hasard)
	# Pierres plates du gué et rochers.
	for p in [Vector3(-12.0, 0.0, -4.0), Vector3(14.0, 0.0, 12.0), Vector3(-6.0, 0.0, 17.0)]:
		_ajouter_roche(p, 0.8, roche_mat)
	_batiment("moulin", MOULIN, MOULIN_ANGLE, Color(0.40, 0.36, 0.30))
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
	# Son nom flottant reste après la cueillette : « Nénuphar d'aube (pris) » (P-171).
	_nom_recoltable("etang_nenuphar", "nenuphar_aube", NENUPHAR_AUBE, 1.0)
	if not Quetes.ramasse("etang_nenuphar"):
		var fleur := _nenuphar(NENUPHAR_AUBE)
		var ref := {}
		ref.lieu = _ajouter_lieu("Nénuphar d'aube", PackedStringArray(), NENUPHAR_AUBE, "E : cueillir", func():
			await Quetes.ramasser(self, "etang_nenuphar", "nenuphar_aube", 1, "Une fleur d'eau pâle, à portée de main. Elle luit doucement entre tes doigts.")
			fleur.queue_free()
			ref.lieu.queue_free(), 0.0)

	_gue()

	# Secrets : une pierre gravée à l'ouest, un coffre dans les roseaux de la rive est.
	_gravure("etang", Vector3(-15.0, 0.0, -9.0), -0.5)
	_coffre("etang", COFFRE, {"pano_ecorce_bouclier": 1, "rite_purification": 1, "epee_bucheronne": 1, "remede": 2}, -PI * 0.7)

	_racine_creuse()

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
	# Eau sombre et calme (on devine le fond vaseux), mais vivante : l'eau animée des étages
	# (rides lentes, reflets au bord du regard), au lieu d'une surface figée.
	var mat := Eau.materiau(Color(0.10, 0.24, 0.27, 0.9), Color(0.04, 0.11, 0.12))
	mat = mat.duplicate()
	mat.set_shader_parameter("brillance", 0.08)
	disque.material = mat
	eau.mesh = disque
	eau.scale = Vector3(RAYON_EAU.x, 1.0, RAYON_EAU.y)
	eau.position = EAU + Vector3(0.0, 0.03, 0.0)
	eau.set_meta("surface_bloquante", true)
	add_child(eau)
	# On n'entre pas dans l'eau : des colonnes invisibles qui couvrent l'ellipse.
	# Une fois le gué refait, un couloir et l'îlot restent libres.
	var gue_fait: bool = Partie.drapeaux.get("gue_etang", false)
	var bord := StaticBody3D.new()
	bord.name = "BordEau"
	bord.set_meta("bord_eau", true)
	var pas := 1.7
	var gx := -RAYON_EAU.x
	while gx <= RAYON_EAU.x:
		var gz := -RAYON_EAU.y
		while gz <= RAYON_EAU.y:
			var p := EAU + Vector3(gx, 0.0, gz)
			var e := Vector2(gx / (RAYON_EAU.x - 0.9), gz / (RAYON_EAU.y - 0.9)).length()
			var libre := gue_fait and ((absf(p.x - GUE[0].x) < 2.1 and p.z < EAU.z) or p.distance_to(EAU) < ILOT + 0.9)
			if e < 1.0 and not libre:
				var col := CollisionShape3D.new()
				var c := CylinderShape3D.new()
				c.radius = 1.2
				c.height = 2.0
				col.shape = c
				col.position = p + Vector3(0.0, 1.0, 0.0)
				bord.add_child(col)
			gz += pas
		gx += pas
	add_child(bord)
	_marquer_bati(EAU, RAYON_EAU * 2.0, Color(0.22, 0.44, 0.50), true)


func _roseaux(p: Vector3, h: RandomNumberGenerator) -> void:
	# é19 : une touffe de roseaux Meshy. Elle tire autant de hasard que les tiges du repli (20 tirages) :
	# le reste de l'étang ne bouge pas, avec ou sans le modèle.
	if Modeles.existe("roseaux"):
		var haut := h.randf_range(1.0, 1.5)
		var angle := h.randf() * TAU
		for i in 18:
			h.randf()
		_modele_ajuste("roseaux", self, p, angle, Vector3(0.0, haut, 0.0))
		return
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


const SHADER_FILET := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 couleur : source_color = vec4(0.55, 0.78, 0.88, 1.0);
void fragment() {
	// Un ruban d'eau qui coule (bandes qui descendent), plus dense au centre qu'aux bords.
	float bord = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.5);
	float flot = 0.55 + 0.45 * sin(UV.y * 90.0 + TIME * 7.0 + sin(UV.x * 6.2832) * 2.0);
	// Plus discret en haut (un suintement), plus plein en bas où l'eau s'est rassemblée.
	ALBEDO = couleur.rgb * 0.3 * bord * flot * mix(0.35, 1.0, UV.y);
}
"""
static var _shader_filet: Shader = null


## Un filet d'eau qui suinte de la voûte jusque dans l'étang : il part du plafond (quand l'étage en
## a un), s'élargit en tombant, et fait une petite gerbe d'écume en touchant l'eau.
func _filet(p: Vector3) -> void:
	var haut := 40.0
	if etage_parent != null and etage_parent.has_method("hauteur_plafond"):
		haut = maxf(10.0, float(etage_parent.hauteur_plafond(position + p)) - p.y)
	if _shader_filet == null:
		_shader_filet = Shader.new()
		_shader_filet.code = SHADER_FILET
	var mat := ShaderMaterial.new()
	mat.shader = _shader_filet
	var f := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.12
	c.bottom_radius = 0.45
	c.height = haut
	c.radial_segments = 10
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	c.material = mat
	f.mesh = c
	f.position = p + Vector3(0.0, haut / 2.0, 0.0)
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(f)
	# La gerbe : un anneau d'écume pâle à la surface.
	var ecume := MeshInstance3D.new()
	var e := CylinderMesh.new()
	e.top_radius = 0.9
	e.bottom_radius = 1.1
	e.height = 0.12
	e.radial_segments = 16
	var me := StandardMaterial3D.new()
	me.albedo_color = Color(0.90, 0.96, 1.0, 0.45)
	me.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	me.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	e.material = me
	ecume.mesh = e
	ecume.position = p + Vector3(0.0, 0.04, 0.0)
	ecume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ecume)
	var t := create_tween().set_loops()
	t.tween_property(ecume, "scale", Vector3(1.25, 1.0, 1.25), 0.9).set_trans(Tween.TRANS_SINE)
	t.tween_property(ecume, "scale", Vector3.ONE, 0.9).set_trans(Tween.TRANS_SINE)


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
	# é19 : le nénuphar Meshy habille la feuille et les pétales ; la lueur reste.
	if _modele_ajuste("nenuphar", n, Vector3.ZERO, 0.0, Vector3(0.9, 0.0, 0.9)):
		cacher_formes(n)
	add_child(n)
	return n


# --- Le gué et l'îlot du vieux saule ---

func _gue() -> void:
	var gue_fait: bool = Partie.drapeaux.get("gue_etang", false)
	var posees := int(Partie.drapeaux.get("gue_posees", 0))
	var pierre_mat := _materiau(Color(0.36, 0.36, 0.38))
	# L'îlot : une butte d'herbe, le vieux saule, et ce qui vit dessous.
	# Correction 03/12 : l'ancien disque vert plat (16 cm) se lisait comme un nénuphar géant, et le saule comme un
	# arbre planté dans l'eau. La butte a maintenant une berge de terre qui sort de l'eau, une couronne de galets et
	# des roseaux sur son bord : on voit une île. Le dessus reste à 10 cm (on y marche sans marche).
	var berge := MeshInstance3D.new()
	var b := CylinderMesh.new()
	b.top_radius = ILOT
	b.bottom_radius = ILOT + 0.7
	b.height = 0.4
	b.radial_segments = 28
	b.material = _materiau(Color(0.42, 0.34, 0.24))
	berge.mesh = b
	berge.position = EAU + Vector3(0.0, -0.1, 0.0)
	add_child(berge)
	var ilot := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = ILOT - 0.35
	d.bottom_radius = ILOT - 0.05
	d.height = 0.1
	d.radial_segments = 28
	d.material = _materiau(Color(0.32, 0.46, 0.27))
	ilot.mesh = d
	ilot.position = EAU + Vector3(0.0, 0.1, 0.0)
	add_child(ilot)
	var h_ilot := RandomNumberGenerator.new()
	h_ilot.seed = 2611
	var galet_mat := _materiau(Color(0.48, 0.47, 0.44))
	for k in 14:
		var a_g := TAU * k / 14.0 + h_ilot.randf_range(-0.15, 0.15)
		var r_g := ILOT + h_ilot.randf_range(0.05, 0.35)
		var g := _pierre_plate(EAU + Vector3(cos(a_g) * r_g, -0.04, sin(a_g) * r_g), galet_mat, h_ilot.randf_range(0.14, 0.26))
		g.rotation.y = h_ilot.randf() * TAU
	for k in 6:
		var a_r := TAU * k / 6.0 + 0.4 + h_ilot.randf_range(-0.2, 0.2)
		# Pas de roseaux sur l'arrivée du gué (rive nord de l'îlot, vers GUE).
		if absf(wrapf(a_r - (-PI / 2.0), -PI, PI)) < 0.6:
			continue
		_roseaux(EAU + Vector3(cos(a_r), 0.0, sin(a_r)) * (ILOT - 0.15), h_ilot)
	_ajouter_arbre(EAU + Vector3(0.9, 0.0, 0.8), 1.9, _materiau(Color(0.34, 0.27, 0.21)), _materiau(Color(0.36, 0.50, 0.30)))
	# Les pierres déjà remises.
	for k in GUE.size():
		if k < posees or gue_fait:
			_pierre_plate(GUE[k] + Vector3(0.0, 0.06, 0.0), pierre_mat, 0.75)
	# Les pierres encore sur les rives.
	for k in PIERRES.size():
		if Partie.drapeaux.get("pierre_etang_%d" % k, false):
			continue
		var kk := k
		var pierre := _pierre_plate(PIERRES[k], pierre_mat, 0.55)
		var ref := {}
		ref.lieu = _lieu_discret("Pierre plate", PackedStringArray(), PIERRES[k], "E : soulever", func():
			Partie.drapeaux["pierre_etang_%d" % kk] = true
			pierre.queue_free()
			ref.lieu.queue_free()
			await _dire("Pierre plate", ["Une pierre plate et lisse, usée par l'eau. Lourde, mais elle se porte.",
				"(Pierres en main : %d.)" % _pierres_en_main()]), 1.6)
	if not gue_fait:
		_ajouter_lieu("Gué effondré", PackedStringArray(), EAU + Vector3(0.0, 0.0, -RAYON_EAU.y - 0.6), "E : examiner", func():
			var n := _pierres_en_main()
			var deja := int(Partie.drapeaux.get("gue_posees", 0))
			if n == 0:
				await _dire("Gué effondré", ["Des pierres plates menaient jusqu'à l'îlot du vieux saule. La crue en a emporté %d." % (GUE.size() - deja),
					"L'eau ne les a pas portées bien loin : elles doivent être quelque part sur les rives."])
				return
			Partie.drapeaux["gue_posees"] = deja + n
			if deja + n >= GUE.size():
				Partie.drapeaux["gue_etang"] = true
				await _dire("Gué effondré", ["Tu remets la dernière pierre en place. Le gué tient : on peut passer sur l'îlot."])
			else:
				await _dire("Gué effondré", ["Tu remets la pierre en place. Il en manque encore %d." % (GUE.size() - deja - n)])
			recharger(), 2.0)
		return
	# Sur l'îlot : la reine des rainettes, et l'écorce du vieux saule.
	_elite("etang_eveille", EAU + Vector3(-1.0, 0.0, 0.6), "eveille_etang", {"perle_pluie": 1, "remede": 2, "eclats": 70})
	_nom_recoltable("etang_ecorce", "ecorce_saule", EAU + Vector3(0.9, 0.0, 0.0), 2.0)
	if not Quetes.ramasse("etang_ecorce"):
		var ref2 := {}
		ref2.lieu = _ajouter_lieu("Vieux saule", PackedStringArray(), EAU + Vector3(0.9, 0.0, 0.0), "E : prélever l'écorce", func():
			await Quetes.ramasser(self, "etang_ecorce", "ecorce_saule", 1, "Tu détaches une lanière d'écorce, sans blesser l'arbre. Elle sent l'eau et la terre.")
			ref2.lieu.queue_free(), 0.0)


## Pierres ramassées sur les rives mais pas encore remises dans le gué.
func _pierres_en_main() -> int:
	var n := 0
	for k in PIERRES.size():
		if Partie.drapeaux.get("pierre_etang_%d" % k, false):
			n += 1
	return n - int(Partie.drapeaux.get("gue_posees", 0))


func _pierre_plate(p: Vector3, mat: Material, rayon: float) -> Node3D:
	# é19 : la pierre plate Meshy, à la même emprise ; le disque reste en repli.
	var habit := _modele_ajuste("pierres_gue", self, p, 0.0, Vector3(rayon * 2.2, 0.16, rayon * 1.76))
	if habit:
		return habit
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = rayon
	c.bottom_radius = rayon * 1.1
	c.height = 0.16
	c.radial_segments = 9
	c.material = mat
	m.mesh = c
	m.position = p + Vector3(0.0, 0.08, 0.0)
	m.scale = Vector3(1.0, 1.0, 0.8)
	add_child(m)
	return m


# --- La Racine creuse (Étage 1 › passage caché du jeu complet) ---
## Une racine géante creusée, fermée par un vieux sceau : seul un fragment de sceau d'un étage plus haut
## (un gardien honoré au-dessus des Racines) l'ouvre. Dedans : un ours brun rare, une fresque des
## bâtisseurs, et la fissure par où passe la lumière du Dehors.
const RACINE := Vector3(19.0, 0.0, 19.0)
const RAYON_RACINE := 5.0


func _fragment_d_en_haut() -> bool:
	for d in Partie.SORTS_GARDIENS:
		if d != "sort_mere_racine" and str(Partie.drapeaux.get(d, "")) == "honore":
			return true
	return false


func _racine_creuse() -> void:
	var ecorce := _materiau(Color(0.33, 0.25, 0.18))
	var ouvert: bool = Partie.drapeaux.get("racine_creuse", false)
	var corps := StaticBody3D.new()
	corps.position = RACINE
	add_child(corps)
	# Un anneau de racines dressées, ouvert vers l'ouest (l'entrée), et un toit de racines entrelacées.
	var n := 14
	for k in n:
		var a := TAU * k / n
		if absf(wrapf(a - PI, -PI, PI)) < 0.3:
			continue
		var h := 4.5 + 1.2 * sin(k * 1.7)
		var seg := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.6
		c.bottom_radius = 1.0
		c.height = h
		c.material = ecorce
		seg.mesh = c
		seg.position = Vector3(cos(a) * RAYON_RACINE, h / 2.0, sin(a) * RAYON_RACINE)
		seg.rotation.z = 0.12 * sin(k)
		corps.add_child(seg)
		var col := CollisionShape3D.new()
		var f := CylinderShape3D.new()
		f.radius = 1.0
		f.height = h
		col.shape = f
		col.position = seg.position
		corps.add_child(col)
	for k in 4:
		var toit := MeshInstance3D.new()
		var c2 := CylinderMesh.new()
		c2.top_radius = 0.5
		c2.bottom_radius = 0.5
		c2.height = RAYON_RACINE * 2.2
		c2.material = ecorce
		toit.mesh = c2
		toit.position = Vector3(0.0, 5.2 + k * 0.3, 0.0)
		toit.rotation = Vector3(PI / 2.0, TAU * k / 8.0, 0.0)
		corps.add_child(toit)
	# é19 : la racine creuse Meshy habille l'anneau et le toit (son entrée, vers +Z, tournée à l'ouest) ;
	# les collisions de l'anneau restent.
	if _modele_ajuste("racine_creuse", corps, Vector3.ZERO, -PI / 2.0, Vector3(RAYON_RACINE * 2.4, 6.5, RAYON_RACINE * 2.4)):
		cacher_formes(corps)
	_marquer_bati(RACINE, Vector2(RAYON_RACINE * 2.0, RAYON_RACINE * 2.0), Color(0.33, 0.25, 0.18))
	var entree := RACINE + Vector3(-RAYON_RACINE, 0.0, 0.0)
	if not ouvert:
		# Le vieux sceau : une dalle de cristal vert éteint bouche l'entrée.
		var dalle := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.25, 3.0, 2.6)
		var verre := StandardMaterial3D.new()
		verre.albedo_color = Color(0.45, 0.62, 0.40, 0.6)
		verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		verre.emission_enabled = true
		verre.emission = Color(0.25, 0.4, 0.22)
		b.material = verre
		dalle.mesh = b
		dalle.position = Vector3(-RAYON_RACINE, 1.5, 0.0)
		corps.add_child(dalle)
		# é19 : le sceau de cristal Meshy, face gravée vers l'ouest (dehors).
		# Captures du PC (05/12) : l'arche de la racine Meshy fait environ 4,5 m sur 4 : le sceau la bouche en entier.
		var sceau := _modele_ajuste("sceau_cristal", corps, Vector3(-RAYON_RACINE, 0.0, 0.0), -PI / 2.0, Vector3(4.5, 4.0, 0.0))
		if sceau:
			dalle.visible = false
		var col_d := CollisionShape3D.new()
		var fd := BoxShape3D.new()
		fd.size = Vector3(0.6, 4.0, 4.7) if sceau else Vector3(0.6, 3.0, 2.8)
		col_d.shape = fd
		col_d.position = Vector3(-RAYON_RACINE, 2.0, 0.0) if sceau else dalle.position
		corps.add_child(col_d)
		_ajouter_lieu("Racine creuse", PackedStringArray(), entree + Vector3(-1.4, 0.0, 0.0), "E : examiner", func():
			if not _fragment_d_en_haut():
				await _dire("Racine creuse", ["Une racine géante, creuse comme un tronc mort. Une dalle de cristal éteint bouche l'entrée, gravée du sceau des bâtisseurs.",
					"Le sceau est vieux, plus vieux que celui de la Mère-Racine. Il attend la clé d'un gardien… d'un étage plus haut."])
				return
			Partie.drapeaux["racine_creuse"] = true
			await _dire("Racine creuse", ["Le fragment de sceau s'allume dans ta main, d'une lumière qui ne vient pas de cet étage.",
				"La dalle répond. Elle se fend en mille éclats verts, et l'odeur de la terre ancienne sort de la racine."])
			recharger(), 2.2)
		return
	# Dedans : l'ours brun rare, la fresque, la fissure du Dehors.
	if Donnees.entree("groupes", "groupes", "racine_creuse_ours").is_empty():
		Donnees.ajouter("groupes", "groupes", "racine_creuse_ours", {
			"nom": "Ours brun, bête rare", "couleur": "#7a5a3a", "sauvage": true, "niveau_fixe": true, "unique": true,
			"xp": 150, "menace": "severe", "max": 1, "ennemis": [{"animal": "ours_brun", "niveau": 13}]})
	_ajouter_ennemi("racine_ours", RACINE + Vector3(1.5, 0.0, 1.5), "racine_creuse_ours", Modeles.instancier("ours_brun", 1313), 1.6)
	_ajouter_lieu("Fresque des bâtisseurs", PackedStringArray([
		"Sur la paroi intérieure, une fresque gravée, à peine visible sous la sève sèche.",
		"Des silhouettes portent des blocs de cristal le long d'une spirale. En haut, sept cercles empilés : la tour. En bas, hors de la tour, des milliers de petits traits.",
		"Les petits traits tendent les bras. Les silhouettes ne se retournent pas.",
	]), RACINE + Vector3(0.0, 0.0, RAYON_RACINE - 1.4), "E : regarder", Callable(), 1.8)
	var fissure := MeshInstance3D.new()
	var bf := BoxMesh.new()
	bf.size = Vector3(0.08, 3.2, 0.5)
	fissure.mesh = bf
	var lum := StandardMaterial3D.new()
	lum.albedo_color = Color(0.95, 0.92, 0.80)
	lum.emission_enabled = true
	lum.emission = Color(0.95, 0.90, 0.75)
	lum.emission_energy_multiplier = 3.0
	fissure.material_override = lum
	fissure.position = RACINE + Vector3(RAYON_RACINE - 0.9, 1.8, 0.0)
	add_child(fissure)
	var l := OmniLight3D.new()
	l.light_color = Color(0.95, 0.90, 0.78)
	l.light_energy = 1.6
	l.omni_range = 6.0
	l.position = fissure.position + Vector3(-0.6, 0.0, 0.0)
	add_child(l)
	_ajouter_lieu("Fissure de lumière", PackedStringArray([
		"Une fente dans l'écorce, au fond de la racine. La lumière qui en sort n'est pas celle du plafond de cristal : elle est blanche, et elle bouge, comme si elle venait de très haut.",
		"Tu colles l'œil à la fente. Un puits étroit monte dans la roche, à perte de vue, à travers tous les étages. Tout en haut, un point blanc. Un air froid en descend, qui sent la cendre.",
	]), RACINE + Vector3(RAYON_RACINE - 1.8, 0.0, 0.0), "E : regarder", Callable(), 1.8)

