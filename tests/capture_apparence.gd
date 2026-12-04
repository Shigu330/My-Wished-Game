extends SceneTree
## Captures de l'apparence choisie par le joueur (P-24) : les quatre Appelés côte à côte, d'origine
## puis personnalisés (cheveux, yeux, tenue, cape, casque caché), sous quatre angles, plus un gros plan
## du visage (yeux, sourcils) de face.
## Lancer : godot --path . -s res://tests/capture_apparence.gd -- <dossier de sortie>
## Prend apparence_origine_<vue>.png, apparence_choix_<vue>.png, puis un gros plan par héros :
## apparence_visage_<origine|choix>_<héros>.png. Ne touche ni à la sauvegarde ni aux options.
var n := 0
var sortie := "user://"
var cam: Camera3D
var monde: Node3D
var groupe: Node3D
var P
var Personnages
const HEROS := ["aren", "kael", "lys", "sena"]
const VUES := [["face", 0.0], ["34", 40.0], ["profil", 90.0], ["dos", 180.0]]
## Les choix de la capture (un par héros, pour voir chaque palette).
const CHOIX := {
	"aren": {"cheveux": "blond", "yeux": "bleu", "haut": "guede", "bas": "lin", "chaussures": "noir"},
	"kael": {"cheveux": "noir", "yeux": "ambre", "haut": "sapin", "bas": "charbon", "chaussures": "rouge", "cape": "nuit"},
	"lys": {"cheveux": "blanc", "yeux": "violet", "haut": "bruyere", "chaussures": "gris"},
	"sena": {"cheveux": "roux", "yeux": "vert", "haut": "ocre", "bas": "mousse", "chaussures": "fauve"},
}
var etape := "origine"


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.reinitialiser()
	Personnages = load("res://scripts/monde/personnages.gd")
	monde = Node3D.new()
	root.add_child(monde)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.12, 0.15, 0.19)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.8, 0.85)
	e.ambient_light_energy = 0.6
	env.environment = e
	monde.add_child(env)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-40, 30, 0)
	monde.add_child(l)
	cam = Camera3D.new()
	cam.fov = 35.0
	monde.add_child(cam)
	_placer()


func _placer() -> void:
	if groupe:
		groupe.queue_free()
	groupe = Node3D.new()
	monde.add_child(groupe)
	for i in HEROS.size():
		var m: Node3D = Personnages.creer(Personnages.apparence_combattant(HEROS[i]), true, HEROS[i])
		if m == null:
			continue
		m.position = Vector3((i - 1.5) * 0.9, 0, 0)
		m.set_meta("heros", HEROS[i])
		groupe.add_child(m)
		var lecteur = Personnages.animations_de(m)
		if lecteur and lecteur.has_animation("Idle"):
			lecteur.play("Idle")


func _process(_d):
	n += 1
	for i in VUES.size():
		if n == 30 + i * 25:
			var a := deg_to_rad(float(VUES[i][1]))
			cam.fov = 35.0
			cam.position = Vector3(sin(a) * 6.0, 1.3, cos(a) * 6.0)
			cam.look_at(Vector3(0, 0.9, 0))
		if n == 45 + i * 25:
			_photo("apparence_%s_%s" % [etape, VUES[i][0]])
	var fin := 45 + (VUES.size() - 1) * 25
	# Gros plan du visage de chaque héros, de face (P-212 : une seule vue à 1,4 m cadrait les bustes, et la
	# tête de certains, tournée par le repos, montrait le dos ou la queue de cheval). On vise l'os « Head ».
	var heros_vus := groupe.get_children()
	for k in heros_vus.size():
		if n == fin + 10 + k * 15:
			_figer(heros_vus[k])
			var tete := _tete(heros_vus[k])
			cam.fov = 24.0
			cam.position = tete + Vector3(0.0, -0.05, 1.1)
			cam.look_at(tete)
		if n == fin + 22 + k * 15:
			_photo("apparence_visage_%s_%s" % [etape, heros_vus[k].get_meta("heros", str(k))])
	if n == fin + 25 + heros_vus.size() * 15:
		if etape == "origine":
			etape = "choix"
			for h in CHOIX:
				for partie in CHOIX[h]:
					P.changer_apparence(h, partie, CHOIX[h][partie])
			P.changer_apparence("kael", "casque", false)
			_placer()
			n = 0
		else:
			print("CAPTURE OK : ", sortie)
			quit()
	return false


## Le milieu du visage : un peu au-dessus de l'os « Head » (il part de la nuque) ; à défaut, 90 % de la boîte.
func _tete(m: Node3D) -> Vector3:
	for s in m.find_children("*", "Skeleton3D", true, false):
		var sq := s as Skeleton3D
		var i := sq.find_bone("Head")
		if i >= 0:
			return sq.global_transform * sq.get_bone_global_pose(i).origin + Vector3(0.0, 0.09, 0.0)
	var b: AABB = load("res://scripts/monde/modeles.gd").englobant(m)
	return Vector3(m.global_position.x, b.position.y + b.size.y * 0.9, m.global_position.z)


## Pour le gros plan, le repos est ramené à son début, tête vers l'avant, puis mis en pause (plus loin dans
## l'animation, Aren et Kael tournent et penchent la tête : on ne voyait que leur profil ou leur crâne).
## On ne remet pas les os à leur pose de repos : chez les modèles Meshy, ce repos tourne la tête de profil.
func _figer(m: Node3D) -> void:
	var lecteur = Personnages.animations_de(m)
	if lecteur:
		lecteur.seek(0.0, true)
		lecteur.pause()


func _photo(nom: String) -> void:
	var t := root.get_viewport().get_texture()
	if t and t.get_image():
		t.get_image().save_png(sortie + nom + ".png")
