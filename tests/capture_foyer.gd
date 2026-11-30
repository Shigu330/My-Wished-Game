extends SceneTree
## Capture du Foyer (donnees/foyer.json) : la Maison des Appelés à Souchebrune, avec des trophées,
## une Relique, deux bêtes de la réserve dans la cour et Joran installé.
## Lancer : godot --path . -s res://tests/capture_foyer.gd -- <dossier de sortie>
## Ne touche ni à la sauvegarde ni aux options.
var n := 0
var P
var Cam
var sortie := "user://"


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	Cam = load("res://scripts/joueur/camera_suivi.gd")
	var Cr = load("res://scripts/creatures/creature.gd")
	var Ch = load("res://scripts/systeme/chasses.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["kael"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_etage_1"] = true
	P.drapeaux["joran_libre"] = true
	P.inventaire["seve_mere"] = 1
	P.inventaire["echo_graine"] = 1
	var loup: Dictionary = Cr.nouvelle("loup_gris")
	loup.variante = "sombre"
	P.reserve = [loup, Cr.nouvelle("cerf_elaphe")]
	var k := 0
	for id in Ch.toutes():
		if k < 5:
			P.drapeaux["chasse_" + str(id)] = "finie"
		k += 1
	P.aller(self, "res://scenes/etages/etage_1.tscn", "")


func _process(_d):
	n += 1
	var sc = current_scene
	if sc == null or sc.get("heros") == null:
		return false
	if n == 120:
		var o := Vector3.ZERO
		for t in load("res://scripts/monde/etages.gd").troncons("etage_1"):
			if t.id == "hameau":
				o = t.origine
		sc.heros.global_position = o + Vector3(0, 1, 0)
		Cam.inclinaison = 32.0
		Cam.angle = PI
	if n == 400:
		root.get_viewport().get_texture().get_image().save_png(sortie + "foyer.png")
		print("CAPTURE OK : ", sortie)
		quit()
	return false
