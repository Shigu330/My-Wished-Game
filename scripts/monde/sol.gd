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
## Bandes de chemin d'un relief que le sol calcule à chaque point (sol.gdshader › bandes).
const MAX_BANDES := 32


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


## Chemins d'un relief calculés à chaque point (SUIVI P-229) : les bandes de la zone (« pos », « taille », en
## coordonnées du tronçon) et le demi-côté du tronçon. Un bout de bande qui touche le bord du tronçon (à 1 m près)
## le dépasse de 2 m : le chemin va jusqu'au bord sans fondu, et rejoint celui du tronçon voisin. Près du bord, la
## terre prend la teinte commune de l'étage (etages.json › sol_varie › chemin : « teinte » × « clarte ») ; sans
## elle, la couleur du chemin du tronçon reste partout.
static func chemins_relief(m: ShaderMaterial, bandes: Array, demi: float, id_etage := "") -> void:
	var v := bandes_relief(bandes, demi)
	if v.size() > MAX_BANDES:
		push_error("Sol : %d bandes de chemin dans un tronçon, le relief n'en calcule que %d." % [v.size(), MAX_BANDES])
		v = v.slice(0, MAX_BANDES)
	m.set_shader_parameter("nb_bandes", v.size())
	m.set_shader_parameter("bandes", v)
	m.set_shader_parameter("demi_troncon", demi)
	m.set_shader_parameter("chemin_bord", couleur_chemin_commune(id_etage, m.get_shader_parameter("chemin_couleur")))
	# Méandres et largeur qui varie (é20, V-4) : etages.json › sol_varie › chemin › « sinueux », « onde », « largeur_varie ».
	var r: Dictionary = Etages.etage(id_etage).get("sol_varie", {}).get("chemin", {}) if id_etage != "" else {}
	m.set_shader_parameter("chemin_sinueux", clampf(float(r.get("sinueux", 0.0)), 0.0, 4.0))
	m.set_shader_parameter("chemin_onde", clampf(float(r.get("onde", 26.0)), 8.0, 80.0))
	m.set_shader_parameter("chemin_largeur_varie", clampf(float(r.get("largeur_varie", 0.0)), 0.0, 0.5))


## Les bandes [centre x, z ; demi-côtés x, z], les bouts au bord du tronçon prolongés de 2 m au-delà.
static func bandes_relief(bandes: Array, demi: float) -> PackedVector4Array:
	var v := PackedVector4Array()
	for e in bandes:
		var c: Vector3 = e.pos
		var h: Vector2 = (e.taille as Vector2) / 2.0
		var x0 := c.x - h.x
		var x1 := c.x + h.x
		var z0 := c.z - h.y
		var z1 := c.z + h.y
		if x0 <= -demi + 1.0:
			x0 = -demi - 2.0
		if x1 >= demi - 1.0:
			x1 = demi + 2.0
		if z0 <= -demi + 1.0:
			z0 = -demi - 2.0
		if z1 >= demi - 1.0:
			z1 = demi + 2.0
		v.append(Vector4((x0 + x1) / 2.0, (z0 + z1) / 2.0, (x1 - x0) / 2.0, (z1 - z0) / 2.0))
	return v


## La teinte commune des chemins de l'étage (« teinte » × « clarte » de sol_varie › chemin), ou « defaut » sans elle.
static func couleur_chemin_commune(id_etage: String, defaut) -> Color:
	var d: Color = defaut if defaut is Color else Color(0.55, 0.47, 0.33)
	if id_etage == "":
		return d
	var r: Dictionary = Etages.etage(id_etage).get("sol_varie", {}).get("chemin", {})
	if r.is_empty():
		return d
	var t := Color.html(str(r.get("teinte", "#6e5638")))
	var k := clampf(float(r.get("clarte", 1.0)), 0.3, 1.5)
	return Color(t.r * k, t.g * k, t.b * k, 1.0)


## Trous dans le sol plat de l'étage : les rectangles où un relief a son propre sol (sinon le disque
## plat couvrirait le fond des creux). rects : [Vector4(centre x, centre z, demi-côté x, demi-côté z)], voir trous_reliefs.
## Les trous du sol plat pour des tronçons à relief : carres = [{centre: Vector2, demi: float}]. Chaque côté garde
## 30 cm de sol plat (il passe sous le bord du relief, sans fente entre les deux), SAUF un côté collé à un autre
## tronçon à relief : là, les deux reliefs se touchent et le sol plat ne doit rien laisser entre eux (avant, une
## bande d'herbe de 60 cm, sans chemin, coupait chaque chemin au raccord de deux tronçons ; SUIVI P-229).
static func trous_reliefs(carres: Array) -> Array:
	const BORD := 0.3
	var rects: Array = []
	for a in carres:
		var c: Vector2 = a.centre
		var h := float(a.demi)
		var marge := [BORD, BORD, BORD, BORD]  # -x, +x, -z, +z
		for b in carres:
			if b == a:
				continue
			var cb: Vector2 = b.centre
			var hb := float(b.demi)
			# Un voisin couvre tout le côté : collé à lui (à 1 cm près) et au moins aussi long.
			if absf(cb.y - c.y) <= hb - h + 0.01:
				if absf((c.x - h) - (cb.x + hb)) < 0.01:
					marge[0] = 0.0
				if absf((c.x + h) - (cb.x - hb)) < 0.01:
					marge[1] = 0.0
			if absf(cb.x - c.x) <= hb - h + 0.01:
				if absf((c.y - h) - (cb.y + hb)) < 0.01:
					marge[2] = 0.0
				if absf((c.y + h) - (cb.y - hb)) < 0.01:
					marge[3] = 0.0
		var x0: float = c.x - h + marge[0]
		var x1: float = c.x + h - marge[1]
		var z0: float = c.y - h + marge[2]
		var z1: float = c.y + h - marge[3]
		rects.append(Vector4((x0 + x1) / 2.0, (z0 + z1) / 2.0, (x1 - x0) / 2.0, (z1 - z0) / 2.0))
	return rects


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
