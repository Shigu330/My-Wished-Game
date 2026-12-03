extends "res://scripts/combat/arene_interface.gd"
## Arène de combat, couche visuels 3D : modèles, caméra, effets, animations des combattants.
## L'arène est découpée en couches qui s'étendent l'une l'autre (SUIVI P-47, audit A-12) :
## arene_base → arene_interface → arene_visuels → arene_gardiens → arene_regles → arene_menus → arene.
## Une couche n'appelle que ce qui est défini dans sa couche ou au-dessous. Les rares appels vers le
## haut passent par un « talon » vide, redéfini dans la couche du dessus (commentaire « Talon »).
## Ce fichier ne se charge pas seul : la scène et les tests chargent arene.gd.


# --- Règles ---

## Panoplies à 4 pièces : leurs effets durent tout le combat.
func _effets_panoplies(c) -> void:
	var pe := Artisanat.effets_combat(Voies.etat(str(c.id)).get("equipement", {}))
	for e in pe.effets:
		c.ajouter_effet(e, false)
	# L'élément et les effets spéciaux des 4 pièces sont déjà dans la fiche du héros (Voies.fiche).
	if float(pe.bouclier_pct) > 0.0:
		c.ajouter_effet({"id": "bouclier", "stat": "bouclier", "valeur": round(c.pv_max * float(pe.bouclier_pct) / 100.0), "tours": 999}, false)
	if float(pe.jauge) > 0.0:
		c.set_meta("jauge_panoplie", float(pe.jauge))


# --- Visuels 3D ---

func _materiau(couleur: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_TOON
	mat.set_shader_parameter("couleur", couleur)
	var contour := ShaderMaterial.new()
	contour.shader = SHADER_CONTOUR
	mat.next_pass = contour
	return mat


func _creer_decor() -> void:
	# L'arène reprend l'étage où le combat commence : sa voûte de cristal, sa brume, sa lumière
	# et la couleur du sol du tronçon (au lieu d'un fond violet uni).
	var id_etage := Etages.etage_de_scene(Partie.combat_retour_zone)
	var amb: Dictionary = Etages.etage(id_etage).get("ambiance", {}) if id_etage != "" else {}
	var couleur_sol := Color(0.40, 0.37, 0.31)
	if id_etage != "":
		var tr := Etages.troncon_a(id_etage, Partie.combat_retour_position)
		if tr.is_empty() and not Etages.troncons(id_etage).is_empty():
			tr = Etages.troncons(id_etage)[0]
		if not tr.is_empty():
			couleur_sol = tr.sol
	var env := Environment.new()
	if id_etage != "":
		var sky := Sky.new()
		sky.sky_material = load("res://scripts/monde/ciel.gd").materiau(amb, id_etage)
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 0.7
		env.ambient_light_energy = 0.6
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.16, 0.14, 0.19)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.5, 0.48, 0.58)
		env.ambient_light_energy = 0.7
	# Même image qu'en exploration (P-37) ; la brume reste un peu plus dense pour fondre le bord du sol.
	var Rendu = load("res://scripts/monde/rendu.gd")
	Rendu.regler(env, amb)
	if id_etage == "":
		env.ambient_light_energy = 0.7
	env.fog_light_color = Color(str(amb.get("brume", "#3a3542")))
	env.fog_density = maxf(float(amb.get("brume_densite", 0.006)) * 1.6, 0.008)
	env.fog_height_density = 0.0
	env.fog_sky_affect = 0.3
	Options.regler_environnement(env)
	var monde := WorldEnvironment.new()
	monde.environment = env
	add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-55.0, 25.0, 0.0)
	Rendu.regler_soleil(soleil, amb)
	add_child(soleil)
	# Le sol de la zone tout autour, puis l'aire du combat, un peu plus claire et tassée.
	var autour := MeshInstance3D.new()
	var grand := PlaneMesh.new()
	grand.size = Vector2(90.0, 90.0)
	grand.material = _materiau_sans_contour(couleur_sol.darkened(0.12))
	autour.mesh = grand
	autour.position.y = -0.12
	add_child(autour)
	var sol := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = 9.0
	disque.bottom_radius = 9.3
	disque.height = 0.2
	disque.radial_segments = 48
	disque.material = _materiau(couleur_sol.lerp(Color(0.55, 0.48, 0.38), 0.45))
	sol.mesh = disque
	sol.position.y = -0.1
	add_child(sol)
	# Cercle de rochers et de cristaux : en attente du tri du catalogue de décors gratuits
	# (voir _bordure_arene, à brancher ou remplacer ensuite).
	if Partie.drapeaux.get("arene_bordure_essai", false):
		_bordure_arene(couleur_sol, id_etage)
	var cam := Camera3D.new()
	cam.position = Vector3(1.0, 9.0, 15.0)
	cam.fov = 42.0
	add_child(cam)
	cam.look_at(Vector3(1.0, 0.3, 0.0))
	cam.make_current()
	_camera = cam
	_anneau_actif = _creer_anneau(C_OR)
	_anneau_cible = _creer_anneau(C_ENNEMI)


func _materiau_sans_contour(couleur: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_TOON
	mat.set_shader_parameter("couleur", couleur)
	return mat


## Un cercle de rochers et d'éclats de cristal autour de l'aire : le combat a lieu « quelque part »
## dans l'étage. Toujours la même disposition pour un même étage (graine fixe).
func _bordure_arene(couleur_sol: Color, id_etage: String) -> void:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash(id_etage + "arene")
	var roche := _materiau(couleur_sol.lerp(Color(0.52, 0.50, 0.48), 0.7))
	var cristal := StandardMaterial3D.new()
	cristal.albedo_color = Color(0.62, 0.89, 0.88, 0.85)
	cristal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cristal.emission_enabled = true
	cristal.emission = Color(0.62, 0.89, 0.88)
	cristal.emission_energy_multiplier = 0.6
	var n := 26
	for i in n:
		var a := TAU * i / n + hasard.randf_range(-0.08, 0.08)
		var r := hasard.randf_range(12.5, 19.0)
		var pos := Vector3(cos(a) * r, 0.0, sin(a) * r)
		# Devant la caméra (côté +Z), seulement des pierres basses : rien ne cache le combat.
		var devant := pos.z > 6.0
		var m := MeshInstance3D.new()
		if not devant and hasard.randf() < 0.25:
			var pr := PrismMesh.new()
			var h := hasard.randf_range(1.4, 3.2)
			pr.size = Vector3(0.6, h, 0.6)
			pr.material = cristal
			m.mesh = pr
			m.position = pos + Vector3(0.0, h * 0.45, 0.0)
			m.rotation = Vector3(hasard.randf_range(-0.25, 0.25), hasard.randf() * TAU, hasard.randf_range(-0.25, 0.25))
		else:
			var s := SphereMesh.new()
			var t := hasard.randf_range(0.5, 0.9) if devant else hasard.randf_range(0.7, 1.8)
			s.radius = t
			s.height = t * hasard.randf_range(1.0, 1.5)
			s.radial_segments = 8
			s.rings = 4
			s.material = roche
			m.mesh = s
			m.position = pos + Vector3(0.0, t * 0.25, 0.0)
			m.rotation.y = hasard.randf() * TAU
			m.scale = Vector3(1.0, hasard.randf_range(0.6, 0.9), hasard.randf_range(0.8, 1.2))
		add_child(m)


func _creer_anneau(couleur: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var tore := TorusMesh.new()
	tore.inner_radius = 0.55
	tore.outer_radius = 0.72
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = couleur
	tore.material = mat
	m.mesh = tore
	m.visible = false
	add_child(m)
	var t := create_tween().set_loops()
	t.tween_property(m, "scale", Vector3(1.1, 1.0, 1.1), 0.5)
	t.tween_property(m, "scale", Vector3.ONE, 0.5)
	return m


func _placer_anneau(anneau: MeshInstance3D, c) -> void:
	if c == null or c.noeud == null:
		anneau.visible = false
		return
	anneau.visible = true
	anneau.position = c.noeud.position + Vector3(0.0, 0.04, 0.0)
	(anneau.mesh.material as StandardMaterial3D).albedo_color = C_OR if anneau == _anneau_actif else (
		C_ALLIE if c.camp == "heros" else C_ENNEMI)


func _creer_equipes() -> void:
	Elements.charger()
	COMPETENCES = Donnees.table("competences", "competences")
	var equipe: Array = Partie.equipe_active()
	var groupe := Donnees.entree("groupes", "groupes", Partie.combat_groupe)
	if groupe.is_empty():
		groupe = Donnees.entree("groupes", "groupes", "patrouille_imperiale")
	# Chaque héros est suivi de sa créature du Pacte : dans la rangée choisie pour elle (menu Équipe ›
	# Formation), sinon dans celle de son héros.
	var camp_heros: Array = []
	for d in _fiches(equipe):
		camp_heros.append(d)
		if Partie.a_une_creature(d.id):
			var cr_d: Dictionary = Partie.creature(d.id)
			var fc := Creature.fiche_combat(cr_d, d.id, Creature.rangee(cr_d, str(d.get("rangee", "avant"))))
			fc.competences = fc.competences.filter(func(c): return COMPETENCES.has(c))
			camp_heros.append(fc)
	# Bêtes sauvages : les héros (pas les créatures) peuvent tenter de les apprivoiser.
	if groupe.get("sauvage", false) and COMPETENCES.has("apprivoiser"):
		for d in camp_heros:
			if not d.get("creature", false):
				d.competences.append("apprivoiser")
	# Équilibrage façon JDR : budget de menace selon le nombre de héros (voir rencontres.gd).
	# Une paire héros + créature = un personnage de JDR ; un héros seul compte pour une demi-paire.
	# Les alliés invités ne comptent pas : ils sont la récompense des choix d'avant.
	var nb_heros := camp_heros.size() / 2.0
	for d in _fiches(Partie.allies_du_combat(groupe)):
		d.allie = true
		camp_heros.append(d)
	_placer_camp(camp_heros, "heros", 1.0)
	var ennemis := _composer_ennemis(groupe, nb_heros)
	# Deux ennemis du même nom : on les distingue par une lettre (Sanglier A, Sanglier B).
	var compte := {}
	for d in ennemis:
		compte[d.nom] = int(compte.get(d.nom, 0)) + 1
	var vus := {}
	for d in ennemis:
		if compte[d.nom] > 1:
			vus[d.nom] = int(vus.get(d.nom, 0)) + 1
			d.nom = "%s %s" % [d.nom, "ABCDEFGH"[vus[d.nom] - 1]]
	_placer_camp(ennemis, "ennemis", -1.0)
	_generer_miniatures()


## Niveau de l'équipe : moyenne des niveaux des créatures du Pacte (1 sans créature).
func _niveau_equipe() -> int:
	var niveaux: Array = []
	for id in Partie.equipe_active():
		if Partie.a_une_creature(id):
			niveaux.append(int(Partie.creature(id).get("niveau", 1)))
	if niveaux.is_empty():
		return 1
	return maxi(1, int(round(niveaux.reduce(func(a, x): return a + x, 0) / float(niveaux.size()))))


func _niveau_entree(e) -> int:
	if e is Dictionary and e.has("animal"):
		return int(e.get("niveau", 1))
	if e is Dictionary and e.has("niveau"):
		return int(e.niveau)
	var id = e.id if e is Dictionary else e
	return int(Donnees.entree("combattants", "combattants", str(id)).get("niveau", 1))


## Ennemis du groupe pour nb_heros héros : on remplit le budget de menace, en affaiblissant
## ou en renforçant (élite) certains ennemis. Le détail va dans le journal du jeu.
func _composer_ennemis(groupe: Dictionary, nb_heros: float) -> Array:
	var niv_eq := _niveau_equipe()
	var entrees: Array = groupe.get("ennemis", []).map(func(e): return {"entree": e, "niveau": _niveau_entree(e)})
	var par_rang := maxi(1, int(Rencontres.regles().get("niveaux_par_rang", 3)))
	# Fosse sans fond : à chaque manche, des combattants plus hauts et une menace qui monte.
	var menace := str(groupe.get("menace", "moderee"))
	var manche := int(Partie.drapeaux.get("fosse_sf_manche", 0)) + 1
	if groupe.get("fosse_sans_fond", false):
		menace = "severe" if manche <= 3 else "extreme"
		entrees = entrees.map(func(x): return {"entree": x.entree, "niveau": maxi(int(x.niveau), niv_eq) + (manche - 1)})
	var compo := Rencontres.composer(entrees, menace, nb_heros, niv_eq, int(groupe.get("max", 0)))
	# Tour réveillée (après la fin) : les ennemis ordinaires reviennent deux rangs au-dessus de l'équipe.
	var reveil: bool = Rencontres.reveil_actif() and not groupe.get("boss", false)
	var rangs_reveil := int(Rencontres.regles().get("reveil", {}).get("rangs", 2))
	var liste: Array = []
	for ch in compo.ennemis:
		var e = ch.entree
		var aj: int = ch.ajustement
		# Faune de la carte : son niveau est affiché au-dessus d'elle, on le respecte.
		if groupe.get("niveau_fixe", false):
			aj = 0
		var fiches: Array
		if reveil:
			# Réveil : niveau de l'équipe (au moins), plus deux rangs ; le budget ne l'affaiblit plus.
			var niv_r := maxi(int(ch.niveau), niv_eq) + rangs_reveil * par_rang
			aj = 0
			if e is Dictionary and e.has("animal"):
				var er: Dictionary = e.duplicate()
				er.niveau = niv_r
				fiches = _fiches([er])
			else:
				fiches = _fiches([{"id": e.id if e is Dictionary else e, "niveau": niv_r}])
			for d in fiches:
				d.role = "%s · réveillé" % d.get("role", "")
		elif groupe.has("echo") or groupe.get("fosse_sans_fond", false):
			# Écho d'un gardien, Fosse sans fond : jamais sous le niveau de l'équipe (un rang au-dessus pour l'Écho).
			var niv_min := niv_eq + (par_rang if groupe.has("echo") else 0)
			var id_e = e.id if e is Dictionary else e
			fiches = _fiches([{"id": id_e, "niveau": maxi(int(ch.niveau), niv_min)}])
			for d in fiches:
				var f := Rencontres.facteurs(aj)
				for st in f:
					if d.has(st):
						d[st] = maxi(1, int(round(float(d[st]) * float(f[st]))))
				if groupe.get("fosse_sans_fond", false) and manche > 1:
					var mf := 1.0 + float(Rencontres.regles().get("fosse_sans_fond", {}).get("par_manche", 0.05)) * (manche - 1)
					for st in ["pv_max", "attaque", "magie", "defense", "resistance"]:
						d[st] = maxi(1, int(round(float(d[st]) * mf)))
		elif e is Dictionary and e.has("animal"):
			# Bête : l'ajustement change vraiment son niveau.
			var e2: Dictionary = e.duplicate()
			e2.niveau = maxi(1, int(ch.niveau) + aj * par_rang)
			fiches = _fiches([e2])
		else:
			fiches = _fiches([e])
			for d in fiches:
				var f := Rencontres.facteurs(aj)
				for st in f:
					if d.has(st):
						d[st] = maxi(1, int(round(float(d[st]) * float(f[st]))))
		for d in fiches:
			if aj != 0:
				d.role = "%s · %s" % [d.get("role", ""), Rencontres.nom_ajustement(aj)]
			d.ajustement = aj
			liste.append(d)
	# Gardiens absorbés : l'Empire, aux abois, devient brutal (donnees/empire.json › brutal).
	if Empire.rendre_brutal(groupe, liste):
		Journal.info("Empire brutal (%d gardien(s) absorbé(s)) : %s." % [Empire.niveau_brutal(), groupe.get("nom", "?")])
	# Contrainte du Pacte « Cendre » : tous les ennemis, gardiens compris, en version élite.
	if Partie.contrainte("cendre"):
		var el: Dictionary = Donnees.valeur("contraintes", "elite", {})
		for d in liste:
			for st in el:
				if d.has(st):
					d[st] = maxi(1, int(round(float(d[st]) * float(el[st]))))
	# Bête de chasse (donnees/chasses.json) : le chef du groupe est un mini-boss, plus coriace, qui porte le nom de la chasse.
	if groupe.get("trophee", false) and not liste.is_empty():
		var chef: Dictionary = liste[0]
		var bonus: Dictionary = Donnees.valeur("chasses", "bonus_trophee", {})
		for st in bonus:
			if chef.has(st):
				chef[st] = maxi(1, int(round(float(chef[st]) * float(bonus[st]))))
		chef.nom = str(groupe.get("nom", chef.nom))
		chef.role = "bête de chasse"
		Journal.info("Rencontre « %s » : %.1f paires héros + créature, niveau %d, menace %s, budget %d, dépensé %d → %s" % [
		groupe.get("nom", "?"), nb_heros, niv_eq, groupe.get("menace", "moderee"), compo.budget, compo.depense,
		", ".join(liste.map(func(d): return "%s%s" % [d.nom, (" (%s)" % Rencontres.nom_ajustement(d.ajustement)) if d.ajustement != 0 else ""]))])
	return liste


## Numéro de l'étage où se joue le combat (1 hors des étages : hameau, route, Montée…).
func _numero_etage() -> int:
	var sc := str(Partie.combat_retour_zone)
	var id := Etages.etage_de_scene(sc)
	if id == "":
		id = str(Etages.troncon_de_scene(sc).get("etage", ""))
	return maxi(1, int(id.get_slice("_", 1))) if id != "" else 1


## Données des combattants à partir de leurs identifiants ; une compétence inconnue est ignorée.
func _fiches(ids: Array) -> Array:
	var liste: Array = []
	for id in ids:
		var niv_impose := 0
		if id is Dictionary and id.has("id"):
			niv_impose = int(id.get("niveau", 0))  # {id, niveau} : combattant monté à ce niveau
			id = id.id  # {id} : combattant ordinaire
		if id is Dictionary:
			# Bête sauvage : {animal, niveau} → stats de créature de ce niveau.
			if Creature.animal(id.get("animal", "")).is_empty():
				continue
			# Une bête sauvage connaît toute sa liste jusqu'à son niveau (P-79).
			var bete := Creature.nouvelle(id.get("animal", ""), int(id.get("niveau", 1)))
			bete.eveil = str(id.get("eveil", ""))  # « flore » : un individu déjà éveillé
			Creature.tirer_traits(bete, rng)
			var fb := Creature.fiche_combat(bete, "", Creature.animal(bete.animal).get("rangee", "avant"))
			fb.id = "sauvage_%d" % liste.size()
			fb.nom = Creature.nom(bete) if bete.eveil != "" else Creature.animal(bete.animal).get("nom", bete.animal)
			fb.eveil = bete.eveil
			fb.role = "bête sauvage"
			var noms_traits: Array = bete.get("traits", []).map(func(t): return str(Creature.trait_(str(t)).get("nom", t)))
			if bete.get("variante", "") != "":
				noms_traits.append(str(Donnees.entree("traits", "variantes", str(bete.variante)).get("nom", "")))
			if not noms_traits.is_empty():
				fb.role += " · " + ", ".join(noms_traits)
			fb.sauvage = true
			fb.animal = bete.animal
			fb.creature = false
			fb.erase("maitre")
			fb.competences = fb.competences.filter(func(c): return COMPETENCES.has(c))
			Partie.voir_animal(bete.animal)
			liste.append(fb)
			continue
		var d := Donnees.entree("combattants", "combattants", id).duplicate(true)
		if d.is_empty():
			push_warning("Combattant inconnu : " + str(id))
			continue
		if d.get("camp", "") == "heros":
			# Héros : niveau, Voies, passifs et équipement (voies.gd), triche comprise.
			d = Voies.fiche(str(id))
		else:
			d.id = id
			# Niveau imposé par le groupe : il grandit comme un héros (voies.json › croissance).
			var niv0 := int(d.get("niveau", 1))
			if niv_impose > niv0:
				var cr: Dictionary = Voies.regles().get("croissance", {})
				for s in cr:
					if d.has(s):
						d[s] = int(round(float(d[s]) + float(cr[s]) * (niv_impose - niv0)))
				d.niveau = niv_impose
			# Stats changées par la triche (console).
			var modifs: Dictionary = Partie.modifs_combattants.get(id, {})
			for s in modifs:
				d[s] = modifs[s]
		var comps: Array = d.get("competences", [])
		d.competences = comps.filter(func(c): return COMPETENCES.has(c))
		if d.competences.is_empty():
			d.competences = ["attaque"] if COMPETENCES.has("attaque") else []
		liste.append(d)
	return liste


func _placer_camp(liste: Array, camp: String, cote: float) -> void:
	var par_rangee := {"avant": [], "arriere": []}
	for d in liste:
		var c = Combattant.creer(d)
		c.camp = camp
		if camp == "heros":
			# Les blessures restent d'un combat à l'autre (repos au sanctuaire ou au feu de camp).
			c.pv = maxi(1, Partie.pv_actuels(c.id, c.pv_max))
			if not c.creature and not c.allie:
				_effets_panoplies(c)
		if not par_rangee.has(c.rangee):
			c.rangee = "avant"
		c.couleur = Elements.couleur(c.element_principal())
		par_rangee[c.rangee].append(c)
		combattants.append(c)
	# P-148 : chaque corps est posé selon sa taille réelle (boîte englobante de son modèle), pour qu'aucun ne
	# traverse un autre (avant : 2,4 m entre deux voisins et 2 m entre les rangées, quelle que soit la bête ;
	# le loup de cendre était posé sur l'éclaireur). Les petits modèles gardent les places d'avant.
	var tailles := {}
	for rangee in par_rangee:
		for c in par_rangee[rangee]:
			_creer_visuel(c, Vector3(cote * 2.0, 0.0, 0.0))
			tailles[c] = emprise(c.noeud)
	var places := _positions_rangees(par_rangee, tailles, cote)
	for c in places:
		if c.noeud:
			(c.noeud as Node3D).position = places[c]


## Places d'un camp rangée par rangée (P-148), selon la taille réelle des corps : la rangée avant à 2 m du centre,
## la rangée arrière derrière elle selon la profondeur des corps ; le long d'une rangée, au moins 2,4 m d'un centre à
## l'autre, plus si les corps sont larges ou hauts. Rend {combattant: position}. Sert au début du combat et quand un
## combattant change de rangée (P-151), pour que la formation reste nette.
func _positions_rangees(par_rangee: Dictionary, tailles: Dictionary, cote: float) -> Dictionary:
	var places := {}
	var x_avant := cote * 2.0
	var prof_avant := 0.0
	for c in par_rangee.get("avant", []):
		prof_avant = maxf(prof_avant, tailles[c].size.x / 2.0)
	var prof_arriere := 0.0
	for c in par_rangee.get("arriere", []):
		prof_arriere = maxf(prof_arriere, tailles[c].size.x / 2.0)
	var x_arriere := cote * maxf(4.0, 2.0 + prof_avant + prof_arriere + ECART_CORPS)
	for rangee in par_rangee:
		var groupe: Array = par_rangee[rangee]
		if groupe.is_empty():
			continue
		var x := x_avant if rangee == "avant" else x_arriere
		# Largeurs le long de la rangée : au moins 2,4 m d'un centre à l'autre, plus si les corps sont larges.
		var pas: Array = []
		for i in groupe.size():
			var largeur: float = (tailles[groupe[i]] as AABB).size.z
			pas.append(largeur)
		var centres: Array = [0.0]
		for i in range(1, groupe.size()):
			# La caméra regarde l'arène de biais (environ 30°) : un corps haut, plus près d'elle, cache celui de
			# derrière s'ils sont trop proches ; l'écart grandit avec la hauteur du corps de devant.
			var haut_devant: float = (tailles[groupe[i]] as AABB).size.y
			var d := maxf(maxf(2.4, (float(pas[i - 1]) + float(pas[i])) / 2.0 + ECART_CORPS), HAUTEUR_VERS_ECART * haut_devant)
			centres.append(float(centres[i - 1]) + d)
		var total := float(centres[-1])
		for i in groupe.size():
			places[groupe[i]] = Vector3(x, 0.0, float(centres[i]) - total / 2.0)
	return places


## P-151 : nouvelles places de tout un camp (debout, visibles), rangée par rangée, dans l'ordre où ils sont à l'écran.
func disposition_camp(camp: String) -> Dictionary:
	var par_rangee := {"avant": [], "arriere": []}
	var tailles := {}
	var corps: Array = combattants.filter(func(x): return x.camp == camp and x.vivant() and x.noeud != null and (x.noeud as Node3D).visible)
	corps.sort_custom(func(a, b): return (a.noeud as Node3D).position.z < (b.noeud as Node3D).position.z)
	for c in corps:
		par_rangee["avant" if c.rangee == "avant" else "arriere"].append(c)
		tailles[c] = emprise(c.noeud)
	return _positions_rangees(par_rangee, tailles, 1.0 if camp == "heros" else -1.0)


## Cadrage (P-148, suite) : la caméra du combat recule (dans son axe) et se centre sur les combattants jusqu'à
## ce que chaque corps soit entièrement à l'écran et hors des panneaux de l'interface (bandeau du haut, menu,
## équipe, fiches), en 16:9 comme en 16:10. Un petit combat garde le cadrage d'avant. Rend le recul appliqué (m).
const CAMERA_DEFAUT := Vector3(1.0, 9.0, 15.0)
const VISEE_DEFAUT := Vector3(1.0, 0.3, 0.0)


func cadrer_camera() -> float:
	if _camera == null:
		return 0.0
	# L'interface doit avoir pris sa taille (une image) avant qu'on mesure ses panneaux.
	if is_inside_tree():
		await get_tree().process_frame
	var corps: Array = combattants.filter(func(c): return c.noeud != null and (c.noeud as Node3D).visible)
	if corps.is_empty():
		return 0.0
	var mini := Vector2(INF, INF)
	var maxi := Vector2(-INF, -INF)
	for c in corps:
		var p: Vector3 = (c.noeud as Node3D).global_position
		mini = Vector2(minf(mini.x, p.x), minf(mini.y, p.z))
		maxi = Vector2(maxf(maxi.x, p.x), maxf(maxi.y, p.z))
	var visee := Vector3((mini.x + maxi.x) / 2.0, VISEE_DEFAUT.y, (mini.y + maxi.y) / 2.0)
	# On garde la visée d'avant tant qu'elle suffit : seul le recul change, pas l'angle.
	var dir := (CAMERA_DEFAUT - VISEE_DEFAUT).normalized()
	var dist0 := (CAMERA_DEFAUT - VISEE_DEFAUT).length()
	for k in 41:
		var cible := VISEE_DEFAUT if k == 0 else visee
		_camera.position = cible + dir * (dist0 + 0.5 * k)
		_camera.look_at(cible)
		if cadrage_libre(corps).is_empty():
			return 0.5 * k
	return 20.0


## Les corps mal cadrés : hors de l'écran, ou sous un panneau de l'interface. [] si tout est bien vu.
func cadrage_libre(corps: Array = []) -> Array:
	if corps.is_empty():
		corps = combattants.filter(func(c): return c.noeud != null and (c.noeud as Node3D).visible)
	var ecran := get_viewport().get_visible_rect().grow(-2.0)
	var panneaux: Array = []
	for p in find_children("*", "PanelContainer", true, false):
		var pc := p as PanelContainer
		if pc.is_visible_in_tree() and pc.size.x > 40.0 and pc.size.y > 30.0 and pc != _fiche_panneau and pc != _apercu_panneau:
			panneaux.append(pc.get_global_rect().grow(-2.0))
	var mauvais: Array = []
	for c in corps:
		var r := rect_ecran(c.noeud)
		if not ecran.encloses(r):
			mauvais.append([c.nom, "hors de l'écran"])
			continue
		for pr in panneaux:
			if (pr as Rect2).intersects(r):
				mauvais.append([c.nom, "sous un panneau"])
				break
	return mauvais


## Rectangle à l'écran d'un corps : les 8 coins de sa boîte englobante, projetés par la caméra du combat.
func rect_ecran(n: Node3D) -> Rect2:
	var b: AABB = emprise(n)
	var r := Rect2()
	for k in 8:
		var p2: Vector2 = _camera.unproject_position(n.global_transform * b.get_endpoint(k))
		r = Rect2(p2, Vector2.ZERO) if k == 0 else r.expand(p2)
	return r


## P-150 : place d'un corps qui arrive en cours de combat (renfort d'un gardien), selon la taille réelle des corps
## (comme P-148) : au sol, il ne touche aucun autre corps (écart ECART_CORPS) ; vu de la caméra, il ne cache pas plus
## d'un tiers d'un corps de son camp et n'est pas caché à plus d'un tiers. On cherche la place libre la plus proche
## de « pres_de », dans la rangée demandée (P-151 : « avant » à la ligne de front, « arriere » derrière ; vide = toutes,
## de l'avant vers l'arrière). Le nœud doit être à l'échelle 1.
func place_libre(n: Node3D, camp: String, pres_de: Vector3, rangee := "") -> Vector3:
	var cote := -1.0 if camp == "ennemis" else 1.0
	var b: AABB = emprise(n)
	var autres: Array = combattants.filter(func(x): return x.noeud != null and x.noeud != n and (x.noeud as Node3D).visible)
	var sols: Array = []
	for x in autres:
		var bx: AABB = emprise(x.noeud)
		var px: Vector3 = (x.noeud as Node3D).position
		sols.append(Rect2(px.x + bx.position.x, px.z + bx.position.z, bx.size.x, bx.size.z).grow(ECART_CORPS / 2.0))
	var meilleur := Vector3.INF
	var score_min := INF
	var depart := n.position
	var lignes: Array = [2.0, 4.2, 6.4, 8.6]
	if rangee == "avant":
		lignes = [2.0, 1.4]
	elif rangee == "arriere":
		lignes = [4.4, 6.6, 8.8]
	for rang in lignes.size():
		var x := cote * float(lignes[rang])
		for k in 61:
			var z := 0.6 * float((k + 1) / 2) * (1.0 if k % 2 == 0 else -1.0)
			var pos := Vector3(x, 0.0, z)
			var sol := Rect2(pos.x + b.position.x, pos.z + b.position.z, b.size.x, b.size.z).grow(ECART_CORPS / 2.0)
			if sols.any(func(r): return (r as Rect2).intersects(sol)):
				continue
			var score := pos.distance_to(pres_de) + 1.5 * rang
			if score >= score_min:
				continue
			if _camera != null:
				n.position = pos
				var r1 := _rect_plein(n)
				var cache := false
				for y in autres:
					if y.camp != camp:
						continue
					var r2 := _rect_plein(y.noeud)
					# Marge bien sous le tiers : la caméra peut encore reculer au recadrage.
					if r1.intersection(r2).get_area() > 0.15 * minf(r1.get_area(), r2.get_area()):
						cache = true
						break
				if cache:
					continue
			meilleur = pos
			score_min = score
	n.position = depart
	return meilleur if meilleur != Vector3.INF else depart


## Rectangle à l'écran d'un corps à sa taille pleine (un renfort qui sort du sol est encore aplati).
func _rect_plein(n: Node3D) -> Rect2:
	var b: AABB = emprise(n)
	var t := Transform3D(n.global_transform.basis.orthonormalized(), n.global_transform.origin)
	var r := Rect2()
	for k in 8:
		var p2: Vector2 = _camera.unproject_position(t * b.get_endpoint(k))
		r = Rect2(p2, Vector2.ZERO) if k == 0 else r.expand(p2)
	return r


## P-148 : espace laissé entre deux corps voisins (m), et écart minimal par mètre de hauteur du corps de devant
## (vu de la caméra du combat, pour qu'il ne passe pas sur celui de derrière).
const ECART_CORPS := 0.3
const HAUTEUR_VERS_ECART := 1.8


## Emprise au sol d'un combattant : boîte englobante de tous ses maillages, relative à sa position (taille
## en x et z ; y ignoré). Les étiquettes et effets ne comptent pas.
func emprise(n: Node3D) -> AABB:
	var boite := AABB()
	var premier := true
	if n == null:
		return AABB(Vector3(-0.4, 0, -0.4), Vector3(0.8, 1.6, 0.8))
	var base := n.global_transform.affine_inverse()
	for v in n.find_children("*", "MeshInstance3D", true, false):
		var mi := v as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var b: AABB = (base * mi.global_transform) * mi.get_aabb()
		boite = b if premier else boite.merge(b)
		premier = false
	if premier:
		return AABB(Vector3(-0.4, 0, -0.4), Vector3(0.8, 1.6, 0.8))
	return boite


func _creer_visuel(c, pos: Vector3) -> void:
	var n := Node3D.new()
	n.position = pos
	# Humains : modèle VRoid (donnees/apparences.json), tourné vers le camp d'en face. Sinon capsule.
	var perso: Node3D = null
	if not c.creature and not c.sauvage:
		var ap := Personnages.apparence_combattant(c.id)
		if ap != "":
			perso = Personnages.creer(ap, false, str(c.id) if c.camp == "heros" and Partie.equipe.has(c.id) else "")
			if perso and c.camp == "heros" and not Partie.simulation:
				EvolutionVisuel.marque_chaos(perso, str(c.id))
	# Bêtes et monstres : modèle animé du catalogue (donnees/modeles.json), par « modele » ou par l'animal.
	var nom_modele: String = c.modele if c.modele != "" else c.animal
	var haut_nom := float(c.gardien.get("hauteur_nom", 1.55 if c.creature else 2.15))
	var est_bete := false
	if perso == null and nom_modele != "":
		var reglages_bete := _reglages_stade(c, nom_modele)
		if c.variante != "":
			reglages_bete.merge(Creature.reglages_variante(c.variante, reglages_bete.get("teinte", Modeles.entree(nom_modele).get("teinte", [1.0, 1.0, 1.0]))), true)
		var bete := Modeles.instancier(nom_modele, hash(c.id), reglages_bete)
		if bete:
			bete.name = "Bete"
			if c.stade >= 2:
				_aura_stade(bete, c)
			elif c.creature and c.maitre != "" and not Partie.simulation:
				# La Marque du Chaos se voit aussi sur la créature du héros (son aura de Forme la montre déjà).
				EvolutionVisuel.marque_chaos(bete, str(c.maitre))
			if bool(Modeles.entree(nom_modele).get("vole", false)):
				bete.position.y = 0.8
			bete.rotation.y = atan2(-signf(pos.x), 0.0)
			n.add_child(bete)
			n.set_meta("bete", bete)
			if bete.has_meta("animations"):
				(bete.get_meta("animations") as AnimationPlayer).seek(randf() * 1.5)
			if not c.gardien.has("hauteur_nom"):
				haut_nom = (bete.get_meta("taille") as Vector3).y + bete.position.y + 0.45
			perso = bete
			est_bete = true
	if est_bete:
		pass
	elif perso == null and c.silhouette != "":
		perso = _silhouette(c)
		if perso:
			perso.rotation.y = atan2(-signf(pos.x), 0.0)
			n.add_child(perso)
	elif perso:
		perso.rotation.y = atan2(-signf(pos.x), 0.0)  # regarde vers le centre de l'arène
		n.add_child(perso)
		var anims := Personnages.animations_de(perso)
		if anims and anims.has_animation("Idle"):
			anims.play("Idle")
			anims.seek(randf() * 2.0)
	if perso == null:
		var corps := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.30 if c.creature else 0.35
		capsule.height = 1.0 if c.creature else (1.6 if c.camp == "heros" else 1.4)
		capsule.material = _materiau(c.couleur)
		corps.mesh = capsule
		corps.position.y = capsule.height / 2.0
		n.add_child(corps)
	if perso:
		n.set_meta("modele", perso)
	var e := Label3D.new()
	e.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	e.position.y = haut_nom
	e.font_size = 36
	e.outline_size = 12
	e.pixel_size = 0.006
	e.modulate = C_TEXTE
	n.add_child(e)
	add_child(n)
	c.noeud = n
	c.etiquette = e


## Joue une animation (Idle, Attack, Hit, Death…) sur une bête du catalogue, puis revient au repos.
## Un personnage humanoïde (héros…) joue le geste de donnees/animations_combat.json (P-48) : Attack (selon
## l'arme), Sort, Hit, Esquive, Death (le K.O. reste au sol), Idle.
func _animer(c, role: String, retour := true) -> bool:
	if c.noeud != null and not c.noeud.has_meta("bete") and c.noeud.has_meta("modele"):
		return _geste_humanoide(c, role, retour)
	if c.noeud == null or not c.noeud.has_meta("bete"):
		return false
	var bete: Node3D = c.noeud.get_meta("bete")
	if not Modeles.jouer(bete, role):
		return false
	if retour:
		# Tween porté par la bête : s'il est libéré (fin de combat), le rappel disparaît avec lui.
		var tw := bete.create_tween()
		tw.tween_interval(0.9)
		tw.tween_callback(func():
			if c.vivant():
				Modeles.jouer(bete, "Idle"))
	return true


## Le nom du geste UAL1 d'un rôle pour ce combattant (table donnees/animations_combat.json), "" s'il n'y en a pas.
func geste_de(c, role: String) -> String:
	var cle: String = {"Attack": "attaque", "Sort": "sort", "Hit": "coup_recu", "Esquive": "esquive", "Death": "ko", "Idle": "repos", "Victoire": "victoire"}.get(role, "")
	if cle == "":
		return ""
	var v = Donnees.valeur("animations_combat", cle, "")
	if cle == "attaque" and v is Dictionary:
		var fam := _famille_arme(c)
		v = v.get(fam, v.get("defaut", ""))
	if v is Array:
		return str(v[randi() % v.size()]) if not v.is_empty() else ""
	return str(v)


func _geste_humanoide(c, role: String, retour: bool) -> bool:
	var lecteur := Personnages.animations_de(c.noeud.get_meta("modele"))
	var nom := geste_de(c, role)
	if lecteur == null or nom == "" or not lecteur.has_animation(nom):
		return false
	lecteur.play(nom, 0.12)
	c.noeud.set_meta("geste", nom)
	if retour and role != "Death" and role != "Idle":
		var repos := str(Donnees.valeur("animations_combat", "repos", "Idle"))
		var tw: Tween = (c.noeud as Node).create_tween()
		tw.tween_interval(float(Donnees.valeur("animations_combat", "retour", 0.9)))
		tw.tween_callback(func():
			if c.vivant() and lecteur.has_animation(repos):
				lecteur.play(repos, 0.25)
				c.noeud.set_meta("geste", repos))
	return true


## Silhouettes faites de formes simples, en attendant de vrais modèles.
func _silhouette(c) -> Node3D:
	var Silhouettes = load("res://scripts/monde/silhouettes.gd")
	var n: Node3D = Silhouettes.creer(c.silhouette)
	if n and not c.gardien.is_empty():
		n.scale = Vector3.ONE * float(c.gardien.get("echelle_arene", 0.7))
	return n


## Famille de l'arme d'un héros (épée, hache…), "" pour une créature ou un ennemi.
func _famille_arme(c) -> String:
	if c.camp != "heros" or c.creature or not Partie.equipe.has(c.id):
		return ""
	var arme := str(Voies.etat(c.id).get("equipement", {}).get("arme", ""))
	if arme == "":
		return "poings"
	return str(Voies.objet(arme).get("equipement", {}).get("famille", ""))


func _elan(acteur, cible, comp := {}) -> void:
	if acteur.noeud == null or cible.noeud == null:
		return
	# Sort : un geste de lanceur sur place, sans élan (P-48).
	if str(comp.get("nature", "")) == "magique":
		_animer(acteur, "Sort")
		return
	if acteur.animal != "" and randf() < 0.5:
		Sons.jouer_parmi(["cri_" + acteur.animal, "cri"], 0.1, "Creatures")
	if bool(Options.valeur("animations_reduites")):
		_animer(acteur, "Attack")
		return
	var depart: Vector3 = acteur.noeud.position
	var vers: Vector3 = depart.lerp(cible.noeud.position, 0.3)
	_animer(acteur, "Attack")
	var t := create_tween()
	t.tween_property(acteur.noeud, "position", vers, 0.15)
	t.tween_property(acteur.noeud, "position", depart, 0.15)
	await t.finished


func _ressenti_coup(critique: bool) -> void:
	if not _arret_en_cours and not Partie.simulation and not bool(Options.valeur("animations_reduites")):
		_arret_en_cours = true
		Engine.time_scale = 0.05
		await _attendre(0.11 if critique else 0.05, true, false, true)
		# On reprend à la vitesse choisie (×2 ou ×4 compris).
		Engine.time_scale = float(_vitesse())
		_arret_en_cours = false
	if critique and _camera and not bool(Options.valeur("tremblements_reduits")):
		var base := _camera.position
		var t := create_tween()
		for i in 4:
			var a := 0.16 * (1.0 - i / 4.0)
			t.tween_property(_camera, "position", base + Vector3(a * (1 if i % 2 == 0 else -1), a * 0.5, 0.0), 0.035)
		t.tween_property(_camera, "position", base, 0.05)


func _exit_tree() -> void:
	# Le simulateur d'équilibrage tourne en accéléré : on ne lui remet pas la vitesse normale.
	if not Partie.simulation:
		Engine.time_scale = 1.0


func _secouer(c) -> void:
	if c.noeud == null:
		return
	var p: Vector3 = c.noeud.position
	_animer(c, "Hit")
	if bool(Options.valeur("tremblements_reduits")):
		return
	var t := create_tween()
	for i in 3:
		t.tween_property(c.noeud, "position", p + Vector3(0.0, 0.0, 0.12 * (1 if i % 2 == 0 else -1)), 0.04)
	t.tween_property(c.noeud, "position", p, 0.04)


func _bulle(c, texte: String, couleur: Color, hauteur := 0.0, element := "") -> void:
	if c.noeud == null:
		return
	var symbole: Sprite3D = null
	if element != "" and element != "neutre" and bool(Options.valeur("symboles_elements")):
		# Réglage « symboles d'élément sur les chiffres » : la couleur ne suffit pas à tout le monde.
		var tex := Icones.symbole(element, 64, Elements.couleur(element))
		if tex:
			symbole = Sprite3D.new()
			symbole.texture = tex
			symbole.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			symbole.no_depth_test = true
			symbole.pixel_size = 0.006
			symbole.position = Vector3(-(texte.length() * 0.2 + 0.3), 0.15, 0.0)
	var b := Label3D.new()
	b.text = texte
	b.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	b.font_size = 64
	b.outline_size = 18
	b.pixel_size = 0.007
	b.modulate = couleur
	b.no_depth_test = true
	b.position = c.noeud.position + Vector3(0.0, 2.6 + hauteur, 0.0)
	add_child(b)
	if symbole:
		b.add_child(symbole)
	var t := create_tween()
	t.set_parallel()
	t.tween_property(b, "position:y", b.position.y + 0.8, 0.9)
	t.tween_property(b, "modulate:a", 0.0, 0.5).set_delay(0.5)
	if symbole:
		t.tween_property(symbole, "modulate:a", 0.0, 0.5).set_delay(0.5)
	t.chain().tween_callback(b.queue_free)


## Texte court d'un effet pour les bulles qui s'envolent quand il est posé : « ▲ATQ 3 ».
## Apparence d'une créature évoluée : plus grande, et son pelage prend la couleur de son élément.
func _reglages_stade(c, nom_modele: String) -> Dictionary:
	if c.stade < 2:
		return {}
	var e := Modeles.entree(nom_modele)
	var el: String = c.element_principal()
	var r := {"hauteur": float(e.get("hauteur", 1.0)) * (1.15 if c.stade == 2 else 1.35)}
	if el != "neutre":
		var base: Array = e.get("teinte", [1.0, 1.0, 1.0])
		var k := 0.35 if c.stade == 2 else 0.55
		var ce := Elements.couleur(el)
		var t := Color(lerpf(float(base[0]), ce.r * 1.4, k), lerpf(float(base[1]), ce.g * 1.4, k), lerpf(float(base[2]), ce.b * 1.4, k))
		# Le Chaos assombrit le pelage, le Bon l'éclaircit.
		match _alignement_de(c):
			"chaos":
				t = t.darkened(0.3)
			"bon":
				t = t.lightened(0.12)
		r["teinte"] = [t.r, t.g, t.b]
		r["gris"] = 0.0
	return r


## Ornements de l'élément et aura de l'alignement du maître (scripts/combat/evolution_visuel.gd).
func _aura_stade(bete: Node3D, c) -> void:
	EvolutionVisuel.appliquer(bete, c.stade, c.elements, _alignement_de(c), not c.pouvoir.is_empty())


## Alignement qui colore une créature évoluée : celui de son maître ; une bête sans maître reste neutre.
func _alignement_de(c) -> String:
	if c.maitre != "" and not Partie.simulation:
		return Partie.alignement(str(c.maitre))
	return "neutre"


func _tag_effet(e: Dictionary) -> String:
	if e.stat == "charge":
		if str(e.get("nom_element", "")) == "":
			return "⚠Charge"
		return "⚠Charge %d/%d %s" % [int(e.get("cumul", 0)), int(e.get("seuil", 0)), str(e.nom_element)]
	if int(e.get("tours", 0)) >= 99:
		# Effet de panoplie : tout le combat, sans compteur.
		var nom_p: String = {"regen": "Régén", "renvoi": "Épines"}.get(e.stat, Combattant.NOMS_STATS.get(e.stat, e.stat))
		return "◆%s" % nom_p
	var fleche := "▼" if Combattant.negatif(e) else "▲"
	var nom: String = Combattant.NOMS_STATS.get(e.stat, e.stat)
	if e.stat == "provoque":
		return "◆Provoc %d" % e.tours
	if e.stat == "sonne":
		return "▼Sonné"
	if e.stat == "brulure":
		return "▼%s %d" % ["Saignement" if e.get("saignement", false) else ("Poison" if e.get("id", "") == "poison" else "Brûlure"), e.tours]
	if e.stat == "regen":
		return "▲Régén %d" % e.tours
	if e.stat == "marque":
		return "▼Marque %s %d" % [str(e.get("nom_element", "")), e.tours]
	if e.stat == "trace":
		return "◆%s %d" % ["Mouillé" if str(e.get("element", "")) == "eau" else str(e.get("nom_element", "")), e.tours]
	if e.stat in ["sommeil", "paralysie", "confusion", "silence", "aveugle"]:
		return "▼%s %d" % [Combattant.NOMS_STATS.get(e.stat, e.stat), e.tours]
	if e.stat == "fusion":
		return "◆%s %d" % [str(e.get("nom", "Fusion")), e.tours]
	if e.stat == "invulnerable":
		return "▲Intouchable %d" % e.tours
	if e.get("jusqu_au_tour", false):
		return "%s%s" % [fleche, nom]
	return "%s%s %d" % [fleche, nom, e.tours]
