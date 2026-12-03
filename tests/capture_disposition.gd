extends SceneTree
## Captures de la disposition d'un lieu (règles de placement, 03/12) : vues à hauteur d'yeux depuis chaque entrée,
## vue de la place, vue haute et vue de dessus, avec une caméra libre ; pour comparer avant / après.
## Lancer : godot --path . -s res://tests/capture_disposition.gd -- <dossier de sortie> <lieu>
##   <lieu> : une clé de VUES (« souchebrune », « bois », « etang », « poste »…).
## Prend disposition_<lieu>_<vue>.png. Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde, emplacement 9).
var n := 0
var P
var sortie := "user://"
var lieu := "souchebrune"
var i := 0
var t0 := 0
var cam: Camera3D

## Par lieu : la scène de la zone, puis [nom, position de la caméra, point visé] (coordonnées de la zone).
const VUES := {
	"souchebrune": ["res://scenes/zones/souchebrune.tscn", [
		["entree_bois", Vector3(-26.0, 1.7, 0.5), Vector3(0.0, 2.0, 0.0)],
		["entree_etang", Vector3(8.0, 1.7, 26.0), Vector3(0.0, 2.0, 0.0)],
		["depart_maison", Vector3(0.0, 1.7, 7.0), Vector3(0.0, 1.5, -6.0)],
		["place", Vector3(7.0, 2.2, 6.0), Vector3(-3.0, 0.8, -4.0)],
		["sanctuaire", Vector3(0.0, 1.7, -4.0), Vector3(0.0, 1.0, -14.0)],
		["haute", Vector3(0.0, 34.0, 34.0), Vector3(0.0, 0.0, 0.0)],
		["dessus", Vector3(0.0, 62.0, 0.5), Vector3(0.0, 0.0, 0.0)],
	]],
	"bois": ["res://scenes/test/scene_test.tscn", [
		["entree_hameau", Vector3(26.0, 1.7, 0.0), Vector3(0.0, 2.0, 0.0)],
		["centre", Vector3(0.0, 1.7, 8.0), Vector3(0.0, 1.5, -8.0)],
		["haute", Vector3(0.0, 34.0, 34.0), Vector3(0.0, 0.0, 0.0)],
		["dessus", Vector3(0.0, 62.0, 0.5), Vector3(0.0, 0.0, 0.0)],
	]],
	"etang": ["res://scenes/zones/etang.tscn", [
		["entree_hameau", Vector3(0.0, 1.7, -26.0), Vector3(0.0, 2.0, 0.0)],
		["rive", Vector3(10.0, 1.7, 10.0), Vector3(-6.0, 1.0, -4.0)],
		["haute", Vector3(0.0, 34.0, 34.0), Vector3(0.0, 0.0, 0.0)],
		["dessus", Vector3(0.0, 62.0, 0.5), Vector3(0.0, 0.0, 0.0)],
	]],
	"poste": ["res://scenes/zones/poste.tscn", [
		["entree", Vector3(0.0, 1.7, 26.0), Vector3(0.0, 2.0, 0.0)],
		["haute", Vector3(0.0, 34.0, 34.0), Vector3(0.0, 0.0, 0.0)],
		["dessus", Vector3(0.0, 62.0, 0.5), Vector3(0.0, 0.0, 0.0)],
	]],
	"clairiere": ["res://scenes/zones/clairiere.tscn", [
		["haute", Vector3(0.0, 34.0, 34.0), Vector3(0.0, 0.0, 0.0)],
		["dessus", Vector3(0.0, 62.0, 0.5), Vector3(0.0, 0.0, 0.0)],
	]],
	"forges": ["res://scenes/zones/fournaises_forges.tscn", [
		["place_sud", Vector3(10.0, 2.2, 14.0), Vector3(10.0, 1.0, 2.0)],
		["place_est", Vector3(22.0, 2.2, 3.0), Vector3(10.0, 1.0, 3.0)],
		["place_ouest", Vector3(-1.0, 2.2, 6.0), Vector3(12.0, 1.0, 3.0)],
		["place_haute", Vector3(10.0, 14.0, 14.0), Vector3(10.0, 0.0, 3.0)],
		["apprenti", Vector3(6.5, 2.0, -5.5), Vector3(1.4, 1.0, -1.2)],
	]],
	"route": ["res://scenes/zones/route.tscn", [
		["haute", Vector3(0.0, 34.0, 34.0), Vector3(0.0, 0.0, 0.0)],
		["dessus", Vector3(0.0, 62.0, 0.5), Vector3(0.0, 0.0, 0.0)],
	]],
}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		lieu = args[1]
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.emplacement = 9
	P.sans_rencontres = true
	P.equipe = ["kael", "aren", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	for k in range(1, 8):
		P.drapeaux["vu_etage_%d" % k] = true
	t0 = 2
	P.aller(self, VUES[lieu][0], "")


func _process(_d: float) -> bool:
	n += 1
	if n > 8000:
		print("CAPTURE DISPOSITION : délai dépassé")
		quit()
		return false
	var sc = current_scene
	if sc == null or sc.get("heros") == null:
		return false
	var chemin: String = VUES[lieu][0]
	var zone: Node3D = sc if str(sc.scene_file_path) == chemin else null
	if zone == null:
		for z in sc.find_children("*", "Node3D", true, false):
			if str(z.scene_file_path) == chemin:
				zone = z
				break
	if zone == null:
		return false
	var vues: Array = VUES[lieu][1]
	var t := n - t0
	if t == 40:
		# Le héros reste au centre du lieu (les tronçons voisins restent chargés), hors de la vue.
		sc.heros.global_position = zone.global_transform * Vector3(0.0, 0.5, 0.0)
		sc.heros.visible = false
		print("REFUS DISPOSITION : ", zone.get_meta("disposition_refus", []))
		if cam == null:
			cam = Camera3D.new()
			cam.fov = 60.0
			cam.far = 400.0
			root.add_child(cam)
	if t >= 40 and cam:
		var v: Array = vues[i]
		cam.global_position = zone.global_transform * (v[1] as Vector3)
		cam.look_at(zone.global_transform * (v[2] as Vector3), Vector3.UP)
		cam.make_current()
	if t == 220:
		root.get_viewport().get_texture().get_image().save_png(sortie + "disposition_%s_%s.png" % [lieu, vues[i][0]])
		print("CAPTURE ", vues[i][0])
		i += 1
		if i >= vues.size():
			print("CAPTURE DISPOSITION OK : ", sortie)
			quit()
		else:
			t0 = n - 150
	return false
