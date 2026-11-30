extends SceneTree
## Places des coffres (SUIVI P-66) : dans chaque zone, aucun coffre n'est encastré dans un mur,
## un tronc, un rocher ou un bâtiment (avant : un coffre dans un mur de troncs, vu en jeu par
## jonathan le 30/11). On cherche, autour du coffre (son volume, un peu réduit), tout autre corps
## solide de la zone ; et on vérifie qu'on peut s'en approcher : un des quatre côtés est libre.
## Les coffres des niches (obstacle de terrain) sont vérifiés sans leur obstacle.
## Lancer : godot --headless --path . -s tests/test_coffres_places.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

var echecs: PackedStringArray = []
var nb := 0
var _scenes: Array = []
var _zone: Node3D = null
var _chemin := ""
var _image := 0
var _coffres_vus := 0
var _faux_etage: Node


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
	for f in DirAccess.get_files_at("res://scenes/zones"):
		if f.ends_with(".tscn"):
			_scenes.append("res://scenes/zones/" + f)
	# Les zones sauvages (labyrinthes autour des étages) : coffres dans les impasses.
	for f in DirAccess.get_files_at("res://scenes/zones/sauvage"):
		if f.ends_with(".tscn"):
			_scenes.append("res://scenes/zones/sauvage/" + f)
	_scenes.sort()
	var g := GDScript.new()
	g.source_code = "extends Node\nvar id_etage := \"\"\nfunc recharger_troncon(_a = null, _b = null) -> void:\n\tpass\n"
	g.reload()
	_faux_etage = g.new()
	root.add_child(_faux_etage)
	verifier("Des zones à vérifier", _scenes.size() >= 20, str(_scenes.size()))


func _process(_d: float) -> bool:
	_image += 1
	if _zone == null:
		if _scenes.is_empty():
			verifier("Des coffres ont été vérifiés", _coffres_vus >= 40, str(_coffres_vus))
			print("%d tests, %d échec(s)" % [nb, echecs.size()])
			quit(1 if echecs.size() > 0 else 0)
			return false
		_chemin = _scenes.pop_front()
		load("res://scripts/systeme/partie.gd").zone = _chemin.get_file().get_basename()
		_zone = load(_chemin).instantiate()
		if _chemin.contains("/sauvage/"):
			# Une zone sauvage reçoit son étage et son tronçon de l'étage qui la charge (etage.gd).
			var nom := _chemin.get_file().get_basename()
			var m := RegEx.create_from_string("^(etage_\\d+)_(.+)$").search(nom)
			_faux_etage.id_etage = m.get_string(1)
			_zone.etage_parent = _faux_etage
			_zone.id_troncon = m.get_string(2)
		root.add_child(_zone)
		_image = 0
		return false
	if _image < 4:
		return false
	_verifier_zone()
	_zone.queue_free()
	_zone = null
	return false


## Les corps solides (autres que le coffre, le sol et les obstacles de niche) qui touchent la boîte.
func _touche(espace: PhysicsDirectSpaceState3D, base: Transform3D, taille: Vector3, exclus: Array) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var b := BoxShape3D.new()
	b.size = taille
	q.shape = b
	q.transform = base
	q.exclude = exclus
	q.collide_with_areas = false
	var noms: Array = []
	for r in espace.intersect_shape(q, 16):
		var c: Object = r.get("collider")
		if c == null or c is CharacterBody3D or (c is Node and (c as Node).has_meta("obstacle_terrain")):
			continue
		noms.append(c)
	return noms


## Un maillage visible (hors coffre, sol et groupes) qui entre dans le volume du coffre : son nom, ou "".
func _decor_dans(coffre: Node, t: Transform3D, obstacles: Array) -> String:
	var boite := t * AABB(Vector3(-0.4, 0.2, -0.2), Vector3(0.8, 0.45, 0.4))
	for v in _zone.find_children("*", "GeometryInstance3D", true, false):
		if v is MultiMeshInstance3D or coffre.is_ancestor_of(v) or not (v as GeometryInstance3D).is_visible_in_tree():
			continue
		# L'obstacle d'une niche (ronces, rocher…) cache le coffre exprès.
		if obstacles.any(func(o): return (o as Node).is_ancestor_of(v)):
			continue
		if v is Label3D or v is Sprite3D or v is GPUParticles3D or v is CPUParticles3D:
			continue
		var bb: AABB = (v as GeometryInstance3D).global_transform * (v as VisualInstance3D).get_aabb()
		# Le sol et les planchers (plats, sous le coffre) ne comptent pas, ni les grands volumes (salle, paroi),
		# ni les arbres (leur boîte englobe le feuillage ; le tronc, solide, est vérifié par la physique).
		if bb.size.y < 0.15 or bb.end.y < boite.position.y + 0.05 or bb.size.x > 12.0 or bb.size.z > 12.0 or bb.size.y > 2.5:
			continue
		if bb.intersects(boite):
			return "%s à %s (%s)" % [v.name, str(bb.get_center().round()), str(v.get_parent().get_parent().name if v.get_parent().get_parent() else "")]
	return ""


func _verifier_zone() -> void:
	var espace := _zone.get_world_3d().direct_space_state
	var encastres: PackedStringArray = []
	var coinces: PackedStringArray = []
	var niches := {}
	for n in _zone.find_children("*", "StaticBody3D", true, false):
		if n.has_meta("liberer"):
			niches[n] = true
	# Les obstacles des niches (ronces, rocher…) : tout ce qui est à moins de 2,5 m d'un coffre enfermé.
	var obstacles: Array = []
	var noeuds_obstacles: Array = []
	for n in _zone.find_children("*", "CollisionObject3D", true, false):
		for c in niches:
			if n != c and (n as Node3D).global_position.distance_to((c as Node3D).global_position) < 2.5:
				obstacles.append((n as CollisionObject3D).get_rid())
				noeuds_obstacles.append(n)
	for n in _zone.find_children("*", "StaticBody3D", true, false):
		if not n.has_meta("coffre"):
			continue
		_coffres_vus += 1
		var corps := n as StaticBody3D
		var t := corps.global_transform
		var exclus: Array = [corps.get_rid()] + obstacles
		# Le volume du coffre, réduit de 10 cm de chaque côté et levé au-dessus du sol.
		var dedans := Transform3D(t.basis, t.origin + Vector3.UP * 0.45)
		var touches := _touche(espace, dedans, Vector3(0.9, 0.5, 0.5), exclus)
		if not touches.is_empty():
			encastres.append("%s dans %s" % [n.get_meta("coffre"), ", ".join(touches.map(func(c): return "%s %s à %s" % [(c as Node).name, ",".join((c as Node).get_children().map(func(k): return k.name)), str((c as Node3D).global_position.round())]))])
			continue
		# Un décor visible sans collision (caillou, cristal…) dans le coffre (P-75).
		var dans_decor := _decor_dans(n, t, noeuds_obstacles)
		if dans_decor != "":
			encastres.append("%s dans le décor %s" % [n.get_meta("coffre"), dans_decor])
			continue
		# Accès : une place de 0,8 m devant, derrière ou sur un côté, sans rien de solide.
		var libre := false
		for d in [Vector3(0, 0, 1.1), Vector3(0, 0, -1.1), Vector3(1.3, 0, 0), Vector3(-1.3, 0, 0)]:
			var place := Transform3D(t.basis, t.origin + t.basis * d + Vector3.UP * 0.6)
			if _touche(espace, place, Vector3(0.6, 0.8, 0.6), exclus).is_empty():
				libre = true
				break
		if not libre:
			coinces.append(str(n.get_meta("coffre")))
	var z := _chemin.get_file().get_basename()
	verifier("%s : aucun coffre dans un mur, un tronc ou un bâtiment" % z, encastres.is_empty(), "; ".join(encastres))
	verifier("%s : chaque coffre a un côté libre pour l'ouvrir" % z, coinces.is_empty(), ", ".join(coinces))
