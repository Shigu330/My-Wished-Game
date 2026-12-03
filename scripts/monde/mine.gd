extends RefCounted
## La roche des étages : parois de galerie, étais, rails, wagonnets, cristaux et failles,
## générés par le code (étage 3, la Fracture ; resservira aux Fournaises).

const Silhouettes := preload("res://scripts/monde/silhouettes.gd")
const SHADER_LAVE := "res://shaders/lave.gdshader"

static var _cristal := {}


## Matériau de cristal lumineux partagé (un par teinte).
static func cristal(couleur := Color(0.62, 0.89, 0.88), energie := 1.5) -> StandardMaterial3D:
	var cle := couleur.to_html() + str(energie)
	if not _cristal.has(cle):
		_cristal[cle] = Silhouettes.lumineux(couleur, energie)
	return _cristal[cle]


const FORME_CRISTAL := "res://assets/decors/cristaux_oga/cristaux_bleus.glb"
static var _forme_cristal: Mesh = null
static var _forme_cherchee := false


## Le maillage d'un cristal du pack LowPoly Crystals (Aredon, CC0), ou null s'il manque (le prisme revient).
static func forme_cristal() -> Mesh:
	if not _forme_cherchee:
		_forme_cherchee = true
		if ResourceLoader.exists(FORME_CRISTAL):
			var scene := load(FORME_CRISTAL) as PackedScene
			var racine: Node = scene.instantiate() if scene else null
			if racine:
				var mis := racine.find_children("*", "MeshInstance3D", true, false)
				if not mis.is_empty():
					_forme_cristal = (mis[0] as MeshInstance3D).mesh
				racine.free()
	return _forme_cristal


## Une grappe de cristaux qui sortent du sol, penchés, avec une petite lumière.
static func cristaux(zone: Node3D, pos: Vector3, h: RandomNumberGenerator, couleur := Color(0.62, 0.89, 0.88), nombre := 4, taille := 1.0, lumiere := true) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	zone.add_child(n)
	var mat := cristal(couleur)
	var forme := forme_cristal()
	for i in nombre:
		# Les tirages restent les mêmes qu'avec les prismes : le reste de la zone garde sa place.
		var haut := h.randf_range(0.6, 1.5) * taille
		var a := h.randf() * TAU
		var ecart := h.randf_range(0.0, 0.45) * taille
		var penche := Vector3(h.randf_range(-0.45, 0.45), h.randf() * TAU, h.randf_range(-0.45, 0.45))
		var k := MeshInstance3D.new()
		if forme:
			# P-154 lot 4 : une seule grappe taillée du pack LowPoly Crystals (CC0) par groupe (le modèle est
			# déjà une grappe : plusieurs se fondraient en bloc), un peu plus haute, posée sur sa base.
			if i > 0:
				k.free()
				continue
			var boite := forme.get_aabb()
			var s := haut * 1.3 / maxf(boite.size.y, 0.001)
			k.mesh = forme
			k.set_surface_override_material(0, mat)
			k.scale = Vector3.ONE * s
			k.position = Vector3(0.0, -boite.position.y * s, 0.0)
			k.rotation = Vector3(penche.x * 0.3, penche.y, penche.z * 0.3)
		else:
			var pm := PrismMesh.new()
			pm.size = Vector3(0.35 * taille, haut, 0.35 * taille)
			pm.material = mat
			k.mesh = pm
			k.position = Vector3(cos(a), 0.0, sin(a)) * ecart + Vector3(0.0, haut * 0.45, 0.0)
			k.rotation = penche
		k.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(k)
	if lumiere:
		var l := OmniLight3D.new()
		l.light_color = couleur
		# P-27 : depuis P-26 (lumières ponctuelles atténuées dans les shaders toon), 0,9 sur 4,5 m ne faisait
		# presque plus de flaque au sol ; les Galeries de cristal s'étaient assombries.
		l.light_energy = 1.6
		l.omni_range = 5.5 * taille
		l.shadow_enabled = false
		l.position.y = 0.8
		n.add_child(l)
	return n


## Une paroi de roche de a à b : blocs inégaux, solides, marqués sur la carte.
static func paroi(zone: Node3D, a: Vector3, b: Vector3, hauteur := 5.0, epaisseur := 2.0, couleur := Color(0.33, 0.29, 0.26)) -> void:
	var mat: Material = zone._materiau(couleur)
	var corps := StaticBody3D.new()
	zone.add_child(corps)
	var d := b - a
	var longueur := d.length()
	var angle := atan2(d.x, d.z)
	var pas := 2.2
	var k := 0.0
	var graine := absi(hash(Vector2i(roundi(a.x), roundi(a.z))))
	while k < longueur:
		var bloc := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var var_h := float((graine + int(k * 7.0)) % 5) * 0.35
		bm.size = Vector3(epaisseur + float((graine + int(k)) % 3) * 0.3, hauteur + var_h, pas + 0.5)
		bm.material = mat
		bloc.mesh = bm
		bloc.position = a + d.normalized() * (k + pas / 2.0) + Vector3(0.0, bm.size.y / 2.0, 0.0)
		bloc.rotation.y = angle + float((graine + int(k * 3.0)) % 5 - 2) * 0.06
		corps.add_child(bloc)
		k += pas
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = Vector3(epaisseur, hauteur, longueur)
	col.shape = f
	col.position = a + d / 2.0 + Vector3(0.0, hauteur / 2.0, 0.0)
	col.rotation.y = angle
	corps.add_child(col)
	zone._marquer_bati(a + d / 2.0, Vector2(absf(d.x) + epaisseur, absf(d.z) + epaisseur), couleur.darkened(0.2))


## Un étai de galerie : deux poteaux et une poutre, en travers du passage (on passe dessous).
static func etai(zone: Node3D, pos: Vector3, angle := 0.0, largeur := 3.4, hauteur := 3.2) -> void:
	var bois: Material = zone._materiau(Color(0.40, 0.29, 0.19))
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = angle
	zone.add_child(n)
	for s in [-1.0, 1.0]:
		var p := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.28, hauteur, 0.28)
		b.material = bois
		p.mesh = b
		p.position = Vector3(s * largeur / 2.0, hauteur / 2.0, 0.0)
		n.add_child(p)
	var poutre := MeshInstance3D.new()
	var bp := BoxMesh.new()
	bp.size = Vector3(largeur + 0.6, 0.3, 0.32)
	bp.material = bois
	poutre.mesh = bp
	poutre.position = Vector3(0.0, hauteur, 0.0)
	n.add_child(poutre)


## Des rails de a à b, sur traverses.
static func rails(zone: Node3D, a: Vector3, b: Vector3) -> void:
	var fer: Material = zone._materiau(Color(0.30, 0.30, 0.32), false)
	var bois: Material = zone._materiau(Color(0.34, 0.25, 0.17), false)
	var d := b - a
	var angle := atan2(d.x, d.z)
	for s in [-0.45, 0.45]:
		var r := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 0.08, d.length())
		bm.material = fer
		r.mesh = bm
		r.position = a + d / 2.0 + Vector3(0.0, 0.1, 0.0) + Vector3(cos(angle), 0.0, -sin(angle)) * s
		r.rotation.y = angle
		zone.add_child(r)
	var k := 0.4
	while k < d.length():
		var t := MeshInstance3D.new()
		var bt := BoxMesh.new()
		bt.size = Vector3(1.3, 0.06, 0.22)
		bt.material = bois
		t.mesh = bt
		t.position = a + d.normalized() * k + Vector3(0.0, 0.04, 0.0)
		t.rotation.y = angle
		zone.add_child(t)
		k += 0.9


## Un wagonnet de mine, chargé de roche (et de cristal si « charge »).
static func wagonnet(zone: Node3D, pos: Vector3, angle := 0.0, charge := true) -> void:
	var bois: Material = zone._materiau(Color(0.36, 0.27, 0.18))
	var fer: Material = zone._materiau(Color(0.26, 0.26, 0.28))
	var corps := StaticBody3D.new()
	corps.position = pos
	corps.rotation.y = angle
	zone.add_child(corps)
	var caisse := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(1.0, 0.7, 1.5)
	b.material = bois
	caisse.mesh = b
	caisse.position.y = 0.65
	corps.add_child(caisse)
	for x in [-0.5, 0.5]:
		for z in [-0.5, 0.5]:
			var roue := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.2
			c.bottom_radius = 0.2
			c.height = 0.08
			c.material = fer
			roue.mesh = c
			roue.rotation.z = PI / 2.0
			roue.position = Vector3(x, 0.22, z)
			corps.add_child(roue)
	var tas := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.55
	s.height = 0.5
	s.material = zone._materiau(Color(0.38, 0.33, 0.30))
	tas.mesh = s
	tas.position.y = 1.0
	corps.add_child(tas)
	if charge:
		var h := RandomNumberGenerator.new()
		h.seed = hash(Vector2i(roundi(pos.x * 10.0), roundi(pos.z * 10.0)))
		var c := cristaux(zone, Vector3.ZERO, h, Color(0.62, 0.89, 0.88), 3, 0.45, false)
		c.reparent(corps, false)
		c.position = Vector3(0.0, 1.05, 0.0)
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = Vector3(1.0, 1.2, 1.5)
	col.shape = f
	col.position.y = 0.6
	corps.add_child(col)


## Une faille dans le sol (ellipse noire, bords de roche) : on n'y entre pas, sauf sur les « libres »
## (mêmes formes que pour l'eau : couloirs {a, b, l} et disques {c, r}).
static func faille(zone: Node3D, centre: Vector3, rayons: Vector2, libres := [], lueur := Color(0.85, 0.45, 0.20), lave := false) -> void:
	var Eau = load("res://scripts/monde/eau.gd")
	var bord := MeshInstance3D.new()
	var cb := CylinderMesh.new()
	cb.top_radius = 1.0
	cb.bottom_radius = 1.0
	cb.height = 0.04
	cb.radial_segments = 32
	cb.material = zone._materiau(Color(0.20, 0.17, 0.15), false)
	bord.mesh = cb
	bord.scale = Vector3(rayons.x + 0.8, 1.0, rayons.y + 0.8)
	bord.position = centre + Vector3(0.0, 0.015, 0.0)
	zone.add_child(bord)
	var trou := MeshInstance3D.new()
	var ct := CylinderMesh.new()
	ct.top_radius = 1.0
	ct.bottom_radius = 1.0
	ct.height = 0.04
	ct.radial_segments = 32
	var noir := StandardMaterial3D.new()
	var ciel := not lave and lueur.v > 0.7
	noir.albedo_color = Color(1.0, 0.42, 0.12) if lave else (lueur if ciel else Color(0.02, 0.015, 0.012))
	noir.emission_enabled = true
	noir.emission = lueur
	noir.emission_energy_multiplier = 1.5 if lave else (0.45 if ciel else 0.12)
	ct.material = noir
	if lave:
		var anime := materiau_lave(lueur, hash(Vector2i(roundi(centre.x), roundi(centre.z))))
		if anime:
			ct.material = anime
	trou.mesh = ct
	trou.scale = Vector3(rayons.x, 1.0, rayons.y)
	trou.position = centre + Vector3(0.0, 0.03, 0.0)
	trou.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trou.set_meta("surface_bloquante", true)
	zone.add_child(trou)
	var dedans := func(q: Vector3) -> bool:
		return Vector2((q.x - centre.x) / rayons.x, (q.z - centre.z) / rayons.y).length() < 1.0
	Eau._fermer(zone, dedans, centre, rayons * 2.0, libres)
	zone._marquer_bati(centre, rayons * 2.0, Color(0.85, 0.35, 0.10) if lave else (Color(0.78, 0.84, 0.92) if ciel else Color(0.08, 0.06, 0.05)), absf(rayons.x - rayons.y) < 1.5)
	if lave:
		var l := OmniLight3D.new()
		l.light_color = lueur
		l.light_energy = 2.4  # P-27 (était 1,6)
		l.omni_range = maxf(rayons.x, rayons.y) * 1.6
		l.position = centre + Vector3(0.0, 1.5, 0.0)
		zone.add_child(l)


## Lave animée (shaders/lave.gdshader, textures ambientCG CC0). La coulée choisit l'une des trois laves
## selon sa place, pour que deux coulées voisines ne soient pas identiques. Rend null si un fichier manque
## (la coulée garde alors sa couleur unie).
static func materiau_lave(lueur: Color, graine := 0) -> ShaderMaterial:
	var n: String = ["001", "003", "005"][absi(graine) % 3]
	var c := "res://assets/textures/lave/lave_%s_couleur.jpg" % n
	var e := "res://assets/textures/lave/lave_%s_lueur.jpg" % n
	if not (ResourceLoader.exists(c) and ResourceLoader.exists(e)) or not ResourceLoader.exists(SHADER_LAVE):
		return null
	var m := ShaderMaterial.new()
	m.shader = load(SHADER_LAVE)
	m.set_shader_parameter("couleur_lave", load(c))
	m.set_shader_parameter("lueur_lave", load(e))
	m.set_shader_parameter("teinte", lueur)
	return m


## Une coulée de lave (faille brillante, on n'y entre pas).
static func coulee(zone: Node3D, centre: Vector3, rayons: Vector2, libres := []) -> void:
	faille(zone, centre, rayons, libres, Color(1.0, 0.38, 0.08), true)


## Une passerelle de planches au-dessus d'une faille (le passage doit être dans ses « libres »).
static func passerelle(zone: Node3D, a: Vector3, b: Vector3, largeur := 2.0) -> void:
	var Eau = load("res://scripts/monde/eau.gd")
	Eau.ponton(zone, a, b, largeur, Color(0.40, 0.30, 0.20))


## Le vide des Hauts-Vents : un trou dans l'île, et des nuages très loin dessous. On n'y entre pas.
static func vide(zone: Node3D, centre: Vector3, rayons: Vector2, libres := []) -> void:
	faille(zone, centre, rayons, libres, Color(0.80, 0.86, 0.95), false)


## Un pont de cordes et de planches au-dessus du vide (le passage doit être dans ses « libres »).
static func pont_cordes(zone: Node3D, a: Vector3, b: Vector3, largeur := 1.8) -> void:
	var Eau = load("res://scripts/monde/eau.gd")
	Eau.ponton(zone, a, b, largeur, Color(0.55, 0.44, 0.30))
	var corde: Material = zone._materiau(Color(0.62, 0.55, 0.42), false)
	var d := b - a
	var angle := atan2(d.x, d.z)
	for s in [-1.0, 1.0]:
		var c := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.05, d.length())
		bm.material = corde
		c.mesh = bm
		c.position = a + d / 2.0 + Vector3(cos(angle), 0.0, -sin(angle)) * s * largeur / 2.0 + Vector3(0.0, 0.9, 0.0)
		c.rotation.y = angle
		zone.add_child(c)
