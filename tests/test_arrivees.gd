extends SceneTree
## Sens d'arrivée (SUIVI P-73) : à chaque point d'arrivée de chaque zone (porte, montée, escalier,
## passage), le héros et la caméra regardent vers l'intérieur de la zone, dos au passage d'où il
## vient ; devant lui, 3 m libres (pas de mur en face). Avant : après la porte de la Montée, le héros
## arrivait tourné vers l'entrée d'où il sortait (vu en jeu par jonathan le 30/11).
## Lancer : godot --headless --path . -s tests/test_arrivees.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

var echecs: PackedStringArray = []
var nb := 0
var _scenes: Array = []
var _zone: Node3D = null
var _chemin := ""
var _image := 0
var _points_vus := 0
var Cam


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
	Cam = load("res://scripts/joueur/camera_suivi.gd")
	for f in DirAccess.get_files_at("res://scenes/zones"):
		if f.ends_with(".tscn"):
			_scenes.append("res://scenes/zones/" + f)
	_scenes.sort()
	# Le héros se tourne (modèle et caméra) dans le sens demandé.
	var J = load("res://scripts/joueur/joueur.gd")
	var h: CharacterBody3D = CharacterBody3D.new()
	h.set_script(J)
	h.modele = Node3D.new()
	h.add_child(h.modele)
	h.regarder_vers(Vector3(1.0, 0.0, 0.0))
	var vue := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, Cam.angle)
	verifier("regarder_vers : la caméra regarde dans le sens demandé", vue.distance_to(Vector3(1.0, 0.0, 0.0)) < 0.01, str(vue))
	verifier("regarder_vers : le héros aussi", Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, h.modele.rotation.y).distance_to(Vector3(1.0, 0.0, 0.0)) < 0.01)
	h.free()


func _process(_d: float) -> bool:
	_image += 1
	if _zone == null:
		if _scenes.is_empty():
			verifier("Des points d'arrivée ont été vérifiés", _points_vus >= 30, str(_points_vus))
			print("%d tests, %d échec(s)" % [nb, echecs.size()])
			quit(1 if echecs.size() > 0 else 0)
			return false
		_chemin = _scenes.pop_front()
		load("res://scripts/systeme/partie.gd").zone = _chemin
		_zone = load(_chemin).instantiate()
		root.add_child(_zone)
		_image = 0
		return false
	if _image < 3:
		return false
	_verifier_zone()
	_zone.queue_free()
	_zone = null
	return false


func _verifier_zone() -> void:
	var espace := _zone.get_world_3d().direct_space_state
	var dos_au_passage: PackedStringArray = []
	var mur_en_face: PackedStringArray = []
	var dedans: PackedStringArray = []
	var passages: Array = []
	for x in _zone.get("carte"):
		if x is Dictionary and str(x.get("type", "")) == "passage" and x.get("pos") is Vector3:
			passages.append(x.pos)
	var pts: Dictionary = _zone.get("points_arrivee")
	for nom in pts:
		if str(nom) == "depart":
			continue
		_points_vus += 1
		var p: Vector3 = pts[nom]
		var dir: Vector3 = _zone.sens_arrivee(p)
		# Le passage le plus proche (moins de 10 m) est derrière lui.
		for q in passages:
			var d := Vector3(p.x - q.x, 0.0, p.z - q.z)
			if d.length() < 10.0 and d.length() > 0.01 and dir.dot(d.normalized()) < 0.5:
				dos_au_passage.append("%s (passage à %.1f m)" % [nom, d.length()])
				break
		# Le point lui-même est libre (le héros n'apparaît pas dans un décor).
		var qs := PhysicsShapeQueryParameters3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.3
		cap.height = 1.2
		qs.shape = cap
		qs.transform = Transform3D(Basis(), _zone.global_position + Vector3(p.x, 0.9, p.z))
		for r0 in espace.intersect_shape(qs, 4):
			# Un corps qui bouge (héros, PNJ, ennemi de la carte qui fait sa ronde, SUIVI P-118) n'est pas un mur.
			if not (r0.collider is CharacterBody3D or r0.collider is AnimatableBody3D):
				dedans.append("%s (%s)" % [nom, (r0.collider as Node).name])
				break
		# Devant lui, 3 m sans mur.
		if dir != Vector3.ZERO:
			var depart := _zone.global_position + Vector3(p.x, 1.0, p.z)
			var q2 := PhysicsRayQueryParameters3D.create(depart, depart + dir * 3.0)
			var r := espace.intersect_ray(q2)
			if not r.is_empty() and not (r.collider is CharacterBody3D or r.collider is AnimatableBody3D):
				mur_en_face.append("%s (%s à %.1f m)" % [nom, (r.collider as Node).name, depart.distance_to(r.position)])
	var z := _chemin.get_file().get_basename()
	verifier("%s : à l'arrivée, dos au passage d'où l'on vient" % z, dos_au_passage.is_empty(), ", ".join(dos_au_passage))
	verifier("%s : à l'arrivée, rien de solide juste devant" % z, mur_en_face.is_empty(), ", ".join(mur_en_face))
	verifier("%s : le héros n'apparaît pas dans un décor" % z, dedans.is_empty(), ", ".join(dedans))
