extends SceneTree
## Outil (SUIVI P-16) : courbe de l'argent étage par étage, éclats gagnables contre prix de la boutique et
## de la forge. Le calcul est dans tests/outils/courbe_argent.gd.
## Lancer : godot --headless --path . -s tests/outil_courbe_argent.gd -- <dossier de sortie>
## Écrit courbe_argent.csv et courbe_argent.md. Ne touche ni à la sauvegarde ni aux options.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var dossier := args[0] if args.size() > 0 else "user://outils"
	create_timer(600.0, true, false, true).timeout.connect(func():
		print("COURBE garde-fou : arrêt au bout de 600 s")
		quit(1))
	_derouler.call_deferred(dossier)


func _derouler(dossier: String) -> void:
	var C = load("res://tests/outils/courbe_argent.gd").new()
	var lignes: Array = await C.calculer(self)
	var chemins: Array = C.ecrire(lignes, dossier)
	for l in lignes:
		print("COURBE étage %d : total %d (cumul %d), pièce médiane %d, forge +1 %d" % [l.etage, l.total, l.cumul, l.prix_median, l.forge])
	print("COURBE écrite : %s" % ", ".join(chemins))
	quit()
