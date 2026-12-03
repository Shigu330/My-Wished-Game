extends SceneTree
## Captures des règles propres des gardiens (SUIVI P-146) : l'annonce de la règle au début du combat,
## et pour Haute-Aile l'annonce du piqué un tour avant.
## Lancer : godot --path . -s res://tests/capture_gardiens_regles.gd -- <dossier de sortie> <groupe> <niveau>
## Ex. : -- C:/MyGame/captures/gardiens_0212 haute_aile 19
## Prend <groupe>_regle.png quand la règle est écrite dans le journal ; pour un gardien qui annonce sa charge,
## <groupe>_annonce.png quand l'annonce paraît. Puis quitte.
## Ne touche ni à la sauvegarde ni aux options : le combat automatique est forcé en mémoire.
var n := 0
var P
var sortie := "user://"
var groupe := "le_mur"
var vu_regle := -1
var vu_annonce := -1
var fini := false


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		groupe = args[1]
	var niveau := int(args[2]) if args.size() > 2 else 15
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	var Creature = load("res://scripts/creatures/creature.gd")
	var V = load("res://scripts/systeme/voies.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.equipe = ["kael"]
	P.drapeaux["pacte_fait"] = true
	V.etat("kael").niveau = niveau
	var cr: Dictionary = Creature.nouvelle("renard_roux")
	for i in niveau - 1:
		Creature.monter_niveau(cr)
	P.etat_heros("kael").creature = cr
	P.lancer_combat(self, "res://scenes/etages/etage_1.tscn", Vector3.ZERO, groupe, groupe)


func _capturer(nom: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(sortie + nom)
	print("CAPTURE ", sortie + nom)


func _process(_d):
	n += 1
	if fini:
		return false
	if n > 20000:
		print("FIN sans toutes les captures")
		fini = true
		quit()
		return false
	var arene = get_first_node_in_group("arene")
	if arene == null:
		return false
	var gardien = null
	for c in arene.combattants:
		if not c.gardien.is_empty():
			gardien = c
	if gardien == null:
		return false
	var journal: String = "\n".join(arene._lignes_journal)
	var phase: Dictionary = arene._phase_de(gardien)
	if vu_regle < 0 and str(phase.get("nom", "")) != "" and journal.contains(str(phase.get("nom", "")) + "[/b]"):
		vu_regle = n
	if vu_regle > 0 and n == vu_regle + 20:
		_capturer(groupe + "_regle.png")
		# Aucun corps ne doit en traverser un autre : boîtes au sol (x, z) du gardien et des renforts.
		for c in arene.combattants:
			if c != gardien and c.camp == gardien.camp and c.noeud and gardien.noeud:
				var a: AABB = arene.emprise(gardien.noeud)
				var b: AABB = arene.emprise(c.noeud)
				a.position += gardien.noeud.global_position
				b.position += c.noeud.global_position
				var croise := a.position.x < b.end.x and b.position.x < a.end.x and a.position.z < b.end.z and b.position.z < a.end.z
				print("CORPS %s / %s : %s" % [gardien.nom, c.nom, "SE CROISENT" if croise else "séparés"])
		var annonce := str(arene.regles_gardien(gardien).get("annonce_charge", ""))
		if annonce == "":
			fini = true
			quit()
			return false
		# Haute-Aile : on laisse le combat avancer tout seul jusqu'à l'annonce du piqué.
		arene._auto = true
		if arene._c_au_menu != null:
			arene.soumettre_action(arene._action_auto(arene._c_au_menu))
	if vu_regle > 0 and n > vu_regle + 20 and vu_annonce < 0 and gardien.has_meta("charge"):
		vu_annonce = n
	if vu_annonce > 0 and n == vu_annonce + 6:
		_capturer(groupe + "_annonce.png")
		fini = true
		quit()
	return false
