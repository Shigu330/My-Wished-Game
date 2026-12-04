extends "res://scripts/monde/zone_lieux.gd"
## Zone, couche 4 : feux de camp, forge, marché noir, lieux discrets, passages cachés, stèles, obstacles d'élément et énigmes. Voir zone_socle.gd.


## « invite » et « action » : un PNJ qui sert aussi de lieu (décider d'un sort, ouvrir sa cage),
## pour n'avoir qu'une seule interaction à cet endroit.
## Marché noir (Voies et arsenal › Marchands selon l'alignement) : objets Maudits,
## vendus seulement si le héros de tête est Chaos ; les autres sont éconduits, poliment.
func _marche_noir(pos: Vector3) -> void:
	var Al := load("res://scripts/systeme/alignement.gd")
	_ajouter_pnj("Varn, intendant du Marché noir", PackedStringArray(), pos, Color(0.32, 0.10, 0.14), 0.0, "soldat",
		"E : parler", func():
			if Al.alignement_chef() == "chaos":
				await _dire("Varn", ["Tu as l'air de quelqu'un qui sait ce que valent les choses. Regarde, mais ne touche qu'avec tes Éclats."])
				await load("res://scripts/systeme/boutique.gd").ouvrir(self, "marche_noir")
			else:
				await _dire("Varn", ["Je vends des restes de ravitaillement. Rien d'intéressant pour des gens comme toi.",
					"(Il ne parle franchement qu'à un héros de tête Chaos, alignement −40 ou moins.)"]))


## Feu de camp : on s'y repose (tout le groupe retrouve ses PV) et la partie est sauvegardée.
## Les bêtes et patrouilles battues reviennent d'elles-mêmes après un moment (Partie.reapparitions).
func _feu_de_camp(pos: Vector3) -> void:
	var feu := StaticBody3D.new()
	feu.position = pos
	var forme := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.55
	cyl.height = 0.5
	forme.shape = cyl
	forme.position.y = 0.25
	feu.add_child(forme)
	# Le feu du catalogue (modèle Meshy sur le PC, SUIVI P-173) : pierres, bûches et flammes ; la lumière qui vacille
	# reste. Les sphères, cylindres et le prisme ne servent qu'en repli sans modèle.
	var modele := Modeles.instancier("feu", 0, {"hauteur": 0.9, "centrer": true})
	if modele:
		feu.add_child(modele)
		_lumiere_du_feu(feu)
		add_child(feu)
		_lieu_du_feu(pos)
		return
	feu.set_meta("repli", "feu")
	var pierre := _materiau(Color(0.42, 0.41, 0.40))
	var bois := _materiau(Color(0.30, 0.20, 0.13))
	for i in 8:
		var a := TAU * i / 8.0
		var p := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.16
		sp.height = 0.22
		sp.material = pierre
		p.mesh = sp
		p.position = Vector3(cos(a) * 0.55, 0.08, sin(a) * 0.55)
		feu.add_child(p)
	for i in 3:
		var buche := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.07
		c.bottom_radius = 0.08
		c.height = 0.8
		c.material = bois
		buche.mesh = c
		buche.rotation = Vector3(deg_to_rad(70.0), TAU * i / 3.0, 0.0)
		buche.position.y = 0.15
		feu.add_child(buche)
	var flamme := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.38, 0.6, 0.38)
	var mf := StandardMaterial3D.new()
	mf.albedo_color = Color(1.0, 0.62, 0.22)
	mf.emission_enabled = true
	mf.emission = Color(1.0, 0.5, 0.15)
	mf.emission_energy_multiplier = 2.5
	mf.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.material = mf
	flamme.mesh = pm
	flamme.position.y = 0.42
	feu.add_child(flamme)
	var t := flamme.create_tween().set_loops()
	t.tween_property(flamme, "scale", Vector3(1.1, 1.25, 1.1), 0.35).set_trans(Tween.TRANS_SINE)
	t.tween_property(flamme, "scale", Vector3(0.9, 0.85, 0.9), 0.4).set_trans(Tween.TRANS_SINE)
	_lumiere_du_feu(feu)
	add_child(feu)
	_lieu_du_feu(pos)


## La lumière d'un feu de camp, qui vacille doucement.
func _lumiere_du_feu(feu: Node3D) -> void:
	var lum := OmniLight3D.new()
	lum.light_color = Color(1.0, 0.65, 0.35)
	lum.light_energy = 1.6
	lum.omni_range = 6.0
	lum.position.y = 0.9
	feu.add_child(lum)
	var t := lum.create_tween().set_loops()
	t.tween_property(lum, "light_energy", 1.9, 0.35).set_trans(Tween.TRANS_SINE)
	t.tween_property(lum, "light_energy", 1.4, 0.4).set_trans(Tween.TRANS_SINE)


## Le repos au feu de camp.
func _lieu_du_feu(pos: Vector3) -> void:
	_ajouter_lieu("Feu de camp", PackedStringArray([
		"Des braises tenues vivantes par d'autres passants. Il reste du bois sec à côté.",
		"Le groupe souffle un moment. Les blessures se referment. La partie est sauvegardée.",
	]), pos + Vector3(0.0, 0.0, 0.9), "E : se reposer", func():
		Partie.reposer()
		Partie.sauver(chemin_scene(), heros.global_position), 1.4)


## Un endroit libre près de « voulu » : hors des chemins, loin du cœur et des objets déjà posés.
## Enclume où un forgeron travaille les pièces (scripts/systeme/forge.gd) : forge jusqu'à « limite »,
## remodelage, gravure, démontage. « condition » peut la fermer (rend un texte de refus, ou "").
func _enclume_forge(forgeron: String, voulu: Vector3, limite: int, condition := Callable()) -> void:
	var pos := _place_libre(voulu, 1.6)
	# Correction 03/12 : l'enclume du catalogue (modèle Meshy sur le PC, sinon celle du pack) quand elle existe ;
	# la boîte et le prisme ne restent qu'en repli.
	if _poser("enclume", pos, 0.0, {}, true) == null:
		_enclume_simple(pos)
	_ajouter_lieu("Enclume " + de_nom(forgeron.get_slice(",", 0)), PackedStringArray(), pos, "E : forger", func():
		if condition.is_valid():
			var refus: String = await condition.call()
			if refus != "":
				await _dire(forgeron.get_slice(",", 0), [refus])
				return
		await load("res://scripts/systeme/forge.gd").ouvrir(self, forgeron, limite), 1.2)
	# Le tableau de chasse de l'étage se tient près de l'enclume.
	_tableau_chasse(_place_libre(pos + Vector3(2.6, 0.0, 0.8), 1.6))


## « de » devant un nom, avec l'élision et la contraction du français : « de Pernelle », « d'Orin »,
## « des Braisiers », « du Guet », « de la Forge ». (03/12 : « Enclume de Les Braisiers ».)
static func de_nom(nom: String) -> String:
	var n := nom.strip_edges()
	if n.begins_with("Les ") or n.begins_with("les "):
		return "des " + n.substr(4)
	if n.begins_with("Le ") or n.begins_with("le "):
		return "du " + n.substr(3)
	if n.begins_with("La ") or n.begins_with("la "):
		return "de la " + n.substr(3)
	if n.begins_with("L'") or n.begins_with("l'"):
		return "de l'" + n.substr(2)
	if n != "" and "AEIOUYHÉÈÊÂÎÔaeiouyhéèêâîô".contains(n.substr(0, 1)):
		return "d'" + n
	return "de " + n


## Repli sans modèle au catalogue : une enclume en formes simples.
func _enclume_simple(pos: Vector3) -> void:
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	var socle := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.6, 0.6, 0.6)
	b.material = _materiau(Color(0.36, 0.27, 0.18))
	socle.mesh = b
	socle.position.y = 0.3
	corps.add_child(socle)
	var e := MeshInstance3D.new()
	var be := PrismMesh.new()
	be.size = Vector3(1.1, 0.32, 0.42)
	be.left_to_right = 0.15
	be.material = _materiau(Color(0.20, 0.20, 0.22))
	e.mesh = be
	e.position.y = 0.76
	corps.add_child(e)
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = Vector3(1.1, 0.9, 0.6)
	col.shape = f
	col.position.y = 0.45
	corps.add_child(col)


# --- Chasses (donnees/chasses.json) : bêtes de chasse qui gardent les pièces de panoplie ---


## Le passage caché de l'étage (gardiens.json) : une porte scellée des bâtisseurs, qui s'ouvre avec
## un fragment de sceau (un gardien honoré) ou une créature éveillée à l'élément de l'étage.
## Derrière : une bête rare, éveillée, qu'on peut apprivoiser, et un objet venu du Dehors.
func _passage_cache(id: String, voulu: Vector3, element: String, rare: Dictionary, objet_dehors: String) -> void:
	var pos := _place_libre(voulu, 3.2)
	var ouvert: bool = Partie.drapeaux.get("passage_" + id, false)
	var pierre := _materiau(Color(0.30, 0.30, 0.33))
	var runes := StandardMaterial3D.new()
	runes.albedo_color = Elements.couleur(element)
	runes.emission_enabled = true
	runes.emission = Elements.couleur(element)
	runes.emission_energy_multiplier = 1.5
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	# Deux piliers et un linteau ; la dalle de cristal bouche l'arche tant qu'elle est scellée.
	for x in [-1.3, 1.3]:
		_piece(corps, BoxMesh, Vector3(0.5, 2.6, 0.6), Vector3(x, 1.3, 0.0), pierre)
	_piece(corps, BoxMesh, Vector3(3.1, 0.45, 0.7), Vector3(0.0, 2.8, 0.0), pierre)
	_piece(corps, BoxMesh, Vector3(0.9, 0.08, 0.02), Vector3(0.0, 2.8, 0.36), runes)
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = Vector3(3.1, 3.0, 0.7) if not ouvert else Vector3(0.5, 3.0, 0.6)
	col.shape = f
	col.position = Vector3(0.0, 1.5, 0.0) if not ouvert else Vector3(-1.3, 1.5, 0.0)
	corps.add_child(col)
	if not ouvert:
		var dalle := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(2.1, 2.55, 0.2)
		var verre := StandardMaterial3D.new()
		verre.albedo_color = Color(Elements.couleur(element), 0.55)
		verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		verre.emission_enabled = true
		verre.emission = Elements.couleur(element) * 0.5
		b.material = verre
		dalle.mesh = b
		dalle.position = Vector3(0.0, 1.28, 0.0)
		corps.add_child(dalle)
		_marquer_bati(pos, Vector2(3.0, 1.0), Color(0.5, 0.5, 0.54))
		_lieu_discret("Porte scellée", PackedStringArray(), pos + Vector3(0.0, 0.0, 1.4), "E : examiner", func():
			var cle := Partie.ouvre_sceau(element)
			if cle == "":
				await _dire("Porte scellée", ["Une arche des bâtisseurs, bouchée par une dalle de cristal. Le même sceau que celui des gardiens.",
					"Rien ne bouge quand tu la pousses. Il faudrait la clé d'un gardien… ou une bête qui parle la langue de cet étage."])
				return
			Partie.drapeaux["passage_" + id] = true
			if cle == "fragment":
				await _dire("Porte scellée", ["Le fragment de sceau s'allume dans ta main. La dalle répond, se fend, et tombe en poussière de cristal."])
			else:
				await _dire("Porte scellée", ["%s pose le museau contre le cristal. La dalle reconnaît l'élément de l'étage, et s'efface." % cle])
			recharger(), 1.8, 1.4)
		return
	# Ouvert : la bête rare garde ce qu'il y a derrière.
	var groupe := "rare_" + id
	if Donnees.entree("groupes", "groupes", groupe).is_empty():
		var fiche := Donnees.entree("animaux", "animaux", str(rare.animal))
		var nom := str(fiche.get("eveils", {}).get(element, fiche.get("nom", rare.animal)))
		Donnees.ajouter("groupes", "groupes", groupe, {
			"nom": "%s, bête rare" % nom, "couleur": "#%s" % Elements.couleur(element).to_html(false), "sauvage": true, "niveau_fixe": true,
			"xp": int((10 + 6 * int(rare.niveau)) * 1.5), "menace": "moderee", "max": 1,
			"ennemis": [{"animal": rare.animal, "niveau": int(rare.niveau), "eveil": element}],
		})
	var visuel := Modeles.instancier(str(rare.animal), hash(id))
	_ajouter_ennemi("rare_" + id, pos + Vector3(0.0, 0.0, -2.2), groupe, visuel, 1.2)
	_coffre("passage_" + id, pos + Vector3(1.6, 0.0, -3.2), {objet_dehors: 1, "grand_baume": 1}, PI)
	_stele_voie_secrete("passage_" + id, pos + Vector3(-1.8, 0.0, -3.4))


## Voie secrète (voies.json › condition.lieu) : une stèle des bâtisseurs, derrière la porte scellée.
## La lire donne l'objet qui ouvre la Voie à tous les héros.
func _stele_voie_secrete(lieu: String, pos: Vector3) -> void:
	for k in Donnees.table("voies", "voies"):
		var v: Dictionary = Donnees.entree("voies", "voies", str(k))
		var cond: Dictionary = v.get("condition", {})
		if str(cond.get("lieu", "")) != lieu:
			continue
		var obj := str(cond.get("objet", ""))
		var corps := StaticBody3D.new()
		corps.position = pos
		add_child(corps)
		var cristal := StandardMaterial3D.new()
		cristal.albedo_color = Color(0.62, 0.89, 0.88, 0.8)
		cristal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cristal.emission_enabled = true
		cristal.emission = Color(0.62, 0.89, 0.88)
		cristal.emission_energy_multiplier = 0.9 if int(Partie.inventaire.get(obj, 0)) > 0 else 1.8
		_piece(corps, BoxMesh, Vector3(1.0, 1.7, 0.25), Vector3(0.0, 0.85, 0.0), cristal)
		_piece(corps, BoxMesh, Vector3(1.3, 0.2, 0.5), Vector3(0.0, 0.1, 0.0), _materiau(Color(0.30, 0.30, 0.33)))
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(1.3, 1.8, 0.5)
		col.shape = f
		col.position = Vector3(0.0, 0.9, 0.0)
		corps.add_child(col)
		var nom_v := str(v.get("nom", k))
		_lieu_discret("Stèle des bâtisseurs", PackedStringArray(), pos + Vector3(0.0, 0.0, 1.0), "E : lire", func():
			if int(Partie.inventaire.get(obj, 0)) > 0:
				await _dire("Stèle des bâtisseurs", ["Les gravures sont éteintes. Tu en portes la copie : la Voie du %s est à toi." % nom_v])
				return
			Partie.ajouter_objet(obj, 1)
			Partie.drapeaux["voie_secrete_" + str(k)] = true
			Partie.Plateforme.debloquer_succes("voie_secrete")
			Sons.jouer("coffre")
			Journal.info("Voie secrète trouvée : %s." % k)
			await _dire("Stèle des bâtisseurs", ["Une plaque de cristal gravée de gestes : des mains qui parlent à la pierre, et la pierre qui se lève.",
				"Les gravures passent dans ta paume. Une Voie oubliée s'ouvre : le %s. N'importe quel héros peut la prendre (Équipe › Voies)." % nom_v]), 1.6)


## Un lieu discret : pas d'icône sur la carte, on ne le trouve qu'en passant tout près (traces, secrets).
func _lieu_discret(nom: String, lignes: PackedStringArray, pos: Vector3, invite: String, action: Callable, rayon := 1.6, hauteur_nom := 1.0) -> Node3D:
	var lieu := Node3D.new()
	lieu.set_script(Pnj)
	lieu.nom = nom
	lieu.hauteur_nom = hauteur_nom
	lieu.lignes = lignes
	lieu.invite = invite
	lieu.rayon = rayon
	lieu.se_tourne = false
	lieu.action = action
	lieu.position = pos
	add_child(lieu)
	return lieu


## Un obstacle élémentaire : une niche de pierre fermée par un obstacle (ronces, rocher, grille…)
## qu'une créature de l'équipe qui parle l'élément ouvre. Le coffre est dedans. La Faune, elle,
## suit une piste : le coffre est enterré et n'apparaît qu'une fois trouvé.
func _obstacle_element(id: String, voulu: Vector3, element: String, contenu: Dictionary) -> void:
	var pos := _place_terrain(voulu, 2.4)
	var angle := _angle_vers_centre(pos)
	var base := Basis(Vector3.UP, angle)
	var ouvert: bool = Partie.drapeaux.get("terrain_" + id, false)
	var pv := Terrain.pouvoir(element)
	var coul := Elements.couleur(element)
	var coffre: StaticBody3D = null
	if element != "faune":
		var niche := StaticBody3D.new()
		niche.position = pos
		niche.rotation.y = angle
		add_child(niche)
		var pierre := _materiau(Color(0.33, 0.31, 0.30))
		_piece(niche, BoxMesh, Vector3(3.0, 1.9, 0.5), Vector3(0.0, 0.95, -1.0), pierre)
		for x in [-1.3, 1.3]:
			_piece(niche, BoxMesh, Vector3(0.5, 1.9, 2.2), Vector3(x, 0.95, 0.0), pierre)
		_piece(niche, BoxMesh, Vector3(3.1, 0.25, 2.4), Vector3(0.0, 2.0, 0.0), pierre)
		for d in [[Vector3(3.0, 1.9, 0.5), Vector3(0.0, 0.95, -1.0)], [Vector3(0.5, 1.9, 2.2), Vector3(-1.3, 0.95, 0.0)], [Vector3(0.5, 1.9, 2.2), Vector3(1.3, 0.95, 0.0)]]:
			var col := CollisionShape3D.new()
			var f := BoxShape3D.new()
			f.size = d[0]
			col.shape = f
			col.position = d[1]
			niche.add_child(col)
		_marquer_bati(pos, Vector2(3.0, 2.4), Color(0.45, 0.43, 0.42))
		coffre = _coffre("terrain_" + id, pos + base * Vector3(0.0, 0.0, -0.35), contenu, angle, not ouvert)
	elif ouvert:
		_coffre("terrain_" + id, pos, contenu, angle)
	if ouvert:
		return
	var obstacle := StaticBody3D.new()
	obstacle.position = pos + base * Vector3(0.0, 0.0, 1.0 if element != "faune" else 0.0)
	obstacle.rotation.y = angle
	add_child(obstacle)
	_visuel_obstacle(obstacle, element, coul)
	if element != "faune":
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(2.2, 1.9, 0.5)
		col.shape = f
		col.position = Vector3(0.0, 0.95, 0.0)
		obstacle.add_child(col)
	var ref := {}
	ref.lieu = _lieu_discret(str(pv.get("obstacle", "Obstacle")), PackedStringArray(), pos + base * Vector3(0.0, 0.0, 1.9 if element != "faune" else 1.2),
			"E : examiner", func():
		var c := Terrain.porte_parole(element)
		if c.is_empty():
			await _dire(str(pv.get("obstacle", "")), [str(pv.get("examen", "")), str(pv.get("indice", ""))])
			return
		Partie.drapeaux["terrain_" + id] = true
		Sons.jouer("coffre")
		var nom: String = load("res://scripts/creatures/creature.gd").nom(c)
		var parts := EvolutionVisuel._particules(self, obstacle.position + Vector3(0.0, 0.9, 0.0), 40, 1.2, [Color(coul, 0.95), Color(1.0, 0.9, 0.6, 0.6)], 0.14, 1.0, Vector2(1.0, 2.5))
		parts.one_shot = true
		parts.emitting = true
		create_tween().tween_property(obstacle, "scale", Vector3(1.0, 0.02, 1.0), 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		Journal.info("Pouvoir de terrain : %s ouvre %s (%s)." % [nom, id, element])
		ref.lieu.queue_free()
		await _dire(str(pv.get("obstacle", "")), [str(pv.get("reussite", "%s")) % nom])
		if is_instance_valid(obstacle):
			obstacle.queue_free()
		# L'obstacle levé, le coffre de la niche s'ouvre enfin.
		if coffre and is_instance_valid(coffre) and coffre.has_meta("liberer"):
			(coffre.get_meta("liberer") as Callable).call()
		if element == "faune":
			_coffre("terrain_" + id, pos, contenu, angle)
		if Terrain.obstacles_ouverts() >= Donnees.table("terrain", "obstacles").size():
			Partie.Plateforme.debloquer_succes("tous_obstacles"), 1.5, 1.2)


## L'allure de chaque obstacle (formes simples, couleurs de l'élément), dans le repère de la niche.
func _visuel_obstacle(o: Node3D, element: String, coul: Color) -> void:
	match element:
		"feu":
			var ronce := _materiau(Color(0.20, 0.17, 0.12))
			var pointe := _materiau(Color(0.48, 0.16, 0.10))
			for i in 9:
				var b := _piece(o, BoxMesh, Vector3(0.09, 2.2, 0.09), Vector3(-0.9 + i * 0.22, 0.95, sin(i * 1.7) * 0.15), ronce)
				b.rotation.z = (0.55 if i % 2 == 0 else -0.55) + sin(i) * 0.2
			for i in 12:
				_piece(o, BoxMesh, Vector3(0.05, 0.18, 0.05), Vector3(-1.0 + i * 0.18, 0.3 + fmod(i * 0.61, 1.4), 0.12), pointe)
		"eau":
			var verre := StandardMaterial3D.new()
			verre.albedo_color = Color(coul.darkened(0.15), 0.8)
			verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			verre.emission_enabled = true
			verre.emission = coul * 0.2
			_piece(o, BoxMesh, Vector3(2.15, 1.95, 0.25), Vector3(0.0, 0.98, 0.0), verre)
			var ecume := _materiau(Color(0.85, 0.92, 1.0))
			_piece(o, BoxMesh, Vector3(2.2, 0.15, 0.6), Vector3(0.0, 0.07, 0.15), ecume)
		"terre":
			var roc := _materiau(Color(0.46, 0.38, 0.30))
			var _m1 := _piece(o, SphereMesh, Vector3(1.15, 0.95, 0.0), Vector3(0.0, 0.95, 0.0), roc)
			_m1.scale = Vector3(1.0, 1.0, 0.45)
			_piece(o, BoxMesh, Vector3(0.06, 1.7, 0.6), Vector3(0.05, 0.95, 0.0), _materiau(Color(0.10, 0.08, 0.07), false))
		"vent":
			var cendre := _materiau(Color(0.62, 0.60, 0.58))
			var _m2 := _piece(o, SphereMesh, Vector3(1.2, 0.9, 0.0), Vector3(0.0, 0.35, 0.0), cendre)
			_m2.scale = Vector3(1.0, 1.0, 0.5)
			var _m3 := _piece(o, SphereMesh, Vector3(0.7, 0.6, 0.0), Vector3(0.35, 1.15, -0.05), cendre)
			_m3.scale = Vector3(1.0, 1.0, 0.5)
			var _m4 := _piece(o, SphereMesh, Vector3(0.6, 0.5, 0.0), Vector3(-0.5, 1.0, 0.0), cendre)
			_m4.scale = Vector3(1.0, 1.0, 0.5)
		"foudre":
			var fer := _materiau(Color(0.30, 0.30, 0.33))
			for i in 7:
				_piece(o, CylinderMesh, Vector3(0.05, 1.9, 0.05), Vector3(-0.9 + i * 0.3, 0.95, 0.0), fer)
			for y in [0.35, 1.55]:
				_piece(o, BoxMesh, Vector3(2.1, 0.1, 0.1), Vector3(0.0, y, 0.0), fer)
			var eteint := _materiau(Color(coul.darkened(0.6)))
			_piece(o, SphereMesh, Vector3(0.18, 0.22, 0.0), Vector3(0.0, 2.35, 0.1), eteint)
			_piece(o, BoxMesh, Vector3(0.04, 0.5, 0.04), Vector3(0.0, 2.05, 0.1), _materiau(Color(0.72, 0.45, 0.25)))
		"flore":
			var morte := _materiau(Color(0.42, 0.40, 0.37))
			for i in 11:
				var r := _piece(o, CylinderMesh, Vector3(0.06, 2.1, 0.1), Vector3(-0.95 + i * 0.19, 0.95, sin(i * 2.3) * 0.12), morte)
				r.rotation.z = sin(i * 1.3) * 0.5
				r.rotation.x = cos(i * 0.9) * 0.2
		"faune":
			var terre := _materiau(Color(0.36, 0.27, 0.19))
			var _m5 := _piece(o, SphereMesh, Vector3(1.0, 0.25, 0.0), Vector3(0.0, 0.0, 0.0), terre)
			_m5.scale = Vector3(1.0, 1.0, 0.8)
			var trace := _materiau(Color(0.22, 0.16, 0.11), false)
			for i in 10:
				var a := TAU * i / 10.0
				var _m6 := _piece(o, BoxMesh, Vector3(0.12, 0.03, 0.18), Vector3(cos(a) * 1.5, 0.02, sin(a) * 1.5), trace)
				_m6.rotation.y = -a


## Énigme de l'étage : des vasques marquées d'un élément, chacune avec sa loi (maître, proie, nourricier,
## ce qu'elle nourrit, ce qu'elle ne peut entamer). On y verse l'élément d'une créature de l'équipe.
## Une erreur éteint toutes les vasques. Toutes allumées : le coffre de l'énigme s'ouvre au centre.
func _enigme_vasques(id: String, e: Dictionary) -> void:
	var p0: Array = e.get("pos", [0, 0])
	var centre := _place_terrain(Vector3(float(p0[0]), 0.0, float(p0[1])), 3.8)
	var resolue: bool = Partie.drapeaux.get("enigme_" + id, false)
	var vasques: Array = e.get("vasques", [])
	var n := vasques.size()
	var pierre := _materiau(Color(0.36, 0.35, 0.36))
	var regles: Dictionary = Donnees.table("terrain", "regles_vasques")
	var allumees: Array = []
	var flammes: Array = []
	allumees.resize(n)
	allumees.fill(resolue)
	_marquer_bati(centre, Vector2(5.0, 5.0), Color(0.48, 0.47, 0.50), true)
	# La gravure, au centre ; le coffre prend sa place une fois l'énigme résolue.
	var socle := StaticBody3D.new()
	socle.position = centre
	add_child(socle)
	_piece(socle, CylinderMesh, Vector3(0.7, 0.25, 0.8), Vector3(0.0, 0.12, 0.0), pierre)
	if resolue:
		_coffre("enigme_" + id, centre + Vector3(0.0, 0.25, 0.0), e.get("contenu", {}))
	else:
		_piece(socle, BoxMesh, Vector3(0.9, 1.1, 0.2), Vector3(0.0, 0.8, 0.0), pierre)
		var col := CollisionShape3D.new()
		var f := CylinderShape3D.new()
		f.radius = 0.8
		f.height = 1.4
		col.shape = f
		col.position.y = 0.7
		socle.add_child(col)
		var lignes: Array = e.get("gravure", []).duplicate()
		_lieu_discret("Gravure des bâtisseurs", PackedStringArray(), centre + Vector3(0.0, 0.0, 1.2), "E : lire", func():
			await _dire("Gravure des bâtisseurs", lignes), 1.4, 1.5)
	for i in n:
		var v: Dictionary = vasques[i]
		var marque := str(v.get("marque", "feu"))
		var regle := str(v.get("regle", "maitre"))
		var a := TAU * i / float(n) + PI / float(n)
		var pos := centre + Vector3(cos(a), 0.0, sin(a)) * 2.6
		var corps := StaticBody3D.new()
		corps.position = pos
		add_child(corps)
		_piece(corps, CylinderMesh, Vector3(0.28, 0.8, 0.36), Vector3(0.0, 0.4, 0.0), pierre)
		_piece(corps, CylinderMesh, Vector3(0.55, 0.22, 0.35), Vector3(0.0, 0.9, 0.0), pierre)
		var rune := StandardMaterial3D.new()
		rune.albedo_color = Elements.couleur(marque)
		rune.emission_enabled = true
		rune.emission = Elements.couleur(marque)
		rune.emission_energy_multiplier = 1.2
		var _m7 := _piece(corps, BoxMesh, Vector3(0.22, 0.22, 0.03), Vector3(0.0, 0.5, 0.37), rune)
		_m7.rotation.z = PI / 4.0
		var col := CollisionShape3D.new()
		var f := CylinderShape3D.new()
		f.radius = 0.55
		f.height = 1.0
		col.shape = f
		col.position.y = 0.5
		corps.add_child(col)
		var feu := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.32
		sm.height = 0.5
		var mat := StandardMaterial3D.new()
		mat.emission_enabled = true
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.material = mat
		feu.mesh = sm
		feu.position = Vector3(0.0, 1.15, 0.0)
		feu.visible = resolue
		mat.albedo_color = Color(0.95, 0.9, 0.7)
		corps.add_child(feu)
		flammes.append(feu)
		if resolue:
			continue
		var nom_marque := Elements.nom(marque)
		var loi := str(regles.get(regle, regle))
		var ref := {}
		ref.lieu = _lieu_discret("Vasque : %s" % nom_marque, PackedStringArray(), pos + Vector3(cos(a), 0.0, sin(a)) * 0.9, "E : verser", func():
			if allumees[i]:
				await _dire("Vasque : %s" % nom_marque, ["La vasque brûle déjà."])
				return
			var parles := Terrain.elements_parles()
			if parles.is_empty():
				await _dire("Vasque : %s" % nom_marque, ["Sous la marque %s, une seule ligne : « %s ». La vasque est sèche." % [nom_marque, loi],
					"Aucune de tes bêtes ne parle un élément. Il faudrait qu'elle en connaisse au moins un."])
				return
			var opts: Array = []
			for pe in parles:
				opts.append("%s (%s)" % [Elements.nom(str(pe[0])), str(pe[1])])
			var k := await _demander_choix("Vasque : %s" % nom_marque, "Sous la marque %s : « %s ». Que verser ?" % [nom_marque, loi], opts, true)
			if k < 0 or k >= parles.size():
				return
			var el := str(parles[k][0])
			if el in Terrain.reponses(marque, regle):
				allumees[i] = true
				var fm: StandardMaterial3D = flammes[i].mesh.material
				fm.albedo_color = Elements.couleur(el)
				fm.emission = Elements.couleur(el)
				flammes[i].visible = true
				Sons.jouer("coffre")
				if not allumees.has(false):
					Partie.drapeaux["enigme_" + id] = true
					Journal.info("Énigme %s résolue." % id)
					if Terrain.enigmes_resolues() >= Donnees.table("terrain", "enigmes").size():
						Partie.Plateforme.debloquer_succes("enigmes_tour")
					await _dire("Gravure des bâtisseurs", ["Les vasques flambent ensemble. La gravure s'enfonce dans le sol, et un coffre remonte à sa place."])
					recharger()
			else:
				for j in n:
					allumees[j] = false
					flammes[j].visible = false
				await _dire("Vasque : %s" % nom_marque, ["La vasque crache une fumée noire. Toutes les vasques s'éteignent."]), 1.3, 1.4)


# --- Tour réveillée (donnees/reveil.json), une fois une fin vue ---
