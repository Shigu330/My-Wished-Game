extends Node3D
## Relief sculpté d'une zone (SUIVI P-110) : collines, creux et plateaux décrits dans
## donnees/relief.json, plus un léger bruit, ramenés à plat près des bords pour se raccorder
## aux tronçons voisins sans marche.
##
## Le reste du jeu ne voit que cette interface, pour pouvoir passer un jour à un autre terrain
## (Terrain3D, par exemple) sans rien réécrire ailleurs :
##   Relief.hauteur_monde(p)   hauteur du sol sous un point global (0 hors de tout relief) ;
##   relief.hauteur_locale(p)  la même, en coordonnées de la zone ;
##   Relief.appliquer(zone)    construit le relief d'une zone et y pose tout son décor.
##
## Le sol visible est un maillage en grille (0,5 m) peint par le shader du sol : roche sur les
## pentes, terre humide au fond des creux, chemins peints dans le sol (ils suivent les pentes).
## La collision est une HeightMapShape3D (1 m) sur une couche à elle (COUCHE) : le héros la
## touche, alors que Pas (PNJ, bêtes, rondes) l'ignore et suit le sol par la hauteur.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Etages := preload("res://scripts/monde/etages.gd")
const Sol := preload("res://scripts/monde/sol.gd")

## Couche de collision du terrain (couche 10).
const COUCHE := 512
## Pas de la grille visible et de la grille de collision, en mètres.
const PAS_VISUEL := 0.5
const PAS_COLLISION := 1.0
## Le sol visible reste 4 cm sous la collision (le sol plat de l'étage, 5 cm : le relief recouvre
## sans scintiller la bande où les deux se chevauchent, au bord).
const DECALAGE_VISUEL := -0.04

static var _actifs: Array = []
## Reliefs déjà calculés : clé -> [n, hauteurs, maillage, forme de collision].
static var _cache := {}

var taille := 60.0
var _n := 0            # points par côté de la grille de calcul (pas PAS_VISUEL)
var _h := PackedFloat32Array()
var reglages := {}
var _maillage_fait: ArrayMesh
var _forme_faite: HeightMapShape3D


## Les réglages de relief d'une zone (par le nom de son script, ex. « clairiere »), ou {}.
static func donnees_de(nom_zone: String) -> Dictionary:
	var r = Donnees.valeur("relief", "zones", {}).get(nom_zone, {})
	return r if r is Dictionary else {}


## Hauteur du sol sous un point global : celle du relief qui le contient, sinon 0.
static func hauteur_monde(p: Vector3) -> float:
	for r in _actifs:
		if not is_instance_valid(r) or not (r as Node3D).is_inside_tree():
			continue
		var l: Vector3 = (r as Node3D).global_transform.affine_inverse() * p
		var demi: float = r.taille / 2.0
		if absf(l.x) <= demi and absf(l.z) <= demi:
			return (r as Node3D).global_position.y + r.hauteur_locale(l)
	return 0.0


## Le nom d'une zone dans donnees/relief.json : celui de sa scène (ex. « etage_1_combe » pour une
## zone sauvage, dont toutes partagent le même script), sinon celui de son script.
static func cle_de(zone: Node) -> String:
	var sc := str(zone.scene_file_path)
	return sc.get_file().get_basename() if sc != "" else zone._nom_zone()


## Construit le relief d'une zone (si donnees/relief.json en a pour elle) et pose sur le sol tout
## ce que la zone a déjà construit. Rend le relief, ou null.
static func appliquer(zone: Node3D) -> Node3D:
	var reg := donnees_de(cle_de(zone))
	if reg.is_empty():
		return null
	var r: Node3D = load("res://scripts/monde/relief.gd").new()
	r.name = "Relief"
	r.taille = float(zone.taille_terrain)
	r.reglages = reg
	# Un relief déjà calculé (le tronçon revient quand on repasse) est repris tel quel.
	var plats: Array = r._plats(zone)
	var cle := "%s|%s|%s" % [cle_de(zone), str(r.taille), str(plats)]
	var deja: Array = _cache.get(cle, [])
	if deja.is_empty():
		r._calculer(plats)
		await _phase(zone)
	else:
		r._n = deja[0]
		r._h = deja[1]
	zone.add_child(r)
	r._construire(zone, deja)
	if deja.is_empty():
		_cache[cle] = [r._n, r._h, r._maillage_fait, r._forme_faite]
	await _phase(zone)
	r._poser_le_decor(zone)
	return r


## Correction P-161 : dans un tronçon bâti en marchant, une image passe entre le calcul, le maillage et la pose
## du décor (zone_base.souffler) ; ailleurs, tout se fait d'un coup comme avant.
static func _phase(zone: Node) -> void:
	if zone.has_method("souffler"):
		await zone.souffler(true)


func _enter_tree() -> void:
	if not self in _actifs:
		_actifs.append(self)


func _exit_tree() -> void:
	_actifs.erase(self)


## Hauteur du sol en un point de la zone (coordonnées locales ; 0 hors du carré).
func hauteur_locale(p: Vector3) -> float:
	if _n < 2:
		return 0.0
	var demi := taille / 2.0
	var fx := clampf((p.x + demi) / PAS_VISUEL, 0.0, float(_n - 1))
	var fz := clampf((p.z + demi) / PAS_VISUEL, 0.0, float(_n - 1))
	var ix := mini(int(fx), _n - 2)
	var iz := mini(int(fz), _n - 2)
	var tx := fx - ix
	var tz := fz - iz
	var a := _h[iz * _n + ix]
	var b := _h[iz * _n + ix + 1]
	var c := _h[(iz + 1) * _n + ix]
	var d := _h[(iz + 1) * _n + ix + 1]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


## Pente (tangente) du sol en un point de la zone.
func pente_locale(p: Vector3) -> float:
	var e := PAS_VISUEL
	var dx := (hauteur_locale(p + Vector3(e, 0, 0)) - hauteur_locale(p - Vector3(e, 0, 0))) / (2.0 * e)
	var dz := (hauteur_locale(p + Vector3(0, 0, e)) - hauteur_locale(p - Vector3(0, 0, e))) / (2.0 * e)
	return Vector2(dx, dz).length()


# --- Calcul de la hauteur ---

func _calculer(plats: Array) -> void:
	var demi := taille / 2.0
	_n = int(round(taille / PAS_VISUEL)) + 1
	_h = PackedFloat32Array()
	_h.resize(_n * _n)
	# Les ondulations : le bruit est lu sur une grille de 2 m, puis lissé entre ses points.
	var bruit := FastNoiseLite.new()
	bruit.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	bruit.seed = int(reglages.get("graine", 1))
	var b: Dictionary = reglages.get("bruit", {})
	bruit.frequency = float(b.get("frequence", 0.06))
	var amp := float(b.get("amplitude", 0.0))
	var pas_bruit := 4  # en cases de la grille
	var nb := (_n - 1) / pas_bruit + 2
	var grossier := PackedFloat32Array()
	grossier.resize(nb * nb)
	for jz in nb:
		for jx in nb:
			grossier[jz * nb + jx] = amp * bruit.get_noise_2d(-demi + jx * pas_bruit * PAS_VISUEL, -demi + jz * pas_bruit * PAS_VISUEL)
	# À plat près des bords : le tronçon voisin continue sans marche.
	var bord := float(reglages.get("bord", 8.0))
	var attenue := PackedFloat32Array()
	attenue.resize(_n)
	for i in _n:
		attenue[i] = demi - absf(-demi + i * PAS_VISUEL)
	for iz in _n:
		var jz := iz / pas_bruit
		var tz := float(iz % pas_bruit) / pas_bruit
		for ix in _n:
			var jx := ix / pas_bruit
			var tx := float(ix % pas_bruit) / pas_bruit
			var k := jz * nb + jx
			_h[iz * _n + ix] = lerpf(lerpf(grossier[k], grossier[k + 1], tx), lerpf(grossier[k + nb], grossier[k + nb + 1], tx), tz)
	# Les formes, chacune sur son seul rectangle.
	for f in reglages.get("formes", []):
		var c: Array = f.get("pos", [0, 0])
		var rx := float(f.get("rayon", 8.0))
		var rz := float(f.get("rayon_z", rx))
		var haut := float(f.get("hauteur", 1.0))
		var plateau := str(f.get("type", "colline")) == "plateau"
		var dessus := float(f.get("dessus", 0.3))
		var x0 := maxi(0, int(floor((float(c[0]) - rx + demi) / PAS_VISUEL)))
		var x1 := mini(_n - 1, int(ceil((float(c[0]) + rx + demi) / PAS_VISUEL)))
		var z0 := maxi(0, int(floor((float(c[1]) - rz + demi) / PAS_VISUEL)))
		var z1 := mini(_n - 1, int(ceil((float(c[1]) + rz + demi) / PAS_VISUEL)))
		for iz in range(z0, z1 + 1):
			var dz := (-demi + iz * PAS_VISUEL - float(c[1])) / rz
			for ix in range(x0, x1 + 1):
				var dx := (-demi + ix * PAS_VISUEL - float(c[0])) / rx
				var d := sqrt(dx * dx + dz * dz)
				if d >= 1.0:
					continue
				_h[iz * _n + ix] += haut * (1.0 - smoothstep(dessus, 1.0, d)) if plateau else haut * 0.5 * (1.0 + cos(PI * d))
	for iz in _n:
		for ix in _n:
			_h[iz * _n + ix] *= smoothstep(0.0, bord, minf(attenue[ix], attenue[iz]) - 0.5)
	_aplanir(plats)


## Les lieux mis à plat : [centre, demi-taille (Vector2), rond, marge]. Les bâtiments de la zone
## et les lieux marqués « plat » dans les données (une stèle, une porte…).
func _plats(zone: Node3D) -> Array:
	var plats: Array = []
	for e in zone.carte:
		if str(e.get("type", "")) == "bati" and bool(reglages.get("aplanir_bati", true)):
			plats.append([e.pos, (e.taille as Vector2) / 2.0, bool(e.get("rond", false)), 2.0])
	for p in reglages.get("plat", []):
		var c: Array = p.get("pos", [0, 0])
		var r := float(p.get("rayon", 2.0))
		plats.append([Vector3(float(c[0]), 0.0, float(c[1])), Vector2(r, r), true, float(p.get("marge", 2.0))])
	return plats


## Le sol est mis à plat sous chaque lieu, en douceur sur une marge autour.
func _aplanir(plats: Array) -> void:
	var demi := taille / 2.0
	for pl in plats:
		var c: Vector3 = pl[0]
		var t: Vector2 = pl[1]
		# Hors de la zone (le cœur de la tour, par exemple) : rien à faire.
		if absf(c.x) - t.x > demi + 6.0 or absf(c.z) - t.y > demi + 6.0:
			continue
		var cible := hauteur_locale(c)
		# La marge s'élargit avec l'écart de hauteur autour : le talus reste marchable (< 30°).
		var ecart := 0.0
		for k in 16:
			var a := TAU * k / 16.0
			for d in [1.0, 2.0, 4.0]:
				var p := c + Vector3(cos(a) * (t.x + d), 0.0, sin(a) * (t.y + d))
				ecart = maxf(ecart, absf(hauteur_locale(p) - cible))
		var marge := maxf(float(pl[3]), ecart * 3.2)
		var x0 := maxi(0, int(floor((c.x - t.x - marge + demi) / PAS_VISUEL)))
		var x1 := mini(_n - 1, int(ceil((c.x + t.x + marge + demi) / PAS_VISUEL)))
		var z0 := maxi(0, int(floor((c.z - t.y - marge + demi) / PAS_VISUEL)))
		var z1 := mini(_n - 1, int(ceil((c.z + t.y + marge + demi) / PAS_VISUEL)))
		for iz in range(z0, z1 + 1):
			var z := -demi + iz * PAS_VISUEL
			for ix in range(x0, x1 + 1):
				var x := -demi + ix * PAS_VISUEL
				var dehors := 0.0
				if pl[2]:
					# Ellipse (une mare) : distance approchée à son bord.
					dehors = (Vector2((x - c.x) / t.x, (z - c.z) / t.y).length() - 1.0) * minf(t.x, t.y)
				else:
					dehors = Vector2(maxf(absf(x - c.x) - t.x, 0.0), maxf(absf(z - c.z) - t.y, 0.0)).length()
				if dehors >= marge:
					continue
				var i := iz * _n + ix
				_h[i] = lerpf(_h[i], cible, 1.0 - smoothstep(0.0, marge, dehors))


# --- Construction : maillage, collision ---

func _construire(zone: Node3D, deja: Array) -> void:
	var sol: Node = zone.get_node_or_null("Sol")
	# La boîte du sol plat irait couper les creux : la collision devient le relief.
	if sol:
		for c in sol.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).disabled = true
			elif c is MeshInstance3D:
				c.visible = false
	if deja.is_empty():
		_forme_faite = _forme_collision()
		_maillage_fait = _maillage(zone)
	else:
		_maillage_fait = deja[2]
		_forme_faite = deja[3]
	var corps := StaticBody3D.new()
	corps.name = "Terrain"
	corps.collision_layer = COUCHE
	corps.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = _forme_faite
	corps.add_child(cs)
	add_child(corps)
	var mi := MeshInstance3D.new()
	mi.name = "SolRelief"
	mi.mesh = _maillage_fait
	add_child(mi)
	# Les chemins sont peints dans le sol (ils suivent les pentes) : les bandes plates disparaissent.
	for n in zone.get_children():
		if n.has_meta("bande"):
			n.visible = false


func _forme_collision() -> HeightMapShape3D:
	# La grille de collision prend un point sur deux de la grille visible.
	var saut := int(round(PAS_COLLISION / PAS_VISUEL))
	var n := (_n - 1) / saut + 1
	var forme := HeightMapShape3D.new()
	forme.map_width = n
	forme.map_depth = n
	var donnees := PackedFloat32Array()
	donnees.resize(n * n)
	for iz in n:
		for ix in n:
			donnees[iz * n + ix] = _h[iz * saut * _n + ix * saut]
	forme.map_data = donnees
	return forme


func _maillage(zone: Node3D) -> ArrayMesh:
	var demi := taille / 2.0
	var bandes: Array = []
	var couleur_chemin := Color(0.55, 0.47, 0.33)
	for e in zone.carte:
		if str(e.get("type", "")) == "bande":
			bandes.append(e)
			couleur_chemin = e.get("couleur", couleur_chemin)
	var sommets := PackedVector3Array()
	var normales := PackedVector3Array()
	var couleurs := PackedColorArray()
	sommets.resize(_n * _n)
	normales.resize(_n * _n)
	couleurs.resize(_n * _n)
	for iz in _n:
		for ix in _n:
			var i := iz * _n + ix
			var x := -demi + ix * PAS_VISUEL
			var z := -demi + iz * PAS_VISUEL
			var h := _h[i]
			sommets[i] = Vector3(x, h + DECALAGE_VISUEL, z)
			var hg := _h[iz * _n + maxi(ix - 1, 0)]
			var hd := _h[iz * _n + mini(ix + 1, _n - 1)]
			var hh := _h[maxi(iz - 1, 0) * _n + ix]
			var hb := _h[mini(iz + 1, _n - 1) * _n + ix]
			var nrm := Vector3(hg - hd, 2.0 * PAS_VISUEL, hh - hb).normalized()
			normales[i] = nrm
			var pente := Vector2(hd - hg, hb - hh).length() / (2.0 * PAS_VISUEL)
			# r : roche des talus ; g : terre humide au fond des creux ; b : chemin.
			var roche := smoothstep(0.38, 0.56, pente)
			var humide := clampf(-h / 0.9, 0.0, 1.0)
			couleurs[i] = Color(roche, humide, _sur_bande(bandes, x, z), 1.0)
	var indices := PackedInt32Array()
	indices.resize((_n - 1) * (_n - 1) * 6)
	var k := 0
	for iz in _n - 1:
		for ix in _n - 1:
			var a := iz * _n + ix
			var b := a + 1
			var c := a + _n
			var d := c + 1
			indices[k] = a; indices[k + 1] = b; indices[k + 2] = c
			indices[k + 3] = b; indices[k + 4] = d; indices[k + 5] = c
			k += 6
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_COLOR] = couleurs
	tableaux[Mesh.ARRAY_INDEX] = indices
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	var mat := _materiau(zone, couleur_chemin)
	# Les chemins sont calculés à chaque point du sol (P-229) ; la peinture des sommets (b) reste pour les autres usages.
	var parent = zone.get("etage_parent")
	Sol.chemins_relief(mat, bandes, demi, str(parent.get("id_etage")) if parent != null and parent.get("id_etage") != null else "")
	m.surface_set_material(0, mat)
	return m


## Part de chemin en (x, z) : 1 au milieu d'une bande, 0 dehors, en fondu sur ses bords.
func _sur_bande(bandes: Array, x: float, z: float) -> float:
	var w := 0.0
	for e in bandes:
		var c: Vector3 = e.pos
		var t: Vector2 = e.taille / 2.0
		var fondu := clampf(minf(t.x, t.y) * 0.45, 0.3, 1.8)
		var dx := t.x - absf(x - c.x)
		var dz := t.y - absf(z - c.z)
		w = maxf(w, clampf(minf(dx, dz) / fondu + 0.5, 0.0, 1.0))
	return w


## Le même matériau que le sol de l'étage (mêmes couleurs de zones, même grain : aucun raccord),
## avec les pentes, les creux et les chemins peints.
func _materiau(zone: Node3D, couleur_chemin: Color) -> ShaderMaterial:
	var zones: Array = []
	var grain := {}
	var parent = zone.get("etage_parent")
	if parent != null and str(parent.get("id_etage")) != "":
		var id := str(parent.get("id_etage"))
		for t in Etages.troncons(id):
			zones.append({"centre": Vector2(t.origine.x, t.origine.z), "demi": t.taille / 2.0,
				"couleur": t.sol, "feuilles": t.feuilles})
		grain = Etages.etage(id).get("grain", {})
	if zones.is_empty():
		var g := zone.global_position
		zones.append({"centre": Vector2(g.x, g.z), "demi": taille / 2.0, "couleur": zone.couleur_sol, "feuilles": 0.3})
	var m := Sol.materiau_sol(zones, Color(0.30, 0.38, 0.25), grain)
	var id_etage := str(parent.get("id_etage")) if parent != null and parent.get("id_etage") != null else ""
	Sol.peindre_relief(m, Sol.couleur_chemin(couleur_chemin, id_etage), reglages)
	Sol.varier(m, id_etage)
	return m


# --- Le décor sur le sol ---

## Pose sur le sol tout ce que la zone a déjà construit (arbres, rochers, coffres, PNJ, ennemis,
## passages…) et ses points d'arrivée. Ce qui vient après (herbes, bêtes) prend la hauteur seul.
func _poser_le_decor(zone: Node3D) -> void:
	for n in zone.get_children():
		if n == self or not n is Node3D or n is Light3D or n is Camera3D or n.name == "Sol" \
				or n.has_meta("bande") or n == zone.get("heros"):
			continue
		(n as Node3D).position.y += _hauteur_pied(n as Node3D)
	for k in zone.points_arrivee:
		var a: Vector3 = zone.points_arrivee[k]
		a.y += hauteur_locale(a)
		zone.points_arrivee[k] = a


## Hauteur où poser un objet : la plus basse sous son emprise (sur une pente, rien ne flotte).
## L'emprise : ses boîtes de collision (un mur de haie de 12 m), sinon 40 cm autour de son pied.
func _hauteur_pied(n: Node3D) -> float:
	var p := n.position
	var points: Array = [p]
	for c in n.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			var demi: Vector3 = ((c as CollisionShape3D).shape as BoxShape3D).size / 2.0
			var t: Transform3D = n.transform * (c as CollisionShape3D).transform
			for i in 5:
				for j in 5:
					points.append(t * Vector3(lerpf(-demi.x, demi.x, i / 4.0), 0.0, lerpf(-demi.z, demi.z, j / 4.0)))
	if points.size() == 1:
		for d in [Vector3(0.4, 0, 0), Vector3(-0.4, 0, 0), Vector3(0, 0, 0.4), Vector3(0, 0, -0.4)]:
			points.append(p + d)
	var h := INF
	for q in points:
		h = minf(h, hauteur_locale(q))
	return h
