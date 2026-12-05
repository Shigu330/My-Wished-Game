extends "res://scripts/monde/zone_decor.gd"
## Zone, couche 3 : les lieux (PNJ, passages, coffres, gravures, cristaux de palier, scènes à écouter, rumeurs, voyages). Voir zone_socle.gd.

## Noms flottants du monde (monstres, objets, récoltables), SUIVI P-171.
const Etiquettes := preload("res://scripts/monde/etiquettes_monstres.gd")


## Lieu ou objet avec lequel on interagit (même fonctionnement qu'un PNJ, sans corps).
## hauteur_nom : où son nom flotte (0 : pas de nom, quand un PNJ au même endroit l'affiche déjà).
func _ajouter_lieu(nom: String, lignes: PackedStringArray, pos: Vector3, invite: String, action: Callable, hauteur_nom := 1.6) -> Node3D:
	var lieu := Node3D.new()
	lieu.set_script(Pnj)
	lieu.nom = nom
	lieu.hauteur_nom = hauteur_nom
	lieu.lignes = lignes
	lieu.invite = invite
	lieu.rayon = 2.5
	lieu.se_tourne = false
	lieu.action = action
	lieu.position = pos
	add_child(lieu)
	carte.append({"type": "lieu", "noeud": lieu, "texte": nom})
	return lieu


func _ajouter_pnj(nom: String, lignes: PackedStringArray, pos: Vector3, couleur: Color, errance := 0.0, modele := "", invite := "", action := Callable()) -> Node3D:
	# « modele » : une apparence humaine (apparences.json) ou un modèle du catalogue (modeles.json).
	# Sans fichier, une capsule de la couleur donnée le remplace.
	var pnj := Node3D.new()
	pnj.set_script(Pnj)
	pnj.nom = nom
	pnj.lignes = lignes
	pnj.position = pos
	pnj.errance = errance
	if invite != "":
		pnj.invite = invite
	pnj.action = action
	var visuel: Node3D = null
	if modele != "":
		if not Personnages.apparence(modele).is_empty():
			visuel = Personnages.creer(modele, true)
		else:
			visuel = Modeles.instancier(modele, hash(nom))
	if visuel:
		pnj.add_child(visuel)
		pnj.visuel = visuel
		if visuel.has_meta("taille"):
			pnj.hauteur_nom = maxf((visuel.get_meta("taille") as Vector3).y + 0.4, 2.0)
	else:
		var corps := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.3
		capsule.height = 1.6
		capsule.material = _materiau(couleur)
		corps.mesh = capsule
		corps.position.y = 0.8
		pnj.add_child(corps)
	var obstacle := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var forme := CapsuleShape3D.new()
	forme.radius = 0.3
	forme.height = 1.6
	col.shape = forme
	col.position.y = 0.8
	obstacle.add_child(col)
	pnj.add_child(obstacle)
	add_child(pnj)
	carte.append({"type": "pnj", "noeud": pnj, "texte": nom, "couleur": couleur})
	# Ses postes de travail (donnees/routines.json) : ni herbes hautes ni fleurs n'y poussent,
	# sinon elles traversent ses jambes quand il s'accroupit.
	for etape in Pnj.routine(nom) + [{"vers": [pos.x, pos.z]}]:
		var v = etape.get("vers") if etape is Dictionary else null
		if v is Array and v.size() >= 2:
			carte.append({"type": "poste", "pos": Vector3(float(v[0]), 0.0, float(v[1])), "rayon": 1.3})
	return pnj


func _ajouter_passage(centre: Vector3, taille: Vector3, zone_cible: String, arrivee: String, texte: String) -> void:
	# Zone invisible : y entrer charge la zone cible, le héros apparaît au point « arrivee ».
	# Dans un étage, un passage vers un tronçon du même étage devient une ouverture dans le bord :
	# on y marche sans écran de chargement.
	if etage_parent != null and zone_cible != "":
		var voisin := Etages.troncon_de_scene(zone_cible)
		if not voisin.is_empty() and voisin.etage == etage_parent.id_etage:
			var demi := taille_terrain / 2.0
			var cote := ("nord" if centre.z < 0.0 else "sud") if absf(centre.z) >= absf(centre.x) else ("ouest" if centre.x < 0.0 else "est")
			var nord_sud := cote == "nord" or cote == "sud"
			_ouvertures.append({"cote": cote, "centre": centre.x if nord_sud else centre.z,
				"largeur": maxf(taille.x if nord_sud else taille.z, 4.0) + 1.0})
			return
	var passage := Area3D.new()
	passage.position = centre
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	passage.add_child(forme)
	add_child(passage)
	carte.append({"type": "passage", "pos": centre, "texte": texte, "ouvert": zone_cible != "" and ResourceLoader.exists(zone_cible)})
	passage.body_entered.connect(func(corps: Node3D) -> void:
		if corps.is_in_group("heros"):
			Partie.changer_zone(get_tree(), zone_cible, arrivee))


## Une gravure des bâtisseurs (donnees/gravures.json) : se lit, et se note dans le journal.
func _gravure(id: String, pos: Vector3, tourne := 0.0) -> void:
	var g := Donnees.entree("gravures", "gravures", id)
	if g.is_empty():
		return
	_objet_a_lire("stele", pos, tourne)
	var deja: bool = Partie.drapeaux.get("gravure_" + id, false)
	_ajouter_lieu(str(g.get("nom", "Gravure")), PackedStringArray(g.get("lignes", [])), pos + Vector3(0.0, 0.0, 0.4),
		"E : relire" if deja else "E : lire", func():
			if not Partie.drapeaux.get("gravure_" + id, false):
				Partie.drapeaux["gravure_" + id] = true
				Journal.info("Gravure trouvée : %s." % g.get("nom", id)), 2.3)


## Le nom flottant d'un récoltable (P-171) : le nom de l'objet qu'il donne (objets.json), puis « (pris) »
## une fois ramassé (drapeau ramasse_<id_lieu>). Posé à part du lieu, il reste quand le lieu disparaît.
## Le lieu du récoltable se crée alors avec hauteur_nom 0 (pas de second nom).
func _nom_recoltable(id_lieu: String, objet: String, pos: Vector3, hauteur := 1.3) -> Node3D:
	var point := Node3D.new()
	point.name = "Recoltable_" + id_lieu
	point.position = pos
	point.set_meta("recoltable", objet)
	add_child(point)
	var Q = load("res://scripts/systeme/quetes.gd")
	Etiquettes.poser_objet(self, point, Q.nom_objet(objet), hauteur,
		func() -> String: return "pris" if Q.ramasse(id_lieu) else "")
	return point


## Un coffre : s'ouvre une fois (drapeau coffre_<id>). contenu : {objet: quantité, "eclats": n}.
## « enferme » : le coffre est derrière un obstacle (niche des pouvoirs de terrain) ; on ne peut
## l'ouvrir qu'une fois l'obstacle levé (appeler alors corps.get_meta("liberer")). SUIVI P-59.
func _coffre(id: String, pos: Vector3, contenu: Dictionary, angle := 0.0, enferme := false) -> StaticBody3D:
	var ouvert: bool = Partie.drapeaux.get("coffre_" + id, false)
	# Les pièces de panoplie ne sont plus dans les coffres : chacune est gardée par une bête de chasse (Chasses).
	var sans_pano := {}
	for o in contenu:
		if not str(o).begins_with("pano_"):
			sans_pano[o] = contenu[o]
	contenu = sans_pano
	var corps := StaticBody3D.new()
	corps.position = pos
	corps.rotation.y = angle
	corps.set_meta("coffre", id)
	# Carte du sergent (Dabrel interrogé) : les coffres non ouverts des étages 1 et 2 sont sur la carte.
	if not ouvert and Partie.inventaire.has("carte_dabrel") and load("res://scripts/systeme/butin.gd").numero_etage(Partie.zone) <= 2:
		carte.append({"type": "lieu", "noeud": corps, "texte": "Coffre (carte du sergent)"})
	var charniere := _caisse_coffre(corps, ouvert)
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = Vector3(1.1, 0.8, 0.7)
	col.shape = f
	col.position.y = 0.4
	corps.add_child(col)
	add_child(corps)
	# Son nom flottant (P-171), « Coffre (vide) » une fois ouvert : le mot vient de donnees/etiquettes.json.
	var drapeau := "coffre_" + id
	Etiquettes.poser_objet(self, corps, Etiquettes.nom_objet("coffre"), 1.25,
		func() -> String: return "vide" if Partie.drapeaux.get(drapeau, false) else "")
	if ouvert:
		return corps
	var ref := {}
	var rendre_ouvrable := func() -> void:
		if ref.has("lieu"):
			return
		ref.lieu = _lieu_du_coffre(id, pos, contenu, charniere, ref, corps)
	if enferme:
		corps.set_meta("liberer", rendre_ouvrable)
	else:
		rendre_ouvrable.call()
	return corps


func _lieu_du_coffre(id: String, pos: Vector3, contenu: Dictionary, charniere: Node3D, ref: Dictionary, corps_coffre: Node3D) -> Node:
	# Sans nom au-dessus (hauteur 0) : le coffre porte déjà le sien, qui reste après l'ouverture.
	return _ajouter_lieu(Etiquettes.nom_objet("coffre"), PackedStringArray(), pos + Vector3(0.0, 0.0, 0.0), "E : ouvrir", func():
		Partie.drapeaux["coffre_" + id] = true
		Sons.jouer("coffre")
		# Coffre vidé : il quitte la carte et la boussole (repère de la carte du sergent compris), SUIVI P-63.
		for i in range(carte.size() - 1, -1, -1):
			var x = carte[i]
			if x is Dictionary and (x.get("noeud") == corps_coffre or x.get("noeud") == ref.get("lieu")):
				carte.remove_at(i)
		create_tween().tween_property(charniere, "rotation:x", -1.9, 0.5).set_trans(Tween.TRANS_BACK)
		var gains: PackedStringArray = []
		for o in contenu:
			if o == "eclats":
				Partie.ajouter_argent(int(contenu[o]))
				gains.append("%d Éclats" % int(contenu[o]))
			else:
				Partie.ajouter_objet(str(o), int(contenu[o]))
				if str(o).begins_with("pano_"):
					var r: Array = Partie.drapeaux.get("panoplie_recues", [])
					r.append(str(o))
					Partie.drapeaux["panoplie_recues"] = r
				gains.append("%s × %d" % [Donnees.entree("objets", "objets", str(o)).get("nom", o), int(contenu[o])])
		Journal.info("Coffre %s : %s." % [id, ", ".join(gains)])
		var Hud = load("res://scripts/interface/hud.gd")
		if get_tree().get_first_node_in_group("hud") != null:
			Hud.notifier(get_tree(), "Coffre : %s" % ", ".join(gains))
		else:
			var boite = get_tree().get_first_node_in_group("boite_dialogue")
			if boite:
				boite.ouvrir("Coffre", PackedStringArray(["Le couvercle grince.", "Reçu : %s." % ", ".join(gains)]))
				await boite.termine
		ref.lieu.queue_free(), 0.0)


## Le coffre du catalogue (modèle Meshy sur le PC, SUIVI P-173), coupé en deux pour que le couvercle s'ouvre
## (meshy.json › coffre › « couvercle » : hauteur relative de la coupe). Rend la charnière du couvercle.
## Repli sans modèle (CI) : la caisse faite de boîtes.
func _caisse_coffre(corps: Node3D, ouvert: bool) -> Node3D:
	var modele := Modeles.instancier("coffre", 0, {"hauteur": 0.85, "centrer": true})
	if modele:
		corps.add_child(modele)
		var pivot := Modeles.separer_couvercle(modele, float(Modeles.entree("coffre").get("couvercle", 0.62)))
		if pivot:
			if ouvert:
				pivot.rotation.x = -1.9
			return pivot
		modele.queue_free()
	corps.set_meta("repli", "coffre")
	var bois := _materiau(Color(0.45, 0.30, 0.18))
	var fer := _materiau(Color(0.36, 0.36, 0.38))
	var caisse := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(1.1, 0.6, 0.7)
	b.material = bois
	caisse.mesh = b
	caisse.position.y = 0.3
	corps.add_child(caisse)
	for x in [-0.42, 0.42]:
		var bande := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(0.08, 0.64, 0.74)
		bb.material = fer
		bande.mesh = bb
		bande.position = Vector3(x, 0.3, 0.0)
		corps.add_child(bande)
	# Le couvercle, pivoté autour de son bord arrière.
	var charniere := Node3D.new()
	charniere.position = Vector3(0.0, 0.6, -0.35)
	corps.add_child(charniere)
	var couvercle := MeshInstance3D.new()
	var bc := BoxMesh.new()
	bc.size = Vector3(1.14, 0.16, 0.74)
	bc.material = bois
	couvercle.mesh = bc
	couvercle.position = Vector3(0.0, 0.08, 0.35)
	charniere.add_child(couvercle)
	var serrure := MeshInstance3D.new()
	var bs := BoxMesh.new()
	bs.size = Vector3(0.16, 0.18, 0.05)
	bs.material = _materiau(Color(0.78, 0.64, 0.32))
	serrure.mesh = bs
	serrure.position = Vector3(0.0, 0.0, 0.73)
	couvercle.add_child(serrure)
	if ouvert:
		charniere.rotation.x = -1.9
	return charniere


## Cristal de palier : posé à l'arrivée de chaque étage. Le toucher ouvre ce palier pour toujours,
## et permet de rejoindre en quelques secondes n'importe quel autre palier déjà ouvert.
func _cristal_palier(pos: Vector3) -> void:
	var id_etage := Etages.etage_de_scene(chemin_scene())
	if id_etage == "":
		return
	Partie.drapeaux["palier_" + id_etage] = true
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	var socle := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.7
	c.bottom_radius = 0.9
	c.height = 0.4
	c.material = _materiau(Color(0.62, 0.62, 0.60))
	socle.mesh = c
	socle.position.y = 0.2
	corps.add_child(socle)
	var cristal := MeshInstance3D.new()
	var pr := PrismMesh.new()
	pr.size = Vector3(0.7, 1.8, 0.7)
	pr.material = Silhouettes.lumineux(Color(0.62, 0.89, 0.88), 1.6)
	cristal.mesh = pr
	cristal.position.y = 1.4
	corps.add_child(cristal)
	var col := CollisionShape3D.new()
	var f := CylinderShape3D.new()
	f.radius = 0.8
	f.height = 2.4
	col.shape = f
	col.position.y = 1.2
	corps.add_child(col)
	var l := OmniLight3D.new()
	l.light_color = Color(0.62, 0.89, 0.88)
	l.light_energy = 1.2
	l.omni_range = 6.0
	l.position.y = 1.6
	corps.add_child(l)
	# é19 : le cristal sur socle Meshy habille le cylindre et le prisme (même emprise, mêmes collisions).
	if _modele_ajuste("cristal_socle", corps, Vector3.ZERO, 0.0, Vector3(1.6, 2.6, 1.6)):
		socle.visible = false
		cristal.visible = false
	else:
		var tw := create_tween().set_loops()
		tw.tween_property(cristal, "rotation:y", TAU, 6.0).from(0.0)
	carte.append({"type": "passage", "pos": pos, "texte": "Palier", "ouvert": true})
	_ajouter_lieu("Cristal de palier", PackedStringArray(), pos, "E : voyager", func(): await _voyager(id_etage), 2.6)
	# Après le reste de la zone (feu de camp compris) : la scène à écouter se pose à l'écart (SUIVI P-82).
	_appeles_palier.call_deferred(id_etage, pos)


## Les autres Appelés au palier (donnees/paliers.json). En Solitaire, ceux qu'on a délivrés attendent là
## et racontent leur route ; en Compagnie, une petite scène entre deux Appelés de l'équipe, une fois.
func _appeles_palier(id_etage: String, pos: Vector3) -> void:
	if Partie.mode_solo == "seul":
		var eq := Partie.equipe_active()
		var absents: Array = []
		for id in Donnees.valeur("groupes", "equipe_depart", []):
			if not str(id) in eq:
				absents.append(str(id))
		var rencontres := ["appele_delivre", "appele_bassins", "appele_fracture"]
		var k := 0
		for i in mini(absents.size(), rencontres.size()):
			if not Partie.drapeaux.get(rencontres[i], false):
				continue
			var id: String = absents[i]
			var lignes := _replique_palier(Donnees.valeur("paliers", "solitaire", {}).get(id, {}).get(id_etage, []))
			if lignes.is_empty():
				continue
			var nom := Partie.nom_heros(str(id))
			var p := _place_libre(pos + Vector3(-2.4 + 2.4 * k, 0.0, 2.6), 1.2)
			_ajouter_pnj(nom, PackedStringArray(lignes), p, Color(0.62, 0.89, 0.88), 0.0, Personnages.apparence_combattant(id))
			k += 1
		return
	var cle := "scene_palier_" + id_etage
	if Partie.drapeaux.get(cle, false):
		return
	var eq2 := Partie.equipe_active()
	for sc in Donnees.valeur("paliers", "compagnie", {}).get(id_etage, []):
		var paire: Array = sc.get("paire", [])
		if paire.all(func(x): return str(x) in eq2):
			var noms := paire.map(func(x): return Partie.nom_heros(str(x)))
			var scene: Dictionary = sc
			# Un lambda garde la valeur d'une variable locale au moment où il est créé : le lieu passe
			# donc par un dictionnaire, rempli après coup.
			var ici := {}
			ici.lieu = _scene_a_ecouter(paire, "%s et %s" % noms, _place_libre(pos + Vector3(0.0, 0.0, 3.2), 3.5, true), func():
				if Partie.drapeaux.get(cle, false):
					await _dire("Palier", ["Ils se taisent. Tout a été dit pour cette fois."])
					return
				Partie.drapeaux[cle] = true
				_dissiper_spectres(ici.get("lieu"))
				var bloc: Array = []
				var qui := ""
				for l in scene.get("lignes", []):
					if str(l[0]) != qui and not bloc.is_empty():
						await _dire(qui, bloc)
						bloc = []
					qui = str(l[0])
					bloc.append(str(l[1]))
				if not bloc.is_empty():
					await _dire(qui, bloc))
			return


## Une scène à écouter (SUIVI P-82) : tant qu'elle n'a pas été vue, les héros qui la jouent sont là en
## formes spectrales (silhouettes lumineuses qui se font face), sous un titre lisible. Écouter les dissipe.
func _scene_a_ecouter(ids: Array, titre: String, pos: Vector3, action: Callable) -> Node3D:
	var lieu := _ajouter_lieu(titre, PackedStringArray(), pos, "E : écouter", action, 0.0)
	lieu.add_to_group("scene_a_ecouter")
	var spectre := ShaderMaterial.new()
	spectre.shader = load("res://shaders/spectre.gdshader")
	var n := ids.size()
	for i in n:
		var corps: Node3D = Personnages.creer(Personnages.apparence_combattant(str(ids[i])), true)
		# Sans modèle (fichier absent) : une silhouette simple, pour que la scène se voie quand même.
		if corps == null or corps.find_children("*", "GeometryInstance3D", true, false).is_empty():
			if corps:
				corps.free()
			corps = Node3D.new()
			var forme := MeshInstance3D.new()
			var capsule := CapsuleMesh.new()
			capsule.radius = 0.3
			capsule.height = 1.7
			forme.mesh = capsule
			forme.position.y = 0.85
			corps.add_child(forme)
		corps.name = "Spectre_%s" % str(ids[i])
		corps.add_to_group("spectre")
		# En demi-cercle, tournés l'un vers l'autre.
		var a := (float(i) - (n - 1) / 2.0) * 1.1
		corps.position = Vector3(a, 0.0, 0.0)
		corps.rotation.y = -PI / 2.0 if a < 0.0 else PI / 2.0
		for m in corps.find_children("*", "GeometryInstance3D", true, false):
			(m as GeometryInstance3D).material_override = spectre
			(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lieu.add_child(corps)
	var lueur := OmniLight3D.new()
	lueur.name = "Lueur"
	lueur.light_color = Color(0.62, 0.89, 0.88)
	lueur.light_energy = 0.9
	lueur.omni_range = 4.0
	lueur.shadow_enabled = false
	lueur.position.y = 1.2
	lueur.add_to_group("spectre")
	lieu.add_child(lueur)
	# Le titre, lisible même près d'un feu : grand, cerné, au-dessus des têtes.
	var t := Label3D.new()
	t.name = "TitreScene"
	t.text = titre
	t.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	t.font = load("res://scripts/systeme/charte.gd").police("titre_sc")
	t.font_size = 46
	t.outline_size = 16
	t.fixed_size = true
	t.pixel_size = Pnj.PIXEL_FIXE * 1.15
	t.modulate = Color(0.80, 0.97, 0.96)
	t.outline_modulate = Color(0.04, 0.06, 0.09, 0.95)
	t.position.y = 2.45
	t.no_depth_test = true
	t.render_priority = 10
	t.outline_render_priority = 9
	t.visibility_range_end = 12.0
	t.visibility_range_end_margin = 2.0
	t.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	t.add_to_group("spectre")
	lieu.add_child(t)
	return lieu


## La scène est écoutée : les formes spectrales s'effacent.
func _dissiper_spectres(lieu: Node3D) -> void:
	if lieu == null or not is_instance_valid(lieu):
		return
	for s in lieu.get_children():
		if s.is_in_group("spectre"):
			if s is Node3D and not s is Light3D:
				var tw := create_tween()
				tw.tween_property(s, "scale", Vector3(1.0, 1.15, 1.0), 0.6)
				tw.tween_callback(s.queue_free)
			else:
				s.queue_free()


## Première variante dont la condition tient : si (drapeau vrai), si_non (drapeau faux), si_valeur [drapeau, valeur].
func _replique_palier(variantes: Array) -> Array:
	for v in variantes:
		if v.has("si") and not Partie.drapeaux.get(str(v.si), false):
			continue
		if v.has("si_non") and Partie.drapeaux.get(str(v.si_non), false):
			continue
		if v.has("si_valeur") and str(Partie.drapeaux.get(str(v.si_valeur[0]), "")) != str(v.si_valeur[1]):
			continue
		if v.has("alignement") and _alignement_equipe() != str(v.alignement):
			continue
		if v.has("au_moins_sorts") and Partie.compter_sorts(str(v.au_moins_sorts[0])) < int(v.au_moins_sorts[1]):
			continue
		return v.get("lignes", [])
	return []


## Habitant d'un hameau dont la réplique suit les choix (donnees/rumeurs.json › hameaux › cle).
func _rumeur(cle: String) -> void:
	var h: Dictionary = Donnees.valeur("rumeurs", "hameaux", {}).get(cle, {})
	if h.is_empty():
		return
	var lignes := _replique_palier(h.get("variantes", []))
	if lignes.is_empty():
		return
	var p: Array = h.get("pos", [0, 0, 0])
	var nom_r := str(h.get("nom", "Habitant"))
	var lieu_r := nom_lieu() if has_method("nom_lieu") else ""
	# Ce qu'on a entendu est rangé dans le journal (onglet Rumeurs), sous l'habitant qui l'a dit.
	var noter := func():
		var r: Dictionary = Partie.drapeaux.get("rumeurs", {})
		var cle_r := str(hash(lignes))
		if r.has(cle_r):
			return
		r[cle_r] = {"nom": nom_r, "lieu": lieu_r, "lignes": lignes, "ordre": Time.get_unix_time_from_system()}
		Partie.drapeaux["rumeurs"] = r
		load("res://scripts/interface/hud.gd").notifier(get_tree(), "Noté dans le journal : ce qu'a dit %s" % nom_r)
	_ajouter_pnj(nom_r, PackedStringArray(lignes), Vector3(float(p[0]), float(p[1]), float(p[2])),
		Color(0.55, 0.50, 0.42), 1.5, str(h.get("modele", "pnj_cave")), "", noter)


func _voyager(ici: String) -> void:
	var options := []
	var cibles := []
	for id in Etages.etages():
		if id == ici or not Partie.drapeaux.get("palier_" + str(id), false):
			continue
		var t: Array = Etages.troncons(str(id))
		if t.is_empty():
			continue
		options.append({"texte": str(Etages.etage(str(id)).get("nom", id)), "detail": "Arriver au palier, près de l'escalier."})
		cibles.append(str(t[0].get("scene", "")))
	if options.is_empty():
		await _dire("Cristal de palier", ["Le cristal bourdonne doucement. Il attend d'autres paliers pour leur répondre."])
		return
	options.append({"texte": "Rester ici", "detail": ""})
	var i := await _demander_choix("Cristal de palier", "Le cristal répond aux autres paliers que tu as déjà touchés.", options, true)
	if i < 0 or i >= cibles.size():
		return
	Partie.sauver(chemin_scene(), heros.global_position)
	Partie.changer_zone(get_tree(), cibles[i], "depart")
