extends SceneTree
## Essais E-28 (combat) et E-29 (gardiens), joués par l'IA dans le vrai jeu (fenêtre 1280×720).
## Lancer (fenêtre) : godot --path . -s tests/essai_e28_e29.gd -- <dossier> <groupe> <niveau> <étage> <jeu>
##   <jeu> : « e28 » (attaque au tour 1, R au tour 2, sort au tour 3, puis action automatique),
##           « regle » (l'équipe joue la règle du gardien), « naif » (attaque de base sur le gardien).
## Équipe complète Aren, Kael, Lys, Sena et leurs créatures, au niveau donné. Vitesse ×4 en mémoire.
## Écrit <groupe>_<jeu>.txt (déroulé, journal du combat, bilan) et des captures dans le dossier, puis quitte.
## Partie de test en mémoire : Partie.sans_sauvegarde, emplacement 9 ; options en mémoire (jamais écrites).
## Mesures répétées sans fenêtre : --headless, ESSAI_VITESSE=12, ESSAI_SUFFIXE=_1 (pas de captures).

var P
var sortie := "user://essais/"
var groupe := "sangliers_sauvages"
var niveau := 2
var etage := 1
var jeu := "e28"
var f: FileAccess
var t0 := 0
var arene = null
var dernier = null
var dernier_tour := -1
var repete := false
var captures := {}
var pv_vus := {}
var notes: PackedStringArray = []
var fini := false
var vitesse := 4.0
var perdu := false
var derniers_tours := 0
var phase_vue := -1
var journal: PackedStringArray = []
var _precedent: PackedStringArray = []
var actions_de := {}
var t_action := 0


## L'arène ne garde que 5 lignes de journal : on recolle les nouvelles à chaque image.
func _suivre_journal() -> void:
	var cur: PackedStringArray = arene._lignes_journal
	if cur == _precedent:
		return
	var k := mini(_precedent.size(), cur.size())
	while k > 0:
		if _precedent.slice(_precedent.size() - k) == cur.slice(0, k):
			break
		k -= 1
	for i in range(k, cur.size()):
		journal.append(cur[i])
	_precedent = cur.duplicate()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 4:
		groupe = args[1]
		niveau = int(args[2])
		etage = int(args[3])
		jeu = args[4]
	DirAccess.make_dir_recursive_absolute(sortie)
	# ESSAI_SUFFIXE : plusieurs essais du même combat en parallèle (mesures, sans fenêtre) ; ESSAI_VITESSE : vitesse du jeu.
	f = FileAccess.open(sortie + "%s_%s%s.txt" % [groupe, jeu, OS.get_environment("ESSAI_SUFFIXE")], FileAccess.WRITE)
	if OS.get_environment("ESSAI_VITESSE") != "":
		vitesse = float(OS.get_environment("ESSAI_VITESSE"))
	root.size = Vector2i(1280, 720)
	var O = load("res://scripts/systeme/options.gd")
	O.sans_ecriture = true
	O._lu = true
	O._valeurs = O.DEFAUTS.duplicate(true)
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/combat/elements.gd").charger()
	P.reinitialiser()
	P.sans_sauvegarde = true
	P.emplacement = 9
	P.mode_solo = "recrutement"
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	var V = load("res://scripts/systeme/voies.gd")
	var Creature = load("res://scripts/creatures/creature.gd")
	var betes := {"aren": "renard_roux", "kael": "ours_brun", "lys": "rainette", "sena": "chouette_effraie"}
	for h in betes:
		V.etat(h).niveau = niveau
		var cr: Dictionary = Creature.nouvelle(betes[h])
		for i in niveau - 1:
			Creature.monter_niveau(cr)
		P.etat_heros(h).creature = cr
	P.inventaire["baume"] = 3
	_ecrire("Essai %s : groupe %s, niveau %d, étage %d, équipe Aren, Kael, Lys, Sena + créatures (%s)" % [jeu, groupe, niveau, etage, Time.get_datetime_string_from_system()])
	t0 = Time.get_ticks_msec()
	P.lancer_combat(self, "res://scenes/etages/etage_%d.tscn" % etage, Vector3.ZERO, "essai_" + groupe, groupe)


func _ecrire(t: String) -> void:
	var l := "[%5.1f s] %s" % [(Time.get_ticks_msec() - t0) / 1000.0, t]
	print("ESSAI " + l)
	f.store_line(l)
	f.flush()


func _capture(nom: String) -> void:
	if captures.has(nom):
		return
	captures[nom] = true
	# Sans fenêtre (--headless, mesures répétées), pas d'image à prendre.
	if DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(sortie + "%s_%s_%s.png" % [groupe, jeu, nom])
	_ecrire("CAPTURE %s_%s_%s.png" % [groupe, jeu, nom])


## Capture différée de quelques images (le geste ou l'annonce a le temps de paraître).
func _capture_plus_tard(nom: String, images: int) -> void:
	if captures.has(nom) or captures.has("_" + nom):
		return
	captures["_" + nom] = true
	for i in images:
		await process_frame
	_capture(nom)


func _gardien():
	if arene == null:
		return null
	for c in arene.combattants:
		if not c.gardien.is_empty():
			return c
	return null


func _ennemis() -> Array:
	return arene.combattants.filter(func(x): return x.camp == "ennemis" and x.vivant())


## Meilleure action de dégâts (dégâts moyens × chance de toucher), parmi « ids », sur les cibles « cibles » (vide = toutes).
func _meilleur_coup(c, ids: Array, cibles: Array, nature := "") -> Dictionary:
	var meilleur := {}
	var score_max := -1.0
	for id in ids:
		if not arene.COMPETENCES.has(id) or arene._silence_bloque(c, id):
			continue
		var comp: Dictionary = arene._comp_de(c, str(id))
		if str(comp.get("type", "")) != "degats" or (nature != "" and str(comp.get("nature", "physique")) != nature):
			continue
		for x in arene._cibles_valides(c, comp, "ennemis"):
			if not cibles.is_empty() and not x in cibles:
				continue
			var r: Dictionary = load("res://scripts/combat/regles.gd").prevoir(c, x, comp)
			if r.get("nourrit", false):
				continue
			var score := float(r.get("moyenne", r.min)) * float(r.touche) / 100.0 * (float(_ennemis().size()) if comp.get("zone", false) else 1.0)
			if score > score_max:
				score_max = score
				meilleur = arene._action(c, str(id), x)
	return meilleur


## Soutien du Moral (Apaiser, Ralliement, Inspiration) sur l'allié au Moral le plus bas, s'il est entamé.
func _soutien_moral(c) -> Dictionary:
	var bas = null
	for x in arene.combattants:
		if x.camp == "heros" and x.vivant() and x.etat_moral() != "normal" and (bas == null or x.moral < bas.moral):
			bas = x
	if bas == null:
		return {}
	for id in ["ralliement", "apaiser", "inspiration"]:
		if id in c.competences and not arene._silence_bloque(c, id):
			var comp: Dictionary = arene._comp_de(c, id)
			if bas in arene._cibles_valides(c, comp, "heros") or comp.get("zone", false):
				var cible = bas if not comp.get("zone", false) else bas
				return arene._action(c, id, cible)
	return {}


func _choisir(c) -> Dictionary:
	var tour: int = int(actions_de.get(c, 0))
	var heros_vrai: bool = not c.creature
	var g = _gardien()
	match jeu:
		"e28":
			if heros_vrai and tour == 1:
				var a := _meilleur_coup(c, c.competences, [], "physique")
				if not a.is_empty():
					return a
			if heros_vrai and tour == 3:
				var s := _meilleur_coup(c, c.competences, [], "magique")
				if not s.is_empty():
					return s
		"naif":
			if g != null and g.vivant():
				var cibles := [g]
				# Naïf : l'attaque de base si le combattant l'a, sinon sa première compétence de dégâts, toujours sur le gardien.
				if "attaque" in c.competences:
					var comp: Dictionary = arene._comp_de(c, "attaque")
					if g in arene._cibles_valides(c, comp, "ennemis"):
						return arene._action(c, "attaque", g)
				var premiere: Array = c.competences.filter(func(x): return str(arene.COMPETENCES.get(x, {}).get("type", "")) == "degats").slice(0, 1)
				var a2 := _meilleur_coup(c, premiere, cibles)
				if not a2.is_empty():
					return a2
		"regle":
			if heros_vrai:
				var m := _soutien_moral(c)
				if not m.is_empty() and groupe.begins_with("ainee"):
					return m
			if g != null:
				var id_g := str(g.id)
				# Molosse libéré (P-151) : il vise la rangée arrière ; on y met le plus solide (le plus de PV max) et on
				# avance les fragiles, une fois chacun (l'action coûte le tour).
				if id_g.contains("molosse") and g.phase >= 1 and arene.COMPETENCES.has("changer_rangee") and not notes.has("formation_%d" % c.get_instance_id()):
					var equipe: Array = arene.combattants.filter(func(x): return x.camp == "heros" and x.vivant())
					var solide = equipe[0]
					for x in equipe:
						if x.pv_max > solide.pv_max:
							solide = x
					var voulu := "arriere" if c == solide else "avant"
					if c.rangee != voulu:
						notes.append("formation_%d" % c.get_instance_id())
						_ecrire("Formation : %s passe en rangée %s" % [c.nom, voulu])
						return arene._action(c, "changer_rangee", c)
				# Cœur-d'Orage : les tuyaux d'abord.
				var tuyaux := _ennemis().filter(func(x): return x.invocation and str(x.nom).begins_with("Tuyau"))
				if not tuyaux.is_empty():
					var a3 := _meilleur_coup(c, c.competences, tuyaux)
					if not a3.is_empty():
						return a3
				# Ondoire : le saignement d'abord, s'il n'en a pas.
				if id_g.contains("ondoire") and "taillade_saignante" in c.competences and not g.effets.any(func(e): return e.get("saignement", false)):
					return arene._action(c, "taillade_saignante", g)
				# Haute-Aile : en Vol, on attend son piqué (défense) ; pendant le piqué, le plus gros coup sur elle.
				# Elle seule compte (sa chute finit le combat) ; en Vol, on ne frappe que si le coup a de bonnes chances.
				if id_g.contains("haute_aile"):
					if g.has_meta("charge"):
						# La Fusion (jauge pleine) ne prend pas le tour : on la garde pour le piqué.
						if heros_vrai and arene._fusion_possible(c):
							_ecrire("Fusion de %s pendant le piqué" % c.nom)
							arene._fusionner(c)
						var a4 := _meilleur_coup(c, c.competences, [g])
						if not a4.is_empty():
							return a4
					elif g.phase == 0:
						var a5 := _meilleur_coup(c, c.competences, [g])
						var touche := 0.0
						if not a5.is_empty():
							touche = float(load("res://scripts/combat/regles.gd").prevoir(c, g, arene.COMPETENCES[a5.competence]).touche)
						if touche < 50.0:
							return arene._action(c, "defendre", c)
						return a5
					else:
						var a6 := _meilleur_coup(c, c.competences, [g])
						if not a6.is_empty():
							return a6
	return arene._action_auto(c)


func _process(_d):
	if fini:
		return false
	if Engine.time_scale != vitesse:
		Engine.time_scale = vitesse
	if DisplayServer.get_name() != "headless" and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 60
	if t_action > 0 and Time.get_ticks_msec() - t_action > 40000 and arene != null and is_instance_valid(arene) and not arene._fini:
		_ecrire("BLOCAGE : plus aucune action depuis 40 s (au menu : %s, répéter : %s, actif : %s, journal : %s)" % [str(arene._c_au_menu.nom if arene._c_au_menu else "personne"), str(arene._repeter), str(arene._actif.nom if arene._actif else "personne"), " | ".join(arene._lignes_journal)])
		_capture("blocage")
		_conclure()
		return false
	if Time.get_ticks_msec() - t0 > 360000:
		_ecrire("ARRÊT : 6 min dépassées")
		_conclure()
		return false
	# Défaite : l'arène se ferme (écran de fin) sans avoir dit « fini » à temps.
	if arene != null and not is_instance_valid(arene):
		arene = null
		_ecrire("L'arène s'est fermée : défaite (équipe à terre)")
		perdu = true
		_conclure()
		return false
	if arene == null:
		arene = get_first_node_in_group("arene")
		if arene == null:
			return false
		_ecrire("Arène ouverte")
	_suivre_journal()
	derniers_tours = arene._nb_tours
	if arene._fini:
		_capture_plus_tard("fin", 30)
		if captures.has("fin"):
			_conclure()
		return false
	var g = _gardien()
	if g != null:
		if phase_vue != g.phase and "\n".join(journal).contains(str(arene._phase_de(g).get("nom", "?")) + "[/b]"):
			phase_vue = g.phase
			_ecrire("Phase %d « %s » annoncée" % [g.phase, arene._phase_de(g).get("nom", "")])
			_capture_plus_tard("phase%d" % g.phase, 20)
		if g.has_meta("charge"):
			_capture_plus_tard("charge", 8)
		# P-149 : le brame de l'Aînée, quand il part.
		if not captures.has("_brame") and journal.size() > 0 and "
".join(journal.slice(maxi(0, journal.size() - 3))).contains("Brame"):
			_ecrire("Brame vu")
			_capture_plus_tard("brame", 6)
	# Coups reçus et K.O. (une fois chacun).
	for x in arene.combattants:
		var avant := int(pv_vus.get(x, x.pv))
		if x.pv < avant and x.camp == "heros" and not notes.has("coup_" + x.nom):
			notes.append("coup_" + x.nom)
			if not x.creature:
				_capture_plus_tard("coup_recu", 4)
		if x.pv <= 0 and avant > 0:
			_ecrire("K.O. : %s" % x.nom)
			_capture_plus_tard("ko", 6)
		pv_vus[x] = x.pv
	# Fortune (Règles du Pacte) : sur un jet raté, le jeu propose de relancer. On relance en jouant bien (e28, règle),
	# on garde le résultat en naïf.
	if str(arene._titre_menu.text).begins_with("Fortune de"):
		var relance := jeu != "naif"
		_ecrire("Fortune proposée (%s) : %s" % [arene._titre_menu.text, "relancer" if relance else "garder"])
		_capture_plus_tard("fortune", 2)
		arene._titre_menu.text = ""
		arene._fortune_choisie.emit(relance)
		t_action = Time.get_ticks_msec()
		return false
	var c = arene._c_au_menu
	if c != null and dernier == c and arene._nb_tours != dernier_tour:
		dernier = null
	if c == null or c == dernier:
		if t_action == 0:
			t_action = Time.get_ticks_msec()
		return false
	t_action = Time.get_ticks_msec()
	# Pendant « répéter le tour », l'arène rejoue seule ; on attend sans prendre la main (si l'ordre n'est plus
	# possible, l'arène arrête de répéter et on reprend la main à l'image suivante).
	if arene._repeter:
		if not notes.has("rejoue_%d" % c.get_instance_id()):
			notes.append("rejoue_%d" % c.get_instance_id())
			actions_de[c] = int(actions_de.get(c, 0)) + 1
			_ecrire("Ordre rejoué par R : %s → %s" % [c.nom, str(arene.ordre_rejoue(c).get("competence", "?"))])
		return false
	dernier = c
	dernier_tour = arene._nb_tours
	actions_de[c] = int(actions_de.get(c, 0)) + 1
	# E-28 : à la 2e action du premier combattant qui rejoue, R (répéter le tour) : ses ordres du tour 1 repartent seuls.
	if jeu == "e28" and int(actions_de[c]) == 2 and not repete:
		repete = true
		var avant: Dictionary = arene.ordre_rejoue(c)
		_ecrire("2e tour de %s : R (répéter le tour) ; ordre à rejouer : %s" % [c.nom, str(avant)])
		arene.lancer_repeter()
		_capture_plus_tard("repeter", 10)
		if not arene._repeter:
			_ecrire("R n'a rien rejoué : on choisit à la main")
			dernier = null
			actions_de[c] = 1
		return false
	var a := _choisir(c)
	var comp_id := str(a.get("competence", "?"))
	var cible = arene.combattants[int(a.get("cible", 0))]
	var okk: bool = arene.soumettre_action(a)
	_ecrire("Tour %d : %s → %s sur %s%s" % [arene._nb_tours, c.nom, comp_id, cible.nom, "" if okk else " (REFUSÉ)"])
	if not okk:
		arene.soumettre_action(arene._action_auto(c))
	elif not c.creature:
		var comp: Dictionary = arene.COMPETENCES.get(comp_id, {})
		if str(comp.get("type", "")) == "degats":
			_capture_plus_tard("geste_" + str(comp.get("nature", "physique")), 14)
	return false


func _conclure() -> void:
	if fini:
		return
	fini = true
	var gagne := false
	var bilan := ""
	if perdu:
		bilan = "équipe à terre"
	if arene != null and is_instance_valid(arene):
		gagne = _ennemis().is_empty()
		bilan = ", ".join(arene.combattants.map(func(x): return "%s %d/%d (Moral %d)" % [x.nom, x.pv, x.pv_max, int(x.moral)]))
		f.store_line("\n--- Journal du combat ---")
		for l in journal:
			f.store_line(str(l))
	_ecrire("BILAN %s : %s en %d tours, %.0f s. %s" % [jeu, "VICTOIRE" if gagne else ("DÉFAITE" if perdu else "DÉFAITE ou arrêt"), arene._nb_tours if arene else derniers_tours,
		(Time.get_ticks_msec() - t0) / 1000.0, bilan])
	f.flush()
	quit(0)
