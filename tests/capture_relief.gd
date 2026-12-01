extends SceneTree
## Captures du relief d'une zone d'étage (SUIVI P-51) : une vue d'ensemble en oblique, puis des vues
## de jeu au sol (le héros devant, la caméra derrière lui) aux points de la zone donnés plus bas.
## Sert aux captures « avant / après » du relief sculpté.
## Lancer : godot --path . -s res://tests/capture_relief.gd -- <dossier de sortie> [tronçon] [étage]
## (par défaut : clairiere, etage_1). Prend relief_<tronçon>_<vue>.png.
## Ne touche ni à la sauvegarde ni aux options.

## Vues au sol par tronçon : [nom, position du héros (locale), direction du regard (locale)].
const VUES := {
	"clairiere": [
		["entree_nord", Vector3(0.0, 0.0, -22.0), Vector3(0.1, 0.0, 1.0)],
		["pre_vers_nord_ouest", Vector3(3.0, 0.0, 6.0), Vector3(-0.8, 0.0, -1.0)],
		["pre_vers_sud_est", Vector3(-4.0, 0.0, -2.0), Vector3(1.0, 0.0, 0.9)],
		["sortie_est", Vector3(22.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.15)],
		["coin_coffre", Vector3(-16.0, 0.0, 14.0), Vector3(-0.7, 0.0, 1.0)],
	],
	"hameau": [["vers_colline", Vector3(-2.0, 0.0, -21.0), Vector3(1.0, 0.0, -0.05)]],
	"bois": [["vers_colline", Vector3(4.0, 0.0, -4.0), Vector3(-1.0, 0.0, -0.8)]],
	"route": [["vers_crete", Vector3(4.0, 0.0, 10.0), Vector3(-1.0, 0.0, -0.3)]],
	"poste": [["vers_colline", Vector3(-24.0, 0.0, -6.0), Vector3(0.4, 0.0, -1.0)]],
	"etang": [["vers_etang", Vector3(8.0, 0.0, -16.0), Vector3(-0.4, 0.0, 1.0)]],
}

var n := 0
var P
var Relief
var sortie := "user://"
var etage := "etage_1"
var troncon := "clairiere"
var origine := Vector3.ZERO
var vues: Array = []
var t := 0
var i_vue := -1
var cam: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		troncon = args[1]
	if args.size() > 2:
		etage = args[2]
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	if ResourceLoader.exists("res://scripts/monde/relief.gd"):
		Relief = load("res://scripts/monde/relief.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["kael"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_" + etage] = true
	for x in load("res://scripts/monde/etages.gd").troncons(etage):
		if x.id == troncon:
			origine = x.origine
	vues = VUES.get(troncon, [["centre", Vector3(0.0, 0.0, 6.0), Vector3(0.0, 0.0, -1.0)]])


func _sol(p: Vector3) -> float:
	return Relief.hauteur_monde(p) if Relief else 0.0


func _process(_d: float) -> bool:
	n += 1
	# Partie lancée à la 3e image (voir capture_zones_sauvages.gd).
	if n == 3:
		P.aller(self, "res://scenes/etages/%s.tscn" % etage, troncon + "/depart")
	var sc = current_scene
	if sc == null or sc.get("heros") == null or n < 40:
		return false
	var h: CharacterBody3D = sc.heros
	t += 1
	if t == 1:
		h.set("bloque", true)
		cam = Camera3D.new()
		cam.fov = 55.0
		cam.far = 500.0
		sc.add_child(cam)
		cam.current = true
		# Vue d'ensemble : en oblique depuis le sud-est, toute la zone dans l'image.
		cam.global_position = origine + Vector3(34.0, 30.0, 40.0)
		cam.look_at(origine + Vector3(0.0, 0.0, 0.0))
		h.global_position = origine + Vector3(0.0, _sol(origine) + 0.3, 6.0)
	if t == 90 and i_vue == -1:
		_capturer("ensemble")
		i_vue = 0
		t = 1
		_placer(h)
		return false
	if i_vue >= 0 and t > 1 and t < 60:
		_suivre(h)
	if i_vue >= 0 and t == 60:
		_capturer(str(vues[i_vue][0]))
		i_vue += 1
		if i_vue >= vues.size():
			print("CAPTURE OK : ", sortie)
			quit()
			return false
		t = 1
		_placer(h)
	return false


func _placer(h: CharacterBody3D) -> void:
	var v: Array = vues[i_vue]
	var p: Vector3 = origine + v[1]
	h.global_position = Vector3(p.x, _sol(p) + 0.3, p.z)
	h.velocity = Vector3.ZERO
	var dir: Vector3 = (v[2] as Vector3).normalized()
	if h.has_method("regarder_vers"):
		h.regarder_vers(dir)


## Caméra de jeu : derrière le héros, un peu au-dessus, qui regarde au loin dans la direction de la vue.
func _suivre(h: CharacterBody3D) -> void:
	var dir: Vector3 = (vues[i_vue][2] as Vector3).normalized()
	var pieds := h.global_position
	cam.global_position = pieds - dir * 5.5 + Vector3(0.0, 2.6, 0.0)
	cam.look_at(pieds + dir * 6.0 + Vector3(0.0, 0.6, 0.0))


func _capturer(nom: String) -> void:
	var f := "relief_%s_%s.png" % [troncon, nom]
	root.get_viewport().get_texture().get_image().save_png(sortie + f)
	print("Capture : %s (caméra %s, héros %s)" % [f, str(cam.global_position.snapped(Vector3.ONE * 0.1)), str(current_scene.heros.global_position.snapped(Vector3.ONE * 0.1))])
