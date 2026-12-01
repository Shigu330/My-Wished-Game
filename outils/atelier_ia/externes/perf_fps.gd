extends Node3D
## Mesure d'images par seconde (copie de test, hors du jeu) : charge une liste de .glb (GLTFDocument), pose
## N exemplaires de chacun en grille, caméra qui voit tout, vsync coupée, et mesure la moyenne sur quelques secondes.
## Arguments : -- --liste=C:/…/a.glb,C:/…/b.glb --n=24 --etiquette=hd --sortie=C:/…/fps.json
var _images := 0
var _temps := 0.0
var _chauffe := 1.5
var _duree := 6.0
var _args := {}


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			_args[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.74, 0.79, 0.70)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.9, 0.9, 0.9)
	env.environment = e
	add_child(env)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50, 35, 0)
	soleil.shadow_enabled = true
	add_child(soleil)
	var n := int(_args.get("n", "24"))
	var fichiers: PackedStringArray = str(_args.get("liste", "")).split(",", false)
	var k := 0
	for f in fichiers:
		var doc := GLTFDocument.new()
		var etat := GLTFState.new()
		if doc.append_from_file(f, etat) != OK:
			push_error("lecture impossible : " + f)
			continue
		for i in n:
			var s: Node3D = doc.generate_scene(etat)
			# Taille normalisée (~1 m de haut) : la mesure compare la charge, pas la taille des modèles.
			var aabb := _boite(s)
			var h := maxf(aabb.size.y, 0.001)
			s.scale = Vector3.ONE / h
			s.position = Vector3((k % 12) * 1.6 - 9.0, 0.0, -(k / 12) * 1.6)
			add_child(s)
			var lecteur := s.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if lecteur and lecteur.get_animation_list().size() > 0:
				var nom: String = lecteur.get_animation_list()[0]
				for a in lecteur.get_animation_list():
					if not ("death" in a.to_lower() or "die" in a.to_lower() or "fall" in a.to_lower()):
						nom = a
						break
				for a in lecteur.get_animation_list():
					if "Idle" in a:
						nom = a
				lecteur.play(nom)
			k += 1
	var cam := Camera3D.new()
	cam.position = Vector3(0, 9, 11)
	add_child(cam)
	cam.look_at(Vector3(0, 0, -(k / 12) * 0.8))
	cam.current = true


func _boite(n: Node) -> AABB:
	var b := AABB()
	var premier := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var a: AABB = (m as MeshInstance3D).get_aabb()
		a = (m as MeshInstance3D).transform * a
		b = a if premier else b.merge(a)
		premier = false
	return b


func _process(delta: float) -> void:
	if _chauffe > 0.0:
		_chauffe -= delta
		return
	_images += 1
	_temps += delta
	if _temps >= _duree:
		var r := {"etiquette": _args.get("etiquette", ""), "fps_moyen": snappedf(_images / _temps, 0.1),
				  "ms_par_image": snappedf(1000.0 * _temps / _images, 0.01),
				  "triangles_rendus": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				  "memoire_video_mo": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, 0.1),
				  "instances": get_child_count() - 3}
		print("FPS ", JSON.stringify(r))
		if _args.has("sortie"):
			var f := FileAccess.open(_args["sortie"], FileAccess.WRITE)
			f.store_string(JSON.stringify(r))
		get_tree().quit()
