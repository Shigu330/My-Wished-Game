extends "res://scripts/monde/zone_ennemis.gd"
## Zone, couche 6 : la tour réveillée (Échos des gardiens, Fosse sans fond, Cœur des racines) et le Foyer. Voir zone_socle.gd.


func _reveil_zone() -> void:
	if not Rencontres.reveil_actif():
		return
	var zone := _nom_zone()
	var echos: Dictionary = Donnees.valeur("reveil", "echos", {})
	for g in echos:
		var e: Dictionary = echos[g]
		if str(e.get("zone", "")) != zone:
			continue
		var p0: Array = e.get("pos", [0, 0])
		var voulu := Vector3(float(p0[0]), float(e.get("y", 0.0)), float(p0[1]))
		_echo_gardien(str(g), voulu if e.get("exact", false) else _place_terrain(voulu, 2.0))
	var fo: Dictionary = Donnees.valeur("reveil", "fosse", {})
	if str(fo.get("zone", "")) == zone:
		var pf: Array = fo.get("pos", [0, 0])
		_fosse_sans_fond(_place_terrain(Vector3(float(pf[0]), 0.0, float(pf[1])), 2.0))
	# Cœur des racines : dans le tronçon de l'étage le plus proche de la racine maîtresse.
	var ra: Dictionary = Donnees.valeur("reveil", "racines", {})
	if etage_parent != null and str(etage_parent.id_etage) == str(ra.get("etage", "etage_1")):
		var c := Etages.coeur(str(etage_parent.id_etage))
		var proche := ""
		var d_min := INF
		for t in Etages.troncons(str(etage_parent.id_etage)):
			var d := Vector2(t.origine.x - c.pos.x, t.origine.z - c.pos.z).length() if not c.is_empty() else INF
			if d < d_min:
				d_min = d
				proche = str(t.id)
		if proche == id_troncon:
			_coeur_des_racines(int(ra.get("elements", 7)))


## Une colonne de lumière pâle, aux couleurs d'un élément (Écho, Fosse sans fond, Cœur des racines).
func _colonne_echo(pos: Vector3, coul: Color, hauteur := 3.2) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	add_child(n)
	var lum := StandardMaterial3D.new()
	lum.albedo_color = Color(coul.lightened(0.3), 0.35)
	lum.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lum.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lum.cull_mode = BaseMaterial3D.CULL_DISABLED
	_piece(n, CylinderMesh, Vector3(0.7, hauteur, 0.9), Vector3(0.0, hauteur / 2.0, 0.0), lum)
	var coeur := StandardMaterial3D.new()
	coeur.albedo_color = coul
	coeur.emission_enabled = true
	coeur.emission = coul
	coeur.emission_energy_multiplier = 1.6
	var cristal := _piece(n, SphereMesh, Vector3(0.3, 0.45, 0.0), Vector3(0.0, 1.5, 0.0), coeur)
	cristal.scale = Vector3(1.0, 1.5, 1.0)
	var t := create_tween().set_loops()
	t.tween_property(cristal, "position:y", 1.8, 1.6).set_trans(Tween.TRANS_SINE)
	t.tween_property(cristal, "position:y", 1.5, 1.6).set_trans(Tween.TRANS_SINE)
	var parts := EvolutionVisuel._particules(n, Vector3(0.0, 0.6, 0.0), 16, 2.0, [Color(coul, 0.8), Color(1.0, 1.0, 1.0, 0.4)], 0.07, 0.7, Vector2(0.2, 0.6))
	parts.emitting = true
	return n


## Écho d'un gardien : on choisit de l'affronter ; sa condition est dite avant le combat.
func _echo_gardien(g: String, pos: Vector3) -> void:
	var groupe := Donnees.entree("groupes", "groupes", "echo_" + g)
	if groupe.is_empty():
		return
	var apaise := str(Partie.drapeaux.get("echo_" + g, "")) == "apaise"
	var elt := str(Donnees.entree("gardiens", "gardiens", "sort_" + g).get("element", "neutre"))
	_colonne_echo(pos, Elements.couleur(elt).lerp(Color(0.85, 0.95, 1.0), 0.6 if apaise else 0.2))
	_marquer_bati(pos, Vector2(1.6, 1.6), Color(0.62, 0.89, 0.88), true)
	var nom := str(groupe.get("nom", "Écho"))
	var cond := str(groupe.get("echo", {}).get("condition", {}).get("texte", ""))
	_ajouter_lieu(nom, PackedStringArray(), pos + Vector3(0.0, 0.0, 1.2), "E : approcher", func():
		if apaise or str(Partie.drapeaux.get("echo_" + g, "")) == "apaise":
			await _dire(nom, ["L'Écho est apaisé. Il passe à travers toi comme un souvenir, sans colère."])
			return
		await _dire(nom, ["Une forme de lumière reprend les gestes du gardien, plus vite, plus fort. Elle ne t'a pas oublié.",
			"Pour l'apaiser, il faut la vaincre %s. Sinon, elle se dissipe et reviendra." % cond])
		var k := await _demander_choix(nom, "Affronter l'Écho ? Il est d'un rang au-dessus de ton équipe.", ["Affronter l'Écho", "Plus tard"], true)
		if k == 0:
			lancer_rencontre("echo_" + g, "echo_" + g), 1.8)


## Fosse sans fond : des manches enchaînées, les blessures gardées ; se reposer arrête la série.
func _fosse_sans_fond(pos: Vector3) -> void:
	_colonne_echo(pos, Color(0.82, 0.30, 0.20), 2.6)
	_marquer_bati(pos, Vector2(1.6, 1.6), Color(0.64, 0.23, 0.16), true)
	_ajouter_lieu("La Fosse sans fond", PackedStringArray(), pos + Vector3(0.0, 0.0, 1.2), "E : descendre", func():
		var m := int(Partie.drapeaux.get("fosse_sf_manche", 0))
		var record := int(Partie.drapeaux.get("fosse_sf_record", 0))
		await _dire("La Fosse sans fond", ["Sous l'arène, un puits de combat que l'Empire avait muré. La foule y descend encore, plus bas à chaque manche.",
			"Les blessures restent d'une manche à l'autre. Se reposer met fin à la série. Manche suivante : %d. Record : %d." % [m + 1, record]])
		var k := await _demander_choix("La Fosse sans fond", "Descendre pour la manche %d ?" % (m + 1), ["Descendre", "Remonter"], true)
		if k == 0:
			lancer_rencontre("fosse_sans_fond", "fosse_sans_fond"), 1.8)


## Cœur des racines : sous la racine maîtresse de l'étage 1. Il ne s'ouvre qu'à une équipe
## dont les bêtes parlent les 7 éléments (pouvoirs de terrain).
func _coeur_des_racines(besoin: int) -> void:
	if coeur_local == Vector3.INF:
		return
	if "coeur_des_racines" in Partie.ennemis_vaincus:
		return
	var dir := -Vector3(coeur_local.x, 0.0, coeur_local.z).normalized()
	var pos := coeur_local + dir * (rayon_coeur + 2.5)
	pos.y = 0.0
	if absf(pos.x) > taille_terrain / 2.0 - 2.0 or absf(pos.z) > taille_terrain / 2.0 - 2.0:
		return
	_colonne_echo(pos, Color(0.36, 0.78, 0.45), 4.0)
	_ajouter_lieu("Racine maîtresse", PackedStringArray(), pos + Vector3(0.0, 0.0, 0.0), "E : poser la main", func():
		var parles := Terrain.elements_parles()
		if parles.size() < besoin:
			await _dire("Racine maîtresse", ["L'écorce bat sous ta paume, très lentement. Quelque chose écoute, tout au fond.",
				"Tes bêtes parlent %d élément(s) sur %d. La racine attend qu'on lui parle toutes les langues de la tour." % [parles.size(), besoin]])
			return
		await _dire("Racine maîtresse", ["Tes bêtes parlent, chacune dans sa langue. La racine répond, et s'ouvre.",
			"Ce qui dort sous la tour depuis les bâtisseurs se lève. Rien ne t'oblige à descendre."])
		var k := await _demander_choix("Racine maîtresse", "Affronter le Cœur des racines ?", ["Descendre", "Plus tard"], true)
		if k == 0:
			lancer_rencontre("coeur_des_racines", "coeur_des_racines"), 1.8)


# --- Le Foyer (donnees/foyer.json) : la Maison des Appelés qui se remplit toute seule ---


func _foyer_zone() -> void:
	var f: Dictionary = Donnees.table("foyer", "lieux")
	if f.is_empty() or str(Donnees.valeur("foyer", "zone", "")) != _nom_zone():
		return
	var m: Array = Donnees.valeur("foyer", "maison", [0, 0])
	var maison := Vector3(float(m[0]), 0.0, float(m[1]))
	var at := func(cle: String, rayon: float) -> Vector3:
		var p: Array = f.get(cle, [0, 0])
		return _place_libre(maison + Vector3(float(p[0]), 0.0, float(p[1])), rayon)
	var p_trophees: Vector3 = at.call("trophees", 1.4)
	_foyer_trophees(p_trophees)
	_foyer_reliques(at.call("reliques", 1.4))
	_foyer_lit(lit_hors_du_mur(at.call("lit", 1.2), p_trophees))
	_foyer_coffre(at.call("coffre", 1.2))
	_foyer_cour(maison + Vector3(float(f.get("cour", [0, -9])[0]), 0.0, float(f.get("cour", [0, -9])[1])))
	var rescapes: Dictionary = Donnees.valeur("foyer", "rescapes", {})
	for id in rescapes:
		var r: Dictionary = rescapes[id]
		if r.has("si") and not bool(Partie.drapeaux.get(str(r.si), false)):
			continue
		if r.has("sauf") and bool(Partie.drapeaux.get(str(r.sauf), false)):
			continue
		if r.has("egal") and str(Partie.drapeaux.get(str(r.egal[0]), "")) != str(r.egal[1]):
			continue
		var p: Array = r.get("pos", [0, 0])
		_ajouter_pnj(str(r.get("nom", id)), PackedStringArray(r.get("lignes", [])), _place_libre(maison + Vector3(float(p[0]), 0.0, float(p[1])), 1.4, true),
			Donnees.couleur(str(r.get("couleur", "#888888"))), 1.5, str(r.get("modele", "")))


## État du Foyer dans la sauvegarde : {coffre: {objet: n}, poses: [], ameliorations: {}}.
static func etat_foyer() -> Dictionary:
	var e = Partie.drapeaux.get("foyer", {})
	if not e is Dictionary:
		e = {}
	for k in ["coffre", "ameliorations"]:
		if not e.get(k) is Dictionary:
			e[k] = {}
	if not e.get("poses") is Array:
		e["poses"] = []
	Partie.drapeaux["foyer"] = e
	return e


## Le mur des trophées : une plaque par bête de chasse rapportée (donnees/chasses.json).
func _foyer_trophees(pos: Vector3) -> void:
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	var bois := _materiau(Color(0.40, 0.28, 0.17))
	_piece(corps, BoxMesh, Vector3(2.6, 1.8, 0.15), Vector3(0.0, 1.3, 0.0), bois)
	for x in [-1.1, 1.1]:
		_piece(corps, BoxMesh, Vector3(0.15, 2.2, 0.15), Vector3(x, 1.1, 0.05), bois)
	# é19 : le panneau de trophées Meshy (trophées vers +Z) tourné vers la pièce (−Z) ; les plaques des chasses
	# finies restent devant lui.
	var avant := -0.1
	var haut_plaques := 2.0
	var pas_plaques := 0.4
	var panneau := _modele_ajuste("trophees", corps, Vector3.ZERO, PI, Vector3(2.6, 2.4, 0.0))
	if panneau:
		cacher_formes(corps)
		avant = -(panneau.get_meta("taille") as Vector3).z * panneau.scale.z / 2.0 - 0.03
		# Les bois, la tête de cerf et la rangée de petits crânes du modèle occupent le haut (jusqu'à 1,5 m, mesuré
		# sur le PC le 05/12) : les plaques vont plus bas, sur la fourrure.
		haut_plaques = 1.05
		pas_plaques = 0.25
	var col := CollisionShape3D.new()
	var bf := BoxShape3D.new()
	bf.size = Vector3(2.6, 2.2, 0.3)
	col.shape = bf
	col.position.y = 1.1
	corps.add_child(col)
	var finies: Array = []
	for id in Chasses.toutes():
		if Chasses.etat(str(id)) == "finie":
			finies.append(str(id))
	finies.sort()
	var nb := mini(finies.size(), 28)
	for i in nb:
		var c := Chasses.chasse(finies[i])
		var mat := _materiau(Elements.couleur(str(c.get("element", "neutre"))))
		# Chaque rangée (7 plaques au plus) est centrée sur le panneau.
		var dans_rang := mini(7, nb - (i / 7) * 7)
		var x := ((i % 7) - (dans_rang - 1) / 2.0) * 0.35
		_piece(corps, BoxMesh, Vector3(0.24, 0.24, 0.05), Vector3(x, haut_plaques - (i / 7) * pas_plaques, avant), mat)
	var noms: PackedStringArray = []
	for id in finies:
		noms.append(str(Chasses.chasse(id).get("nom", id)))
	_ajouter_lieu("Mur des trophées", PackedStringArray(), pos + Vector3(0.0, 0.0, -1.0), "E : regarder", func():
		if noms.is_empty():
			await _dire("Mur des trophées", ["Une planche vide, avec des clous qui attendent. Les tableaux de chasse des étages diront quoi y pendre."])
		else:
			await _dire("Mur des trophées", ["%d trophée(s) sur %d : %s." % [noms.size(), Chasses.toutes().size(), ", ".join(noms)]]), 1.6)


## L'étagère des Reliques : celles des gardiens et des Échos que l'équipe possède.
func _foyer_reliques(pos: Vector3) -> void:
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	# L'étagère du catalogue (P-173), à la taille de l'ancienne (2 m de large) ; les planches de boîtes en repli.
	var modele := Modeles.instancier("etagere", 0, {"hauteur": 1.9, "centrer": true})
	if modele:
		corps.add_child(modele)
	else:
		corps.set_meta("repli", "etagere")
		var bois := _materiau(Color(0.36, 0.25, 0.16))
		for y in [0.5, 1.1, 1.7]:
			_piece(corps, BoxMesh, Vector3(2.0, 0.08, 0.5), Vector3(0.0, y, 0.0), bois)
		for x in [-0.95, 0.95]:
			_piece(corps, BoxMesh, Vector3(0.1, 1.9, 0.5), Vector3(x, 0.95, 0.0), bois)
	var col := CollisionShape3D.new()
	var bf := BoxShape3D.new()
	bf.size = Vector3(2.0, 1.9, 0.5)
	col.shape = bf
	col.position.y = 0.95
	corps.add_child(col)
	var reliques: Array = []
	var V = load("res://scripts/systeme/voies.gd")
	for id in Donnees.table("objets", "objets"):
		var o: Dictionary = Donnees.entree("objets", "objets", str(id))
		if not (o.has("relique_de") or o.get("relique_echo", false)):
			continue
		var a := int(Partie.inventaire.get(str(id), 0)) > 0
		for h in Partie.equipe_active():
			if str(id) in (V.etat(str(h)).get("equipement", {}) as Dictionary).values():
				a = true
		if a:
			reliques.append(o)
	for i in mini(reliques.size(), 15):
		var lum := StandardMaterial3D.new()
		var c := Color(0.62, 0.89, 0.88) if reliques[i].get("relique_echo", false) else Color(0.94, 0.78, 0.42)
		lum.albedo_color = c
		lum.emission_enabled = true
		lum.emission = c
		lum.emission_energy_multiplier = 1.2
		_piece(corps, SphereMesh, Vector3(0.09, 0.12, 0.0), Vector3(-0.75 + (i % 5) * 0.37, 0.66 + (i / 5) * 0.6, 0.0), lum)
	var noms: PackedStringArray = []
	for o in reliques:
		noms.append(str(o.get("nom", "?")))
	_ajouter_lieu("Étagère des Reliques", PackedStringArray(), pos + Vector3(0.0, 0.0, -1.0), "E : regarder", func():
		if noms.is_empty():
			await _dire("Étagère des Reliques", ["Trois planches vides. Ce que les gardiens laissent derrière eux trouvera sa place ici."])
		else:
			await _dire("Étagère des Reliques", ["%d Relique(s) : %s." % [noms.size(), ", ".join(noms)]]), 1.6)


## Le lit : on s'y repose comme au refuge, et la partie est sauvegardée.
func _foyer_lit(pos: Vector3) -> void:
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	_piece(corps, BoxMesh, Vector3(1.0, 0.35, 2.0), Vector3(0.0, 0.18, 0.0), _materiau(Color(0.42, 0.30, 0.19)))
	_piece(corps, BoxMesh, Vector3(0.9, 0.12, 1.85), Vector3(0.0, 0.41, 0.0), _materiau(Color(0.78, 0.70, 0.50)))
	_piece(corps, BoxMesh, Vector3(0.6, 0.12, 0.35), Vector3(0.0, 0.52, 0.7), _materiau(Color(0.88, 0.85, 0.76)))
	# é19 : le lit Meshy (long selon Z, oreiller vers −Z : mesuré sur le PC le 05/12) tourné d'un demi-tour, tête
	# vers +Z comme l'oreiller des planches, à la place des trois planches.
	if _modele_ajuste("lit", corps, Vector3.ZERO, PI, Vector3(1.1, 0.0, 2.1)):
		cacher_formes(corps)
	var col := CollisionShape3D.new()
	var bf := BoxShape3D.new()
	bf.size = Vector3(1.0, 0.6, 2.0)
	col.shape = bf
	col.position.y = 0.3
	corps.add_child(col)
	_ajouter_lieu("Lit de paille", PackedStringArray([
		"De la paille fraîche, une couverture qui sent la fumée. Chez toi.",
		"Le groupe dort quelques heures. Les blessures se referment. La partie est sauvegardée.",
	]), pos + Vector3(0.0, 0.0, -1.4), "E : dormir", func():
		Partie.drapeaux["a_dormi_foyer"] = true
		Partie.reposer()
		Partie.sauver(chemin_scene(), heros.global_position), 1.0)


## Le coffre de rangement : déposer ou reprendre des objets (rangés dans drapeaux.foyer.coffre).
func _foyer_coffre(pos: Vector3) -> void:
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	# Le coffre ferré du catalogue (P-173) ; les boîtes ne restent qu'en repli sans modèle.
	var modele := Modeles.instancier("coffre_fer", 0, {"hauteur": 0.8, "centrer": true})
	if modele:
		corps.add_child(modele)
	else:
		corps.set_meta("repli", "coffre_fer")
		_piece(corps, BoxMesh, Vector3(1.2, 0.7, 0.75), Vector3(0.0, 0.35, 0.0), _materiau(Color(0.34, 0.24, 0.15)))
		_piece(corps, BoxMesh, Vector3(1.24, 0.08, 0.79), Vector3(0.0, 0.66, 0.0), _materiau(Color(0.30, 0.30, 0.32)))
	var col := CollisionShape3D.new()
	var bf := BoxShape3D.new()
	bf.size = Vector3(1.2, 0.8, 0.75)
	col.shape = bf
	col.position.y = 0.4
	corps.add_child(col)
	_ajouter_lieu("Coffre du Foyer", PackedStringArray(), pos + Vector3(0.0, 0.0, -1.0), "E : ouvrir", func():
		var e := etat_foyer()
		var k := await _demander_choix("Coffre du Foyer", "%d objet(s) rangé(s)." % (e.coffre as Dictionary).size(), ["Déposer un objet", "Reprendre un objet"], true)
		if k < 0:
			return
		var source: Dictionary = Partie.inventaire if k == 0 else e.coffre
		# Les objets de quête (sans prix ni équipement) restent dans le sac : une quête en a besoin.
		var ids: Array = source.keys().filter(func(x): return int(source[x]) > 0 and (k == 1 or Donnees.entree("objets", "objets", str(x)).has("prix") or Donnees.entree("objets", "objets", str(x)).has("equipement")))
		ids.sort()
		if ids.is_empty():
			await _dire("Coffre du Foyer", ["Rien à déposer." if k == 0 else "Le coffre est vide."])
			return
		ids = ids.slice(0, 12)
		var opts: Array = ids.map(func(x): return "%s × %d" % [Donnees.entree("objets", "objets", str(x)).get("nom", x), int(source[x])])
		var j := await _demander_choix("Coffre du Foyer", "Déposer (toute la pile) :" if k == 0 else "Reprendre (toute la pile) :", opts, true)
		if j < 0 or j >= ids.size():
			return
		var id := str(ids[j])
		var n := int(source[id])
		if k == 0:
			Partie.ajouter_objet(id, -n)
			e.coffre[id] = int(e.coffre.get(id, 0)) + n
		else:
			e.coffre.erase(id)
			Partie.ajouter_objet(id, n)
		Sons.jouer("coffre"), 1.0)


## La cour : les créatures de la réserve y dorment (6 au plus).
func _foyer_cour(centre: Vector3) -> void:
	var n := 0
	for c in Partie.reserve:
		if not c is Dictionary or c.is_empty() or n >= 6:
			continue
		var a := TAU * n / 6.0
		var p := _place_libre(centre + Vector3(cos(a), 0.0, sin(a)) * 3.0, 1.2, true)
		var reglages := {}
		if str(c.get("variante", "")) != "":
			var Cr = load("res://scripts/creatures/creature.gd")
			reglages = Cr.reglages_variante(str(c.variante), Modeles.entree(str(c.animal)).get("teinte", [1.0, 1.0, 1.0]))
		var bete := Modeles.instancier(str(c.animal), hash(str(c.animal) + str(n)), reglages)
		if bete == null:
			continue
		bete.position = p
		bete.rotation.y = a + PI
		add_child(bete)
		Modeles.jouer(bete, "Idle")
		var nom: String = load("res://scripts/creatures/creature.gd").nom(c)
		_lieu_discret(nom, PackedStringArray(["%s dort en boule dans la cour, une oreille tournée vers la porte." % nom]), p + Vector3(0.0, 0.0, 0.0), "E : regarder", Callable(), 1.6, 1.2)
		n += 1
