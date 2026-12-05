extends "res://scripts/monde/zone_base.gd"
## Hameau de Souchebrune : le village natal des Appelés, bâti dans de très vieilles souches.
## Début de la démo. Formes provisoires, en attendant les modèles (Kenney, MegaKit).

const FORET := "res://scenes/test/scene_test.tscn"
const ETANG := "res://scenes/zones/etang.tscn"
const Quetes := preload("res://scripts/systeme/quetes.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const Boutique := preload("res://scripts/systeme/boutique.gd")
## Maison des héros, au sud du hameau.
const MAISON := Vector3(0.0, 0.0, 14.0)
## Le sanctuaire, au nord de la place.
const SANCTUAIRE := Vector3(0.0, 0.0, -14.0)


func _init() -> void:
	couleur_sol = Color(0.34, 0.46, 0.28)
	taille_terrain = 60.0
	points_arrivee["depart"] = MAISON + Vector3(0.0, 1.0, -8.0)
	points_arrivee["depuis_bois"] = Vector3(-25.0, 1.0, 0.0)
	points_arrivee["depuis_etang"] = Vector3(8.0, 1.0, 25.0)
	# Au nord, la palissade du Poste impérial ferme le passage : on fait le tour de la racine.
	bords_fermes = ["nord"]
	# Au hameau, seuls quelques écureuils et martinets : les grosses bêtes restent au bois.
	vie = {"betes": 1, "oiseaux": 1, "faune_sol": [["ecureuil_roux", "proie", 2, 3]], "faune_air": [["martinet_noir", "proie", 2, 3]]}


func _construire_decor() -> void:
	_rumeur("souchebrune")
	var tronc_mat := _materiau(Color(0.36, 0.26, 0.18))
	var feuille_mat := _materiau(Color(0.24, 0.42, 0.26))
	var cendre_mat := _materiau(Color(0.48, 0.48, 0.46))
	var roche_mat := _materiau(Color(0.52, 0.52, 0.55))

	# Chemins : la grand-rue part de la maison, croise la place et tourne vers l'ouest, vers le bois,
	# en longeant la racine maîtresse (le cœur de la tour, au nord-ouest du hameau).
	_ajouter_bande(Vector3(0.0, 0.0, 9.0), Vector2(4.0, 18.0), Color(0.56, 0.46, 0.33))
	_ajouter_bande(Vector3(-17.5, 0.0, 0.0), Vector2(25.0, 4.0), Color(0.56, 0.46, 0.33))
	_ajouter_bande(Vector3(0.0, 0.0, -9.0), Vector2(3.0, 8.0), Color(0.56, 0.46, 0.33))
	_ajouter_bande(Vector3(0.0, 0.0, 0.0), Vector2(10.0, 10.0), Color(0.58, 0.48, 0.35))
	# Un sentier descend au sud, vers l'Étang aux rainettes.
	_ajouter_bande(Vector3(8.0, 0.0, 21.0), Vector2(2.5, 18.0), Color(0.54, 0.46, 0.34))

	# Les maisons-souches.
	_souche(MAISON, 3.0, "Maison des Appelés")
	_souche(Vector3(-11.0, 0.0, 6.0), 2.6, "")
	_souche(Vector3(11.0, 0.0, 7.0), 2.4, "")
	# Au nord-ouest, la plus vieille : un tronc creux géant (modèle Meshy s'il est là, sinon une maison).
	_souche(Vector3(-12.0, 0.0, -9.0), 2.8, "", "tronc_creux")
	_souche(Vector3(12.0, 0.0, -8.0), 2.2, "")

	# La place : un puits, l'étal de Pernelle, des bancs ; le coin de Tobie et ses rondins.
	_poser("puits", Vector3(-3.0, 0.0, -2.6), 0.4, {}, true)
	_poser("etal", Vector3(5.4, 0.0, -3.8), -PI / 2.0 - 0.6, {}, true)
	_poser("sacs", Vector3(6.6, 0.0, -2.0), 0.4, {}, true)
	# Solide (P-208, 04/12) : le héros entrait dans le ballot de tissu devant l'étal de Pernelle.
	_poser("ballot", Vector3(3.2, 0.0, -4.6), 1.0, {}, true)
	# Solides (P-220, 04/12) : les objets de la place (bancs, foin, sacs, cage, seau, chaudron, tabouret, hache,
	# barrières) se traversaient.
	_poser("banc", Vector3(-4.0, 0.0, 3.2), PI / 2.0, {}, true)
	_poser("banc", Vector3(3.6, 0.0, 4.0), -PI / 2.0, {}, true)
	_poser("charrette", Vector3(-7.5, 0.0, -2.0), 1.2, {}, true)
	_poser("foin", Vector3(-8.6, 0.0, 0.2), 0.0, {}, true)
	for k in 4:
		_poser("rondin", Vector3(8.6, 0.25 * (k / 2), 1.4 + (k % 2) * 0.5), PI / 2.0)
	_poser("hache", Vector3(9.4, 0.0, 2.6), 0.8, {}, true)
	_poser("chaudron", Vector3(-1.8, 0.0, 11.0), 0.0, {}, true)
	_poser("tabouret", Vector3(-0.6, 0.0, 11.8), 0.7, {}, true)
	_poser("seau", Vector3(-1.9, 0.0, -1.7), 0.0, {}, true)
	# Pas solide, exprès : elle tombe sur un sentier tracé par la disposition, et la règle 9 (rien ne cache une
	# entrée) y retire les petits objets non solides. Solide, elle resterait et barrerait le passage.
	_poser("caisse", Vector3(4.2, 0.0, -5.4), 0.3)
	_poser("cage", Vector3(6.9, 0.0, -4.6), 0.9, {}, true)
	_poser("barriere", Vector3(-3.2, 0.0, 13.0), PI / 2.0, {}, true)
	_poser("barriere", Vector3(3.2, 0.0, 13.0), PI / 2.0, {}, true)

	# Lanternes autour de la place.
	for p in [Vector3(-5.5, 0, -5.5), Vector3(5.5, 0, -5.5), Vector3(-5.5, 0, 5.5), Vector3(5.5, 0, 5.5)]:
		_lanterne(p)

	# Arbres : verts près du hameau, gris (cendre) vers le nord, là où le mal avance.
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 1207
	for i in 34:
		var pos := Vector3(hasard.randf_range(-23.0, 23.0), 0.0, hasard.randf_range(-23.0, 23.0))
		if (absf(pos.x) < 4.0 and pos.z > 0.0) or (absf(pos.z) < 4.0 and pos.x < 0.0) or pos.length() < 9.0 \
				or pos.distance_to(MAISON) < 6.0 or pos.distance_to(SANCTUAIRE) < 4.0 \
				or (absf(pos.x - 8.0) < 3.5 and pos.z > 12.0):  # sentier de l'étang
			continue
		var gris := pos.z < -12.0 and hasard.randf() < 0.7
		_ajouter_arbre(pos, hasard.randf_range(0.9, 1.6), tronc_mat, cendre_mat if gris else feuille_mat)
	for i in 8:
		var pos := Vector3(hasard.randf_range(-22.0, 22.0), 0.0, hasard.randf_range(-22.0, 22.0))
		if absf(pos.x) > 4.0 and absf(pos.z) > 4.0:
			_ajouter_roche(pos, hasard.randf_range(0.3, 0.7), roche_mat)

	# Le sanctuaire : un cercle de pierres autour d'un cristal.
	var sanct := SANCTUAIRE
	for i in 6:
		var a := TAU * i / 6.0
		if _poser("rocher", sanct + Vector3(cos(a) * 1.5, 0.0, sin(a) * 1.5), a, {"hauteur": 0.8 + (i % 2) * 0.35}, true):
			continue
		var pierre := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.4, 0.9, 0.4)
		b.material = roche_mat
		pierre.mesh = b
		pierre.position = sanct + Vector3(cos(a) * 1.4, 0.45, sin(a) * 1.4)
		add_child(pierre)
	var cristal := MeshInstance3D.new()
	var prisme := PrismMesh.new()
	prisme.size = Vector3(0.5, 1.2, 0.5)
	var mat_cristal := StandardMaterial3D.new()
	mat_cristal.albedo_color = Color(0.62, 0.89, 0.88)
	mat_cristal.emission_enabled = true
	mat_cristal.emission = Color(0.62, 0.89, 0.88)
	mat_cristal.emission_energy_multiplier = 1.5
	prisme.material = mat_cristal
	cristal.mesh = prisme
	cristal.position = sanct + Vector3(0.0, 1.0, 0.0)
	add_child(cristal)
	# é19 : le cristal Meshy flotte à la place de l'ancien prisme (0,4 à 1,8 m) ; il garde la lueur du sanctuaire.
	var habit := _modele_ajuste("cristal_sanctuaire", self, sanct + Vector3(0.0, 0.4, 0.0), 0.0, Vector3(0.0, 1.4, 0.0))
	if habit:
		cristal.visible = false
		var lueur := OmniLight3D.new()
		lueur.light_color = Color(0.62, 0.89, 0.88)
		lueur.light_energy = 1.0
		lueur.omni_range = 4.0
		lueur.position = sanct + Vector3(0.0, 1.2, 0.0)
		add_child(lueur)
	_marquer_bati(sanct, Vector2(3.2, 3.2), Color(0.45, 0.47, 0.50), true)
	_ajouter_lieu("Sanctuaire du hameau", PackedStringArray([
		"Un éclat de cristal, posé là par les bâtisseurs. Il bat doucement, comme un cœur.",
		"Ta créature et toi vous sentez reposés : tous les PV reviennent. La partie est sauvegardée.",
		"Dans les bois et à l'étang, les bêtes sauvages reprennent leurs habitudes.",
	]), sanct, "E : se recueillir", func():
		Partie.sauvages_partis.clear()  # les bêtes battues ou apprivoisées reviennent
		Partie.reposer()
		Partie.sauver(chemin_scene(), heros.global_position), 2.1)
	_cristal_palier(SANCTUAIRE + Vector3(4.5, 0.0, 2.0))

	# Habitants.
	var nb := Partie.equipe_active().size()
	var appeles := "les Appelés" if nb > 1 else "l'Appelé"
	var heros_nom := _nom_heros()
	var pacte: bool = Partie.drapeaux.get("pacte_fait", false)
	if not pacte:
		_ajouter_pnj("Mère Hulotte, l'ancienne", PackedStringArray([
			"Te voilà debout, %s. Les pierres du Cercle ont chanté cette nuit. Je les ai entendues jusqu'ici." % heros_nom,
			"Écoute le vieux conte : « Quand la tour devra s'ouvrir, les pierres appelleront les fils et les filles du peuple. Leurs bêtes naîtront sans couleur, et le chemin montera vers l'Aube. »",
			"Les bêtes sans élément… On les croyait une légende. Pourtant, le bois grise, et l'Empire est là-haut.",
			"Va au Cercle du Pacte, dans le Bois de Cendre, à l'ouest, au pied de la racine maîtresse. Ysolde t'y conduira. Et reviens me voir quand ta créature t'aura choisi.",
		]), Vector3(-2.5, 0.0, 2.0), Color(0.55, 0.40, 0.60), 0.0, "pnj_hulotte")
	else:
		_ajouter_pnj("Mère Hulotte, l'ancienne", PackedStringArray([
			"Ta créature est née sans élément, n'est-ce pas ? Alors le conte disait vrai.",
			"Elle prendra la couleur de ce que tu lui apprendras. Choisis bien : une bête apprend de son maître, en bien comme en mal.",
			"La route fait le tour de la racine maîtresse jusqu'au Poste de l'Empire : la Montée est dans la racine, et on y entre de leur côté. La Mère-Racine garde l'escalier, tout en haut. Elle est vieille, et elle souffre comme le bois.",
		]), Vector3(-2.5, 0.0, 2.0), Color(0.55, 0.40, 0.60), 0.0, "pnj_hulotte")
	# Pernelle, Tobie et Maëlle ont chacun un service à demander (donnees/quetes.json).
	_ajouter_pnj("Pernelle, marchande", PackedStringArray(), Vector3(4.0, 0.0, -2.5), Color(0.75, 0.55, 0.30), 0.0, "pnj_pernelle",
		"E : parler", func():
			await Quetes.parler(self, "baies_pernelle", "Pernelle")
			if Quetes.finie("baies_pernelle"):
				await Boutique.ouvrir(self, "pernelle"))
	_enclume_forge("Pernelle, marchande", Vector3(6.5, 0.0, -4.5), 3, func():
		return "" if Quetes.finie("baies_pernelle") else "L'enclume, c'est pour les gens d'ici. Rends-moi service d'abord.")
	_ajouter_pnj("Tobie, bûcheron", PackedStringArray(), Vector3(6.5, 0.0, 4.0), Color(0.40, 0.50, 0.35), 3.0, "pnj_tobie",
		"E : parler", func(): await Quetes.parler(self, "hache_tobie", "Tobie"))
	_ajouter_pnj("Maëlle, cueilleuse", PackedStringArray(), Vector3(-15.0, 0.0, 12.0), Color(0.60, 0.45, 0.45), 2.5, "pnj_maelle",
		"E : parler", func(): await _maelle())

	# Joran, s'il est rentré au hameau (Aren l'a ramené, de gré ou de force).
	match str(Partie.drapeaux.get("joran_aren", "")):
		"rentrer":
			_ajouter_pnj("Joran, frère d'Aren", PackedStringArray([
				"Il fend du bois devant la maison de ses parents. Ses mains ont gardé la poussière grise de la mine.",
				"« Six ans sous la roche, et la première chose que mère m'a dite, c'est que j'avais maigri. »",
				"« Je remonterai, un jour. Les Cavés m'attendent. Mais pas avant d'avoir réparé le toit. »",
			]), Vector3(7.0, 0.0, -1.4), Color(0.50, 0.44, 0.38), 2.0, "pnj_joran")
		"forcer":
			_ajouter_pnj("Joran, frère d'Aren", PackedStringArray([
				"Il est assis sur le seuil, les poignets encore marqués par la corde. Il regarde la Montée sans rien dire.",
				"« Aren dit que c'est pour mon bien. Il le dit à chaque repas. »",
				"« Dis-lui que je ne partirai pas. Il peut enlever la garde devant la porte. »",
			]), Vector3(7.0, 0.0, -1.4), Color(0.50, 0.44, 0.38), 0.0, "pnj_joran")

	# Poteau indicateur à la sortie du hameau.
	_objet_a_lire("panneau", Vector3(-24.0, 0.0, 3.0), PI)
	_ajouter_lieu("Poteau indicateur", PackedStringArray([
		"« ← Bois de Cendre · Cercle du Pacte »",
		"Quelqu'un a gravé dessous, d'une main d'enfant : « la racine monte jusqu'au ciel ».",
	]), Vector3(-24.0, 0.0, 3.0), "E : lire", Callable(), 2.1)
	_ajouter_passage(Vector3(-28.5, 1.0, 0.0), Vector3(2.0, 2.0, 4.0), FORET, "depuis_hameau", "Bois de Cendre")
	_ajouter_passage(Vector3(8.0, 1.0, 28.5), Vector3(4.0, 2.0, 2.0), ETANG, "depuis_hameau", "Étang aux rainettes")


func _nom_heros() -> String:
	var eq := Partie.equipe_active()
	if eq.is_empty():
		return "petit"
	return Partie.nom_heros(str(eq[0]))


## Maison creusée dans une souche géante, avec toit de mousse, porte et fenêtre éclairée.
func _souche(pos: Vector3, rayon: float, nom: String, sorte_voulue := "") -> void:
	# Vraie maison du catalogue, porte tournée vers la grand-rue.
	var vers_rue := Vector3(-pos.x, 0.0, -pos.z).normalized() if Vector2(pos.x, pos.z).length() > 0.1 else Vector3.FORWARD
	var sorte := "auberge" if nom != "" else ("maison_souche" if int(absf(pos.x + pos.z)) % 3 != 0 else "maison_pierre")
	if sorte_voulue != "":
		sorte = sorte_voulue
	if _batiment(sorte, pos, atan2(vers_rue.x, vers_rue.z), Color(0.42, 0.30, 0.20), {"hauteur": rayon * 2.3}):
		# Une souche moussue au pied : le hameau est bâti dans les vieilles souches.
		var cote := vers_rue.rotated(Vector3.UP, PI * 0.75) * rayon * 1.25
		_poser("arbre_mort", pos + cote, float(int(pos.x) % 6), {"hauteur": rayon * 1.6, "estompable": false})
		_poser("tonneau", pos + vers_rue.rotated(Vector3.UP, 1.1) * rayon * 1.3, 0.3)
		_poser("caisse", pos + vers_rue.rotated(Vector3.UP, -1.0) * rayon * 1.3, 0.6)
		return
	var corps := StaticBody3D.new()
	corps.position = pos
	var tronc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = rayon * 0.9
	cyl.bottom_radius = rayon * 1.1
	cyl.height = rayon * 1.3
	cyl.material = _materiau(Color(0.42, 0.30, 0.20), true, true)
	tronc.mesh = cyl
	tronc.position.y = rayon * 0.65
	corps.add_child(tronc)
	var toit := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = rayon * 1.2
	cone.height = rayon * 0.9
	cone.material = _materiau(Color(0.30, 0.46, 0.27), true, true)
	toit.mesh = cone
	toit.position.y = rayon * 1.3 + rayon * 0.45
	corps.add_child(toit)
	# La porte regarde la grand-rue.
	var vers := Vector3(-pos.x, 0.0, -pos.z).normalized() if Vector2(pos.x, pos.z).length() > 0.1 else Vector3.FORWARD
	var porte := MeshInstance3D.new()
	var bp := BoxMesh.new()
	bp.size = Vector3(0.9, 1.6, 0.2)
	bp.material = _materiau(Color(0.20, 0.13, 0.08), false, true)
	porte.mesh = bp
	porte.position = vers * (rayon * 1.02) + Vector3(0.0, 0.8, 0.0)
	porte.look_at_from_position(porte.position, porte.position + vers, Vector3.UP)
	corps.add_child(porte)
	var fen := MeshInstance3D.new()
	var bf := BoxMesh.new()
	bf.size = Vector3(0.5, 0.45, 0.1)
	var mf := StandardMaterial3D.new()
	mf.albedo_color = Color(1.0, 0.8, 0.45)
	mf.emission_enabled = true
	mf.emission = Color(1.0, 0.75, 0.4)
	mf.emission_energy_multiplier = 1.2
	bf.material = mf
	fen.mesh = bf
	var cote := vers.rotated(Vector3.UP, 0.6)
	fen.position = cote * (rayon * 0.98) + Vector3(0.0, rayon * 0.8, 0.0)
	fen.look_at_from_position(fen.position, fen.position + cote, Vector3.UP)
	corps.add_child(fen)
	var col := CollisionShape3D.new()
	var forme := CylinderShape3D.new()
	forme.radius = rayon * 1.05
	forme.height = rayon * 1.3
	col.shape = forme
	col.position.y = rayon * 0.65
	corps.add_child(col)
	corps.add_to_group("estompable")
	corps.set_meta("rayon_estompe", rayon * 1.2)
	corps.set_meta("hauteur_estompe", rayon * 2.2)
	add_child(corps)
	_marquer_bati(pos, Vector2.ONE * rayon * 2.2, Color(0.42, 0.30, 0.20), true)


func _lanterne(pos: Vector3) -> void:
	# La torche sur pied du catalogue (P-173) : pas de lanterne sur poteau chez Meshy, la torche tient le même rôle
	# (une lumière qui borde la place). Le poteau et le globe ne restent qu'en repli.
	if _poser("torche", pos, 0.0, {"hauteur": 2.0}):
		return
	var repere := Node3D.new()
	repere.set_meta("repli", "torche")
	add_child(repere)
	var poteau := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.06
	c.bottom_radius = 0.08
	c.height = 2.0
	c.material = _materiau(Color(0.25, 0.2, 0.15), false)
	poteau.mesh = c
	poteau.position = pos + Vector3(0.0, 1.0, 0.0)
	add_child(poteau)
	var globe := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.16
	s.height = 0.32
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.85, 0.5)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.75, 0.4)
	m.emission_energy_multiplier = 2.0
	s.material = m
	globe.mesh = s
	globe.position = pos + Vector3(0.0, 2.1, 0.0)
	add_child(globe)


## Maëlle : la fleur pour Hulotte, puis la fièvre du prisonnier (l'écorce du vieux saule).
func _maelle() -> void:
	if not Quetes.finie("fleur_maelle"):
		await Quetes.parler(self, "fleur_maelle", "Maëlle")
		return
	var etat := Quetes.etat("remede_dabrel")
	if etat == "" or etat == "finie" or not Quetes.objectif_rempli("remede_dabrel"):
		await Quetes.parler(self, "remede_dabrel", "Maëlle")
		return
	# L'écorce est là : à qui va la tisane ?
	Partie.ajouter_objet("ecorce_saule", -1)
	Partie.drapeaux["quete_remede_dabrel"] = "finie"
	await _dire("Maëlle", ["Tu l'as ! Elle sent l'eau et la terre. Je n'ai de quoi faire qu'une tisane… À qui la donne-t-on ?"])
	var prisonnier := str(Partie.drapeaux.get("sort_dabrel", "")) == "interroge"
	var opts: Array = []
	if prisonnier:
		opts.append({"texte": "Au prisonnier impérial", "detail": "Un ennemi, mais un homme malade. · Alignement : Bon +10"})
	opts.append({"texte": "À Mère Hulotte, pour l'hiver", "detail": "Les nôtres d'abord. · Alignement : 0"})
	opts.append({"texte": "La vendre à Pernelle", "detail": "Une tisane rare se vend cher. · Alignement : Chaos −5"})
	var i := await BoiteChoix.demander(self, "La fièvre du prisonnier", "Une seule tisane. Qui la boira ?", opts)
	if not prisonnier:
		i += 1
	match i:
		0:
			_choix_equipe("tisane", "prisonnier", 10)
			Partie.ajouter_objet("remede", 1)
			await _dire("Maëlle", ["Bien. Je la lui porte. Il ne dira pas merci, mais il la boira."])
			await _dire("Dabrel, prisonnier", [
				"(Plus tard, le sergent te fait signe à travers les planches de la grange.)",
				"Ta tisane… Je te dois ça. Écoute : nos éclaireurs ont vu des vieux signes gravés, un peu partout dans l'étage.",
				"Ils parlaient d'un trésor des bâtisseurs. Entre deux pierres jumelles, là où le bois descend vers le pré. Nous n'avons jamais eu le temps de creuser.",
			])
		1:
			_choix_equipe("tisane", "hulotte", 0)
			Partie.ajouter_objet("remede", 2)
			Partie.ajouter_objet("infusion_sureau", 1)
			await _dire("Maëlle", ["Mère Hulotte passera l'hiver, grâce à toi. Prends ça, elle insiste.", "Reçu : Remède × 2, Infusion de sureau × 1."])
		2:
			_choix_equipe("tisane", "vendue", -5)
			Partie.ajouter_argent(110)
			await _dire("Maëlle", ["… Si c'est ce que tu veux. Pernelle en donne 110 Éclats.", "Reçu : 110 Éclats."])

