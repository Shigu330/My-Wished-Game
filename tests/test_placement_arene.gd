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
