extends SceneTree
## Accès (SUIVI P-83) : dans chaque étage, tous les tronçons chargés ensemble comme dans l'étage,
## on part de chaque point d'arrivée et on marche (grille de 0,5 m, capsule du héros) ; chaque
## point d'intérêt (lieu, coffre, ennemi, PNJ) doit être à portée de main d'une case atteinte.
## Avant : jonathan ne trouvait aucun moyen d'aller sur l'îlot du Gouffre (30/11).
## Sur un relief sculpté (relief.gd, P-110), la marche suit le sol et ne passe pas une pente de plus de 45°
## (celle que le héros ne monte plus).
## Lancer : godot --headless --path . -s tests/test_acces.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const R := 0.5
## Un PNJ ou un lieu répond à 2 m de son centre (pnj.gd › rayon), plus la capsule du héros.
## La grille (0,5 m) rapproche ou éloigne la case la plus proche d’au plus 0,35 m.
const PORTEE := 2.7
const Relief := preload("res://scripts/monde/relief.gd")

var echecs: PackedStringArray = []
var nb := 0
var _etages: Array = []
var _id := ""
var _zones: Array = []
var _faux: Node
var _image := 0
var _points_vus := 0


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


func _initialize() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/monde/zone_base.gd")._demarre = true
	var E = load("res://scripts/monde/etages.gd")
	for id in E.etages():
		_etages.append(str(id))
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("-"):
		_etages = _etages.filter(func(e): return e in args)
	_etages.sort()
	var g := GDScript.new()
	g.source_code = "extends Node\nvar id_etage := \"\"\nfunc recharger_troncon(_a = null, _b = null) -> void:\n\tpass\nfunc teleporter(_a = null, _b = null) -> void:\n\tpass\n"
	g.reload()
	_faux = g.new()
	root.add_child(_faux)


func _process(_d: float) -> bool:
	_image += 1
	if _zones.is_empty():
		if _etages.is_empty():
			verifier("Des points d'intérêt ont été vérifiés", _points_vus >= 100, str(_points_vus))
			print("%d tests, %d échec(s)" % [nb, echecs.size()])
			quit(1 if echecs.size() > 0 else 0)
			return false
		_id = _etages.pop_front()
		_faux.id_etage = _id
		var E = load("res://scripts/monde/etages.gd")
		for t in E.troncons(_id):
			if not ResourceLoader.exists(str(t.scene)):
				continue
			load("res://scripts/systeme/partie.gd").zone = str(t.scene)
			var z: Node3D = load(str(t.scene)).instantiate()
			z.etage_parent = _faux
			z.id_troncon = str(t.id)
			z.position = t.origine
			root.add_child(z)
			_zones.append(z)
		_image = 0
		return false
	if _image < 5:
		return false
	_verifier_etage()
	for z in _zones:
		z.queue_free()
	_zones.clear()
	return false


func _libre(esp: PhysicsDirectSpaceState3D, q: PhysicsShapeQueryParameters3D, p: Vector3) -> bool:
	p.y = Relief.hauteur_monde(p)
	q.transform = Transform3D(Basis(), p + Vector3(0.0, 0.95, 0.0))
	for r in esp.intersect_shape(q, 4):
		if not (r.collider is CharacterBody3D):
			return false
	return true


func _verifier_etage() -> void:
	var esp := (_zones[0] as Node3D).get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.5
	q.shape = cap
	q.collide_with_areas = false
	# Le relief est le sol, pas un obstacle : on le suit par sa hauteur.
	q.collision_mask = 0xFFFFFFFF & ~Relief.COUCHE
	# Limites : les tronçons de l'étage.
	var mini := Vector2(INF, INF)
	var maxi := Vector2(-INF, -INF)
	var departs: Array = []
	for z in _zones:
		var demi: float = z.taille_terrain / 2.0
		mini = Vector2(minf(mini.x, z.position.x - demi), minf(mini.y, z.position.z - demi))
		maxi = Vector2(maxf(maxi.x, z.position.x + demi), maxf(maxi.y, z.position.z + demi))
		for k in z.points_arrivee:
			var p: Vector3 = z.to_global(z.points_arrivee[k])
			departs.append([z.id_troncon + "/" + str(k), p])
	# Marche sur le plan du sol (les étages sont plats ; un palier en hauteur garde son arrivée à lui).
	var vu := {}
	var file: Array = []
	for d in departs:
		var p: Vector3 = d[1]
		var c := Vector2i(roundi(p.x / R), roundi(p.z / R))
		if not vu.has(c) and _libre(esp, q, Vector3(c.x * R, 0.0, c.y * R)):
			vu[c] = true
			file.append(c)
	while not file.is_empty():
		var c: Vector2i = file.pop_back()
		for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var v: Vector2i = c + dd
			if vu.has(v) or v.x * R < mini.x or v.x * R > maxi.x or v.y * R < mini.y or v.y * R > maxi.y:
				continue
			var marche := absf(Relief.hauteur_monde(Vector3(v.x * R, 0.0, v.y * R)) - Relief.hauteur_monde(Vector3(c.x * R, 0.0, c.y * R)))
			if marche <= R and _libre(esp, q, Vector3(v.x * R, 0.0, v.y * R)):
				vu[v] = true
				file.append(v)
	# Les points d'intérêt de chaque tronçon.
	var Pnj = load("res://scripts/monde/pnj.gd")
	for z in _zones:
		var hors: PackedStringArray = []
		var points: Array = []
		for n in (z as Node).find_children("*", "Node3D", true, false):
			if n.get_script() == Pnj:
				points.append([str(n.get("nom")), n])
			elif n is StaticBody3D and n.has_meta("coffre") and not n.has_meta("liberer"):
				points.append(["coffre " + str(n.get_meta("coffre")), n])
		for pt in points:
			var p: Vector3 = (pt[1] as Node3D).global_position
			# Un point en hauteur (palier, passerelle) a son propre sol : on le laisse au test de la zone.
			if p.y - Relief.hauteur_monde(p) > 0.8:
				continue
			_points_vus += 1
			var atteint := false
			var rr := int(ceil(PORTEE / R))
			for dx in range(-rr, rr + 1):
				for dz in range(-rr, rr + 1):
					if Vector2(dx, dz).length() * R <= PORTEE and vu.has(Vector2i(roundi(p.x / R) + dx, roundi(p.z / R) + dz)):
						atteint = true
						break
				if atteint:
					break
			if not atteint:
				var l: Vector3 = p - z.position
				hors.append("%s à (%.0f, %.0f)" % [pt[0], l.x, l.z])
		verifier("%s › %s : tout point d'intérêt est atteignable à pied" % [_id, z.id_troncon], hors.is_empty(), "; ".join(hors.slice(0, 6)) + (" … (%d)" % hors.size() if hors.size() > 6 else ""))
