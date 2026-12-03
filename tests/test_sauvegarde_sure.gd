## Sauvegarde sûre (03/12) : chaque opération sur les fichiers est vérifiée et journalisée ; si le principal ne se
## remplace pas (tenu ouvert, en lecture seule, ou un dossier à sa place), la partie n'est jamais perdue : écriture
## directe, sinon elle reste dans le .tmp ; au chargement, le fichier lisible le plus récent gagne (principal,
## .tmp resté là, copies de secours). Un journal à part note chaque écriture.
## S-3 (audit du 03/12) : le numéro d'écriture, pas l'heure locale, dit quel fichier est le plus récent.
## Origine : le 03/12, copies de secours de l'emplacement 2 plus récentes que son principal, sans aucune trace.
## Lancer : godot --headless --path . -s tests/test_sauvegarde_sure.gd
## Affiche chaque test « OK », « ÉCHEC » ou « SAUTÉ », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde, emplacement 9) : l'essai se fait dans
## user://essai_sauvegarde_sure/, effacé à la fin.
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []
var sautes := 0
var P
const DOSSIER := "user://essai_sauvegarde_sure"


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func sauter(nom: String, pourquoi: String) -> void:
	sautes += 1
	print("SAUTÉ  %s  (%s)" % [nom, pourquoi])


func _partie(date: String, temps: float, zone := "z") -> String:
	return JSON.stringify({"date": date, "temps_jeu": temps, "zone": zone})


func _partie_n(date: String, temps: float, zone: String, numero: int) -> String:
	return JSON.stringify({"date": date, "temps_jeu": temps, "zone": zone, "numero_ecriture": numero})


func _ecrire(chemin: String, texte: String) -> void:
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string(texte)
	f.close()


func _zone(chemin: String) -> String:
	var d = JSON.parse_string(FileAccess.get_file_as_string(chemin)) if FileAccess.file_exists(chemin) else null
	return str(d.zone) if d is Dictionary else "(illisible)"


func _vider() -> void:
	var abs := ProjectSettings.globalize_path(DOSSIER)
	if not DirAccess.dir_exists_absolute(abs):
		DirAccess.make_dir_recursive_absolute(abs)
		return
	for f in DirAccess.get_files_at(abs):
		FileAccess.set_read_only_attribute(abs.path_join(f), false)
		DirAccess.remove_absolute(abs.path_join(f))
	for d in DirAccess.get_directories_at(abs):
		for f in DirAccess.get_files_at(abs.path_join(d)):
			DirAccess.remove_absolute(abs.path_join(d).path_join(f))
		DirAccess.remove_absolute(abs.path_join(d))


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	var s := DOSSIER + "/sauvegarde_9.json"

	# 1. Écriture normale, puis rotation des copies de secours.
	_vider()
	var r: String = P.ecrire_sauvegarde(s, _partie("2026-12-03T10:00:00", 1.0, "a"))
	verifier("Écriture normale : « ok », principal écrit, pas de .tmp", r == "ok" and _zone(s) == "a" and not FileAccess.file_exists(s + ".tmp"), r)
	for z in ["b", "c", "d", "e"]:
		r = P.ecrire_sauvegarde(s, _partie("2026-12-03T10:00:0%s" % ["b", "c", "d", "e"].find(z), 2.0, z))
	verifier("Quatre écritures de plus : principal e, copies d, c, b", _zone(s) == "e" and _zone(s + ".1") == "d" and _zone(s + ".2") == "c" and _zone(s + ".3") == "b",
		"%s %s %s %s" % [_zone(s), _zone(s + ".1"), _zone(s + ".2"), _zone(s + ".3")])
	verifier("Chargement normal : le principal (les copies sont plus anciennes)", str(P._lire_sauvegarde(s).get("zone", "")) == "e")

	# 2. Un dossier à la place du principal : impossible à effacer, à remplacer ou à écrire.
	_vider()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(s))
	_ecrire(s + "/bloque.txt", "x")
	r = P.ecrire_sauvegarde(s, _partie("2026-12-03T11:00:00", 5.0, "gardee"))
	verifier("Principal impossible à remplacer : « échec », la partie reste dans le .tmp", r.begins_with("échec") and _zone(s + ".tmp") == "gardee", r)
	var lu = P._lire_sauvegarde(s)
	verifier("… et le chargement la reprend depuis le .tmp", lu is Dictionary and str(lu.get("zone", "")) == "gardee", str(lu))

	# 3. Principal en lecture seule : sous Windows il ne s'efface pas ; ailleurs il se remplace. Jamais de perte.
	_vider()
	_ecrire(s, _partie("2026-12-03T09:00:00", 1.0, "vieille"))
	FileAccess.set_read_only_attribute(ProjectSettings.globalize_path(s), true)
	r = P.ecrire_sauvegarde(s, _partie("2026-12-03T12:00:00", 9.0, "neuve"))
	lu = P._lire_sauvegarde(s)
	verifier("Principal en lecture seule : la nouvelle partie n'est pas perdue (%s)" % r, lu is Dictionary and str(lu.get("zone", "")) == "neuve", str(lu))
	FileAccess.set_read_only_attribute(ProjectSettings.globalize_path(s), false)

	# 4. Principal tenu ouvert par un autre programme (antivirus, indexeur, calcul d'empreinte).
	_vider()
	_ecrire(s, _partie("2026-12-03T09:00:00", 1.0, "vieille"))
	if OS.get_name() == "Windows":
		var tenu := FileAccess.open(s, FileAccess.READ)
		r = P.ecrire_sauvegarde(s, _partie("2026-12-03T12:00:00", 9.0, "neuve"))
		tenu.close()
		lu = P._lire_sauvegarde(s)
		verifier("Principal tenu ouvert : la nouvelle partie n'est pas perdue (%s)" % r, r.begins_with("ok") and lu is Dictionary and str(lu.get("zone", "")) == "neuve", str(lu))
	else:
		sauter("Principal tenu ouvert : la nouvelle partie n'est pas perdue", "verrou de fichier propre à Windows")

	# 5. Un .tmp orphelin plus récent que le principal (remplacement raté) est repris ; un .tmp plus ancien, non.
	_vider()
	_ecrire(s, _partie("2026-12-03T09:00:00", 10.0, "principal"))
	_ecrire(s + ".tmp", _partie("2026-12-03T12:34:43", 38.4, "tmp"))
	verifier(".tmp orphelin plus récent : il est repris", str(P._lire_sauvegarde(s).get("zone", "")) == "tmp")
	_ecrire(s + ".tmp", _partie("2026-12-03T08:00:00", 38.4, "tmp"))
	verifier(".tmp orphelin plus ancien : le principal reste", str(P._lire_sauvegarde(s).get("zone", "")) == "principal")
	_ecrire(s + ".tmp", "{abîmé")
	verifier(".tmp abîmé (coupure en pleine écriture) : le principal reste", str(P._lire_sauvegarde(s).get("zone", "")) == "principal")

	# 6. Le cas du 03/12 : copies de secours plus récentes que le principal.
	_vider()
	_ecrire(s, _partie("2026-11-29T22:59:45", 8.9, "etage_1"))
	_ecrire(s + ".1", _partie("2026-12-03T12:34:43", 38.4, "etang"))
	_ecrire(s + ".2", _partie("2026-12-03T12:34:43", 38.4, "bois"))
	_ecrire(s + ".3", _partie("2026-12-03T12:34:43", 30.0, "souchebrune"))
	lu = P._lire_sauvegarde(s)
	verifier("Copies plus récentes que le principal : la plus récente (.1) est reprise", str(lu.get("zone", "")) == "etang", str(lu))
	_ecrire(s + ".1", "{abîmé")
	verifier("… à date égale, le plus long temps de jeu départage (.2)", str(P._lire_sauvegarde(s).get("zone", "")) == "bois")

	# 7. Un emplacement « existe » dès qu'il a un fichier lisible, même sans principal.
	_vider()
	_ecrire(s + ".tmp", _partie("2026-12-03T12:00:00", 3.0, "seul_tmp"))
	var fichiers: Array = P.fichiers_emplacement(s)
	verifier("Fichiers d'un emplacement : principal, .tmp, puis les trois copies", fichiers == [s, s + ".tmp", s + ".1", s + ".2", s + ".3"], str(fichiers))
	verifier("Sans principal, le .tmp seul se charge", str(P._lire_sauvegarde(s).get("zone", "")) == "seul_tmp")

	# 8. Journal des sauvegardes : une ligne par écriture, les plus anciennes coupées au-delà de la limite.
	_vider()
	var journal_avant: String = P.journal_sauvegardes
	var limite_avant: int = P.lignes_journal
	P.journal_sauvegardes = DOSSIER + "/journal.txt"
	P.lignes_journal = 3
	for i in 5:
		P.noter_sauvegarde(2, "res://scenes/zones/etang.tscn", 38.44 + i, "ok" if i < 4 else "échec : partie gardée dans sauvegarde_2.json.tmp")
	var lignes: PackedStringArray = FileAccess.get_file_as_string(P.journal_sauvegardes).split("\n", false)
	verifier("Journal : une ligne par écriture (heure, emplacement, zone, temps, résultat), 3 gardées",
		lignes.size() == 3 and lignes[2].contains("| emplacement 2 | res://scenes/zones/etang.tscn | 42.4 s | échec") and lignes[0].contains("40.4 s"), "\n".join(lignes))
	P.journal_sauvegardes = journal_avant
	P.lignes_journal = limite_avant
	verifier("La sauvegarde du jeu passe par l'écriture sûre et note chaque écriture au journal",
		FileAccess.get_file_as_string("res://scripts/systeme/partie.gd").contains("var resultat := ecrire_sauvegarde(cible, texte)\n\tnoter_sauvegarde(emplacement, zone, temps_jeu, resultat)"))

	# 9. S-3 (audit du 03/12) : le numéro d'écriture l'emporte sur l'heure locale, qui peut reculer
	# (changement d'heure, horloge remise en arrière). Dates inversées exprès.
	_vider()
	_ecrire(s, _partie_n("2026-10-25T02:30:00", 10.0, "principal", 8))
	_ecrire(s + ".1", _partie_n("2026-10-25T02:50:00", 9.0, "ancienne", 7))
	verifier("S-3 : heure reculée, le plus grand numéro d'écriture gagne (principal n°8 daté avant la copie n°7)",
		str(P._lire_sauvegarde(s).get("zone", "")) == "principal")
	_ecrire(s + ".tmp", _partie_n("2026-10-25T02:10:00", 11.0, "tmp", 9))
	verifier("S-3 : un .tmp orphelin de numéro plus grand est repris, même daté avant", str(P._lire_sauvegarde(s).get("zone", "")) == "tmp")
	_vider()
	_ecrire(s, _partie_n("2026-12-01T09:00:00", 5.0, "nouveau", 1))
	_ecrire(s + ".1", _partie("2026-12-02T09:00:00", 50.0, "ancien_format"))
	verifier("S-3 : un fichier d'avant le numéro (sans numero_ecriture) perd contre un fichier numéroté, même daté après",
		str(P._lire_sauvegarde(s).get("zone", "")) == "nouveau")
	_vider()
	_ecrire(s, _partie("2026-12-01T09:00:00", 5.0, "vieux_principal"))
	_ecrire(s + ".1", _partie("2026-12-02T09:00:00", 6.0, "vieille_copie"))
	verifier("S-3 : entre deux anciens fichiers sans numéro, la date décide toujours (lecture des anciennes parties)",
		str(P._lire_sauvegarde(s).get("zone", "")) == "vieille_copie")
	# Le numéro suivant passe au-dessus de tous les fichiers de l'emplacement, même une nouvelle partie
	# posée sur un emplacement occupé, et il monte de 1 à chaque écriture.
	_vider()
	_ecrire(s, _partie_n("2026-12-01T09:00:00", 5.0, "x", 4))
	_ecrire(s + ".2", _partie_n("2026-12-01T08:00:00", 4.0, "y", 12))
	P._numeros.erase(s)
	var n1: int = P._numero_suivant(s)
	var n2: int = P._numero_suivant(s)
	verifier("S-3 : numéro suivant = plus haut des fichiers + 1, puis +1 à chaque écriture", n1 == 13 and n2 == 14, "%d %d" % [n1, n2])
	P._numeros.erase(s)
	verifier("S-3 : la sauvegarde du jeu écrit son numéro d'écriture",
		FileAccess.get_file_as_string("res://scripts/systeme/partie.gd").contains("\"numero_ecriture\": _numero_suivant(cible),"))

	_vider()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DOSSIER))
	print("\n%d tests OK, %d échec(s), %d sauté(s)." % [ok, echecs.size(), sautes])
	quit(1 if echecs.size() > 0 else 0)
