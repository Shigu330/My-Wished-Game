extends SceneTree
## Moral en sous-nombre (C-6) : au début de son tour, un combattant dont le camp est en sous-nombre perd du Moral
## (groupes.json › rencontres › moral_sous_nombre › perte, réduite par sa Volonté). Un gardien ou le chef d'un groupe
## « boss » en est épargné (epargne_chefs) : seul face à l'équipe, il ne finit plus en Panique par le seul compte des
## tours. Les autres ennemis, et tous les alliés (même un gardien qui se bat avec l'équipe), perdent toujours ce Moral.
## Lancer : godot --headless --path . -s tests/test_moral_sous_nombre.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9, simulation).

var ok := 0
var echecs: PackedStringArray = []
var P
var regle := {}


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


## L'arène d'un groupe avec toute l'équipe (sans jouer) : l'équipe est en surnombre.
func _arene(groupe: String, niveau: int) -> Node:
	P.reinitialiser()
	P.simulation = true
	P.mode_solo = "recrutement"
	P.equipe = ["aren", "kael", "lys", "sena"]
	for id in P.equipe:
		load("res://scripts/systeme/voies.gd").etat(id).niveau = niveau
	P.combat_groupe = groupe
	P.combat_graine = 1
	var a = load("res://scenes/combat/arene.tscn").instantiate()
	root.add_child(a)
	for i in 4:
		await process_frame
	await create_timer(1.2).timeout
	return a


## Moral perdu par « c » au début d'un tour, en partant de 100.
func _perte(a, c) -> float:
	c.moral = 100.0
	await a._moral_debut_tour(c)
	return 100.0 - c.moral


func _derouler() -> void:
	regle = load("res://scripts/systeme/donnees.gd").valeur("groupes", "rencontres", {}).get("moral_sous_nombre", {})
	verifier("La règle est dans les données (perte > 0, chefs épargnés)",
		float(regle.get("perte", 0.0)) > 0.0 and bool(regle.get("epargne_chefs", false)), str(regle))

	# Un gardien seul contre l'équipe.
	var a = await _arene("mere_racine", 6)
	var g = null
	for c in a.combattants:
		if not c.gardien.is_empty():
			g = c
	var heros: Array = a.combattants.filter(func(x): return x.camp == "heros" and x.vivant())
	var ennemis: Array = a.combattants.filter(func(x): return x.camp == "ennemis" and x.vivant())
	verifier("Mère-Racine : le gardien est en sous-nombre", g != null and ennemis.size() < heros.size(),
		"%d ennemis contre %d" % [ennemis.size(), heros.size()])
	if g:
		verifier("Mère-Racine : le gardien est un chef ennemi", a.chef_ennemi(g))
		var p: float = await _perte(a, g)
		verifier("Mère-Racine : le gardien ne perd pas de Moral en sous-nombre", is_zero_approx(p), "perte %.2f" % p)
		var t := 0
		for i in 25:
			await a._moral_debut_tour(g)
			t += 1
		verifier("Mère-Racine : après 25 tours en sous-nombre, toujours pas de Panique", g.etat_moral() == "normal",
			"Moral %.1f" % g.moral)
		# Le même gardien dans le camp de l'équipe (gardien Libéré qui se bat avec elle) n'est pas épargné.
		var h0 = heros[0]
		for x in heros:
			x.camp = "ennemis"
		g.camp = "heros"
		verifier("Un gardien allié n'est pas un chef ennemi", not a.chef_ennemi(g))
		var attendu: float = float(regle.get("perte", 5.0)) * 100.0 / (100.0 + g.stat("volonte"))
		p = await _perte(a, g)
		verifier("Un gardien allié en sous-nombre perd le Moral prévu", is_equal_approx(p, attendu), "%.2f contre %.2f" % [p, attendu])
		for x in heros:
			x.camp = "heros"
		g.camp = "ennemis"
		# Un héros en sous-nombre (l'équipe réduite à un seul) perd toujours son Moral.
		for x in heros:
			if x != h0:
				x.pv = 0
		var autres: int = a.combattants.filter(func(x): return x.camp == "ennemis" and x.vivant()).size()
		if autres > 1:
			attendu = float(regle.get("perte", 5.0)) * 100.0 / (100.0 + h0.stat("volonte"))
			p = await _perte(a, h0)
			verifier("Un héros seul contre plusieurs perd le Moral prévu", is_equal_approx(p, attendu), "%.2f contre %.2f" % [p, attendu])
		else:
			verifier("Un héros seul contre un seul ennemi : pas en sous-nombre, pas de perte", is_zero_approx(await _perte(a, h0)))
	a.queue_free()
	await process_frame

	# Groupe « boss » : le chef est épargné, ses suivants non.
	var b = await _arene("sergent_dabrel", 4)
	var en: Array = b.combattants.filter(func(x): return x.camp == "ennemis" and x.vivant())
	verifier("Sergent Dabrel : groupe boss à plusieurs ennemis, en sous-nombre", en.size() >= 2 and
		en.size() < b.combattants.filter(func(x): return x.camp == "heros" and x.vivant()).size(), "%d ennemis" % en.size())
	if en.size() >= 2:
		verifier("Sergent Dabrel : le premier ennemi est le chef, pas le second", b.chef_ennemi(en[0]) and not b.chef_ennemi(en[1]))
		var p0: float = await _perte(b, en[0])
		verifier("Sergent Dabrel : le chef ne perd pas de Moral en sous-nombre", is_zero_approx(p0), "perte %.2f" % p0)
		var attendu1: float = float(regle.get("perte", 5.0)) * 100.0 / (100.0 + en[1].stat("volonte"))
		var p1: float = await _perte(b, en[1])
		verifier("Sergent Dabrel : un suivant perd le Moral prévu", is_equal_approx(p1, attendu1), "%.2f contre %.2f" % [p1, attendu1])
	b.queue_free()
	await process_frame

	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
