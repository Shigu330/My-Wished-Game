extends SceneTree
## Coffres enfermés (SUIVI P-59) : le coffre d'une niche des pouvoirs de terrain (ronces, rocher,
## grille, congère, rideau d'eau…) ne s'ouvre pas tant que l'obstacle est en place. Avant, on pouvait
## le prendre à travers l'obstacle. Une fois l'obstacle levé, il s'ouvre ; déjà levé au chargement,
## il s'ouvre tout de suite. Toutes les niches de donnees/terrain.json sont essayées (pas la Faune :
## son coffre est enterré et n'apparaît qu'une fois trouvé).
## Coffre vidé (SUIVI P-63) : il quitte la carte et la boussole, repère de la carte du sergent compris.
## Lancer : godot --headless --path . -s tests/test_coffres.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

var echecs: PackedStringArray = []
var nb := 0
var Partie
var D
var _a_faire: Array = []  # [id, zone]
var _zone: Node3D = null
var _id := ""
var _image := 0
var _ouvert_avant := false


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


func _initialize() -> void:
	Partie = load("res://scripts/systeme/partie.gd")
	Partie.sans_sauvegarde = true
	Partie._charge = true
	D = load("res://scripts/systeme/donnees.gd")
	D.assurer()
	load("res://scripts/monde/zone_base.gd")._demarre = true
	Partie.inventaire["carte_dabrel"] = 1  # les coffres des étages 1 et 2 sont alors sur la carte
	var t: Dictionary = D.table("terrain", "obstacles")
	for id in t:
		if str(t[id].get("element", "")) != "faune":
			_a_faire.append([str(id), str(t[id].zone), false])
	# Une niche déjà ouverte au chargement : son coffre s'ouvre tout de suite.
	if not _a_faire.is_empty():
		_a_faire.append([_a_faire[0][0], _a_faire[0][1], true])
	verifier("Des niches à obstacle existent", _a_faire.size() >= 10, str(_a_faire.size()))


## Les coffres (lieux « Coffre ») à moins de 2 m de la niche « id ».
func _lieux_coffre(id: String) -> Array:
	var l: Array = []
	var corps := _corps_coffre(id)
	if corps == null:
		return l
	for n in _zone.find_children("*", "Node3D", true, false):
		if str(n.get("nom")) == "Coffre" and n.get("action") != null and (n as Node3D).global_position.distance_to(corps.global_position) < 2.0:
			l.append(n)
	return l


## Repères de la carte qui montrent ce coffre (son corps ou son lieu).
func _sur_carte(corps: Node, lieu: Node) -> int:
	var n := 0
	for x in _zone.get("carte"):
		if x is Dictionary and (x.get("noeud") == corps or x.get("noeud") == lieu):
			n += 1
	return n


## Le coffre d'une niche (repéré par sa meta « coffre »).
func _corps_coffre(id: String) -> StaticBody3D:
	for n in _zone.find_children("*", "StaticBody3D", true, false):
		if str(n.get_meta("coffre", "")) == "terrain_" + id:
			return n
	return null


func _process(_d: float) -> bool:
	_image += 1
	if _zone == null:
		if _a_faire.is_empty():
			print("%d tests, %d échec(s)" % [nb, echecs.size()])
			quit(1 if echecs.size() > 0 else 0)
			return false
		var x: Array = _a_faire.pop_front()
		_id = x[0]
		_ouvert_avant = x[2]
		Partie.drapeaux.erase("terrain_" + _id)
		Partie.drapeaux.erase("coffre_terrain_" + _id)
		if _ouvert_avant:
			Partie.drapeaux["terrain_" + _id] = true
		Partie.zone = x[1]
		_zone = load("res://scenes/zones/%s.tscn" % x[1]).instantiate()
		root.add_child(_zone)
		_image = 0
		return false
	if _image < 3:
		return false
	if _ouvert_avant:
		verifier("%s : obstacle déjà levé au chargement, le coffre s'ouvre" % _id, _lieux_coffre(_id).size() == 1,
			"%d lieu(x)" % _lieux_coffre(_id).size())
	else:
		var corps := _corps_coffre(_id)
		verifier("%s : un coffre est dans la niche" % _id, corps != null)
		verifier("%s : obstacle en place, le coffre ne s'ouvre pas" % _id, _lieux_coffre(_id).is_empty(),
			"%d lieu(x) « Coffre »" % _lieux_coffre(_id).size())
		if corps and corps.has_meta("liberer"):
			(corps.get_meta("liberer") as Callable).call()
		verifier("%s : obstacle levé, le coffre s'ouvre" % _id, _lieux_coffre(_id).size() == 1,
			"%d lieu(x)" % _lieux_coffre(_id).size())
		# On l'ouvre : il quitte la carte (son lieu et, aux étages 1 et 2, le repère de la carte du sergent).
		if _lieux_coffre(_id).size() == 1 and corps:
			var lieu = _lieux_coffre(_id)[0]
			var avant := _sur_carte(corps, lieu)
			(lieu.get("action") as Callable).call()
			verifier("%s : coffre vidé, plus rien de lui sur la carte (avant : %d repère(s))" % [_id, avant],
				_sur_carte(corps, lieu) == 0 and avant >= 1 and Partie.drapeaux.get("coffre_terrain_" + _id, false))
	_zone.queue_free()
	_zone = null
	return false
