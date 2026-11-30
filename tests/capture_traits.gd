extends SceneTree
## Capture des traits individuels (donnees/traits.json) : combat contre un renard sauvage,
## variante de pelage forcée en mémoire, fiche de la bête ouverte. Prend traits.png et quitte.
## Lancer : godot --path . -s res://tests/capture_traits.gd -- <dossier de sortie>
## Ne touche ni à la sauvegarde ni aux options.
var n := 0
var P
var sortie := "user://"


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	var Creature = load("res://scripts/creatures/creature.gd")
	var D = load("res://scripts/systeme/donnees.gd")
	D.assurer()
	D._tables["traits"]["regles"]["variante"] = 1.0
	D._tables["traits"]["regles"]["second_trait"] = 1.0
	P._charge = true
	P.sans_sauvegarde = true
	P.equipe = ["kael"]
	P.drapeaux["pacte_fait"] = true
	var cr: Dictionary = Creature.nouvelle("ours_brun")
	cr.traits = ["temeraire"]
	P.etat_heros("kael").creature = cr
	P.lancer_combat(self, "res://scenes/etages/etage_1.tscn", Vector3.ZERO, "renard_sauvage", "renard_sauvage")


func _process(_d):
	n += 1
	if n == 400:
		var arene = get_first_node_in_group("arene")
		for c in arene.combattants:
			if c.sauvage:
				arene._montrer_fiche(arene._fiche_combattant(c), true)
				break
	if n == 430:
		root.get_viewport().get_texture().get_image().save_png(sortie + "traits.png")
		print("CAPTURE OK : ", sortie)
		quit()
	return false
