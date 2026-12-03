extends SceneTree
## Récoltes (SUIVI P-76) : une plante qui ressemble à une récolte se récolte. Avant : des buissons
## en fleurs partout, pareils au sureau qu'on cueille (vu en jeu par jonathan le 30/11).
## Le buisson du décor n'a plus de fleurs ; le buisson fleuri n'est posé que là où l'on cueille.
## Lancer : godot --headless --path . -s tests/test_recoltes.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const Modeles := preload("res://scripts/monde/modeles.gd")
const Meshy := preload("res://scripts/monde/meshy.gd")

var echecs: PackedStringArray = []
var nb := 0
var sautes := 0
var _scenes: Array = []
var _zone: Node3D = null
var _chemin := ""
var _image := 0
var _fleuris := 0
var _faux: Node
var _avec_modeles := false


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
	# Le Bois des Racines (étage 1) a sa scène à part : c'est là que pousse le sureau.
	_scenes.append("res://scenes/test/scene_test.tscn")
	_scenes.sort()
	var g := GDScript.new()
	g.source_code = "extends Node\nvar id_etage := \"\"\nfunc recharger_troncon(_a = null, _b = null) -> void:\n\tpass\n"
	g.reload()
	_faux = g.new()
	root.add_child(_faux)
	# Lot 5b (03/12) : quand les fichiers Meshy sont là, le buisson et le buisson fleuri sont deux modèles Meshy
	# distincts (le premier sans fleurs, vérifié en capture). Les tests du pack ci-dessous (surface « Flowers »)
	# portent sur le modèle de repli : on les passe Meshy désactivé.
	var mj: Dictionary = load("res://scripts/systeme/donnees.gd").table("meshy", "modeles")
	var f_b := str(mj.get("buisson", {}).get("fichier", ""))
	var f_bf := str(mj.get("buisson_fleuri", {}).get("fichier", ""))
	verifier("Meshy : le buisson du décor et le buisson fleuri ont chacun leur fichier", f_b == "" or f_bf == "" or f_b != f_bf, "%s / %s" % [f_b, f_bf])
	Meshy.desactive = true
	# Le catalogue : le buisson du décor sans fleurs, le buisson fleuri avec.
	verifier("Catalogue : le buisson du décor n'a pas de fleurs", "Flowers" in Modeles.entree("buisson").get("sans_surfaces", []))
	verifier("Catalogue : le buisson fleuri garde ses fleurs", Modeles.entree("buisson_fleuri").get("sans_surfaces", []).is_empty() and not Modeles.entree("buisson_fleuri").is_empty())
	var essai := Modeles.instancier("buisson_fleuri")
	_avec_modeles = essai != null
	if essai:
		essai.free()
	if _avec_modeles:
		var mats := _matieres(Modeles.instancier("buisson"))
		verifier("Le buisson du décor, posé : aucune surface « Flowers »", not "Flowers" in mats and not mats.is_empty(), ", ".join(mats))
		var mats_mm: PackedStringArray = []
		for paire in Modeles.maillages("buisson"):
			for i in (paire[0] as Mesh).get_surface_count():
				var m := (paire[0] as Mesh).surface_get_material(i)
				mats_mm.append(m.resource_name if m else "?")
		verifier("Le buisson du décor, en groupe (herbes et plantes) : aucune surface « Flowers »", not "Flowers" in mats_mm, ", ".join(mats_mm))
		verifier("Le buisson fleuri a ses fleurs", "Flowers" in _matieres(Modeles.instancier("buisson_fleuri")))
	else:
		for nom in ["Le buisson du décor, posé : aucune surface « Flowers »", "Le buisson du décor, en groupe : aucune surface « Flowers »", "Le buisson fleuri a ses fleurs"]:
			sautes += 1
			print("SAUTÉ  %s  (modèles absents : Git LFS)" % nom)
	Meshy.desactive = false


func _matieres(n: Node) -> PackedStringArray:
	var l: PackedStringArray = []
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		if m:
			for i in m.get_surface_count():
				var mat := m.surface_get_material(i)
				l.append(mat.resource_name if mat else "?")
	n.free()
	return l


func _process(_d: float) -> bool:
	_image += 1
	if _zone == null:
		if _scenes.is_empty():
			if _avec_modeles:
				verifier("Des buissons de sureau en fleurs ont été vérifiés", _fleuris >= 4, str(_fleuris))
			else:
				sautes += 1
				print("SAUTÉ  Des buissons de sureau en fleurs ont été vérifiés  (modèles absents : Git LFS)")
			print("%d tests, %d échec(s), %d sauté(s)" % [nb, echecs.size(), sautes])
			quit(1 if echecs.size() > 0 else 0)
			return false
		_chemin = _scenes.pop_front()
		load("res://scripts/systeme/partie.gd").zone = _chemin
		_zone = load(_chemin).instantiate()
		var t: Dictionary = load("res://scripts/monde/etages.gd").troncon_de_scene(_chemin)
		if not t.is_empty():
			_faux.id_etage = t.etage
			_zone.etage_parent = _faux
			_zone.id_troncon = str(t.troncon.id)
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
	var Pnj = load("res://scripts/monde/pnj.gd")
	var cueillettes: Array = []
	for n in _zone.find_children("*", "Node3D", true, false):
		if n.get_script() == Pnj and str(n.get("invite")).contains("cueillir"):
			cueillettes.append((n as Node3D).global_position)
	var seuls: PackedStringArray = []
	for n in _zone.find_children("*", "Node3D", true, false):
		if str(n.get_meta("modele", "")) != "buisson_fleuri":
			continue
		_fleuris += 1
		var p: Vector3 = (n as Node3D).global_position
		if not cueillettes.any(func(c): return (c as Vector3).distance_to(p) < 1.5):
			seuls.append(str((p - _zone.global_position).round()))
	var z := _chemin.get_file().get_basename()
	verifier("%s : chaque buisson en fleurs se cueille" % z, seuls.is_empty(), ", ".join(seuls))
