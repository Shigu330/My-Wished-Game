extends SceneTree
## Captures des pouvoirs de terrain (donnees/terrain.json) à l'étage 2 : l'énigme des vasques
## des Lacs, le rideau d'eau vive des Rives fermé, puis ouvert par une loutre portée.
## Lancer : godot --path . -s res://tests/capture_terrain.gd -- <dossier de sortie>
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
			var g := _lieu("Gravure des bâtisseurs")
			if g == null:
				if n == 90:
					h.global_position = _origine("lacs") + Vector3(16, 1, -14)
				if n > 1500:
					print("Pas de gravure")
					quit()
				return false
			_viser(h, g, Vector3(0, 0, 4.8))
			etape = 1
			t0 = n
		1:
			if n == t0 + 60:
				_capturer("enigme_vasques.png")
				h.global_position = _origine("rives") + Vector3(14, 1, -16)
				etape = 2
				t0 = n
		2:
			var r := _lieu("Rideau d'eau vive")
			if r == null:
				if n > t0 + 1500:
					print("Pas de rideau")
					quit()
				return false
			if not has_meta("vise"):
				set_meta("vise", n)
				var o := _origine("rives")
				var loc: Vector3 = r.global_position - o
				_viser(h, r, Vector3(-loc.x, 0, -loc.z).normalized() * 3.0)
			if n == int(get_meta("vise")) + 60:
				_capturer("obstacle_ferme.png")
				r.action.call()
				etape = 3
				t0 = n
		3:
			if n == t0 + 40:
				_capturer("obstacle_ouvert.png")
				quit()
	return false
