extends SceneTree
## Captures des habitants au travail (SUIVI P-42) : chaque habitant de Souchebrune (et Bastien sur
## la route) à chaque étape de sa routine, de face et de trois quarts ; puis le héros qui approche
## (l'habitant se tourne vers lui) et une vue d'ensemble de la place.
## Lancer : godot --path . -s res://tests/capture_habitants.gd -- <dossier de sortie> [tobie joran …]
## Prend habitant_<nom>_<étape>_<angle>.png, habitant_<nom>_heros.png et habitants_place.png.
## Ne touche ni à la sauvegarde ni aux options.

const ZONES := {"souchebrune": "res://scenes/zones/souchebrune.tscn", "route": "res://scenes/zones/route.tscn"}
const ATTENTE := 1.4  # secondes de jeu : le geste a le temps de se poser
const Aide := preload("res://tests/aide_capture.gd")
const Pas := preload("res://scripts/monde/pas.gd")

var P
var sortie := "user://"
var zone: Node3D = null
var cam: Camera3D
var file: Array = []  # [pnj, étape (-1 : héros), angle]
var temps := 0.0
var prise := 0
var cle_zone := ""
var restantes: Array = []
## Noms courts à capturer (ex. « tobie joran ») ; vide : tous.
var seulement: PackedStringArray = []
var _f_dir: Array = []
var _dir := Vector3.FORWARD
var _recul := 3.4
var _caches: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	seulement = args.slice(1)
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["joran_aren"] = "rentrer"
	load("res://scripts/monde/zone_base.gd")._demarre = true
	restantes = ZONES.keys()
	_zone_suivante()


func _zone_suivante() -> void:
	if zone:
		zone.queue_free()
	cle_zone = restantes.pop_front()
	zone = load(ZONES[cle_zone]).instantiate()
	root.add_child(zone)
	cam = Camera3D.new()
	cam.fov = 50.0
	root.add_child(cam)
	file.clear()
	prise = 0
	temps = -1.5  # le décor et la vie se posent


func _habitants() -> Array:
	var l: Array = []
	for n in zone.find_children("*", "Node3D", true, false):
		if n.get_script() == load("res://scripts/monde/pnj.gd") and not n.etapes.is_empty() \
				and (seulement.is_empty() or _court(n.nom) in seulement):
			l.append(n)
	return l


func _court(n: String) -> String:
	return n.get_slice(",", 0).to_lower().replace(" ", "_").replace("è", "e").replace("ë", "e")


func _process(delta: float) -> bool:
	temps += delta
	if temps < 0.0:
		return false
	if file.is_empty() and prise == 0:
		cam.make_current()
		if zone.heros:
			zone.heros.global_position = Vector3(0, 0, 200)
		for p in _habitants():
			for i in p.etapes.size():
				for angle in [0.0, 55.0]:
					file.append([p, i, angle])
			file.append([p, -1, 0.0])
		if cle_zone == "souchebrune" and seulement.is_empty():
			file.append([null, -2, 0.0])
		if file.is_empty():
			if restantes.is_empty():
				quit(0)
				return true
			_zone_suivante()
			return false
		prise = 1
		_placer(file[0])
		temps = 0.0
		return false
	if temps < ATTENTE:
		_suivre(file[0])
		return false
	var f: Array = file.pop_front()
	var nom := "habitants_place" if f[0] == null else \
		("habitant_%s_heros" % _court(f[0].nom) if f[1] == -1 else "habitant_%s_%d_%d" % [_court(f[0].nom), f[1], int(f[2])])
	root.get_viewport().get_texture().get_image().save_png(sortie + nom + ".png")
	print("Capture : " + nom)
	if file.is_empty():
		if restantes.is_empty():
			quit(0)
			return true
		_zone_suivante()
		return false
	_placer(file[0])
	temps = 0.0
	return false


## Met l'habitant à son étape (il y fait son geste), ou fait approcher le héros.
func _placer(f: Array) -> void:
	var p = f[0]
	if p == null:
		zone.heros.global_position = Vector3(0, 0, 200)
		cam.global_position = Vector3(0.0, 9.0, 13.0)
		cam.look_at(Vector3(0.0, 0.5, 0.0))
		_mini_carte(false)
		return
	if f[1] >= 0:
		zone.heros.global_position = Vector3(0, 0, 200)
		var e: Dictionary = p.etapes[f[1]]
		p.position = Vector3(float(e.vers[0]), p.position.y, float(e.vers[1]))
		p._etape = f[1]
		p._en_route = true
		p._process(0.016)
		p._reste = 99.0
		# Le regard d'abord, pour cadrer de face.
		for i in 60:
			p._process(0.05)
	else:
		# P-212 : posé sans regarder, le héros se tenait dans le feu de Mère Hulotte ou dans la charrette de
		# Bastien. On fait le tour de l'habitant (2,6 m) jusqu'à une place libre : sur le sol (pas sur un étal), ni solide, ni objet du décor.
		var ex: Array[RID] = [(zone.heros as CollisionObject3D).get_rid()]
		var monde := zone.get_world_3d()
		var devant: Vector3 = p.global_position - p.global_transform.basis.x * 2.6
		for k in 12:
			var essai := Aide.sol(monde, p.global_position + (-p.global_transform.basis.x).rotated(Vector3.UP, TAU * k / 12.0) * 2.6, ex)
			if Aide.au_niveau_du_sol(essai) and not Pas.dans_un_solide(monde, essai, 0.45, ex) and not Aide.encombre(zone, essai):
				devant = essai
				break
		zone.heros.global_position = devant + Vector3(0.0, 0.05, 0.0)
		for i in 60:
			p._process(0.05)
	_suivre(f)


func _suivre(f: Array) -> void:
	var p = f[0]
	if p == null:
		return
	var face: Vector3 = p.global_transform.basis.z
	face.y = 0.0
	var dir := face.normalized().rotated(Vector3.UP, deg_to_rad(f[2]))
	if f[1] == -1:
		dir = (p.global_transform.basis.z + p.global_transform.basis.x).normalized()
	# Un angle dégagé : rien (maison, étal, feuillage, lampadaire) entre la caméra et l'habitant.
	# Cherché une fois par prise : les obstacles sans collision se voient à leur boîte englobante.
	if _f_dir != f:
		_f_dir = f
		_dir = dir
		# Chaque angle (et deux reculs) reçoit un score : visées bouchées, caméra dans un objet.
		var obstacles := _obstacles(p)
		var meilleur := INF
		for recul in [3.4, 2.4, 1.8]:
			for essai in [0.0, 35.0, -35.0, 70.0, -70.0, 110.0, -110.0, 150.0, -150.0, 180.0]:
				var d := dir.rotated(Vector3.UP, deg_to_rad(essai))
				var oeil: Vector3 = p.global_position + d * recul + Vector3(0.0, 1.5, 0.0)
				var score := 0.0
				for bo in obstacles:
					var b := bo as AABB
					if b.grow(0.25).has_point(oeil):
						score += 3.0
					# Trois visées : la tête, le torse et les genoux.
					for h in [1.6, 1.0, 0.4]:
						var cible: Vector3 = p.global_position + Vector3(0.0, h, 0.0) + d * 0.45
						if b.intersects_segment(oeil, cible) != null:
							score += 1.0
				# Les murs et les meubles solides (collisions), même faits d'un seul gros maillage.
				var espace := zone.get_world_3d().direct_space_state
				var sphere := PhysicsShapeQueryParameters3D.new()
				var forme := SphereShape3D.new()
				forme.radius = 0.3
				sphere.shape = forme
				sphere.transform = Transform3D(Basis(), oeil)
				if not espace.intersect_shape(sphere, 1).is_empty():
					score += 3.0
				for h in [1.6, 1.0, 0.4]:
					var q := PhysicsRayQueryParameters3D.create(oeil, p.global_position + Vector3(0.0, h, 0.0) + d * 0.45)
					if not espace.intersect_ray(q).is_empty():
						score += 1.0
				score += 0.0 if recul > 3.0 else (0.3 if recul > 2.0 else 0.6)
				if score < meilleur:
					meilleur = score
					_dir = d
					_recul = recul
		if meilleur >= 1.0:
			print("  angle imparfait pour %s (score %.1f, %d obstacles)" % [_court(p.nom), meilleur, obstacles.size()])
	dir = _dir
	var vise: Vector3 = p.global_position + Vector3(0.0, 0.9, 0.0)
	cam.global_position = p.global_position + dir * _recul + Vector3(0.0, 1.5, 0.0)
	if f[1] == -1:
		# P-212 : le héros qui approche n'entrait qu'à moitié, coupé au bord de l'image. On cadre les deux,
		# de côté (perpendiculaire à la ligne qui les relie), en visant entre eux.
		var axe: Vector3 = (zone.heros.global_position - p.global_position) * Vector3(1, 0, 1)
		var cote := axe.cross(Vector3.UP).normalized()
		vise = (p.global_position + zone.heros.global_position) * 0.5 + Vector3(0.0, 0.9, 0.0)
		# Le côté le moins bouché (un étal cachait le héros de Joran) : visées vers l'un et l'autre.
		var monde := zone.get_world_3d()
		var gene_a := 0
		var gene_b := 0
		for c in [p.global_position, zone.heros.global_position]:
			var cible: Vector3 = c + Vector3(0.0, 1.0, 0.0)
			gene_a += Aide.gene(monde, self, vise + cote * 4.4 + Vector3(0.0, 0.6, 0.0), cible, [(zone.heros as CollisionObject3D).get_rid()])
			gene_b += Aide.gene(monde, self, vise - cote * 4.4 + Vector3(0.0, 0.6, 0.0), cible, [(zone.heros as CollisionObject3D).get_rid()])
		if gene_b < gene_a or (gene_b == gene_a and cote.dot(dir) < 0.0):
			cote = -cote
		cam.global_position = vise + cote * maxf(_recul, 3.4) * 1.3 + Vector3(0.0, 0.6, 0.0)
	cam.look_at(vise)
	_estomper(cam.global_position, vise)
	_ecarter_voisins(p, cam.global_position, vise)
	_mini_carte(f[1] == -1)


## P-212 : un autre habitant, qui suit sa routine pendant l'attente, entrait dans la caméra (bras et coiffe
## en gros plan). On cache, à chaque image, ceux qui sont dans le champ et plus près de l'œil que l'habitant
## filmé (ou tout contre l'œil).
var _voisins_caches: Array = []
func _ecarter_voisins(p: Node3D, a: Vector3, b: Vector3) -> void:
	for v in _voisins_caches:
		if is_instance_valid(v):
			v.visible = true
	_voisins_caches.clear()
	var loin := a.distance_to(b)
	for n in zone.find_children("*", "Node3D", true, false):
		if n == p or n.get_script() != load("res://scripts/monde/pnj.gd"):
			continue
		var devant := false
		for h in [0.3, 0.9, 1.6]:
			for cote in [-0.4, 0.0, 0.4]:  # un bras ou une épaule qui dépasse au bord de l'image
				var c: Vector3 = n.global_position + Vector3(0.0, h, 0.0) + cam.global_basis.x * cote
				if c.distance_to(a) < 1.2 or (cam.is_position_in_frustum(c) and c.distance_to(a) < loin - 0.6):
					devant = true
		if devant:
			n.visible = false
			_voisins_caches.append(n)


## La mini-carte suit le héros : garé à 200 m pour les vues d'habitants, elle n'était qu'un disque noir.
## On la cache sur ces vues, on la garde sur la vue « _heros ». Elle règle elle-même sa visibilité à
## chaque image : on suspend donc son _process tant qu'elle est cachée.
func _mini_carte(montree: bool) -> void:
	for n in root.find_children("*", "PanelContainer", true, false):
		if n.get_script() == load("res://scripts/interface/minimap.gd"):
			n.set_process(montree)
			n.visible = montree


## Comme la caméra du jeu : les décors « estompables » (arbres…) qui coupent la vue sont
## retirés de l'image, sinon une branche au premier plan cache l'habitant.
func _estomper(a: Vector3, b: Vector3) -> void:
	for d in _caches:
		if is_instance_valid(d):
			d.visible = true
	_caches.clear()
	var a2 := Vector2(a.x, a.z)
	var ab := Vector2(b.x, b.z) - a2
	var l2 := maxf(ab.length_squared(), 0.0001)
	for n in root.get_tree().get_nodes_in_group("estompable"):
		var d := n as Node3D
		if d == null or not d.is_inside_tree() or not d.visible:
			continue
		var p2 := Vector2(d.global_position.x, d.global_position.z)
		var r := float(d.get_meta("rayon_estompe", 1.0))
		var t := clampf((p2 - a2).dot(ab) / l2, 0.0, 1.0)
		if t < 0.98 and (a2 + ab * t).distance_to(p2) <= r + 0.4:
			d.visible = false
			_caches.append(d)


## Boîtes englobantes (dans le monde) de tout ce qui peut boucher la vue, sauf l'habitant
## lui-même, l'herbe, les fleurs et les textes.
func _obstacles(p: Node3D) -> Array:
	var l: Array = []
	for n in zone.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g is Label3D or g is MultiMeshInstance3D or not g.is_visible_in_tree() or p.is_ancestor_of(g):
			continue
		var b: AABB = g.global_transform * g.get_aabb()
		if b.size.y > 0.5 and b.size.length() < 40.0:
			l.append(b)
	if zone.heros:
		l.append(AABB(zone.heros.global_position + Vector3(-0.35, 0.0, -0.35), Vector3(0.7, 1.8, 0.7)))
	return l
