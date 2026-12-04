extends SceneTree
## Captures du guidage par le décor (lot 3) : caméra basse (20°) depuis trois points de l'étage 1,
## tournée vers la racine maîtresse, puis vers la paroi.
## Lancer : godot --path . -s res://tests/capture_horizon.gd -- <dossier de sortie> [etage_1]
## Prend horizon_coeur_<n>.png et horizon_paroi_<n>.png. Ne touche pas à la sauvegarde.
var n := 0
var P
var Cam
var sortie := "user://"
var etage := "etage_1"
const Aide := preload("res://tests/aide_capture.gd")
const POINTS := [Vector3(30, 0, 18), Vector3(-30, 0, 70), Vector3(12, 0, -48)]  # Poste impérial, hors de la cage du milan


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		etage = args[1]
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	Cam = load("res://scripts/joueur/camera_suivi.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_" + etage] = true
	P.aller(self, "res://scenes/etages/%s.tscn" % etage, "")


func _process(_d):
	n += 1
	var sc = current_scene
	if sc == null or sc.get("heros") == null:
		return false
	var h = sc.heros
	# Toutes les 90 images : un point, deux directions.
	var etape := (n - 60) / 90
	var t := (n - 60) % 90
	if n < 60:
		return false
	if etape >= POINTS.size() * 2:
		print("CAPTURE OK : ", sortie)
		quit()
		return false
	var p: Vector3 = POINTS[etape / 2]
	var vers_coeur := etape % 2 == 0
	if t == 0:
		# Sur le vrai sol et hors des solides (P-212 : à 0,3 m, le héros du Poste était sous le relief).
		var pose: Vector3 = Aide.poser_heros(h, p)
		print("HORIZON : point %s posé en %s" % [str(p), str(pose.snapped(Vector3(0.1, 0.1, 0.1)))])
		Cam.inclinaison = 20.0
		# La caméra se place à l'opposé de ce qu'on veut voir.
		var dir := p.normalized() if vers_coeur else -p.normalized()
		Cam.angle = atan2(dir.x, dir.z)
	if t == 40:
		# Le tronçon d'arrivée bâtit son relief en marchant : on repose le héros une fois tout chargé.
		Aide.poser_heros(h, p)
	if t == 80:
		var tex := root.get_viewport().get_texture()
		if tex and tex.get_image():
			tex.get_image().save_png(sortie + "horizon_%s_%d.png" % ["coeur" if vers_coeur else "paroi", etape / 2])
	return false
