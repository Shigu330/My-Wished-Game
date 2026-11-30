extends SceneTree
## Captures des habitants au travail (SUIVI P-42) : chaque habitant de Souchebrune (et Bastien sur
## la route) à chaque étape de sa routine, de face et de trois quarts ; puis le héros qui approche
## (l'habitant se tourne vers lui) et une vue d'ensemble de la place.
## Lancer : godot --path . -s res://tests/capture_habitants.gd -- <dossier de sortie>
## Prend habitant_<nom>_<étape>_<angle>.png, habitant_<nom>_heros.png et habitants_place.png.
## Ne touche ni à la sauvegarde ni aux options.

const ZONES := {"souchebrune": "res://scenes/zones/souchebrune.tscn", "route": "res://scenes/zones/route.tscn"}
const ATTENTE := 1.4  # secondes de jeu : le geste a le temps de se poser

var P
var sortie := "user://"
var zone: Node3D = null
var cam: Camera3D
var file: Array = []  # [pnj, étape (-1 : héros), angle]
var temps := 0.0
var prise := 0
var cle_zone := ""
var restantes: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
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
		if n.get_script() == load("res://scripts/monde/pnj.gd") and not n.etapes.is_empty():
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
		if cle_zone == "souchebrune":
			file.append([null, -2, 0.0])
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
		var devant: Vector3 = p.global_position - p.global_transform.basis.x * 2.6
		zone.heros.global_position = devant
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
	# Un angle dégagé : rien (maison, étal) entre la caméra et l'habitant.
	var torse: Vector3 = p.global_position + Vector3(0.0, 1.2, 0.0)
	var espace := zone.get_world_3d().direct_space_state
	for essai in [0.0, 35.0, -35.0, 70.0, -70.0, 110.0, -110.0, 150.0, -150.0, 180.0]:
		var d := dir.rotated(Vector3.UP, deg_to_rad(essai))
		var q := PhysicsRayQueryParameters3D.create(torse, torse + d * 3.6 + Vector3(0.0, 0.3, 0.0))
		q.exclude = [p.find_children("*", "StaticBody3D", false, false)[0].get_rid()] if not p.find_children("*", "StaticBody3D", false, false).is_empty() else []
		if espace.intersect_ray(q).is_empty():
			dir = d
			break
	cam.global_position = p.global_position + dir * 3.4 + Vector3(0.0, 1.5, 0.0)
	cam.look_at(p.global_position + Vector3(0.0, 0.9, 0.0))
