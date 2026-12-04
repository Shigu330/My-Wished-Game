## Racines de la racine maîtresse : de vrais tubes noueux, générés par le code (pas de modèle à télécharger).
## Chaque racine part du tronc, s'arque, plonge dans le sol et s'y enfonce. L'écorce vient d'une texture
## de bruit étirée dans le sens de la racine (sillons), la mousse se pose sur le dessus et la terre
## salit le pied (couleur des sommets), là où la racine s'enfonce dans le sol.
extends RefCounted

const SHADER_TOON := preload("res://shaders/toon.gdshader")

const ECORCE := Color(0.46, 0.33, 0.23)
const MOUSSE := Color(0.50, 0.72, 0.40)
const TERRE := Color(0.34, 0.27, 0.20)


## Vraie écorce (plan studio é18, T-4) : bark_brown_02 de Poly Haven (CC0, assets/textures/decor/ecorce.jpg, en
## niveaux de gris, moyenne 0,5), ramenée près de la plage de l'ancienne texture (sillons sombres à 0,15, crêtes à 1, moyenne 0,78)
## pour garder la teinte moyenne de l'écorce. Avant, un bruit cellulaire : de loin, il se lisait comme des galets
## ou une peau de girafe. Sans le fichier, l'ancien bruit.
const ECORCE_PHOTO := "res://assets/textures/decor/ecorce.jpg"
static var _ecorce: Texture2D = null


static func texture_ecorce() -> Texture2D:
	if _ecorce == null and ResourceLoader.exists(ECORCE_PHOTO):
		var source := load(ECORCE_PHOTO) as Texture2D
		var img: Image = source.get_image() if source else null
		if img:
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGB8)
			# 0,15 + 1,15 × gris : clarté × 1,64 puis contraste 0,7 autour du gris moyen (0 donne 0,15 ; 0,5 donne 0,72).
			# Sillons plus marqués qu'en 0,25 + gris : dans la brume de l'étage, le tronc se lisait comme une colonne lisse.
			img.adjust_bcs(1.64, 0.7, 1.0)
			img.generate_mipmaps()
			_ecorce = ImageTexture.create_from_image(img)
	if _ecorce != null:
		return _ecorce
	return _texture_bruit()


## L'ancienne écorce : bruit étiré (sillons verticaux), sans jointure, du brun sombre au brun clair.
static func _texture_bruit() -> NoiseTexture2D:
	var bruit := FastNoiseLite.new()
	bruit.noise_type = FastNoiseLite.TYPE_CELLULAR
	bruit.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	bruit.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	bruit.frequency = 0.035
	bruit.fractal_type = FastNoiseLite.FRACTAL_FBM
	bruit.fractal_octaves = 3
	var rampe := Gradient.new()
	rampe.set_color(0, Color(0.42, 0.33, 0.27))
	rampe.set_color(1, Color(1.15, 1.05, 0.95))
	rampe.add_point(0.35, Color(0.80, 0.70, 0.60))
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.noise = bruit
	t.color_ramp = rampe
	return t


## Matériau d'écorce (toon) ; echelle_uv : combien de fois la texture se répète (autour, le long).
static func materiau_ecorce(echelle_uv := Vector2(1.0, 1.0)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER_TOON
	m.set_shader_parameter("couleur", ECORCE)  # remplacé par la couleur des sommets sur les racines
	m.set_shader_parameter("texture_couleur", texture_ecorce())
	m.set_shader_parameter("echelle_uv", echelle_uv)
	return m


## Toutes les racines autour d'un tronc de rayon « rayon » (centre au sol en 0).
## « ecart » : angle (radians) laissé libre devant la porte de la Montée.
static func construire(rayon: float, nb := 9, decalage := deg_to_rad(35.0)) -> Node3D:
	var n := Node3D.new()
	n.name = "Racines"
	var mat := materiau_ecorce(Vector2(2.0, 3.0))
	# La couleur vient des sommets (écorce, mousse, terre) ; 0,8 : avec la vraie écorce, plus claire en moyenne que
	# l'ancien bruit, les racines se lisaient en bois pâle à côté du tronc sombre (essai sur le PC du 04/12).
	mat.set_shader_parameter("couleur", Color(0.8, 0.8, 0.8))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in nb:
		var a := TAU * i / nb + decalage
		var dir := Vector3(cos(a), 0.0, sin(a))
		var portee := rng.randf_range(7.0, 9.5)
		var epais := rng.randf_range(1.7, 2.3)
		var depart_y := rng.randf_range(5.0, 8.0)
		var lacet := rng.randf_range(-1.5, 1.5)
		n.add_child(_racine(dir, rayon, portee, epais, depart_y, lacet, rng.randi(), mat))
		# Une radicelle qui part du flanc de la grande racine.
		var a2 := a + (0.16 if i % 2 == 0 else -0.16)
		var dir2 := Vector3(cos(a2), 0.0, sin(a2))
		n.add_child(_racine(dir2, rayon + 1.5, portee * 0.55, epais * 0.42, 1.6, -lacet * 0.6, rng.randi(), mat))
	return n


## Une racine : tube le long d'une courbe de Bézier (du tronc vers le sol, puis sous terre),
## section en ovale (plus haute que large près du tronc, comme un contrefort), nœuds et torsions.
static func _racine(dir: Vector3, rayon: float, portee: float, epais: float, depart_y: float, lacet: float, graine: int, mat: Material) -> MeshInstance3D:
	var cote := dir.cross(Vector3.UP).normalized()
	var p0 := dir * (rayon * 0.82) + Vector3(0.0, depart_y, 0.0)
	var p1 := dir * (rayon + portee * 0.25) + Vector3(0.0, depart_y * 0.75, 0.0) + cote * lacet * 0.3
	var p2 := dir * (rayon + portee * 0.65) + Vector3(0.0, 0.9, 0.0) + cote * lacet
	var p3 := dir * (rayon + portee * 1.05) + Vector3(0.0, -1.2, 0.0) + cote * lacet * 0.5
	var bruit := FastNoiseLite.new()
	bruit.seed = graine
	bruit.frequency = 0.9
	const ANNEAU := 16
	const PAS := 30
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var anneaux: Array = []
	var prec_t := Vector3.ZERO
	for j in PAS + 1:
		var t := float(j) / PAS
		var pos := _bezier(p0, p1, p2, p3, t)
		var tang := (_bezier(p0, p1, p2, p3, minf(1.0, t + 0.01)) - _bezier(p0, p1, p2, p3, maxf(0.0, t - 0.01))).normalized()
		var droite := tang.cross(Vector3.UP)
		if droite.length() < 0.01:
			droite = cote
		droite = droite.normalized()
		var haut := droite.cross(tang).normalized()
		# Épaisseur : forte au tronc, fine au bout, avec des nœuds.
		var r := lerpf(epais, epais * 0.18, pow(t, 0.8)) * (1.0 + 0.16 * bruit.get_noise_1d(t * 9.0))
		var haut_r := r * lerpf(1.45, 0.85, t)   # contrefort : haut près du tronc
		var large_r := r * lerpf(0.75, 1.05, t)
		var anneau: Array = []
		for k in ANNEAU + 1:
			var ang := TAU * k / ANNEAU
			var bosse := 1.0 + 0.10 * bruit.get_noise_2d(k * 1.7, t * 14.0)
			var off := (droite * cos(ang) * large_r + haut * sin(ang) * haut_r) * bosse
			var normale := (droite * cos(ang) / large_r + haut * sin(ang) / haut_r).normalized()
			anneau.append([pos + off, normale, Vector2(float(k) / ANNEAU, t)])
		anneaux.append(anneau)
	for j in anneaux.size():
		for k in ANNEAU + 1:
			var v = anneaux[j][k]
			var p: Vector3 = v[0]
			var nrm: Vector3 = v[1]
			# Mousse sur le dessus, terre au ras du sol, écorce ailleurs.
			var c := ECORCE
			var dessus := smoothstep(0.45, 0.8, nrm.y) * (0.6 + 0.4 * bruit.get_noise_2d(p.x * 0.7, p.z * 0.7))
			c = c.lerp(MOUSSE, clampf(dessus, 0.0, 0.85))
			if p.y < 0.5:
				c = c.lerp(TERRE, clampf((0.5 - p.y) / 0.8, 0.0, 0.6))
			st.set_color(c)
			st.set_normal(nrm)
			st.set_uv(v[2])
			st.add_vertex(p)
	for j in anneaux.size() - 1:
		for k in ANNEAU:
			var a := j * (ANNEAU + 1) + k
			var b := a + ANNEAU + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(a + 1)
			st.add_index(a + 1)
			st.add_index(b)
			st.add_index(b + 1)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi


static func _bezier(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var u := 1.0 - t
	return a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + d * t * t * t
