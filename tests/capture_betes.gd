extends SceneTree
## Captures d'une ou plusieurs bêtes du catalogue (donnees/modeles.json), pour vérifier un nouveau modèle :
## 4 angles au repos (face, profil, dos, trois-quarts), puis Walk, Attack, Hit et Death, à côté d'un mannequin de 1,8 m.
## Lancer (avec fenêtre, il faut le vrai rendu) :
##   godot --path . -s res://tests/capture_betes.gd -- <dossier> sanglier blaireau
## Images : <dossier>/<id>_<vue>.png. Ne touche ni à la sauvegarde ni aux options.
var S := "user://captures_betes/"
var M
var monde: Node3D
var cam: Camera3D


func _initialize():
	var args := Array(OS.get_cmdline_user_args())
	if args.size() > 0:
		S = str(args.pop_front()).trim_suffix("/").trim_suffix("\\") + "/"
	if args.is_empty():
		args = ["sanglier", "blaireau"]
	DirAccess.make_dir_recursive_absolute(S)
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	M = load("res://scripts/monde/modeles.gd")
	monde = Node3D.new(); root.add_child(monde)
	var we := WorldEnvironment.new(); var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.55, 0.6, 0.65)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.6, 0.6, 0.6)
	we.environment = env; monde.add_child(we)
	var l := DirectionalLight3D.new(); l.rotation = Vector3(-0.9, 0.6, 0); l.shadow_enabled = true; monde.add_child(l)
	var sol := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(20, 20); sol.mesh = pm
	var ms := StandardMaterial3D.new(); ms.albedo_color = Color(0.45, 0.5, 0.4); pm.material = ms; monde.add_child(sol)
	# Mannequin de 1,8 m pour l'échelle.
	var h := MeshInstance3D.new(); var cm := CapsuleMesh.new(); cm.height = 1.8; cm.radius = 0.25; h.mesh = cm
	h.position = Vector3(-1.4, 0.9, 0); monde.add_child(h)
	cam = Camera3D.new(); monde.add_child(cam); cam.make_current()
	_suite.call_deferred(args)


func shot(nom: String) -> void:
	await process_frame
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(S + nom + ".png")


func _suite(ids: Array) -> void:
	await create_timer(0.3).timeout
	for id in ids:
		var b: Node3D = M.instancier(str(id))
		if b == null:
			print("ABSENT : ", id)
			continue
		monde.add_child(b)
		var t: Vector3 = b.get_meta("taille", Vector3.ONE)
		print("%s : taille %.2f × %.2f × %.2f m, animations %s" % [id, t.x, t.y, t.z, str(b.get_meta("noms_animations", {}))])
		var d := maxf(2.6, maxf(t.x, t.z) * 2.2)
		var cible := Vector3(0, t.y * 0.5, 0)
		for vue in [["face", Vector3(0, 0, 1)], ["profil", Vector3(1, 0, 0)], ["dos", Vector3(0, 0, -1)], ["trois_quarts", Vector3(0.7, 0, 0.7)]]:
			cam.look_at_from_position(cible + vue[1] * d + Vector3(0, d * 0.35, 0), cible)
			await create_timer(0.3).timeout
			await shot("%s_%s" % [id, vue[0]])
		cam.look_at_from_position(cible + Vector3(0.7, 0.35, 0.7) * d, cible)
		for role in ["Walk", "Attack", "Hit", "Death"]:
			var ok: bool = M.jouer(b, role)
			await create_timer(0.45 if role != "Death" else 1.6).timeout
			# « _chute » : pas de Death dans le modèle, la chute de secours la remplace (SUIVI P-99).
			await shot("%s_%s%s" % [id, role.to_lower(), "_chute" if b.has_meta("chute") else ("" if ok else "_absente")])
		b.queue_free()
		print("capturé : ", id)
	quit()
