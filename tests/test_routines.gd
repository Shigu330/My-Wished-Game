extends SceneTree
## Routines des habitants (SUIVI P-42) : chaque geste de donnees/routines.json joue une animation
## de la bibliothèque humanoïde ; chaque habitant décrit existe dans une zone ; ses étapes sont des
## points libres (ni mur ni meuble solide) à moins de 8 m de sa place. Un vrai habitant du hameau,
## posé dans Souchebrune, marche jusqu'à sa première étape et y joue son geste de métier ; quand le
## héros approche, il s'arrête et se tourne vers lui.
## Lancer : godot --headless --path . -s tests/test_routines.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Sans les modèles Git LFS (copie du cloud), les tests qui animent un vrai modèle sont « SAUTÉS » :
## comptés à part, jamais réussis (voir tests/lancer_tests.gd).
## Ne touche ni à la sauvegarde ni aux options.

const ZONES := ["res://scenes/zones/souchebrune.tscn", "res://scenes/zones/route.tscn"]

var echecs: PackedStringArray = []
var nb := 0
var sautes := 0
var _sans_lfs := false
var D
var Gestes
var Pnj
var Pas
var _image := 0
var _zones: Array = []
var _heros: CharacterBody3D = null


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


## Un test qui a besoin d'un modèle absent (pointeur Git LFS) : noté à part, ni réussi ni en échec.
func sauter(nom: String) -> void:
	sautes += 1
	print("SAUTÉ  " + nom + "  (modèles Git LFS absents)")


## Vrai si les modèles 3D ne sont que des pointeurs Git LFS (copie sans LFS, cloud).
static func lfs_absent(chemin: String) -> bool:
	return FileAccess.get_file_as_string(chemin).begins_with("version https://git-lfs")


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	load("res://scripts/systeme/partie.gd")._charge = true  # pas la vraie sauvegarde : les drapeaux du test comptent
	D = load("res://scripts/systeme/donnees.gd")
	Gestes = load("res://scripts/monde/gestes.gd")
	Pnj = load("res://scripts/monde/pnj.gd")
	Pas = load("res://scripts/monde/pas.gd")
	D.assurer()
	_sans_lfs = lfs_absent(Gestes.ANIMATIONS)
	var gestes: Dictionary = D.table("routines", "gestes")
	verifier("Des gestes de métier existent", gestes.size() >= 6, str(gestes.size()))
	for g in gestes:
		var anim := str(Gestes.animation(g))
		verifier("Geste « %s » : animation connue (%s)" % [g, anim], anim in Gestes.CONNUES)
	# Les noms connus de la bibliothèque sont bien ceux du fichier importé.
	var source = load(Gestes.ANIMATIONS)
	var lecteur: AnimationPlayer = source.instantiate().find_child("AnimationPlayer", true, false) if source else null
	var manquent: PackedStringArray = []
	for a in Gestes.CONNUES:
		if lecteur == null or not lecteur.has_animation(a):
			manquent.append(a)
	if _sans_lfs:
		sauter("La bibliothèque humanoïde a toutes les animations connues")
	else:
		verifier("La bibliothèque humanoïde a toutes les animations connues", manquent.is_empty(), ", ".join(manquent))
	if lecteur:
		var racine := lecteur.owner if lecteur.owner else lecteur
		racine.free()

	var sources := ""
	for f in DirAccess.get_files_at("res://scripts/monde/zones"):
		if f.ends_with(".gd"):
			sources += FileAccess.get_file_as_string("res://scripts/monde/zones/" + f)
	var habitants: Dictionary = D.table("routines", "habitants")
	verifier("Des habitants ont une routine", habitants.size() >= 5, str(habitants.size()))
	for qui in habitants:
		verifier("%s : existe dans une zone" % qui, sources.contains('"%s"' % qui))
		var e = habitants[qui]
		var etapes: Array = e.get("etapes", []) if e is Dictionary else e
		var fautes: PackedStringArray = []
		for x in etapes:
			if not (x is Dictionary and x.get("vers") is Array and x.vers.size() == 2):
				fautes.append("étape sans « vers »")
			elif not gestes.has(str(x.get("geste", ""))):
				fautes.append("geste inconnu « %s »" % x.get("geste", ""))
			elif not (x.get("duree") is Array and x.duree.size() == 2 and float(x.duree[0]) > 0.0 and float(x.duree[1]) >= float(x.duree[0])):
				fautes.append("durée invalide")
		verifier("%s : %d étapes valides" % [qui, etapes.size()], etapes.size() >= 2 and fautes.is_empty(), ", ".join(fautes))


func _process(delta: float) -> bool:
	_image += 1
	if _image == 1:
		var Partie = load("res://scripts/systeme/partie.gd")
		Partie.drapeaux["joran_aren"] = "rentrer"  # Joran au hameau, pour vérifier sa routine aussi
		var faux := GDScript.new()
		faux.source_code = "extends CharacterBody3D\nvar bloque := false\n"
		faux.reload()
		_heros = faux.new()
		_heros.position = Vector3(0.0, 0.0, 500.0)  # loin de tout le monde
		root.add_child(_heros)
		_heros.add_to_group("heros")
		# Les zones se construisent sur place, sans reprendre la zone de la sauvegarde.
		load("res://scripts/monde/zone_base.gd")._demarre = true
		for chemin in ZONES:
			var z: Node3D = load(chemin).instantiate()
			z.position = Vector3(200.0 * _zones.size(), 0.0, 0.0)
			root.add_child(z)
			_zones.append(z)
		return false
	if _image == 2:
		# Chaque zone crée son héros : on les écarte, seul le faux héros du test compte.
		for z in _zones:
			if z.heros:
				z.heros.remove_from_group("heros")
				z.heros.global_position = Vector3(-500.0, 0.0, -500.0)
	if _image < 4:
		return false  # les corps entrent dans l'espace physique
	if _image == 4:
		_verifier_points()
		_simuler()
		print("%d tests, %d échec(s), %d sauté(s)" % [nb, echecs.size(), sautes])
		quit(1 if echecs.size() > 0 else 0)
	return false


func _habitants() -> Array:
	var l: Array = []
	for z in _zones:
		for n in z.find_children("*", "Node3D", true, false):
			if n.get_script() == Pnj:
				l.append(n)
	return l


func _verifier_points() -> void:
	var avec := 0
	for p in _habitants():
		if p.etapes.is_empty():
			continue
		avec += 1
		var fautes: PackedStringArray = []
		var zone: Node3D = p.get_parent()
		var ex: Array[RID] = Pas._exclus(p)
		for x in p.etapes:
			var local := Vector3(float(x.vers[0]), 0.0, float(x.vers[1]))
			if local.distance_to(p._origine) > 8.0:
				fautes.append("%s à %.1f m de sa place" % [str(x.vers), local.distance_to(p._origine)])
			if Pas.dans_un_solide(zone.get_world_3d(), zone.to_global(local) + Vector3(0.0, 0.9, 0.0), Pas.RAYON, ex):
				fautes.append("%s dans un solide" % str(x.vers))
		verifier("%s : étapes libres et proches" % p.nom, fautes.is_empty(), ", ".join(fautes))
	verifier("Habitants avec routine posés dans le hameau et sur la route", avec >= 6, str(avec))


func _simuler() -> void:
	if _sans_lfs:
		for nom in ["Tobie est au hameau, avec un modèle humanoïde", "Tobie marche jusqu'à sa première étape",
				"Tobie y joue son geste de métier", "Le geste vise les os du squelette",
				"Le héros approche : Tobie se tourne vers lui", "… et pose son ouvrage",
				"Le héros parti, Tobie reprend son geste", "Le geste fini, Tobie part vers son étape suivante",
				"Un modèle à l'autre squelette refuse les gestes, garde son repos"]:
			sauter(nom)
		_verifier_retours_pc()
		return
	var tobie = null
	for p in _habitants():
		if p.nom == "Tobie, bûcheron":
			tobie = p
	verifier("Tobie est au hameau, avec un modèle humanoïde", tobie != null and tobie.visuel != null)
	if tobie == null:
		return
	var premiere: Dictionary = tobie.etapes[0]
	var but := Vector3(float(premiere.vers[0]), tobie.position.y, float(premiere.vers[1]))
	var marche := false
	for i in 400:  # 20 s au plus
		tobie._process(0.05)
		marche = marche or tobie._joue == "Walk"
		if not tobie._en_route:
			break
	verifier("Tobie marche jusqu'à sa première étape", marche and tobie.position.distance_to(but) < 0.2,
		"%.2f m du but" % tobie.position.distance_to(but))
	var attendu: String = "gestes/" + Gestes.animation(str(premiere.geste))
	var lecteur: AnimationPlayer = tobie.visuel.get_meta("animations")
	verifier("Tobie y joue son geste de métier (%s)" % attendu, tobie._joue == attendu
		and lecteur.current_animation == attendu, "%s / %s" % [tobie._joue, lecteur.current_animation])
	# Le geste anime vraiment le squelette (les pistes visent ses os).
	var anim: Animation = lecteur.get_animation(attendu)
	var vise := 0
	for t in anim.get_track_count():
		if lecteur.get_node(lecteur.root_node).get_node_or_null(NodePath(str(anim.track_get_path(t)).get_slice(":", 0))) is Skeleton3D:
			vise += 1
	verifier("Le geste vise les os du squelette", vise >= 20, "%d pistes" % vise)
	# Le héros approche par derrière : Tobie pose son ouvrage et se tourne vers lui.
	var derriere: Vector3 = tobie.global_position - tobie.global_transform.basis.z * 2.5
	_heros.global_position = derriere
	for i in 40:
		tobie._process(0.05)
	var vers: Vector3 = (derriere - tobie.global_position)
	vers.y = 0.0
	var face: Vector3 = tobie.global_transform.basis.z
	face.y = 0.0
	verifier("Le héros approche : Tobie se tourne vers lui", face.normalized().dot(vers.normalized()) > 0.9,
		"%.2f" % face.normalized().dot(vers.normalized()))
	verifier("… et pose son ouvrage", tobie._joue == "Idle", tobie._joue)
	# Le héros s'en va : il reprend son geste.
	_heros.global_position = Vector3(0.0, 0.0, 500.0)
	tobie._process(0.05)
	verifier("Le héros parti, Tobie reprend son geste", tobie._joue == attendu, tobie._joue)
	# Le geste fini, il passe à l'étape suivante et s'y rend.
	var avant: Vector3 = tobie.position
	for i in 300:
		tobie._process(0.05)
		if tobie._etape == 1:
			break
	for i in 10:
		tobie._process(0.05)
	verifier("Le geste fini, Tobie part vers son étape suivante", tobie._etape == 1 and tobie._en_route
		and tobie.position.distance_to(avant) > 0.1, "étape %d" % tobie._etape)
	# Un modèle à l'autre squelette ne joue pas les gestes : son corps se tordrait. Mère Hulotte servait d'exemple ;
	# depuis squelettes 2 (03/12) elle a un squelette Meshy à la table d'os commune, comme Tobie. L'autre squelette
	# est donc fabriqué ici : un os « Hips », mais pas la table commune.
	var autre := Node3D.new()
	var sq_autre := Skeleton3D.new()
	sq_autre.name = "Skeleton3D"
	sq_autre.add_bone("Hips")
	autre.add_child(sq_autre)
	var lect_autre := AnimationPlayer.new()
	autre.add_child(lect_autre)
	autre.set_meta("animations", lect_autre)
	root.add_child(autre)
	verifier("Un modèle à l'autre squelette refuse les gestes, garde son repos", not Gestes.jouer(autre, "Interact"))
	autre.free()
	_verifier_retours_pc()


## Retours du PC sur la PR #64 : rien ne doit revenir.
func _verifier_retours_pc() -> void:
	var Vie = load("res://scripts/monde/vie.gd")
	var z0: Node3D = _zones[0]
	# 1. Les postes des habitants restent nus : ni herbes hautes ni fleurs dans leurs jambes.
	var postes := 0
	var pousse: PackedStringArray = []
	for p in _habitants():
		for x in p.etapes:
			var local := Vector3(float(x.vers[0]), 0.0, float(x.vers[1]))
			postes += 1
			if Vie._libre(p.get_parent(), local):
				pousse.append("%s %s" % [p.nom.get_slice(",", 0), str(x.vers)])
	verifier("Aucune plante ne pousse sur un poste d'habitant (%d postes)" % postes, postes >= 15 and pousse.is_empty(), ", ".join(pousse))
	# 2. Un lieu (lit, panneau) ne se tourne pas vers le héros ; les noms gardent leur taille à l'écran.
	var lit = null
	var grands: PackedStringArray = []
	for n in z0.find_children("*", "Node3D", true, false):
		if n.get_script() == Pnj:
			if n.nom == "Lit de paille":
				lit = n
			for e in n.get_children():
				if e is Label3D and e.text == n.nom and not e.fixed_size:
					grands.append(n.nom)
	verifier("Les noms des habitants et des lieux ont une taille fixe à l'écran", grands.is_empty(), ", ".join(grands))
	# 3. P-208 : le ballot de tissu devant l'étal de Pernelle est solide (le héros y entrait jusqu'aux genoux).
	var ballot: Node3D = null
	for n in z0.find_children("*", "Node3D", true, false):
		if n.has_meta("modele") and str(n.get_meta("modele")) == "ballot":
			ballot = n
	if ballot == null:
		sauter("Le ballot de l'étal de Pernelle est solide : le héros ne le traverse pas (P-208)")
	else:
		var ex_h: Array[RID] = [_heros.get_rid()]
		verifier("Le ballot de l'étal de Pernelle est solide : le héros ne le traverse pas (P-208)",
			ballot.get_parent() is StaticBody3D and Pas.dans_un_solide(z0.get_world_3d(), ballot.global_position, Pas.RAYON, ex_h),
			str(ballot.get_parent()))
	# P-220 : les objets posés sur la place sont solides (le héros les traversait). La caisse derrière l'étal, elle,
	# tombe sur un sentier : la règle 9 la retire ; solide, elle resterait et barrerait le passage.
	var places := {"banc": [Vector2(-4.0, 3.2), Vector2(3.6, 4.0)], "foin": [Vector2(-8.6, 0.2)], "sacs": [Vector2(6.6, -2.0)],
		"cage": [Vector2(6.9, -4.6)], "seau": [Vector2(-1.9, -1.7)], "chaudron": [Vector2(-1.8, 11.0)],
		"tabouret": [Vector2(-0.6, 11.8)], "hache": [Vector2(9.4, 2.6)], "barriere": [Vector2(-3.2, 13.0), Vector2(3.2, 13.0)]}
	var ex_p: Array[RID] = [_heros.get_rid()]
	var vus := 0
	var traverses: PackedStringArray = []
	var caisse_sur_le_sentier := false
	for n in z0.find_children("*", "Node3D", true, false):
		if not n.has_meta("modele"):
			continue
		var nom := str(n.get_meta("modele"))
		var local: Vector3 = z0.to_local(n.global_position)
		var ici := Vector2(local.x, local.z)
		if nom == "caisse" and ici.distance_to(Vector2(4.2, -5.4)) < 0.3:
			caisse_sur_le_sentier = true
		if not places.has(nom) or not places[nom].any(func(q): return ici.distance_to(q) < 0.3):
			continue
		vus += 1
		if not (n.get_parent() is StaticBody3D and Pas.dans_un_solide(z0.get_world_3d(), n.global_position + Vector3(0.0, 0.5, 0.0), 0.15, ex_p)):
			traverses.append("%s en %s" % [nom, str(ici.snapped(Vector2(0.1, 0.1)))])
	if vus == 0:
		sauter("Les objets de la place sont solides : bancs, foin, sacs, cage, seau, chaudron, tabouret, hache, barrières (P-220)")
	else:
		verifier("Les objets de la place sont solides : bancs, foin, sacs, cage, seau, chaudron, tabouret, hache, barrières (P-220)",
			traverses.is_empty() and vus == 11, "%d sur 11 ; %s" % [vus, ", ".join(traverses)])
	verifier("La caisse derrière l'étal, sur un sentier, est retirée (règle 9) : rien ne barre le passage (P-220)", not caisse_sur_le_sentier)
	if lit:
		var avant: float = lit.rotation.y
		_heros.global_position = lit.global_position + Vector3(1.5, 0.0, 0.5)
		for i in 20:
			lit._process(0.05)
		_heros.global_position = Vector3(0.0, 0.0, 500.0)
		verifier("Un lieu (Lit de paille) ne se tourne pas vers le héros", is_equal_approx(lit.rotation.y, avant))
	else:
		verifier("Le Lit de paille est au hameau", false)
	# 3. Mère Hulotte ne porte plus d'épée nue.
	for p in _habitants():
		if p.nom.begins_with("Mère Hulotte"):
			if _sans_lfs:
				sauter("Mère Hulotte n'a plus d'épée")
			else:
				verifier("Mère Hulotte n'a plus d'épée", p.visuel != null and p.visuel.find_child("Sword", true, false) == null)
	# 4. Joran n'est plus désaturé (sa peau virait au gris-vert).
	verifier("Joran garde ses couleurs", float(D.entree("modeles", "modeles", "pnj_joran").get("gris", 0.0)) == 0.0)
	# 5. Maëlle travaille loin du Foyer (mur des trophées, lit).
	for p in _habitants():
		if p.nom.begins_with("Maëlle"):
			var loin := true
			for x in p.etapes:
				if Vector2(float(x.vers[0]) + 5.0, float(x.vers[1]) - 9.0).length() < 4.0:
					loin = false
			verifier("Maëlle travaille loin du Foyer", loin)
