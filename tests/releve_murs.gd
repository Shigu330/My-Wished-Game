extends SceneTree
## Relevé des murs (SUIVI P-25) : dans chaque tronçon d'un étage, laisse vivre les PNJ, les rondes,
## la faune et les ennemis de la carte pendant quelques secondes, et compte ceux qui finissent
## dans un solide (mur, maison, rocher) alors qu'ils n'y étaient pas au départ.
## Lancer : godot --headless --path . -s tests/releve_murs.gd -- etage_1 [secondes]
## Écrit « RELEVÉ <étage> : <n> dans un solide sur <total> » ; code de sortie 1 si n > 0.
## En info : ceux déjà posés dans un solide au départ (placement) et ceux qui n'ont pas bougé.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde, sans rencontres).

var P
var Pas
var etage := "etage_1"
var duree := 8.0
var troncons: Array = []
var i_troncon := -1
var temps := 0.0
var attente := 0.0
var depart := {}      # instance_id -> vrai si déjà dans un solide au départ
var fautifs := {}     # instance_id -> texte
var vus := {}
var positions := {}  # instance_id -> [noeud, position de départ]
var immobiles := []
var mal_places := {}  # déjà dans un solide au départ (placement, pas déplacement)
var n := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		etage = args[0]
	if args.size() > 1:
		duree = float(args[1])
	P = load("res://scripts/systeme/partie.gd")
	Pas = load("res://scripts/monde/pas.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["kael"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_" + etage] = true
	troncons = load("res://scripts/monde/etages.gd").troncons(etage)
	P.aller(self, "res://scenes/etages/%s.tscn" % etage, "")


func _marcheurs() -> Array:
	var liste := []
	for x in root.find_children("*", "Node3D", true, false):
		var s = x.get_script()
		var chemin: String = s.resource_path.get_file() if s else ""
		if chemin in ["pnj.gd", "ronde.gd", "faune.gd"] or (x.has_meta("id_ennemi") and chemin == ""):
			if chemin == "pnj.gd" and float(x.get("errance")) <= 0.0:
				continue
			liste.append(x)
	return liste


func _nom(x: Node3D) -> String:
	var s = x.get_script()
	var genre: String = s.resource_path.get_file().get_basename() if s else "ennemi"
	var nom = x.get("nom")
	return "%s %s (%s) à %s" % [genre, str(nom) if nom != null else str(x.get_meta("id_ennemi", x.name)), x.get_parent().name, str(x.global_position.snapped(Vector3(0.1, 0.1, 0.1)))]


func _process(delta: float) -> bool:
	n += 1
	var sc = current_scene
	if sc == null or sc.get("heros") == null or n < 30:
		return false
	var h = sc.heros
	if i_troncon < 0 or temps >= duree:
		i_troncon += 1
		if i_troncon >= troncons.size():
			_immobiles()
			_bilan()
			return true
		_immobiles()
		var o: Vector3 = troncons[i_troncon].origine
		h.global_position = o + Vector3(0.0, 0.5, 0.0)
		h.set("bloque", true)
		temps = 0.0
		attente = 0.0
		depart.clear()
		return false
	if attente < 1.5:
		attente += delta
		if attente >= 1.5:
			var monde: World3D = root.get_viewport().world_3d
			for x in _marcheurs():
				depart[x.get_instance_id()] = Pas.dans_un_solide(monde, x.global_position, Pas.RAYON, Pas._exclus(x))
				positions[x.get_instance_id()] = [x, x.global_position]
				if depart[x.get_instance_id()]:
					mal_places[x.get_instance_id()] = _nom(x) + " " + _quoi(monde, x)
		return false
	temps += delta
	var monde: World3D = root.get_viewport().world_3d
	for x in _marcheurs():
		var idx: int = x.get_instance_id()
		vus[idx] = true
		if not depart.has(idx) or depart[idx]:
			continue
		if Pas.dans_un_solide(monde, x.global_position, Pas.RAYON, Pas._exclus(x)):
			fautifs[idx] = _nom(x) + " " + _quoi(monde, x)
	return false


func _quoi(monde: World3D, x: Node3D) -> String:
	var q := PhysicsShapeQueryParameters3D.new()
	var sp := SphereShape3D.new()
	sp.radius = Pas.RAYON * 0.9
	q.shape = sp
	q.transform = Transform3D(Basis(), x.global_position + Vector3(0.0, Pas.HAUTEUR, 0.0))
	q.exclude = Pas._exclus(x)
	var r := monde.direct_space_state.intersect_shape(q, 1)
	if r.is_empty():
		return ""
	var c: Node = r[0].collider
	var f = null
	for ch in c.get_children():
		if ch is CollisionShape3D: f = ch
	var enfants := []
	for ch in c.get_children(): enfants.append(ch.get_class() + ":" + ch.name)
	return "contre %s (%s) en %s, forme %s %s, ronde %s, enfants %s" % [c.get_path(), c.get_class(), str(c.global_position), str(f.shape) if f is CollisionShape3D else "?", str(f.shape.size) if f is CollisionShape3D and "size" in f.shape else "", str(x.get_meta("ronde_portee", "aucune")), str(enfants)]


## Les PNJ qui se promènent, les rondes et la faune doivent avoir bougé (pas collés sur place).
func _immobiles() -> void:
	for idx in positions:
		var x = positions[idx][0]
		if not is_instance_valid(x) or x.get_script() == null:
			continue
		if x.global_position.distance_to(positions[idx][1]) < 0.3:
			immobiles.append(_nom(x))
	positions.clear()


func _bilan() -> void:
	for t in immobiles:
		print("IMMOBILE (info, souvent une longue pause) : ", t)
	for t in mal_places.values():
		print("PLACÉ DANS UN SOLIDE (info) : ", t)
	for t in fautifs.values():
		print("DANS UN SOLIDE : ", t)
	print("RELEVÉ %s : %d dans un solide sur %d marcheurs (%d déjà mal placés au départ), %d immobiles" % [etage, fautifs.size(), vus.size(), mal_places.size(), immobiles.size()])
	quit(1 if fautifs.size() > 0 else 0)
