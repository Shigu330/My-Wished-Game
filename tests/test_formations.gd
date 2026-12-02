extends SceneTree
## Formations en combat (SUIVI P-151, décidé par jonathan le 2/12) : « ceux à l'arrière ne se font toucher que si la
## compétence le permet ». Portée écrite pour chaque compétence offensive ; zones et coups chargés qui respectent la
## portée ; infobulle « Atteint : … » ; cibles hors de portée avec leur raison ; action « Changer de rangée » (coûte le
## tour, touche physique, rejouée par « Répéter le tour ») ; le Molosse (Enchaîné : l'avant seul ; libéré : l'arrière
## d'abord, une rangée à la fois).
## Lancer : godot --headless --path . -s tests/test_formations.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9, simulation).

var ok := 0
var echecs: PackedStringArray = []
var P


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _initialize() -> void:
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
	create_timer(240.0, true, false, true).timeout.connect(func():
		print("ÉCHEC  garde-fou : test interrompu au bout de 240 s")
		quit(1))
	_derouler.call_deferred()


func _arene(groupe: String, niveau: int) -> Array:
	P.reinitialiser()
	P.simulation = true
	P.mode_solo = "recrutement"
	P.equipe = ["aren", "kael", "lys", "sena"]
	var V = load("res://scripts/systeme/voies.gd")
	for h in P.equipe:
		V.etat(h).niveau = niveau
	P.combat_groupe = groupe
	P.combat_graine = 1
	var a = load("res://scenes/combat/arene.tscn").instantiate()
	root.add_child(a)
	for i in 4:
		await process_frame
	await create_timer(1.2).timeout
	var g = null
	for c in a.combattants:
		if not c.gardien.is_empty():
			g = c
	return [a, g]


func _derouler() -> void:
	var D = load("res://scripts/systeme/donnees.gd")
	var COMP: Dictionary = D.table("competences", "competences")
	# 1. Données : chaque compétence offensive dit sa portée.
	var sans: Array = []
	for id in COMP:
		var c: Dictionary = COMP[id]
		if str(c.get("cible", "")) == "ennemi" and not str(c.get("portee", "")) in ["melee", "distance"]:
			sans.append(id)
	verifier("Chaque compétence offensive a une portée écrite (corps à corps ou distance)", sans.is_empty(), str(sans))
	var A = load("res://scripts/combat/arene_base.gd")
	verifier("« Changer de rangée » est une action de tous les combattants (héros et créatures)",
		"changer_rangee" in A.ACTIONS_COMMUNES and str(COMP.get("changer_rangee", {}).get("type", "")) == "rangee")
	var Ctl = load("res://scripts/systeme/controles.gd")
	verifier("« Changer de rangée » a sa touche physique, dans le menu des touches", Ctl.ACTIONS.has("changer_rangee") and not (Ctl.ACTIONS.changer_rangee.get("touches", []) as Array).is_empty())
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://traductions/en.json"))
	verifier("Textes en anglais : l'action, sa description, la raison hors de portée", en.has("Changer de rangée") and en.has(str(COMP.changer_rangee.desc))
		and en.has("Hors de portée : rangée arrière, protégée par la rangée avant tant qu'elle tient. Il faut une compétence à distance ou une arme à allonge (lance, arc)."))

	# 2. Un combat ordinaire (patrouille impériale), l'équipe de quatre.
	var r: Array = await _arene("patrouille_imperiale", 6)
	var a = r[0]
	var heros: Array = a.combattants.filter(func(x): return x.camp == "heros" and not x.creature and x.vivant())
	var avant = null
	for h in heros:
		if h.rangee == "avant":
			avant = h
	verifier("Un héros de l'équipe est en rangée avant", avant != null)
	if avant:
		var x0: float = absf((avant.noeud as Node3D).position.x)
		a._actif = avant
		var sans_vers := {"acteur": a.combattants.find(avant), "competence": "changer_rangee", "cible": a.combattants.find(avant)}
		var recu: Array = []
		var prise := func(v): recu.append(v)
		a._action_validee.connect(prise)
		verifier("L'action est acceptée, vers l'autre rangée", a.soumettre_action(sans_vers) and not recu.is_empty() and str(recu[0].get("rangee", "")) == "arriere", str(recu))
		a._action_validee.disconnect(prise)
		await a._changer_rangee(avant, "arriere")
		var x1: float = absf((avant.noeud as Node3D).position.x)
		verifier("Il passe en rangée arrière et on le voit reculer (%.1f m → %.1f m du centre)" % [x0, x1], avant.rangee == "arriere" and x1 > x0 + 1.0, "%f %f" % [x0, x1])
		verifier("Le journal le dit", "\n".join(a._lignes_journal).contains("passe en rangée arrière"))
		# Répéter le tour : le même déplacement, refusé s'il y est déjà.
		a._derniers_ordres[a.combattants.find(avant)] = recu[0]
		var rejoue: Dictionary = a.ordre_rejoue(avant)
		verifier("« Répéter le tour » rejoue le même déplacement (vers l'arrière)", str(rejoue.get("rangee", "")) == "arriere", str(rejoue))
		verifier("… et le refuse s'il y est déjà (l'ordre n'est plus possible)", not a.soumettre_action(rejoue))
		# Infobulle.
		var fiche: String = a._fiche_competence(avant, a._comp_de(avant, "changer_rangee"))
		verifier("Infobulle : l'effet des rangées en vrais %", fiche.contains("0 % des coups au corps à corps") and fiche.contains("75 %"), fiche.left(200))
		verifier("Aide du menu : la touche de « Changer de rangée » est affichée", str(a._aide.text).contains(Ctl.touche("changer_rangee")) and str(a._aide.text).contains("changer de rangée"))
		# Portée : un ennemi au corps à corps n'atteint pas l'arrière tant que l'avant tient.
		var ennemi = a.combattants.filter(func(x): return x.camp == "ennemis" and x.vivant())[0]
		var melee := {"nom": "Coup d'essai", "desc": "", "type": "degats", "nature": "physique", "element": "neutre", "puissance": 1.0, "cible": "ennemi", "portee": "melee"}
		var distance := melee.duplicate()
		distance.portee = "distance"
		var ok_melee: Array = a._cibles_valides(ennemi, melee, "heros")
		verifier("Corps à corps : la rangée arrière n'est pas une cible tant que l'avant tient", not avant in ok_melee and ok_melee.all(func(x): return x.rangee == "avant"))
		verifier("Distance : toutes les rangées", avant in a._cibles_valides(ennemi, distance, "heros"))
		verifier("La raison est dite (rangée arrière protégée)", a.raison_hors_portee(ennemi, melee, avant).contains("rangée arrière"))
		var zone_m := melee.duplicate()
		zone_m.zone = true
		var tous: Array = a.combattants.filter(func(x): return x.camp == "heros" and x.vivant())
		verifier("Zone au corps à corps : seulement la rangée avant", a.zone_permise(ennemi, zone_m, tous).all(func(x): return x.rangee == "avant"))
		var zone_d := distance.duplicate()
		zone_d.zone = true
		verifier("Zone à distance : toutes les rangées", a.zone_permise(ennemi, zone_d, tous).size() == tous.size())
		verifier("« Atteint : … » dans l'infobulle des compétences", a._fiche_competence(ennemi, melee).contains("Atteint : la rangée avant"))
	a.free()
	await process_frame

	# 3. Le Molosse : Enchaîné, l'avant seul (zones comprises) ; libéré, l'arrière d'abord, une rangée à la fois.
	r = await _arene("fosse_molosse", 16)
	a = r[0]
	var g = r[1]
	if g:
		var hs: Array = a.combattants.filter(func(x): return x.camp == "heros" and x.vivant())
		var arr: Array = hs.filter(func(x): return x.rangee == "arriere")
		if arr.is_empty():
			hs[0].rangee = "arriere"
			arr = [hs[0]]
		var souffle: Dictionary = a.COMPETENCES.souffle_de_forge
		var av_cible = hs.filter(func(x): return x.rangee == "avant")[0]
		var z0: Array = a.zone_permise(g, souffle, hs, av_cible)
		verifier("Molosse enchaîné : son souffle (zone) ne brûle que la rangée avant", z0.all(func(x): return x.rangee == "avant"), str(z0.map(func(x): return x.rangee)))
		g.phase = 1
		g.competences = (a._phase_de(g).get("competences", g.competences) as Array).duplicate()
		a._appliquer_regles(g)
		var opts: Array = a._filtrer_cibles_regles(g, a._options_ia(g))
		verifier("Molosse libéré : il vise la rangée arrière (avec le Bond ou le Souffle)", not opts.is_empty() and opts.all(func(o): return o.cible.camp != g.camp and o.cible.rangee == "arriere"),
			str(opts.map(func(o): return "%s/%s" % [o.id, o.cible.rangee])))
		verifier("… et le Bond de braise fait partie de ses choix", opts.any(func(o): return str(o.id) == "bond_de_braise"))
		var z1: Array = a.zone_permise(g, souffle, hs, arr[0])
		verifier("Molosse libéré : son souffle ne brûle qu'une rangée, celle qu'il vise", z1.all(func(x): return x.rangee == "arriere"), str(z1.map(func(x): return x.rangee)))
		verifier("Annonce de phase claire (une rangée à la fois)", str(a._phase_de(g).get("texte", "")).contains("une rangée"))
	else:
		verifier("Le Molosse est dans l'arène", false)
	a.free()
	await process_frame
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
