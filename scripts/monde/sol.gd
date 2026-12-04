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
## Grain des taches de terre du sol varié (T-1) : boue et feuilles mortes, en niveaux de gris.
const BOUE := "res://assets/textures/decor/boue_feuilles.jpg"
const Etages := preload("res://scripts/monde/etages.gd")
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


## Sol varié de l'étage (plan studio é18, T-1 ; etages.json › <étage> › sol_varie) : taches de terre et de feuilles,
## herbe moussue, sol plus sombre au pied de la paroi, autour du cœur et sous les bois. Le sol plat de l'étage et
## le sol des reliefs le reçoivent tous deux (même matériau, aucun raccord). Sans « sol_varie », rien ne change.
## {"echelle": m, "terre": "#rrggbb", "mousse": "#rrggbb", "part_terre": 0..1, "part_mousse": 0..1,
##  "terre_sous_bois": 0..1, "pied_paroi": 0..1, "largeur_pied": m, "pied_coeur": 0..1, "largeur_coeur": m, "sous_bois": 0..1}
static func varier(m: ShaderMaterial, id_etage: String) -> void:
	if id_etage == "":
		return
	var e: Dictionary = Etages.etage(id_etage)
	var v: Dictionary = e.get("sol_varie", {})
	if v.is_empty():
		return
	m.set_shader_parameter("varie", true)
	var b := _texture(str(v.get("boue", BOUE)))
	if b:
		m.set_shader_parameter("boue", b)
	m.set_shader_parameter("echelle_varie", maxf(float(v.get("echelle", 22.0)), 1.0))
	# Couleurs en linéaire, comme celles des zones (voir materiau_sol).
	m.set_shader_parameter("terre_couleur", Color.html(str(v.get("terre", "#665238"))).srgb_to_linear())
	m.set_shader_parameter("mousse_couleur", Color.html(str(v.get("mousse", "#384f29"))).srgb_to_linear())
	for cle in ["part_terre", "part_mousse", "terre_sous_bois", "pied_paroi", "pied_coeur", "sous_bois"]:
		if v.has(cle):
			m.set_shader_parameter(cle, clampf(float(v[cle]), 0.0, 1.0))
	for cle in ["largeur_pied", "largeur_coeur"]:
		if v.has(cle):
			m.set_shader_parameter(cle, maxf(float(v[cle]), 0.5))
	var c: Dictionary = Etages.coeur(id_etage)
	var centre: Vector3 = c.pos if not c.is_empty() else Vector3.ZERO
	m.set_shader_parameter("centre_etage", Vector2(centre.x, centre.z))
	m.set_shader_parameter("rayon_paroi", float(e.get("paroi", 0.0)))
	if not c.is_empty():
		m.set_shader_parameter("coeur", Vector3(centre.x, centre.z, float(c.rayon)))


## Couleur des chemins de l'étage (plan studio é18, T-2 ; etages.json › <étage> › sol_varie › chemin) : la couleur
## donnée par le lieu, tirée vers le brun de la terre du sous-bois (« teinte », dosée par « melange ») et assombrie
## (« clarte »). Sans réglage, la couleur du lieu reste telle quelle.
static func couleur_chemin(couleur: Color, id_etage: String) -> Color:
	if id_etage == "":
		return couleur
	var r: Dictionary = Etages.etage(id_etage).get("sol_varie", {}).get("chemin", {})
	if r.is_empty():
		return couleur
	var c := couleur.lerp(Color.html(str(r.get("teinte", "#6e5638"))), clampf(float(r.get("melange", 0.5)), 0.0, 1.0))
	var k := clampf(float(r.get("clarte", 1.0)), 0.3, 1.5)
	return Color(c.r * k, c.g * k, c.b * k, couleur.a)
