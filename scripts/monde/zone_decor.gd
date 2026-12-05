extends "res://scripts/monde/zone_socle.gd"
## Zone, couche 2 : le décor (sol, ambiance, bordures, arbres, roches, bâtiments, objets posés, terrain). Voir zone_socle.gd.


func _creer_ambiance() -> void:
	var env := Environment.new()
	# Voûte de cristal de l'étage (la tour est enterrée : ce « ciel » est son plafond lumineux) ; la lumière ambiante en vient.
	# Chaque étage peut avoir sa lumière (etages.json › ambiance).
	var amb: Dictionary = {}
	if get("id_etage") != null:
		amb = Etages.etage(str(get("id_etage"))).get("ambiance", {})
	# Ciel de cristal à facettes, qui pâlit quand la tour souffre (voir ciel.gd).
	var ciel = load("res://scripts/monde/ciel.gd").materiau(amb, str(get("id_etage")) if get("id_etage") != null else "")
	var sky := Sky.new()
	sky.sky_material = ciel
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.45, 0.45, 0.55)
	env.ambient_light_energy = 0.5
	env.ambient_light_sky_contribution = 0.7
	# Tons, éclat, occlusion et brume : réglages communs avec l'arène (P-37).
	Rendu.regler(env, amb)
	load("res://scripts/systeme/options.gd").regler_environnement(env)
	var monde := WorldEnvironment.new()
	monde.environment = env
	add_child(monde)

	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	Rendu.regler_soleil(soleil, amb)
	# Ombres nettes près du héros, encore présentes plus loin.
	soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	soleil.directional_shadow_max_distance = 60.0
	soleil.directional_shadow_blend_splits = true
	soleil.shadow_bias = 0.05
	add_child(soleil)
	# Style de l'étage (etages.json › style, planche de style J0) : lumière basse et teintée, brume, palette, grain.
	Rendu.regler_style(self, env, soleil, Rendu.style_etage(str(get("id_etage")) if get("id_etage") != null else ""))


func _creer_sol() -> void:
	var sol := StaticBody3D.new()
	sol.name = "Sol"
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(taille_terrain, 1.0, taille_terrain)
	forme.shape = boite
	forme.position.y = -0.5
	sol.add_child(forme)

	add_child(sol)
	# Dans un étage, le sol visible est celui de l'étage (continu d'une zone à l'autre).
	if etage_parent != null:
		return
	var visuel := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(taille_terrain + 28.0, taille_terrain + 28.0)
	plan.subdivide_width = 4
	plan.subdivide_depth = 4
	plan.material = load("res://scripts/monde/sol.gd").materiau_sol(
		[{"centre": Vector2.ZERO, "demi": taille_terrain / 2.0, "couleur": couleur_sol, "feuilles": 0.3}], couleur_sol.darkened(0.12))
	visuel.mesh = plan
	sol.add_child(visuel)


func _ajouter_bordures() -> void:
	# Murs invisibles au bord du terrain, coupés là où un tronçon voisin s'ouvre.
	var demi := taille_terrain / 2.0
	var ouvertures: Array = _ouvertures.duplicate()
	ouvertures.append_array(_bords_partages())
	# Dans un étage, un côté sans lisière (un tronçon voisin derrière) mais fermé : on voit le mur.
	var sans_lisiere: Array = []
	if etage_parent != null:
		var ext := cotes_exterieurs()
		for cote in ["nord", "sud", "ouest", "est"]:
			if not cote in ext:
				sans_lisiere.append(cote)
	var murets: Array = []
	for cote in ["nord", "sud", "ouest", "est"]:
		var segments := [[-demi, demi]]
		for o in ouvertures:
			if o.cote != cote:
				continue
			var reste := []
			for seg in segments:
				var a: float = o.centre - o.largeur / 2.0
				var b: float = o.centre + o.largeur / 2.0
				if b <= seg[0] or a >= seg[1]:
					reste.append(seg)
					continue
				if a > seg[0]:
					reste.append([seg[0], a])
				if b < seg[1]:
					reste.append([b, seg[1]])
			segments = reste
		for seg in segments:
			var longueur: float = seg[1] - seg[0]
			var milieu: float = (seg[0] + seg[1]) / 2.0
			if longueur < 0.05:
				continue
			var mur := StaticBody3D.new()
			var forme := CollisionShape3D.new()
			var boite := BoxShape3D.new()
			match cote:
				"nord", "sud":
					boite.size = Vector3(longueur, 4.0, 1.0)
					mur.position = Vector3(milieu, 2.0, -demi if cote == "nord" else demi)
				_:
					boite.size = Vector3(1.0, 4.0, longueur)
					mur.position = Vector3(-demi if cote == "ouest" else demi, 2.0, milieu)
			forme.shape = boite
			mur.add_child(forme)
			add_child(mur)
			if cote in sans_lisiere:
				murets.append([cote, seg[0], seg[1]])
	Vie.murets(self, murets)


## Dans un étage, les bords collés à un autre tronçon restent ouverts sur toute leur longueur :
## on passe d'une zone à l'autre partout, pas seulement par le chemin.
func _bords_partages() -> Array:
	var liste: Array = []
	if etage_parent == null:
		return liste
	var demi := taille_terrain / 2.0
	for cote in ["nord", "sud", "ouest", "est"]:
		if cote in bords_fermes:
			continue
		var debut := INF
		var k := -demi
		while k <= demi + 0.01:
			var local := Vector3(k, 0.0, -demi - 0.6) if cote == "nord" else (Vector3(k, 0.0, demi + 0.6) if cote == "sud" \
				else (Vector3(-demi - 0.6, 0.0, k) if cote == "ouest" else Vector3(demi + 0.6, 0.0, k)))
			var voisin := Etages.troncon_a(etage_parent.id_etage, position + local)
			var libre: bool = not voisin.is_empty() and str(voisin.get("id", "")) != id_troncon
			if libre and debut == INF:
				debut = k
			if (not libre or k + 1.0 > demi + 0.01) and debut != INF:
				var fin := k if libre else k - 1.0
				liste.append({"cote": cote, "centre": (debut + fin) / 2.0, "largeur": fin - debut + 1.2})
				debut = INF
			k += 1.0
	return liste


## Les côtés qui donnent sur le vide (aucun tronçon voisin en leur milieu) : la lisière y pousse.
func cotes_exterieurs() -> Array:
	var liste: Array = []
	var demi := taille_terrain / 2.0
	for cote in ["nord", "sud", "ouest", "est"]:
		if etage_parent == null:
			liste.append(cote)
			continue
		var local := Vector3(0.0, 0.0, -demi - 0.6) if cote == "nord" else (Vector3(0.0, 0.0, demi + 0.6) if cote == "sud" \
			else (Vector3(-demi - 0.6, 0.0, 0.0) if cote == "ouest" else Vector3(demi + 0.6, 0.0, 0.0)))
		var voisin := Etages.troncon_a(etage_parent.id_etage, position + local)
		if voisin.is_empty() or str(voisin.get("id", "")) == id_troncon:
			liste.append(cote)
	return liste


## « sorte_voulue » (P-243, couche « sorte » de disposition.json) : impose le modèle au lieu de le tirer du feuillage.
func _ajouter_arbre(pos: Vector3, taille: float, tronc_mat: Material, feuille_mat: Material, sorte_voulue := "") -> void:
	if pres_du_coeur(pos, 4.0):
		return
	taille *= ECHELLE_ARBRES
	var arbre := StaticBody3D.new()
	arbre.position = pos
	# Vrai arbre du catalogue : feuillu ou pin, bois mort ou tordu quand le feuillage est cendre.
	var feuilles := _couleur_de(feuille_mat)
	var gris := clampf((0.32 - feuilles.s) / 0.22, 0.0, 0.9)
	var graine := hash(Vector2i(roundi(pos.x * 10.0), roundi(pos.z * 10.0)))
	var sorte := ("arbre_mort" if graine % 3 != 0 else "arbre_tordu") if gris > 0.4 else ("arbre" if graine % 3 != 0 else "pin")
	if sorte_voulue != "":
		sorte = sorte_voulue
	var hauteur := 5.6 * taille * (1.15 if sorte == "pin" else 1.0)
	var modele := Modeles.instancier(sorte, graine / 3, {"hauteur": hauteur, "gris": gris})
	if modele:
		modele.rotation.y = float(graine % 628) / 100.0
		arbre.add_child(modele)
		var col_m := CollisionShape3D.new()
		var forme_m := CylinderShape3D.new()
		forme_m.radius = maxf(0.22 * taille, 0.25)
		forme_m.height = 2.0
		col_m.shape = forme_m
		col_m.position.y = 1.0
		arbre.add_child(col_m)
		arbre.add_to_group("estompable")
		var t: Vector3 = modele.get_meta("taille")
		arbre.set_meta("rayon_estompe", maxf(t.x, t.z) * 0.45)
		arbre.set_meta("hauteur_estompe", t.y)
		add_child(arbre)
		carte.append({"type": "arbre", "pos": pos, "rayon": maxf(t.x, t.z) * 0.4, "couleur": feuilles})
		return
	var tronc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.18 * taille
	cyl.bottom_radius = 0.25 * taille
	cyl.height = 1.6 * taille
	cyl.material = _estompable(tronc_mat)
	tronc.mesh = cyl
	tronc.position.y = 0.8 * taille
	arbre.add_child(tronc)
	var feuillage := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.95 * taille
	cone.height = 2.6 * taille
	cone.material = _estompable(feuille_mat)
	feuillage.mesh = cone
	feuillage.position.y = 2.6 * taille
	arbre.add_child(feuillage)
	var col := CollisionShape3D.new()
	var cyl_col := CylinderShape3D.new()
	cyl_col.radius = maxf(0.3 * taille, 0.25)
	cyl_col.height = 2.0
	col.shape = cyl_col
	col.position.y = 1.0
	arbre.add_child(col)
	# La caméra l'estompe s'il passe entre elle et le héros (voir camera_suivi.gd).
	arbre.add_to_group("estompable")
	arbre.set_meta("rayon_estompe", 0.95 * taille)
	arbre.set_meta("hauteur_estompe", 3.9 * taille)
	add_child(arbre)
	carte.append({"type": "arbre", "pos": pos, "rayon": 0.95 * taille, "couleur": _couleur_de(feuille_mat)})


## Un rocher se contourne : on ne le traverse pas (SUIVI P-75). Les petits cailloux restent franchissables.
func _corps_roche(pos: Vector3, rayon: float) -> void:
	if rayon < 0.5:
		return
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = rayon * 0.7
	cyl.height = maxf(rayon * 1.2, 0.8)
	forme.shape = cyl
	forme.position.y = cyl.height / 2.0
	corps.add_child(forme)
	corps.position = pos
	add_child(corps)


func _ajouter_roche(pos: Vector3, rayon: float, mat: Material) -> void:
	if pres_du_coeur(pos, 2.0):
		return
	var graine := hash(Vector2i(roundi(pos.x * 10.0), roundi(pos.z * 10.0)))
	var modele := Modeles.instancier("rocher", graine, {"hauteur": rayon * 1.3})
	_corps_roche(pos, rayon)
	if modele:
		modele.position = pos + Vector3(0.0, -0.08, 0.0)
		modele.rotation.y = float(graine % 628) / 100.0
		add_child(modele)
		carte.append({"type": "roche", "pos": pos, "rayon": rayon, "couleur": _couleur_de(mat)})
		return
	var roche := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = rayon
	sphere.height = rayon * 1.2
	sphere.material = mat
	roche.mesh = sphere
	roche.position = pos + Vector3(0.0, rayon * 0.3, 0.0)
	add_child(roche)
	carte.append({"type": "roche", "pos": pos, "rayon": rayon, "couleur": _couleur_de(mat)})


## Pose un modèle du catalogue (donnees/modeles.json) à « pos », tourné de « angle » (radians).
## « solide » : on ne passe pas au travers. Rend le nœud, ou null si le modèle manque.
## Dans un lieu qui a des règles de disposition (donnees/disposition.json), l'objet tourne et change un peu de taille
## (règle 10, sans grille) ; « fixe » dans les réglages l'en dispense.
func _poser(nom: String, pos: Vector3, angle := 0.0, reglages := {}, solide := false) -> Node3D:
	var modele := Modeles.instancier(nom, hash(Vector2i(roundi(pos.x * 10.0), roundi(pos.z * 10.0))), reglages)
	if modele == null:
		return null
	var v := Disposition.variation(self, nom, pos, bool(reglages.get("batiment", false)), reglages)
	angle += v.x
	if not is_equal_approx(v.y, 1.0):
		modele.scale *= v.y
		modele.set_meta("taille", (modele.get_meta("taille") as Vector3) * v.y)
	var t: Vector3 = modele.get_meta("taille")
	var noeud: Node3D = modele
	if solide or bool(Modeles.entree(nom).get("estompable", false)):
		var corps := StaticBody3D.new()
		corps.add_child(modele)
		noeud = corps
		if solide and bool(Modeles.entree(nom).get("tronc", false)):
			# P-242 : un arbre solide arrête au tronc, comme ceux de la lisière (_ajouter_arbre), et non sur toute sa
			# couronne : la boîte d'un grand chêne Meshy couvrait le haut de la colline et la Pierre des cerfs.
			# P-243 : la forme suit le pied visible (Modeles.contour_pied) ; le cylindre reste le repli.
			var col_t := CollisionShape3D.new()
			var pied := Modeles.contour_pied(modele, 3.0)
			if pied.is_empty():
				var cyl := CylinderShape3D.new()
				cyl.radius = maxf(0.04 * t.y, 0.25)
				cyl.height = 2.0
				col_t.shape = cyl
				col_t.position.y = 1.0
			else:
				var convexe := ConvexPolygonShape3D.new()
				convexe.points = pied
				col_t.shape = convexe
			corps.add_child(col_t)
		elif solide:
			var col := CollisionShape3D.new()
			var boite := BoxShape3D.new()
			boite.size = Vector3(t.x * 0.9, maxf(t.y, 1.5), t.z * 0.9)
			col.shape = boite
			col.position.y = boite.size.y / 2.0
			corps.add_child(col)
		if bool(Modeles.entree(nom).get("estompable", false)) or bool(reglages.get("estompable", false)):
			corps.add_to_group("estompable")
			corps.set_meta("rayon_estompe", maxf(t.x, t.z) * 0.55)
			corps.set_meta("hauteur_estompe", t.y)
	noeud.position = pos
	noeud.rotation.y = angle
	add_child(noeud)
	emprises.append({"pos": pos, "rayon": maxf(t.x, t.z) * 0.5, "nom": nom, "noeud": noeud, "solide": solide})
	return noeud


## Une clôture du catalogue (« palissade », « barriere »…) de « a » à « b » : des tronçons du modèle posés bout à
## bout, étirés en longueur pour tomber juste. Rend le nombre de tronçons posés (0 sans modèle :
## l'appelant garde ses formes simples). Décor seul : l'appelant garde ses collisions (SUIVI P-173).
func _cloture(nom: String, a: Vector3, b: Vector3, reglages := {}) -> int:
	var longueur := Vector2(b.x - a.x, b.z - a.z).length()
	if longueur < 0.2:
		return 0
	var essai := Modeles.instancier(nom, 0, reglages)
	if essai == null:
		return 0
	var largeur: float = (essai.get_meta("taille") as Vector3).x
	essai.free()
	if largeur <= 0.01:
		return 0
	var n := maxi(1, roundi(longueur / largeur))
	var etirement := longueur / (n * largeur)
	var angle := atan2(b.x - a.x, b.z - a.z) - PI / 2.0
	for k in n:
		var m := Modeles.instancier(nom, k, reglages)
		if m == null:
			return k
		m.position = a.lerp(b, (k + 0.5) / n)
		m.rotation.y = angle
		m.scale.x = etirement
		add_child(m)
	return n


## Un bâtiment du catalogue : solide, estompable, marqué sur la carte.
func _batiment(nom: String, pos: Vector3, angle: float, couleur: Color, reglages := {}) -> Node3D:
	var n := _poser(nom, pos, angle, reglages.merged({"batiment": true}), true)
	if n:
		# La caméra ne passe pas dedans : elle avance devant (on verrait l'intérieur des murs).
		n.set_meta("bloque_camera", true)
		var t: Vector3 = (n.get_child(0) as Node3D).get_meta("taille")
		var r := Basis(Vector3.UP, angle)
		var dx := absf((r * Vector3(t.x, 0, 0)).x) + absf((r * Vector3(0, 0, t.z)).x)
		var dz := absf((r * Vector3(t.x, 0, 0)).z) + absf((r * Vector3(0, 0, t.z)).z)
		_marquer_bati(pos, Vector2(dx, dz), couleur)
		# L'avant d'un bâtiment du catalogue regarde +Z une fois tourné de « angle » (la porte).
		portes.append({"pos": pos, "avant": r * Vector3.BACK, "profondeur": t.z, "modele": nom})
	return n


## é19 (P-240) : un modèle du catalogue mis à la taille exacte d'une forme simple, pour l'habiller.
## « taille » : largeur (x), hauteur (y) et profondeur (z) voulues, en mètres, dans le repère du modèle (son avant
## regarde +Z) ; un axe à 0 ou moins suit les autres (même facteur). Le modèle est posé au sol, centré en « pos »
## (local à « parent »), tourné de « angle ». Décor seul : l'appelant garde ses collisions. Rend null sans modèle
## (l'appelant garde alors ses formes simples, le repli).
func _modele_ajuste(nom: String, parent: Node3D, pos: Vector3, angle: float, taille: Vector3, reglages := {}) -> Node3D:
	var m := Modeles.instancier(nom, 0, reglages.merged({"centrer": true}))
	if m == null:
		return null
	m.scale = facteurs_ajustes(m.get_meta("taille") as Vector3, taille)
	m.position = pos
	m.rotation.y = angle
	m.set_meta("habille", nom)
	parent.add_child(m)
	return m


## Facteurs d'échelle par axe pour passer de la taille « t » à la taille « voulu » ; un axe voulu à 0 ou moins
## prend la moyenne des autres facteurs (1 s'il n'y en a aucun).
## é19 : le lit (1,1 × 2,1 m) ne doit pas entrer dans le mur des trophées (2,6 × 0,8 m, tourné vers −Z) :
## s'il le chevauche, il recule vers la pièce (−Z), juste devant le mur.
static func lit_hors_du_mur(lit: Vector3, mur: Vector3) -> Vector3:
	var demi_x := 1.3 + 0.55 + 0.1
	var demi_z := 0.4 + 1.05 + 0.1
	if absf(lit.x - mur.x) < demi_x and absf(lit.z - mur.z) < demi_z:
		lit.z = mur.z - demi_z
	return lit


static func facteurs_ajustes(t: Vector3, voulu: Vector3) -> Vector3:
	var f := Vector3.ZERO
	var somme := 0.0
	var n := 0
	for i in 3:
		if voulu[i] > 0.0 and t[i] > 0.0001:
			f[i] = voulu[i] / t[i]
			somme += f[i]
			n += 1
	var moyen := somme / n if n > 0 else 1.0
	for i in 3:
		if f[i] <= 0.0:
			f[i] = moyen
	return f


## Cache les formes simples d'un nœud (MeshInstance3D, lui et ses enfants) quand un modèle les habille ;
## les collisions et les lumières restent.
static func cacher_formes(n: Node) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).visible = false
	for c in n.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).visible = false


func _ajouter_bande(centre: Vector3, taille: Vector2, couleur: Color) -> void:
	# Bande de sol colorée (chemin, route), sans collision.
	var bande := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = taille
	# Couleur des chemins de l'étage (T-2) : tirée vers le brun du sous-bois et assombrie, si l'étage le demande.
	var id_etage := str(etage_parent.get("id_etage")) if etage_parent != null and etage_parent.get("id_etage") != null else ""
	var materiaux = load("res://scripts/monde/sol.gd")
	plan.material = materiaux.materiau_chemin(materiaux.couleur_chemin(couleur, id_etage), taille)
	bande.mesh = plan
	bande.position = centre + Vector3(0.0, 0.01, 0.0)
	# Sur un relief, le chemin est peint dans le sol à la place (relief.gd).
	bande.set_meta("bande", true)
	add_child(bande)
	carte.append({"type": "bande", "pos": centre, "taille": taille, "couleur": couleur})


## Un objet qu'on lit ou qu'on examine, pour qu'un lieu ait un corps :
## "stele" (pierre gravée aux runes de cristal), "table" (table, lettre et bougie),
## "panneau" (poteau indicateur), "pupitre" (livre ouvert). tourne : angle autour de Y.
func _objet_a_lire(type: String, pos: Vector3, tourne := 0.0) -> Node3D:
	var corps := StaticBody3D.new()
	corps.position = pos
	corps.rotation.y = tourne
	var bois := _materiau(Color(0.42, 0.30, 0.19))
	var bois_sombre := _materiau(Color(0.28, 0.20, 0.13))
	var pierre := _materiau(Color(0.55, 0.55, 0.58))
	var papier := _materiau(Color(0.93, 0.89, 0.78), false)
	var runes := StandardMaterial3D.new()
	runes.albedo_color = Color(0.62, 0.89, 0.88)
	runes.emission_enabled = true
	runes.emission = Color(0.62, 0.89, 0.88)
	runes.emission_energy_multiplier = 1.4
	var rayon_col := 0.5
	match type:
		"stele":
			_piece(corps, BoxMesh, Vector3(0.9, 1.5, 0.3), Vector3(0.0, 0.75, 0.0), pierre)
			_piece(corps, PrismMesh, Vector3(0.9, 0.35, 0.3), Vector3(0.0, 1.67, 0.0), pierre)
			_piece(corps, BoxMesh, Vector3(1.2, 0.2, 0.5), Vector3(0.0, 0.1, 0.0), pierre)
			for k in 4:
				_piece(corps, BoxMesh, Vector3(0.5 - (k % 2) * 0.18, 0.06, 0.02), Vector3(0.0, 0.6 + k * 0.22, 0.16), runes)
		"table":
			# é19 : la table Meshy à la place des planches (repli sans modèle).
			if _modele_ajuste("table", corps, Vector3.ZERO, 0.0, Vector3(1.6, 0.8, 0.9)) == null:
				_piece(corps, BoxMesh, Vector3(1.6, 0.08, 0.9), Vector3(0.0, 0.78, 0.0), bois)
				for x in [-0.7, 0.7]:
					for z in [-0.36, 0.36]:
						_piece(corps, BoxMesh, Vector3(0.08, 0.76, 0.08), Vector3(x, 0.38, z), bois_sombre)
			var lettre := _piece(corps, BoxMesh, Vector3(0.32, 0.01, 0.24), Vector3(-0.2, 0.83, 0.05), papier)
			lettre.rotation.y = 0.3
			_piece(corps, CylinderMesh, Vector3(0.04, 0.03, 0.04), Vector3(-0.12, 0.845, 0.08), _materiau(Color(0.62, 0.12, 0.14), false))
			_piece(corps, CylinderMesh, Vector3(0.05, 0.18, 0.05), Vector3(0.5, 0.91, -0.2), papier)
			var flamme := StandardMaterial3D.new()
			flamme.albedo_color = Color(1.0, 0.8, 0.4)
			flamme.emission_enabled = true
			flamme.emission = Color(1.0, 0.7, 0.3)
			flamme.emission_energy_multiplier = 2.5
			_piece(corps, SphereMesh, Vector3(0.04, 0.07, 0.04), Vector3(0.5, 1.04, -0.2), flamme)
			rayon_col = 0.8
		"panneau":
			# é19 : le poteau indicateur Meshy (flèches dans son plan XY, comme l'ancienne planche).
			if _modele_ajuste("panneau", corps, Vector3.ZERO, 0.0, Vector3(0.0, 2.0, 0.0)) == null:
				_piece(corps, CylinderMesh, Vector3(0.08, 1.8, 0.08), Vector3(0.0, 0.9, 0.0), bois_sombre)
				_piece(corps, BoxMesh, Vector3(1.0, 0.35, 0.06), Vector3(0.2, 1.5, 0.0), bois)
			rayon_col = 0.2
		"pupitre":
			_piece(corps, CylinderMesh, Vector3(0.1, 1.0, 0.1), Vector3(0.0, 0.5, 0.0), bois_sombre)
			var dessus := _piece(corps, BoxMesh, Vector3(0.6, 0.05, 0.45), Vector3(0.0, 1.05, 0.0), bois)
			dessus.rotation.x = -0.4
			var livre := _piece(corps, BoxMesh, Vector3(0.5, 0.04, 0.36), Vector3(0.0, 1.1, 0.02), papier)
			livre.rotation.x = -0.4
			rayon_col = 0.35
	var col := CollisionShape3D.new()
	var f := CylinderShape3D.new()
	f.radius = rayon_col
	f.height = 1.2
	col.shape = f
	col.position.y = 0.6
	corps.add_child(col)
	add_child(corps)
	_marquer_bati(pos, Vector2.ONE * rayon_col * 2.0, Color(0.55, 0.55, 0.58), true)
	return corps


## Un morceau de forme simple (BoxMesh, CylinderMesh, PrismMesh, SphereMesh) de taille « t ».
func _piece(parent: Node3D, genre, t: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh: PrimitiveMesh = genre.new()
	if mesh is CylinderMesh:
		mesh.top_radius = t.x
		mesh.bottom_radius = t.z
		mesh.height = t.y
	elif mesh is SphereMesh:
		mesh.radius = t.x
		mesh.height = t.y * 2.0
	else:
		mesh.size = t
	mesh.material = mat
	m.mesh = mesh
	m.position = pos
	parent.add_child(m)
	return m


## Obstacles et énigme de la zone, d'après terrain.json (zone = nom du script de zone).
func _terrain_zone() -> void:
	var zone := _nom_zone()
	for id in Terrain.obstacles_de(zone):
		var o: Dictionary = Donnees.entree("terrain", "obstacles", id)
		var p0: Array = o.get("pos", [0, 0])
		_obstacle_element(id, Vector3(float(p0[0]), 0.0, float(p0[1])), str(o.get("element", "feu")), o.get("contenu", {}))
	for id in Terrain.enigmes_de(zone):
		_enigme_vasques(id, Donnees.entree("terrain", "enigmes", id))
