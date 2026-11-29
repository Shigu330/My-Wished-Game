extends RefCounted
## Apparence d'une créature évoluée (stade 2 : Éveil, stade 3 : Forme).
## Trois couches, du corps vers l'extérieur :
##  1. une surcouche sur le modèle : liseré lumineux, fissures rouges pour le Chaos ;
##  2. les ornements de son élément (flammes, cristaux, ailes de vent, cornes…), plus grands à la Forme ;
##  3. l'aura de l'alignement de son maître : Bon (auréole, poussière d'or, ailes de lumière),
##     Neutre (anneaux de runes de l'élément), Chaos (fumée sombre, épines, sceau rouge au sol).
## Les ornements 3D téléchargés (assets/creatures/ornements/*.glb) remplacent les formes
## procédurales quand ils existent ; sinon tout est construit ici, sans fichier.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const Modeles := preload("res://scripts/monde/modeles.gd")
const SHADER := preload("res://shaders/aura_evolution.gdshader")
const DOSSIER_ORNEMENTS := "res://assets/creatures/ornements/"

const C_OR := Color(1.0, 0.84, 0.42)
const C_CHAOS := Color(0.86, 0.10, 0.22)
const C_FUMEE := Color(0.16, 0.05, 0.20)


## Point d'entrée. « bete » : la racine rendue par Modeles.instancier (modèle tourné vers +Z).
static func appliquer(bete: Node3D, stade: int, elements: Array, alignement: String, legendaire := false) -> void:
	if stade < 2 or bete == null or bete.get_child_count() == 0:
		return
	var modele := bete.get_child(0) as Node3D
	var b := Modeles.englobant(modele)
	if b.size.y < 0.01:
		return
	var el := str(elements[0]) if not elements.is_empty() else "neutre"
	var el2 := str(elements[1]) if elements.size() > 1 else ""
	var forme := stade >= 3
	var ornements := Node3D.new()
	ornements.name = "Evolution"
	bete.add_child(ornements)
	_surcouche(modele, el, alignement, forme)
	if el != "neutre":
		_element(ornements, b, el, forme, alignement)
	if el2 != "" and el2 != "neutre" and el2 != el:
		_element(ornements, b, el2, false, alignement)
	if forme:
		_signature(ornements, b, cle_forme(elements), legendaire)
	match alignement:
		"bon":
			_aura_bon(ornements, b, el, forme)
		"chaos":
			_aura_chaos(ornements, b, el, forme)
		_:
			_aura_neutre(ornements, b, el, forme)


## Clé de la forme dans formes.json : « eau+feu » (paire triée), « pure_feu » pour une forme Pure.
static func cle_forme(elements: Array) -> String:
	var els: Array = []
	for e in elements:
		if str(e) != "neutre" and not str(e) in els:
			els.append(str(e))
	if els.is_empty():
		return "voie_neutre"
	if els.size() == 1:
		return "pure_" + els[0]
	var paire := [els[0], els[1]]
	paire.sort()
	return "%s+%s" % paire


## Apparence propre à chaque forme (formes.json › formes/pures › visuel), et couronne des légendaires.
## Vocabulaire : particules, arcs, prismes, orbites, voile, anneau, lumiere (voir docs/MODDING.md).
static func _signature(o: Node3D, b: AABB, cle: String, legendaire: bool) -> void:
	var f: Dictionary = Donnees.entree("formes", "formes", cle)
	if f.is_empty():
		f = Donnees.entree("formes", "pures", cle)
	var v: Dictionary = f.get("visuel", {})
	var h := b.size.y
	var r := _rayon(b)
	var centre := b.get_center()
	for pa in v.get("particules", []):
		var cols: Array = (pa.get("couleurs", ["#ffffff"]) as Array).map(func(x): return Color(str(x)))
		var pos := _lieu(b, str(pa.get("ou", "corps")))
		var g: Array = pa.get("gravite", [0.0, 0.5, 0.0])
		var vit: Array = pa.get("vitesse", [0.2, 0.5])
		_particules(o, pos, int(pa.get("nombre", 14)), float(pa.get("vie", 1.6)), cols, float(pa.get("taille", 0.07)) * maxf(h, 0.6),
			r * float(pa.get("rayon", 0.9)), Vector2(float(vit[0]), float(vit[1])), Vector3(float(g[0]), float(g[1]), float(g[2])), bool(pa.get("additif", true)))
	if v.has("arcs"):
		_arcs(o, b, Color(str(v.arcs.get("couleur", "#ffffff"))), int(v.arcs.get("nombre", 2)))
	if v.has("prismes"):
		var pr: Dictionary = v.prismes
		var mat := _matiere(Color(str(pr.get("couleur", "#9fe3e0"))), float(pr.get("eclat", 0.8)))
		var n := int(pr.get("nombre", 5))
		var dos := _dos(b)
		for i in n:
			var t := (float(i) / maxf(1.0, n - 1)) - 0.5
			_prisme(o, dos + Vector3(t * b.size.x * 0.5, -h * 0.06, -t * t * b.size.z * 0.3), h * float(pr.get("hauteur", 0.22)) * (1.0 - absf(t) * 0.6),
				h * 0.045, mat, int(pr.get("cotes", 5)), Vector3(-0.35, 0.0, t * 1.1))
	if v.has("orbites"):
		var orb: Dictionary = v.orbites
		var pivot := Node3D.new()
		pivot.position = Vector3(centre.x, h * float(orb.get("hauteur", 0.6)), centre.z)
		o.add_child(pivot)
		var mat := _lumiere(Color(str(orb.get("couleur", "#ffffff"))), 2.5)
		var n := int(orb.get("nombre", 3))
		for i in n:
			var mi := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = h * float(orb.get("taille", 0.05))
			sp.height = sp.radius * 2.0
			sp.material = mat
			mi.mesh = sp
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var a := TAU * i / n
			mi.position = Vector3(cos(a), 0.15 * sin(a * 2.0), sin(a)) * r * 1.35
			pivot.add_child(mi)
		_tourner(pivot, float(orb.get("duree", 3.0)))
	if v.has("voile"):
		var vo: Dictionary = v.voile
		var mi := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = maxf(r, h * 0.5) * float(vo.get("taille", 1.15))
		sp.height = sp.radius * 2.0
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(Color(str(vo.get("couleur", "#ffffff"))), float(vo.get("alpha", 0.12)))
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		sp.material = m
		mi.mesh = sp
		mi.position = Vector3(centre.x, h * 0.5, centre.z)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		o.add_child(mi)
	if v.has("anneau"):
		var an := _anneau(o, Vector3(centre.x, h * float(v.anneau.get("hauteur", 0.03)), centre.z), r * 1.3, 0.03, _lumiere(Color(str(v.anneau.get("couleur", "#ffffff"))), 2.0, 0.85))
		_tourner(an, float(v.anneau.get("duree", 5.0)))
	if v.has("lumiere"):
		var l := OmniLight3D.new()
		l.light_color = Color(str(v.lumiere))
		l.light_energy = 0.8
		l.omni_range = 2.0 + h
		l.position = Vector3(centre.x, h * 0.6, centre.z)
		o.add_child(l)
	if legendaire:
		# Couronne de cristaux d'or qui flotte au-dessus de la tête, et pluie d'étincelles dorées.
		var couronne := Node3D.new()
		couronne.position = _tete(b) + Vector3(0, h * 0.32, 0)
		o.add_child(couronne)
		var mat := _matiere(C_OR, 1.4)
		for i in 7:
			var a := TAU * i / 7.0
			_prisme(couronne, Vector3(cos(a), 0.0, sin(a)) * h * 0.12, h * (0.12 if i % 2 == 0 else 0.08), h * 0.025, mat, 4)
		_tourner(couronne, 6.0)
		_flotter(couronne, h * 0.03, 1.4)
		_particules(o, Vector3(centre.x, h * 1.1, centre.z), 16, 2.0, [Color(1, 1, 0.9), C_OR], 0.05 * maxf(h, 0.6), r * 1.2, Vector2(0.05, 0.15), Vector3(0, -0.4, 0))


static func _lieu(b: AABB, ou: String) -> Vector3:
	match ou:
		"sol":
			return Vector3(b.get_center().x, 0.05, b.get_center().z)
		"tete":
			return _tete(b)
		"dos":
			return _dos(b)
		"queue":
			return _queue(b)
		"dessus":
			return Vector3(b.get_center().x, b.end.y + b.size.y * 0.2, b.get_center().z)
	return Vector3(b.get_center().x, b.size.y * 0.5, b.get_center().z)


# --- Repères sur le corps (le modèle regarde vers +Z) ---

static func _tete(b: AABB) -> Vector3:
	return Vector3(b.get_center().x, b.position.y + b.size.y * 0.86, b.end.z - b.size.z * 0.14)


static func _dos(b: AABB) -> Vector3:
	return Vector3(b.get_center().x, b.end.y - b.size.y * 0.08, b.get_center().z - b.size.z * 0.05)


static func _queue(b: AABB) -> Vector3:
	return Vector3(b.get_center().x, b.position.y + b.size.y * 0.62, b.position.z + b.size.z * 0.06)


static func _rayon(b: AABB) -> float:
	return maxf(b.size.x, b.size.z) * 0.5


static func _couleur(el: String) -> Color:
	return Elements.couleur(el) if el != "neutre" else Color(0.95, 0.88, 0.62)


# --- 1. Surcouche du modèle ---

static func _surcouche(modele: Node3D, el: String, alignement: String, forme: bool) -> void:
	var coul := C_OR if alignement == "bon" else (C_CHAOS if alignement == "chaos" else _couleur(el))
	for x in modele.find_children("*", "MeshInstance3D", true, false):
		var mi := x as MeshInstance3D
		if mi.mesh == null:
			continue
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("couleur", coul)
		m.set_shader_parameter("force", 1.5 if forme else 0.9)
		m.set_shader_parameter("puissance", 2.0 if forme else 2.6)
		m.set_shader_parameter("pulsation", 3.2 if alignement == "chaos" else 1.6)
		if alignement == "chaos":
			m.set_shader_parameter("fissures", 1.4 if forme else 0.8)
			m.set_shader_parameter("frequence", 9.0 / maxf(mi.mesh.get_aabb().size.length(), 0.001))
		mi.material_overlay = m


# --- Matériaux et formes de base ---

static func _lumiere(coul: Color, energie := 2.0, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(coul.lightened(0.25), alpha)
	m.emission_enabled = true
	m.emission = coul
	m.emission_energy_multiplier = energie
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


static func _matiere(coul: Color, eclat := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = coul
	m.roughness = 0.35
	m.emission_enabled = true
	m.emission = coul
	m.emission_energy_multiplier = eclat
	return m


## Particules en billboard additif, couleur qui s'éteint en fin de vie.
static func _particules(parent: Node3D, pos: Vector3, nombre: int, vie: float, couleurs: Array, taille: float,
		rayon: float, vitesse: Vector2, gravite := Vector3(0, 0.5, 0), additif := true) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = nombre
	p.lifetime = vie
	p.position = pos
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = rayon
	p.direction = Vector3.UP
	p.spread = 30.0
	p.gravity = gravite
	p.initial_velocity_min = vitesse.x
	p.initial_velocity_max = vitesse.y
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var courbe := Curve.new()
	courbe.add_point(Vector2(0.0, 0.3))
	courbe.add_point(Vector2(0.2, 1.0))
	courbe.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = courbe
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([couleurs[0], Color(couleurs[-1], 0.0)])
	if couleurs.size() > 2:
		g.add_point(0.5, couleurs[1])
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(taille, taille)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additif else BaseMaterial3D.BLEND_MODE_MIX
	m.albedo_texture = _tache()
	q.material = m
	p.mesh = q
	parent.add_child(p)
	return p


static var _tache_cache: Texture2D


## Tache ronde et douce (dégradé radial) pour les particules.
static func _tache() -> Texture2D:
	if _tache_cache == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_tache_cache = t
	return _tache_cache


static func _prisme(parent: Node3D, pos: Vector3, hauteur: float, rayon: float, mat: Material, cotes := 5, inclinaison := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = rayon
	c.height = hauteur
	c.radial_segments = cotes
	c.rings = 1
	c.material = mat
	mi.mesh = c
	mi.position = pos
	mi.rotation = inclinaison
	# La base est posée au point voulu : on remonte le centre de la moitié de la hauteur.
	mi.position += mi.basis.y * hauteur * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _anneau(parent: Node3D, pos: Vector3, rayon: float, epaisseur: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = rayon
	t.outer_radius = rayon + epaisseur
	t.rings = 48
	t.ring_segments = 8
	t.material = mat
	mi.mesh = t
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _tourner(n: Node3D, duree: float, axe := "rotation:y") -> void:
	var tw := n.create_tween().set_loops()
	tw.tween_property(n, axe, TAU if duree > 0.0 else -TAU, absf(duree)).as_relative()


static func _flotter(n: Node3D, ampleur: float, duree: float) -> void:
	var y := n.position.y
	var tw := n.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	tw.tween_property(n, "position:y", y + ampleur, duree)
	tw.tween_property(n, "position:y", y, duree)


## Ornement 3D téléchargé, mis à la hauteur voulue ; null s'il n'existe pas.
static func _ornement(parent: Node3D, nom: String, pos: Vector3, hauteur: float, rot := Vector3.ZERO, teinte: Material = null) -> Node3D:
	var chemin := DOSSIER_ORNEMENTS + nom + ".glb"
	if not ResourceLoader.exists(chemin):
		return null
	var scene := load(chemin) as PackedScene
	if scene == null:
		return null
	var o := scene.instantiate() as Node3D
	var pivot := Node3D.new()
	pivot.position = pos
	pivot.rotation = rot
	pivot.add_child(o)
	parent.add_child(pivot)
	var b := Modeles.englobant(o)
	if b.size.y > 0.001:
		o.scale = Vector3.ONE * hauteur / maxf(b.size.y, maxf(b.size.x, b.size.z) * 0.5)
		b = Modeles.englobant(o)
		o.position -= Vector3(b.get_center().x, b.position.y, b.get_center().z)
	for x in o.find_children("*", "GeometryInstance3D", true, false):
		(x as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if teinte:
			(x as GeometryInstance3D).material_override = teinte
	return pivot


## Paire d'ailes : fichier si présent, sinon éventail de plumes procédurales. Elles battent doucement.
static func _ailes(parent: Node3D, b: AABB, mat: Material, envergure: float, fichier := "") -> void:
	var dos := _dos(b)
	for cote: float in [-1.0, 1.0]:
		var aile := Node3D.new()
		aile.position = dos + Vector3(cote * b.size.x * 0.18, -b.size.y * 0.05, 0.0)
		parent.add_child(aile)
		var o: Node3D = null
		if fichier != "":
			o = _ornement(aile, fichier, Vector3.ZERO, envergure * 0.6, Vector3(0.0, 0.0, 0.0))
			if o:
				o.scale.x = cote
		if o == null:
			# Six plumes en éventail, de la plus longue (vers l'extérieur) à la plus courte.
			for k in 6:
				var plume := MeshInstance3D.new()
				var sph := SphereMesh.new()
				var lg := envergure * (1.0 - k * 0.12)
				sph.radius = 0.5
				sph.height = 1.0
				sph.radial_segments = 8
				sph.rings = 4
				sph.material = mat
				plume.mesh = sph
				plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var angle: float = deg_to_rad(78.0 - k * 11.0) * cote
				var dir := Vector3(sin(angle), cos(angle), -0.35 - k * 0.05).normalized()
				plume.basis = Basis(Quaternion(Vector3.UP, dir)) * Basis.from_scale(Vector3(lg * 0.16, lg, lg * 0.03))
				plume.position = dir * lg * 0.5
				aile.add_child(plume)
		aile.rotation.z = -cote * 0.1
		var tw := aile.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		tw.tween_property(aile, "rotation:z", cote * 0.28, 0.9)
		tw.tween_property(aile, "rotation:z", -cote * 0.1, 0.9)


# --- 2. Ornements de l'élément ---

static func _element(o: Node3D, b: AABB, el: String, forme: bool, alignement: String) -> void:
	var coul := _couleur(el)
	var r := _rayon(b)
	var h := b.size.y
	var k := 1.0 if forme else 0.6
	match el:
		"feu":
			# Crinière et queue de flammes, braises qui montent.
			var flamme := [Color(1.0, 0.85, 0.4, 0.55), Color(1.0, 0.42, 0.08, 0.5), Color(0.75, 0.08, 0.03, 0.4)]
			var dos := _dos(b)
			for i in (5 if forme else 3):
				var t := float(i) / 4.0
				var p := dos.lerp(_queue(b), t * 0.8) + Vector3(0.0, 0.02, 0.0)
				_particules(o, p, 8 if forme else 5, 0.7, flamme, h * 0.18 * k, r * 0.12, Vector2(0.4, 0.9), Vector3(0, 1.2, 0))
			_particules(o, _queue(b), 9 if forme else 5, 0.8, flamme, h * 0.2 * k, r * 0.1, Vector2(0.3, 0.7), Vector3(0, 1.0, -0.4))
			_particules(o, Vector3(b.get_center().x, h * 0.5, b.get_center().z), 18, 2.0, [Color(1.0, 0.7, 0.2), Color(1.0, 0.3, 0.05)], 0.06, r, Vector2(0.3, 0.8), Vector3(0, 0.4, 0))
			if forme:
				# Un orbe de feu flotte au-dessus du dos.
				var orbe := _ornement(o, "flamme", _dos(b) + Vector3(0, h * 0.4, 0), h * 0.32, Vector3.ZERO, _lumiere(Color(1.0, 0.45, 0.1), 2.4))
				if orbe:
					_flotter(orbe, h * 0.06, 1.0)
					_tourner(orbe, 3.0)
		"eau":
			# Gouttes en orbite et bulles qui remontent ; à la Forme, un anneau d'eau ondule autour du corps.
			var pivot := Node3D.new()
			pivot.position = Vector3(b.get_center().x, h * 0.5, b.get_center().z)
			o.add_child(pivot)
			var mat := _lumiere(coul.lightened(0.2), 1.4, 0.75)
			var n := 6 if forme else 4
			for i in n:
				var g := MeshInstance3D.new()
				var s := SphereMesh.new()
				s.radius = h * 0.05 * k + 0.02
				s.height = s.radius * 2.4
				s.material = mat
				g.mesh = s
				var a := TAU * i / n
				g.position = Vector3(cos(a), sin(a * 2.0) * 0.15, sin(a)) * (r * 1.25)
				pivot.add_child(g)
			_tourner(pivot, 4.0)
			_particules(o, pivot.position, 14, 1.8, [Color(0.8, 0.95, 1.0, 0.8), coul], 0.08 * k + 0.03, r * 0.8, Vector2(0.2, 0.5), Vector3(0, 0.6, 0))
			if forme:
				var vague := _anneau(o, Vector3(b.get_center().x, h * 0.2, b.get_center().z), r * 1.15, 0.05, _lumiere(coul, 1.6, 0.55))
				var tw := vague.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
				tw.tween_property(vague, "position:y", h * 0.75, 1.6)
				tw.tween_property(vague, "position:y", h * 0.2, 1.6)
				var goutte := _ornement(o, "vague", _dos(b) + Vector3(0, h * 0.4, 0), h * 0.32, Vector3.ZERO, _lumiere(coul.lightened(0.15), 1.8, 0.85))
				if goutte:
					_flotter(goutte, h * 0.06, 1.3)
					_tourner(goutte, 4.0)
		"terre":
			# Cristaux le long de l'échine ; à la Forme, des éclats de roche gravitent.
			var mat := _matiere(coul.lightened(0.15), 0.9)
			if _ornement(o, "cristaux", _dos(b) - Vector3(0, h * 0.12, 0), h * 0.3 * k, Vector3.ZERO, mat) == null:
				var n := 6 if forme else 4
				for i in n:
					var t := float(i) / float(n - 1)
					var p := _tete(b).lerp(_queue(b), 0.15 + t * 0.7)
					p.y = b.end.y - h * 0.12 - absf(t - 0.4) * h * 0.1
					var hc := h * (0.32 if forme else 0.2) * (1.0 - absf(t - 0.4) * 0.8)
					_prisme(o, p, hc, hc * 0.22, mat, 5, Vector3(deg_to_rad(-20.0 + t * 40.0), 0.0, deg_to_rad(12.0 * sin(i * 2.1))))
			if forme:
				var pivot := Node3D.new()
				pivot.position = Vector3(b.get_center().x, h * 0.45, b.get_center().z)
				o.add_child(pivot)
				var roche := _matiere(coul.darkened(0.3), 0.3)
				for i in 5:
					var e := MeshInstance3D.new()
					var bx := BoxMesh.new()
					bx.size = Vector3.ONE * h * (0.07 + 0.03 * (i % 2))
					bx.material = roche
					e.mesh = bx
					var a := TAU * i / 5.0
					e.position = Vector3(cos(a) * r * 1.4, sin(a * 3.0) * h * 0.15, sin(a) * r * 1.4)
					e.rotation = Vector3(a, a * 0.7, 0.0)
					pivot.add_child(e)
				_tourner(pivot, 7.0)
		"vent":
			# Tourbillons autour du corps ; à la Forme, des ailes.
			for i in (3 if forme else 2):
				var tour := Node3D.new()
				tour.position = Vector3(b.get_center().x, h * (0.3 + 0.25 * i), b.get_center().z)
				tour.rotation = Vector3(deg_to_rad(10.0 + 12.0 * i), 0.0, deg_to_rad(-8.0 * i))
				o.add_child(tour)
				var ruban := _anneau(tour, Vector3.ZERO, r * (1.05 + 0.18 * i), 0.018, _lumiere(coul.lightened(0.35), 1.8, 0.5))
				ruban.scale = Vector3(1.0, 0.3, 1.0)
				_tourner(tour, 1.6 + 0.5 * i if i % 2 == 0 else -(1.8 + 0.5 * i))
			_particules(o, Vector3(b.get_center().x, h * 0.4, b.get_center().z), 12, 1.0, [Color(0.95, 1.0, 0.95, 0.8), coul], 0.05, r * 1.1, Vector2(0.6, 1.2), Vector3(0, 0.3, 0))
			if forme:
				var fichier := "ailes_demon" if alignement == "chaos" else "ailes_plumes"
				var plumes := _lumiere(coul.lightened(0.3), 1.2, 0.85)
				if alignement == "bon":
					plumes = _lumiere(Color(1.0, 0.95, 0.82), 1.4, 0.85)
				elif alignement == "chaos":
					plumes = _matiere(Color(0.12, 0.04, 0.14), 0.0)
					plumes.emission = C_CHAOS
					plumes.emission_energy_multiplier = 0.35
				_ailes(o, b, plumes, h * 0.9, fichier)
		"foudre":
			# Étincelles et arcs électriques qui sautent sur le corps.
			_particules(o, Vector3(b.get_center().x, h * 0.55, b.get_center().z), 16 if forme else 8, 0.35, [Color(1, 1, 0.85), coul], 0.07, r * 0.9, Vector2(1.0, 2.2), Vector3.ZERO)
			_arcs(o, b, coul, 3 if forme else 1)
			if forme:
				var mat := _lumiere(coul.lightened(0.3), 2.4)
				for cote: float in [-1.0, 1.0]:
					_prisme(o, _tete(b) + Vector3(cote * b.size.x * 0.12, 0.0, -b.size.z * 0.05), h * 0.3, h * 0.04, mat, 3, Vector3(deg_to_rad(-35.0), 0.0, deg_to_rad(-25.0 * cote)))
		"flore":
			# Couronne de feuilles, pétales qui tombent ; à la Forme, des fleurs sur le dos.
			var tete := _tete(b)
			if _ornement(o, "couronne_feuilles", tete + Vector3(0, h * 0.04, 0), h * 0.2 * k) == null:
				var mat := _matiere(coul, 0.5)
				var n := 8 if forme else 5
				for i in n:
					var f := MeshInstance3D.new()
					var s := SphereMesh.new()
					s.radius = h * 0.06 * k
					s.height = s.radius * 2.0
					s.material = mat
					f.mesh = s
					f.scale = Vector3(0.45, 0.25, 1.0)
					var a := TAU * i / n
					f.position = tete + Vector3(cos(a) * h * 0.12, h * 0.08, sin(a) * h * 0.12)
					f.rotation = Vector3(deg_to_rad(-35.0), -a + PI / 2.0, 0.0)
					o.add_child(f)
			_particules(o, Vector3(b.get_center().x, h * 1.05, b.get_center().z), 10, 2.6, [Color(1.0, 0.72, 0.85), Color(0.7, 1.0, 0.6)], 0.07, r, Vector2(0.05, 0.15), Vector3(0, -0.25, 0), false)
			if forme:
				var couleurs := [Color(1.0, 0.55, 0.75), Color(1.0, 0.95, 0.5), Color(0.75, 0.6, 1.0)]
				for i in 5:
					var fl := MeshInstance3D.new()
					var s := SphereMesh.new()
					s.radius = h * 0.05
					s.height = s.radius * 1.2
					s.material = _matiere(couleurs[i % 3], 0.8)
					fl.mesh = s
					var t := float(i) / 4.0
					fl.position = _dos(b).lerp(_queue(b), t * 0.8) + Vector3(sin(i * 2.3) * b.size.x * 0.15, h * 0.02, 0.0)
					o.add_child(fl)
		"faune":
			# Cornes dorées ; à la Forme, une crinière d'or qui flotte.
			var tete := _tete(b)
			if _ornement(o, "cornes", tete + Vector3(0, h * 0.06, -b.size.z * 0.04), h * 0.28 * k) == null:
				var mat := _matiere(C_OR, 0.7)
				for cote: float in [-1.0, 1.0]:
					var base := tete + Vector3(cote * b.size.x * 0.1, h * 0.04, -b.size.z * 0.04)
					var seg := 4
					var p := base
					var dir := Vector3(cote * 0.5, 1.0, -0.4).normalized()
					for s in seg:
						var lg := h * 0.1 * k
						var corne := _prisme(o, p, lg, h * 0.035 * k * (1.0 - s * 0.2), mat, 6)
						corne.basis = Basis(Quaternion(Vector3.UP, dir))
						corne.position = p + dir * lg * 0.5
						p += dir * lg * 0.9
						dir = (dir + Vector3(cote * 0.15, -0.25, -0.35)).normalized()
			if forme:
				_particules(o, _dos(b).lerp(tete, 0.6), 16, 1.2, [Color(1.0, 0.9, 0.55), C_OR], h * 0.12, b.size.x * 0.2, Vector2(0.1, 0.3), Vector3(0, 0.3, -0.5))


## Arcs électriques : une ligne brisée redessinée au hasard entre deux points du corps.
static func _arcs(o: Node3D, b: AABB, coul: Color, nombre: int) -> void:
	var mat := _lumiere(coul.lightened(0.4), 3.0)
	mat.vertex_color_use_as_albedo = false
	for i in nombre:
		var mi := MeshInstance3D.new()
		var im := ImmediateMesh.new()
		mi.mesh = im
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		o.add_child(mi)
		var minuterie := Timer.new()
		minuterie.wait_time = 0.09 + 0.04 * i
		minuterie.autostart = true
		mi.add_child(minuterie)
		var h := RandomNumberGenerator.new()
		h.seed = hash(i) + 77
		minuterie.timeout.connect(func():
			im.clear_surfaces()
			if h.randf() < 0.45:
				return
			var a := Vector3(h.randf_range(b.position.x, b.end.x), h.randf_range(b.position.y + b.size.y * 0.3, b.end.y), h.randf_range(b.position.z, b.end.z))
			var z := Vector3(h.randf_range(b.position.x, b.end.x), h.randf_range(b.position.y + b.size.y * 0.3, b.end.y * 1.15), h.randf_range(b.position.z, b.end.z))
			im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
			var n := 6
			for k in n + 1:
				var p := a.lerp(z, float(k) / n)
				if k > 0 and k < n:
					p += Vector3(h.randf_range(-1, 1), h.randf_range(-1, 1), h.randf_range(-1, 1)) * b.size.y * 0.08
				im.surface_add_vertex(p)
			im.surface_end())


# --- 3. Aura de l'alignement ---

static func _aura_bon(o: Node3D, b: AABB, el: String, forme: bool) -> void:
	var h := b.size.y
	var r := _rayon(b)
	# Auréole dorée au-dessus de la tête, qui flotte.
	var halo := _ornement(o, "aureole", _tete(b) + Vector3(0, h * 0.3, -b.size.z * 0.04), h * 0.17, Vector3(PI / 2.0, 0.0, 0.0), _lumiere(C_OR, 2.6))
	if halo == null:
		halo = _anneau(o, _tete(b) + Vector3(0, h * 0.28, 0), h * (0.13 if forme else 0.1), 0.025, _lumiere(C_OR, 3.0))
		halo.rotation.x = deg_to_rad(-12.0)
	_flotter(halo, h * 0.04, 1.2)
	# Poussière d'or qui monte doucement.
	_particules(o, Vector3(b.get_center().x, h * 0.3, b.get_center().z), 18 if forme else 10, 2.4, [Color(1.0, 1.0, 0.85), C_OR], 0.06, r * 1.1, Vector2(0.15, 0.35), Vector3(0, 0.25, 0))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.9, 0.7)
	l.light_energy = 0.9 if forme else 0.5
	l.omni_range = 2.5 + h
	l.position = Vector3(b.get_center().x, h * 0.9, b.get_center().z)
	o.add_child(l)
	if forme:
		# Ailes de lumière (sauf si le Vent en a déjà donné) et cercle doré au sol.
		if el != "vent":
			_ailes(o, b, _lumiere(Color(1.0, 0.95, 0.8), 1.6, 0.55), h * 0.8)
		var sol := _anneau(o, Vector3(b.get_center().x, 0.03, b.get_center().z), r * 1.15, 0.025, _lumiere(C_OR, 2.0, 0.8))
		_tourner(sol, 8.0)
		_particules(o, Vector3(b.get_center().x, 0.05, b.get_center().z), 14, 1.4, [Color(1.0, 0.95, 0.7), C_OR], 0.05, r * 1.25, Vector2(0.5, 1.0), Vector3(0, 0.6, 0))


static func _aura_neutre(o: Node3D, b: AABB, el: String, forme: bool) -> void:
	var h := b.size.y
	var r := _rayon(b)
	var coul := _couleur(el)
	# Anneaux de runes de l'élément, qui tournent en sens contraires.
	for i in (2 if forme else 1):
		var pivot := Node3D.new()
		pivot.position = Vector3(b.get_center().x, h * (0.55 + 0.25 * i), b.get_center().z)
		pivot.rotation.x = deg_to_rad(18.0 * (1 if i == 0 else -1))
		o.add_child(pivot)
		var mat := _lumiere(coul.lightened(0.3), 2.2)
		var n := 8 if i == 0 else 6
		for k in n:
			var rune := MeshInstance3D.new()
			var bx := BoxMesh.new()
			bx.size = Vector3(h * 0.03, h * (0.09 if k % 2 == 0 else 0.06), 0.01)
			bx.material = mat
			rune.mesh = bx
			rune.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var a := TAU * k / n
			rune.position = Vector3(cos(a), 0.0, sin(a)) * r * (1.25 + 0.2 * i)
			rune.rotation = Vector3(0.0, -a + PI / 2.0, deg_to_rad(20.0 * (k % 3 - 1)))
			pivot.add_child(rune)
		_anneau(pivot, Vector3.ZERO, r * (1.25 + 0.2 * i), 0.008, _lumiere(coul, 1.4, 0.5))
		_tourner(pivot, 5.0 if i == 0 else -4.0)
	_particules(o, Vector3(b.get_center().x, h * 0.5, b.get_center().z), 10 if forme else 6, 1.6, [coul.lightened(0.4), coul], 0.05, r, Vector2(0.15, 0.4), Vector3(0, 0.4, 0))
	if forme:
		var sol := _anneau(o, Vector3(b.get_center().x, 0.03, b.get_center().z), r * 1.15, 0.025, _lumiere(coul, 1.8, 0.8))
		_tourner(sol, 6.0)


static func _aura_chaos(o: Node3D, b: AABB, _el: String, forme: bool) -> void:
	var h := b.size.y
	var r := _rayon(b)
	# Fumée sombre qui s'échappe du corps (mélange normal : elle assombrit).
	_particules(o, Vector3(b.get_center().x, h * 0.45, b.get_center().z), 30 if forme else 16, 2.4, [Color(0.10, 0.02, 0.12, 0.9), Color(0.03, 0.0, 0.04, 0.6)], h * 0.55, r * 0.9, Vector2(0.1, 0.35), Vector3(0, 0.35, 0), false)
	# Braises rouges.
	_particules(o, Vector3(b.get_center().x, h * 0.4, b.get_center().z), 10, 1.4, [Color(1.0, 0.4, 0.3), C_CHAOS], 0.05, r, Vector2(0.2, 0.6), Vector3(0, 0.5, 0))
	var l := OmniLight3D.new()
	l.light_color = C_CHAOS
	l.light_energy = 1.0 if forme else 0.5
	l.omni_range = 2.0 + h
	l.position = Vector3(b.get_center().x, h * 0.6, b.get_center().z)
	o.add_child(l)
	var tw := l.create_tween().set_loops()
	tw.tween_property(l, "light_energy", l.light_energy * 0.4, 0.13)
	tw.tween_property(l, "light_energy", l.light_energy, 0.21)
	# Épines noires le long du dos.
	var noir := _matiere(Color(0.08, 0.04, 0.08), 0.0)
	noir.emission = C_CHAOS
	noir.emission_energy_multiplier = 0.25
	if _ornement(o, "epines", _dos(b) - Vector3(0, h * 0.1, 0), h * (0.28 if forme else 0.18), Vector3.ZERO, noir) == null:
		var n := 5 if forme else 3
		for i in n:
			var t := float(i) / float(maxi(n - 1, 1))
			var p := _tete(b).lerp(_queue(b), 0.2 + t * 0.65)
			p.y = b.end.y - h * 0.1
			_prisme(o, p, h * (0.22 if forme else 0.14), h * 0.04, noir, 4, Vector3(deg_to_rad(-30.0), 0.0, 0.0))
	if forme:
		# Sceau rouge au sol et flammes sombres qui en montent.
		var sol := _anneau(o, Vector3(b.get_center().x, 0.03, b.get_center().z), r * 1.15, 0.03, _lumiere(C_CHAOS, 2.2, 0.85))
		_tourner(sol, -5.0)
		var interieur := _anneau(o, Vector3(b.get_center().x, 0.035, b.get_center().z), r * 0.85, 0.015, _lumiere(C_CHAOS.darkened(0.2), 1.6))
		_tourner(interieur, 3.0)
		_particules(o, Vector3(b.get_center().x, 0.05, b.get_center().z), 18, 1.2, [Color(1.0, 0.3, 0.35), Color(0.4, 0.0, 0.15)], h * 0.16, r * 1.2, Vector2(0.5, 1.1), Vector3(0, 0.9, 0))


# --- Marque du Chaos d'un héros ---

## Un héros qui a absorbé un gardien porte la Marque : des fissures rouges qui palpitent sous la peau,
## un liseré sombre et une fumée qui monte de lui. Plus il a absorbé de gardiens, plus elle se voit.
## Renvoie true si la marque est posée.
static func marque_chaos(perso: Node3D, id_heros: String, avec_fumee := true) -> bool:
	if perso == null or id_heros == "":
		return false
	var Partie = load("res://scripts/systeme/partie.gd")
	if not bool(Partie.etat_heros(id_heros).get("choix", {}).get("marque_chaos", false)):
		return false
	var n := clampi(int(Partie.compter_sorts("absorbe")), 1, 7)
	var force := 0.22 + 0.06 * n
	for x in perso.find_children("*", "MeshInstance3D", true, false):
		var mi := x as MeshInstance3D
		if mi.mesh == null:
			continue
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("couleur", C_CHAOS.darkened(0.3))
		m.set_shader_parameter("force", 0.2 + 0.03 * n)
		m.set_shader_parameter("puissance", 3.0)
		m.set_shader_parameter("pulsation", 2.4)
		m.set_shader_parameter("fissures", force)
		m.set_shader_parameter("frequence", 26.0 / maxf(mi.mesh.get_aabb().size.length(), 0.001))
		m.set_shader_parameter("couleur_fissures", Color(0.9, 0.05, 0.12))
		mi.material_overlay = m
	if avec_fumee:
		var b := Modeles.englobant(perso)
		var h := b.size.y if b.size.y > 0.1 else 1.6
		var marque := Node3D.new()
		marque.name = "MarqueChaos"
		perso.add_child(marque)
		_particules(marque, Vector3(0.0, h * 0.5, 0.0), 6 + n * 2, 2.0, [Color(0.10, 0.02, 0.12, 0.55), Color(0.03, 0.0, 0.04, 0.3)], h * 0.25, h * 0.15, Vector2(0.1, 0.3), Vector3(0, 0.3, 0), false)
		_particules(marque, Vector3(0.0, h * 0.55, 0.0), 2 + n, 1.2, [Color(1.0, 0.35, 0.3), C_CHAOS], 0.04, h * 0.18, Vector2(0.15, 0.4), Vector3(0, 0.4, 0))
	return true


# --- Fusion héros + créature ---

const C_FUSION := Color(0.33, 0.85, 0.95)


## Le héros fusionné : liseré cristal, ornements de l'élément de sa créature (à la Forme),
## anneau et poussière de cristal au sol, et il grandit un peu. « noeud » : la racine du combattant.
static func fusion(noeud: Node3D, elements: Array, alignement: String) -> void:
	if noeud == null or noeud.has_node("Fusion"):
		return
	var modele := noeud.get_meta("modele", null) as Node3D
	if modele == null:
		return
	var b := Modeles.englobant(modele)
	if b.size.y < 0.01:
		return
	var o := Node3D.new()
	o.name = "Fusion"
	o.rotation = modele.rotation
	noeud.add_child(o)
	# Surcouche : on garde l'ancienne (Marque du Chaos) pour la remettre à la fin.
	for x in modele.find_children("*", "MeshInstance3D", true, false):
		var mi := x as MeshInstance3D
		if mi.mesh == null:
			continue
		mi.set_meta("overlay_avant_fusion", mi.material_overlay)
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("couleur", C_FUSION)
		m.set_shader_parameter("force", 1.6)
		m.set_shader_parameter("puissance", 2.0)
		m.set_shader_parameter("pulsation", 2.6)
		mi.material_overlay = m
	var el := str(elements[0]) if not elements.is_empty() else "neutre"
	if el != "neutre":
		_element(o, b, el, true, alignement)
	var h := b.size.y
	# Ailes de cristal : la créature se lit dans le dos du héros.
	var b_dos := AABB(b.position, Vector3(b.size.x, b.size.y * 0.86, b.size.z))
	_ailes(o, b_dos, _lumiere(_couleur(el).lerp(C_FUSION, 0.6), 2.2, 0.75), h * 0.55)
	# Colonne de lumière à l'instant de la fusion, qui s'éteint.
	var col := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = h * 0.22
	cyl.bottom_radius = h * 0.3
	cyl.height = h * 3.0
	var mc := _lumiere(C_FUSION, 4.0, 0.55)
	cyl.material = mc
	col.mesh = cyl
	col.position.y = h * 1.5
	o.add_child(col)
	var tc := col.create_tween()
	tc.tween_property(mc, "albedo_color:a", 0.0, 0.9).set_delay(0.25)
	tc.parallel().tween_property(col, "scale", Vector3(0.2, 1.0, 0.2), 0.9).set_delay(0.25)
	tc.tween_callback(col.queue_free)
	var sol := _lumiere(C_FUSION, 3.0, 0.8)
	var a1 := _anneau(o, Vector3(0.0, 0.03, 0.0), h * 0.42, 0.025, sol)
	a1.rotation.x = PI / 2.0
	_tourner(a1, 6.0, "rotation:z")
	var a2 := _anneau(o, Vector3(0.0, h * 0.55, 0.0), h * 0.3, 0.012, _lumiere(_couleur(el), 2.5, 0.7))
	a2.rotation.x = PI / 2.0 + 0.35
	_tourner(a2, -4.0)
	_flotter(a2, h * 0.08, 1.4)
	_particules(o, Vector3(0.0, h * 0.2, 0.0), 28, 1.6, [Color(0.7, 0.97, 1.0), C_FUSION, Color(0.2, 0.5, 0.9)], 0.07, h * 0.3, Vector2(0.4, 0.9), Vector3(0, 0.6, 0))
	var lum := OmniLight3D.new()
	lum.light_color = C_FUSION
	lum.light_energy = 1.4
	lum.omni_range = h * 2.2
	lum.position = Vector3(0.0, h * 0.6, 0.0)
	o.add_child(lum)
	o.set_meta("echelle_avant", modele.scale)
	var tw := modele.create_tween()
	tw.tween_property(modele, "scale", modele.scale * 1.12, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static func fin_fusion(noeud: Node3D) -> void:
	if noeud == null or not noeud.has_node("Fusion"):
		return
	var o := noeud.get_node("Fusion") as Node3D
	var modele := noeud.get_meta("modele", null) as Node3D
	if modele:
		for x in modele.find_children("*", "MeshInstance3D", true, false):
			if x.has_meta("overlay_avant_fusion"):
				(x as MeshInstance3D).material_overlay = x.get_meta("overlay_avant_fusion")
				x.remove_meta("overlay_avant_fusion")
		modele.scale = o.get_meta("echelle_avant", modele.scale)
	o.name = "FusionFinie"
	o.queue_free()
