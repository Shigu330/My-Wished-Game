extends SceneTree
## Relief sculpté (SUIVI P-110) : chaque zone qui a un relief dans donnees/relief.json est chargée
## comme dans son étage, puis on vérifie que le sol a vraiment du relief, qu'il revient à plat sur
## les bords, que ses pentes restent marchables (moins de 30°), que la collision suit le sol visible,
## que le décor, les arrivées, les bêtes et les marcheurs (Pas) sont posés dessus, et que les
## chemins sont peints dans le sol.
## Lancer : godot --headless --path . -s tests/test_relief.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const PENTE_MAX := 0.577  # tan(30°)

var echecs: PackedStringArray = []
var nb := 0
var Relief
var Vie
var Pas
var _a_tester: Array = []   # [nom, tronçon, étage]
var _zone: Node3D = null
var _cas: Array = []
var _image := 0
var _faux_etage: Node
var _plat: Node3D = null


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


func _initialize() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P._charge = true
	P.sans_rencontres = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/monde/zone_base.gd")._demarre = true
	Relief = load("res://scripts/monde/relief.gd")
	Vie = load("res://scripts/monde/vie.gd")
	Pas = load("res://scripts/monde/pas.gd")
	var zones: Dictionary = load("res://scripts/systeme/donnees.gd").valeur("relief", "zones", {})
	verifier("donnees/relief.json décrit au moins une zone (la clairière des cerfs)", zones.has("clairiere"), str(zones.keys()))
	var E = load("res://scripts/monde/etages.gd")
	for id_e in load("res://scripts/systeme/donnees.gd").valeur("etages", "etages", {}):
		var nb_relief := 0
		for t in E.troncons(id_e):
			var nom := str(t.scene).get_file().get_basename()
			if zones.has(nom):
				_a_tester.append([nom, t, str(id_e)])
				nb_relief += 1
		# Le sol plat de l'étage s'efface sous chaque tronçon à relief (sinon il couvre ses creux).
		verifier("%s : le sol plat laisse la place aux %d tronçons à relief" % [id_e, nb_relief],
			nb_relief <= load("res://scripts/monde/sol.gd").MAX_TROUS, "%d au plus" % load("res://scripts/monde/sol.gd").MAX_TROUS)
	var g := GDScript.new()
	g.source_code = "extends Node\nvar id_etage := \"\"\nfunc recharger_troncon(_a = null, _b = null) -> void:\n\tpass\nfunc teleporter(_a = null, _b = null) -> void:\n\tpass\n"
	g.reload()
	_faux_etage = g.new()
	root.add_child(_faux_etage)


func _process(_d: float) -> bool:
	_image += 1
	if _zone == null:
		if _a_tester.is_empty():
			print("%d tests, %d échec(s)" % [nb, echecs.size()])
			quit(1 if echecs.size() > 0 else 0)
			return false
		_cas = _a_tester.pop_front()
		var t: Dictionary = _cas[1]
		_faux_etage.id_etage = _cas[2]
		load("res://scripts/systeme/partie.gd").zone = str(t.scene)
		_zone = load(str(t.scene)).instantiate()
		_zone.etage_parent = _faux_etage
		_zone.id_troncon = str(t.id)
		_zone.position = t.origine
		root.add_child(_zone)
		# Un voisin sans relief, pour vérifier qu'il reste plat.
		for v in load("res://scripts/monde/etages.gd").troncons(_cas[2]):
			if Relief.donnees_de(str(v.scene).get_file().get_basename()).is_empty() and v.origine.distance_to(t.origine) < 61.0:
				_plat = load(str(v.scene)).instantiate()
				_plat.etage_parent = _faux_etage
				_plat.id_troncon = str(v.id)
				_plat.position = v.origine
				root.add_child(_plat)
				break
		_image = 0
		return false
	if _image < 12:
		return false
	_verifier_zone()
	_zone.queue_free()
	_zone = null
	if _plat:
		_plat.queue_free()
		_plat = null
	return false


func _verifier_zone() -> void:
	var nom: String = _cas[0]
	var r: Node3D = _zone.get_node_or_null("Relief")
	verifier("%s : le relief est construit" % nom, r != null)
	if r == null:
		return
	var demi: float = _zone.taille_terrain / 2.0
	# 1. Du vrai relief.
	var haut := -INF
	var bas := INF
	var pente_max := 0.0
	var ou_pente := Vector3.ZERO
	var x := -demi
	while x <= demi:
		var z := -demi
		while z <= demi:
			var h: float = r.hauteur_locale(Vector3(x, 0, z))
			haut = maxf(haut, h)
			bas = minf(bas, h)
			var pe: float = r.pente_locale(Vector3(x, 0, z))
			if pe > pente_max:
				pente_max = pe
				ou_pente = Vector3(x, 0, z)
			z += 0.5
		x += 0.5
	verifier("%s : du vrai relief (plus de 1 m entre le haut et le bas)" % nom, haut - bas >= 1.0, "de %.2f à %.2f m" % [bas, haut])
	verifier("%s : toutes les pentes restent marchables (moins de 30°)" % nom, pente_max < PENTE_MAX,
		"%.0f° en (%.1f, %.1f)" % [rad_to_deg(atan(pente_max)), ou_pente.x, ou_pente.z])
	# 2. À plat sur les bords : raccord sans marche avec les voisins.
	var ecart_bord := 0.0
	var k := -demi
	while k <= demi:
		for p in [Vector3(k, 0, -demi), Vector3(k, 0, demi), Vector3(-demi, 0, k), Vector3(demi, 0, k)]:
			ecart_bord = maxf(ecart_bord, absf(r.hauteur_locale(p)))
		k += 0.5
	verifier("%s : le sol revient à plat sur les bords" % nom, ecart_bord < 0.02, "%.3f m" % ecart_bord)
	verifier("%s : hors du relief (au voisin), le sol reste à 0" % nom,
		_plat == null or absf(Relief.hauteur_monde(_plat.global_position + Vector3(3, 0, 4))) < 0.001)
	# 3. La collision suit le sol visible ; la boîte du sol plat est coupée.
	var esp := _zone.get_world_3d().direct_space_state
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 42
	var pire := 0.0
	var manques := 0
	for i in 60:
		var l := Vector3(hasard.randf_range(-demi + 1, demi - 1), 0, hasard.randf_range(-demi + 1, demi - 1))
		var g: Vector3 = _zone.to_global(l)
		var q := PhysicsRayQueryParameters3D.create(g + Vector3(0, 10, 0), g - Vector3(0, 10, 0), Relief.COUCHE)
		var res := esp.intersect_ray(q)
		if res.is_empty():
			manques += 1
			continue
		pire = maxf(pire, absf(res.position.y - Relief.hauteur_monde(g)))
	verifier("%s : la collision du relief est sous chaque point" % nom, manques == 0, "%d manqué(s)" % manques)
	verifier("%s : la collision suit la hauteur du sol (à 12 cm près)" % nom, pire < 0.12, "%.3f m" % pire)
	var boite_active := false
	for c in _zone.get_node("Sol").get_children():
		if c is CollisionShape3D and not (c as CollisionShape3D).disabled:
			boite_active = true
	verifier("%s : la boîte du sol plat ne coupe plus les creux" % nom, not boite_active)
	# 4. Un corps qui tombe sur le relief (comme le héros) s'y pose.
	var corps := CharacterBody3D.new()
	corps.collision_mask = 1 | Relief.COUCHE
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	corps.add_child(cs)
	_zone.add_child(corps)
	var sommet := _sommet(r, demi)
	corps.position = sommet + Vector3(0, 3, 0)
	corps.move_and_collide(Vector3(0, -8, 0))
	verifier("%s : un corps tombé sur une colline s'y pose" % nom, absf(corps.position.y - r.hauteur_locale(sommet)) < 0.2,
		"%.2f contre %.2f" % [corps.position.y, r.hauteur_locale(sommet)])
	corps.queue_free()
	# 5. Le décor est posé sur le sol (ni en l'air, ni enfoncé de plus de 30 cm).
	var en_l_air: PackedStringArray = []
	var vus := 0
	for n in _zone.get_children():
		if not n is StaticBody3D or n.name == "Sol" or n.name == "Terrain":
			continue
		if not (n.is_in_group("estompable") or n.has_meta("coffre")):
			continue
		vus += 1
		var p: Vector3 = n.position
		var h: float = r.hauteur_locale(p)
		# Jamais en l'air ; enfoncé au plus jusqu'au point le plus bas sous son emprise (un long mur).
		if p.y > h + 0.02 or p.y < minf(h - 0.3, r._hauteur_pied(n) - 0.02):
			en_l_air.append("%s (%.0f, %.0f) à %.2f pour un sol à %.2f" % [n.name, p.x, p.z, p.y, h])
	verifier("%s : arbres, rochers et coffres sont posés sur le sol (%d vus)" % [nom, vus], vus >= 1 and en_l_air.is_empty(),
		"; ".join(en_l_air.slice(0, 4)))
	var arrivees_ok := true
	for a in _zone.points_arrivee:
		var pa: Vector3 = _zone.points_arrivee[a]
		if absf(pa.y - r.hauteur_locale(pa) - 1.0) > 0.01:
			arrivees_ok = false
	verifier("%s : les points d'arrivée sont à 1 m au-dessus du sol" % nom, arrivees_ok)
	# 6. Les chemins sont peints dans le sol, les bandes plates cachées.
	var bandes_visibles := 0
	var bandes := 0
	for n in _zone.get_children():
		if n.has_meta("bande"):
			bandes += 1
			if n.visible:
				bandes_visibles += 1
	verifier("%s : les chemins plats sont remplacés par des chemins peints" % nom, bandes_visibles == 0, "%d/%d visibles" % [bandes_visibles, bandes])
	var peint := 1.0 if bandes == 0 else 0.0
	var mi: MeshInstance3D = r.get_node_or_null("SolRelief")
	if mi:
		var arr: Array = mi.mesh.surface_get_arrays(0)
		var couleurs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		for e in _zone.carte:
			if str(e.get("type", "")) == "bande":
				var c: Vector3 = e.pos
				var n2 := int(round(_zone.taille_terrain / Relief.PAS_VISUEL)) + 1
				var ix := int(round((c.x + demi) / Relief.PAS_VISUEL))
				var iz := int(round((c.z + demi) / Relief.PAS_VISUEL))
				peint = couleurs[iz * n2 + ix].b
				break
	verifier("%s : le milieu d'un chemin est peint en chemin" % nom, peint > 0.9, "%.2f" % peint)
	# 7. Ce qui vient après le décor : herbes et bêtes (Vie), marcheurs (Pas).
	var h2 := RandomNumberGenerator.new()
	h2.seed = 7
	var pire_vie := 0.0
	for i in 30:
		var p2: Vector3 = Vie._point_libre(_zone, h2, 1.0)
		if p2.x != INF:
			pire_vie = maxf(pire_vie, absf(p2.y - r.hauteur_locale(p2)))
	verifier("%s : herbes, fleurs et bêtes naissent sur le sol" % nom, pire_vie < 0.001, "%.3f m" % pire_vie)
	# Un marcheur part du sommet et descend (dans la première direction sans mur), puis remonte.
	var marcheur := Node3D.new()
	_zone.add_child(marcheur)
	var fait := 0.0
	var ecart := 0.0
	for kd in 8:
		var dir := Vector3(cos(TAU * kd / 8.0), 0, sin(TAU * kd / 8.0))
		marcheur.position = Vector3(sommet.x, r.hauteur_locale(sommet), sommet.z)
		fait = 0.0
		ecart = 0.0
		for sens in [1.0, -1.0]:
			for i in 40:
				fait += Pas.avancer(marcheur, dir * 0.12 * sens).length()
				ecart = maxf(ecart, absf(marcheur.position.y - r.hauteur_locale(marcheur.position)))
		if fait > 6.0:
			break
	verifier("%s : un marcheur (Pas) descend et remonte une colline sans la heurter" % nom, fait > 6.0, "%.1f m faits" % fait)
	verifier("%s : il reste sur le sol en marchant" % nom, ecart < 0.15, "%.2f m d'écart" % ecart)
	marcheur.queue_free()


## Le point le plus haut du relief (loin des bords).
func _sommet(r: Node3D, demi: float) -> Vector3:
	var meilleur := Vector3.ZERO
	var h := -INF
	var x := -demi + 8.0
	while x <= demi - 8.0:
		var z := -demi + 8.0
		while z <= demi - 8.0:
			var v: float = r.hauteur_locale(Vector3(x, 0, z))
			# Pas sur un mur ni un bâtiment : on veut le sol nu.
			if v > h and not _zone._pres_du_bati(Vector3(x, 0, z), 1.5):
				h = v
				meilleur = Vector3(x, 0, z)
			z += 1.0
		x += 1.0
	return meilleur
