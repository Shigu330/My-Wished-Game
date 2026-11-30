## Compilation : chaque script du jeu (scripts/ et tests/) se charge sans erreur.
## Un script qui ne compile pas (avertissement traité en erreur…) casse tous ceux qui en dépendent :
## l'arène tournait alors sans combat (tours sans fin, aucun dégât). Ce test le voit avant le jeu.
## Lancer : godot --headless --path . -s tests/test_compilation.gd
## Affiche chaque échec, puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var fichiers: PackedStringArray = []
	_lister("res://scripts", fichiers)
	_lister("res://tests", fichiers)
	var moi: String = get_script().resource_path
	for f in fichiers:
		# Pas soi-même (on ne recharge pas le script qui tourne) ; une copie neuve, sans reload() sur un script en usage.
		if f == moi:
			continue
		var s = ResourceLoader.load(f, "GDScript", ResourceLoader.CACHE_MODE_IGNORE)
		if s is GDScript and (s as GDScript).can_instantiate():
			ok += 1
		else:
			echecs.append(f)
			print("ÉCHEC  ", f)
	print("OK     %d scripts compilés" % ok)
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)


func _lister(dossier: String, sortie: PackedStringArray) -> void:
	var d := DirAccess.open(dossier)
	if d == null:
		return
	for f in d.get_files():
		if f.ends_with(".gd"):
			sortie.append(dossier + "/" + f)
	for sd in d.get_directories():
		if not sd.begins_with("."):
			_lister(dossier + "/" + sd, sortie)
