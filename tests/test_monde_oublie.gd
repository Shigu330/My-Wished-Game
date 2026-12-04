## Monde gardé oublié (S-4, audit du 03/12) : pendant un combat, l'étage est mis de côté pour être retrouvé tel
## quel au retour. Avant, « Pacte rompu », une nouvelle partie ou « Continuer » un autre emplacement sur le même
## étage reprenaient ce monde gardé : coffres déjà ouverts, PNJ et ennemis de l'ancienne partie.
## Fait quand : après rompre_pacte, nouvelle_partie et continuer, aucun monde gardé ne reste et l'ancien est
## libéré ; le retour de combat, lui, retrouve toujours son monde.
## Lancer : godot --headless --path . -s tests/test_monde_oublie.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde, emplacement 9). Les changements de scène
## visent un arbre d'essai qui ne tourne pas : aucun étage n'est construit.
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []
var P
var Sc

const MONDE_FACTICE := """extends Node3D
var repris := false
func reprendre_apres_combat() -> void:
	repris = true
"""


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "" if detail == "" else "  (" + detail + ")")


## Un monde mis de côté comme par un combat : la scène de l'étage du refuge, coffre « ouvert ».
func _garder(scene: String) -> Node3D:
	var s := GDScript.new()
	s.source_code = MONDE_FACTICE
	s.reload()
	var monde: Node3D = s.new()
	monde.scene_file_path = scene
	monde.set_meta("coffre_ouvert", true)
	Sc.monde_garde = monde
	return monde


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	Sc = load("res://scripts/systeme/scenes.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	_lancer.call_deferred()


func _lancer() -> void:
	var etages = load("res://scripts/monde/etages.gd")
	var t: Dictionary = etages.troncon_de_scene(P.REFUGE)
	var scene_refuge: String = t.scene_etage if not t.is_empty() else P.REFUGE
	var essai := SceneTree.new()  # arbre d'essai : il ne tourne jamais, ses changements de scène restent en attente

	var ancien := _garder(scene_refuge)
	P.rompre_pacte(essai)
	verifier("Pacte rompu : plus de monde gardé, l'ancien est libéré", Sc.monde_garde == null and ancien.is_queued_for_deletion())
	verifier("Pacte rompu : la partie est bien marquée finie", bool(P.drapeaux.get("pacte_rompu", false)))

	ancien = _garder(scene_refuge)
	P.nouvelle_partie(essai, 9, "seul")
	verifier("Nouvelle partie (même étage) : le monde gardé n'est pas repris", Sc.monde_garde == null and ancien.is_queued_for_deletion())
	verifier("Nouvelle partie : rien de l'ancien monde dans l'arbre", not ancien.is_inside_tree() and essai.current_scene != ancien)

	ancien = _garder(scene_refuge)
	P.continuer(essai, 9)
	verifier("Continuer un emplacement (même étage) : le monde gardé n'est pas repris", Sc.monde_garde == null and ancien.is_queued_for_deletion())

	ancien = _garder(scene_refuge)
	P.drapeaux["pacte_rompu"] = true
	P.continuer(essai, 9)
	verifier("Continuer une partie au Pacte rompu : le monde gardé est quand même oublié", Sc.monde_garde == null and ancien.is_queued_for_deletion())
	P.drapeaux.erase("pacte_rompu")

	# Le retour de combat garde son comportement : le monde mis de côté est retrouvé tel quel.
	var garde := _garder(scene_refuge)
	verifier("Retour de combat : le monde gardé est repris tel quel", Sc.reprendre_monde(essai, scene_refuge)
		and essai.current_scene == garde and garde.repris and bool(garde.get_meta("coffre_ouvert")) and Sc.monde_garde == null)

	await process_frame
	await process_frame
	verifier("Les mondes oubliés sont bien libérés", not is_instance_valid(ancien))
	if is_instance_valid(garde):
		garde.free()
	essai.free()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)
