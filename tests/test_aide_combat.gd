extends SceneTree
## Ligne d'aide du combat (SUIVI P-33) : « O : auto oui / non / interdit » suit l'état réel du combat
## automatique, même quand il change sans passer par la touche (arrêt faute de progrès, gardien, outil).
## Lancer : godot --headless --path . -s tests/test_aide_combat.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9 ; le réglage n'est pas touché).

var ok := 0
var echecs: PackedStringArray = []
var P


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/combat/elements.gd").charger()
	P.reinitialiser()
	P.equipe = ["aren", "kael", "lys", "sena"]
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("ÉCHEC  garde-fou : test interrompu au bout de 120 s")
		quit(1))
	_derouler.call_deferred()


func _derouler() -> void:
	P.combat_groupe = "sangliers_sauvages"
	var arene = load("res://scenes/combat/arene.tscn").instantiate()
	root.add_child(arene)
	for i in 8:
		await process_frame
	var touche: String = load("res://scripts/systeme/controles.gd").touche("combat_auto")
	# L'auto change sans la touche (comme l'arrêt faute de progrès ou un outil) : l'aide doit suivre.
	arene._auto = true
	for i in 3:
		await process_frame
	verifier("Auto activé sans la touche : l'aide dit « %s : auto oui »" % touche, arene._aide.text.ends_with("%s : auto oui" % touche), arene._aide.text.right(40))
	arene._auto = false
	for i in 3:
		await process_frame
	verifier("Auto coupé sans la touche : l'aide dit « %s : auto non »" % touche, arene._aide.text.ends_with("%s : auto non" % touche), arene._aide.text.right(40))
	arene.queue_free()
	await process_frame
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
