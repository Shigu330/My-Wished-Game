extends SceneTree
## Captures des effets de sorts (scripts/combat/effets_sorts.gd, donnees/effets_sorts.json) :
## deux mannequins, chaque élément lancé de l'un à l'autre, une image en vol et une à l'impact.
## Lancer (avec fenêtre, il faut le vrai rendu) : godot --path . -s res://tests/capture_effets.gd -- <dossier>
## Ne touche ni à la sauvegarde ni aux options.
var S := "user://captures_effets/"
var E
var monde: Node3D
var a := {}
var c := {}
func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		S = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(S)
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	E = load("res://scripts/combat/effets_sorts.gd")
	monde = Node3D.new(); root.add_child(monde)
	var we := WorldEnvironment.new(); var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.12,0.12,0.16); env.glow_enabled = true; we.environment = env; monde.add_child(we)
	var l := DirectionalLight3D.new(); l.rotation = Vector3(-0.8,0.5,0); monde.add_child(l)
	var sol := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(20,20); sol.mesh = pm; monde.add_child(sol)
	a = {"noeud": _perso(Vector3(-2.5,0,0), Color(0.3,0.5,0.9)), "camp": "heros", "creature": false}
	c = {"noeud": _perso(Vector3(2.5,0,0), Color(0.9,0.3,0.3)), "camp": "ennemis", "creature": false}
	var cam := Camera3D.new(); monde.add_child(cam); cam.make_current(); cam.look_at_from_position(Vector3(0, 2.4, 5.0), Vector3(0, 0.9, 0))
	_suite()
func _perso(p, col) -> Node3D:
	var m := MeshInstance3D.new(); var cm := CapsuleMesh.new(); var mat := StandardMaterial3D.new(); mat.albedo_color = col; cm.material = mat; m.mesh = cm; m.position = p + Vector3(0,1,0)
	var n := Node3D.new(); n.position = p; monde.add_child(n); m.position = Vector3(0,1,0); n.add_child(m); return n
func shot(nom):
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(S + nom + ".png")
func _suite():
	print("capture_effets : début")
	await create_timer(0.5).timeout
	var cas := [["feu", {"element":"feu","nature":"magique","portee":"distance","type":"degats"}],
		["foudre", {"element":"foudre","nature":"magique","type":"degats"}],
		["eau", {"element":"eau","nature":"magique","portee":"distance","type":"degats"}],
		["vent", {"element":"vent","nature":"magique","portee":"distance","type":"degats"}],
		["terre", {"element":"terre","nature":"physique","portee":"melee","type":"degats"}],
		["flore", {"element":"flore","nature":"magique","portee":"distance","type":"degats"}],
		["faune", {"element":"faune","nature":"physique","portee":"melee","type":"degats"}],
		["epee", {"element":"neutre","nature":"physique","portee":"melee","type":"degats"}],
		["fleche", {"element":"neutre","nature":"physique","portee":"distance","type":"degats"}]]
	for k in cas:
		var comp: Dictionary = k[1]
		var t0 := Time.get_ticks_msec()
		var fin := [false]
		var f := func(): 
			await E.lancer(monde, a, c, comp)
			fin[0] = true
		f.call()
		await create_timer(0.16).timeout
		await shot(k[0] + "_1")
		while not fin[0] and Time.get_ticks_msec() - t0 < 3000: await process_frame
		if not fin[0]:
			print("BLOQUÉ : ", k[0])
		E.impact(monde, c, comp, k[0] == "epee")
		await create_timer(0.25).timeout
		await shot(k[0] + "_2")
		print("capturé : ", k[0])
		await create_timer(1.6).timeout
	E.soutien(monde, a, a, {"type":"soin","element":"neutre"})
	await create_timer(0.5).timeout
	await shot("soin")
	print("restants: ", monde.get_child_count())
	await create_timer(2.0).timeout
	print("restants apres: ", monde.get_child_count())
	quit()
