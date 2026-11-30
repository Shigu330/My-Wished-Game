extends SceneTree
## Capture d'un coup chargé de gardien (IA des ennemis, donnees/ia.json › charge).
## Lancer : godot --path . -s res://tests/capture_charge.gd -- <dossier de sortie>
## Combat automatique contre la Mère-Racine (Kael et son renard, niveau 6) ; prend charge.png
## quand la charge est annoncée, puis charge_brisee.png ou charge_dechainee.png, et quitte.
## Ne touche pas à la sauvegarde ; remet les options comme avant.
var n := 0
var P
var O
var sortie := "user://"
var vu_charge := -1
var options_avant := {}


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	O = load("res://scripts/systeme/options.gd")
	for k in ["combat_auto", "combat_x2"]:
		options_avant[k] = O.valeur(k, false)
	O.changer("combat_auto", true)
	O.changer("combat_x2", false)
	var Creature = load("res://scripts/creatures/creature.gd")
	var V = load("res://scripts/systeme/voies.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.equipe = ["kael"]
	P.drapeaux["pacte_fait"] = true
	V.etat("kael").niveau = 6
	var cr: Dictionary = Creature.nouvelle("renard_roux")
	for i in 5:
		Creature.monter_niveau(cr)
	P.etat_heros("kael").creature = cr
	P.lancer_combat(self, "res://scenes/etages/etage_1.tscn", Vector3.ZERO, "mere_racine", "mere_racine")


func _finir() -> void:
	for k in options_avant:
		O.changer(k, options_avant[k])
	quit()


func _process(_d):
	n += 1
	var arene = get_first_node_in_group("arene")
	if arene == null:
		return false
	var gardien = null
	for c in arene.combattants:
		if not c.gardien.is_empty():
			gardien = c
	if gardien == null:
		return false
	if vu_charge < 0 and gardien.has_meta("charge"):
		vu_charge = n
	if vu_charge > 0 and n == vu_charge + 4:
		root.get_viewport().get_texture().get_image().save_png(sortie + "charge.png")
		print("CAPTURE charge.png")
	if vu_charge > 0 and n > vu_charge + 4 and n < vu_charge + 5000:
		var brisee: bool = gardien.effets.any(func(e): return str(e.get("id", "")) == "charge_brisee")
		if brisee or not gardien.has_meta("charge"):
			var nom := "charge_brisee.png" if brisee else "charge_dechainee.png"
			root.get_viewport().get_texture().get_image().save_png(sortie + nom)
			print("CAPTURE ", nom, " : ", sortie)
			_finir()
			vu_charge = 999999999
	if n > 30000:
		_finir()
	return false
