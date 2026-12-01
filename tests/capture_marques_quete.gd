extends SceneTree
## Capture des marques de quête au-dessus des PNJ (SUIVI P-78), au hameau de Souchebrune :
## Pernelle « ! » (service à demander), Tobie « ? » gris (attend encore), Maëlle « ? » doré (on a ce
## qu'elle attend), Mère Hulotte « … » (un mot sur le fil principal).
## Lancer : godot --path . -s res://tests/capture_marques_quete.gd -- <dossier de sortie>
## Prend marques_quete (.png), vue d'en haut du hameau, puis marques_quete_pres (.png). Ne touche pas à la sauvegarde.
var n := 0
var P
var sortie := "user://"
var _zone: Node3D


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["aren"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["quete_hache_tobie"] = "en_cours"
	P.drapeaux["quete_fleur_maelle"] = "en_cours"
	P.inventaire = {"nenuphar_aube": 1}
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "souchebrune"
	_zone = load("res://scenes/zones/souchebrune.tscn").instantiate()
	root.add_child(_zone)


func _process(_d):
	n += 1
	if n == 30:
		var cam := root.get_viewport().get_camera_3d()
		var c := Camera3D.new()
		root.add_child(c)
		c.global_position = Vector3(0.0, 9.0, 16.0)
		c.look_at(Vector3(-2.0, 1.0, 2.0))
		c.fov = 55.0
		c.make_current()
	if n == 60:
		_photo("marques_quete")
		var c := root.get_viewport().get_camera_3d()
		# De près : Maëlle, qui attend la fleur qu'on a au sac (« ? » doré).
		c.global_position = Vector3(-13.0, 2.6, 18.0)
		c.look_at(Vector3(-15.0, 2.0, 12.0))
	if n == 90:
		_photo("marques_quete_pres")
		print("fin des captures")
		quit()
	return false


func _photo(nom: String) -> void:
	var t := root.get_viewport().get_texture()
	if t and t.get_image():
		t.get_image().save_png(sortie + nom + ".png")
