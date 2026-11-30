## Embrasement des gardiens (choix de jonathan du 30/11, SUIVI P-35) : passé un temps de combat (90 tours d'un
## combattant de Vitesse 10, plus de tours pour un gardien plus rapide), sa repousse s'arrête et il gagne +10 %
## d'Attaque et de Magie à chacun de ses tours. Un combat de gardien finit toujours, et devient plus dur, jamais plus facile.
## Lancer : godot --headless --path . -s tests/test_embrasement.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde, Partie.simulation).
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []
var P
var arene
var n := 0
var fait := false


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	var V = load("res://scripts/systeme/voies.gd")
	var Cr = load("res://scripts/creatures/creature.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.simulation = true
	P.mode_solo = "seul"
	P.equipe = ["sena"]
	V.etat("sena").niveau = 16
	P.etat_heros("sena").creature = Cr.nouvelle("hermine")
	P.combat_groupe = "fosse_molosse"
	P.combat_graine = 1
	arene = load("res://scenes/combat/arene.tscn").instantiate()
	root.add_child(arene)


func _process(_d: float) -> bool:
	n += 1
	if fait or n < 5:
		return false
	if arene.combattants.is_empty() and n < 600:
		return false
	fait = true
	_verifier_tout()
	return false


func _verifier_tout() -> void:
	var g = null
	for x in arene.combattants:
		if not x.gardien.is_empty():
			g = x
	verifier("Le Molosse est un gardien de l'arène", g != null)
	if g == null:
		return _fin()
	var reglage: Dictionary = arene._reglage_embrasement(g)
	verifier("Seuil de 90 tours à Vitesse 10, +10 % par tour", int(reglage.apres_tours) == 90 and is_equal_approx(float(reglage.bonus_par_tour), 0.10), str(reglage))
	var seuil: int = arene.seuil_embrasement(g)
	verifier("Le seuil suit la Vitesse du gardien (Molosse, Vitesse %d : %d tours)" % [g.vitesse, seuil], seuil == int(ceil(90.0 * g.vitesse / 10.0)), str(seuil))
	var att0: float = g.stat("attaque")
	var mag0: float = g.stat("magie")
	for i in seuil:
		arene._embraser(g)
	verifier("Pas d'embrasement avant le seuil", not arene.embrase(g) and is_equal_approx(g.stat("attaque"), att0), "%s / %s" % [g.stat("attaque"), att0])
	arene._embraser(g)
	verifier("Au tour suivant le seuil, le gardien s'embrase", arene.embrase(g))
	verifier("1er tour embrasé : Attaque et Magie +10 %", is_equal_approx(g.stat("attaque"), att0 * 1.1) and is_equal_approx(g.stat("magie"), mag0 * 1.1),
		"%s / %s" % [g.stat("attaque"), att0])
	for i in 4:
		arene._embraser(g)
	verifier("5e tour embrasé : +50 %, cumulé", is_equal_approx(g.stat("attaque"), att0 * 1.5) and is_equal_approx(g.stat("magie"), mag0 * 1.5),
		"%s / %s" % [g.stat("attaque"), att0])
	verifier("Un seul effet d'embrasement par stat", g.effets.filter(func(e): return str(e.id).begins_with("embrasement")).size() == 2)
	verifier("L'embrasement résiste à une dissipation (effet de 999 tours)", g.effets.filter(func(e): return str(e.id).begins_with("embrasement")).all(func(e): return int(e.tours) >= 99))
	# Plus de repousse une fois embrasé, même dans la phase qui en a.
	g.phase = 1
	g.pv = int(g.pv_max / 2)
	var pv_avant: int = g.pv
	arene._repousse(g)
	verifier("Embrasé : plus de repousse", g.pv == pv_avant, "%d → %d" % [pv_avant, g.pv])
	# Un ennemi qui n'est pas un gardien ne s'embrase jamais.
	for x in arene.combattants:
		if x.gardien.is_empty() and x.camp == "ennemis":
			verifier("Un ennemi ordinaire ne s'embrase pas", not arene.embrase(x))
			break
	_fin()


func _fin() -> void:
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom + ("" if detail == "" else " (" + detail + ")"))
		print("ÉCHEC  ", nom, "" if detail == "" else " (" + detail + ")")
