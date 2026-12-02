extends SceneTree
## Outil (SUIVI P-17) : carte du temps par étage, à partir du journal du parcours automatisé complet.
## D'abord : godot --headless --path . -s tests/parcours_tour.gd -- <dossier du parcours>  (sans fenêtre : pas de captures)
## Puis : godot --headless --path . -s tests/outil_carte_temps.gd -- <dossier du parcours>/journal.txt <dossier de sortie>
## Écrit carte_temps.csv et carte_temps.md. Le calcul est dans tests/outils/carte_temps.gd.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 1:
		print("CARTE il faut le chemin du journal.txt du parcours")
		quit(1)
		return
	var dossier := args[1] if args.size() > 1 else "user://outils"
	var C = load("res://tests/outils/carte_temps.gd")
	var lignes: Array = C.calculer(FileAccess.get_file_as_string(args[0]))
	var chemins: Array = C.ecrire(lignes, dossier, args[0])
	for l in lignes:
		print("CARTE étage %d : %d s (chargement %d, exploration %d, combats %d, imprévus %d, gardien %d, blocages %d)" % [l.etage, int(l.total),
			int(l.chargement), int(l.exploration), int(l.combats), int(l.imprevus), int(l.gardien), l.blocages])
	print("CARTE écrite : %s" % ", ".join(chemins))
	quit()
