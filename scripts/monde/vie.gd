extends RefCounted
## La vie des zones, en formes simples et gratuites : herbes, fleurs, oiseaux qui tournent,
## papillons, lucioles, bêtes paisibles qui se promènent, et la lisière au-delà des bords
## (arbres serrés, rochers, sol qui continue) pour que la carte ne finisse pas dans le vide.
## Chaque zone règle les quantités dans sa variable « vie » (voir zone_base.gd).

const Silhouettes := preload("res://scripts/monde/silhouettes.gd")
const Modeles := preload("res://scripts/monde/modeles.gd")
const Faune := preload("res://scripts/monde/faune.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")

## Réglages par défaut d'une zone en plein air.
const DEFAUT := {
	"herbes": 520, "fleurs": 70, "plantes": 40, "oiseaux": 2, "papillons": 5, "lucioles": 0, "betes": 2,
	"lisiere": true, "couleur_herbe": Color(0.30, 0.46, 0.26), "couleur_feuillage": Color(0.22, 0.38, 0.25),
	"couleur_feuillage_2": Color(0.28, 0.44, 0.27), "fleurs_couleurs": [Color(0.95, 0.92, 0.80), Color(0.95, 0.78, 0.32), Color(0.70, 0.55, 0.88)],
}


static func reglages(zone) -> Dictionary:
	var r := DEFAUT.duplicate()
	var propres: Dictionary = zone.get("vie") if zone.get("vie") is Dictionary else {}
	for k in propres:
		r[k] = propres[k]
		# Données JSON (zones sauvages, mods) : une couleur arrive en texte « #rrggbb ».
		if str(k).begins_with("couleur") and r[k] is String and Color.html_is_valid(r[k]):
			r[k] = Color.html(r[k])
	return r


## Peuple la zone. hasard : graine fixe, pour que la zone soit la même à chaque fois.
## etale : une étape par image (tronçon chargé en marchant), pour ne pas faire d'à-coup.
static func peupler(zone: Node3D, graine: int, etale := false) -> void:
	var r := reglages(zone)
	# Préréglage graphique : moins d'herbes et de fleurs sur les machines modestes.
	var dens: float = load("res://scripts/systeme/options.gd").densite_vegetation()
	for k in ["herbes", "fleurs", "plantes"]:
		r[k] = int(round(float(r[k]) * dens))
	var h := RandomNumberGenerator.new()
	h.seed = graine
	var etapes: Array = []
	if r.lisiere:
		etapes.append(["lisière", func(): _lisiere(zone, r, h)])
	etapes.append(["herbes", func(): await _herbes(zone, r, h)])
	etapes.append(["fleurs", func(): await _fleurs(zone, r, h)])
	etapes.append(["plantes", func(): await _plantes(zone, r, h)])
	for i in int(r.oiseaux):
		etapes.append(["oiseau", func(): _faune(zone, r, h, true)])
	etapes.append(["insectes", func():
		for i in int(r.papillons):
			_papillon(zone, r, h)
		for i in int(r.lucioles):
			_luciole(zone, h)])
	for i in int(r.betes):
		etapes.append(["bête", func(): _faune(zone, r, h, false)])
	var detail: PackedStringArray = []
	for e in etapes:
		if etale and (not is_instance_valid(zone) or not zone.is_inside_tree()):
			return
		var t0 := Time.get_ticks_usec()
		var attente: int = zone.get("_souffle_attente") if zone.get("_souffle_attente") != null else 0
		await e[1].call()
		if not is_instance_valid(zone):
			return
		var attendu: int = (zone.get("_souffle_attente") if zone.get("_souffle_attente") != null else 0) - attente
		detail.append("%s %.1f" % [e[0], (Time.get_ticks_usec() - t0 - attendu) / 1000.0])
		if etale:
			await zone.get_tree().process_frame
	if is_instance_valid(zone):
		Journal.info("Mesure vie %s (ms) : %s." % [zone.name, ", ".join(detail)])


# --- Placement ---

## Correction P-161 : dans un tronçon bâti en marchant, herbes, fleurs et plantes se posent aussi par paquets
## (zone_base.souffler) ; ailleurs rien ne change.
static func _souffler(zone: Node) -> void:
	if is_instance_valid(zone) and zone.has_method("souffler"):
		await zone.souffler()


## Un point libre du sol : hors des chemins, des bâtiments et loin des bords.
static func _point_libre(zone, h: RandomNumberGenerator, marge := 2.0) -> Vector3:
	var demi: float = zone.taille_terrain / 2.0 - marge
	for essai in 12:
		var p := Vector3(h.randf_range(-demi, demi), 0.0, h.randf_range(-demi, demi))
		if _libre(zone, p):
			# Sur un relief, le point est posé sur le sol.
			if zone.has_method("hauteur_locale"):
				p.y = zone.hauteur_locale(p)
			return p
	return Vector3(INF, 0, INF)


static func _libre(zone, p: Vector3) -> bool:
	for e in zone.carte:
		if not e.has("pos"):
			continue
		var c: Vector3 = e.pos
		match e.type:
			"bande", "bati":
				var t: Vector2 = e.taille
				if absf(p.x - c.x) < t.x / 2.0 + 0.3 and absf(p.z - c.z) < t.y / 2.0 + 0.3:
					return false
			"arbre", "roche":
				if Vector2(p.x - c.x, p.z - c.z).length() < float(e.rayon) * 0.6:
					return false
			"poste":
				if Vector2(p.x - c.x, p.z - c.z).length() < float(e.rayon):
					return false
	return true


static func _multi(zone: Node3D, mesh: Mesh, transforms: Array, retenir := false) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if retenir:
		# Les places restent lisibles sans rendu (en test headless, le MultiMesh ne les garde pas).
		mi.set_meta("exemplaires", transforms.duplicate())
	zone.add_child(mi)


## Pose un modèle du catalogue en MultiMesh : « places » = [[variante, transformation], …].
## Rend faux si le modèle manque (l'appelant garde ses formes simples).
static func _multi_modele(zone: Node3D, nom: String, places: Array, reglages := {}) -> bool:
	var nb := Modeles.nb_variantes(nom)
	if nb == 0:
		return false
	var reg := reglages.duplicate()
	reg["estompable"] = false
	var par_variante: Array = []
	for v in nb:
		par_variante.append([])
	for p in places:
		par_variante[int(p[0]) % nb].append(p[1])
	for v in nb:
		if par_variante[v].is_empty():
			continue
		for paire in Modeles.maillages(nom, v, reg):
			var local: Transform3D = paire[1]
			var liste: Array = []
			for t in par_variante[v]:
				liste.append((t as Transform3D) * local)
			_multi(zone, paire[0], liste, bool(reglages.get("retenir", false)))
	return true


## Désaturation d'après une couleur de zone : le vert franc reste vert, la cendre grise.
static func _gris_de(c: Color) -> float:
	return clampf((0.32 - c.s) / 0.22, 0.0, 0.9)


# --- Sol : herbes et fleurs ---

static func _herbes(zone: Node3D, r: Dictionary, h: RandomNumberGenerator) -> void:
	if Modeles.existe("herbe"):
		var places: Array = []
		for i in int(r.herbes):
			await _souffler(zone)
			var p := _point_libre(zone, h, 1.0)
			if p.x == INF:
				continue
			var s := h.randf_range(0.7, 1.3)
			places.append([h.randi(), Transform3D(Basis(Vector3.UP, h.randf() * TAU).scaled(Vector3.ONE * s), p)])
		_multi_modele(zone, "herbe", places, {"gris": _gris_de(r.couleur_herbe)})
		return
	var touffe := CylinderMesh.new()
	touffe.top_radius = 0.0
	touffe.bottom_radius = 0.07
	touffe.height = 0.38
	touffe.radial_segments = 3
	touffe.rings = 1
	touffe.material = Silhouettes.materiau(r.couleur_herbe, false)
	var liste: Array = []
	for i in int(r.herbes):
		await _souffler(zone)
		var p := _point_libre(zone, h, 1.0)
		if p.x == INF:
			continue
		# Une touffe = trois brins penchés.
		for k in 3:
			var b := Basis(Vector3.UP, h.randf() * TAU) * Basis(Vector3.RIGHT, h.randf_range(-0.35, 0.35))
			var s := h.randf_range(0.7, 1.3)
			liste.append(Transform3D(b.scaled(Vector3(1, s, 1)), p + Vector3(h.randf_range(-0.12, 0.12), 0.17 * s, h.randf_range(-0.12, 0.12))))
	_multi(zone, touffe, liste)


static func _fleurs(zone: Node3D, r: Dictionary, h: RandomNumberGenerator) -> void:
	var couleurs: Array = r.fleurs_couleurs
	if couleurs.is_empty() or int(r.fleurs) <= 0:
		return
	if Modeles.existe("fleurs"):
		var places: Array = []
		for i in int(r.fleurs):
			await _souffler(zone)
			var p := _point_libre(zone, h, 1.5)
			if p.x == INF:
				continue
			var s := h.randf_range(0.8, 1.2)
			places.append([h.randi(), Transform3D(Basis(Vector3.UP, h.randf() * TAU).scaled(Vector3.ONE * s), p)])
		_multi_modele(zone, "fleurs", places, {"gris": _gris_de(r.couleur_herbe) * 0.6})
		return
	var par_couleur: Array = []
	for c in couleurs:
		par_couleur.append([])
	for i in int(r.fleurs):
		await _souffler(zone)
		var p := _point_libre(zone, h, 1.5)
		if p.x == INF:
			continue
		var k := h.randi_range(0, couleurs.size() - 1)
		# Petits bouquets de 2 à 4 fleurs.
		for n in h.randi_range(2, 4):
			par_couleur[k].append(Transform3D(Basis(), p + Vector3(h.randf_range(-0.3, 0.3), 0.22, h.randf_range(-0.3, 0.3))))
	for k in couleurs.size():
		var s := SphereMesh.new()
		s.radius = 0.06
		s.height = 0.09
		s.radial_segments = 6
		s.rings = 3
		s.material = Silhouettes.materiau(couleurs[k], false)
		_multi(zone, s, par_couleur[k])


## Buissons, fougères, champignons et cailloux semés hors des chemins.
static func _plantes(zone: Node3D, r: Dictionary, h: RandomNumberGenerator) -> void:
	var gris := _gris_de(r.couleur_herbe)
	var sortes := {"buisson": [], "fougere": [], "champignons": [], "caillou": []}
	for i in int(r.plantes):
		await _souffler(zone)
		var p := _point_libre(zone, h, 2.0)
		if p.x == INF or (zone.has_method("pres_du_coeur") and zone.pres_du_coeur(p, 2.0)):
			continue
		var tirage := h.randf()
		var sorte := "buisson" if tirage < 0.35 else ("fougere" if tirage < 0.7 else ("champignons" if tirage < 0.85 else "caillou"))
		var s := h.randf_range(0.75, 1.35)
		sortes[sorte].append([h.randi(), Transform3D(Basis(Vector3.UP, h.randf() * TAU).scaled(Vector3.ONE * s), p)])
	for sorte in sortes:
		_multi_modele(zone, sorte, sortes[sorte], {"gris": gris * (0.3 if sorte == "caillou" else 1.0)})


# --- Lisière : ce qu'on voit au-delà des bords ---

static func _lisiere(zone: Node3D, r: Dictionary, h: RandomNumberGenerator) -> void:
	var demi: float = zone.taille_terrain / 2.0
	var cotes: Array = zone.cotes_exterieurs()
	if cotes.is_empty():
		return
	var tronc := CylinderMesh.new()
	tronc.top_radius = 0.16
	tronc.bottom_radius = 0.24
	tronc.height = 1.6
	tronc.radial_segments = 7
	tronc.material = Silhouettes.materiau(Color(0.34, 0.25, 0.18))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 2.8
	cone.radial_segments = 8
	var cone_2 := cone.duplicate() as CylinderMesh
	cone.material = Silhouettes.materiau(r.couleur_feuillage)
	cone_2.material = Silhouettes.materiau(r.couleur_feuillage_2)
	var roche := SphereMesh.new()
	roche.radius = 0.8
	roche.height = 1.0
	roche.radial_segments = 7
	roche.rings = 4
	roche.material = Silhouettes.materiau(Color(0.48, 0.48, 0.50))
	var troncs: Array = []
	var cones: Array = []
	var cones_2: Array = []
	var roches: Array = []
	var sol_mat := Silhouettes.materiau((zone.couleur_sol as Color).darkened(0.12), false)
	for cote in cotes:
		# Le sol continue sur 14 m au-delà du bord (dans un étage, son sol continu s'en charge).
		var bande := MeshInstance3D.new()
		var plan := PlaneMesh.new()
		# Le long d'un bord, on ne déborde aux coins que si l'autre côté est aussi dans le vide
		# (sinon on empiéterait sur le tronçon voisin).
		var bouts := ["ouest", "est"] if cote == "nord" or cote == "sud" else ["nord", "sud"]
		var avant: float = 14.0 if bouts[0] in cotes else 0.0
		var apres: float = 14.0 if bouts[1] in cotes else 0.0
		var long: float = zone.taille_terrain + avant + apres
		plan.size = Vector2(long, 14.0) if cote == "nord" or cote == "sud" else Vector2(14.0, long)
		plan.material = sol_mat
		bande.mesh = plan
		bande.position = _hors(cote, demi + 7.0, (apres - avant) / 2.0) + Vector3(0.0, -0.03, 0.0)
		if zone.get("etage_parent") == null:
			zone.add_child(bande)
		else:
			bande.free()
		# Trois rangs d'arbres serrés, en quinconce.
		var k := -demi - minf(avant, 6.0)
		while k <= demi + minf(apres, 6.0) - 1.3:
			for rang in 3:
				var d := demi + 1.6 + rang * 2.6 + h.randf_range(-0.6, 0.6)
				var p := _hors(cote, d, k + (1.3 if rang % 2 == 1 else 0.0) + h.randf_range(-0.5, 0.5))
				var t := h.randf_range(0.8, 1.35)
				var b := Basis(Vector3.UP, h.randf() * TAU).scaled(Vector3.ONE * t)
				troncs.append(Transform3D(b, p + Vector3(0.0, 0.8 * t, 0.0)))
				(cones if h.randf() < 0.6 else cones_2).append(Transform3D(b, p + Vector3(0.0, 2.6 * t, 0.0)))
				if h.randf() < 0.12:
					var rs := h.randf_range(0.5, 1.2)
					roches.append(Transform3D(Basis().scaled(Vector3(rs, rs * 0.7, rs)), _hors(cote, demi + 0.9, k + 1.0) + Vector3(0.0, 0.2, 0.0)))
			k += 2.6
	# Vrais arbres du catalogue s'il y en a : feuillus et pins, ou bois mort dans la cendre.
	var gris := _gris_de(r.couleur_feuillage)
	var arbres: Array = []
	var pins: Array = []
	for i in troncs.size():
		var t: Transform3D = troncs[i]
		var base := Transform3D(t.basis, Vector3(t.origin.x, 0.0, t.origin.z))
		(arbres if i % 3 != 0 else pins).append([h.randi(), base])
	var avec_modeles := false
	if gris > 0.4:
		avec_modeles = _multi_modele(zone, "arbre_mort", arbres, {"gris": gris, "hauteur": 5.0}) \
			and _multi_modele(zone, "arbre_tordu", pins, {"gris": gris, "hauteur": 5.5})
	else:
		avec_modeles = _multi_modele(zone, "arbre", arbres, {"hauteur": 5.0}) \
			and _multi_modele(zone, "pin", pins, {"hauteur": 6.5})
	if avec_modeles:
		var pierres: Array = []
		for t in roches:
			pierres.append([h.randi(), Transform3D((t as Transform3D).basis, (t as Transform3D).origin - Vector3(0.0, 0.2, 0.0))])
		_multi_modele(zone, "rocher", pierres, {"hauteur": 1.2})
		return
	_multi(zone, tronc, troncs)
	_multi(zone, cone, cones)
	_multi(zone, cone_2, cones_2)
	_multi(zone, roche, roches)


## Murets de rochers le long d'un bord fermé qui donne sur un tronçon voisin (SUIVI P-74) :
## sans eux, le mur invisible coupait un sol qui continue (« bloqué par rien »).
## segments : [[cote, debut, fin], …] le long du bord, en mètres.
static func murets(zone: Node3D, segments: Array) -> void:
	if segments.is_empty():
		return
	var demi: float = zone.taille_terrain / 2.0
	var h := RandomNumberGenerator.new()
	h.seed = hash(str(zone.get("id_troncon")) + "murets")
	var places: Array = []
	for s in segments:
		var k: float = float(s[1]) + 0.7
		while k <= float(s[2]) - 0.3:
			var t := h.randf_range(0.9, 1.3)
			var b := Basis(Vector3.UP, h.randf() * TAU).scaled(Vector3(t * 1.2, t, t * 1.2))
			places.append([h.randi(), Transform3D(b, _hors(str(s[0]), demi - 0.4, k))])
			k += 1.5
	# Sans les modèles (fichiers LFS absents : seul le pointeur est là), rien n'est posé : on retombe sur des sphères.
	var avant := zone.get_child_count()
	if _multi_modele(zone, "rocher", places, {"hauteur": 1.8, "retenir": true}) and zone.get_child_count() > avant:
		return
	var roche := SphereMesh.new()
	roche.radius = 0.9
	roche.height = 1.8
	roche.radial_segments = 8
	roche.rings = 5
	roche.material = Silhouettes.materiau(Color(0.46, 0.45, 0.43))
	var liste: Array = []
	for p in places:
		var t2: Transform3D = p[1]
		liste.append(Transform3D(t2.basis, t2.origin + Vector3(0.0, 0.6, 0.0)))
	_multi(zone, roche, liste, true)


## Point à la distance « d » du centre, du côté « cote », décalé de « k » le long du bord.
static func _hors(cote: String, d: float, k: float) -> Vector3:
	match cote:
		"nord":
			return Vector3(k, 0.0, -d)
		"sud":
			return Vector3(k, 0.0, d)
		"ouest":
			return Vector3(-d, 0.0, k)
	return Vector3(d, 0.0, k)


# --- Bêtes et petites vies ---

## Un papillon qui volette près du sol.
static func _aura_flore(b: Node3D, h: RandomNumberGenerator, haut: float) -> void:
	var pivot := Node3D.new()
	pivot.position.y = haut * 0.55
	b.add_child(pivot)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.85, 0.40)
	mat.emission_enabled = true
	mat.emission = Color(0.45, 0.85, 0.40)
	mat.emission_energy_multiplier = 1.4
	for k in 5:
		var f := MeshInstance3D.new()
		var q := BoxMesh.new()
		q.size = Vector3(0.09, 0.015, 0.05)
		q.material = mat
		f.mesh = q
		var a := TAU * k / 5.0
		f.position = Vector3(cos(a), h.randf_range(-0.2, 0.25), sin(a)) * maxf(0.45, haut * 0.5)
		pivot.add_child(f)
	var t := pivot.create_tween().set_loops()
	t.tween_property(pivot, "rotation:y", TAU, 5.0).from(0.0)


static func _papillon(zone: Node3D, r: Dictionary, h: RandomNumberGenerator) -> void:
	var p := _point_libre(zone, h, 3.0)
	if p.x == INF:
		return
	var pivot := Node3D.new()
	pivot.position = p + Vector3(0.0, 0.8, 0.0)
	zone.add_child(pivot)
	var pap := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.10)
	var couleurs: Array = r.fleurs_couleurs
	var m := StandardMaterial3D.new()
	m.albedo_color = couleurs[h.randi_range(0, couleurs.size() - 1)] if not couleurs.is_empty() else Color.WHITE
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	pap.mesh = q
	pap.position = Vector3(h.randf_range(0.8, 1.8), 0.0, 0.0)
	pap.rotation.x = -PI / 2.0
	pivot.add_child(pap)
	var bat := pap.create_tween().set_loops()
	bat.tween_property(pap, "scale:x", 0.2, 0.12)
	bat.tween_property(pap, "scale:x", 1.0, 0.12)
	var tour := pivot.create_tween().set_loops()
	tour.tween_property(pivot, "rotation:y", TAU, h.randf_range(5.0, 9.0)).from(0.0)
	var monte := pivot.create_tween().set_loops()
	monte.tween_property(pivot, "position:y", pivot.position.y + 0.4, 1.3).set_trans(Tween.TRANS_SINE)
	monte.tween_property(pivot, "position:y", pivot.position.y, 1.3).set_trans(Tween.TRANS_SINE)


## Une luciole : un point de lumière qui flotte (Montée, sous-bois).
static func _luciole(zone: Node3D, h: RandomNumberGenerator) -> void:
	var demi: float = zone.taille_terrain / 2.0 - 4.0
	var l := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.05
	s.height = 0.1
	s.radial_segments = 6
	s.rings = 3
	s.material = Silhouettes.lumineux(Color(0.85, 1.0, 0.6), 3.0)
	l.mesh = s
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var base := Vector3(h.randf_range(-demi, demi), h.randf_range(0.6, 3.0), h.randf_range(-demi, demi))
	l.position = base
	zone.add_child(l)
	var t := l.create_tween().set_loops()
	for k in 3:
		t.tween_property(l, "position", base + Vector3(h.randf_range(-1.5, 1.5), h.randf_range(-0.5, 0.8), h.randf_range(-1.5, 1.5)), h.randf_range(1.5, 3.0)).set_trans(Tween.TRANS_SINE)
	t.tween_property(l, "position", base, 2.0).set_trans(Tween.TRANS_SINE)


## Faune sauvage par défaut : [animal, tempérament, niveau min, niveau max] (niveaux du document
## de l'étage 1). Une zone donne les siennes avec vie.faune_sol et vie.faune_air ; une espèce
## répétée dans la liste y est plus fréquente.
const FAUNE_SOL := [
	["renard_roux", "predateur", 2, 4], ["sanglier", "predateur", 2, 5], ["ecureuil_roux", "proie", 2, 4],
	["ecureuil_roux", "proie", 2, 4],
]
const FAUNE_AIR := [["chouette_effraie", "neutre", 3, 6], ["martinet_noir", "proie", 2, 4]]
## Un individu sur dix est déjà éveillé dans sa forme Flore (plus fort, plus rare).
const PART_EVEILLES := 0.1


## XP d'une bête de la faune (groupes.json › rencontres › xp_faune).
static func _xp_faune(niveau: int, eveille: bool) -> int:
	var r: Dictionary = Donnees.valeur("groupes", "rencontres", {}).get("xp_faune", {})
	var xp := float(r.get("base", 6)) + float(r.get("par_niveau", 4)) * niveau
	return maxi(1, int(xp * (float(r.get("eveille", 1.5)) if eveille else 1.0)))


## Une bête sauvage : elle se promène, et la toucher lance le combat (on peut l'apprivoiser).
## Les insectes restent du décor ; tout le reste se combat.
static func _faune(zone: Node3D, r: Dictionary, h: RandomNumberGenerator, volant: bool) -> void:
	var id := "faune_%d" % h.randi()
	var liste: Array = r.get("faune_air" if volant else "faune_sol", FAUNE_AIR if volant else FAUNE_SOL)
	# Une liste vide : aucune bête de ce genre ici (ex. pas d'oiseau de l'élément de l'étage).
	if liste.is_empty():
		return
	var choix: Array = liste[h.randi() % liste.size()]
	var animal: String = choix[0]
	var temperament: String = choix[1] if choix.size() > 1 else "neutre"
	var niveau := h.randi_range(int(choix[2]) if choix.size() > 2 else 1, int(choix[3]) if choix.size() > 3 else 3)
	var eveille := h.randf() < PART_EVEILLES
	var points: Array = []
	var p0 := _point_libre(zone, h, 5.0)
	if p0.x == INF:
		return
	points.append(p0)
	for k in 3:
		var p := p0 + Vector3(h.randf_range(-7.0, 7.0), 0.0, h.randf_range(-7.0, 7.0))
		var demi: float = zone.taille_terrain / 2.0 - 3.0
		p.x = clampf(p.x, -demi, demi)
		p.z = clampf(p.z, -demi, demi)
		points.append(p)
	if id in Partie.ennemis_vaincus or id in Partie.sauvages_partis:
		return
	var modele: Node3D = Modeles.instancier(animal, h.randi())
	if modele == null:
		return
	var fiche := Donnees.entree("animaux", "animaux", animal)
	var nom := str(fiche.get("nom", animal.capitalize()))
	if eveille:
		nom = str(fiche.get("eveils", {}).get("flore", nom))
	var groupe := "faune_%s_%d%s" % [animal, niveau, "_flore" if eveille else ""]
	if Donnees.entree("groupes", "groupes", groupe).is_empty():
		var bete := {"animal": animal, "niveau": niveau}
		if eveille:
			bete["eveil"] = "flore"
		Donnees.ajouter("groupes", "groupes", groupe, {
			"nom": "%s sauvage" % nom, "couleur": "#5fa356" if eveille else "#b07a3a", "sauvage": true, "niveau_fixe": true,
			"xp": _xp_faune(niveau, eveille), "menace": "faible" if niveau <= 2 else "moderee", "max": 1,
			"ennemis": [bete],
		})
	var b := Node3D.new()
	b.name = "Faune_" + animal
	b.position = p0
	b.set_meta("id_ennemi", id)
	b.add_child(modele)
	b.set_script(Faune)
	b.set("zone", zone)
	b.set("modele", modele)
	b.set("id_rencontre", id)
	b.set("groupe", groupe)
	b.set("points", points)
	b.set("temperament", temperament)
	b.set("espece", animal)
	b.set("vole", volant)
	b.set("vitesse", 1.8 if volant else (1.4 if temperament != "predateur" else 1.7))
	# Nom et niveau, lisibles de près seulement.
	var etiquette := Label3D.new()
	etiquette.text = "%s · niv. %d" % [nom, niveau]
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	var haut := float(Modeles.entree(animal).get("hauteur", 1.0))
	etiquette.position.y = (1.15 if volant else 0.0) + haut + 0.45
	etiquette.font_size = 30
	etiquette.outline_size = 10
	etiquette.pixel_size = 0.006
	etiquette.modulate = Color(0.95, 0.62, 0.52) if temperament == "predateur" else Color(0.95, 0.90, 0.78)
	if eveille:
		# Forme Flore : nom vert, et des feuilles qui tournent autour de la bête.
		etiquette.modulate = Color(0.62, 0.92, 0.55)
		_aura_flore(b, h, haut + (1.15 if volant else 0.0))
	etiquette.outline_modulate = Color(0.08, 0.09, 0.12, 0.9)
	etiquette.visibility_range_end = 8.0
	etiquette.visibility_range_end_margin = 2.0
	etiquette.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	b.add_child(etiquette)
	zone.add_child(b)
	if "carte" in zone:
		zone.carte.append({"type": "ennemi", "noeud": b, "texte": "%s (niv. %d)" % [nom, niveau], "sauvage": true})
