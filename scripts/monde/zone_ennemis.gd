extends "res://scripts/monde/zone_secrets.gd"
## Zone, couche 5 : les ennemis et rencontres (rondes, contact, élites, chasses, Empire, éclats de Voie, rôdeurs). Voir zone_socle.gd.


## Après un combat gagné : les ennemis vaincus (ou bêtes parties) quittent la carte.
func retirer_vaincus() -> void:
	for n in get_children():
		if n.has_meta("id_ennemi"):
			var id := str(n.get_meta("id_ennemi"))
			if id in Partie.ennemis_vaincus or id in Partie.sauvages_partis:
				carte = carte.filter(func(e): return e.get("noeud") != n)
				n.queue_free()


## Le groupe peut-il frapper le premier contre cet ennemi ? (infiltration réussie). Une zone le redéfinit.
func surprise_contre(_id: String) -> bool:
	return false


## Une bête de la faune touche le héros : combat contre elle (false si impossible pour l'instant).
func lancer_rencontre(id: String, groupe: String) -> bool:
	if not rencontre_possible():
		return false
	var h: Node = heros if heros != null else get_tree().get_first_node_in_group("heros")
	h.bloque = true
	Partie.combat_surprise = false
	Partie.lancer_combat(get_tree(), chemin_scene(), h.global_position, id, groupe)
	return true


func _ajouter_ennemi(id: String, pos: Vector3, groupe: String, visuel: Node3D = null, rayon_contact := 1.0) -> void:
	# Ennemi visible sur la carte : le toucher lance le combat contre son groupe
	# (donnees/groupes.json). Il fait une petite ronde.
	if id in Partie.ennemis_vaincus or id in Partie.sauvages_partis:
		return
	var infos := Donnees.entree("groupes", "groupes", groupe)
	var nom: String = infos.get("nom", "Ennemis")
	var couleur := Donnees.couleur(infos.get("couleur"), Color(0.55, 0.18, 0.20))
	var ennemi := Node3D.new()
	ennemi.position = pos
	ennemi.set_meta("id_ennemi", id)
	ennemi.set_meta("groupe", groupe)  # lu par les outils (tests/inventaire_xp.gd)
	# Le chef du groupe montre le visage du groupe : modèle VRoid s'il a une apparence, sinon capsule.
	var membres: Array = infos.get("ennemis", [])
	var perso: Node3D = null
	var immobile := visuel != null
	if visuel:
		ennemi.add_child(visuel)
		membres = []
	var bete := false
	for m in membres:
		var idm: String = str(m.get("id", "")) if m is Dictionary else str(m)
		var ap := Personnages.apparence_combattant(idm) if idm != "" else ""
		if ap != "":
			perso = Personnages.creer(ap, true)
			break
		# Une bête ou un monstre : son modèle animé (donnees/modeles.json).
		var nom_modele := str(m.get("animal", "")) if m is Dictionary else ""
		if nom_modele == "" and idm != "":
			nom_modele = str(Donnees.entree("combattants", "combattants", idm).get("modele", ""))
		if nom_modele != "":
			perso = Modeles.instancier(nom_modele, hash(id))
			if perso:
				bete = true
				if bool(Modeles.entree(nom_modele).get("vole", false)):
					perso.position.y = 1.2
				break
	var anims: AnimationPlayer = null
	if perso:
		ennemi.add_child(perso)
		if bete:
			Modeles.jouer(perso, "Walk")
		else:
			anims = Personnages.animations_de(perso)
			if anims and anims.has_animation("Walk"):
				anims.play("Walk")
	elif not immobile:
		var corps := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.35
		capsule.height = 1.5
		capsule.material = _materiau(couleur)
		corps.mesh = capsule
		corps.position.y = 0.75
		ennemi.add_child(corps)
	# Un corps solide (SUIVI P-118) : pendant le répit ou un dialogue, le héros ne traverse plus le
	# modèle ; il reste au bord, dans la zone de contact, et le combat part dès que c'est permis.
	var rayon_corps := _rayon_corps(perso if perso else visuel, ennemi)
	var corps_solide := AnimatableBody3D.new()
	corps_solide.name = "Corps"
	var forme_corps := CollisionShape3D.new()
	var cylindre := CylinderShape3D.new()
	cylindre.radius = rayon_corps
	cylindre.height = 1.6
	forme_corps.shape = cylindre
	forme_corps.position.y = 0.8
	corps_solide.add_child(forme_corps)
	ennemi.add_child(corps_solide)
	rayon_contact = maxf(rayon_contact, rayon_corps + RAYON_CONTACT_MARGE)
	var zone_contact := Area3D.new()
	var forme := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = rayon_contact
	forme.shape = sphere
	forme.position.y = 0.8
	zone_contact.add_child(forme)
	ennemi.add_child(zone_contact)
	add_child(ennemi)
	# Nom et niveau, toujours affichés au-dessus de lui (SUIVI P-171).
	var tete := 1.6
	var modele_vu: Node3D = perso if perso else visuel
	if modele_vu:
		var boite := Modeles.englobant(modele_vu)
		if boite.size != Vector3.ZERO:
			tete = boite.end.y
	load("res://scripts/monde/etiquettes_monstres.gd").poser(self, ennemi, groupe, tete)
	carte.append({"type": "ennemi", "noeud": ennemi, "texte": nom, "sauvage": bool(infos.get("sauvage", false))})
	if immobile:
		# Un gardien ne fait pas de ronde : il respire, lentement.
		var souffle := create_tween().set_loops()
		souffle.tween_property(visuel, "scale", Vector3(1.0, 1.02, 1.0), 2.5).set_trans(Tween.TRANS_SINE)
		souffle.tween_property(visuel, "scale", Vector3.ONE, 2.5).set_trans(Tween.TRANS_SINE)
		ennemi.set_meta("ronde", souffle)
	else:
		_ronde_ennemi(ennemi, perso, pos)
	zone_contact.body_entered.connect(func(corps_touche: Node3D) -> void:
		if corps_touche.is_in_group("heros"):
			_contact_ennemi(ennemi, zone_contact, id, groupe))


static func _rayon_corps(modele: Node3D, repere: Node3D) -> float:
	if modele == null:
		return 0.35
	var demi: float = load("res://scripts/monde/faune.gd").demi_longueur(modele, repere)
	return clampf(demi * 0.6, 0.35, 0.8)


## Le héros touche un ennemi de la carte : le contact lance toujours le combat (SUIVI P-89).
## Si une rencontre est impossible pour l'instant (répit d'après combat, dialogue, pause, rencontres
## coupées), on attend : le combat part dès que c'est permis, si le héros touche toujours l'ennemi.
## Avant, le contact était perdu : le héros restait collé à l'ennemi sans combat (body_entered ne se
## redéclenche pas tant qu'on ne ressort pas de la zone).
func _contact_ennemi(ennemi: Node3D, zone_contact: Area3D, id: String, groupe: String) -> void:
	if zone_contact.has_meta("contact_en_attente"):
		return
	zone_contact.set_meta("contact_en_attente", true)
	while not rencontre_possible():
		if not is_inside_tree() or not is_instance_valid(zone_contact) or not zone_contact.is_inside_tree():
			if is_instance_valid(zone_contact):
				zone_contact.remove_meta("contact_en_attente")
			return
		await get_tree().physics_frame
	if not is_instance_valid(zone_contact):
		return
	zone_contact.remove_meta("contact_en_attente")
	if not zone_contact.is_inside_tree() or not zone_contact.monitoring or not zone_contact.overlaps_body(heros):
		return
	if is_instance_valid(ennemi) and ennemi.has_meta("ronde"):
		var ronde: Tween = ennemi.get_meta("ronde")
		if ronde:
			ronde.kill()
	zone_contact.set_deferred("monitoring", false)
	heros.bloque = true
	Partie.combat_surprise = surprise_contre(id)
	Partie.lancer_combat(get_tree(), chemin_scene(), heros.global_position, id, groupe)


## Une rencontre peut-elle se lancer maintenant ? (même règle pour la faune, les rondes et les ennemis de la carte)
func rencontre_possible() -> bool:
	if not is_inside_tree():
		return false
	var h: Node = heros if heros != null else get_tree().get_first_node_in_group("heros")
	return h != null and not Partie.sans_rencontres and not Partie.en_repit() and not h.bloque and not get_tree().paused


## Ronde d'un ennemi de la carte : un aller-retour de 3 m de chaque côté, raccourci pour ne pas
## traverser un mur, une maison ou un rocher (SUIVI P-25). Le monde physique ne voit les solides
## qu'après une image de physique : on attend avant de mesurer.
func _ronde_ennemi(ennemi: Node3D, perso: Node3D, pos: Vector3) -> void:
	await get_tree().physics_frame
	if not is_instance_valid(ennemi) or not ennemi.is_inside_tree() or ennemi.has_meta("ronde"):
		return
	# Posé contre un tronc ou un mur : on le décale vers la place libre la plus proche.
	var libre := Pas.place_libre(ennemi, ennemi.global_position)
	if not libre.is_equal_approx(ennemi.global_position):
		ennemi.global_position = libre
		pos = ennemi.position
	var axe := global_transform.basis * Vector3.RIGHT
	var droite := Pas.portee(ennemi, ennemi.global_position, axe, 3.0)
	var gauche := Pas.portee(ennemi, ennemi.global_position, -axe, 3.0)
	ennemi.set_meta("ronde_portee", [gauche, droite])
	if droite + gauche < 0.5:
		return
	var ronde := create_tween().set_loops()
	ennemi.set_meta("ronde", ronde)
	if perso:
		# Le modèle se tourne dans le sens de sa ronde.
		ronde.tween_callback(func(): perso.rotation.y = PI / 2.0)
	ronde.tween_property(ennemi, "position:x", pos.x + droite, maxf(0.3, 2.0 * droite / 3.0)).set_trans(Tween.TRANS_SINE)
	if perso:
		ronde.tween_callback(func(): perso.rotation.y = -PI / 2.0)
	ronde.tween_property(ennemi, "position:x", pos.x - gauche, maxf(0.3, 2.0 * (droite + gauche) / 3.0)).set_trans(Tween.TRANS_SINE)
	if perso:
		ronde.tween_callback(func(): perso.rotation.y = PI / 2.0)
	ronde.tween_property(ennemi, "position:x", pos.x, maxf(0.3, 2.0 * gauche / 3.0)).set_trans(Tween.TRANS_SINE)


# --- Secrets : gravures des bâtisseurs et coffres ---


## Tableau de chasse : les 4 bêtes de l'étage, avec l'indice de chacune. Lire une chasse l'accepte.
func _tableau_chasse(pos: Vector3) -> void:
	var id_etage := Etages.etage_de_scene(chemin_scene())
	if id_etage == "":
		var t := Etages.troncon_de_scene(scene_file_path)
		if not t.is_empty():
			id_etage = Etages.etage_de_scene(str(t.scene_etage))
	if id_etage == "" or Chasses.de_l_etage(id_etage).is_empty():
		return
	var corps := StaticBody3D.new()
	corps.position = pos
	corps.rotation.y = randf_range(-0.3, 0.3)
	add_child(corps)
	var bois := _materiau(Color(0.42, 0.29, 0.17))
	for x in [-0.7, 0.7]:
		var poteau := MeshInstance3D.new()
		var bp := BoxMesh.new()
		bp.size = Vector3(0.12, 1.8, 0.12)
		bp.material = bois
		poteau.mesh = bp
		poteau.position = Vector3(x, 0.9, 0.0)
		corps.add_child(poteau)
	var planche := MeshInstance3D.new()
	var bpl := BoxMesh.new()
	bpl.size = Vector3(1.6, 0.9, 0.06)
	bpl.material = bois
	planche.mesh = bpl
	planche.position = Vector3(0.0, 1.35, 0.0)
	corps.add_child(planche)
	# é19 : le tableau de chasse Meshy (avis vers +Z) habille les poteaux et la planche ; les feuilles des 4 chasses
	# (rouges une fois finies) restent devant lui.
	var devant := 0.045
	var habit := _modele_ajuste("tableau_chasse", corps, Vector3.ZERO, 0.0, Vector3(1.6, 1.9, 0.0))
	if habit:
		cacher_formes(corps)
		# La planche du modèle est près de son centre (mesuré sur le PC le 05/12) : les feuilles s'y collent.
		devant = 0.08
	var papier := _materiau(Color(0.86, 0.80, 0.64))
	var k := 0
	for id in Chasses.de_l_etage(id_etage):
		var feuille := MeshInstance3D.new()
		var bf := BoxMesh.new()
		bf.size = Vector3(0.3, 0.36, 0.02)
		bf.material = papier if Chasses.etat(str(id)) != "finie" else _materiau(Color(0.45, 0.20, 0.18))
		feuille.mesh = bf
		feuille.position = Vector3(-0.54 + k * 0.36, 1.35 + (0.06 if k % 2 == 0 else -0.06), devant)
		feuille.rotation.z = (k % 3 - 1) * 0.08
		corps.add_child(feuille)
		k += 1
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = Vector3(1.6, 1.8, 0.3)
	col.shape = f
	col.position.y = 0.9
	corps.add_child(col)
	_ajouter_lieu("Tableau de chasse", PackedStringArray(), pos, "E : lire", func(): await _lire_tableau(id_etage), 1.9)


func _lire_tableau(id_etage: String) -> void:
	while true:
		var ids := Chasses.de_l_etage(id_etage)
		var opts: Array = []
		for id in ids:
			var c := Chasses.chasse(str(id))
			var e := Chasses.etat(str(id))
			var piece := ""
			for r in c.get("recompense", {}):
				if str(r).begins_with("pano_"):
					piece = str(Donnees.entree("objets", "objets", str(r)).get("nom", r))
			var etat_txt: String = {"en_cours": "En cours : suis ses traces.", "finie": "Chassée."}.get(e, "Lire l'avis pour accepter la chasse.")
			opts.append({"texte": "%s%s" % [c.get("nom", id), {"en_cours": "  · en cours", "finie": "  · chassée"}.get(e, "")],
				"detail": ("Garde : %s · " % piece if piece != "" else "") + etat_txt})
		opts.append({"texte": "Partir", "detail": "Laisser les avis où ils sont."})
		var i := await _demander_choix("Tableau de chasse", "Des avis cloués à la hâte. Chaque bête garde une pièce d'équipement qu'on ne trouve nulle part ailleurs.", opts, true)
		if i < 0 or i >= ids.size():
			return
		var id := str(ids[i])
		var c := Chasses.chasse(id)
		match Chasses.etat(id):
			"finie":
				await _dire("Tableau de chasse", ["%s : l'avis est barré d'une croix rouge. Elle est tombée." % c.get("nom", id)])
			"en_cours":
				await _dire("Tableau de chasse", [str(c.get("indice", ""))])
			_:
				Chasses.accepter(id)
				Journal.info("Chasse acceptée : %s." % id)
				await _dire("Tableau de chasse", [str(c.get("indice", "")), "Tu arraches l'avis. La bête t'attend désormais là-bas : suis ses traces."])


## Les bêtes de chasse en cours dans cette zone : la bête, plus grande que nature, et sa piste.
## Une bête battue : la récompense arrive au retour du combat.
func _chasses_zone() -> void:
	_eclats_voie_zone()
	_empire_zone()
	_terrain_zone()
	_reveil_zone()
	_foyer_zone()
	_rodeur_zone()
	for id in Chasses.de_la_zone(_nom_zone()):
		if Chasses.etat(id) != "en_cours":
			continue
		var c := Chasses.chasse(id)
		if ("chasse_" + id) in Partie.ennemis_vaincus:
			_recompense_chasse.call_deferred(id)
			continue
		var p0: Array = c.get("pos", [0, 0])
		var p := _place_libre(Vector3(float(p0[0]), 0.0, float(p0[1])), 2.6)
		_ajouter_ennemi("chasse_" + id, p, str(c.get("groupe", "")), null, 1.4)
		var coul := Elements.couleur(str(c.get("element", "neutre")))
		for n in get_children():
			if n.has_meta("id_ennemi") and str(n.get_meta("id_ennemi")) == "chasse_" + id:
				for m in n.get_children():
					if m is Label3D:
						(m as Label3D).position.y *= 1.45  # le nom et le niveau restent au-dessus de la tête
					elif m is Node3D and not m is Area3D:
						(m as Node3D).scale *= 1.45
				EvolutionVisuel._particules(n, Vector3(0.0, 0.9, 0.0), 14, 1.4, [Color(coul, 0.9), Color(1.0, 0.85, 0.45, 0.6)], 0.09, 0.9, Vector2(0.2, 0.5))
		_piste(p, coul)


## L'Empire réagit aux choix (donnees/empire.json) : relève au haut de l'escalier d'un gardien libéré,
## escalier des soldats fermé par un gardien honoré, chasseurs d'Appelés après un gardien absorbé,
## représailles à l'étage 4 après la révolte des Cavés.
func _empire_zone() -> void:
	var zone := _nom_zone()
	var e := Empire.etage_escalier(zone)
	if e != "":
		var info: Dictionary = Empire.etages().get(e, {})
		var nom_g := str(info.get("nom_gardien", "le gardien"))
		var pt: Vector3 = points_arrivee.get("escalier", points_arrivee.get("depart", Vector3.ZERO))
		pt.y = 0.0
		var cote := Vector3(5.0, 0.0, -5.0) if pt.x <= 0.0 else Vector3(-5.0, 0.0, -5.0)
		match Empire.sort_dessous(e):
			"libere":
				_ajouter_ennemi("releve_" + e, _place_libre(pt + cote * 1.4, 3.0), str(info.get("releve", "")))
				_avis_imperial(_place_libre(pt + cote * 0.6, 1.6), "Marches piétinées", PackedStringArray([
					"Des traces de bottes toutes fraîches dans les marches. Depuis que %s est libre, plus rien ne garde cet escalier." % nom_g,
					"L'Empire en a profité : une relève est montée par ici, et elle tient le haut des marches."]))
			"honore":
				_avis_imperial(_place_libre(pt + cote * 0.6, 1.6), "Escalier des soldats", PackedStringArray([
					"Le passage que prenaient les soldats est fermé. En dessous, %s veille toujours à son poste." % nom_g,
					"Aucune relève impériale n'est montée par ici, et aucun chasseur non plus."]))
		if Empire.chasseurs_actifs(e):
			_avis_imperial(_place_libre(pt - cote * 0.6, 1.6), "Avis de prime", PackedStringArray([
				"« Prime de l'Empire des Cendres pour tout Appelé ramené au Faîte. Vivant de préférence. »",
				"Le sceau est frais. Ce que tu as absorbé leur fait peur : des chasseurs rôdent à cet étage."]))
	var ec := Empire.etage_chasseurs(zone)
	if ec != "" and Empire.chasseurs_actifs(ec):
		var ch: Dictionary = Empire.etages()[ec].get("chasseurs", {})
		var p0: Array = ch.get("pos", [0, 0])
		_ajouter_ennemi("chasseurs_" + ec, _place_libre(Vector3(float(p0[0]), 0.0, float(p0[1])), 3.0), str(ch.get("groupe", "")))
	if Empire.represailles_actives():
		var r := Empire.represailles()
		var zones: Dictionary = r.get("zones", {})
		if zones.has(zone):
			var p1: Array = zones[zone]
			_ajouter_ennemi("represailles_" + zone, _place_libre(Vector3(float(p1[0]), 0.0, float(p1[1])), 3.0), str(r.get("groupe", "")))
		if str(r.get("avis", "")) == zone:
			var pt2: Vector3 = points_arrivee.get("escalier", points_arrivee.get("depart", Vector3.ZERO))
			pt2.y = 0.0
			_avis_imperial(_place_libre(pt2 + Vector3(0.0, 0.0, -4.0), 1.6), "Avis de représailles", PackedStringArray([
				"« Les Cavés de la Fracture se sont soulevés. En représailles, la garnison des Fournaises est doublée. »",
				"Les patrouilles sont plus nombreuses, et elles ont ordre de ne laisser passer personne."]))


## Une bannière impériale plantée dans le sol, avec son texte à lire.
func _avis_imperial(pos: Vector3, titre: String, lignes: PackedStringArray) -> void:
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	var mat_mat := _materiau(Color(0.22, 0.2, 0.2))
	var hampe := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.05
	cy.bottom_radius = 0.06
	cy.height = 2.4
	cy.material = mat_mat
	hampe.mesh = cy
	hampe.position = Vector3(0.0, 1.2, 0.0)
	corps.add_child(hampe)
	var traverse := MeshInstance3D.new()
	var bt := BoxMesh.new()
	bt.size = Vector3(0.9, 0.06, 0.06)
	bt.material = mat_mat
	traverse.mesh = bt
	traverse.position = Vector3(0.0, 2.3, 0.0)
	corps.add_child(traverse)
	var toile := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(0.8, 1.2, 0.03)
	bx.material = _materiau(Color(0.36, 0.07, 0.09))
	toile.mesh = bx
	toile.position = Vector3(0.0, 1.66, 0.04)
	corps.add_child(toile)
	# L'emblème : un losange de cendre au centre de la bannière.
	var embleme := MeshInstance3D.new()
	var be := BoxMesh.new()
	be.size = Vector3(0.28, 0.28, 0.02)
	be.material = _materiau(Color(0.12, 0.1, 0.1), false)
	embleme.mesh = be
	embleme.rotation.z = PI / 4.0
	embleme.position = Vector3(0.0, 1.75, 0.065)
	corps.add_child(embleme)
	var col := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.25
	sh.height = 2.4
	col.shape = sh
	col.position = Vector3(0.0, 1.2, 0.0)
	corps.add_child(col)
	_ajouter_lieu(titre, lignes, pos + Vector3(0.0, 0.0, 0.6), "E : lire", Callable(), 2.6)


## Éclats de Voie (chasses.json › eclats_voie) : un éclat de cristal discret, qui ouvre une Voie avancée.
func _eclats_voie_zone() -> void:
	var table: Dictionary = Donnees.valeur("chasses", "eclats_voie", {})
	for id in table:
		var ec: Dictionary = table[id]
		if str(ec.get("zone", "")) != _nom_zone() or Partie.drapeaux.get("eclat_voie_" + str(id), false):
			continue
		var p0: Array = ec.get("pos", [0, 0])
		var pos := _place_libre(Vector3(float(p0[0]), 0.0, float(p0[1])), 2.0)
		var cristal := MeshInstance3D.new()
		var pr := PrismMesh.new()
		pr.size = Vector3(0.22, 0.55, 0.22)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.62, 0.89, 0.88, 0.85)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.emission_enabled = true
		m.emission = Color(0.62, 0.89, 0.88)
		m.emission_energy_multiplier = 1.4
		pr.material = m
		cristal.mesh = pr
		cristal.position = pos + Vector3(0.0, 0.45, 0.0)
		add_child(cristal)
		var tw := cristal.create_tween().set_loops()
		tw.tween_property(cristal, "rotation:y", TAU, 4.0).as_relative()
		var idv := str(id)
		var ref := {}
		ref.lieu = _lieu_discret("Éclat de cristal", PackedStringArray(), pos, "E : ramasser", func():
			Partie.drapeaux["eclat_voie_" + idv] = true
			Partie.ajouter_objet("eclat_voie_" + idv, 1)
			Sons.jouer("coffre")
			cristal.queue_free()
			var o := Donnees.entree("objets", "objets", "eclat_voie_" + idv)
			Journal.info("Éclat de Voie trouvé : %s." % idv)
			await _dire("Éclat de cristal", ["Reçu : %s." % o.get("nom", idv), str(o.get("desc", ""))])
			if ref.lieu:
				ref.lieu.queue_free(), 1.4)


## Traces de pas qui partent vers le centre de la zone et mènent à la bête.
func _piste(lieu: Vector3, coul: Color) -> void:
	var dir := (-lieu).normalized() if lieu.length() > 1.0 else Vector3(1.0, 0.0, 0.0)
	var cote := Vector3(-dir.z, 0.0, dir.x)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(coul.darkened(0.55), 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = coul
	mat.emission_energy_multiplier = 0.9
	var demi: float = taille_terrain / 2.0 - 1.0
	for k in 12:
		var d := 3.0 + k * 1.8
		var p := lieu + dir * d + cote * (0.35 if k % 2 == 0 else -0.35) + cote * sin(k * 0.7) * 0.9
		if absf(p.x) > demi or absf(p.z) > demi:
			break
		# Une empreinte fendue (deux onglons), tournée vers la bête.
		for doigt: float in [-1.0, 1.0]:
			var trace := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.07
			cyl.bottom_radius = 0.07
			cyl.height = 0.02
			cyl.radial_segments = 8
			cyl.material = mat
			trace.mesh = cyl
			trace.scale = Vector3(1.0, 1.0, 2.0)
			trace.position = p + cote * doigt * 0.08 + Vector3(0.0, 0.025, 0.0)
			trace.rotation.y = atan2(dir.x, dir.z) + doigt * 0.12
			trace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(trace)


func _recompense_chasse(id: String) -> void:
	if Chasses.etat(id) != "en_cours":
		return
	var gains := Chasses.recompenser(id)
	Partie.Plateforme.debloquer_succes("premiere_chasse")
	if Chasses.toutes().keys().all(func(k): return Chasses.etat(str(k)) == "finie"):
		Partie.Plateforme.debloquer_succes("tableau_complet")
	Journal.info("Chasse %s finie : %s." % [id, ", ".join(gains)])
	await get_tree().create_timer(0.8).timeout
	Sons.jouer("coffre")
	await _dire("Chasse", ["%s ne rôdera plus. Le trophée est à toi." % Chasses.chasse(id).get("nom", id), "Reçu : %s." % ", ".join(gains)])


## Une bête éveillée (combat unique, plus fort, qu'on ne peut pas apprivoiser) : une fois vaincue,
## son repaire livre un butin (un coffre, à sa place).
func _elite(id: String, pos: Vector3, groupe: String, butin: Dictionary) -> void:
	if id in Partie.ennemis_vaincus:
		_coffre("elite_" + id, pos, butin)
	else:
		_ajouter_ennemi(id, pos, groupe)


## Rôdeur de l'étage (donnees/rodeurs.json) : une bête éveillée deux rangs au-dessus, qui erre à découvert.
## Visible et évitable ; vaincue, son repaire livre un butin (coffre à sa place).
func _rodeur_zone() -> void:
	var t: Dictionary = Donnees.table("rodeurs", "rodeurs")
	for id in t:
		var r: Dictionary = t[id]
		if str(r.get("zone", "")) != _nom_zone():
			continue
		var p0: Array = r.get("pos", [0, 0])
		_elite("rodeur_" + str(id), _place_terrain(Vector3(float(p0[0]), 0.0, float(p0[1])), 2.0), str(r.get("groupe", "")), r.get("butin", {}))
		# Plus grand que ses semblables : on le reconnaît de loin.
		for n in get_children():
			if n.has_meta("id_ennemi") and str(n.get_meta("id_ennemi")) == "rodeur_" + str(id):
				for m in n.get_children():
					if m is Label3D:
						(m as Label3D).position.y *= 1.4  # le nom et le niveau restent au-dessus de la tête
					elif m is Node3D and not m is Area3D:
						(m as Node3D).scale *= 1.4
				_marque_rodeur(n, str(Donnees.entree("groupes", "groupes", str(r.get("groupe", ""))).get("nom", "Rôdeur")))


## Un rôdeur se repère de loin : une aura de braise au sol, une lueur et son nom au-dessus de lui.
func _marque_rodeur(n: Node, nom: String) -> void:
	var braise := Color(0.95, 0.32, 0.18)
	var aura := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = 1.8
	disque.bottom_radius = 1.8
	disque.height = 0.04
	aura.mesh = disque
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(braise, 0.28)
	mat.emission_enabled = true
	mat.emission = braise
	aura.material_override = mat
	aura.position.y = 0.05
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(aura)
	var lueur := OmniLight3D.new()
	lueur.light_color = braise
	lueur.light_energy = 1.6
	lueur.omni_range = 4.5
	lueur.position.y = 1.2
	n.add_child(lueur)
	# Son nom et son niveau : l'étiquette commune des ennemis (SUIVI P-171), posée par _ajouter_ennemi.
