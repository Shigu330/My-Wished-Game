## Lecture des sauvegardes (audit du 03/12, S-5 à S-8) :
## S-5 : un champ au mauvais type (fichier retouché à la main ou par un mod) reprend sa valeur par défaut au lieu
##       d'arrêter le chargement en erreur ;
## S-6 : une partie faite avec une version plus récente du jeu n'est ni ouverte ni réécrite, et le menu le dit ;
## S-7 : le menu garde le résumé d'un emplacement tant que ses fichiers ne changent pas, et sa lecture n'écrit
##       rien au journal ;
## S-8 : le texte du menu Charger dit ce que fait vraiment le jeu.
## Lancer : godot --headless --path . -s tests/test_sauvegarde_lecture.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde, emplacement 9) : l'essai se fait dans
## user://essai_sauvegarde_lecture/, effacé à la fin.
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []
var P
var S
const DOSSIER := "user://essai_sauvegarde_lecture"


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _ecrire(chemin: String, d) -> void:
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string(d if d is String else JSON.stringify(d))
	f.close()


func _vider() -> void:
	var abs := ProjectSettings.globalize_path(DOSSIER)
	if not DirAccess.dir_exists_absolute(abs):
		DirAccess.make_dir_recursive_absolute(abs)
		return
	for f in DirAccess.get_files_at(abs):
		DirAccess.remove_absolute(abs.path_join(f))


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	S = load("res://scripts/systeme/sauvegarde.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	var s := DOSSIER + "/sauvegarde_9.json"
	_vider()

	# --- S-5 : types vérifiés à la lecture ---
	var abimee := {
		"version_format": 5, "date": "2026-12-04T10:00:00", "zone": "res://scenes/zones/route.tscn",
		"position": ["a", 1, 2], "ennemis_vaincus": null, "retours": "texte", "argent": "beaucoup",
		"inventaire": [1, 2], "equipe": {"aren": true}, "nb_joueurs": null, "mode_solo": 3,
		"modifs_combattants": 7, "drapeaux": [], "joueurs": "moi", "reserve": {}, "portees": 0,
		"artisanat": [], "exigeant": "oui", "contraintes": "aucune", "destin": [], "bestiaire": 1,
		"heros": {"aren": {"titres": []}, "kael": "abîmé"}, "temps_jeu": "long", "temps_sections": [],
		"pv_manquants": null,
	}
	var d: Dictionary = S.normaliser(abimee.duplicate(true))
	verifier("S-5 : tableaux et fiches au mauvais type remis à vide",
		d.ennemis_vaincus is Array and d.retours is Dictionary and d.inventaire is Dictionary and d.equipe is Array
		and d.drapeaux is Dictionary and d.reserve is Array and d.bestiaire is Dictionary and d.pv_manquants is Dictionary, str(d))
	verifier("S-5 : nombres et textes au mauvais type remis à leur valeur par défaut",
		d.argent == 0 and d.nb_joueurs == 1 and d.mode_solo == "recrutement" and d.destin == 0 and d.temps_jeu == 0.0
		and d.exigeant == false, str(d))
	verifier("S-5 : les joueurs abîmés redeviennent le joueur local", d.joueurs is Dictionary and d.joueurs.has("local"), str(d.joueurs))
	verifier("S-5 : une position qui n'est pas trois nombres est oubliée", not d.has("position"))
	verifier("S-5 : un héros qui n'est pas une fiche est écarté, les autres restent",
		d.heros.has("aren") and not d.heros.has("kael"), str(d.heros))
	var saine := {"version_format": 5, "argent": 120, "equipe": ["aren"], "position": [1.0, 2.0, 3.0], "temps_jeu": 42.5}
	verifier("S-5 : une sauvegarde saine reste telle quelle", S.normaliser(saine.duplicate(true)) == saine)
	# Le vrai chargement, sur la sauvegarde abîmée : il doit aller au bout, sans erreur de script.
	P.reinitialiser()
	P.appliquer(abimee.duplicate(true))
	verifier("S-5 : le chargement d'une sauvegarde abîmée va au bout (argent, équipe, inventaire, zone)",
		P.argent == 0 and P.equipe == [] and P.inventaire == {} and P.zone != "" and not P.a_une_position
		and P.heros.has("aren") and not P.heros.has("kael"), "argent %s, équipe %s, zone %s, héros %s" % [P.argent, P.equipe, P.zone, P.heros.keys()])
	P.reinitialiser()
	verifier("S-5 : un numéro d'écriture abîmé compte comme absent (pas d'erreur, la date décide)",
		S.plus_recente({"numero_ecriture": {}, "date": "2026-12-04"}, {"date": "2026-12-03"}))

	# --- S-6 : partie d'une version plus récente du jeu ---
	var future := {"version_format": P.VERSION_FORMAT + 1, "version_jeu": "9.0.0", "date": "2026-12-04T11:00:00", "zone": "x"}
	verifier("S-6 : un format plus récent est reconnu", S.est_trop_recente(future) and not S.est_trop_recente({"version_format": P.VERSION_FORMAT}))
	_ecrire(s, future)
	var r: Dictionary = S.resume_fichier(s)
	verifier("S-6 : le résumé du menu la marque « plus récente » (version du jeu donnée), sans son contenu",
		r.get("plus_recente", false) and r.get("version_jeu", "") == "9.0.0" and not r.has("zone"), str(r))
	var Menu = load("res://scripts/menu/menu_principal.gd")
	var menu = Menu.new()
	var texte: String = menu._texte_emplacement(2, r)
	menu.free()
	verifier("S-6 : le menu écrit « version plus récente du jeu »", texte.contains("version plus récente du jeu") and texte.contains("9.0.0"), texte)
	var src_menu := FileAccess.get_file_as_string("res://scripts/menu/menu_principal.gd")
	verifier("S-6 : le menu Charger ne l'ouvre pas (bouton éteint)", src_menu.contains("r.has(\"illisible\") or r.has(\"plus_recente\")"))
	var src := FileAccess.get_file_as_string("res://scripts/systeme/partie.gd")
	var src_s := FileAccess.get_file_as_string("res://scripts/systeme/sauvegarde.gd")
	verifier("S-6 : le chargement la refuse et la sauvegarde ne la réécrit pas",
		src.contains("if Sauvegarde.est_trop_recente(d):\n\t\t# S-6") and src.contains("if sans_sauvegarde or trop_recente:")
		and src.contains("\tif trop_recente:\n\t\treturn  # S-6"))
	_ecrire(s, {"date": "2026-01-01T00:00:00", "zone": "ancienne"})
	_ecrire(s + ".1", "{abîmé")
	verifier("S-6 : une ancienne sauvegarde (format 1) s'ouvre toujours et passe au format actuel",
		int(S.resume_fichier(s).get("version_format", 0)) == P.VERSION_FORMAT and S.resume_fichier(s).get("zone", "") == "ancienne")

	# --- S-7 : le menu ne relit pas les fichiers à chaque affichage ---
	_vider()
	S._resumes.clear()
	_ecrire(s, {"version_format": 5, "date": "2026-12-04T12:00:00", "zone": "premiere", "numero_ecriture": 3})
	var r1: Dictionary = S.resume_fichier(s)
	var r2: Dictionary = S.resume_fichier(s)
	verifier("S-7 : deux affichages du menu, une seule lecture (même résumé gardé)", is_same(r1, r2) and r1.zone == "premiere")
	OS.delay_msec(1100)  # la date de modification se compte en secondes
	_ecrire(s, {"version_format": 5, "date": "2026-12-04T12:00:10", "zone": "seconde_partie", "numero_ecriture": 4})
	verifier("S-7 : un fichier changé est relu", str(S.resume_fichier(s).get("zone", "")) == "seconde_partie")
	_ecrire(s + ".1", {"version_format": 5, "date": "2026-12-04T12:00:20", "zone": "copie", "numero_ecriture": 9})
	verifier("S-7 : une copie de secours ajoutée est vue", str(S.resume_fichier(s).get("zone", "")) == "copie")
	S.ecrire_sauvegarde(s, JSON.stringify({"version_format": 5, "date": "2026-12-04T12:01:00", "zone": "ecrite", "numero_ecriture": 20}))
	verifier("S-7 : un fichier réécrit par le jeu est relu", str(S.resume_fichier(s).get("zone", "")) == "ecrite")
	_vider()
	verifier("S-7 : emplacement vidé : résumé vide", S.resume_fichier(s).is_empty())
	verifier("S-7 : la lecture pour le menu n'écrit pas la reprise au journal (seul le chargement le fait)",
		src_s.contains("var d = lire(chemin, false)") and src_s.contains("if noter and meilleur != null and source != chemin:"))
	verifier("S-7 : chaque sauvegarde lancée oublie le résumé gardé, et le menu attend la fin d'une écriture en cours",
		src_s.contains("_resumes.erase(cible)  # S-7") and src_s.contains("static func resume_fichier(chemin: String) -> Dictionary:\n\tattendre_ecritures()"))

	# --- S-8 : texte du menu Charger ---
	verifier("S-8 : le menu ne promet plus « combat et dialogue important »",
		not src_menu.contains("combat et dialogue important") and src_menu.contains("toutes les 10 secondes pendant que tu marches"))
	var base := FileAccess.get_file_as_string("res://scripts/monde/zone_base.gd")
	verifier("S-8 : … et c'est bien ce que fait le jeu (10 s, en entrant, en quittant)",
		base.contains("minuterie.wait_time = 10.0") and base.contains("NOTIFICATION_WM_CLOSE_REQUEST"))

	_vider()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DOSSIER))
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
