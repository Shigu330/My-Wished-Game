extends SceneTree
## Places des personnages (SUIVI P-61) : dans chaque zone, aucun PNJ n'est posé dans l'emprise
## d'un bâtiment ou d'une tente (avant : Varn, intendant du Marché noir, debout dans la toile d'une
## tente du Poste, vu en jeu par jonathan le 30/11). Les noms des PNJ s'affichent par-dessus le décor.
## Chaque zone est vue deux fois : en début de partie, puis avec tous ses combats gagnés (d'autres
## PNJ apparaissent alors, comme Varn au Poste une fois Dabrel battu).
## Lancer : godot --headless --path . -s tests/test_pnj_places.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const MARGE := 0.25  # tolérance au bord de l'emprise (mètres)

var echecs: PackedStringArray = []
var nb := 0
var Pnj
var _scenes: Array = []
var _zone: Node3D = null
var _chemin := ""
var _image := 0
var _pnj_vus := 0
var P
var _apres := false


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/monde/zone_base.gd")._demarre = true
	Pnj = load("res://scripts/monde/pnj.gd")
	for f in DirAccess.get_files_at("res://scenes/zones"):
		if f.ends_with(".tscn"):
			_scenes.append("res://scenes/zones/" + f)
	_scenes.sort()
	var deux: Array = []
	for sc in _scenes:
		deux.append([sc, false])
	for sc in _scenes:
		deux.append([sc, true])
	_scenes = deux
	verifier("Des zones à vérifier", _scenes.size() >= 20, str(_scenes.size()))


func _process(_d: float) -> bool:
	_image += 1
	if _zone == null:
		if _scenes.is_empty():
			verifier("Des PNJ ont été vérifiés", _pnj_vus >= 60, str(_pnj_vus))
			print("%d tests, %d échec(s)" % [nb, echecs.size()])
			quit(1 if echecs.size() > 0 else 0)
			return false
		var x: Array = _scenes.pop_front()
		_chemin = x[0]
		if x[1] and not _apres:
			_apres = true
			# Tous les combats nommés dans les zones sont gagnés.
			for f in DirAccess.get_files_at("res://scripts/monde/zones"):
				var src := FileAccess.get_file_as_string("res://scripts/monde/zones/" + f)
				for m in RegEx.create_from_string("\"([a-z0-9_]+)\" in Partie.ennemis_vaincus").search_all(src):
					if not m.get_string(1) in P.ennemis_vaincus:
						P.ennemis_vaincus.append(m.get_string(1))
		_zone = load(_chemin).instantiate()
		root.add_child(_zone)
		_image = 0
		return false
	if _image < 3:
		return false
	_verifier_zone()
	_zone.queue_free()
	_zone = null
	return false


func _verifier_zone() -> void:
	# Les bâtiments et tentes du catalogue (posés par _batiment) : leur emprise VISIBLE, dans leur repère.
	var Modeles = load("res://scripts/monde/modeles.gd")
	var batis: Array = []
	for n in _zone.find_children("*", "Node3D", true, false):
		if n.get_meta("bloque_camera", false) and n.get_child_count() > 0 and n.get_child(0) is Node3D:
			batis.append([n, Modeles.englobant(n.get_child(0))])
	var dedans: PackedStringArray = []
	var noms_caches: PackedStringArray = []
	for n in _zone.find_children("*", "Node3D", true, false):
		if n.get_script() != Pnj or not n.get("se_tourne"):  # un lieu (lettre, coffre, lit), pas un personnage
			continue
		_pnj_vus += 1
		for b in batis:
			var boite: AABB = b[1]
			var l: Vector3 = (b[0] as Node3D).to_local((n as Node3D).global_position)
			if l.x > boite.position.x + MARGE and l.x < boite.end.x - MARGE and l.z > boite.position.z + MARGE and l.z < boite.end.z - MARGE:
				dedans.append("%s dans %s" % [n.get("nom"), (b[0] as Node).name])
				break
		for l in (n as Node).find_children("*", "Label3D", false, false):
			if (l as Label3D).text == str(n.get("nom")) and not (l as Label3D).no_depth_test:
				noms_caches.append(str(n.get("nom")))
	var z := _chemin.get_file().get_basename() + (" (combats gagnés)" if _apres else "")
	verifier("%s : aucun PNJ dans un bâtiment ou une tente" % z, dedans.is_empty(), ", ".join(dedans))
	verifier("%s : les noms des PNJ passent par-dessus le décor" % z, noms_caches.is_empty(), ", ".join(noms_caches))
