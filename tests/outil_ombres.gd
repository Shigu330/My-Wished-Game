extends SceneTree
## Outil (SUIVI P-28) : qui jette une ombre sur un point du sol ? Pour un tronçon et un point (le centre du
## tronçon par défaut, là où le parcours E-1 posait le héros), lance des rayons vers le soleil (lumière
## directionnelle qui projette des ombres) depuis une grille de points du sol autour, et liste les objets
## (MeshInstance3D qui projettent une ombre) que ces rayons traversent (boîte englobante), avec leur chemin,
## le script de leur zone, leur position et leur taille.
## Lancer : godot --headless --path . -s tests/outil_ombres.gd -- <scène de zone> [x z rayon]
## Exemple : godot --headless --path . -s tests/outil_ombres.gd -- res://scenes/zones/orage_pompes.tscn
## Ne touche ni à la sauvegarde ni aux options.

var P
var scene := ""
var centre := Vector3.INF
var rayon := 14.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	scene = args[0] if args.size() > 0 else "res://scenes/zones/clairiere.tscn"
	if args.size() >= 3:
		centre = Vector3(float(args[1]), 0.0, float(args[2]))
	if args.size() >= 4:
		rayon = float(args[3])
	var O = load("res://scripts/systeme/options.gd")
	O.sans_ecriture = true
	O._lu = true
	O._valeurs = O.DEFAUTS.duplicate(true)
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	P.equipe = ["kael"]
	P.sans_rencontres = true
	load("res://scripts/systeme/donnees.gd").assurer()
	# Garde-fou : une erreur dans la coroutine ne doit pas laisser le processus tourner.
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("OMBRES garde-fou : arrêt au bout de 120 s")
		quit(1))
	_derouler.call_deferred()


func _derouler() -> void:
	P.changer_zone(self, scene, "")
	for i in 200:
		await process_frame
	var Et = load("res://scripts/monde/etages.gd")
	var t: Dictionary = Et.troncon_de_scene(scene).get("troncon", {})
	if centre == Vector3.INF:
		var o = t.get("origine", Vector3.ZERO)
		centre = Vector3(float(o[0]), 0.0, float(o[2])) if o is Array else Vector3((o as Vector3).x, 0.0, (o as Vector3).z)
	var soleil: DirectionalLight3D = null
	for l in current_scene.find_children("*", "DirectionalLight3D", true, false):
		if (l as DirectionalLight3D).shadow_enabled and l.is_visible_in_tree():
			soleil = l
	if soleil == null:
		print("OMBRES pas de soleil qui projette des ombres")
		quit()
		return
	var vers_soleil: Vector3 = soleil.global_transform.basis.z.normalized()
	print("OMBRES tronçon %s, centre %s, vers le soleil %s" % [str(t.get("id", "?")), str(centre), str(vers_soleil.snapped(Vector3(0.01, 0.01, 0.01)))])
	var touches := {}
	for l in current_scene.find_children("*", "MeshInstance3D", true, false):
		var m := l as MeshInstance3D
		if m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or not m.is_visible_in_tree() or m.mesh == null:
			continue
		var boite: AABB = m.global_transform * m.get_aabb()
		if boite.size.y < 0.6:
			continue
		var n := 0
		for gx in range(-int(rayon), int(rayon) + 1, 2):
			for gz in range(-int(rayon), int(rayon) + 1, 2):
				var depart := centre + Vector3(gx, 0.05, gz)
				if boite.intersects_segment(depart, depart + vers_soleil * 200.0):
					n += 1
		if n > 0:
			var par: Node = m.get_parent()
			var sp := ""
			while par and sp == "":
				if par.get_script():
					sp = str(par.get_script().resource_path).get_file()
				par = par.get_parent()
			touches[m] = [n, sp, boite]
	var liste := touches.keys()
	liste.sort_custom(func(a, b): return touches[a][0] > touches[b][0])
	for m in liste.slice(0, 15):
		var b: AABB = touches[m][2]
		print("OMBRES %3d points · %-28s · %-22s · centre %s · taille %s" % [touches[m][0], str(m.name).left(28), touches[m][1],
			str(b.get_center().snapped(Vector3(0.1, 0.1, 0.1))), str(b.size.snapped(Vector3(0.1, 0.1, 0.1)))])
	quit()
