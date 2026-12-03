extends RefCounted
## Matériaux du sol et des chemins (shaders/sol.gdshader, shaders/chemin.gdshader).
## Le sol d'un étage est un seul maillage : les couleurs des zones s'y fondent près des bords,
## sans jointure. Le grain vient de textures CC0 (Poly Haven, assets/textures/sol).

const SHADER_SOL := preload("res://shaders/sol.gdshader")
const SHADER_CHEMIN := preload("res://shaders/chemin.gdshader")
const HERBE := "res://assets/textures/sol/herbe.jpg"
const FEUILLES := "res://assets/textures/sol/feuilles.jpg"
const TERRE := "res://assets/textures/sol/terre.jpg"
## Cartes de relief (normales OpenGL) des textures par défaut (03/12).
const HERBE_NORMALE := "res://assets/textures/sol/herbe_normale.jpg"
const FEUILLES_NORMALE := "res://assets/textures/sol/feuilles_normale.jpg"
const TERRE_NORMALE := "res://assets/textures/sol/terre_normale.jpg"
## Nombre de tronçons à relief qu'un étage peut avoir (trous du sol plat, shaders/sol.gdshader).
const MAX_TROUS := 16


static func _texture(chemin: String) -> Texture2D:
	return load(chemin) as Texture2D if ResourceLoader.exists(chemin) else null


## zones : [{centre: Vector2 (x, z), demi: côté / 2, couleur: Color, feuilles: 0..1}].
## grain : textures propres à un étage (etages.json › « grain » : {"herbe": chemin, "feuilles": chemin}),
## par exemple de la roche à la Fracture ou des scories aux Fournaises. Sinon, l'herbe et les feuilles.
## Clés en plus (03/12) : « herbe_normale », « feuilles_normale » (cartes de relief), « force_couleur »
## (nuances de couleur de la texture, 0..1) et « force_relief ». Un étage qui donne ses propres textures sans
## leurs cartes de relief n'a pas de relief (jamais la carte d'une autre texture).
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
		m.set_shader_parameter("force_couleur", 0.0)
	var propre := grain.has("herbe")
	var hn := _texture(str(grain.get("herbe_normale", ""))) if grain.has("herbe_normale") else (null if propre else _texture(HERBE_NORMALE))
	var fn := _texture(str(grain.get("feuilles_normale", ""))) if grain.has("feuilles_normale") else (null if propre else _texture(FEUILLES_NORMALE))
	if hn and fn:
		m.set_shader_parameter("herbe_normale", hn)
		m.set_shader_parameter("feuilles_normale", fn)
		m.set_shader_parameter("avec_normales", true)
	if grain.has("force_couleur"):
		m.set_shader_parameter("force_couleur", clampf(float(grain.force_couleur), 0.0, 1.0))
	if grain.has("force_relief"):
		m.set_shader_parameter("force_relief", clampf(float(grain.force_relief), 0.0, 2.0))
	return m


## Le sol d'un relief (relief.gd) : roche sur les pentes, terre humide au fond des creux et chemins,
## lus dans la couleur des sommets (r, g, b). reglages : donnees/relief.json (« roche », « humide »).
static func peindre_relief(m: ShaderMaterial, couleur_chemin: Color, reglages := {}) -> void:
	m.set_shader_parameter("relief", true)
	m.set_shader_parameter("chemin_couleur", couleur_chemin)
	if reglages.has("roche"):
		m.set_shader_parameter("roche_couleur", Color.html(str(reglages.roche)))
	if reglages.has("humide"):
		m.set_shader_parameter("humide_couleur", Color.html(str(reglages.humide)))
	var t := _texture(TERRE)
	if t:
		m.set_shader_parameter("terre", t)
	var tn := _texture(TERRE_NORMALE)
	if tn:
		m.set_shader_parameter("terre_normale", tn)


## Trous dans le sol plat de l'étage : les carrés où un relief a son propre sol (sinon le disque
## plat couvrirait le fond des creux). rects : [Vector4(centre x, centre z, demi-côté, 0)].
static func trouer(m: ShaderMaterial, rects: Array) -> void:
	if rects.size() > MAX_TROUS:
		push_error("Sol : %d tronçons à relief dans un étage, le sol plat n'en troue que %d." % [rects.size(), MAX_TROUS])
	var t := PackedVector4Array()
	for r in rects.slice(0, MAX_TROUS):
		t.append(r)
	m.set_shader_parameter("nb_trous", t.size())
	m.set_shader_parameter("trous", t)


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
		m.set_shader_parameter("force_couleur", 0.0)
	var tn := _texture(TERRE_NORMALE)
	if tn:
		m.set_shader_parameter("terre_normale", tn)
		m.set_shader_parameter("avec_normales", true)
	return m
