extends RefCounted
## Silhouettes 3D faites de formes simples (toon + contour), pour ce qui n'a pas encore
## de vrai modèle : la Mère-Racine, ses racines vives, l'escalier de l'étage.
## Servent en exploration comme dans l'arène. Un combattant y renvoie par « silhouette ».

const SHADER_TOON := preload("res://shaders/toon.gdshader")
const SHADER_CONTOUR := preload("res://shaders/contour.gdshader")

const ECORCE := Color(0.36, 0.26, 0.18)
const ECORCE_GRISE := Color(0.50, 0.49, 0.46)
const MOUSSE := Color(0.33, 0.47, 0.26)
const SEVE := Color(0.62, 0.89, 0.88)


static func creer(nom: String) -> Node3D:
	match nom:
		"arbre_gardien":
			return mere_racine()
		"racine":
			return racine_vive()
	return null


static func materiau(couleur: Color, contour := true) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = fixe(SHADER_TOON)
	m.set_shader_parameter("couleur", couleur)
	if contour:
		var c := ShaderMaterial.new()
		c.shader = fixe(SHADER_CONTOUR)
		teinter_contour(c, couleur)
		m.next_pass = c
	return m


static var _reliefs := {}

## Variante du shader toon qui lit « texture_normale » (relief des cartes de normales, P-37).
## À utiliser seulement quand une carte de normales est donnée : elle demande des tangentes au maillage.
static func avec_relief(shader: Shader) -> Shader:
	if not _reliefs.has(shader):
		var s := Shader.new()
		s.code = shader.code.replace("shader_type spatial;", "shader_type spatial;\n#define RELIEF")
		_reliefs[shader] = s
	return _reliefs[shader]


## Le contour prend une version sombre de la couleur de la matière (P-37) plutôt qu'un noir pur.
static func teinter_contour(c: ShaderMaterial, couleur: Color, texture: Texture2D = null) -> void:
	c.set_shader_parameter("couleur", couleur)
	if texture:
		c.set_shader_parameter("texture_couleur", texture)
	c.set_shader_parameter("part_matiere", 0.7)


static var _fixes := {}

## Variante d'un shader toon sans la trame d'estompe par objet (« instance uniform ») :
## chaque objet qui en a une prend une place dans un tampon limité (4096 sur certaines cartes),
## alors on la réserve au décor que la caméra peut estomper (arbres, maisons).
static func fixe(shader: Shader) -> Shader:
	if not _fixes.has(shader):
		var s := Shader.new()
		var code := shader.code
		var debut := code.find("instance uniform float estompe")
		if debut >= 0:
			var fin := code.find(";", debut)
			code = code.substr(0, debut) + "const float estompe = 0.0" + code.substr(fin)
		s.code = code
		_fixes[shader] = s
	return _fixes[shader]


static func lumineux(couleur: Color, energie := 1.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	# Une part de la couleur vient de la lumière du décor (faces plus ou moins éclairées) et l'émission
	# reste modérée : à pleine émission, un cristal devenait un bloc blanc pur sans modelé (P-38).
	m.albedo_color = couleur * 0.55
	m.emission_enabled = true
	m.emission = couleur
	m.emission_energy_multiplier = energie * 0.6
	return m


static func _cylindre(parent: Node3D, bas: Vector3, haut: Vector3, r_bas: float, r_haut: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.bottom_radius = r_bas
	c.top_radius = r_haut
	var axe := haut - bas
	c.height = axe.length()
	c.radial_segments = 10
	c.material = mat
	mi.mesh = c
	mi.position = (bas + haut) / 2.0
	var y := axe.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	mi.basis = Basis(x, y, z)
	parent.add_child(mi)
	return mi


static func _boule(parent: Node3D, pos: Vector3, rayon: float, mat: Material, aplati := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = rayon
	s.height = rayon * 2.0 * aplati
	s.radial_segments = 12
	s.rings = 6
	s.material = mat
	mi.mesh = s
	mi.position = pos
	parent.add_child(mi)
	return mi


## La Mère-Racine : un tronc colossal à moitié gris, des bras-branches, un visage dans l'écorce.
## Elle regarde vers +Z. Hauteur ~5,5 m.
static func mere_racine() -> Node3D:
	var n := Node3D.new()
	n.name = "MereRacine"
	var ecorce := materiau(ECORCE)
	var grise := materiau(ECORCE_GRISE)
	var mousse := materiau(MOUSSE)
	var seve := lumineux(SEVE, 1.8)
	var M = load("res://scripts/monde/modeles.gd")
	var avec_modeles: bool = M.existe("racine_mere") and M.existe("mere_racine_tronc")
	if avec_modeles:
		# Racines-griffes (vrais modèles) qui sortent du sol autour d'elle.
		for i in 5:
			var a := TAU * i / 5.0 + 0.3
			var r: Node3D = M.instancier("racine_mere", i, {"hauteur": 2.2 + (i % 2) * 0.8})
			r.position = Vector3(cos(a), 0.0, sin(a)) * 2.3
			r.rotation.y = -a
			n.add_child(r)
		# Sa couronne : un vieil arbre tordu, à demi gagné par la cendre, qui pousse de son crâne.
		var couronne: Node3D = M.instancier("mere_racine_tronc", 0, {"hauteur": 5.5})
		couronne.position = Vector3(-0.1, 2.6, 0.1)
		n.add_child(couronne)
	# Racines au sol, en étoile.
	for i in (0 if avec_modeles else 7):
		var a := TAU * i / 7.0 + 0.3
		var d := Vector3(cos(a), 0.0, sin(a))
		_cylindre(n, Vector3(0, 0.9, 0) + d * 0.6, d * 2.6 + Vector3(0, 0.05, 0), 0.45, 0.12, grise if i % 3 == 0 else ecorce)
	# Tronc, en deux tronçons légèrement tordus : gauche brune, droite grise.
	_cylindre(n, Vector3(0, 0, 0), Vector3(0.15, 2.6, 0), 1.15, 0.85, ecorce)
	var flanc := _cylindre(n, Vector3(0.35, 0.2, -0.05), Vector3(0.45, 2.5, -0.05), 0.85, 0.65, grise)
	flanc.scale = Vector3(1.0, 1.0, 1.0)
	_cylindre(n, Vector3(0.15, 2.5, 0), Vector3(-0.1, 4.2, 0.1), 0.85, 0.55, ecorce)
	# Visage : deux yeux de sève, une bouche fendue.
	for sx in [-0.32, 0.32]:
		_boule(n, Vector3(sx, 3.05, 0.86), 0.13, seve, 0.7)
		var sourcil := _cylindre(n, Vector3(sx - 0.22, 3.30 + (0.06 if sx < 0 else -0.02), 0.84), Vector3(sx + 0.22, 3.26, 0.84), 0.07, 0.05, grise)
		sourcil.name = "Sourcil"
	var bouche := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.55, 0.10, 0.12)
	bm.material = materiau(Color(0.12, 0.09, 0.07), false)
	bouche.mesh = bm
	bouche.position = Vector3(0.0, 2.55, 0.92)
	n.add_child(bouche)
	# Bras-branches.
	for cote in [-1.0, 1.0]:
		var epaule := Vector3(0.75 * cote, 3.4, 0.1)
		var coude := Vector3(1.9 * cote, 3.0, 0.7)
		var main := Vector3(2.3 * cote, 1.6, 1.3)
		var mat: Material = grise if cote > 0 else ecorce
		_cylindre(n, epaule, coude, 0.38, 0.28, mat)
		_cylindre(n, coude, main, 0.28, 0.16, mat)
		for k in 3:
			var doigt := main + Vector3((k - 1) * 0.25 * cote, -0.55, 0.25 * (k - 1))
			_cylindre(n, main, doigt, 0.12, 0.03, mat)
	# Couronne : branches et touffes, vertes à gauche, cendre à droite.
	for i in (0 if avec_modeles else 6):
		var a := TAU * i / 6.0
		var base := Vector3(-0.1, 4.0, 0.1)
		var bout := base + Vector3(cos(a) * 1.5, 1.0 + (i % 2) * 0.4, sin(a) * 1.2)
		_cylindre(n, base, bout, 0.22, 0.08, ecorce)
		_boule(n, bout + Vector3(0, 0.2, 0), 0.75 + (i % 3) * 0.15, grise if cos(a) > 0.2 else mousse, 0.75)
	if not avec_modeles:
		_boule(n, Vector3(-0.1, 5.0, 0.1), 1.1, mousse, 0.7)
	# Veines de sève qui brillent dans l'écorce.
	for i in 4:
		var y0 := 0.6 + i * 0.55
		_cylindre(n, Vector3(-0.55 + i * 0.1, y0, 0.98), Vector3(-0.35 + i * 0.12, y0 + 0.5, 0.92), 0.035, 0.02, seve)
	return n


## Racine vive : une racine qui sort du sol et se dresse, avec une pointe de sève.
static func racine_vive() -> Node3D:
	var M = load("res://scripts/monde/modeles.gd")
	var modele: Node3D = M.instancier("racine_vive")
	if modele:
		return modele
	var n := Node3D.new()
	n.name = "RacineVive"
	var ecorce := materiau(ECORCE)
	var points := [Vector3(0, -0.1, 0), Vector3(0.15, 0.6, 0.05), Vector3(0.05, 1.2, 0.2), Vector3(-0.15, 1.7, 0.35), Vector3(-0.05, 2.0, 0.6)]
	var r := 0.32
	for i in points.size() - 1:
		_cylindre(n, points[i], points[i + 1], r, r * 0.75, ecorce)
		r *= 0.75
	_boule(n, points[-1], 0.1, lumineux(SEVE), 1.0)
	# Motte de terre au pied.
	_boule(n, Vector3.ZERO, 0.55, materiau(Color(0.30, 0.24, 0.18)), 0.35)
	return n
