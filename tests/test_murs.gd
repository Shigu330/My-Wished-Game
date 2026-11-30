extends SceneTree
## Murs (SUIVI P-23) : un PNJ, une ronde, une bête et la ronde d'un ennemi de la carte ne
## traversent plus un mur ; ils continuent à bouger au lieu de rester collés contre lui.
## Lancer : godot --headless --path . -s tests/test_murs.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const MUR_X := 2.0          # face du mur côté départ (le mur va de 2,0 à 2,4)
const DUREE := 6.0

var echecs: PackedStringArray = []
var nb := 0
var zone: Node3D
var pnj: Node3D
var ronde: Node3D
var bete: Node3D
var pnj_corps: Node3D   # un PNJ avec sa capsule (comme en jeu) : son corps ne doit pas le bloquer
var depart_corps := Vector3.ZERO
var temps := 0.0
var max_x := {}
var min_x_apres := {}
var depart_ok := false


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


func _initialize() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	zone = Node3D.new()
	zone.position = Vector3(10.0, 0.0, -4.0)   # une zone décalée, comme un tronçon d'étage
	root.add_child(zone)
	# Le mur : un solide de 0,4 m d'épaisseur, 3 m de haut, 20 m de long.
	var mur := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(0.4, 3.0, 20.0)
	forme.shape = boite
	mur.add_child(forme)
	mur.position = Vector3(MUR_X + 0.2, 1.5, 0.0)
	zone.add_child(mur)
	# Un sol, pour vérifier qu'il ne bloque pas les pas.
	var sol := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(40.0, 0.2, 40.0)
	fs.shape = bs
	sol.add_child(fs)
	sol.position = Vector3(0.0, -0.1, 0.0)
	zone.add_child(sol)
	# Un héros loin, qui ne doit gêner personne.
	var heros := CharacterBody3D.new()
	heros.add_to_group("heros")
	var fh := CollisionShape3D.new()
	fh.shape = CapsuleShape3D.new()
	heros.add_child(fh)
	heros.position = Vector3(-30.0, 1.0, 30.0)
	zone.add_child(heros)

	pnj = load("res://scripts/monde/pnj.gd").new()
	pnj.nom = "Testeur"
	pnj.hauteur_nom = 0.0
	pnj.position = Vector3(0.0, 0.0, 0.0)
	zone.add_child(pnj)
	pnj.errance = 8.0

	pnj_corps = load("res://scripts/monde/pnj.gd").new()
	pnj_corps.nom = "Porteur"
	pnj_corps.hauteur_nom = 0.0
	pnj_corps.position = Vector3(-5.0, 0.0, 0.0)
	var obstacle := StaticBody3D.new()
	var fo := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	fo.shape = cap
	fo.position.y = 0.9
	obstacle.add_child(fo)
	pnj_corps.add_child(obstacle)
	zone.add_child(pnj_corps)
	pnj_corps.errance = 4.0

	ronde = load("res://scripts/monde/ronde.gd").new()
	ronde.points = [Vector3(0.0, 0.0, 3.0), Vector3(5.0, 0.0, 3.0)]
	ronde.pause_coins = 0.0
	zone.add_child(ronde)

	bete = load("res://scripts/monde/faune.gd").new()
	bete.temperament = "neutre"
	bete.points = [Vector3(0.0, 0.0, -3.0), Vector3(5.0, 0.0, -3.0)]
	bete.position = Vector3(0.0, 0.0, -3.0)
	zone.add_child(bete)


func _process(delta: float) -> bool:
	if not depart_ok:
		depart_ok = true
		# Le PNJ veut aller derrière le mur.
		pnj.set("_but", Vector3(5.0, 0.0, 0.0))
		pnj.set("_pause", 0.0)
		pnj_corps.set("_but", Vector3(-8.0, 0.0, 0.0))
		pnj_corps.set("_pause", 0.0)
		depart_corps = pnj_corps.position
		bete.set("_pause", 0.0)
		return false
	temps += delta
	for n in [["pnj", pnj], ["ronde", ronde], ["bete", bete]]:
		var x: float = n[1].position.x
		max_x[n[0]] = maxf(max_x.get(n[0], -99.0), x)
		if temps > DUREE * 0.6:
			min_x_apres[n[0]] = minf(min_x_apres.get(n[0], 99.0), x)
	if temps < DUREE:
		return false
	_bilan()
	return true


func _bilan() -> void:
	var Pas = load("res://scripts/monde/pas.gd")
	for nom in ["pnj", "ronde", "bete"]:
		var mx: float = max_x.get(nom, 99.0)
		verifier("Le %s ne passe pas le mur" % nom, mx < MUR_X - 0.2, "x max %.2f, mur à %.2f" % [mx, MUR_X])
	verifier("Le PNJ reste près du mur ou repart (pas d'arrêt hors du chemin)", max_x.get("pnj", 0.0) > 0.5, "x max %.2f" % max_x.get("pnj", 0.0))
	verifier("La ronde repart vers son autre point après le mur", min_x_apres.get("ronde", 99.0) < 1.0, "x min en fin %.2f" % min_x_apres.get("ronde", 99.0))
	verifier("La bête repart vers son autre point après le mur", min_x_apres.get("bete", 99.0) < 1.0, "x min en fin %.2f" % min_x_apres.get("bete", 99.0))
	verifier("Un PNJ n'est pas bloqué par sa propre capsule", pnj_corps.position.distance_to(depart_corps) > 1.0, "%.2f m parcourus" % pnj_corps.position.distance_to(depart_corps))
	# La ronde d'un ennemi de la carte : 3 m de chaque côté, raccourcie par le mur.
	var origine: Vector3 = zone.global_transform * Vector3(0.0, 0.0, 6.0)
	var sonde := Node3D.new()   # l'ennemi : un nœud sans corps (le mur est dans la zone, pas en lui)
	zone.add_child(sonde)
	var droite: float = Pas.portee(sonde, origine, Vector3.RIGHT, 3.0)
	var gauche: float = Pas.portee(sonde, origine, Vector3.LEFT, 3.0)
	verifier("Ronde d'ennemi raccourcie côté mur", droite < MUR_X - 0.3 and droite > 1.0, "%.2f m" % droite)
	verifier("Ronde d'ennemi entière côté libre", gauche > 2.8, "%.2f m" % gauche)
	# Le héros n'est pas un mur.
	var h: Node3D = get_nodes_in_group("heros")[0] if not get_nodes_in_group("heros").is_empty() else null
	var loin: float = Pas.portee(sonde, h.global_position - Vector3(2.0, 1.0, 0.0), Vector3.RIGHT, 3.0) if h else 0.0
	verifier("Le héros ne bloque pas les autres", loin > 2.8, "%.2f m" % loin)
	print("%d tests, %d échec(s)" % [nb, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)

