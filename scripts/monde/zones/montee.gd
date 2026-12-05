extends "res://scripts/monde/zone_base.gd"
## La Montée : l'intérieur creux de la racine maîtresse, qui monte en spirale.
## Trois paliers avec un combat chacun, l'énigme des lianes au 2e palier,
## la Mère-Racine au sommet, puis l'escalier vers l'étage 2 (fin de la démo).
## Formes provisoires : rampes et paliers en boîtes, écorce en planches.

const POSTE := "res://scenes/zones/poste.tscn"
const BASSINS := "res://scenes/zones/bassins_rives.tscn"
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")

## Rayon de la racine creuse.
const RAYON := 27.0
## Dessus des paliers (centre, taille) : le 1er est au sol.
const PALIER_1 := Vector3(-5.0, 0.0, 3.0)
const PALIER_2 := Vector3(-14.0, 4.0, -13.0)
const PALIER_3 := Vector3(10.0, 8.0, -13.0)
const SOMMET := Vector3(4.0, 12.0, 12.0)
const TAILLE_PALIER := Vector2(9.0, 9.0)
const TAILLE_SOMMET := Vector2(18.0, 8.0)
const LARGEUR_RAMPE := 5.0
## L'énigme : la sève monte « de la racine à la tige, de la tige à la feuille ».
const ORDRE_LIANES := ["racine", "tige", "feuille"]

var _lianes_tirees: Array = []
var _fin_lancee := false
var _ecorce: Material
var _ecorce_grise: Material
var _mousse: Material


func _init() -> void:
	couleur_sol = Color(0.27, 0.21, 0.16)
	vie = {"lisiere": false, "herbes": 220, "fleurs": 10, "oiseaux": 0, "papillons": 0, "lucioles": 14, "betes": 0,
		"couleur_herbe": Color(0.30, 0.34, 0.22), "couleur_feuillage": Color(0.20, 0.30, 0.20), "couleur_feuillage_2": Color(0.30, 0.30, 0.28)}
	points_arrivee["depart"] = Vector3(0.0, 1.0, 24.0)
	points_arrivee["depuis_poste"] = Vector3(0.0, 1.0, 24.0)
	points_arrivee["sommet"] = SOMMET + Vector3(6.0, 1.0, 0.0)


func nom_lieu() -> String:
	return "La Montée"


func _construire_decor() -> void:
	_ecorce = _materiau(Color(0.36, 0.26, 0.18))
	_ecorce_grise = _materiau(Color(0.48, 0.47, 0.44))
	_mousse = _materiau(Color(0.30, 0.44, 0.25))
	_paroi()
	_rais_de_lumiere()
	_ajouter_bande(Vector3(0.0, 0.0, 19.5), Vector2(4.0, 21.0), Color(0.42, 0.33, 0.24))
	# Dernier repos avant la montée et la Mère-Racine.
	_feu_de_camp(Vector3(3.6, 0.0, 21.5))

	# 1er palier, au sol : des bêtes nichées dans les racines.
	_ajouter_ennemi("montee_palier_1", PALIER_1, "montee_palier_1")
	_ajouter_lieu("Racines gravées", PackedStringArray([
		"Des marques anciennes courent sur l'écorce, à hauteur d'enfant.",
		"« Qui monte nourrit la racine. Qui la blesse avec l'eau ou la terre lui rend des forces. »",
	]), Vector3(-8.0, 0.0, 14.0), "E : lire", Callable(), 2.3)
	_objet_a_lire("stele", Vector3(-8.0, 0.0, 13.4))

	# Rampe A, le long de la paroi ouest, jusqu'au 2e palier.
	_rampe(Vector3(PALIER_2.x, 0.0, 7.0), Vector3(PALIER_2.x, PALIER_2.y, PALIER_2.z + TAILLE_PALIER.y / 2.0))
	_palier(PALIER_2, TAILLE_PALIER, {"sud": [0.0, LARGEUR_RAMPE], "est": [0.0, LARGEUR_RAMPE]})
	_ajouter_ennemi("montee_palier_2", PALIER_2 + Vector3(0.0, 0.0, 1.0), "montee_palier_2")
	_enigme_lianes()

	# Rampe B, le long de la paroi nord, jusqu'au 3e palier.
	_rampe(Vector3(PALIER_2.x + TAILLE_PALIER.x / 2.0, PALIER_2.y, PALIER_2.z), Vector3(PALIER_3.x - TAILLE_PALIER.x / 2.0, PALIER_3.y, PALIER_3.z))
	_palier(PALIER_3, TAILLE_PALIER, {"ouest": [0.0, LARGEUR_RAMPE], "sud": [0.0, LARGEUR_RAMPE]})
	_ajouter_ennemi("montee_palier_3", PALIER_3, "montee_palier_3")
	_enigme_lumiere()

	# Rampe C, le long de la paroi est, jusqu'au sommet.
	_rampe(Vector3(PALIER_3.x, PALIER_3.y, PALIER_3.z + TAILLE_PALIER.y / 2.0), Vector3(PALIER_3.x, SOMMET.y, SOMMET.z - TAILLE_SOMMET.y / 2.0))
	_palier(SOMMET, TAILLE_SOMMET, {"nord": [PALIER_3.x - SOMMET.x, LARGEUR_RAMPE], "ouest": [0.0, 3.0]})
	_sommet()

	_ajouter_passage(Vector3(0.0, 1.0, 28.5), Vector3(5.0, 2.0, 2.0), POSTE, "depuis_montee", "Poste impérial")


# --- Décor ---

## La paroi de la racine : des planches d'écorce en cercle, hautes au nord, effondrées au sud
## (la caméra voit par-dessus), ouvertes face au Poste.
func _paroi() -> void:
	var n := 48
	for i in n:
		var a := TAU * i / n
		var p := Vector3(cos(a) * RAYON, 0.0, sin(a) * RAYON)
		if absf(p.x) < 3.5 and p.z > 0.0:
			continue  # l'entrée, face au Poste
		# Hauteur : 22 m au nord, 2,5 m au sud.
		var t := clampf((p.z + 5.0) / 20.0, 0.0, 1.0)
		var h := lerpf(22.0, 2.5, t) + (i % 3) * 1.2
		var planche := StaticBody3D.new()
		planche.position = p
		planche.rotation.y = -a + PI / 2.0
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(TAU * RAYON / n + 0.4, h, 1.6)
		b.material = _ecorce_grise if i % 5 == 0 else _ecorce
		m.mesh = b
		m.position.y = h / 2.0
		planche.add_child(m)
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(TAU * RAYON / n + 0.4, maxf(h, 4.0), 1.6)
		col.shape = f
		col.position.y = maxf(h, 4.0) / 2.0
		planche.add_child(col)
		add_child(planche)
		_marquer_bati(p, Vector2(3.6, 1.6), Color(0.36, 0.26, 0.18))
		# Mousse et lianes pendantes, çà et là.
		if i % 4 == 1 and h > 6.0:
			var liane := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.06
			c.bottom_radius = 0.04
			c.height = h * 0.6
			c.material = _mousse
			liane.mesh = c
			liane.position = p * 0.95 + Vector3(0.0, h * 0.7, 0.0)
			add_child(liane)


## Lumière qui tombe du plafond de l'étage par les fentes de la racine.
func _rais_de_lumiere() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.93, 0.75, 0.10)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for p in [Vector3(-8.0, 0.0, -4.0), Vector3(4.0, 0.0, 2.0), Vector3(SOMMET.x, SOMMET.y, SOMMET.z), Vector3(PALIER_2.x, PALIER_2.y, PALIER_2.z)]:
		var rai := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.8
		c.bottom_radius = 2.2
		c.height = 30.0 - p.y
		c.material = mat
		rai.mesh = c
		rai.position = Vector3(p.x, p.y + c.height / 2.0, p.z)
		rai.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rai)
	var lueur := OmniLight3D.new()
	lueur.position = SOMMET + Vector3(0.0, 6.0, 0.0)
	lueur.light_color = Color(1.0, 0.92, 0.75)
	lueur.light_energy = 1.4
	lueur.omni_range = 18.0
	add_child(lueur)


## Une rampe de « a » à « b » (dessus, sur l'axe), avec deux rebords de racine.
func _rampe(a: Vector3, b: Vector3) -> void:
	var d := b - a
	var z := d.normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x).normalized()
	var base := Basis(x, y, z)
	var corps := StaticBody3D.new()
	corps.transform = Transform3D(base, (a + b) / 2.0 - y * 0.25)
	_boite(corps, Vector3(LARGEUR_RAMPE, 0.5, d.length() + 0.6), Vector3.ZERO, _ecorce)
	for cote in [-1.0, 1.0]:
		_boite(corps, Vector3(0.35, 1.0, d.length()), Vector3(cote * (LARGEUR_RAMPE / 2.0 + 0.1), 0.75, 0.0), _mousse)
	add_child(corps)
	carte.append({"type": "bande", "pos": Vector3((a.x + b.x) / 2.0, 0.0, (a.z + b.z) / 2.0),
		"taille": Vector2(absf(d.x) + LARGEUR_RAMPE, absf(d.z) + LARGEUR_RAMPE) if absf(d.x) > absf(d.z) else Vector2(LARGEUR_RAMPE, absf(d.z)),
		"couleur": Color(0.45, 0.34, 0.24)})


## Un palier : un plateau de bois de racine sur un pilier, avec des rebords sauf aux ouvertures.
## ouvertures : {cote: [décalage du centre, largeur]}.
func _palier(haut: Vector3, taille: Vector2, ouvertures: Dictionary) -> void:
	var corps := StaticBody3D.new()
	corps.position = haut
	_boite(corps, Vector3(taille.x, 0.6, taille.y), Vector3(0.0, -0.3, 0.0), _ecorce)
	if haut.y > 0.5:
		var pilier := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 2.2
		c.bottom_radius = 3.0
		c.height = haut.y
		c.material = _ecorce
		pilier.mesh = c
		pilier.position.y = -haut.y / 2.0 - 0.3
		corps.add_child(pilier)
		# é19 : le pilier de racines torsadées Meshy, du sol au dessous du plancher (plateau caché dedans).
		if _modele_ajuste("palier_racine", corps, Vector3(0.0, -haut.y, 0.0), 0.0, Vector3(6.0, haut.y - 0.3, 6.0)):
			pilier.visible = false
		var col := CollisionShape3D.new()
		var f := CylinderShape3D.new()
		f.radius = 2.6
		f.height = haut.y
		col.shape = f
		col.position.y = -haut.y / 2.0
		corps.add_child(col)
	var demi := taille / 2.0
	for cote in ["nord", "sud", "ouest", "est"]:
		var nord_sud: bool = cote == "nord" or cote == "sud"
		var longueur: float = taille.x if nord_sud else taille.y
		var segments := [[-longueur / 2.0, longueur / 2.0]]
		if ouvertures.has(cote):
			var o: Array = ouvertures[cote]
			segments = [[-longueur / 2.0, float(o[0]) - float(o[1]) / 2.0], [float(o[0]) + float(o[1]) / 2.0, longueur / 2.0]]
		for seg in segments:
			var l: float = seg[1] - seg[0]
			if l < 0.1:
				continue
			var m: float = (seg[0] + seg[1]) / 2.0
			var pos := Vector3(m, 0.5, (-demi.y if cote == "nord" else demi.y)) if nord_sud else Vector3((-demi.x if cote == "ouest" else demi.x), 0.5, m)
			var dim := Vector3(l, 1.0, 0.35) if nord_sud else Vector3(0.35, 1.0, l)
			_boite(corps, dim, pos, _mousse)
			# Sur le rebord moussu : fougères, champignons et petites plantes de la racine.
			var k: float = float(seg[0]) + 0.7
			while k < seg[1] - 0.5:
				var sur := Vector3(k, 1.0, pos.z) if nord_sud else Vector3(pos.x, 1.0, k)
				var g := absi(hash(Vector2i(roundi((haut.x + sur.x) * 7.0), roundi((haut.z + sur.z) * 7.0))))
				var sorte: String = ["fougere", "champignons", "fougere", "buisson", "fleurs"][g % 5]
				var plante := Modeles.instancier(sorte, g / 5, {"hauteur": 0.5} if sorte == "buisson" else {})
				if plante:
					plante.position = sur
					plante.rotation.y = float(g % 628) / 100.0
					corps.add_child(plante)
				k += 1.1 + float(g % 7) * 0.15
	# Aux coins du palier, des rochers et une racine qui perce le plancher.
	for coin in [Vector3(-1, 0, -1), Vector3(1, 0, 1)]:
		var p := Vector3(coin.x * (demi.x - 1.2), 0.0, coin.z * (demi.y - 1.2))
		var r := Modeles.instancier("rocher", int(haut.x + coin.x * 3.0), {"hauteur": 0.9})
		if r:
			r.position = p
			corps.add_child(r)
			# Un rocher se contourne (avant : le héros le traversait, SUIVI P-75).
			var forme := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.55
			cyl.height = 1.0
			forme.shape = cyl
			forme.position = p + Vector3(0.0, 0.5, 0.0)
			corps.add_child(forme)
	var griffe := Modeles.instancier("racine_vive", int(haut.z), {"hauteur": 1.4})
	if griffe:
		griffe.position = Vector3(-(demi.x - 1.0), 0.0, demi.y - 1.0)
		corps.add_child(griffe)
	add_child(corps)
	if haut.y > 0.5:
		_marquer_bati(haut, taille, Color(0.45, 0.34, 0.24))


func _boite(parent: Node3D, taille: Vector3, pos: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = taille
	b.material = mat
	m.mesh = b
	m.position = pos
	parent.add_child(m)
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = taille
	col.shape = f
	col.position = pos
	parent.add_child(col)


# --- L'énigme de lumière (3e palier) ---
# Un rai de lumière tombe du plafond fendu, au nord. Quatre cristaux sur une grille de 3 × 3
# le renvoient : chacun a trois positions (« / », « \\ », couché : la lumière passe au-dessus).
# Il faut que la lumière sorte au sud, au milieu, sur l'œil de sève qui ferme la rampe du sommet.

const PAS_GRILLE := 2.5
## [colonne, rangée] de chaque cristal (0 à 2, la rangée 0 au nord).
const CRISTAUX := [[0, 1], [2, 1], [2, 2], [1, 2]]
const SOLUTION := [1, 1, 0, 0]
const DEPART_CRISTAUX := [2, 0, 1, 2]
const HAUTEUR_RAI := 1.15

var _etats: Array = []
var _cristaux: Array = []   # Node3D (la lame de cristal) de chaque cristal
var _rai: Node3D = null
var _voile: Node3D = null
var _oeil_mat: StandardMaterial3D = null
var _mat_rai: StandardMaterial3D = null


func _case(c: int, r: int) -> Vector3:
	return PALIER_3 + Vector3((c - 1) * PAS_GRILLE, 0.0, (r - 1) * PAS_GRILLE)


func _enigme_lumiere() -> void:
	var resolu: bool = Partie.drapeaux.get("lumiere_montee", false)
	_etats = (SOLUTION if resolu else DEPART_CRISTAUX).duplicate()
	_mat_rai = StandardMaterial3D.new()
	_mat_rai.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_rai.albedo_color = Color(1.0, 0.93, 0.66)
	_mat_rai.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_rai.albedo_color.a = 0.85
	var cristal := StandardMaterial3D.new()
	cristal.albedo_color = Color(0.62, 0.89, 0.88, 0.75)
	cristal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cristal.emission_enabled = true
	cristal.emission = Color(0.62, 0.89, 0.88)
	cristal.emission_energy_multiplier = 0.8
	var socle_mat := _materiau(Color(0.36, 0.30, 0.24))
	# La source : un rai vertical qui tombe de la fente du plafond, contre la paroi nord.
	var source := _case(0, 0) + Vector3(0.0, 0.0, -PAS_GRILLE + 0.5)
	var chute := MeshInstance3D.new()
	var bc := BoxMesh.new()
	bc.size = Vector3(0.22, 7.0, 0.22)
	bc.material = _mat_rai
	chute.mesh = bc
	chute.position = source + Vector3(0.0, HAUTEUR_RAI + 3.5, 0.0)
	add_child(chute)
	# Les cristaux, sur leurs socles.
	for i in CRISTAUX.size():
		var cr: Array = CRISTAUX[i]
		var pos := _case(cr[0], cr[1])
		var socle := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.32
		cy.bottom_radius = 0.42
		cy.height = 0.7
		cy.material = socle_mat
		socle.mesh = cy
		socle.position = pos + Vector3(0.0, 0.35, 0.0)
		add_child(socle)
		var lame := Node3D.new()
		lame.position = pos + Vector3(0.0, HAUTEUR_RAI, 0.0)
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(1.3, 0.9, 0.1)
		b.material = cristal
		m.mesh = b
		lame.add_child(m)
		add_child(lame)
		_cristaux.append(lame)
		_orienter(i, false)
		var ii := i
		_ajouter_lieu("Cristal", PackedStringArray(), pos, "E : tourner le cristal", func(): _tourner(ii), 2.0)
	# L'œil de sève, sur le voile qui ferme la rampe du sommet.
	var sortie := _case(1, 2) + Vector3(0.0, 0.0, PAS_GRILLE - 0.4)
	_oeil_mat = StandardMaterial3D.new()
	_oeil_mat.albedo_color = Color(0.85, 0.55, 0.20)
	_oeil_mat.emission_enabled = true
	_oeil_mat.emission = Color(1.0, 0.75, 0.35)
	_oeil_mat.emission_energy_multiplier = 0.2
	if not resolu:
		_voile = StaticBody3D.new()
		_voile.position = sortie
		var v := MeshInstance3D.new()
		var bv := BoxMesh.new()
		bv.size = Vector3(LARGEUR_RAMPE, 3.0, 0.35)
		var ambre := StandardMaterial3D.new()
		ambre.albedo_color = Color(0.72, 0.45, 0.16, 0.8)
		ambre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bv.material = ambre
		v.mesh = bv
		v.position.y = 1.5
		_voile.add_child(v)
		var oeil := MeshInstance3D.new()
		var so := SphereMesh.new()
		so.radius = 0.32
		so.height = 0.64
		so.material = _oeil_mat
		oeil.mesh = so
		oeil.position = Vector3(0.0, HAUTEUR_RAI, -0.2)
		_voile.add_child(oeil)
		# é19 : l'œil de sève Meshy (disque d'écorce, l'œil vers +Z) tourné vers les cristaux ; la sphère
		# devient sa pupille, qui s'allume quand le rai l'atteint.
		if _modele_ajuste("oeil_seve", _voile, Vector3(0.0, HAUTEUR_RAI - 0.5, -0.2), PI, Vector3(1.0, 1.0, 0.0)):
			oeil.scale = Vector3.ONE * 0.4
			oeil.position.z = -0.42
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(LARGEUR_RAMPE, 3.0, 0.5)
		col.shape = f
		col.position.y = 1.5
		_voile.add_child(col)
		add_child(_voile)
		_marquer_bati(sortie, Vector2(LARGEUR_RAMPE, 0.5), Color(0.72, 0.45, 0.16))
		_ajouter_lieu("Voile de sève", PackedStringArray([
			"Un voile de sève durcie ferme la rampe. Au milieu, un œil d'ambre, éteint.",
			"Il est tourné vers les cristaux.",
		]), sortie + Vector3(0.0, 0.0, -0.8), "E : examiner", Callable(), 3.2)
	# La gravure des bâtisseurs, au coin nord-est.
	_gravure("montee", PALIER_3 + Vector3(3.3, 0.0, -3.4), PI)
	# Le coffre, au nord, entre le rai et la gravure : loin des cristaux et du rocher du coin (P-75).
	_coffre("montee", PALIER_3 + Vector3(0.9, 0.0, -3.5), {"pano_ecorce_bijou": 1, "bandeau_brume": 1, "infusion_sureau": 1}, 0.0)
	_tracer_rai()


## Tourne la lame : « / » (0), « \\ » (1), couchée (2).
func _orienter(i: int, anime := true) -> void:
	var lame: Node3D = _cristaux[i]
	var rot := Vector3.ZERO
	match int(_etats[i]):
		0:
			rot = Vector3(0.0, deg_to_rad(45.0), 0.0)
		1:
			rot = Vector3(0.0, deg_to_rad(-45.0), 0.0)
		_:
			rot = Vector3(-PI / 2.0, 0.0, 0.0)
	if anime:
		create_tween().tween_property(lame, "rotation", rot, 0.25)
	else:
		lame.rotation = rot


func _tourner(i: int) -> void:
	if Partie.drapeaux.get("lumiere_montee", false):
		return
	_etats[i] = (int(_etats[i]) + 1) % 3
	_orienter(i)
	if _tracer_rai():
		await get_tree().create_timer(0.4).timeout
		Partie.drapeaux["lumiere_montee"] = true
		Journal.info("Énigme de lumière résolue.")
		create_tween().tween_property(_oeil_mat, "emission_energy_multiplier", 4.0, 0.6)
		var boite = get_tree().get_first_node_in_group("boite_dialogue")
		if boite:
			boite.ouvrir("Voile de sève", PackedStringArray(["La lumière touche l'œil d'ambre. Il s'embrase.", "Le voile de sève fond comme de la cire chaude. La rampe du sommet est libre."]))
		if _voile:
			var t := create_tween()
			t.tween_property(_voile, "scale", Vector3(1.0, 0.02, 1.0), 1.2)
			t.tween_callback(_voile.queue_free)


## Suit la lumière de case en case et dessine le rai. Renvoie true si elle touche l'œil.
func _tracer_rai() -> bool:
	if _rai:
		_rai.queue_free()
	_rai = Node3D.new()
	add_child(_rai)
	var h := Vector3(0.0, HAUTEUR_RAI, 0.0)
	var points: Array = [_case(0, 0) + Vector3(0.0, 0.0, -PAS_GRILLE + 0.5) + h]
	var c := 0
	var r := -1
	var d := Vector2i(0, 1)
	var touche := false
	for _pas in 20:
		c += d.x
		r += d.y
		if c < 0 or c > 2 or r < 0 or r > 2:
			# Sortie de la grille : jusqu'au bord du palier.
			var bord := _case(c - d.x, r - d.y) + Vector3(d.x, 0.0, d.y) * (PAS_GRILLE - 0.4) + h
			points.append(bord)
			touche = d == Vector2i(0, 1) and c == 1
			break
		var i := -1
		for k in CRISTAUX.size():
			if CRISTAUX[k][0] == c and CRISTAUX[k][1] == r:
				i = k
		if i < 0 or int(_etats[i]) == 2:
			continue
		points.append(_case(c, r) + h)
		if int(_etats[i]) == 0:
			d = Vector2i(-d.y, -d.x)
		else:
			d = Vector2i(d.y, d.x)
	for k in points.size() - 1:
		var a: Vector3 = points[k]
		var b: Vector3 = points[k + 1]
		var seg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.14, 0.14, a.distance_to(b))
		bm.material = _mat_rai
		seg.mesh = bm
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rai.add_child(seg)
		seg.position = (a + b) / 2.0
		seg.look_at_from_position(seg.position, b, Vector3.UP if absf((b - a).normalized().y) < 0.9 else Vector3.RIGHT)
	return touche


# --- L'énigme des lianes (2e palier) ---

func _enigme_lianes() -> void:
	var ouvert: bool = Partie.drapeaux.get("lianes_montee", false)
	var bord := PALIER_2 + Vector3(TAILLE_PALIER.x / 2.0 + 0.4, 0.0, 0.0)
	if not ouvert:
		# Un rideau de lianes ferme la rampe vers le 3e palier.
		var rideau := StaticBody3D.new()
		rideau.position = bord
		for k in 9:
			var l := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.09
			c.bottom_radius = 0.12
			c.height = 3.2
			c.material = _mousse
			l.mesh = c
			l.position = Vector3(0.0, 1.6, -2.2 + k * 0.55)
			l.rotation.x = (k % 3 - 1) * 0.12
			rideau.add_child(l)
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(0.6, 3.2, LARGEUR_RAMPE)
		col.shape = f
		col.position.y = 1.6
		rideau.add_child(col)
		# é19 : le rideau de lianes Meshy (dans son plan XY), tourné en travers de la rampe, face au 2e palier (−X).
		if _modele_ajuste("rideau_lianes", rideau, Vector3.ZERO, -PI / 2.0, Vector3(LARGEUR_RAMPE, 3.2, 0.3)):
			cacher_formes(rideau)
		add_child(rideau)
		_marquer_bati(bord, Vector2(0.6, LARGEUR_RAMPE), Color(0.30, 0.44, 0.25))
	_ajouter_lieu("Écorce gravée", PackedStringArray([
		"Une inscription, à demi effacée par la sève :",
		"« La sève monte : de la racine à la tige, de la tige à la feuille. »",
	]), PALIER_2 + Vector3(-3.0, 0.0, 3.2), "E : lire", Callable(), 2.3)
	_objet_a_lire("stele", PALIER_2 + Vector3(-3.0, 0.0, 2.8))
	if ouvert:
		return
	# Trois nœuds de lianes contre la paroi, dans le désordre. é19 (captures du PC, 05/12) : resserrés pour ne plus
	# entrer dans le rocher du coin (−3,3 ; −3,3), et le vert « souple » tire sur le jaune pour ne plus se confondre
	# avec le vert sombre des feuilles.
	var noeuds := [
		{"id": "feuille", "nom": "Nœud couvert de feuilles", "pos": Vector3(-1.9, 0.0, -3.4), "couleur": Color(0.18, 0.48, 0.22),
			"texte": "Un nœud de lianes couvert de petites feuilles. Tu tires dessus."},
		{"id": "racine", "nom": "Nœud brun et épais", "pos": Vector3(0.0, 0.0, -3.4), "couleur": Color(0.36, 0.26, 0.18),
			"texte": "Un nœud brun, épais comme un bras, qui sort de l'écorce. Tu tires dessus."},
		{"id": "tige", "nom": "Nœud vert et souple", "pos": Vector3(1.9, 0.0, -3.4), "couleur": Color(0.52, 0.60, 0.20),
			"texte": "Un nœud de lianes vertes et souples. Tu tires dessus."},
	]
	for nd in noeuds:
		var pos: Vector3 = PALIER_2 + nd.pos
		var boule := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.45
		s.height = 0.8
		s.material = _materiau(nd.couleur)
		boule.mesh = s
		boule.position = pos + Vector3(0.0, 0.9, 0.0)
		add_child(boule)
		# é19 : le nœud de lianes Meshy, teinté comme l'ancienne boule (l'indice de l'énigme reste lisible).
		var c: Color = nd.couleur
		var teinte := [lerpf(0.85, c.r * 2.4, 0.5), lerpf(0.85, c.g * 2.4, 0.5), lerpf(0.85, c.b * 2.4, 0.5)]
		if _modele_ajuste("noeud_lianes", self, pos + Vector3(0.0, 0.45, 0.0), 0.0, Vector3(0.9, 0.9, 0.0), {"teinte": teinte}):
			boule.visible = false
		var id: String = nd.id
		_ajouter_lieu(nd.nom, PackedStringArray([nd.texte]), pos, "E : tirer", func(): await _tirer_liane(id))


func _tirer_liane(id: String) -> void:
	var boite = get_tree().get_first_node_in_group("boite_dialogue")
	_lianes_tirees.append(id)
	var attendu: String = ORDRE_LIANES[_lianes_tirees.size() - 1]
	if id != attendu:
		_lianes_tirees.clear()
		boite.ouvrir("Lianes", PackedStringArray(["Les lianes du passage se resserrent d'un coup. Tous les nœuds se renouent."]))
		await boite.termine
		return
	if _lianes_tirees.size() < ORDRE_LIANES.size():
		boite.ouvrir("Lianes", PackedStringArray(["Les lianes du passage frémissent, puis se relâchent un peu."]))
		await boite.termine
		return
	Partie.drapeaux["lianes_montee"] = true
	boite.ouvrir("Lianes", PackedStringArray(["Un long frisson remonte la racine. Les lianes du passage se retirent dans l'écorce."]))
	await boite.termine
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


# --- Le sommet : la Mère-Racine et l'escalier ---

func _sommet() -> void:
	var vaincue: bool = "montee_mere_racine" in Partie.ennemis_vaincus
	var sort := str(Partie.drapeaux.get("sort_mere_racine", ""))
	var place := SOMMET + Vector3(-5.5, 0.0, 0.0)
	if not vaincue:
		var arbre := Silhouettes.mere_racine()
		arbre.rotation.y = PI / 2.0  # face au héros qui arrive de l'est
		arbre.set_meta("hauteur_nom", 6.2)
		_ajouter_ennemi("montee_mere_racine", place, "mere_racine", arbre, 2.6)
		_obstacle(place, 1.3)
	else:
		_apres_victoire(place, sort)
	_escalier(sort != "")


func _obstacle(pos: Vector3, rayon: float) -> void:
	var o := StaticBody3D.new()
	o.position = pos
	var col := CollisionShape3D.new()
	var f := CylinderShape3D.new()
	f.radius = rayon
	f.height = 5.0
	col.shape = f
	col.position.y = 2.5
	o.add_child(col)
	add_child(o)


func _apres_victoire(place: Vector3, sort: String) -> void:
	match sort:
		"":
			# Vaincue, à genoux : on décide de son sort.
			var arbre := Silhouettes.mere_racine()
			arbre.rotation = Vector3(0.0, PI / 2.0, 0.25)
			arbre.position = place + Vector3(0.0, -0.8, 0.0)
			add_child(arbre)
			_obstacle(place, 1.3)
			_ajouter_lieu("La Mère-Racine, vaincue", PackedStringArray([
				"La Mère-Racine s'est affaissée. Sa sève coule, grise et lente.",
				"Ses yeux te suivent. Elle attend.",
			]), place + Vector3(2.8, 0.0, 0.0), "E : décider de son sort", _sort_mere_racine, 4.5)
		"libere":
			# Une graine lumineuse, posée là où elle se tenait.
			var graine := MeshInstance3D.new()
			var s := SphereMesh.new()
			s.radius = 0.35
			s.height = 0.8
			s.material = Silhouettes.lumineux(Color(0.62, 0.89, 0.62), 2.0)
			graine.mesh = s
			graine.position = place + Vector3(0.0, 0.5, 0.0)
			add_child(graine)
			# é19 : la graine Meshy (cosse d'écorce et cœur d'ambre), avec une lueur verte.
			if _modele_ajuste("graine_lumiere", self, place, 0.0, Vector3(0.0, 0.9, 0.0)):
				graine.visible = false
				var lueur := OmniLight3D.new()
				lueur.light_color = Color(0.62, 0.89, 0.62)
				lueur.light_energy = 1.2
				lueur.omni_range = 4.0
				lueur.position = place + Vector3(0.0, 0.6, 0.0)
				add_child(lueur)
			_ajouter_lieu("Graine de la Mère-Racine", PackedStringArray([
				"Elle dort dans sa graine. Tu sens qu'elle répondra une fois, quand tu en auras besoin.",
			]), place, "E : regarder", Callable())
		"honore":
			var arbre := Silhouettes.mere_racine()
			arbre.rotation.y = PI / 2.0
			arbre.position = place + Vector3(1.5, 0.0, -2.2)
			add_child(arbre)
			_obstacle(place + Vector3(1.5, 0.0, -2.2), 1.3)
			_ajouter_lieu("La Mère-Racine", PackedStringArray([
				"« Passez, Appelés. Je garde l'escalier, et le hameau avec. »",
			]), place + Vector3(3.5, 0.0, -1.0), "E : parler", Callable(), 4.5)
		"absorbe":
			# Desséchée : tout est gris.
			var arbre := Silhouettes.mere_racine()
			arbre.rotation = Vector3(0.0, PI / 2.0, 0.15)
			arbre.position = place + Vector3(1.5, -0.4, -2.2)
			for m in arbre.find_children("*", "MeshInstance3D", true, false):
				(m as MeshInstance3D).material_override = _materiau(Color(0.46, 0.45, 0.43))
			add_child(arbre)
			_obstacle(place + Vector3(1.5, 0.0, -2.2), 1.3)
			_ajouter_lieu("Ce qui reste de la Mère-Racine", PackedStringArray([
				"Un tronc sec et gris. Plus rien ne bouge dans l'écorce.",
			]), place + Vector3(3.5, 0.0, -1.0), "E : regarder", Callable(), 4.5)


## L'escalier vers l'étage 2 : des marches qui montent vers une fente de lumière dans la paroi.
## Fermé (rideau de racines) tant que le sort de la Mère-Racine n'est pas décidé.
func _escalier(ouvert: bool) -> void:
	var depart := SOMMET + Vector3(-TAILLE_SOMMET.x / 2.0, 0.0, 0.0)
	var marches := 10
	var marches_faites: Array[Node3D] = []
	for k in marches:
		var corps := StaticBody3D.new()
		corps.position = depart + Vector3(-0.8 * k - 0.4, 0.35 * (k + 1), 0.0)
		# La marche est un décor : on marche sur la pente invisible juste dessous
		# (un héros ne franchit pas une contremarche de 35 cm).
		var marche := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.8, 0.35, 3.0)
		bm.material = _ecorce_grise if k % 2 == 0 else _ecorce
		marche.mesh = bm
		marche.position.y = -0.175
		corps.add_child(marche)
		for cote in [-1.0, 1.0]:
			_boite(corps, Vector3(0.8, 1.2, 0.3), Vector3(0.0, 0.5, cote * 1.65), _mousse)
		add_child(corps)
		marches_faites.append(corps)
	# é19 : l'escalier de racines Meshy (bas vers +Z, haut vers −Z) tourné pour monter vers l'ouest, à la place
	# des pavés ; leurs collisions (rampes) et la pente invisible restent.
	if _modele_ajuste("escalier_racine", self, depart + Vector3(-0.4 * marches, 0.0, 0.0), PI / 2.0,
			Vector3(3.6, 0.35 * marches + 0.9, 0.8 * marches + 0.2)):
		for corps in marches_faites:
			cacher_formes(corps)
	var haut := depart + Vector3(-0.8 * marches, 0.35 * marches, 0.0)
	# La pente : du sol du sommet (un peu avant la 1re marche) au palier du haut.
	var bas := depart + Vector3(0.6, 0.0, 0.0)
	var pente := StaticBody3D.new()
	var dp := haut - bas
	var axe := dp.normalized()
	var cote_p := Vector3.UP.cross(axe).normalized()
	var dessus := axe.cross(cote_p).normalized()
	pente.transform = Transform3D(Basis(axe, dessus, axe.cross(dessus)), (bas + haut) / 2.0 - dessus * 0.15)
	var col_p := CollisionShape3D.new()
	var bp := BoxShape3D.new()
	bp.size = Vector3(dp.length() + 0.4, 0.3, 3.0)
	col_p.shape = bp
	pente.add_child(col_p)
	add_child(pente)
	# Un palier au bout des marches, sous la fente de lumière : l'étage 2, au-dessus.
	var fin := StaticBody3D.new()
	fin.position = haut + Vector3(-1.5, 0.0, 0.0)
	_boite(fin, Vector3(3.0, 0.4, 3.6), Vector3(0.0, -0.2, 0.0), _ecorce)
	add_child(fin)
	var rai := MeshInstance3D.new()
	var rc := CylinderMesh.new()
	rc.top_radius = 1.2
	rc.bottom_radius = 1.8
	rc.height = 14.0
	rc.material = Silhouettes.lumineux(Color(0.85, 0.95, 1.0), 1.2)
	(rc.material as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	(rc.material as StandardMaterial3D).albedo_color = Color(0.85, 0.95, 1.0, 0.25)
	rai.mesh = rc
	rai.position = haut + Vector3(-1.5, 7.0, 0.0)
	rai.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rai)
	if not ouvert:
		var rideau := StaticBody3D.new()
		rideau.position = depart + Vector3(0.3, 0.0, 0.0)
		for k in 7:
			var l := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.12
			c.bottom_radius = 0.16
			c.height = 3.0
			c.material = _ecorce
			l.mesh = c
			l.position = Vector3(0.0, 1.5, -1.5 + k * 0.5)
			rideau.add_child(l)
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(0.5, 3.0, 3.2)
		col.shape = f
		col.position.y = 1.5
		rideau.add_child(col)
		add_child(rideau)
		return
	# En haut des marches : l'escalier s'ouvre sur l'étage 2.
	var zone := Area3D.new()
	zone.position = haut + Vector3(-1.5, 1.0, 0.0)
	var forme := CollisionShape3D.new()
	var bf := BoxShape3D.new()
	bf.size = Vector3(2.0, 2.0, 3.0)
	forme.shape = bf
	zone.add_child(forme)
	add_child(zone)
	carte.append({"type": "passage", "pos": haut, "texte": "Escalier", "ouvert": true})
	zone.body_entered.connect(func(corps: Node3D) -> void:
		if corps.is_in_group("heros") and not _fin_lancee:
			_fin_lancee = true
			corps.bloque = true
			Partie.sauver(chemin_scene(), points_arrivee["sommet"] + global_position)
			# L'étage 2 : on sort aux Rives du Bas, en haut de l'escalier.
			Partie.changer_zone(get_tree(), BASSINS, "escalier"))


## Le choix après la victoire : Libérer, Honorer ou Absorber.
func _sort_mere_racine() -> void:
	var i := await BoiteChoix.demander(self, "Le sort de la Mère-Racine",
		"La gardienne est vaincue. Elle garde l'escalier depuis avant le hameau, et elle souffre comme le bois. Ta créature la regarde, puis te regarde.",
		[
			{"texte": "La libérer", "detail": "Elle s'endort en graine : tu pourras l'appeler une fois par combat de gardien. Le bois reverdit un peu, mais l'escalier n'est plus gardé. · Alignement : Bon +15"},
			{"texte": "L'honorer", "detail": "Elle reste à son poste et laisse passer les Appelés. Le hameau reste protégé. Tu reçois le premier fragment de sceau. · Alignement : 0"},
			{"texte": "L'absorber", "detail": "Boire sa sève : +20 PV, +3 ATQ et +3 MAG pour chaque héros, et une Marque du Chaos visible. Elle se dessèche, et le bois devient tout gris. · Alignement : Chaos −15"},
		])
	var sorts := ["libere", "honore", "absorbe"]
	var deltas := [15, 0, -15]
	for id in Partie.equipe_active():
		Partie.choix_heros(str(id), "sort_mere_racine", sorts[i], deltas[i])
	Partie.drapeaux["sort_mere_racine"] = sorts[i]
	var boite = get_tree().get_first_node_in_group("boite_dialogue")
	match i:
		0:
			Partie.ajouter_objet("graine_mere_racine")
			boite.ouvrir("La Mère-Racine", PackedStringArray([
				"Ses racines se détachent de la racine maîtresse, une à une. Elle se replie sur elle-même…",
				"…et il ne reste qu'une graine tiède, qui pulse doucement. Tout en bas, le bois soupire.",
			]))
		1:
			Partie.ajouter_objet("fragment_de_sceau")
			boite.ouvrir("La Mère-Racine", PackedStringArray([
				"Elle se redresse lentement, et s'écarte de l'escalier.",
				"« Vous avez frappé juste, et sans haine. Passez. » Un éclat de pierre gravée tombe de son écorce : un fragment de sceau.",
			]))
		2:
			for id in Partie.equipe_active():
				_renforcer(str(id), {"pv_max": 20, "attaque": 3, "magie": 3})
				Partie.etat_heros(str(id)).choix["marque_chaos"] = true
			boite.ouvrir("La Mère-Racine", PackedStringArray([
				"La sève est amère, puis brûlante. Une force nouvelle court dans tes bras.",
				"Sur ton poignet, une marque grise apparaît, comme une écorce morte. La Mère-Racine se dessèche sans un bruit.",
			]))
	await boite.termine
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


## Ajoute des points de stats à un héros, pour de bon (sauvegardé).
func _renforcer(id: String, bonus: Dictionary) -> void:
	Partie.renforcer(id, bonus)
