extends SceneTree
## Capture de la Tour réveillée (donnees/reveil.json) : l'Écho d'Ondoire dans le Gouffre (étage 2),
## avec sa condition dite avant le combat. Lancer : godot --path . -s res://tests/capture_reveil.gd -- <dossier>
## Ne touche ni à la sauvegarde ni aux options.
var n := 0
var P
var Cam
var sortie := "user://"
var etape := 0
var t0 := 0


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	Cam = load("res://scripts/joueur/camera_suivi.gd")
	var Cr = load("res://scripts/creatures/creature.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["kael"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_etage_2"] = true
	P.drapeaux["fin_tour"] = "aube"
	P.etat_heros("kael").creature = Cr.nouvelle("renard_roux")
	P.portees = [Cr.nouvelle("loutre")]
	P.aller(self, "res://scenes/etages/etage_2.tscn", "")


func _lieu(debut: String) -> Node3D:
	for x in root.find_children("*", "Node3D", true, false):
		var nm = x.get("nom")
		if nm is String and nm.begins_with(debut):
			return x
	return null


func _viser(h: Node3D, cible: Node3D, recul: Vector3) -> void:
	h.global_position = cible.global_position + recul + Vector3(0, 0.3, 0)
	var dir: Vector3 = -recul.normalized()
	Cam.inclinaison = 38.0
	Cam.angle = atan2(-dir.x, -dir.z)


func _origine(id: String) -> Vector3:
	for t in load("res://scripts/monde/etages.gd").troncons("etage_2"):
		if t.id == id:
			return t.origine
	return Vector3.ZERO


func _capturer(nom: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(sortie + nom)
	print("CAPTURE ", nom)


func _process(_d):
	n += 1
	var sc = current_scene
	if sc == null or sc.get("heros") == null or n < 90:
		return false
	var h = sc.heros
	match etape:
		0:
			var g := _lieu("Écho d'Ondoire")
			if g == null:
				if n == 90:
					h.global_position = _origine("gouffre") + Vector3(2, 1, -4)
				if n > 1500:
					print("Pas d'Écho")
					quit()
				return false
			_viser(h, g, Vector3(0, 0, 4.5))
			etape = 1
			t0 = n
		1:
			if n == t0 + 60:
				_capturer("echo_ondoire.png")
				_lieu("Écho d'Ondoire").action.call()
			if n == t0 + 100:
				_capturer("echo_condition.png")
				quit()
	return false
