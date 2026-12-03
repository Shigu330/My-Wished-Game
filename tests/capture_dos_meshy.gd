extends SceneTree
## Capture des armes et du bouclier rangés (hors combat) sur les corps Meshy : chaque héros vu de face,
## de profil gauche, de dos et de profil droit, côte à côte, pour vérifier que rien ne traverse le corps
## ni ne dépasse sur le côté.
## Lancer : godot --path . -s tests/capture_dos_meshy.gd -- <sortie.png> [aren,kael,...]
## (avec fenêtre : le rendu a besoin de la carte graphique). Ne touche ni options.json ni la sauvegarde.
var n := 0
var sortie := "user://capture_dos_meshy.png"


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		sortie = a[0]
	var ids: PackedStringArray = (a[1] if a.size() > 1 else "aren,kael,lys,sena").split(",")
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var P = load("res://scripts/monde/personnages.gd")
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.2, 0.22, 0.26)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.78, 0.85)
	e.ambient_light_energy = 0.6
	env.environment = e
	root.add_child(env)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-35, 35, 0)
	root.add_child(l)
	var pas := 0.95
	var angles := [0.0, 90.0, 180.0, 270.0]
	for i in ids.size():
		for j in angles.size():
			var p: Node3D = P.creer(ids[i], true, ids[i])
			if p == null:
				continue
			root.add_child(p)
			p.rotation_degrees.y = angles[j]
			p.position = Vector3((j - 1.5) * pas, 0, -i * 2.6)
	var c := Camera3D.new()
	c.fov = 34
	root.add_child(c)
	var z := 3.4 + ids.size() * 0.6
	c.look_at_from_position(Vector3(0, 1.0 + ids.size() * 0.4, z), Vector3(0, 1.05, -(ids.size() - 1) * 1.3))
	c.current = true
	root.size = Vector2i(1600, 400 + 420 * ids.size())


func _process(_d: float) -> bool:
	n += 1
	if n == 25:
		root.get_viewport().get_texture().get_image().save_png(sortie)
		print("CAPTURE DOS OK ", sortie)
		quit()
	return false
