extends RefCounted
## La vie des zones, en formes simples et gratuites : herbes, fleurs, oiseaux qui tournent,
## papillons, lucioles, bêtes paisibles qui se promènent, et la lisière au-delà des bords
## (arbres serrés, rochers, sol qui continue) pour que la carte ne finisse pas dans le vide.
## Chaque zone règle les quantités dans sa variable « vie » (voir zone_base.gd).

const Silhouettes := preload("res://scripts/monde/silhouettes.gd")
const Modeles := preload("res://scripts/monde/modeles.gd")

## Réglages par défaut d'une zone en plein air.
const DEFAUT := {
	"herbes": 520, "fleurs": 70, "plantes": 40, "oiseaux": 3, "papillons": 5, "lucioles": 0, "betes": 2,
	"lisiere": true, "couleur_herbe": Color(0.30, 0.46, 0.26), "couleur_feuillage": Color(0.22, 0.38, 0.25),
	"couleur_feuillage_2": Color(0.28, 0.44, 0.27), "fleurs_couleurs": [Color(0.95, 0.92, 0.80), Color(0.95, 0.78, 0.32), Color(0.70, 0.55, 0.88)],
}


static func reglages(zone) -> Dictionary:
	var r := DEFAUT.duplicate()
	var propres: Dictionary = zone.get("vie") if zone.get("vie") is Dictionary else {}
	for k in propres:
		r[k] = propres[k]
	return r


## Peuple la zone. hasard : graine fixe, pour que la zone soit la même à chaque fois.
static func peupler(zone: Node3D, graine: int) -> void:
	var r := reglages(zone)
	var h := RandomNumberGenerator.new()
	h.seed = graine
	if r.lisiere:
		_lisiere(zone, r, h)
	_herbes(zone, r, h)
	_fleurs(zone, r, h)
	_plantes(zone, r, h)
	for i in int(r.oiseaux):
		_oiseau(zone, h)
	for i in int(r.papillons):
		_papillon(zone, r, h)
	for i in int(r.lucioles):
		_luciole(zone, h)
	for i in int(r.betes):
		_bete(zone, h, "lapin" if i % 2 == 0 else "cerf")


# --- Placement ---

## Un point libre du sol : hors des chemins, des bâtiments et loin des bords.
static func _point_libre(zone, h: RandomNumberGenerator, marge := 2.0) -> Vector3:
	var demi: float = zone.taille_terrain / 2.0 - marge
	for essai in 12:
		var p := Vector3(h.randf_range(-demi, demi), 0.0, h.randf_range(-demi, demi))
		if _libre(zone, p):
			return p
	return Vector3(INF, 0, INF)


static func _libre(zone, p: Vector3) -> bool:
	for e in zone.carte:
		if not e.has("pos"):
			continue
		var c: Vector3 = e.pos
		match e.type:
			"bande", "bati":
				var t: Vector2 = e.taille
				if absf(p.x - c.x) < t.x / 2.0 + 0.3 and absf(p.z - c.z) < t.y / 2.0 + 0.3:
					return false
			"arbre", "roche":
				if Vector2(p.x - c.x, p.z - c.z).length() < float(e.rayon) * 0.6:
					return false
	return true


static func _multi(zone: Node3D, mesh: Mesh, transforms: Array) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zone.add_child(mi)


## Pose un modèle du catalogue en MultiMesh : « places » = [[variante, transformation], …].
## Rend faux si le modèle manque (l'appelant garde ses formes simples).
static func _multi_modele(zone: Node3D, nom: String, places: Array, reglages := {}) -> bool:
	var nb := Modeles.nb_variantes(nom)
	if nb == 0:
		return false
	var reg := reglages.duplicate()
	reg["estompable"] = false
	var par_variante: Array = []
	for v in nb:
		par_variante.append([])
	for p in places:
		par_variante[int(p[0]) % nb].append(p[1])
	for v in nb:
		if par_variante[v].is_empty():
			continue
		for paire in Modeles.maillages(nom, v, reg):
			var local: Transform3D = paire[1]
			var liste: Array = []
			for t in par_variante[v]:
				liste.append((t as Transform3D) * local)
			_multi(zone, paire[0], liste)
	return true


## Désaturation d'après une couleur de zone : le vert franc reste vert, la cendre grise.
static func _gris_de(c: Color) -> float:
	return clampf((0.32 - c.s) / 0.22, 0.0, 0.9)


# --- Sol : herbes et fleurs ---

static func _herbes(zone: Node3D, r: Dictionary, h: RandomNumberGenerator) -> void:
	if Modeles.existe("herbe"):
		var places: Array = []
		for i in int(r.herbes):
			var p := _point_libre(zone, h, 1.0)
			if p.x == INF:
				continue
			var s := h.randf_range(0.7, 1.3)
			places.append([h.randi(), Transform3D(Basis(Vector3.UP, h.randf() * TAU).scaled(Vector3.ONE * s), p)])
		_multi_modele(zone, "herbe", places, {"gris": _gris_de(r.couleur_herbe)})
		return
	var touffe := CylinderMesh.new()
	touffe.top_radius = 0.0
	touffe.bottom_radius = 0.07
	touffe.height = 0.38
	touffe.radial_segments = 3
	touffe.rings = 1
	touffe.material = Silhouettes.materiau(r.couleur_herbe, false)
	var liste: Array = []
	for i in int(r.herbes):
		var p := _point_libre(zone, h, 1.0)
		if p.x == INF:
			continue
		# Une touffe = trois brins penchés.
		for k in 3:
			var b := Basis(Vector3.UP, h.randf() * TAU) * Basis(Vector3.RIGHT, h.randf_range(-0.35, 0.35))
			var s := h.randf_range(0.7, 1.3)
			liste.append(Transform3D(b.scaled(Vector3(1, s, 1)), p + Vector3(h.randf_range(-0.12, 0.12), 0.17 * s, h.randf_range(-0.12, 0.12))))
	_multi(zone, touffe, liste)


static func _fleurs(zone: Node3D, r: Dictionary, h: RandomNumberGenerator) -> void:
	var couleurs: Array = r.fleurs_couleurs
	if couleurs.is_empty() or int(r.fleurs) <= 0:
		return
	if Modeles.existe("fleurs"):
		var places: Array = []
		for i in int(r.fleurs):
			var p := _point_libre(zone, h, 1.5)
			if p.x == INF:
				continue
			var s := h.randf_range(0.8, 1.2)
			places.append([h.randi(), Transform3D(Basis(Vector3.UP, h.randf() * TAU).scaled(Vector3.ONE * s), p)])
		_multi_modele(zone, "fleurs", places, {"gris": _gris_de(r.couleur_herbe) * 0.6})
		return
	var par_couleur: Array = []
	for c in couleurs:
		par_couleur.append([])
	for i in int(r.fleurs):
		var p := _point_libre(zone, h, 1.5)
		if p.x == INF:
			continue
		var k := h.randi_range(0, couleurs.size() - 1)
		# Petits bouquets de 2 à 4 fleurs.
		for n in h.randi_range(2, 4):
			par_couleur[k].append(Transform3D(Basis(), p + Vector3(h.randf_range(-0.3, 0.3), 0.22, h.randf_range(-0.3, 0.3))))
	for k in couleurs.size():
		var s := SphereMesh.new()
		s.radius = 0.06
		s.height = 0.09
		s.radial_segments = 6
		s.rings = 3
		s.material = Silhouettes.materiau(couleurs[k], false)
		_multi(zone, s, par_couleur[k])


## Buissons, fougères, champignons et cailloux semés hors des chemins.
static func _plantes(zone: Node3D, r: Dictionary, h: RandomNumberGenerator) -> void:
	var gris := _gris_de(r.couleur_herbe)
	var sortes := {"buisson": [], "fougere": [], "champignons": [], "caillou": []}
	for i in int(r.plantes):
		var p := _point_libre(zone, h, 2.0)
		if p.x == INF or (zone.has_method("pres_du_coeur") and zone.pres_du_coeur(p, 2.0)):
			continue
		var tirage := h.randf()
		var sorte := "buisson" if tirage < 0.35 else ("fougere" if tirage < 0.7 else ("champignons" if tirage < 0.85 else "caillou"))
		var s := h.randf_range(0.75, 1.35)
		sortes[sorte].append([h.randi(), Transform3D(Basis(Vector3.UP, h.randf() * TAU).scaled(Vector3.ONE * s), p)])
	for sorte in sortes:
		_multi_modele(zone, sorte, sortes[sorte], {"gris": gris * (0.3 if sorte == "caillou" else 1.0)})


# --- Lisière : ce qu'on voit au-delà des bords ---

static func _lisiere(zone: Node3D, r: Dictionary, h: RandomNumberGenerator) -> void:
	var demi: float = zone.taille_terrain / 2.0
	var cotes: Array = zone.cotes_exterieurs()
	if cotes.is_empty():
		return
	var tronc := CylinderMesh.new()
	tronc.top_radius = 0.16
	tronc.bottom_radius = 0.24
	tronc.height = 1.6
	tronc.radial_segments = 7
	tronc.material = Silhouettes.materiau(Color(0.34, 0.25, 0.18))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 2.8
	cone.radial_segments = 8
	var cone_2 := cone.duplicate() as CylinderMesh
	cone.material = Silhouettes.materiau(r.couleur_feuillage)
	cone_2.material = Silhouettes.materiau(r.couleur_feuillage_2)
	var roche := SphereMesh.new()
	roche.radius = 0.8
	roche.height = 1.0
	roche.radial_segments = 7
	roche.rings = 4
	roche.material = Silhouettes.materiau(Color(0.48, 0.48, 0.50))
	var troncs: Array = []
	var cones: Array = []
	var cones_2: Array = []
	var roches: Array = []
	var sol_mat := Silhouettes.materiau((zone.couleur_sol as Color).darkened(0.12), false)
	for cote in cotes:
		# Le sol continue sur 14 m au-delà du bord (dans un étage, son sol continu s'en charge).
		var bande := MeshInstance3D.new()
		var plan := PlaneMesh.new()
		# Le long d'un bord, on ne déborde aux coins que si l'autre côté est aussi dans le vide
		# (sinon on empiéterait sur le tronçon voisin).
		var bouts := ["ouest", "est"] if cote == "nord" or cote == "sud" else ["nord", "sud"]
		var avant: float = 14.0 if bouts[0] in cotes else 0.0
		var apres: float = 14.0 if bouts[1] in cotes else 0.0
		var long: float = zone.taille_terrain + avant + apres
		plan.size = Vector2(long, 14.0) if cote == "nord" or cote == "sud" else Vector2(14.0, long)
		plan.material = sol_mat
		bande.mesh = plan
		bande.position = _hors(cote, demi + 7.0, (apres - avant) / 2.0) + Vector3(0.0, -0.03, 0.0)
		if zone.get("etage_parent") == null:
			zone.add_child(bande)
		else:
			bande.free()
		# Trois rangs d'arbres serrés, en quinconce.
		var k := -demi - minf(avant, 6.0)
		while k <= demi + minf(apres, 6.0) - 1.3:
			for rang in 3:
				var d := demi + 1.6 + rang * 2.6 + h.randf_range(-0.6, 0.6)
				var p := _hors(cote, d, k + (1.3 if rang % 2 == 1 else 0.0) + h.randf_range(-0.5, 0.5))
				var t := h.randf_range(0.8, 1.35)
				var b := Basis(Vector3.UP, h.randf() * TAU).scaled(Vector3.ONE * t)
				troncs.append(Transform3D(b, p + Vector3(0.0, 0.8 * t, 0.0)))
				(cones if h.randf() < 0.6 else cones_2).append(Transform3D(b, p + Vector3(0.0, 2.6 * t, 0.0)))
				if h.randf() < 0.12:
					var rs := h.randf_range(0.5, 1.2)
					roches.append(Transform3D(Basis().scaled(Vector3(rs, rs * 0.7, rs)), _hors(cote, demi + 0.9, k + 1.0) + Vector3(0.0, 0.2, 0.0)))
			k += 2.6
	# Vrais arbres du catalogue s'il y en a : feuillus et pins, ou bois mort dans la cendre.
	var gris := _gris_de(r.couleur_feuillage)
	var arbres: Array = []
	var pins: Array = []
	for i in troncs.size():
		var t: Transform3D = troncs[i]
		var base := Transform3D(t.basis, Vector3(t.origin.x, 0.0, t.origin.z))
		(arbres if i % 3 != 0 else pins).append([h.randi(), base])
	var avec_modeles := false
	if gris > 0.4:
		avec_modeles = _multi_modele(zone, "arbre_mort", arbres, {"gris": gris, "hauteur": 5.0}) \
			and _multi_modele(zone, "arbre_tordu", pins, {"gris": gris, "hauteur": 5.5})
	else:
		avec_modeles = _multi_modele(zone, "arbre", arbres, {"hauteur": 5.0}) \
			and _multi_modele(zone, "pin", pins, {"hauteur": 6.5})
	if avec_modeles:
		var pierres: Array = []
		for t in roches:
			pierres.append([h.randi(), Transform3D((t as Transform3D).basis, (t as Transform3D).origin - Vector3(0.0, 0.2, 0.0))])
		_multi_modele(zone, "rocher", pierres, {"hauteur": 1.2})
		return
	_multi(zone, tronc, troncs)
	_multi(zone, cone, cones)
	_multi(zone, cone_2, cones_2)
	_multi(zone, roche, roches)


## Point à la distance « d » du centre, du côté « cote », décalé de « k » le long du bord.
static func _hors(cote: String, d: float, k: float) -> Vector3:
	match cote:
		"nord":
			return Vector3(k, 0.0, -d)
		"sud":
			return Vector3(k, 0.0, d)
		"ouest":
			return Vector3(-d, 0.0, k)
	return Vector3(d, 0.0, k)


# --- Bêtes et petites vies ---

## Un oiseau qui tourne haut au-dessus de la zone en battant des ailes.
static func _oiseau(zone: Node3D, h: RandomNumberGenerator) -> void:
	var pivot := Node3D.new()
	var demi: float = zone.taille_terrain / 2.0 - 6.0
	pivot.position = Vector3(h.randf_range(-demi, demi), h.randf_range(9.0, 14.0), h.randf_range(-demi, demi))
	zone.add_child(pivot)
	var oiseau := Node3D.new()
	var rayon := h.randf_range(5.0, 10.0)
	oiseau.position = Vector3(rayon, 0.0, 0.0)
	pivot.add_child(oiseau)
	var mat := Silhouettes.materiau(Color(0.20, 0.19, 0.22), false)
	var corps := MeshInstance3D.new()
	var bc := BoxMesh.new()
	bc.size = Vector3(0.12, 0.10, 0.40)
	bc.material = mat
	corps.mesh = bc
	oiseau.add_child(corps)
	for cote in [-1.0, 1.0]:
		var aile_pivot := Node3D.new()
		oiseau.add_child(aile_pivot)
		var aile := MeshInstance3D.new()
		var ba := BoxMesh.new()
		ba.size = Vector3(0.45, 0.02, 0.18)
		ba.material = mat
		aile.mesh = ba
		aile.position = Vector3(cote * 0.24, 0.0, 0.0)
		aile_pivot.add_child(aile)
		var bat := aile_pivot.create_tween().set_loops()
		bat.tween_property(aile_pivot, "rotation:z", cote * 0.6, 0.22).set_trans(Tween.TRANS_SINE)
		bat.tween_property(aile_pivot, "rotation:z", -cote * 0.4, 0.22).set_trans(Tween.TRANS_SINE)
	var duree := h.randf_range(14.0, 22.0)
	var sens := 1.0 if h.randf() < 0.5 else -1.0
	oiseau.rotation.y = 0.0 if sens > 0 else PI
	var tour := pivot.create_tween().set_loops()
	tour.tween_property(pivot, "rotation:y", sens * TAU, duree).from(0.0)


## Un papillon qui volette près du sol.
static func _papillon(zone: Node3D, r: Dictionary, h: RandomNumberGenerator) -> void:
	var p := _point_libre(zone, h, 3.0)
	if p.x == INF:
		return
	var pivot := Node3D.new()
	pivot.position = p + Vector3(0.0, 0.8, 0.0)
	zone.add_child(pivot)
	var pap := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.10)
	var couleurs: Array = r.fleurs_couleurs
	var m := StandardMaterial3D.new()
	m.albedo_color = couleurs[h.randi_range(0, couleurs.size() - 1)] if not couleurs.is_empty() else Color.WHITE
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	pap.mesh = q
	pap.position = Vector3(h.randf_range(0.8, 1.8), 0.0, 0.0)
	pap.rotation.x = -PI / 2.0
	pivot.add_child(pap)
	var bat := pap.create_tween().set_loops()
	bat.tween_property(pap, "scale:x", 0.2, 0.12)
	bat.tween_property(pap, "scale:x", 1.0, 0.12)
	var tour := pivot.create_tween().set_loops()
	tour.tween_property(pivot, "rotation:y", TAU, h.randf_range(5.0, 9.0)).from(0.0)
	var monte := pivot.create_tween().set_loops()
	monte.tween_property(pivot, "position:y", pivot.position.y + 0.4, 1.3).set_trans(Tween.TRANS_SINE)
	monte.tween_property(pivot, "position:y", pivot.position.y, 1.3).set_trans(Tween.TRANS_SINE)


## Une luciole : un point de lumière qui flotte (Montée, sous-bois).
static func _luciole(zone: Node3D, h: RandomNumberGenerator) -> void:
	var demi: float = zone.taille_terrain / 2.0 - 4.0
	var l := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.05
	s.height = 0.1
	s.radial_segments = 6
	s.rings = 3
	s.material = Silhouettes.lumineux(Color(0.85, 1.0, 0.6), 3.0)
	l.mesh = s
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var base := Vector3(h.randf_range(-demi, demi), h.randf_range(0.6, 3.0), h.randf_range(-demi, demi))
	l.position = base
	zone.add_child(l)
	var t := l.create_tween().set_loops()
	for k in 3:
		t.tween_property(l, "position", base + Vector3(h.randf_range(-1.5, 1.5), h.randf_range(-0.5, 0.8), h.randf_range(-1.5, 1.5)), h.randf_range(1.5, 3.0)).set_trans(Tween.TRANS_SINE)
	t.tween_property(l, "position", base, 2.0).set_trans(Tween.TRANS_SINE)


## Une bête paisible (lapin, cerf) qui se promène entre quelques points, en s'arrêtant brouter.
static func _bete(zone: Node3D, h: RandomNumberGenerator, espece: String) -> void:
	var points: Array = []
	var p0 := _point_libre(zone, h, 5.0)
	if p0.x == INF:
		return
	points.append(p0)
	for k in 3:
		var p := p0 + Vector3(h.randf_range(-7.0, 7.0), 0.0, h.randf_range(-7.0, 7.0))
		var demi: float = zone.taille_terrain / 2.0 - 3.0
		p.x = clampf(p.x, -demi, demi)
		p.z = clampf(p.z, -demi, demi)
		points.append(p)
	var b: Node3D = Modeles.instancier("lapin" if espece == "lapin" else "biche", h.randi())
	var anime := b != null
	if b == null:
		b = lapin() if espece == "lapin" else cerf()
	b.position = p0
	zone.add_child(b)
	var vitesse := 2.2 if espece == "lapin" else 1.4
	var t := b.create_tween().set_loops()
	for k in points.size():
		var de: Vector3 = points[k]
		var vers: Vector3 = points[(k + 1) % points.size()]
		var angle := atan2(vers.x - de.x, vers.z - de.z)
		t.tween_property(b, "rotation:y", angle, 0.4)
		if anime:
			var role := "Walk" if espece == "cerf" else "Run"
			t.tween_callback(func(): Modeles.jouer(b, role))
		t.tween_property(b, "position", vers, de.distance_to(vers) / vitesse)
		if anime:
			t.tween_callback(func(): Modeles.jouer(b, "Idle"))
		t.tween_interval(h.randf_range(2.0, 5.0))  # broute


static func lapin() -> Node3D:
	var n := Node3D.new()
	n.name = "Lapin"
	var m := Silhouettes.materiau(Color(0.55, 0.45, 0.36))
	var corps := Silhouettes._boule(n, Vector3(0.0, 0.18, 0.0), 0.17, m, 0.8)
	corps.scale = Vector3(1.0, 1.0, 1.3)
	Silhouettes._boule(n, Vector3(0.0, 0.32, 0.2), 0.11, m, 1.0)
	for cote in [-1.0, 1.0]:
		Silhouettes._cylindre(n, Vector3(cote * 0.04, 0.38, 0.2), Vector3(cote * 0.06, 0.56, 0.16), 0.03, 0.02, m)
	Silhouettes._boule(n, Vector3(0.0, 0.22, -0.22), 0.05, Silhouettes.materiau(Color(0.92, 0.9, 0.86)), 1.0)
	return n


static func cerf() -> Node3D:
	var n := Node3D.new()
	n.name = "Cerf"
	var m := Silhouettes.materiau(Color(0.55, 0.38, 0.24))
	var corps := Silhouettes._boule(n, Vector3(0.0, 1.0, 0.0), 0.32, m, 1.0)
	corps.scale = Vector3(0.9, 0.9, 1.8)
	for x in [-0.15, 0.15]:
		for z in [-0.4, 0.4]:
			Silhouettes._cylindre(n, Vector3(x, 0.95, z), Vector3(x, 0.0, z), 0.05, 0.035, m)
	Silhouettes._cylindre(n, Vector3(0.0, 1.1, 0.45), Vector3(0.0, 1.55, 0.7), 0.1, 0.08, m)
	Silhouettes._boule(n, Vector3(0.0, 1.6, 0.82), 0.12, m, 1.0).scale = Vector3(0.9, 0.9, 1.4)
	var bois := Silhouettes.materiau(Color(0.80, 0.74, 0.62))
	for cote in [-1.0, 1.0]:
		Silhouettes._cylindre(n, Vector3(cote * 0.06, 1.7, 0.75), Vector3(cote * 0.25, 2.05, 0.65), 0.025, 0.015, bois)
		Silhouettes._cylindre(n, Vector3(cote * 0.17, 1.9, 0.7), Vector3(cote * 0.12, 2.1, 0.85), 0.018, 0.01, bois)
	return n
