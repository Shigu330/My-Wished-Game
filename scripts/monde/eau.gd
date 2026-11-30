extends RefCounted
## L'eau des étages : lacs, mares, cascades, pontons et pilotis, générés par le code.
## On n'entre pas dans l'eau : des colonnes invisibles la ferment, sauf sur les passages
## laissés libres (pontons, gués, îlots), donnés en « libres » :
##   {"a": Vector3, "b": Vector3, "l": largeur}  un couloir de a à b,
##   {"c": Vector3, "r": rayon}                   un disque.

const SHADER_EAU := preload("res://shaders/eau.gdshader")
const PAS := 1.6

static var _materiaux := {}


## Matériau d'eau partagé (un par teinte).
static func materiau(couleur := Color(0.10, 0.30, 0.40, 0.92), fond := Color(0.04, 0.13, 0.20)) -> ShaderMaterial:
	var cle := couleur.to_html() + fond.to_html()
	if _materiaux.has(cle):
		return _materiaux[cle]
	var m := ShaderMaterial.new()
	m.shader = SHADER_EAU
	m.set_shader_parameter("couleur", couleur)
	m.set_shader_parameter("couleur_fond", fond)
	_materiaux[cle] = m
	return m


static func _libre(p: Vector3, libres: Array) -> bool:
	for l in libres:
		if l.has("c"):
			if Vector2(p.x - l.c.x, p.z - l.c.z).length() < float(l.r):
				return true
		else:
			var a := Vector2(l.a.x, l.a.z)
			var b := Vector2(l.b.x, l.b.z)
			var q := Vector2(p.x, p.z)
			var ab := b - a
			var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
			if q.distance_to(a + ab * t) < float(l.l) / 2.0 + 0.5:
				return true
	return false


## Un lac rectangulaire (centre, taille x/z), avec une rive sombre et mouillée.
static func lac(zone: Node3D, centre: Vector3, taille: Vector2, libres := [], couleur := Color(0.10, 0.30, 0.40, 0.92), bloquer := true) -> MeshInstance3D:
	var rive := MeshInstance3D.new()
	var pr := PlaneMesh.new()
	pr.size = taille + Vector2(1.6, 1.6)
	pr.material = zone._materiau(Color(0.22, 0.25, 0.21), false)
	rive.mesh = pr
	rive.position = centre + Vector3(0.0, 0.015, 0.0)
	zone.add_child(rive)
	var eau := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = taille
	p.subdivide_width = 2
	p.subdivide_depth = 2
	p.material = materiau(couleur)
	eau.mesh = p
	eau.position = centre + Vector3(0.0, 0.05, 0.0)
	eau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eau.set_meta("surface_bloquante", true)  # on voit qu'on n'y marche pas (tests/test_murs_invisibles.gd)
	zone.add_child(eau)
	zone._marquer_bati(centre, taille, Color(0.25, 0.45, 0.62))
	if bloquer:
		_fermer(zone, func(q: Vector3) -> bool:
			return absf(q.x - centre.x) < taille.x / 2.0 - 0.4 and absf(q.z - centre.z) < taille.y / 2.0 - 0.4,
			centre, taille, libres)
	return eau


## Un lac en ellipse (rayons x/z).
static func mare(zone: Node3D, centre: Vector3, rayons: Vector2, libres := [], couleur := Color(0.10, 0.30, 0.40, 0.92), bloquer := true) -> MeshInstance3D:
	var rive := MeshInstance3D.new()
	var dr := CylinderMesh.new()
	dr.top_radius = 1.0
	dr.bottom_radius = 1.0
	dr.height = 0.02
	dr.radial_segments = 40
	dr.material = zone._materiau(Color(0.22, 0.25, 0.21), false)
	rive.mesh = dr
	rive.scale = Vector3(rayons.x + 0.8, 1.0, rayons.y + 0.8)
	rive.position = centre + Vector3(0.0, 0.012, 0.0)
	zone.add_child(rive)
	var eau := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = 1.0
	d.bottom_radius = 1.0
	d.height = 0.02
	d.radial_segments = 40
	d.material = materiau(couleur)
	eau.mesh = d
	eau.scale = Vector3(rayons.x, 1.0, rayons.y)
	eau.position = centre + Vector3(0.0, 0.05, 0.0)
	eau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eau.set_meta("surface_bloquante", true)  # on voit qu'on n'y marche pas (tests/test_murs_invisibles.gd)
	zone.add_child(eau)
	zone._marquer_bati(centre, rayons * 2.0 * 0.85, Color(0.25, 0.45, 0.62), true)
	if bloquer:
		_fermer(zone, func(q: Vector3) -> bool:
			return Vector2((q.x - centre.x) / (rayons.x - 0.5), (q.z - centre.z) / (rayons.y - 0.5)).length() < 1.0,
			centre, rayons * 2.0, libres)
	return eau


## Colonnes invisibles sur toute l'eau, sauf les passages libres.
static func _fermer(zone: Node3D, dedans: Callable, centre: Vector3, taille: Vector2, libres: Array) -> void:
	var corps := StaticBody3D.new()
	corps.name = "BordEau"
	corps.set_meta("bord_eau", true)  # voulu sans visuel : l'eau se voit (tests/test_murs_invisibles.gd)
	var x := -taille.x / 2.0
	while x <= taille.x / 2.0:
		var z := -taille.y / 2.0
		while z <= taille.y / 2.0:
			var q := centre + Vector3(x, 0.0, z)
			if dedans.call(q) and not _libre(q, libres):
				var col := CollisionShape3D.new()
				var b := BoxShape3D.new()
				b.size = Vector3(PAS + 0.1, 3.0, PAS + 0.1)
				col.shape = b
				col.position = q + Vector3(0.0, 1.5, 0.0)
				corps.add_child(col)
			z += PAS
		x += PAS
	zone.add_child(corps)


## Un ponton de planches de a à b, sur pieux (le passage doit être dans « libres » du lac).
static func ponton(zone: Node3D, a: Vector3, b: Vector3, largeur := 2.2, couleur := Color(0.46, 0.34, 0.22)) -> void:
	var bois: Material = zone._materiau(couleur)
	var bois_sombre: Material = zone._materiau(couleur.darkened(0.25))
	var dir := (b - a)
	var long := dir.length()
	var n := int(ceil(long / 0.55))
	var axe := dir.normalized()
	var ang := atan2(axe.x, axe.z)
	for k in n:
		var planche := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(largeur, 0.08, 0.48)
		bm.material = bois if k % 3 != 1 else bois_sombre
		planche.mesh = bm
		planche.position = a + axe * (0.3 + k * long / n) + Vector3(0.0, 0.14, 0.0)
		planche.rotation.y = ang
		zone.add_child(planche)
	var cote := axe.cross(Vector3.UP).normalized()
	var k2 := 0.0
	while k2 <= long:
		for s in [-1.0, 1.0]:
			var pieu := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.09
			c.bottom_radius = 0.11
			c.height = 0.9
			c.material = bois_sombre
			pieu.mesh = c
			pieu.position = a + axe * k2 + cote * s * (largeur / 2.0 - 0.1) + Vector3(0.0, 0.3, 0.0)
			zone.add_child(pieu)
		k2 += 2.4


## Une plate-forme sur pilotis (pour une maison ou une place au-dessus de l'eau).
static func pilotis(zone: Node3D, centre: Vector3, taille: Vector2, couleur := Color(0.46, 0.34, 0.22)) -> void:
	var bois: Material = zone._materiau(couleur)
	var plancher := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(taille.x, 0.16, taille.y)
	bm.material = bois
	plancher.mesh = bm
	plancher.position = centre + Vector3(0.0, 0.16, 0.0)
	zone.add_child(plancher)
	var sombre: Material = zone._materiau(couleur.darkened(0.3))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var pieu := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.12
			c.bottom_radius = 0.15
			c.height = 1.0
			c.material = sombre
			pieu.mesh = c
			pieu.position = centre + Vector3(sx * (taille.x / 2.0 - 0.2), 0.2, sz * (taille.y / 2.0 - 0.2))
			zone.add_child(pieu)


## Une chute d'eau qui tombe de haut (filet lumineux) dans un bassin.
static func cascade(zone: Node3D, pos: Vector3, largeur := 1.5, hauteur := 12.0) -> void:
	var chute := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(largeur, hauteur, 0.3)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.78, 0.92, 0.97, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(0.55, 0.80, 0.90)
	m.emission_energy_multiplier = 0.5
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = m
	chute.mesh = bm
	chute.position = pos + Vector3(0.0, hauteur / 2.0, 0.0)
	chute.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zone.add_child(chute)
	var ecume := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = largeur * 0.8
	s.height = 0.6
	var me := StandardMaterial3D.new()
	me.albedo_color = Color(0.92, 0.97, 1.0, 0.7)
	me.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s.material = me
	ecume.mesh = s
	ecume.position = pos + Vector3(0.0, 0.1, 0.0)
	zone.add_child(ecume)


## Roseaux en touffe.
static func roseaux(zone: Node3D, pos: Vector3, h: RandomNumberGenerator) -> void:
	var m: Material = zone._materiau(Color(0.42, 0.52, 0.28), false)
	for k in h.randi_range(4, 7):
		var r := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.01
		c.bottom_radius = 0.035
		c.height = h.randf_range(0.9, 1.6)
		c.radial_segments = 4
		c.material = m
		r.mesh = c
		r.position = pos + Vector3(h.randf_range(-0.35, 0.35), c.height / 2.0, h.randf_range(-0.35, 0.35))
		r.rotation = Vector3(h.randf_range(-0.15, 0.15), 0.0, h.randf_range(-0.15, 0.15))
		zone.add_child(r)
