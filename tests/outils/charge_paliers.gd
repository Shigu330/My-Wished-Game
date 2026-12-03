extends SceneTree
## Test de charge par paliers (03/12) : lance tests/outils/test_charge.gd EN FENÊTRE, un processus par palier (un
## plantage n'arrête pas la suite et se voit), du lieu le plus léger au pire cas réaliste, puis au-delà (×2, ×4, ×8
## modèles), et un combat à effectif maximal. Écrit <sortie>/charge.md (tableau) et charge.json.
## Lancer : godot --headless --path . -s res://tests/outils/charge_paliers.gd -- <sortie> [rapide]
##   « rapide » : seulement le pire lieu ×1 et le combat ×1 (contrôle après un lot de modèles).
##   « reprendre » : garde les paliers déjà mesurés dans <sortie> (leur .json) et ne rejoue que les autres.
## Combat : groupe du sergent Dabrel (4 ennemis à la fois, soldats Meshy et loup) contre l'équipe complète et ses
## 4 créatures, soit 12 combattants. Les groupes à 6 (Fosse sans fond) n'envoient qu'un ennemi par manche.
## Paliers choisis d'après tests/outils/recensement_charge.gd (lieux triés par modèles Meshy et personnages). Le Bois et les
## Bobines (nature semée dense, gravats et piliers) mesurent les paliers de détail (donnees/meshy.json › paliers).
## Carte graphique : ne pas lancer pendant une génération de l'Atelier IA ni pendant que jonathan joue.
## Chaque palier : Partie.sans_sauvegarde, emplacement 9 ; rien n'est écrit dans la sauvegarde ni options.json.

const DELAI := 240.0  # secondes au plus par palier ; au-delà, le palier est compté « bloqué » et arrêté

## [nom, étage, tronçon, multiplicateur, groupe ennemi (combat) ou ""]
const PALIERS := [
	["leger", "etage_6", "coeur", 1, ""],
	["moyen", "etage_1", "poste", 1, ""],
	["hameau", "etage_1", "hameau", 1, ""],
	["bois", "etage_1", "bois", 1, ""],
	["bobines", "etage_6", "bobines", 1, ""],
	["pire_lieu", "etage_7", "enclos", 1, ""],
	["combat_max", "etage_1", "poste", 1, "sergent_dabrel"],
	["pire_lieu_x2", "etage_7", "enclos", 2, ""],
	["combat_max_x2", "etage_1", "poste", 2, "sergent_dabrel"],
	["pire_lieu_x4", "etage_7", "enclos", 4, ""],
	["combat_max_x4", "etage_1", "poste", 4, "sergent_dabrel"],
	["pire_lieu_x8", "etage_7", "enclos", 8, ""],
]
const RAPIDES := ["pire_lieu", "bois", "combat_max"]

var sortie := ""
var resultats: Array = []
var reprendre := false


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	sortie = (a[0] if a.size() > 0 else OS.get_user_data_dir() + "/charge").trim_suffix("/").trim_suffix("\\") + "/"
	var rapide := a.has("rapide")
	reprendre = a.has("reprendre")
	DirAccess.make_dir_recursive_absolute(sortie)
	_derouler.call_deferred(rapide)


func _derouler(rapide: bool) -> void:
	var projet := ProjectSettings.globalize_path("res://")
	for p in PALIERS:
		if rapide and not RAPIDES.has(p[0]):
			continue
		var json := sortie + str(p[0]) + ".json"
		if reprendre and FileAccess.file_exists(json):
			var deja = JSON.parse_string(FileAccess.get_file_as_string(json))
			if deja is Dictionary:
				deja.etat = "OK"
				resultats.append(deja)
				print("PALIER %-14s repris" % p[0])
				continue
		if FileAccess.file_exists(json):
			DirAccess.remove_absolute(json)
		var args := ["--path", projet, "-s", "res://tests/outils/test_charge.gd", "--", sortie, p[0], p[1], p[2], str(p[3])]
		if str(p[4]) != "":
			args.append(p[4])
		var t0 := Time.get_ticks_msec()
		var pid := OS.create_process(OS.get_executable_path(), args)
		var etat := "OK"
		while OS.is_process_running(pid):
			await create_timer(0.5).timeout
			if (Time.get_ticks_msec() - t0) / 1000.0 > DELAI:
				OS.kill(pid)
				etat = "bloqué (arrêté après %d s)" % int(DELAI)
				break
		var code := OS.get_process_exit_code(pid)
		var r := {"nom": p[0], "etage": p[1], "troncon": p[2], "multiplicateur": p[3], "combat": p[4]}
		if FileAccess.file_exists(json):
			var lu = JSON.parse_string(FileAccess.get_file_as_string(json))
			if lu is Dictionary:
				r = lu
		elif etat == "OK":
			etat = "plantage (code %d, aucun résultat)" % code
		r.etat = etat
		resultats.append(r)
		print("PALIER %-14s %s" % [p[0], etat])
	_tableau()
	quit(0)


func _tableau() -> void:
	var l: PackedStringArray = []
	l.append("| Palier | Lieu | Modèles (copies) | Chargement | Images/s moyenne | Pire 1 % | Pire image | Mémoire vidéo | Mémoire vive (pic) | Triangles dessinés | État |")
	l.append("|---|---|---|---|---|---|---|---|---|---|---|")
	for r in resultats:
		var lieu := "%s/%s%s" % [r.etage, r.troncon, (" combat " + str(r.combat)) if str(r.get("combat", "")) != "" else ""]
		if not r.has("ips_moyenne"):
			l.append("| %s ×%d | %s | – | – | – | – | – | – | – | – | %s |" % [r.nom, int(r.multiplicateur), lieu, r.etat])
			continue
		l.append("| %s ×%d | %s | %d (+%d) | %.1f s | %.0f | %.0f | %.0f ms | %.0f Mo | %.0f Mo (%.0f) | %.0f | %s |" % [
			r.nom, int(r.multiplicateur), lieu, int(r.modeles_origine), int(r.copies), float(r.chargement_ms) / 1000.0,
			float(r.ips_moyenne), float(r.ips_pire_1pc), float(r.pire_image_ms), float(r.vram_mo), float(r.ram_mo),
			float(r.ram_pic_mo), float(r.get("triangles_dessines", 0)), r.etat])
	var carte := ""
	for r in resultats:
		if r.has("carte"):
			carte = str(r.carte)
			break
	var texte := "# Test de charge (%s)\n\nCarte : %s. Synchronisation verticale coupée : images/s = ce que la machine peut.\n\n%s\n" % [
		Time.get_datetime_string_from_system(), carte, "\n".join(l)]
	var f := FileAccess.open(sortie + "charge.md", FileAccess.WRITE)
	f.store_string(texte)
	f.close()
	f = FileAccess.open(sortie + "charge.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(resultats, "\t"))
	f.close()
	print(texte)
