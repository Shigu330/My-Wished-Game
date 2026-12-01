extends SceneTree
## Captures de la voûte et du lointain d'un étage (SUIVI P-53) : depuis le sol, on regarde
## l'horizon, puis de plus en plus haut, jusqu'au plafond ; puis vers la racine maîtresse.
## Sert aux captures « avant / après » de la voûte.
## Lancer : godot --path . -s res://tests/capture_voute.gd -- <dossier de sortie> [étage] [tronçon]
## (par défaut : etage_1, hameau). Prend voute_<étage>_<vue>.png.
## Ne touche ni à la sauvegarde ni aux options.

## [nom, inclinaison du regard en degrés (0 : horizon, 90 : le zénith), cap en degrés (0 : le nord)].
const VUES := [
	["horizon", 4.0, 200.0],
	["regard_haut", 30.0, 200.0],
	["plafond", 65.0, 200.0],
	["zenith", 88.0, 200.0],
	["vers_coeur", 8.0, -1.0],
]

var n := 0
var P
var Relief
var sortie := "user://"
var etage := "etage_1"
var troncon := "hameau"
var t := 0
var i_vue := 0
var cam: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		etage = args[1]
	if args.size() > 2:
		troncon = args[2]
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	Relief = load("res://scripts/monde/relief.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["kael"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_" + etage] = true


func _process(_d: float) -> bool:
	n += 1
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
		cam.fov = 60.0
		cam.far = 600.0
		sc.add_child(cam)
		cam.current = true
	if t < 12:
		_regarder(h, sc)
	if t == 12:
		var f := "voute_%s_%s.png" % [etage, VUES[i_vue][0]]
		root.get_viewport().get_texture().get_image().save_png(sortie + f)
		print("Capture : " + f)
		i_vue += 1
		t = 1
		if i_vue >= VUES.size():
			print("CAPTURE OK : ", sortie)
			quit()
	return false


## La caméra à hauteur d'yeux, un peu derrière le héros, qui lève le regard.
func _regarder(h: CharacterBody3D, sc: Node) -> void:
	var v: Array = VUES[i_vue]
	var cap := deg_to_rad(float(v[2]))
	var pieds := h.global_position
	var dir := Vector3(sin(cap), 0.0, -cos(cap))
	if float(v[2]) < 0.0:
		# Vers le cœur de l'étage (la racine maîtresse).
		var c: Dictionary = load("res://scripts/monde/etages.gd").coeur(etage)
		var vers: Vector3 = (c.pos if not c.is_empty() else Vector3.ZERO) - pieds
		vers.y = 0.0
		dir = vers.normalized()
	var oeil := pieds - dir * 2.0 + Vector3(0.0, 1.7, 0.0)
	var incl := deg_to_rad(float(v[1]))
	cam.global_position = oeil
	cam.look_at(oeil + dir * cos(incl) + Vector3(0.0, sin(incl), 0.0), Vector3.UP if float(v[1]) < 85.0 else dir)
