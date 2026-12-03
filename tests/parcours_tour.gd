## Parcours automatisé de la tour (outil P-10, essai E-1) : joue la tour de l'étage 1 à l'écran de fin dans le vrai
## jeu, avec fenêtre (il faut le vrai rendu pour les captures).
## Lancer : godot --path . -s tests/parcours_tour.gd -- <dossier de sortie>
## Variables (facultatives) :
##   PARCOURS_ETAGES=1,2      seulement ces étages (défaut : 1 à 7, puis l'écran de fin) ;
##   PARCOURS_COMBATS=0       ne joue aucun combat (visite seule) ;
##   PARCOURS_DRAPEAUX=sort_ainee=absorbe,sorin_sauve=true   choix de l'histoire (sinon : les 7 gardiens « libere ») ;
##   PARCOURS_MINUTES=60      arrêt total au-delà (défaut 60) ;
##   PARCOURS_IMPREVU=loups   essai de l'outil : ce groupe engage le héros juste après la 1re victoire,
##                            comme une bête sauvage ; le parcours doit le jouer (« Combat imprévu ») et reprendre.
## Les combats que le jeu lance de lui-même (bête ou ronde qui engage le héros) sont joués en automatique,
## notés « Combat imprévu », puis le parcours reprend.
## Sortie dans <dossier> : une capture par tronçon (etageN_<tronçon>.png), une par combat (combat_<groupe>.png),
## fin_tour.png, et journal.txt (étape, durée, résultat, musique, puis les ERROR et SCRIPT ERROR de CE processus,
## captés par un Logger : l'erreur d'un autre Godot lancé en même temps ne compte plus).
## Vsync coupée en mémoire et 60 images par seconde au plus : le parcours tourne à la même vitesse, PC
## verrouillé ou non (options.json n'est jamais écrit).
## Garde-fous : 60 s par chargement, 90 s par combat, PARCOURS_MINUTES au total. Une défaite est notée,
## le combat est rejoué une fois, puis le mode dieu est activé pour la suite (noté).
## Partie neuve en mémoire seulement : sans_sauvegarde, emplacement 9 ; le combat automatique est forcé
## dans l'arène (jamais écrit dans options.json) ; les succès ne sont pas écrits (sans_sauvegarde).
## Code de sortie : 0 si tout est passé (aucun blocage, aucune SCRIPT ERROR, écran de fin affiché quand l'étage 7
## est joué), sinon 1.
extends SceneTree

## Le journal de CE processus (messages et erreurs), capté au fil de l'eau. Avant, le bilan relisait
## user://logs/godot.log, que partagent tous les Godot lancés sur le PC : l'erreur d'un autre outil lancé
## en même temps faisait conclure « ÉCHEC » au parcours (vu le 02/12). Les avertissements ne comptent pas.
class JournalDuProcessus extends Logger:
	var lignes: PackedStringArray = []
	var verrou := Mutex.new()

	func _log_message(message: String, _error: bool) -> void:
		verrou.lock()
		lignes.append(message.strip_edges())
		verrou.unlock()

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtrace: Array) -> void:
		if error_type == Logger.ERROR_TYPE_WARNING:
			return
		var texte := rationale if rationale != "" else code
		verrou.lock()
		lignes.append(("SCRIPT ERROR: " if error_type == Logger.ERROR_TYPE_SCRIPT else "ERROR: ") + texte.strip_edges())
		verrou.unlock()

	func copie() -> PackedStringArray:
		verrou.lock()
		var c := lignes.duplicate()
		verrou.unlock()
		return c

var journal_log := JournalDuProcessus.new()

const GARDIENS := ["mere_racine", "ondoire", "le_mur", "molosse_de_braise", "haute_aile", "coeur_orage", "ainee"]
const FIN_TOUR := "res://scenes/menu/fin_tour.tscn"
# Combats du chemin principal par étage : [groupe, niveau héros, niveau créature] (repris de
# tests/simulateur_equilibrage.gd › CHEMIN, sans chasses, réactions de l'Empire ni Tour réveillée).
const COMBATS := {
	1: [["renard_sauvage", 1, 1], ["sangliers_sauvages", 2, 2], ["patrouille_imperiale", 2, 2], ["garde_poste", 3, 3],
		["sergent_dabrel", 4, 4], ["montee_palier_1", 4, 4], ["montee_palier_2", 5, 5], ["montee_palier_3", 5, 5], ["mere_racine", 6, 6]],
	2: [["eclaireurs_bassins", 7, 7], ["camp_ecluse", 8, 8], ["eveille_rives", 8, 8], ["assaut_mareuil", 9, 9], ["ondoire", 10, 10]],
	3: [["garnison_carreau", 11, 11], ["eveille_carreau", 11, 11], ["ronde_galeries", 11, 11], ["contremaitre_varn", 12, 12],
		["eveille_galeries", 12, 12], ["revolte_caves", 12, 12], ["sorin", 13, 13], ["le_mur", 13, 13]],
	4: [["patrouille_forges", 14, 14], ["eveille_forges", 14, 14], ["garde_coulees", 14, 14], ["capitaine_coulees", 15, 15],
		["eveille_coulees", 15, 15], ["fosse_manche_1", 15, 15], ["fosse_sorin", 15, 15], ["fosse_finale", 16, 16], ["fosse_molosse", 16, 16]],
	5: [["matelots_quai", 17, 17], ["barge_hald", 17, 17], ["eveille_veilleurs", 17, 17], ["archivistes", 18, 18],
		["eveille_archive", 18, 18], ["haute_aile", 19, 19]],
	6: [["gardes_passerelles", 20, 20], ["automates", 20, 20], ["eveille_station", 21, 21], ["garnison_pompes", 21, 21], ["coeur_orage", 22, 22]],
	7: [["gardes_faite", 23, 23], ["dompteurs_faite", 23, 23], ["eveille_faite", 23, 23], ["garnison_qg", 24, 24], ["ainee", 24, 24],
		["faite_sorin", 24, 24], ["legate_morne", 25, 25]],
}
const HEROS := "kael"
const BETE := "renard_roux"
const SECONDAIRES := ["rempart", "guerisseur"]

var P
var V
var Cr
var E
var S
var sortie := "user://parcours/"
var journal: FileAccess
var debut := 0
var limite_ms := 3600000
var bloquages := 0
var defaites := 0
var mode_dieu := false
var fin_affichee := false
var resume: Array = []
var imprevu_a_lancer := ""


func _initialize() -> void:
	OS.add_logger(journal_log)
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	journal = FileAccess.open(sortie + "journal.txt", FileAccess.WRITE)
	root.size = Vector2i(1280, 720)
	debut = Time.get_ticks_msec()
	if OS.get_environment("PARCOURS_MINUTES") != "":
		limite_ms = int(OS.get_environment("PARCOURS_MINUTES")) * 60000
	imprevu_a_lancer = OS.get_environment("PARCOURS_IMPREVU")
	P = load("res://scripts/systeme/partie.gd")
	V = load("res://scripts/systeme/voies.gd")
	Cr = load("res://scripts/creatures/creature.gd")
	E = load("res://scripts/monde/etages.gd")
	S = load("res://scripts/systeme/sons.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	P.mode_solo = "seul"
	P.equipe = [HEROS]
	P.drapeaux["pacte_fait"] = true
	for kv in OS.get_environment("PARCOURS_DRAPEAUX").split(",", false):
		var k := kv.get_slice("=", 0)
		var v := kv.get_slice("=", 1)
		P.drapeaux[k] = true if v == "true" else v
	_ecrire("Parcours de la tour : %s, équipe %s + %s, dossier %s" % [Time.get_datetime_string_from_system(), HEROS, BETE, sortie])
	_derouler.call_deferred()


func _ecrire(t: String) -> void:
	var l := "[%6.1f s] %s" % [(Time.get_ticks_msec() - debut) / 1000.0, t]
	print("PARCOURS " + l)
	journal.store_line(l)
	journal.flush()


func _hors_temps() -> bool:
	return Time.get_ticks_msec() - debut > limite_ms


func _capture(nom: String) -> void:
	await process_frame
	await process_frame
	await process_frame
	# Sans fenêtre (--headless, P-17 : chronométrer sans la carte graphique), pas d'image à prendre.
	if DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(sortie + nom + ".png")


## Attend que la scène courante soit « chemin » et prête (héros présent pour un étage). false au-delà de 60 s.
func _attendre_scene(chemin: String, heros := true) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		await process_frame
		# Le jeu réapplique ses options (dont la vsync) au chargement : on la recoupe.
		_sans_vsync()
		var sc = current_scene
		if sc and sc.scene_file_path == chemin and (not heros or sc.get("heros") != null):
			await create_timer(1.0).timeout
			return true
	return false


func _niveau(niv_h: int, niv_c: int) -> void:
	var e = V.etat(HEROS)
	e.niveau = niv_h
	e.secondaires = SECONDAIRES.duplicate()
	var paliers := [[4, "broigne", ""], [5, "", "anneau_seve"], [7, "veste_ecailles", "anneau_maree"], [11, "cuir_cave", "anneau_geode"],
		[14, "tablier_forgeron", "anneau_braise"], [17, "veste_marin", "anneau_plume"], [20, "combinaison_isolee", "anneau_bobine"],
		[23, "veste_faitiere", "anneau_aube"]]
	for p in paliers:
		if niv_h >= p[0]:
			if p[1] != "":
				e.equipement["corps"] = p[1]
			if p[2] != "":
				e.equipement["accessoire_1"] = p[2]
	var cr = Cr.nouvelle(BETE)
	for k in niv_c - 1:
		Cr.monter_niveau(cr)
	P.etat_heros(HEROS).creature = cr
	P.inventaire["baume"] = 3
	P.pv_manquants = {}


## Session Windows verrouillée ou fenêtre en arrière-plan : la vsync s'y cale sur un affichage endormi
## (environ 7 images par seconde, mesuré sur le PC le 30/11), et les combats ×4 dépassent leurs 90 s.
## On coupe la vsync et on plafonne à 60 images par seconde, EN MÉMOIRE seulement (options.json n'est
## jamais écrit). Rappelé à chaque image des attentes et des combats : le jeu réapplique ses options
## (Outils → Options.appliquer) au chargement, ce qui remettait la vsync (mesuré au parcours du 30/11).
func _sans_vsync() -> void:
	if DisplayServer.get_name() != "headless" and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 60


func _derouler() -> void:
	_sans_vsync()
	_ecrire("Vsync coupée en mémoire, 60 images par seconde au plus (fenêtre au premier plan : %s)" % str(DisplayServer.window_is_focused()))
	var etages := [1, 2, 3, 4, 5, 6, 7]
	if OS.get_environment("PARCOURS_ETAGES") != "":
		etages = Array(OS.get_environment("PARCOURS_ETAGES").split(",", false)).map(func(x): return int(x))
	var combats_actifs := OS.get_environment("PARCOURS_COMBATS") != "0"
	for n in etages:
		if _hors_temps():
			_ecrire("ARRÊT : durée maximale dépassée avant l'étage %d" % n)
			bloquages += 1
			break
		P.drapeaux["vu_etage_%d" % n] = true
		_sans_vsync()
		var scene := "res://scenes/etages/etage_%d.tscn" % n
		var t0 := Time.get_ticks_msec()
		P.a_une_position = false
		P.aller(self, scene, "")
		if not await _attendre_scene(scene):
			_ecrire("BLOCAGE : étage %d non chargé en 60 s" % n)
			bloquages += 1
			continue
		_ecrire("Étage %d chargé en %.1f s, musique « %s »" % [n, (Time.get_ticks_msec() - t0) / 1000.0, S.musique_actuelle()])
		await _visiter(n, scene)
		if combats_actifs:
			for c in COMBATS.get(n, []):
				if _hors_temps():
					_ecrire("ARRÊT : durée maximale dépassée pendant l'étage %d" % n)
					bloquages += 1
					break
				await _combat(n, scene, c)
			await _imprevus(n, scene)
	if not _hors_temps() and fin_attendue(OS.get_environment("PARCOURS_ETAGES")):
		await _fin()
	_conclure()


## Chaque tronçon d'etages.json : téléportation à son origine, attente du chargement, capture, musique.
func _visiter(n: int, scene: String) -> void:
	# Pendant la visite, toucher un ennemi de la carte ne lance pas de combat : le héros est posé au
	# centre de chaque tronçon, parfois sur la ronde d'une patrouille (Poste impérial) ou d'une bête.
	# Les combats du chemin sont joués à part, par _combat.
	P.sans_rencontres = true
	await _visiter_troncons(n, scene)
	P.sans_rencontres = false


func _visiter_troncons(n: int, scene: String) -> void:
	for t in E.troncons("etage_%d" % n):
		var sc = current_scene
		if sc == null or sc.scene_file_path != scene or sc.get("heros") == null:
			_ecrire("BLOCAGE : étage %d perdu pendant la visite" % n)
			bloquages += 1
			return
		var t0 := Time.get_ticks_msec()
		sc.heros.global_position = t.origine + Vector3(0, 1, 0)
		var charge := false
		while Time.get_ticks_msec() - t0 < 60000:
			await process_frame
			if str(sc.get("troncon_actuel")) == str(t.id):
				charge = true
				break
		if not charge:
			_ecrire("BLOCAGE : tronçon %s (étage %d) non atteint en 60 s" % [t.id, n])
			bloquages += 1
			continue
		# P-34 : le centre du tronçon (où le héros est posé pour le charger) n'est pas une arrivée ; à l'Archive
		# (étage 5) il tombe dans la couronne de colonnes blanches des ruines. On le pose au point d'arrivée
		# « depart » du tronçon, là où le jeu fait vraiment arriver le joueur, avant la capture.
		var tn: Node = sc.find_child("Troncon_%s" % t.id, true, false)
		if tn and tn is Node3D and tn.get("points_arrivee") is Dictionary:
			sc.heros.global_position = (tn as Node3D).to_global((tn.points_arrivee as Dictionary).get("depart", Vector3(0, 1, 0)))
		await create_timer(2.5).timeout
		await _capture("etage%d_%s" % [n, t.id])
		_ecrire("Étage %d, tronçon %-14s chargé en %4.1f s, musique « %s », capture etage%d_%s.png" % [
			n, t.id, (Time.get_ticks_msec() - t0) / 1000.0, S.musique_actuelle(), n, t.id])


func _combat(n: int, scene: String, c: Array) -> void:
	var groupe: String = c[0]
	# Une bête ou une ronde a pu engager le héros depuis le dernier combat : on la joue d'abord.
	await _imprevus(n, scene)
	for essai in [1, 2, 3]:
		_niveau(c[1], c[2])
		var sc = current_scene
		var pos: Vector3 = sc.heros.global_position if sc and sc.get("heros") else Vector3.ZERO
		var t0 := Time.get_ticks_msec()
		P.lancer_combat(self, scene, pos, "parcours_" + groupe, groupe)
		if not await _attendre_scene(P.ARENE, false):
			_ecrire("BLOCAGE : arène de %s non ouverte en 60 s" % groupe)
			bloquages += 1
			return
		var arene = current_scene
		var r := await _jouer_arene(arene, t0, "combat_%s" % groupe)
		if not r.fini:
			_ecrire("BLOCAGE : combat %s non fini en 90 s (étage %d, essai %d, %d actions) : %s" % [
				groupe, n, essai, r.tours, r.etat])
			_ecrire("  40 dernières actions : %s" % r.dernieres)
			bloquages += 1
			P.terminer_combat(self, true)
			await _attendre_scene(scene)
			resume.append("%s : BLOQUÉ (90 s)" % groupe)
			return
		var gagne: bool = r.gagne
		_ecrire("Combat %-20s étage %d niv %d/%d essai %d : %s en %.1f s (%d actions), musique « %s »%s" % [
			groupe, n, c[1], c[2], essai, "VICTOIRE" if gagne else "DÉFAITE", r.duree, r.tours, r.musique,
			" [mode dieu]" if mode_dieu else ""])
		if not await _rendre_la_main(gagne, scene, groupe):
			return
		if gagne:
			resume.append("%s : victoire%s%s" % [groupe, " (au 2e essai)" if essai == 2 else "", " (mode dieu)" if essai == 3 else ""])
			if groupe in GARDIENS and not P.drapeaux.has("sort_" + groupe):
				P.drapeaux["sort_" + groupe] = "libere"
			if imprevu_a_lancer != "" and current_scene and current_scene.get("heros"):
				# Essai de l'outil : une « bête » engage le héros dès son retour (PARCOURS_IMPREVU).
				var g := imprevu_a_lancer
				imprevu_a_lancer = ""
				_ecrire("Essai : le groupe %s engage le héros juste après %s" % [g, groupe])
				P.lancer_combat(self, scene, current_scene.heros.global_position, "essai_imprevu", g)
			return
		defaites += 1
		if not await _revenir_etage(n, scene):
			return
		if essai == 2:
			mode_dieu = true
			P.dieu = true
			_ecrire("  Deux défaites contre %s : MODE DIEU activé pour la suite du parcours" % groupe)
	resume.append("%s : défaites répétées, même en mode dieu" % groupe)


## Joue une arène ouverte en combat automatique, vitesse ×4, 90 s au plus, avec une capture à 4 s.
## Rend {fini, gagne, duree, tours, musique, etat, dernieres}.
func _jouer_arene(arene, t0: int, capture: String) -> Dictionary:
	var musique := ""
	var capture_faite := false
	var dernier = null
	# Vitesse ×4 du jeu (touche V), en mémoire seulement : l'arène remet ×1 en sortant.
	Engine.time_scale = 4.0
	while is_instance_valid(arene) and not arene._fini and Time.get_ticks_msec() - t0 < 90000:
		# Combat automatique forcé en mémoire (comme la touche O, mais sans écrire options.json) :
		# si un héros attend déjà au menu, on lui fait jouer l'action automatique, une fois.
		if not arene._auto:
			arene._auto = true
		# L'arène remet sa vitesse (lue dans les options) après chaque ralenti : on remet ×4.
		if Engine.time_scale == 1.0:
			Engine.time_scale = 4.0
		_sans_vsync()
		if arene._c_au_menu != null and arene._c_au_menu != dernier:
			dernier = arene._c_au_menu
			arene.soumettre_action(arene._action_auto(dernier))
		await process_frame
		if musique == "" and Time.get_ticks_msec() - t0 > 2500:
			musique = S.musique_actuelle()
		if not capture_faite and Time.get_ticks_msec() - t0 > 4000:
			capture_faite = true
			await _capture(capture)
	var r := {"fini": is_instance_valid(arene) and arene._fini, "gagne": false, "duree": (Time.get_ticks_msec() - t0) / 1000.0,
		"tours": 0, "musique": musique, "etat": "", "dernieres": ""}
	if not is_instance_valid(arene):
		return r
	r.tours = arene.historique.size()
	r.gagne = arene.combattants.filter(func(x): return x.camp == "ennemis" and x.vivant()).is_empty()
	r.etat = ", ".join(arene.combattants.map(func(x): return "%s %d/%d" % [x.nom, x.pv, x.pv_max]))
	# Ce que chacun a joué dans les 40 dernières actions (pour voir une boucle).
	var compte := {}
	for a in arene.historique.slice(-40):
		var i: int = int(a.get("acteur", -1))
		var qui: String = arene.combattants[i].nom if i >= 0 and i < arene.combattants.size() else "?"
		var cle := "%s · %s" % [qui, str(a.get("competence", "?"))]
		compte[cle] = int(compte.get(cle, 0)) + 1
	r.dernieres = ", ".join(compte.keys().map(func(k): return "%s ×%d" % [k, compte[k]]))
	return r


## Après un combat fini : l'arène montre le bilan (expérience, choix) et attend le joueur. On laisse 6 s
## au bilan (pour voir s'il se ferme seul), puis on rend la main comme le ferait l'arène
## (Partie.terminer_combat). false si le retour (étage ou refuge) n'a pas lieu en 60 s.
func _rendre_la_main(gagne: bool, scene: String, groupe: String) -> bool:
	var retour: String = scene if gagne else P.REFUGE
	# Le refuge (Souchebrune) est un tronçon de l'étage 1 : c'est la scène de l'étage qui se charge.
	var tr_refuge: Dictionary = E.troncon_de_scene(retour)
	if not tr_refuge.is_empty():
		retour = tr_refuge.scene_etage
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 6000:
		await process_frame
		if current_scene and current_scene.scene_file_path != P.ARENE:
			break
	if current_scene and current_scene.scene_file_path == P.ARENE:
		P.terminer_combat(self, gagne)
	if not await _attendre_scene(retour):
		# Une bête a pu engager le héros dès son retour : l'arène s'est rouverte avant qu'on voie l'étage.
		if current_scene and current_scene.scene_file_path == P.ARENE:
			return true
		_ecrire("BLOCAGE : retour à %s non fait en 60 s après %s" % [retour, groupe])
		bloquages += 1
		return false
	return true


## Après une défaite (retour au refuge) : on revient à l'étage.
func _revenir_etage(n: int, scene: String) -> bool:
	P.a_une_position = false
	P.aller(self, scene, "")
	if not await _attendre_scene(scene):
		_ecrire("BLOCAGE : étage %d non rechargé après la défaite" % n)
		bloquages += 1
		return false
	return true


## Combats que le jeu lance lui-même hors du chemin prévu (une bête sauvage ou une ronde qui engage
## le héros) : joués en automatique comme les autres, notés « Combat imprévu », puis le parcours
## reprend sur l'étage. Au plus 3 à la suite (au-delà : blocage).
func _imprevus(n: int, scene: String) -> void:
	for k in 4:
		# Une rencontre se lance en fin d'image (Partie.lancer_combat) : on laisse passer quelques images,
		# et le temps qu'une scène en remplace une autre.
		for i in 5:
			await process_frame
		var t_attente := Time.get_ticks_msec()
		while current_scene == null and Time.get_ticks_msec() - t_attente < 10000:
			await process_frame
		if current_scene == null or current_scene.scene_file_path != P.ARENE:
			return
		if k == 3:
			_ecrire("BLOCAGE : plus de 3 combats imprévus à la suite (étage %d)" % n)
			bloquages += 1
			P.terminer_combat(self, true)
			await _attendre_scene(scene)
			return
		var groupe: String = str(P.combat_groupe)
		var t0 := Time.get_ticks_msec()
		await _attendre_scene(P.ARENE, false)
		var arene = current_scene
		_ecrire("Combat imprévu : groupe « %s » (ennemi %s), étage %d : une bête ou une ronde a engagé le héros" % [
			groupe, P.combat_ennemi, n])
		var r := await _jouer_arene(arene, t0, "imprevu_%s" % groupe)
		if not r.fini:
			_ecrire("BLOCAGE : combat imprévu %s non fini en 90 s (étage %d, %d actions) : %s" % [groupe, n, r.tours, r.etat])
			_ecrire("  40 dernières actions : %s" % r.dernieres)
			bloquages += 1
			P.terminer_combat(self, true)
			await _attendre_scene(scene)
			resume.append("imprévu %s : BLOQUÉ (90 s)" % groupe)
			continue
		_ecrire("Combat imprévu %-14s étage %d : %s en %.1f s (%d actions), musique « %s »" % [
			groupe, n, "VICTOIRE" if r.gagne else "DÉFAITE", r.duree, r.tours, r.musique])
		resume.append("imprévu %s : %s" % [groupe, "victoire" if r.gagne else "DÉFAITE"])
		if not await _rendre_la_main(r.gagne, scene, groupe):
			return
		if not r.gagne:
			defaites += 1
			if not await _revenir_etage(n, scene):
				return


func _fin() -> void:
	for g in GARDIENS:
		if not P.drapeaux.has("sort_" + g):
			P.drapeaux["sort_" + g] = "libere"
	P.drapeaux["porte_ouverte"] = true
	var t0 := Time.get_ticks_msec()
	change_scene_to_file(FIN_TOUR)
	if not await _attendre_scene(FIN_TOUR, false):
		_ecrire("BLOCAGE : écran de fin non affiché en 60 s")
		bloquages += 1
		return
	await create_timer(5.0).timeout
	await _capture("fin_tour")
	fin_affichee = true
	_ecrire("Écran de fin affiché en %.1f s, musique « %s », capture fin_tour.png" % [(Time.get_ticks_msec() - t0) / 1000.0, S.musique_actuelle()])


## L'écran de fin n'est attendu que si le parcours joue l'étage 7 (SUIVI P-100, audit AU-26 : un parcours
## limité à un étage concluait « ÉCHEC » faute d'écran de fin alors que tout était passé).
static func fin_attendue(etages_choisis: String) -> bool:
	return etages_choisis == "" or "7" in Array(etages_choisis.split(",", false)).map(func(x): return str(x).strip_edges())


static func resultat(nb_blocages: int, nb_scripts: int, fin_voulue: bool, fin_vue: bool) -> bool:
	return nb_blocages == 0 and nb_scripts == 0 and (fin_vue or not fin_voulue)


func _conclure() -> void:
	_ecrire("Combats : %d (défaites %d, mode dieu %s)" % [resume.size(), defaites, "oui" if mode_dieu else "non"])
	for r in resume:
		_ecrire("  " + r)
	var erreurs := 0
	var scripts := 0
	var apres_retour_force := 0
	# Après un BLOCAGE, le parcours ferme l'arène de force (Partie.terminer_combat) pendant qu'une action
	# est en cours : les erreurs qui suivent viennent de cette sortie forcée, impossible pour un joueur.
	# Elles sont listées à part et ne comptent pas dans le résultat (le blocage, lui, compte).
	var force := false
	if true:
		for l in journal_log.copie():
			if l.begins_with("PARCOURS"):
				if "BLOCAGE" in l:
					force = true
				elif not "dernières actions" in l:
					force = false
			elif l.begins_with("SCRIPT ERROR") or l.begins_with("ERROR"):
				if force:
					apres_retour_force += 1
					_ecrire("LOG (après retour forcé) " + l.strip_edges())
				elif l.begins_with("SCRIPT ERROR"):
					scripts += 1
					_ecrire("LOG " + l.strip_edges())
				else:
					erreurs += 1
					_ecrire("LOG " + l.strip_edges())
	if apres_retour_force > 0:
		_ecrire("%d erreur(s) juste après un retour forcé (non comptées)" % apres_retour_force)
	var fin_texte := "affiché" if fin_affichee else ("NON affiché" if fin_attendue(OS.get_environment("PARCOURS_ETAGES")) else "non demandé (étage 7 hors parcours)")
	_ecrire("Bilan : %d blocage(s), %d SCRIPT ERROR, %d ERROR, écran de fin %s, durée %.1f min" % [
		bloquages, scripts, erreurs, fin_texte, (Time.get_ticks_msec() - debut) / 60000.0])
	var ok := resultat(bloquages, scripts, fin_attendue(OS.get_environment("PARCOURS_ETAGES")), fin_affichee)
	_ecrire("RÉSULTAT : %s" % ("OK" if ok else "ÉCHEC"))
	quit(0 if ok else 1)
