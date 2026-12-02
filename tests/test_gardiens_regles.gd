extends SceneTree
## Règles propres des gardiens (SUIVI P-146, décidé par jonathan le 2/12) : chaque gardien a sa règle, lue dans
## combattants.json › gardien › phases › regles, et l'annonce dans le journal du combat.
## Ondoire : repousse coupée (saignement, soins réduits, gros dégâts en un tour) ; le Mur : armes très réduites
## en Rempart, magie très réduite en Éboulis ; le Molosse : rangée avant seule (Enchaîné), rangée arrière d'abord
## (libéré) ; Haute-Aile : esquive en Vol, plus d'esquive et dégâts subis ×4 pendant son piqué annoncé (P-152) ;
## le Cœur-d'Orage : des tuyaux de l'Empire dès le début, qui le rechargent ; l'Aînée : le brame (Moral de toute
## l'équipe), et ses bêtes plus fortes contre une cible au Moral bas. La Mère-Racine est inchangée.
## Lancer : godot --headless --path . -s tests/test_gardiens_regles.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9, simulation).

var ok := 0
var echecs: PackedStringArray = []
var P
var R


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
	R = load("res://scripts/combat/regles.gd")
	create_timer(240.0, true, false, true).timeout.connect(func():
		print("ÉCHEC  garde-fou : test interrompu au bout de 240 s")
		quit(1))
	_derouler.call_deferred()


## L'arène d'un gardien (sans jouer) : [arène, gardien, héros].
func _arene(groupe: String, niveau: int, equipe: Array = ["kael"]) -> Array:
	P.reinitialiser()
	P.simulation = true
	P.mode_solo = "seul" if equipe.size() == 1 else "recrutement"
	P.equipe = equipe.duplicate()
	for id in equipe:
		load("res://scripts/systeme/voies.gd").etat(id).niveau = niveau
	P.combat_groupe = groupe
	P.combat_graine = 1
	var a = load("res://scenes/combat/arene.tscn").instantiate()
	root.add_child(a)
	for i in 4:
		await process_frame
	# Les règles se posent après l'intro du combat (« Des ennemis surgissent ! », 0,8 s).
	await create_timer(1.2).timeout
	var g = null
	var h = null
	for c in a.combattants:
		if not c.gardien.is_empty():
			g = c
		if c.camp == "heros" and not c.creature:
			h = c
	return [a, g, h]


func _journal(a) -> String:
	return "\n".join(a._lignes_journal)


func _degats(a, att, cible, nature: String) -> float:
	var comp := {"type": "degats", "nature": nature, "element": "neutre", "puissance": 1.0, "cible": "ennemi"}
	return float(R.prevoir(att, cible, comp).brut)


func _derouler() -> void:
	# Mère-Racine : inchangée (aucune règle).
	var m: Array = await _arene("mere_racine", 6)
	verifier("Mère-Racine : inchangée (aucune règle propre)", m[1] != null and m[0].regles_gardien(m[1]).is_empty(), str(m[0].regles_gardien(m[1])) if m[1] else "pas de gardien")
	m[0].free()
	# Ondoire : la repousse se coupe.
	var o: Array = await _arene("ondoire", 10)
	var a = o[0]
	var g = o[1]
	verifier("Ondoire : sa règle est lue (coupe de la repousse)", g != null and not a.regles_gardien(g).get("coupe_repousse", {}).is_empty())
	if g:
		verifier("Ondoire : rien ne coupe la repousse au départ", a._repousse_coupee(g) == "", a._repousse_coupee(g))
		g.ajouter_effet({"id": "saignement", "stat": "brulure", "valeur": 0.05, "tours": 3, "saignement": true}, false)
		verifier("Ondoire : un saignement coupe sa repousse", a._repousse_coupee(g).contains("saigne"), a._repousse_coupee(g))
		g.effets = g.effets.filter(func(e): return not e.get("saignement", false))
		g.set_meta("pv_tour_precedent", g.pv + int(g.pv_max * 0.2))
		verifier("Ondoire : 20 % de ses PV perdus en un tour coupent sa repousse", a._repousse_coupee(g).contains("perdu"), a._repousse_coupee(g))
		verifier("Ondoire : la règle est annoncée au début du combat", _journal(a).contains("Sa repousse se coupe"), _journal(a).right(200))
	a.free()
	# Le Mur : armes très réduites en Rempart, magie très réduite en Éboulis.
	var mu: Array = await _arene("le_mur", 13)
	a = mu[0]
	g = mu[1]
	var h = mu[2]
	if g and h:
		var phy := _degats(a, h, g, "physique")
		var mag := _degats(a, h, g, "magique")
		g.speciaux["reduc_physique"] = 0.0
		var phy_sans := _degats(a, h, g, "physique")
		a._appliquer_regles(g)
		verifier("Le Mur, Rempart : dégâts d'arme réduits de 60 %% (%d au lieu de %d)" % [int(phy), int(phy_sans)], absf(phy - phy_sans * 0.4) < 1.0, "%f %f %f" % [phy, phy_sans, mag])
		g.phase = 1
		a._appliquer_regles(g)
		verifier("Le Mur, Éboulis : la magie est très réduite, plus les armes", float(g.speciaux.get("reduc_magique", 0.0)) >= 0.6 and float(g.speciaux.get("reduc_physique", 0.0)) == 0.0, str(g.speciaux))
	else:
		verifier("Le Mur : gardien et héros dans l'arène", false)
	a.free()
	# Le Molosse : rangée avant seule, puis rangée arrière d'abord.
	var mo: Array = await _arene("fosse_molosse", 16, ["kael", "lys"])
	a = mo[0]
	g = mo[1]
	if g:
		var heros: Array = a.combattants.filter(func(x): return x.camp == "heros")
		verifier("Le Molosse : deux héros face à lui (sinon le test des rangées ne prouve rien)", heros.size() >= 2, str(heros.size()))
		var faux_arriere = heros[0]
		var faux_avant = heros[-1] if heros.size() > 1 else heros[0]
		var r_av = faux_avant.rangee
		var r_ar = faux_arriere.rangee
		faux_avant.rangee = "avant"
		faux_arriere.rangee = "arriere"
		var opts := [{"id": "x", "cible": faux_avant}, {"id": "y", "cible": faux_arriere}]
		var f1: Array = a._filtrer_cibles_regles(g, opts)
		verifier("Le Molosse, Enchaîné : il ne frappe que la rangée avant", heros.size() >= 2 and (f1.size() == 1 and f1[0].cible == faux_avant), str(f1.map(func(x): return x.cible.nom)))
		g.phase = 1
		var f2: Array = a._filtrer_cibles_regles(g, opts)
		verifier("Le Molosse, libéré : il vise d'abord la rangée arrière", heros.size() >= 2 and (f2.size() == 1 and f2[0].cible == faux_arriere), str(f2.map(func(x): return x.cible.nom)))
		faux_avant.rangee = r_av
		faux_arriere.rangee = r_ar
	else:
		verifier("Le Molosse : gardien dans l'arène", false)
	a.free()
	# Haute-Aile : esquive en Vol ; pendant son piqué annoncé, plus d'esquive et +50 % de dégâts subis.
	var ha: Array = await _arene("haute_aile", 19)
	a = ha[0]
	g = ha[1]
	h = ha[2]
	if g and h:
		var comp := {"type": "degats", "nature": "physique", "element": "neutre", "puissance": 1.0, "cible": "ennemi"}
		var avant: Dictionary = R.prevoir(h, g, comp)
		verifier("Haute-Aile, Vol : esquive très haute (%d)" % int(g.stat("esquive")), g.stat("esquive") >= 35.0, str(g.stat("esquive")))
		g.set_meta("charge", {"id": "serres_tempete", "mult": 1.8, "element": "", "seuil": 1, "cumul": 0})
		var pique: Dictionary = R.prevoir(h, g, comp)
		# P-152 : le bonus du piqué est lu dans les données (×4 depuis P-152, ×1,5 avant) ; il doit rester fort (au moins ×2).
		var mult_pique := 1.0 + float(a.regles_gardien(g).get("charge_vulnerable", 0.0))
		verifier("Haute-Aile, piqué : plus d'esquive (toucher %d %% → %d %%) et dégâts subis ×%.1f" % [int(avant.touche), int(pique.touche), mult_pique],
			pique.touche > avant.touche and mult_pique >= 2.0 and absf(float(pique.brut) - float(avant.brut) * mult_pique) < 1.0, "%s / %s" % [str(avant.brut), str(pique.brut)])
		g.remove_meta("charge")
		# Le vrai déclenchement du piqué : l'annonce s'écrit dans le journal un tour avant.
		g.set_meta("tours_sans_charge", 99)
		var declenche = await a._charge_gardien(g)
		verifier("Haute-Aile : le piqué est annoncé un tour avant dans le journal", g.has_meta("charge") and _journal(a).contains("plongera à son prochain tour"), "%s | %s" % [str(declenche), _journal(a).right(200)])
	else:
		verifier("Haute-Aile : gardien et héros dans l'arène", false)
	a.free()
	# Le Cœur-d'Orage : les tuyaux de l'Empire dès le début, qui le rechargent.
	var co: Array = await _arene("coeur_orage", 22)
	a = co[0]
	g = co[1]
	var tuyaux: Array = a.combattants.filter(func(x): return x.invocation and str(x.nom).begins_with("Tuyau"))
	verifier("Le Cœur-d'Orage : ses tuyaux sont là dès le début (cibles à part, PV propres)", not tuyaux.is_empty() and tuyaux.all(func(x): return x.pv_max > 0), str(tuyaux.size()))
	verifier("Le Cœur-d'Orage : la règle est annoncée au début du combat", _journal(a).contains("brise-les"), _journal(a).right(200))
	a.free()
	# L'Aînée : le brame (Moral de toute l'équipe) ; ses bêtes plus fortes contre une cible au Moral bas.
	var ai: Array = await _arene("ainee", 24)
	a = ai[0]
	g = ai[1]
	h = ai[2]
	if g and h:
		g.phase = 1
		a._appliquer_regles(g)
		verifier("L'Aînée : le brame s'ajoute à ses compétences", "brame" in g.competences, str(g.competences))
		verifier("P-149 : l'Aînée brame à son premier tour de la phase (« premiere_action »), une fois par phase",
			str(g.get_meta("action_entree", "")) == "brame", str(g.get_meta("action_entree", "")))
		g.remove_meta("action_entree")
		a._appliquer_regles(g)
		verifier("P-149 : pas de second brame forcé dans la même phase", not g.has_meta("action_entree"))
		var brame: Dictionary = a.COMPETENCES.get("brame", {})
		verifier("Le brame fait chuter le Moral de toute l'équipe", int(brame.get("moral", 0)) < 0 and brame.get("zone", false))
		var bete = load("res://scripts/combat/combattant.gd").creer(load("res://scripts/systeme/donnees.gd").entree("combattants", "combattants", "bete_du_faite"))
		var normal := _degats(a, bete, h, "physique")
		h.moral = 10.0
		var bas := _degats(a, bete, h, "physique")
		verifier("Les bêtes de l'Aînée frappent plus fort une cible au Moral bas (%d → %d)" % [int(normal), int(bas)], bas > normal * 1.3, "%f %f" % [normal, bas])
		# P-149 : l'IA donne au brame une valeur selon le Moral actuel des cibles (avant : 6 points, jamais choisi).
		var IA = load("res://scripts/combat/ia.gd")
		var heros: Array = a.combattants.filter(func(x): return x.camp == "heros" and x.vivant())
		for x in heros:
			x.moral = 100.0
		var opts: Array = a._options_ia(g)
		var score_de := func(id: String) -> float:
			var mx := -INF
			for op in opts:
				if str(op.id) == id:
					mx = maxf(mx, IA.score(g, op.comp, op.cible, IA.profil(g), op.get("zone", [])))
			return mx
		var plein: float = score_de.call("brame")
		verifier("P-149 : Moral plein, le brame a une vraie valeur (%d points, avant 6)" % int(plein), plein >= 12.0, str(plein))
		for x in heros:
			x.moral = 58.0
		opts = a._options_ia(g)
		var seuil: float = score_de.call("brame")
		var meilleur_autre := -INF
		for op in opts:
			if str(op.id) != "brame":
				meilleur_autre = maxf(meilleur_autre, IA.score(g, op.comp, op.cible, IA.profil(g), op.get("zone", [])))
		verifier("P-149 : l'équipe juste au-dessus d'Ébranlé, le brame passe devant ses coups (%d contre %d)" % [int(seuil), int(meilleur_autre)], seuil > meilleur_autre, "%f %f" % [seuil, meilleur_autre])
		for x in heros:
			x.moral = 10.0
		opts = a._options_ia(g)
		verifier("P-149 : l'équipe déjà en Panique, le brame ne vaut plus rien", score_de.call("brame") <= 0.5, str(score_de.call("brame")))
		for x in heros:
			x.moral = 100.0
	else:
		verifier("L'Aînée : gardien et héros dans l'arène", false)
	a.free()
	await process_frame
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
