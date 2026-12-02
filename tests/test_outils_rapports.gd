extends SceneTree
## Outils de rapport (SUIVI P-16, P-17, P-18) : chaque outil écrit sa sortie, et chaque étage (ou gardien)
## y a ses lignes. Les rapports complets se lancent à part (tests/outil_courbe_argent.gd,
## tests/outil_carte_temps.gd, tests/outil_gardiens.gd) ; ici, une version courte de chacun.
## Lancer : godot --headless --path . -s tests/test_outils_rapports.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9) ; sorties dans user://.

const JOURNAL := "res://tests/donnees/journal_parcours_exemple.txt"

var ok := 0
var echecs: PackedStringArray = []


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _initialize() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	create_timer(300.0, true, false, true).timeout.connect(func():
		print("ÉCHEC  garde-fou : test interrompu au bout de 300 s")
		quit(1))
	_derouler.call_deferred()


func _derouler() -> void:
	var dossier := OS.get_user_data_dir().path_join("outils_test")
	# P-16 : courbe de l'argent (un combat par étage pour aller vite).
	var Co = load("res://tests/outils/courbe_argent.gd").new()
	var lignes: Array = await Co.calculer(self, true)
	var chemins: Array = Co.ecrire(lignes, dossier)
	var csv := FileAccess.get_file_as_string(chemins[0])
	var etages_csv := 0
	for l in csv.split("\n"):
		if l.get_slice(";", 0).is_valid_int():
			etages_csv += 1
	verifier("P-16 : courbe_argent.csv existe, une ligne par étage (7)", FileAccess.file_exists(chemins[0]) and etages_csv == 7, str(etages_csv))
	var prix_ok := true
	for l in lignes:
		if int(l.total) <= 0 or int(l.prix_median) <= 0:
			prix_ok = false
	verifier("P-16 : chaque étage rapporte des éclats et a des prix de boutique", prix_ok, str(lignes.map(func(l): return [l.etage, l.total, l.prix_median])))
	verifier("P-16 : courbe_argent.md existe", FileAccess.get_file_as_string(chemins[1]).contains("| 7 |"))
	# P-17 : carte du temps, à partir d'un journal de parcours d'exemple.
	var Ca = load("res://tests/outils/carte_temps.gd")
	var lt: Array = Ca.calculer(FileAccess.get_file_as_string(JOURNAL))
	var ct: Array = Ca.ecrire(lt, dossier, JOURNAL)
	verifier("P-17 : carte_temps.csv existe, une ligne par étage (7)", FileAccess.file_exists(ct[0]) and lt.size() == 7)
	var sections_ok := true
	for l in lt:
		var somme := float(l.chargement) + float(l.exploration) + float(l.combats) + float(l.imprevus) + float(l.gardien)
		if float(l.total) <= 0.0 or absf(somme - float(l.total)) >= 1.0:
			sections_ok = false
	verifier("P-17 : chaque étage a un temps, et les sections font le total", sections_ok, str(lt.map(func(l): return [l.etage, int(l.total)])))
	verifier("P-17 : carte_temps.md existe", FileAccess.get_file_as_string(ct[1]).contains("| 7 |"))
	# P-18 : un gardien, une composition, une graine.
	var G = load("res://tests/outils/gardiens.gd").new()
	var res: Array = await G.calculer(self, 1, "mere_racine", true)
	var sortie: Array = G.ecrire(res, dossier)
	var md := FileAccess.get_file_as_string(sortie[0])
	verifier("P-18 : gardiens.md existe, avec la Mère-Racine et sa composition jouée", md.contains("La Mère-Racine") and md.contains("Kael et son renard"), md.left(200))
	verifier("P-18 : le combat a été joué (au moins une action)", not res.is_empty() and int(res[0].compositions[0].actions) > 0, str(res))
	P_fin()


func P_fin() -> void:
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
