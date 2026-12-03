extends SceneTree
## Recensement de la charge 3D par lieu (test de charge, 03/12) : pour chaque tronçon de chaque étage, place le
## héros en son centre, attend que les tronçons voisins soient chargés (comme en jeu, rayon 32 m), puis compte ce
## qu'il y a autour : modèles 3D posés (dont Meshy), personnages, squelettes, triangles.
## Sert à choisir le lieu le plus chargé pour tests/outils/test_charge.gd.
## Lancer : godot --headless --path . -s res://tests/outils/recensement_charge.gd -- [<fichier de sortie .json>] [etage_1 …]
## Affiche une ligne « RECENSEMENT » par tronçon, triée du plus chargé au moins chargé.
## Partie de test en mémoire : Partie.sans_sauvegarde, emplacement 9 ; n'écrit ni la sauvegarde ni options.json.

var P
var M
var etages: Array = []
var sortie := ""
var i_etage := -1
var i_troncon := 0
var troncons: Array = []
var attente := 0
var images := 0
var lignes: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.ends_with(".json"):
			sortie = a
		elif a.begins_with("etage_"):
			etages.append(a)
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.emplacement = 9
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	M = load("res://scripts/monde/modeles.gd")
	if etages.is_empty():
		for i in range(1, 8):
			etages.append("etage_%d" % i)


func _etage_suivant() -> void:
	i_etage += 1
	if i_etage >= etages.size():
		_finir()
		return
	var id: String = etages[i_etage]
	P.drapeaux["vu_" + id] = true
	troncons = load("res://scripts/monde/etages.gd").troncons(id)
	i_troncon = 0
	attente = -1
	P.aller(self, "res://scenes/etages/%s.tscn" % id, "")


func _process(_d):
	images += 1
	if images == 3:
		_etage_suivant()
	if images <= 3 or i_etage >= etages.size():
		return false
	var sc = current_scene
	if sc == null or sc.get("heros") == null or not str(sc.scene_file_path).ends_with(etages[i_etage] + ".tscn"):
		return false
	if attente == -1:
		_placer(sc)
		return false
	attente += 1
	var en_cours: Dictionary = sc.get("_en_cours") if sc.get("_en_cours") != null else {}
	# On garde le héros en place (sans physique fiable en --headless, il pourrait tomber).
	sc.heros.global_position = troncons[i_troncon].origine + Vector3(0, 0.5, 0)
	if attente < 20 or (not en_cours.is_empty() and attente < 600):
		return false
	_compter(sc)
	i_troncon += 1
	if i_troncon >= troncons.size():
		_etage_suivant()
	else:
		_placer(sc)
	return false


func _placer(sc) -> void:
	sc.heros.global_position = troncons[i_troncon].origine + Vector3(0, 0.5, 0)
	attente = 0


## Compte ce qui est chargé autour du héros (tout ce qui est à moins de 32 m de lui compte comme visible).
static func compter(racine: Node, centre: Vector3, rayon := 1e9) -> Dictionary:
	var M2 = load("res://scripts/monde/modeles.gd")
	var r := {"modeles": 0, "meshy": 0, "personnages": 0, "squelettes": 0, "triangles": 0, "noms": {}}
	for n in racine.find_children("*", "Node3D", true, false):
		var n3 := n as Node3D
		if not n3.is_visible_in_tree():
			continue
		if n3.global_position.distance_to(centre) > rayon:
			continue
		if n3.has_meta("modele"):
			r.modeles += 1
			var nom := str(n3.get_meta("modele"))
			if M2.entree(nom).get("meshy", false):
				r.meshy += 1
				r.noms[nom] = int(r.noms.get(nom, 0)) + 1
		elif n3.name == "Personnage":
			r.personnages += 1
		if n3 is Skeleton3D:
			r.squelettes += 1
		elif n3 is MeshInstance3D and (n3 as MeshInstance3D).mesh:
			r.triangles += triangles_de((n3 as MeshInstance3D).mesh)
		elif n3 is MultiMeshInstance3D and (n3 as MultiMeshInstance3D).multimesh:
			var mm := (n3 as MultiMeshInstance3D).multimesh
			if mm.mesh:
				var nb := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
				r.triangles += triangles_de(mm.mesh) * nb
	return r


static func triangles_de(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		if m is ArrayMesh:
			var am := m as ArrayMesh
			var ni := am.surface_get_array_index_len(s)
			t += (ni if ni > 0 else am.surface_get_array_len(s)) / 3
		else:
			var a := m.surface_get_arrays(s)
			var idx = a[Mesh.ARRAY_INDEX]
			t += (idx.size() if idx != null and idx.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t


func _compter(sc) -> void:
	var t: Dictionary = troncons[i_troncon]
	var r := compter(sc, sc.heros.global_position, 40.0)
	r.etage = etages[i_etage]
	r.troncon = t.id
	r.charges = (sc.get("_charges") as Dictionary).keys() if sc.get("_charges") != null else []
	lignes.append(r)
	print("RECENSEMENT %s/%s : %d modèles (%d Meshy), %d personnages, %d squelettes, %d triangles" % [
		r.etage, r.troncon, r.modeles, r.meshy, r.personnages, r.squelettes, r.triangles])


func _finir() -> void:
	lignes.sort_custom(func(a, b): return a.meshy + a.personnages > b.meshy + b.personnages)
	print("\nRECENSEMENT trié (Meshy + personnages) :")
	for r in lignes:
		print("RECENSEMENT %-10s %-14s meshy %3d  personnages %3d  modèles %4d  squelettes %3d  triangles %9d" % [
			r.etage, r.troncon, r.meshy, r.personnages, r.modeles, r.squelettes, r.triangles])
	if sortie != "":
		var f := FileAccess.open(sortie, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(lignes, "\t"))
			f.close()
	quit(0)
