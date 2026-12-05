extends RefCounted
## Disposition par règles (03/12) : le placement du décor d'un lieu suit des règles écrites dans
## donnees/disposition.json, pas en dur dans le script de la zone. Les règles viennent des meilleurs RPG du genre :
## un repère par lieu, des coins de métier où chaque objet a sa raison, des sentiers vers les portes,
## de la végétation en couches (grand / moyen / petit), jamais de grille ni d'objet qui en traverse un autre.
## La zone construit d'abord son décor (_construire_decor), puis appliquer() pose ce que ses règles demandent,
## dans les places libres. Ce qui ne trouve pas de place est noté (meta « disposition_refus ») : les tests le voient.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const FICHIER := "disposition"
## Écart par défaut (rayon libre autour d'un objet, en mètres) selon sa couche.
const ECARTS := {"grand": 1.6, "moyen": 0.8, "petit": 0.35}
## Anneau par défaut (fraction du rayon du groupe) : le grand au milieu, le petit en lisière.
const ANNEAUX := {"grand": [0.0, 0.6], "moyen": [0.25, 0.95], "petit": [0.45, 1.15]}


## Les règles du lieu (clé : la scène de la zone), ou {} s'il n'en a pas.
static func regles(zone: Node) -> Dictionary:
	var z = Donnees.table(FICHIER, "zones").get(str(zone.scene_file_path), {})
	return z if z is Dictionary else {}


## Règle 10 (pas de grille) : petite rotation (radians, x) et facteur de taille (y) d'un objet posé,
## tirés de son nom et de sa place : toujours les mêmes d'une partie à l'autre.
## Seulement dans les lieux qui ont des règles ; « fixe » dans les réglages, ou le nom dans « sans », l'en dispense.
static func variation(zone: Node, nom: String, pos: Vector3, batiment: bool, reglages: Dictionary) -> Vector2:
	var v := Donnees.table(FICHIER, "variation")
	if v.is_empty() or regles(zone).is_empty() or bool(reglages.get("fixe", false)) or nom in (v.get("sans", []) as Array):
		return Vector2(0.0, 1.0)
	var g := absi(hash([nom, roundi(pos.x * 10.0), roundi(pos.z * 10.0)]))
	var a := float(g % 1001) / 500.0 - 1.0
	var b := float((g / 1001) % 1001) / 500.0 - 1.0
	var r: Dictionary = v.get("batiments" if batiment else "objets", {})
	return Vector2(deg_to_rad(float(r.get("rotation_deg", 0.0))) * a, 1.0 + float(r.get("taille_pct", 0.0)) / 100.0 * b)


## Pose tout ce que les règles du lieu demandent. Ordre : sentiers (ils réservent leur place), repères,
## objets, puis groupes de végétation dans ce qui reste.
## Correction P-161 : dans un tronçon bâti sur plusieurs images, laisse passer une image quand le budget est épuisé
## (zone_base.souffler). Ailleurs (zone entière, tests), ne fait rien : tout reste en une fois, dans le même ordre.
static func _souffler(zone: Node) -> void:
	if zone.has_method("souffler"):
		await zone.souffler()


static func appliquer(zone: Node3D) -> void:
	var r := regles(zone)
	if r.is_empty():
		return
	var refus: Array = []
	var neufs: Array = []
	# Les corps posés sans _poser (cristal de palier, coffres, stèles, enclumes…) gardent aussi leur place.
	var connus := {}
	for e in zone.emprises:
		connus[e.get("noeud")] = true
	for n in zone.get_children():
		if (n is StaticBody3D or n is Area3D) and not connus.has(n):
			zone.emprises.append({"pos": (n as Node3D).position, "rayon": 0.8, "nom": str(n.name), "noeud": null, "solide": true})
	if r.has("sentiers_portes"):
		neufs.append_array(_sentiers_portes(zone, r.sentiers_portes))
	for s in r.get("sentiers", []):
		neufs.append_array(_sentier(zone, s.get("points", []), float(s.get("largeur", 1.6)), _couleur(s.get("couleur"), Color(0.54, 0.46, 0.34))))
		await _souffler(zone)
	for o in r.get("reperes", []) + r.get("objets", []):
		var gene := _objet(zone, o)
		if gene != "":
			refus.append("%s %s (%s)" % [str(o.get("modele", "?")), str(o.get("pos", [])), gene])
		await _souffler(zone)
	var hasard := RandomNumberGenerator.new()
	hasard.seed = int(r.get("graine", 1))
	for g in r.get("groupes", []):
		refus.append_array(await _groupe(zone, g, hasard))
	for b in r.get("bosquets", []):
		refus.append_array(await _bosquets(zone, b, hasard))
	# Rien ne cache une entrée : les petits objets restés sur un sentier tout neuf s'en vont.
	_degager_sentiers(zone, neufs)
	zone.set_meta("disposition_refus", refus)
	if not refus.is_empty():
		push_warning("Disposition de %s : sans place pour %s" % [zone.scene_file_path, ", ".join(refus)])


## Vrai si un objet de rayon « rayon » tient en « pos » sans toucher un bâtiment, un arbre, une roche, un objet posé,
## un habitant, une arrivée ou (si « chemins ») un chemin.
static func libre(zone: Node3D, pos: Vector3, rayon: float, chemins := true) -> bool:
	return obstacle(zone, pos, rayon, chemins) == ""


## Ce qui gêne en « pos » (texte court), ou "" si la place est libre.
static func obstacle(zone: Node3D, pos: Vector3, rayon: float, chemins := true) -> String:
	var demi: float = zone.taille_terrain / 2.0 - 1.5
	if absf(pos.x) > demi or absf(pos.z) > demi:
		return "bord"
	if zone.pres_du_coeur(pos, rayon + 1.0):
		return "cœur"
	# « garder_libre » : [x, z, rayon] (une eau, le milieu d'une aire de combat, une clairière voulue vide).
	for g in regles(zone).get("garder_libre", []):
		if Vector2(pos.x - float(g[0]), pos.z - float(g[1])).length() < float(g[2]) + rayon:
			return "place gardée libre (%.0f, %.0f)" % [float(g[0]), float(g[1])]
	for e in zone.carte:
		if not e.has("pos"):
			continue
		var c: Vector3 = e.pos
		match str(e.type):
			"bati":
				var t: Vector2 = e.taille
				if absf(pos.x - c.x) < t.x / 2.0 + rayon and absf(pos.z - c.z) < t.y / 2.0 + rayon:
					return "bâti (%.1f, %.1f)" % [c.x, c.z]
			"bande":
				var t: Vector2 = e.taille
				if chemins and absf(pos.x - c.x) < t.x / 2.0 + rayon * 0.6 + 0.2 and absf(pos.z - c.z) < t.y / 2.0 + rayon * 0.6 + 0.2:
					return "chemin (%.1f, %.1f)" % [c.x, c.z]
			"arbre", "roche":
				if Vector2(pos.x - c.x, pos.z - c.z).length() < float(e.rayon) * 0.6 + rayon:
					return "%s (%.1f, %.1f)" % [e.type, c.x, c.z]
	for e in zone.emprises:
		if Vector2(pos.x - e.pos.x, pos.z - e.pos.z).length() < float(e.rayon) + rayon:
			return "%s (%.1f, %.1f)" % [e.nom, e.pos.x, e.pos.z]
	for n in zone.get_children():
		if n.get("lignes") != null and n.get("errance") != null:
			if Vector2(pos.x - n.position.x, pos.z - n.position.z).length() < rayon + 1.0 + float(n.errance):
				return "habitant %s" % n.get("nom")
			# Les étapes de sa routine (donnees/routines.json) restent libres aussi.
			var routine = Donnees.table("routines", "habitants").get(str(n.get("nom")), [])
			if routine is Dictionary:
				routine = routine.get("etapes", [])
			for etape in routine:
				var v: Array = etape.get("vers", [])
				if v.size() >= 2 and Vector2(pos.x - float(v[0]), pos.z - float(v[1])).length() < rayon + 0.8:
					return "routine de %s" % n.get("nom")
	for k in zone.points_arrivee:
		var p: Vector3 = zone.points_arrivee[k]
		if Vector2(pos.x - p.x, pos.z - p.z).length() < rayon + 2.5:
			return "arrivée %s" % k
	return ""


## Un objet nommé : {"modele", "pos": [x, z], "angle" (degrés), "hauteur", "solide", "batiment", "raison"}.
## « raison » dit pourquoi il est là (règle 5) ; le code ne la lit pas.
## Rend "" s'il est posé, sinon ce qui l'en empêche.
static func _objet(zone: Node3D, o: Dictionary) -> String:
	var p: Array = o.get("pos", [0.0, 0.0])
	var pos := Vector3(float(p[0]), 0.0, float(p[1]))
	var nom := str(o.get("modele", ""))
	var reglages := {}
	if o.has("hauteur"):
		reglages["hauteur"] = float(o.hauteur)
	var rayon := float(o.get("rayon", 0.6))
	# « souplesse » (mètres, 1,5 par défaut) : si la place est prise, l'objet cherche la plus proche libre autour.
	var chemins := not bool(o.get("sur_chemin", false))
	var gene := obstacle(zone, pos, rayon, chemins)
	var souplesse := float(o.get("souplesse", 1.5))
	var d := 0.5
	while gene != "" and d <= souplesse + 0.01:
		for k in 12:
			var essai := pos + Vector3(cos(TAU * k / 12.0), 0.0, sin(TAU * k / 12.0)) * d
			if obstacle(zone, essai, rayon, chemins) == "":
				pos = essai
				gene = ""
				break
		d += 0.5
	if gene != "":
		return "gêné par " + gene
	var angle := deg_to_rad(float(o.get("angle", 0.0)))
	var n: Node3D
	if bool(o.get("batiment", false)):
		n = zone._batiment(nom, pos, angle, _couleur(o.get("couleur"), Color(0.42, 0.30, 0.20)), reglages)
	else:
		n = zone._poser(nom, pos, angle, reglages, bool(o.get("solide", false)))
	if n and o.has("lumiere"):
		var l := OmniLight3D.new()
		l.light_color = _couleur(o.lumiere.get("couleur"), Color(1.0, 0.8, 0.5))
		l.light_energy = float(o.lumiere.get("energie", 1.5))
		l.omni_range = float(o.lumiere.get("portee", 8.0))
		l.position = Vector3(0.0, float(o.lumiere.get("hauteur", 3.0)), 0.0)
		n.add_child(l)
	return "" if n != null else "modèle absent"


## Un groupe en couches (règle 8) : {"nom", "centre": [x, z], "rayon", "couches": [{"modele", "nombre",
## "taille": [min, max], "couche": grand|moyen|petit, "anneau": [min, max], "ecart", "solide"}]}.
## « arbre » et « rocher » passent par les vrais arbres et rochers de la zone (collision, estompe, carte).
## Rend la liste de ce qui n'a pas trouvé de place.
static func _groupe(zone: Node3D, g: Dictionary, hasard: RandomNumberGenerator) -> Array:
	var c: Array = g.get("centre", [0.0, 0.0])
	var centre := Vector3(float(c[0]), 0.0, float(c[1]))
	var r := float(g.get("rayon", 4.0))
	var manque: Array = []
	for couche in g.get("couches", []):
		var sorte := str(couche.get("couche", "moyen"))
		var nom := str(couche.get("modele", ""))
		var anneau: Array = couche.get("anneau", ANNEAUX.get(sorte, [0.0, 1.0]))
		var ecart := float(couche.get("ecart", ECARTS.get(sorte, 0.8)))
		var taille: Array = couche.get("taille", [1.0, 1.0])
		var voulu := int(couche.get("nombre", 1))
		var poses := 0
		var essais := 0
		while poses < voulu and essais < voulu * 25:
			essais += 1
			var a := hasard.randf() * TAU
			var d := r * sqrt(hasard.randf_range(float(anneau[0]) ** 2, float(anneau[1]) ** 2))
			var pos := centre + Vector3(cos(a) * d, 0.0, sin(a) * d)
			await _souffler(zone)
			if not libre(zone, pos, ecart):
				continue
			var t := hasard.randf_range(float(taille[0]), float(taille[1]))
			match nom:
				"arbre":
					var feuille := _couleur(couche.get("feuillage"), Color(0.24, 0.42, 0.26))
					# « sorte » (P-243) : le modèle d'arbre imposé (« arbre_mort »…), sinon tiré du feuillage.
					zone._ajouter_arbre(pos, t, zone._materiau(Color(0.36, 0.26, 0.18)), zone._materiau(feuille), str(couche.get("sorte", "")))
				"rocher":
					zone._ajouter_roche(pos, t, zone._materiau(Color(0.52, 0.52, 0.55)))
				_:
					var n: Node3D = zone._poser(nom, pos, hasard.randf() * TAU, {"hauteur": t, "fixe": true}, bool(couche.get("solide", false)))
					if n == null:
						break
			poses += 1
		if poses < voulu:
			manque.append("%s : %s %d/%d" % [str(g.get("nom", "groupe")), nom, poses, voulu])
	return manque


## Bosquets répartis (règles 2 et 8) : {"nombre", "rayon": [min, max], "ecart_min" (entre deux centres),
## "zone": [xmin, zmin, xmax, zmax] (facultatif), "couches": comme un groupe}. Les centres sont tirés au hasard
## (graine du lieu) dans les places libres, loin des chemins ; chaque bosquet est un groupe en couches.
static func _bosquets(zone: Node3D, b: Dictionary, hasard: RandomNumberGenerator) -> Array:
	var demi: float = zone.taille_terrain / 2.0 - 3.0
	var cadre: Array = b.get("zone", [-demi, -demi, demi, demi])
	var rayons: Array = b.get("rayon", [3.0, 5.0])
	var ecart := float(b.get("ecart_min", 12.0))
	var voulu := int(b.get("nombre", 1))
	var centres: Array = []
	var manque: Array = []
	var essais := 0
	while centres.size() < voulu and essais < voulu * 40:
		essais += 1
		await _souffler(zone)
		var c := Vector3(hasard.randf_range(float(cadre[0]), float(cadre[2])), 0.0, hasard.randf_range(float(cadre[1]), float(cadre[3])))
		if not libre(zone, c, 2.0) or centres.any(func(o): return o.distance_to(c) < ecart):
			continue
		centres.append(c)
		var g := {"nom": "%s %d" % [str(b.get("nom", "bosquet")), centres.size()], "centre": [c.x, c.z],
			"rayon": hasard.randf_range(float(rayons[0]), float(rayons[1])), "couches": b.get("couches", [])}
		manque.append_array((await _groupe(zone, g, hasard)).filter(func(m): return bool(b.get("strict", false))))
	if centres.size() < voulu:
		manque.append("%s : %d/%d bosquets" % [str(b.get("nom", "bosquet")), centres.size(), voulu])
	return manque


## Règle 4 (sentiers secondaires) : de la porte de chaque maison au chemin principal le plus proche,
## un sentier plus étroit en L. {"modeles": [...], "largeur", "couleur", "chemin_min" (largeur d'un chemin principal)}.
static func _sentiers_portes(zone: Node3D, s: Dictionary) -> Array:
	var faits: Array = []
	var modeles: Array = s.get("modeles", [])
	var largeur := float(s.get("largeur", 1.6))
	var couleur := _couleur(s.get("couleur"), Color(0.54, 0.46, 0.34))
	var principaux: Array = zone.carte.filter(func(e): return str(e.get("type", "")) == "bande" \
		and minf((e.taille as Vector2).x, (e.taille as Vector2).y) >= float(s.get("chemin_min", 2.5)))
	for porte in zone.portes:
		if not modeles.is_empty() and not str(porte.modele) in modeles:
			continue
		var avant: Vector3 = porte.avant
		var d: Vector3 = porte.pos + avant * (float(porte.profondeur) / 2.0 + 0.2)
		var meilleur := Vector3.INF
		for e in principaux:
			var t: Vector2 = e.taille
			var q := Vector3(clampf(d.x, e.pos.x - t.x / 2.0, e.pos.x + t.x / 2.0), 0.0, clampf(d.z, e.pos.z - t.y / 2.0, e.pos.z + t.y / 2.0))
			if meilleur == Vector3.INF or d.distance_to(q) < d.distance_to(meilleur):
				meilleur = q
		if meilleur == Vector3.INF or d.distance_to(meilleur) < 0.6:
			continue
		var coude := Vector3(meilleur.x, 0.0, d.z) if absf(avant.x) >= absf(avant.z) else Vector3(d.x, 0.0, meilleur.z)
		faits.append_array(_sentier(zone, [[d.x, d.z], [coude.x, coude.z], [meilleur.x, meilleur.z]], largeur, couleur))
	return faits


## Un sentier : une suite de points [x, z] ; chaque tronçon devient une bande droite (en L si le tronçon est en biais).
## Rend les bandes faites ({pos, taille}).
static func _sentier(zone: Node3D, points: Array, largeur: float, couleur: Color) -> Array:
	var faites: Array = []
	for i in range(points.size() - 1):
		var a := Vector3(float(points[i][0]), 0.0, float(points[i][1]))
		var b := Vector3(float(points[i + 1][0]), 0.0, float(points[i + 1][1]))
		var legs: Array = [[a, b]]
		if absf(a.x - b.x) > 0.3 and absf(a.z - b.z) > 0.3:
			var coude := Vector3(b.x, 0.0, a.z)
			legs = [[a, coude], [coude, b]]
		for l in legs:
			var p: Vector3 = l[0]
			var q: Vector3 = l[1]
			if p.distance_to(q) < 0.3:
				continue
			var taille := Vector2(absf(p.x - q.x) + largeur, largeur) if absf(p.x - q.x) > absf(p.z - q.z) else Vector2(largeur, absf(p.z - q.z) + largeur)
			zone._ajouter_bande((p + q) / 2.0, taille, couleur)
			faites.append({"pos": (p + q) / 2.0, "taille": taille})
	return faites


## Règle 9 (rien ne cache une entrée) : les petits objets non solides restés sur un sentier tout neuf
## (un tonneau devant une porte) sont retirés.
static func _degager_sentiers(zone: Node3D, neufs: Array) -> void:
	var garde: Array = []
	for e in zone.emprises:
		var n = e.get("noeud")
		if n is Node3D and is_instance_valid(n) and not bool(e.get("solide", false)) and float(e.rayon) < 1.0 and _dans(neufs, e.pos, float(e.rayon) * 0.5):
			n.queue_free()
			continue
		garde.append(e)
	zone.emprises = garde


static func _dans(bandes: Array, pos: Vector3, marge: float) -> bool:
	for b in bandes:
		var t: Vector2 = b.taille
		if absf(pos.x - b.pos.x) < t.x / 2.0 + marge and absf(pos.z - b.pos.z) < t.y / 2.0 + marge:
			return true
	return false


static func _couleur(v, defaut: Color) -> Color:
	if v is Array and v.size() >= 3:
		return Color(float(v[0]), float(v[1]), float(v[2]))
	if v is String:
		return Color.from_string(v, defaut)
	return defaut
