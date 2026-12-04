extends SceneTree
## Captures de l'échelle des textures (SUIVI P-200, bible de style 5b) : dans le vrai jeu, de près, les modèles
## qui ont un grain de matière (pierre, tuiles, planches), le sol au pied du héros, et une vue d'ensemble
## oblique (parois au fond). Sert aux captures « avant / après » d'un changement d'échelle des textures.
## Lancer (fenêtre ou xvfb) : godot --path . -s res://tests/capture_echelle_textures.gd -- <dossier de sortie>
##   [tronçon] [étage] [modèles séparés par des virgules]
## (par défaut : hameau, etage_1, puits,maison_pierre,forge,tour_cloche). Prend echelle_<tronçon>_<vue>.png.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde = true, partie jamais écrite).

var n := 0
var P
var sortie := "user://"
var etage := "etage_1"
var troncon := "hameau"
var cles: PackedStringArray = ["puits", "maison_pierre", "forge", "tour_cloche"]
var origine := Vector3.ZERO
var vues: Array = []  # [nom, position caméra, point visé]
var i_vue := -1
var t := 0
var cam: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		troncon = args[1]
	if args.size() > 2:
		etage = args[2]
	if args.size() > 3:
		cles = args[3].split(",")
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["kael"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_" + etage] = true
	for x in load("res://scripts/monde/etages.gd").troncons(etage):
		if x.id == troncon:
			origine = x.origine


func _process(_d: float) -> bool:
	n += 1
	if n == 3:
		P.aller(self, "res://scenes/etages/%s.tscn" % etage, troncon + "/depart")
	var sc = current_scene
	if sc == null or sc.get("heros") == null or n < 60:
		return false
	if cam == null:
		sc.heros.set("bloque", true)
		cam = Camera3D.new()
		cam.fov = 50.0
		cam.far = 500.0
		sc.add_child(cam)
		cam.current = true
		_preparer_vues(sc)
	t += 1
	if t == 1:
		i_vue += 1
		if i_vue >= vues.size():
			print("CAPTURE OK : ", sortie)
			quit()
			return false
		cam.global_position = vues[i_vue][1]
		cam.look_at(vues[i_vue][2])
	if t == 40:
		var f := "echelle_%s_%s.png" % [troncon, vues[i_vue][0]]
		root.get_viewport().get_texture().get_image().save_png(sortie + f)
		print("Capture : ", f)
		t = 0
	return false


func _preparer_vues(sc: Node) -> void:
	var h: Node3D = sc.heros
	var pieds := h.global_position
	vues.append(["ensemble", origine + Vector3(34.0, 30.0, 40.0), origine])
	vues.append(["sol", pieds + Vector3(0.0, 2.4, 2.6), pieds + Vector3(0.0, 0.0, -1.0)])
	for cle in cles:
		var m := _trouver(sc, cle)
		if m == null:
			print("Pas de « %s » dans %s." % [cle, troncon])
			continue
		var taille: Vector3 = m.get_meta("taille", Vector3.ONE * 2.0)
		var centre := m.global_position + Vector3(0.0, taille.y * 0.45, 0.0)
		var recul := maxf(taille.x, taille.z) * 0.9 + 2.5
		vues.append([cle, centre + Vector3(recul * 0.7, taille.y * 0.25, recul * 0.7), centre])


func _trouver(n: Node, cle: String) -> Node3D:
	if n is Node3D and str(n.get_meta("modele", "")) == cle:
		return n
	for c in n.get_children():
		var r := _trouver(c, cle)
		if r:
			return r
	return null
