extends SceneTree
## Lanceur unique des tests (SUIVI P-46, audit global A-11).
## Lancer : godot --headless --path . -s tests/lancer_tests.gd
## Options (après « -- ») : --fenetre (lance aussi les tests qui demandent une fenêtre, sur le PC),
##   --seul=test_formules (un seul fichier), --temps=240 (secondes au plus par fichier),
##   --rapport=chemin.md (écrit le tableau dans un fichier), --monter-plancher (relève les planchers
##   à ce que les tests donnent aujourd'hui ; un plancher ne descend jamais).
## Lance chaque tests/test_*.gd dans son propre Godot, lit sa dernière ligne « N tests…, M échec(s) »
## et son code de sortie. Échec du lanceur (code 1) au moindre test en échec, plantage, temps dépassé,
## total illisible ou nombre de tests sous son plancher (tests/plancher_tests.json).
## Un test qui dépend d'un modèle Git LFS absent (copie sans LFS, cloud) est compté « sauté » :
## il garde sa place dans le nombre de tests, sans passer pour réussi.
## Ne touche ni à la sauvegarde ni aux options : chaque test le garantit lui-même.

const DOSSIER := "res://tests"
const PLANCHER := "res://tests/plancher_tests.json"
const TEMPS_DEFAUT := 240

var _options := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var cle := str(a).trim_prefix("--")
		_options[cle.get_slice("=", 0)] = cle.get_slice("=", 1) if cle.contains("=") else "oui"
	var fenetre := _options.has("fenetre")
	var temps := int(_options.get("temps", TEMPS_DEFAUT))
	var plancher := _lire_plancher()
	var lignes: Array = []
	var echecs: PackedStringArray = []
	var total := {"ok": 0, "echecs": 0, "sautes": 0}
	var debut := Time.get_ticks_msec()
	for fichier in _fichiers():
		var nom: String = fichier.get_basename()
		if _options.has("seul") and nom != _options.seul:
			continue
		var chemin: String = DOSSIER.path_join(fichier)
		# Un test qui ne pose pas Partie.sans_sauvegarde peut écrire la partie du joueur (SUIVI AU-0) :
		# il n'est pas lancé, et le lanceur échoue.
		if not protege_sauvegarde(chemin):
			echecs.append("%s (ne pose pas Partie.sans_sauvegarde = true : jamais lancé)" % nom)
			lignes.append([nom, "ÉCHEC : ne pose pas sans_sauvegarde", 0, 1, 0, 0.0])
			total.echecs += 1
			print("%-32s %s" % [nom, "ÉCHEC : ne pose pas Partie.sans_sauvegarde = true"])
			continue
		var sans_fenetre := _sans_fenetre(chemin)
		if not sans_fenetre and not fenetre:
			lignes.append([nom, "à lancer avec fenêtre (--fenetre, sur le PC)", 0, 0, 0, 0.0])
			continue
		var r := _lancer(chemin, sans_fenetre, temps)
		var etat: String = r.etat
		var nb: int = r.ok + r.echecs + r.sautes
		var min_nb := int(plancher.get(nom, 0))
		if etat == "OK" and nb < min_nb:
			etat = "ÉCHEC : %d tests, plancher %d" % [nb, min_nb]
		if etat != "OK":
			echecs.append("%s (%s)" % [nom, etat])
			if r.has("fin"):
				print("---- fin de la sortie de %s ----\n%s\n----" % [nom, r.fin])
		total.ok += r.ok
		total.echecs += r.echecs
		total.sautes += r.sautes
		lignes.append([nom, etat, r.ok, r.echecs, r.sautes, r.duree])
		if etat == "OK" and _options.has("monter-plancher") and nb > min_nb:
			plancher[nom] = nb
		print("%-32s %s" % [nom, _resume(lignes.back())])
	var tableau := _tableau(lignes, total, (Time.get_ticks_msec() - debut) / 1000.0)
	print("\n" + tableau)
	if _options.has("rapport"):
		var f := FileAccess.open(str(_options.rapport), FileAccess.WRITE)
		if f:
			f.store_string(tableau + ("\n**Échecs** : " + ", ".join(echecs) + "\n" if echecs.size() > 0 else ""))
	if _options.has("monter-plancher") and echecs.is_empty() and not _options.has("seul"):
		_ecrire_plancher(plancher)
	# Un fichier du plancher qui a disparu fait baisser le nombre de tests.
	if not _options.has("seul"):
		for nom in plancher:
			if not FileAccess.file_exists(DOSSIER.path_join(nom + ".gd")):
				echecs.append("%s (fichier disparu, plancher %d)" % [nom, int(plancher[nom])])
	if echecs.is_empty():
		print("TOUS LES TESTS PASSENT : %d OK, %d sauté(s)." % [total.ok, total.sautes])
	else:
		print("ÉCHEC DU LANCEUR : " + ", ".join(echecs))
	quit(0 if echecs.is_empty() else 1)


## Les fichiers tests/test_*.gd, par ordre alphabétique.
func _fichiers() -> PackedStringArray:
	var l: PackedStringArray = []
	for f in DirAccess.get_files_at(DOSSIER):
		if f.begins_with("test_") and f.ends_with(".gd"):
			l.append(f)
	l.sort()
	return l


## Le test pose-t-il « sans_sauvegarde = true » (Partie) dans son code ? Sinon il risque d'écrire
## la vraie sauvegarde, et ses copies de secours, à la place du joueur.
static func protege_sauvegarde(chemin: String) -> bool:
	var re := RegEx.create_from_string("(?m)^[^#\\n]*sans_sauvegarde\\s*=\\s*true")
	return re.search(FileAccess.get_file_as_string(chemin)) != null


## Un test se lance sans fenêtre si la ligne « ## Lancer : » de son en-tête contient --headless.
func _sans_fenetre(chemin: String) -> bool:
	for ligne in FileAccess.get_file_as_string(chemin).split("\n"):
		if ligne.begins_with("## Lancer"):
			return ligne.contains("--headless")
		if not ligne.begins_with("##") and not ligne.begins_with("extends") and ligne.strip_edges() != "":
			break
	return true


func _lancer(chemin: String, sans_fenetre: bool, temps: int) -> Dictionary:
	var args := PackedStringArray()
	if sans_fenetre:
		args.append("--headless")
	args.append_array(["--path", ProjectSettings.globalize_path("res://"), "-s", chemin])
	var debut := Time.get_ticks_msec()
	var info := OS.execute_with_pipe(OS.get_executable_path(), args, false)
	if info.is_empty():
		return {"etat": "ÉCHEC : Godot ne se lance pas", "ok": 0, "echecs": 0, "sautes": 0, "duree": 0.0}
	var sortie: FileAccess = info.stdio
	var erreurs: FileAccess = info.stderr
	var pid: int = info.pid
	var texte := PackedByteArray()
	var depasse := false
	while true:
		var b := sortie.get_buffer(65536)
		texte.append_array(b)
		texte.append_array(erreurs.get_buffer(65536))
		if b.is_empty() and not OS.is_process_running(pid):
			break
		if Time.get_ticks_msec() - debut > temps * 1000:
			OS.kill(pid)
			depasse = true
			break
		if b.is_empty():
			OS.delay_msec(20)
	var duree := (Time.get_ticks_msec() - debut) / 1000.0
	var code := -1 if depasse else OS.get_process_exit_code(pid)
	var r := _lire_total(texte.get_string_from_utf8())
	r.duree = duree
	var lignes := texte.get_string_from_utf8().split("\n")
	r.fin = "\n".join(lignes.slice(maxi(0, lignes.size() - 25)))
	if depasse:
		r.etat = "ÉCHEC : plus de %d s" % temps
	elif not r.lu:
		r.etat = "ÉCHEC : pas de total (plantage ?), code %d" % code
	elif r.echecs > 0:
		r.etat = "ÉCHEC : %d test(s) en échec" % r.echecs
	elif code != 0:
		r.etat = "ÉCHEC : code de sortie %d" % code
	elif r.ok + r.sautes == 0:
		r.etat = "ÉCHEC : aucun test"
	else:
		r.etat = "OK"
	return r


## Dernière ligne de total : « 23 tests OK, 0 échec(s). » ou « 34 tests, 3 échec(s), 2 sauté(s) ».
## « N tests OK » compte les réussis ; « N tests » seul compte tous les tests lancés (réussis et en
## échec). Les sautés sont à part.
func _lire_total(texte: String) -> Dictionary:
	var re := RegEx.create_from_string("(\\d+) tests?( OK)?, (\\d+) échecs?(?:\\(s\\))?(?:, (\\d+) sautés?(?:\\(s\\))?)?")
	var r := {"lu": false, "ok": 0, "echecs": 0, "sautes": 0}
	for m in re.search_all(texte):
		var n := int(m.get_string(1))
		r.echecs = int(m.get_string(3))
		r.ok = n if m.get_string(2) != "" else maxi(0, n - r.echecs)
		r.sautes = int(m.get_string(4)) if m.get_string(4) != "" else 0
		r.lu = true
	return r


func _resume(l: Array) -> String:
	if l[1] is String and l[1].begins_with("à lancer"):
		return l[1]
	return "%s  (%d OK, %d échec(s), %d sauté(s), %.0f s)" % [l[1], l[2], l[3], l[4], l[5]]


func _tableau(lignes: Array, total: Dictionary, duree: float) -> String:
	var t := "| Fichier | État | OK | Échecs | Sautés | Durée |\n|---|---|---|---|---|---|\n"
	for l in lignes:
		if l[2] == 0 and l[3] == 0 and l[4] == 0 and str(l[1]).begins_with("à lancer"):
			t += "| %s | %s | | | | |\n" % [l[0], l[1]]
		else:
			t += "| %s | %s | %d | %d | %d | %.0f s |\n" % l
	t += "| **Total** | | **%d** | **%d** | **%d** | %.0f s |\n" % [total.ok, total.echecs, total.sautes, duree]
	return t


func _lire_plancher() -> Dictionary:
	if not FileAccess.file_exists(PLANCHER):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(PLANCHER))
	return d.get("planchers", {}) if d is Dictionary else {}


func _ecrire_plancher(plancher: Dictionary) -> void:
	var cles := plancher.keys()
	cles.sort()
	var tri := {}
	for c in cles:
		tri[c] = int(plancher[c])
	var d := {
		"_note": "Nombre minimal de tests par fichier (OK + échecs + sautés). Ne descend jamais : lancer_tests.gd échoue en dessous. Relever avec --monter-plancher.",
		"planchers": tri,
	}
	var f := FileAccess.open(PLANCHER, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "\t") + "\n")
	print("Planchers relevés dans " + PLANCHER)
