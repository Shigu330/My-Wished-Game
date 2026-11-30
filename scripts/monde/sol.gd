extends RefCounted
## Matériaux du sol et des chemins (shaders/sol.gdshader, shaders/chemin.gdshader).
## Le sol d'un étage est un seul maillage : les couleurs des zones s'y fondent près des bords,
## sans jointure. Le grain vient de textures CC0 (Poly Haven, assets/textures/sol).

const SHADER_SOL := preload("res://shaders/sol.gdshader")
const SHADER_CHEMIN := preload("res://shaders/chemin.gdshader")
const HERBE := "res://assets/textures/sol/herbe.jpg"
const FEUILLES := "res://assets/textures/sol/feuilles.jpg"
const TERRE := "res://assets/textures/sol/terre.jpg"


static func _texture(chemin: String) -> Texture2D:
	return load(chemin) as Texture2D if ResourceLoader.exists(chemin) else null


## zones : [{centre: Vector2 (x, z), demi: côté / 2, couleur: Color, feuilles: 0..1}].
## grain : textures propres à un étage (etages.json › « grain » : {"herbe": chemin, "feuilles": chemin}),
## par exemple de la roche à la Fracture ou des scories aux Fournaises. Sinon, l'herbe et les feuilles.
static func materiau_sol(zones: Array, defaut: Color, grain := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER_SOL
	m.set_shader_parameter("couleur_defaut", defaut)
	var rects := PackedVector4Array()
	var couleurs := PackedVector4Array()
	for z in zones.slice(0, 16):
		var c: Vector2 = z.centre
		rects.append(Vector4(c.x, c.y, float(z.demi), 0.0))
		# Les tableaux d'uniformes ne sont pas convertis : on passe la couleur en linéaire.
		var l: Color = (z.couleur as Color).srgb_to_linear()
		couleurs.append(Vector4(l.r, l.g, l.b, float(z.get("feuilles", 0.0))))
	m.set_shader_parameter("nb_zones", rects.size())
	m.set_shader_parameter("zones_rect", rects)
	m.set_shader_parameter("zones_couleur", couleurs)
	var h := _texture(str(grain.get("herbe", ""))) if grain.has("herbe") else null
	var f := _texture(str(grain.get("feuilles", ""))) if grain.has("feuilles") else null
	if h == null:
		h = _texture(HERBE)
	if f == null:
		f = _texture(FEUILLES)
	if h:
		m.set_shader_parameter("herbe", h)
	if f:
		m.set_shader_parameter("feuilles", f)
	if h == null:
		m.set_shader_parameter("force_grain", 0.0)
	return m


## Chemin de terre de « taille » mètres : bords effrangés sur ses longs côtés (les bouts restent
## nets pour se raccorder à un autre chemin ou au tronçon voisin).
static func materiau_chemin(couleur: Color, taille: Vector2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER_CHEMIN
	m.set_shader_parameter("couleur", couleur)
	m.set_shader_parameter("taille", taille)
	var rapport := maxf(taille.x, taille.y) / maxf(minf(taille.x, taille.y), 0.01)
	if rapport < 1.6:
		m.set_shader_parameter("effranger", Vector2(1.0, 1.0))
	elif taille.y > taille.x:
		m.set_shader_parameter("effranger", Vector2(1.0, 0.0))
	else:
		m.set_shader_parameter("effranger", Vector2(0.0, 1.0))
	m.set_shader_parameter("bord", clampf(minf(taille.x, taille.y) * 0.18, 0.2, 0.8))
	var t := _texture(TERRE)
	if t:
		m.set_shader_parameter("terre", t)
	else:
		m.set_shader_parameter("force_grain", 0.0)
	return m
