extends SceneTree
## Outil (SUIVI P-18) : les 7 gardiens au simulateur, compositions types et ce qui fait gagner ou perdre.
## Le calcul est dans tests/outils/gardiens.gd.
## Lancer : godot --headless --path . -s tests/outil_gardiens.gd -- <dossier de sortie> [graines]
## Écrit gardiens.md. Ne touche ni à la sauvegarde ni aux options ; ne change rien aux gardiens.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var dossier := args[0] if args.size() > 0 else "user://outils"
	var graines := int(args[1]) if args.size() > 1 else 2
	create_timer(2400.0, true, false, true).timeout.connect(func():
		print("GARDIENS garde-fou : arrêt au bout de 40 min")
		quit(1))
	_derouler.call_deferred(dossier, graines)


func _derouler(dossier: String, graines: int) -> void:
	var G = load("res://tests/outils/gardiens.gd").new()
	var res: Array = await G.calculer(self, graines)
	var sortie: Array = G.ecrire(res, dossier)
	for b in res:
		for c in b.compositions:
			print("GARDIENS %s · %s : %d/%d victoires, %d actions" % [b.nom, c.nom, c.victoires, c.n, c.actions / maxi(1, c.n)])
	for x in sortie[1]:
		print("GARDIENS constat : " + x)
	print("GARDIENS écrit : " + sortie[0])
	quit()
