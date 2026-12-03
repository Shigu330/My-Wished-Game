extends SceneTree
## Modèles Meshy partout (SUIVI P-173, 03/12) : dans chaque lieu de l'étage 1, un objet qui a un modèle Meshy
## s'affiche avec ce modèle, jamais avec des formes simples ni avec l'ancien modèle du pack. Les formes simples ne
## restent qu'en repli quand le fichier Meshy manque (CI) ; ce repli porte la méta « repli ».
## Les fichiers Meshy ne sont que sur le PC (licence privée, assets/meshy/ ignoré par Git) : sans eux, les tests de
## lieux sont « SAUTÉS » et seuls les tests de la coupe du couvercle (sur un maillage fait ici) tournent.
## Lancer : godot --headless --path . -s tests/test_modeles_meshy_partout.gd
## Affiche chaque test « OK », « ÉCHEC » ou « SAUTÉ », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9).

const LIEUX := [
	"res://scenes/zones/souchebrune.tscn", "res://scenes/test/scene_test.tscn", "res://scenes/zones/route.tscn",
	"res://scenes/zones/poste.tscn", "res://scenes/zones/clairiere.tscn", "res://scenes/zones/etang.tscn",
	"res://scenes/zones/sauvage/etage_1_fourres.tscn", "res://scenes/zones/sauvage/etage_1_taillis.tscn",
	"res://scenes/zones/sauvage/etage_1_combe.tscn", "res://scenes/zones/sauvage/etage_1_vergers.tscn",
	"res://scenes/zones/sauvage/etage_1_aulnes.tscn", "res://scenes/zones/sauvage/etage_1_bosquet.tscn",
	"res://scenes/zones/montee.tscn",
]
## Un lieu d'un étage plus haut, pour le feu de camp (il n'y en a pas à l'étage 1).
const LIEU_FEU := "res://scenes/zones/faite_enclos.tscn"
## Ce que chaque lieu doit montrer en modèle du catalogue (clé de meshy.json › modeles).
const ATTENDUS := {
	"souchebrune": ["coffre_fer", "etagere", "torche", "enclume"],
	"poste": ["palissade", "cage", "banniere", "feu"],
	"route": ["barriere", "coffre"],
	"clairiere": ["coffre"],
	"etang": ["coffre"],
	"montee": ["coffre"],
	"faite_enclos": ["feu"],
}

## Les lieux qui ont des coffres (le test des couvercles y tourne ; sans Meshy, il y est compté comme sauté).
const LIEUX_COFFRES := ["route", "clairiere", "etang", "montee", "faite_enclos"]

var ok := 0
var echecs: PackedStringArray = []
var sautes := 0
var M
var Inv
var P


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func sauter(nom: String, raison := "fichier Meshy absent : licence privée, seulement sur le PC") -> void:
	sautes += 1
	print("SAUTÉ  %s  (%s)" % [nom, raison])


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	load("res://scripts/systeme/donnees.gd").assurer()
	M = load("res://scripts/monde/modeles.gd")
	Inv = load("res://tests/inventaire_modeles.gd")
	_derouler.call_deferred()


func _derouler() -> void:
	_tests_coupe()
	var avec_meshy := ResourceLoader.exists("res://assets/meshy/objets/coffre.glb")
	for chemin in LIEUX + [LIEU_FEU]:
		var lieu := str(chemin).get_file().get_basename()
		if not avec_meshy:
			# Autant de « sautés » que de tests faits avec Meshy, pour que le compte ne dépende pas du PC.
			sauter("%s : aucun ancien modèle là où un modèle Meshy existe" % lieu)
			sauter("%s : aucun objet en formes simples de repli" % lieu)
			if ATTENDUS.has(lieu):
				sauter("%s : %s en modèle Meshy" % [lieu, ", ".join(ATTENDUS[lieu])])
			if lieu in LIEUX_COFFRES:
				sauter("%s : coffres Meshy au couvercle séparé" % lieu)
			continue
		await _tester_lieu(str(chemin))
	print("\n%d tests OK, %d échec(s), %d sauté(s)." % [ok, echecs.size(), sautes])
	quit(1 if echecs.size() > 0 else 0)


## La coupe du couvercle, sur un modèle fait ici (une boîte de 1 m) : tourne partout, même sans Meshy.
func _tests_coupe() -> void:
	var racine := Node3D.new()
	var modele := Node3D.new()
	racine.add_child(modele)
	var mi := MeshInstance3D.new()
	var boite := BoxMesh.new()
	boite.subdivide_height = 3
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, boite.get_mesh_arrays())
	mi.mesh = am
	mi.position.y = 0.5
	modele.add_child(mi)
	var avant := am.surface_get_array_index_len(0) / 3
	var pivot: Node3D = M.separer_couvercle(racine, 0.6)
	verifier("coupe : le couvercle est un pivot à l'arête arrière, à 60 % de la hauteur",
		pivot != null and pivot.position.is_equal_approx(Vector3(0.0, 0.6, -0.5)), str(pivot.position if pivot else null))
	var bas := (mi.mesh as ArrayMesh).surface_get_array_index_len(0) / 3
	var haut := 0
	if pivot:
		for m in pivot.find_children("*", "MeshInstance3D", true, false):
			haut += ((m as MeshInstance3D).mesh as ArrayMesh).surface_get_array_index_len(0) / 3
	# Une moitié vide garde un triangle nul (0, 0, 0) : ici les deux moitiés sont pleines.
	verifier("coupe : aucun triangle perdu ni doublé (bas + haut = avant)", bas + haut == avant and bas > 0 and haut > 0,
		"%d + %d contre %d" % [bas, haut, avant])
	racine.free()


func _tester_lieu(chemin: String) -> void:
	var lieu := chemin.get_file().get_basename()
	P.zone = chemin
	var zone: Node3D = load(chemin).instantiate()
	root.add_child(zone)
	for i in 4:
		await process_frame
	var lignes: Array = Inv.inventaire(zone)
	var anciens: Array = lignes.filter(func(l): return l[1] == "ancien_avec_meshy")
	verifier("%s : aucun ancien modèle là où un modèle Meshy existe" % lieu, anciens.is_empty(), str(anciens))
	var replis: Array = []
	for n in zone.find_children("*", "", true, false):
		if n.has_meta("repli"):
			replis.append(str(n.get_meta("repli")))
	verifier("%s : aucun objet en formes simples de repli (Meshy présent)" % lieu, replis.is_empty(), str(replis))
	if ATTENDUS.has(lieu):
		var vus := {}
		for l in lignes:
			if l[1] == "meshy":
				vus[l[2]] = true
		var manquants: Array = (ATTENDUS[lieu] as Array).filter(func(k): return not vus.has(k))
		verifier("%s : %s en modèle Meshy" % [lieu, ", ".join(ATTENDUS[lieu])], manquants.is_empty(), "manque %s" % str(manquants))
	# Les coffres : le modèle porte un couvercle séparé (la charnière), fait de maillages Meshy, pas de boîtes.
	var coffres := zone.find_children("*", "StaticBody3D", true, false).filter(func(c): return c.has_meta("coffre"))
	if not coffres.is_empty():
		var bons := 0
		for c in coffres:
			var ch: Node = c.find_child("Charniere", true, false)
			if ch and ch.get_child_count() > 0 and ch.find_children("*", "MeshInstance3D", true, false).all(
					func(m): return not ((m as MeshInstance3D).mesh is PrimitiveMesh)):
				bons += 1
		verifier("%s : %d coffre(s) Meshy au couvercle séparé" % [lieu, coffres.size()], bons == coffres.size(),
			"%d sur %d" % [bons, coffres.size()])
	zone.queue_free()
	await process_frame
