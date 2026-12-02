extends SceneTree
## Placement dans l'arène (SUIVI P-148) : pour chaque groupe d'ennemis des 7 étages (chemin principal, zones
## sauvages, bêtes de chasse), l'arène posée sans jouer : aucun corps ne traverse un autre (boîtes englobantes
## des modèles, au sol, avec une petite tolérance). Avant : le loup de cendre était posé sur l'éclaireur.
## Sans les modèles Git LFS (copie du cloud), les corps sont des capsules : le test reste joué.
## Lancer : godot --headless --path . -s tests/test_placement_arene.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9, simulation).

## Tolérance de recouvrement (m) : bords de boîte, pattes ou armes qui dépassent un peu.
const TOLERANCE := 0.15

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
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/combat/elements.gd").charger()
	create_timer(600.0, true, false, true).timeout.connect(func():
		print("ÉCHEC  garde-fou : test interrompu au bout de 600 s")
		quit(1))
	_derouler.call_deferred()


## Les groupes des 7 étages : chemin principal (repris de l'outil de la courbe de l'argent), zones sauvages, chasses.
func _groupes() -> Array:
	var D = load("res://scripts/systeme/donnees.gd")
	var l: Array = []
	for c in load("res://tests/outils/courbe_argent.gd").CHEMIN:
		if not [c[0], c[1]] in l:
			l.append([str(c[0]), int(c[1])])
	var zones: Dictionary = D.table("zones_sauvages", "zones")
	for cle in zones:
		var n := int(str(cle).get_slice("/", 0).trim_prefix("etage_"))
		for g in zones[cle].get("groupes", []):
			l.append([str(g), 3 * n])
	var chasses: Dictionary = D.valeur("chasses", "chasses", {})
	for id in chasses:
		var n := int(str(chasses[id].get("etage", "etage_1")).trim_prefix("etage_"))
		l.append([str(chasses[id].get("groupe", "")), 3 * n + 3])
	return l.filter(func(x): return x[0] != "" and not D.entree("groupes", "groupes", x[0]).is_empty())


func _derouler() -> void:
	var V = load("res://scripts/systeme/voies.gd")
	var groupes := _groupes()
	var fautifs: PackedStringArray = []
	var vus := 0
	var loup_ok := true
	var caches: PackedStringArray = []
	var hors_formation: PackedStringArray = []
	for g in groupes:
		P.reinitialiser()
		P.simulation = true
		P.mode_solo = "seul"
		P.equipe = ["kael"]
		V.etat("kael").niveau = int(g[1])
		P.combat_groupe = str(g[0])
		P.combat_graine = 1
		var arene = load("res://scenes/combat/arene.tscn").instantiate()
		root.add_child(arene)
		for i in 3:
			await process_frame
		vus += 1
		var corps: Array = []
		for c in arene.combattants:
			if c.noeud != null and (c.noeud as Node3D).visible:
				var b: AABB = arene.emprise(c.noeud)
				var p: Vector3 = (c.noeud as Node3D).position
				corps.append([c.nom, c.camp, Rect2(p.x + b.position.x + TOLERANCE, p.z + b.position.z + TOLERANCE,
					maxf(0.01, b.size.x - 2.0 * TOLERANCE), maxf(0.01, b.size.z - 2.0 * TOLERANCE))])
		for i in corps.size():
			for j in range(i + 1, corps.size()):
				if corps[i][1] == corps[j][1] and (corps[i][2] as Rect2).intersects(corps[j][2]):
					fautifs.append("%s : %s / %s" % [g[0], corps[i][0], corps[j][0]])
					if g[0] == "patrouille_imperiale":
						loup_ok = false
		# P-151 : formation respectée, dans chaque camp : tout corps de la rangée arrière est derrière tout corps de la rangée avant.
		for camp in ["heros", "ennemis"]:
			var du_camp: Array = arene.combattants.filter(func(c): return c.camp == camp and c.noeud != null and (c.noeud as Node3D).visible)
			var av: Array = du_camp.filter(func(c): return c.rangee == "avant").map(func(c): return absf((c.noeud as Node3D).position.x))
			var ar: Array = du_camp.filter(func(c): return c.rangee == "arriere").map(func(c): return absf((c.noeud as Node3D).position.x))
			if not av.is_empty() and not ar.is_empty() and float(ar.min()) <= float(av.max()):
				hors_formation.append("%s (%s) : arrière à %.1f m, avant à %.1f m" % [g[0], camp, float(ar.min()), float(av.max())])
		# Vu de la caméra du combat : deux voisins du même camp ne se cachent pas plus d'un tiers.
		var ecrans: Array = []
		for c in arene.combattants:
			if c.noeud != null and (c.noeud as Node3D).visible and arene._camera != null:
				ecrans.append([c.nom, c.camp, _rect_ecran(arene, c.noeud)])
		for i in ecrans.size():
			for j in range(i + 1, ecrans.size()):
				if ecrans[i][1] != ecrans[j][1]:
					continue
				var r1: Rect2 = ecrans[i][2]
				var r2: Rect2 = ecrans[j][2]
				var commun := r1.intersection(r2).get_area()
				if commun > 0.34 * minf(r1.get_area(), r2.get_area()):
					caches.append("%s : %s / %s (%d %%)" % [g[0], ecrans[i][0], ecrans[j][0], int(100.0 * commun / maxf(1.0, minf(r1.get_area(), r2.get_area())))])
					if g[0] == "patrouille_imperiale":
						loup_ok = false
		arene.free()
		await process_frame
	verifier("Des groupes des 7 étages ont été posés (%d)" % vus, vus >= 50, str(vus))
	verifier("Aucun corps ne traverse un autre dans l'arène (%d groupes)" % vus, fautifs.is_empty(), ", ".join(fautifs.slice(0, 8)) + (" … (%d)" % fautifs.size() if fautifs.size() > 8 else ""))
	verifier("Vu de la caméra du combat, aucun corps n'en cache un autre de son camp (plus d'un tiers)", caches.is_empty(),
		", ".join(caches.slice(0, 8)) + (" … (%d)" % caches.size() if caches.size() > 8 else ""))
	verifier("Patrouille impériale : le loup de cendre n'est plus posé sur l'éclaireur", loup_ok)
	verifier("Formation respectée (P-151) : dans chaque camp, la rangée arrière est derrière la rangée avant (%d groupes)" % vus,
		hors_formation.is_empty(), ", ".join(hors_formation.slice(0, 6)))
	# Cadrage : l'équipe la plus large (4 héros + 4 ours bruns, la plus grosse espèce) contre les plus gros
	# groupes ; chaque corps entièrement à l'écran et hors des panneaux de l'interface, en 16:9 et en 16:10.
	await _cadrage_pire_cas()
	await _renforts_gardiens()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)


## Rectangle à l'écran d'un corps : les 8 coins de sa boîte englobante, projetés par la caméra du combat.
func _rect_ecran(arene, n: Node3D) -> Rect2:
	var b: AABB = arene.emprise(n)
	var r := Rect2()
	var premier := true
	for k in 8:
		var coin := n.global_transform * b.get_endpoint(k)
		var p2: Vector2 = arene._camera.unproject_position(coin)
		if premier:
			r = Rect2(p2, Vector2.ZERO)
			premier = false
		else:
			r = r.expand(p2)
	return r


## Les groupes les plus nombreux des 7 étages (plus le combat final).
func _gros_groupes(groupes: Array) -> Array:
	var D = load("res://scripts/systeme/donnees.gd")
	var l: Array = []
	for g in groupes:
		if not g[0] in l.map(func(x): return x[0]):
			l.append([g[0], g[1], (D.entree("groupes", "groupes", g[0]).get("ennemis", []) as Array).size()])
	l.sort_custom(func(a, b): return int(a[2]) > int(b[2]))
	var r: Array = l.slice(0, 5)
	r.append(["legate_morne", 25, 0])
	return r


func _cadrage_pire_cas() -> void:
	var Creature = load("res://scripts/creatures/creature.gd")
	var V = load("res://scripts/systeme/voies.gd")
	var mauvais: PackedStringArray = []
	var vus := 0
	for taille in [Vector2i(1280, 720), Vector2i(1280, 800)]:
		root.size = taille
		for g in _gros_groupes(_groupes()):
			P.reinitialiser()
			P.simulation = true
			P.equipe = ["aren", "kael", "lys", "sena"]
			for h in P.equipe:
				V.etat(h).niveau = int(g[1])
				var cr: Dictionary = Creature.nouvelle("ours_brun")
				if not cr.is_empty():
					P.etat_heros(h).creature = cr
			P.combat_groupe = str(g[0])
			P.combat_graine = 1
			var arene = load("res://scenes/combat/arene.tscn").instantiate()
			root.add_child(arene)
			var recul: float = await arene.cadrer_camera()
			vus += 1
			for m in arene.cadrage_libre():
				mauvais.append("%s %dx%d : %s %s (recul %s m)" % [g[0], taille.x, taille.y, m[0], m[1], str(recul)])
			arene.free()
			await process_frame
	root.size = Vector2i(1280, 720)
	verifier("Cadrage : équipe de 8 contre les plus gros groupes (%d cas, 16:9 et 16:10), chaque corps entier à l'écran, hors des panneaux" % vus,
		vus >= 10 and mauvais.is_empty(), ", ".join(mauvais.slice(0, 6)))


## P-150 : les renforts de chaque phase de chaque gardien (et des échos), appelés l'un après l'autre comme si
## chaque phase arrivait, contre un héros seul puis l'équipe de quatre : aucun corps traversé au sol, aucun
## caché à plus d'un tiers vu de la caméra, tous dans le cadre. Avant : posés à une place fixe (éboulis dans le Mur).
func _renforts_gardiens() -> void:
	var D = load("res://scripts/systeme/donnees.gd")
	var V = load("res://scripts/systeme/voies.gd")
	var Creature = load("res://scripts/creatures/creature.gd")
	var groupes: Dictionary = D.table("groupes", "groupes")
	var fiches: Dictionary = D.table("combattants", "combattants")
	var traverses: PackedStringArray = []
	var caches: PackedStringArray = []
	var hors_cadre: PackedStringArray = []
	var vus := 0
	var appels := 0
	for gid in groupes:
		var ennemis: Array = groupes[gid].get("ennemis", [])
		if ennemis.is_empty():
			continue
		var premier = ennemis[0]
		var cid := str(premier) if premier is String else str(premier.get("id", ""))
		var gardien: Dictionary = fiches.get(cid, {}).get("gardien", {})
		var phases: Array = gardien.get("phases", [])
		if not phases.any(func(ph): return not (ph.get("renforts", []) as Array).is_empty()):
			continue
		for equipe in [["kael"], ["aren", "kael", "lys", "sena"]]:
			P.reinitialiser()
			P.simulation = true
			P.mode_solo = "seul" if equipe.size() == 1 else "recrutement"
			P.equipe = equipe.duplicate()
			for h in equipe:
				V.etat(h).niveau = 20
				var cr: Dictionary = Creature.nouvelle("ours_brun")
				if not cr.is_empty():
					P.etat_heros(h).creature = cr
			P.combat_groupe = str(gid)
			P.combat_graine = 1
			var arene = load("res://scenes/combat/arene.tscn").instantiate()
			root.add_child(arene)
			for i in 3:
				await process_frame
			var g = null
			for c in arene.combattants:
				if not c.gardien.is_empty():
					g = c
			if g == null:
				arene.free()
				continue
			vus += 1
			for ph in phases:
				var r: Array = ph.get("renforts", [])
				if not r.is_empty():
					arene._invoquer(g, r)
					appels += 1
			# Renforts sortis du sol (taille pleine), puis le recadrage que fait l'arène à ce moment.
			var corps: Array = arene.combattants.filter(func(c): return c.noeud != null and (c.noeud as Node3D).visible)
			for c in corps:
				(c.noeud as Node3D).scale = Vector3.ONE
			var recul: float = await arene.cadrer_camera()
			var nom := "%s (%d héros)" % [gid, equipe.size()]
			for i in corps.size():
				for j in range(i + 1, corps.size()):
					var a = corps[i]
					var b = corps[j]
					if a.camp != b.camp or not (a.invocation or b.invocation):
						continue
					var ba: AABB = arene.emprise(a.noeud)
					var bb: AABB = arene.emprise(b.noeud)
					var pa: Vector3 = (a.noeud as Node3D).position
					var pb: Vector3 = (b.noeud as Node3D).position
					var ra := Rect2(pa.x + ba.position.x + TOLERANCE, pa.z + ba.position.z + TOLERANCE, maxf(0.01, ba.size.x - 2.0 * TOLERANCE), maxf(0.01, ba.size.z - 2.0 * TOLERANCE))
					var rb := Rect2(pb.x + bb.position.x + TOLERANCE, pb.z + bb.position.z + TOLERANCE, maxf(0.01, bb.size.x - 2.0 * TOLERANCE), maxf(0.01, bb.size.z - 2.0 * TOLERANCE))
					if ra.intersects(rb):
						traverses.append("%s : %s / %s" % [nom, a.nom, b.nom])
					var e1: Rect2 = _rect_ecran(arene, a.noeud)
					var e2: Rect2 = _rect_ecran(arene, b.noeud)
					var commun := e1.intersection(e2).get_area()
					if commun > 0.34 * minf(e1.get_area(), e2.get_area()):
						caches.append("%s : %s / %s (%d %%)" % [nom, a.nom, b.nom, int(100.0 * commun / maxf(1.0, minf(e1.get_area(), e2.get_area())))])
			for m in arene.cadrage_libre():
				hors_cadre.append("%s : %s %s (recul %s m)" % [nom, m[0], m[1], str(recul)])
			arene.free()
			await process_frame
	verifier("Renforts des gardiens : %d combats, %d appels de renforts" % [vus, appels], vus >= 14 and appels >= 14, "%d %d" % [vus, appels])
	verifier("Renforts des gardiens : aucun corps n'en traverse un autre au sol", traverses.is_empty(), ", ".join(traverses.slice(0, 8)) + (" … (%d)" % traverses.size() if traverses.size() > 8 else ""))
	verifier("Renforts des gardiens : vu de la caméra, aucun corps n'en cache un autre de son camp (plus d'un tiers)", caches.is_empty(), ", ".join(caches.slice(0, 8)) + (" … (%d)" % caches.size() if caches.size() > 8 else ""))
	verifier("Renforts des gardiens : chaque corps entier à l'écran, hors des panneaux", hors_cadre.is_empty(), ", ".join(hors_cadre.slice(0, 6)) + (" … (%d)" % hors_cadre.size() if hors_cadre.size() > 6 else ""))
