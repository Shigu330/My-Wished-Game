extends RefCounted
## Voûte d'un étage (SUIVI P-53) : la tour est enterrée, l'étage a donc un plafond de roche.
## Une coupole part du haut de la paroi et monte vers un grand oculus où brille le cristal du
## ciel (ciel.gd) ; des cristaux sertissent le bord de l'oculus et la roche ; des racines (ou des
## stalactites) pendent de la voûte.
## Tout est généré par le code (aucun fichier à télécharger) et décrit par etages.json › « voute » :
##   hauteur_bord, hauteur_sommet (m), oculus (part du rayon de la paroi), suspendus (« racines »,
##   « stalactites » ou « aucun »), nb_suspendus, cristal (couleur), nb_cristaux.
## Un étage sans « voute » garde son ciel ouvert.
## Rien ici ne fait d'ombre : la lumière vient du cristal, et ces masses à 40-100 m jetaient de
## grandes taches sur les chemins (voir P-39 pour les sphères de mousse).

const Racines := preload("res://scripts/monde/racines.gd")
const SHADER_TOON := preload("res://shaders/toon.gdshader")

const DEFAUTS := {
	"hauteur_bord": 88.0, "hauteur_sommet": 132.0, "oculus": 0.42,
	"suspendus": "stalactites", "nb_suspendus": 40, "cristal": "#9fe8e6", "nb_cristaux": 70,
}
const ROCHE := Color(0.36, 0.32, 0.29)


## Construit la voûte sous « parent » (l'étage), autour de « centre ». materiau_roche : celui de la paroi.
static func construire(parent: Node3D, centre: Vector3, rayon_paroi: float, reglages: Dictionary, materiau_roche: Material) -> Node3D:
	var r := DEFAUTS.duplicate()
	r.merge(reglages, true)
	var v := Node3D.new()
	v.name = "Voute"
	v.position = centre
	parent.add_child(v)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(reglages)) ^ 1729
	var forme := Forme.new(rayon_paroi + 0.5, float(r.hauteur_bord), float(r.hauteur_sommet), rayon_paroi * float(r.oculus))
	v.add_child(_coupole(forme, materiau_roche, rng))
	match str(r.suspendus):
		"racines":
			v.add_child(_suspendus(forme, int(r.nb_suspendus), rng, true))
		"stalactites":
			v.add_child(_suspendus(forme, int(r.nb_suspendus), rng, false))
	v.add_child(_cristaux(forme, int(r.nb_cristaux), Color(str(r.cristal)), rng))
	for n in v.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return v


## Hauteur du plafond (sans les bosses) à une distance « d » du centre : sert aux puits de lumière,
## qui partent de la voûte au lieu de s'arrêter à mi-hauteur.
static func hauteur_plafond(reglages: Dictionary, rayon_paroi: float, d: float) -> float:
	var r := DEFAUTS.duplicate()
	r.merge(reglages, true)
	return Forme.new(rayon_paroi + 0.5, float(r.hauteur_bord), float(r.hauteur_sommet), rayon_paroi * float(r.oculus)).hauteur(d)


## Rayon de l'oculus (m).
static func rayon_oculus(reglages: Dictionary, rayon_paroi: float) -> float:
	return rayon_paroi * float(reglages.get("oculus", DEFAUTS.oculus))


## Profil de la coupole : hauteur du plafond à une distance « d » du centre.
class Forme:
	var rayon: float
	var bord: float
	var sommet: float
	var oculus: float

	func _init(r: float, b: float, s: float, o: float) -> void:
		rayon = r
		bord = b
		sommet = s
		oculus = o

	func hauteur(d: float) -> float:
		var k := clampf(d / rayon, 0.0, 1.0)
		return bord + (sommet - bord) * (1.0 - k * k)


## La coupole : des anneaux du haut de la paroi jusqu'au bord de l'oculus, vus de l'intérieur.
## La roche est bosselée (bruit) loin du bord, le bord de l'oculus est irrégulier, et la couleur
## (sommets) passe de la roche sombre du pourtour à une roche claire, éclairée par l'oculus.
static func _coupole(f: Forme, mat: Material, rng: RandomNumberGenerator) -> MeshInstance3D:
	const SEGMENTS := 96
	const ANNEAUX := 18
	var bruit := FastNoiseLite.new()
	bruit.seed = rng.randi()
	bruit.frequency = 0.035
	bruit.fractal_octaves = 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in ANNEAUX + 1:
		var u := float(j) / ANNEAUX
		for i in SEGMENTS + 1:
			var a := TAU * (i % SEGMENTS) / SEGMENTS
			var dir := Vector3(cos(a), 0.0, sin(a))
			# Bord de l'oculus irrégulier (jusqu'à ±9 %), mais toujours le même tour (i % SEGMENTS).
			var d := lerpf(f.rayon, f.oculus * (1.0 + 0.09 * bruit.get_noise_1d(float(i % SEGMENTS) * 3.0)), u)
			var p := dir * d
			# Bosses de roche : nulles au pied (raccord avec la paroi), jusqu'à ±4 m plus haut.
			var bosse := 4.0 * smoothstep(0.0, 0.25, u) * bruit.get_noise_2d(p.x, p.z)
			p.y = f.hauteur(d) + bosse
			# Normale vers le bas et le centre (on la voit d'en dessous).
			var pente := 2.0 * (f.sommet - f.bord) * d / (f.rayon * f.rayon)
			st.set_normal(Vector3(dir.x * pente, -1.0, dir.z * pente).normalized())
			var veine := 0.5 + 0.5 * bruit.get_noise_2d(p.x * 2.3 + 40.0, p.z * 2.3)
			var c := ROCHE.darkened(0.35).lerp(ROCHE.lightened(0.25), veine * 0.6)
			c = c.lerp(Color(0.70, 0.78, 0.76), smoothstep(0.7, 1.0, u) * 0.55)
			st.set_color(c)
			st.set_uv(Vector2(float(i) / SEGMENTS * 24.0, u * 5.0))
			st.add_vertex(p)
	for j in ANNEAUX:
		for i in SEGMENTS:
			var a := j * (SEGMENTS + 1) + i
			var b := a + SEGMENTS + 1
			# Sens des triangles : face visible vers le bas (vue d'en dessous).
			st.add_index(a)
			st.add_index(b)
			st.add_index(a + 1)
			st.add_index(a + 1)
			st.add_index(b)
			st.add_index(b + 1)
	var mi := MeshInstance3D.new()
	mi.name = "Coupole"
	mi.mesh = st.commit()
	# La roche de la paroi, mais plaquée par UV (la projection du monde l'étirait à plat) et teintée par les sommets.
	var m := mat.duplicate() if mat is StandardMaterial3D else StandardMaterial3D.new()
	m.uv1_triplanar = false
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3.ONE
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1.0, 1.0, 1.0)
	mi.material_override = m
	return mi


## Racines (étage 1, les Racines) ou stalactites qui pendent de la voûte : des tubes qui
## s'effilent, tous dans un seul maillage (un seul appel de dessin).
static func _suspendus(f: Forme, nb: int, rng: RandomNumberGenerator, racines: bool) -> MeshInstance3D:
	const ANNEAU := 8
	const PAS := 14
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	var bruit := FastNoiseLite.new()
	bruit.seed = rng.randi()
	bruit.frequency = 0.7
	for k in nb:
		# Plutôt vers l'extérieur de la voûte (on les voit au loin, au-dessus de la paroi), jamais dans l'oculus.
		var d := lerpf(f.oculus + 6.0, f.rayon - 6.0, sqrt(rng.randf()))
		var a := rng.randf() * TAU
		var dir := Vector3(cos(a), 0.0, sin(a))
		var haut := Vector3(dir.x * d, f.hauteur(d) + 4.5, dir.z * d)
		var longueur := rng.randf_range(14.0, 34.0) if racines else rng.randf_range(5.0, 14.0)
		var epais := rng.randf_range(1.4, 3.0) if racines else rng.randf_range(1.4, 3.0)
		var cote := dir.cross(Vector3.UP).normalized() * rng.randf_range(-1.0, 1.0)
		# Une racine pend en courbe (elle s'est faufilée dans la roche) ; une stalactite tombe droit.
		var courbe := (longueur * 0.35) if racines else 0.4
		var p0 := haut
		var p1 := haut + Vector3(0.0, -longueur * 0.33, 0.0) + cote * courbe
		var p2 := haut + Vector3(0.0, -longueur * 0.66, 0.0) - cote * courbe * 0.6 + dir * courbe * 0.4
		var p3 := haut + Vector3(0.0, -longueur, 0.0) + cote * courbe * 0.3
		for j in PAS + 1:
			var t := float(j) / PAS
			var pos := Racines._bezier(p0, p1, p2, p3, t)
			var tang := (Racines._bezier(p0, p1, p2, p3, minf(1.0, t + 0.02)) - Racines._bezier(p0, p1, p2, p3, maxf(0.0, t - 0.02))).normalized()
			var droite := tang.cross(Vector3.FORWARD if absf(tang.z) < 0.9 else Vector3.RIGHT).normalized()
			var avant := droite.cross(tang).normalized()
			var r := epais * (pow(1.0 - t, 1.3) * 0.92 + 0.08) * (1.0 + 0.18 * bruit.get_noise_2d(float(k) * 13.0, t * 8.0))
			if not racines:
				r = epais * pow(1.0 - t, 1.6) + 0.03
			for i in ANNEAU + 1:
				var ang := TAU * i / ANNEAU
				var n := droite * cos(ang) + avant * sin(ang)
				# Racines : écorce, un peu de mousse vers le haut ; stalactites : roche plus claire au bout.
				var c := Racines.ECORCE.darkened(0.65).lerp(Racines.MOUSSE.darkened(0.5), clampf(0.35 - t, 0.0, 0.35)) if racines \
					else ROCHE.lerp(Color(0.55, 0.52, 0.48), t * 0.6)
				st.set_color(c)
				st.set_normal(n)
				st.set_uv(Vector2(float(i) / ANNEAU, t * longueur / 6.0))
				st.add_vertex(pos + n * r)
		for j in PAS:
			for i in ANNEAU:
				var a0 := base + j * (ANNEAU + 1) + i
				var b0 := a0 + ANNEAU + 1
				st.add_index(a0)
				st.add_index(b0)
				st.add_index(a0 + 1)
				st.add_index(a0 + 1)
				st.add_index(b0)
				st.add_index(b0 + 1)
		base += (PAS + 1) * (ANNEAU + 1)
	var mat := Racines.materiau_ecorce(Vector2(1.0, 1.0))
	mat.set_shader_parameter("couleur", Color.WHITE)  # la couleur vient des sommets
	var mi := MeshInstance3D.new()
	mi.name = "Racines" if racines else "Stalactites"
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi


## Cristaux hexagonaux sertis dans la voûte : une couronne serrée au bord de l'oculus, d'autres
## semés dans la roche. Ils brillent (émission) : c'est d'eux que vient la lumière de l'étage.
static func _cristaux(f: Forme, nb: int, couleur: Color, rng: RandomNumberGenerator) -> MultiMeshInstance3D:
	var prisme := CylinderMesh.new()
	prisme.radial_segments = 6
	prisme.rings = 1
	prisme.top_radius = 1.0
	prisme.bottom_radius = 0.35
	prisme.height = 1.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = couleur
	mat.emission_enabled = true
	mat.emission = couleur
	mat.emission_energy_multiplier = 0.9
	mat.roughness = 0.2
	prisme.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = prisme
	mm.instance_count = nb
	for i in nb:
		var couronne := i < nb * 0.6
		var d := (f.oculus + rng.randf_range(0.0, 5.0)) if couronne else lerpf(f.oculus + 8.0, f.rayon - 4.0, rng.randf())
		var a := rng.randf() * TAU
		var pos := Vector3(cos(a) * d, f.hauteur(d) + 4.0, sin(a) * d)
		var long := rng.randf_range(5.0, 12.0) if couronne else rng.randf_range(3.0, 7.0)
		var large := long * rng.randf_range(0.18, 0.3)
		# Pointe vers le bas, penchée au hasard (vers le centre pour la couronne).
		var penche := Vector3(rng.randf_range(-0.5, 0.5), -1.0, rng.randf_range(-0.5, 0.5))
		if couronne:
			penche += -Vector3(cos(a), 0.0, sin(a)) * 0.6
		var y := -penche.normalized()
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		var z := x.cross(y).normalized()
		var b := Basis(x * large, y * long, z * large)
		mm.set_instance_transform(i, Transform3D(b, pos - y * long * 0.5))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Cristaux"
	mi.multimesh = mm
	return mi
