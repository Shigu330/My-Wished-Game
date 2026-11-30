extends SceneTree
## Murs invisibles (SUIVI P-74) : dans chaque zone, aucun corps solide sans rien de visible à sa
## place (avant : un mur invisible près de l'étang, vu en jeu par jonathan le 30/11). Pour chaque
## forme de collision, on cherche un maillage visible qui la recouvre. Le sol est permis.
## Les zones d'un étage sont chargées comme dans l'étage (voisins, bords fermés) : un bord qui
## donne sur le vide a sa lisière ; un bord fermé face à un tronçon voisin doit se voir (murets).
## Lancer : godot --headless --path . -s tests/test_murs_invisibles.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

var echecs: PackedStringArray = []
var nb := 0
var _scenes: Array = []
var _zone: Node3D = null
var _chemin := ""
var _image := 0
var _formes_vues := 0
var _bords_vus := 0
var _faux_etage: Node


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


func _initialize() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/monde/zone_base.gd")._demarre = true
	for f in DirAccess.get_files_at("res://scenes/zones"):
		if f.ends_with(".tscn"):
			_scenes.append("res://scenes/zones/" + f)
	_scenes.sort()
	var g := GDScript.new()
	g.source_code = "extends Node\nvar id_etage := \"\"\nfunc recharger_troncon(_a = null, _b = null) -> void:\n\tpass\n"
	g.reload()
	_faux_etage = g.new()
	root.add_child(_faux_etage)


func _process(_d: float) -> bool:
	_image += 1
	if _zone == null:
		if _scenes.is_empty():
			verifier("Des formes de collision ont été vérifiées", _formes_vues >= 500, str(_formes_vues))
			verifier("Des bords fermés face à un voisin ont été vérifiés", _bords_vus >= 10, str(_bords_vus))
			print("%d tests, %d échec(s)" % [nb, echecs.size()])
			quit(1 if echecs.size() > 0 else 0)
			return false
		_chemin = _scenes.pop_front()
		load("res://scripts/systeme/partie.gd").zone = _chemin
		_zone = load(_chemin).instantiate()
		# Une zone d'étage est chargée comme par l'étage (etage.gd › _instancier).
		var t: Dictionary = load("res://scripts/monde/etages.gd").troncon_de_scene(_chemin)
		if not t.is_empty():
			_faux_etage.id_etage = t.etage
			_zone.etage_parent = _faux_etage
			_zone.id_troncon = str(t.troncon.id)
			_zone.position = t.troncon.origine
		root.add_child(_zone)
		_image = 0
		return false
	if _image < 3:
		return false
	_verifier_zone()
	_zone.queue_free()
	_zone = null
	return false


## Boîte englobante (repère global) d'une forme de collision.
func _boite_forme(f: CollisionShape3D) -> AABB:
	var s := f.shape
	var b := AABB()
	if s is BoxShape3D:
		b = AABB(-(s as BoxShape3D).size / 2.0, (s as BoxShape3D).size)
	elif s is CylinderShape3D:
		var r := (s as CylinderShape3D).radius
		var h := (s as CylinderShape3D).height
		b = AABB(Vector3(-r, -h / 2.0, -r), Vector3(r * 2.0, h, r * 2.0))
	elif s is CapsuleShape3D:
		var r2 := (s as CapsuleShape3D).radius
		var h2 := (s as CapsuleShape3D).height
		b = AABB(Vector3(-r2, -h2 / 2.0, -r2), Vector3(r2 * 2.0, h2, r2 * 2.0))
	elif s is SphereShape3D:
		var r3 := (s as SphereShape3D).radius
		b = AABB(Vector3.ONE * -r3, Vector3.ONE * r3 * 2.0)
	else:
		return AABB()
	return f.global_transform * b


func _verifier_zone() -> void:
	var visibles: Array = []
	var eaux: Array = []
	for v in _zone.find_children("*", "GeometryInstance3D", true, false):
		if v is MultiMeshInstance3D and (v as MultiMeshInstance3D).multimesh != null:
			# Un groupe (rochers, arbres) : chaque exemplaire compte à sa place, pas leur boîte commune.
			var mm := (v as MultiMeshInstance3D).multimesh
			if mm.mesh == null or not (v as GeometryInstance3D).is_visible_in_tree():
				continue
			var ma := mm.mesh.get_aabb()
			# Sans rendu (headless), le MultiMesh ne garde pas ses places : vie.gd les retient en meta.
			var places: Array = v.get_meta("exemplaires", [])
			for i in (places.size() if not places.is_empty() else mm.instance_count):
				var ti: Transform3D = places[i] if not places.is_empty() else mm.get_instance_transform(i)
				var ib: AABB = (v as Node3D).global_transform * ti * ma
				if ib.size.y > 0.3:
					visibles.append(ib.grow(0.3))
			continue
		if (v as GeometryInstance3D).is_visible_in_tree():
			var bb: AABB = (v as GeometryInstance3D).global_transform * (v as VisualInstance3D).get_aabb()
			# Un maillage plat (sol, chemin) ne cache pas un mur ; une eau, si : on voit qu'on n'y marche pas.
			if bb.size.length() > 0.05 and (bb.size.y > 0.3 or _est_eau(v)):
				visibles.append(bb.grow(0.3))
			if _est_eau(v):
				eaux.append(bb)
	var demi := float(_zone.get("taille_terrain")) / 2.0
	var invisibles: PackedStringArray = []
	for f in _zone.find_children("*", "CollisionShape3D", true, false):
		var corps := (f as Node).get_parent()
		if not (corps is StaticBody3D) or (f as CollisionShape3D).disabled:
			continue
		# Les bords d'une eau (eau.gd › _fermer) : on voit l'eau, on sait qu'on n'y marche pas.
		var bord_eau: bool = corps.has_meta("bord_eau")
		var b := _boite_forme(f)
		if b.size == Vector3.ZERO:
			continue
		var c := b.get_center() - _zone.global_position
		# Le sol, et les bords du terrain (limite de la zone, voulue invisible).
		if b.size.y < 1.2 and b.end.y <= _zone.global_position.y + 0.6:
			continue
		# Les bords de la zone : un bord sur le vide a sa lisière (et, hors étage, tous les bords) ;
		# un bord fermé face à un tronçon voisin doit se voir.
		if absf(c.x) > demi - 2.5 or absf(c.z) > demi - 2.5:
			var cote := ("est" if c.x > 0.0 else "ouest") if absf(c.x) > absf(c.z) else ("sud" if c.z > 0.0 else "nord")
			if _zone.get("etage_parent") == null or cote in _zone.cotes_exterieurs():
				continue
			_bords_vus += 1
		_formes_vues += 1
		# Couvert : un maillage visible occupe au moins 30 % de son emprise au sol, à sa hauteur
		# (une eau plate couvre ses bords : on voit qu'on ne peut pas y marcher).
		# Plusieurs blocs peuvent couvrir un long mur : on additionne leurs parts.
		var aire := b.size.x * b.size.z
		var vu := 0.0
		for vb in visibles:
			var v: AABB = vb
			if v.position.y > b.end.y or v.end.y < b.position.y:
				continue
			var ix := minf(v.end.x, b.end.x) - maxf(v.position.x, b.position.x)
			var iz := minf(v.end.z, b.end.z) - maxf(v.position.z, b.position.z)
			if ix > 0.0 and iz > 0.0:
				vu += ix * iz
				if vu >= aire * 0.3:
					break
		var couvert := vu >= aire * 0.3
		# Un bord d'eau doit être sur l'eau (au moins 60 % de son emprise) : sinon il bloque sur la rive.
		if bord_eau:
			var sur_eau := 0.0
			for w in eaux:
				var wa: AABB = w
				var jx := minf(wa.end.x, b.end.x) - maxf(wa.position.x, b.position.x)
				var jz := minf(wa.end.z, b.end.z) - maxf(wa.position.z, b.position.z)
				if jx > 0.0 and jz > 0.0:
					sur_eau += jx * jz
			couvert = sur_eau >= aire * 0.6
		if not couvert:
			invisibles.append("%s à (%.0f, %.0f) %.1f×%.1f×%.1f m" % [corps.name, c.x, c.z, b.size.x, b.size.y, b.size.z])
	var z := _chemin.get_file().get_basename()
	verifier("%s : aucun mur invisible" % z, invisibles.is_empty(), "; ".join(invisibles.slice(0, 6)) + (" … (%d)" % invisibles.size() if invisibles.size() > 6 else ""))


## Une eau, une faille ou une coulée : plate, mais on voit qu'on n'y marche pas (meta posée par eau.gd et mine.gd).
func _est_eau(v: Node) -> bool:
	return v.has_meta("surface_bloquante")
