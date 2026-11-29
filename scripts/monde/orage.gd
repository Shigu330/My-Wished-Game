extends RefCounted
## Décor de l'étage 6 (Le Ciel captif) : tuyaux de cuivre, pylônes, capteurs de Hesk et éclairs.

const Quetes := preload("res://scripts/systeme/quetes.gd")
const Silhouettes := preload("res://scripts/monde/silhouettes.gd")
const CUIVRE := Color(0.62, 0.40, 0.26)
const FER := Color(0.30, 0.30, 0.33)


## Un tuyau de cuivre posé au sol, de a à b, sur de petits pieds de fer.
static func tuyau(zone: Node3D, a: Vector3, b: Vector3, rayon := 0.35) -> void:
	var d := b - a
	var corps := StaticBody3D.new()
	corps.position = a + d / 2.0 + Vector3(0.0, rayon + 0.25, 0.0)
	corps.rotation.y = atan2(d.x, d.z)
	zone.add_child(corps)
	var t := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = rayon
	c.bottom_radius = rayon
	c.height = d.length()
	c.radial_segments = 12
	c.material = zone._materiau(CUIVRE)
	t.mesh = c
	t.rotation.x = PI / 2.0
	corps.add_child(t)
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = Vector3(rayon * 2.0, rayon * 2.0 + 0.5, d.length())
	col.shape = f
	corps.add_child(col)
	var n := maxi(1, int(d.length() / 4.0))
	for k in n + 1:
		var pied := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(rayon * 2.4, 0.25 + rayon, 0.2)
		bm.material = zone._materiau(FER)
		pied.mesh = bm
		pied.position = Vector3(0.0, -rayon * 0.6 - 0.1, -d.length() / 2.0 + d.length() * k / n)
		corps.add_child(pied)


## Un pylône de fer avec une boule de cuivre au sommet, où l'orage vient frapper.
static func pylone(zone: Node3D, pos: Vector3, hauteur := 7.0) -> void:
	var corps := StaticBody3D.new()
	corps.position = pos
	zone.add_child(corps)
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.12
	c.bottom_radius = 0.4
	c.height = hauteur
	c.radial_segments = 6
	c.material = zone._materiau(FER)
	m.mesh = c
	m.position.y = hauteur / 2.0
	corps.add_child(m)
	var boule := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.35
	s.height = 0.7
	s.material = Silhouettes.lumineux(Color(0.75, 0.70, 1.0), 1.2)
	boule.mesh = s
	boule.position.y = hauteur + 0.2
	corps.add_child(boule)
	var col := CollisionShape3D.new()
	var f := CylinderShape3D.new()
	f.radius = 0.4
	f.height = hauteur
	col.shape = f
	col.position.y = hauteur / 2.0
	corps.add_child(col)


## Des éclairs : une lumière violette, haut dans le ciel, qui claque de temps en temps.
static func eclairs(zone: Node3D, graine: int) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(0.78, 0.74, 1.0)
	l.light_energy = 0.0
	l.omni_range = 70.0
	l.position = Vector3(0.0, 24.0, 0.0)
	l.shadow_enabled = false
	zone.add_child(l)
	var h := RandomNumberGenerator.new()
	h.seed = graine
	var tw := zone.create_tween().set_loops()
	for k in 4:
		tw.tween_interval(h.randf_range(3.0, 7.0))
		tw.tween_property(l, "light_energy", h.randf_range(2.5, 4.5), 0.05)
		tw.tween_property(l, "light_energy", 0.3, 0.08)
		tw.tween_property(l, "light_energy", 3.0, 0.04)
		tw.tween_property(l, "light_energy", 0.0, 0.35)


## Un capteur de Hesk : une boîte de cuivre sur un pied, qui crache une bande de papier.
static func capteur(zone: Node3D, id: String, pos: Vector3) -> void:
	var corps := StaticBody3D.new()
	corps.position = pos
	zone.add_child(corps)
	var pied := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.06
	c.bottom_radius = 0.1
	c.height = 1.0
	c.material = zone._materiau(FER)
	pied.mesh = c
	pied.position.y = 0.5
	corps.add_child(pied)
	var boite := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.5, 0.4, 0.4)
	b.material = zone._materiau(CUIVRE)
	boite.mesh = b
	boite.position.y = 1.2
	corps.add_child(boite)
	var voyant := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.06
	s.height = 0.12
	var pris := Quetes.ramasse(id)
	s.material = Silhouettes.lumineux(Color(0.4, 1.0, 0.5) if not pris else Color(0.4, 0.4, 0.4), 1.6)
	voyant.mesh = s
	voyant.position = Vector3(0.0, 1.45, 0.0)
	corps.add_child(voyant)
	if pris:
		zone._ajouter_lieu("Capteur", PackedStringArray(["La boîte grésille. Tu as déjà pris sa bande de papier."]), pos, "E : regarder", Callable(), 1.8)
		return
	var ref := {}
	ref.lieu = zone._lieu_discret("Capteur de cuivre", PackedStringArray(), pos, "E : prendre le relevé", func():
		await Quetes.ramasser(zone, id, "releve_cendre", 1, "Tu ouvres la boîte. Une longue bande de papier gris en sort, couverte de courbes qui montent.")
		s.material = Silhouettes.lumineux(Color(0.4, 0.4, 0.4), 1.6)
		ref.lieu.queue_free(), 1.6, 1.8)
