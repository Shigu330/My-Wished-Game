extends "res://scripts/monde/zone_base.gd"
## Zone sauvage (SUIVI P-30) : un tronçon décrit entièrement par les données
## (donnees/zones_sauvages.json, clé « <étage>/<tronçon> »). Ses chemins forment un labyrinthe
## tiré d'une graine : des haies, des rochers ou des murs ferment certains passages entre les
## cellules, quelques boucles évitent le chemin unique, et chaque impasse cache une récompense.
## Un mod peut ajouter une zone sauvage sans code : un tronçon dans etages.json (scène
## scenes/zones/sauvage/<nom>.tscn) et son entrée dans zones_sauvages.json.

const Labyrinthe := preload("res://scripts/monde/labyrinthe.gd")

## La description de la zone (vide hors d'un étage).
var def: Dictionary = {}
## Le plan tiré de la graine (voir labyrinthe.gd), gardé pour les tests.
var plan: Dictionary = {}
## Décor haut, tenu hors des impasses (voir _decor_libre).
const DECOR_HAUT := ["arbre", "pin", "arbre_mort", "arbre_tordu", "pilier"]
## Décor qui arrête le héros, les PNJ et les bêtes (les herbes, fleurs et cailloux non).
const DECOR_SOLIDE := ["rocher", "rocher_anguleux", "pilier", "gravats", "pierre_taillee"]
## Côté d'une cellule, en mètres.
var cote_cellule := 12.0


func _ready() -> void:
	if etage_parent != null:
		def = Donnees.entree("zones_sauvages", "zones", "%s/%s" % [etage_parent.id_etage, id_troncon])
	if not def.is_empty():
		couleur_sol = Donnees.couleur(def.get("sol"), couleur_sol)
		vie = def.get("vie", {}).duplicate(true)
		# Un côté collé à une autre zone mais fermé : la zone ne doit pas ouvrir un raccourci
		# qu'un étage ferme exprès (ex. la palissade du Poste, le Nid qu'on rejoint en barge).
		bords_fermes = def.get("bords_fermes", []).duplicate()
	super._ready()


## Centre (local) d'une cellule.
func centre_cellule(c: Vector2i) -> Vector3:
	var demi := taille_terrain / 2.0
	return Vector3(-demi + (c.x + 0.5) * cote_cellule, 0.0, -demi + (c.y + 0.5) * cote_cellule)


func _construire_decor() -> void:
	if def.is_empty():
		return
	var n: int = int(def.get("cellules", 5))
	cote_cellule = taille_terrain / n
	plan = Labyrinthe.generer(n, int(def.get("graine", hash(id_troncon))), int(def.get("boucles", 2)))
	var h := RandomNumberGenerator.new()
	h.seed = int(def.get("graine", 1)) * 7 + 3
	for e in plan.fermes:
		_mur_entre(e[0], e[1], h)
	for cote in bords_fermes:
		_mur_de_bord(str(cote), h)
	_recompenses(h)
	_ennemis(h)
	_decor_libre(h)


## Un mur entre deux cellules voisines : une rangée de décor (haie, rochers, murs) posée sur
## un solide continu, pour qu'aucun interstice ne laisse passer.
func _mur_entre(a: Vector2i, b: Vector2i, h: RandomNumberGenerator) -> void:
	# Voisins gauche-droite : le mur va du nord au sud.
	_mur((centre_cellule(a) + centre_cellule(b)) / 2.0, a.y == b.y, cote_cellule + 1.0, h)


## Épaisseur du solide d'un mur : celle des données, au moins la largeur permise des modèles
## (largeur_mur_max), pour qu'aucun rocher ni buisson ne dépasse sur le chemin, où une bête ou le
## héros sembleraient monter dessus.
func _epaisseur() -> float:
	return maxf(float(def.get("epaisseur_mur", 1.6)), float(def.get("largeur_mur_max", 2.4)))


## Un bord fermé (voir bords_fermes) : la même rangée que les murs du labyrinthe, sur tout le côté.
func _mur_de_bord(cote: String, h: RandomNumberGenerator) -> void:
	var demi := taille_terrain / 2.0
	var retrait := _epaisseur() / 2.0 + 0.5
	match cote:
		"nord": _mur(Vector3(0.0, 0.0, -demi + retrait), false, taille_terrain, h)
		"sud": _mur(Vector3(0.0, 0.0, demi - retrait), false, taille_terrain, h)
		"ouest": _mur(Vector3(-demi + retrait, 0.0, 0.0), true, taille_terrain, h)
		"est": _mur(Vector3(demi - retrait, 0.0, 0.0), true, taille_terrain, h)


## Une rangée de décor sur un solide continu, centrée en « milieu » ; « horizontal » : elle va
## du nord au sud (sinon d'ouest en est).
func _mur(milieu: Vector3, horizontal: bool, longueur: float, h: RandomNumberGenerator) -> void:
	var epaisseur := _epaisseur()
	var corps := StaticBody3D.new()
	corps.position = milieu
	var col := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(epaisseur, 3.0, longueur) if horizontal else Vector3(longueur, 3.0, epaisseur)
	col.shape = boite
	col.position.y = 1.5
	corps.add_child(col)
	corps.set_meta("mur_labyrinthe", true)
	add_child(corps)
	_marquer_bati(milieu, Vector2(epaisseur, longueur) if horizontal else Vector2(longueur, epaisseur), Donnees.couleur(def.get("couleur_mur"), Color(0.30, 0.40, 0.24)))
	var sortes: Array = def.get("murs", ["buisson", "rocher"])
	var pas_mur := float(def.get("pas_mur", 2.0))
	var poses := 0
	var k := -longueur / 2.0 + pas_mur / 2.0
	while k < longueur / 2.0:
		var decale := Vector3(h.randf_range(-0.25, 0.25), 0.0, k) if horizontal else Vector3(k, 0.0, h.randf_range(-0.25, 0.25))
		var sorte: String = str(sortes[h.randi_range(0, sortes.size() - 1)])
		var reglages := {"hauteur": h.randf_range(float(def.get("hauteur_mur_min", 1.6)), float(def.get("hauteur_mur_max", 2.6)))}
		var m := Modeles.instancier(sorte, h.randi(), reglages)
		if m:
			# Un modèle mis à la hauteur du mur peut devenir trop large (buisson géant, rocher qui
			# déborde sur le chemin) : on le ramène à la largeur permise, au besoin plus bas.
			var taille: Vector3 = m.get_meta("taille", Vector3.ZERO)
			var large := maxf(taille.x, taille.z)
			var permis := epaisseur
			if large > permis:
				m.scale = Vector3.ONE * permis / large
			m.position = decale + Vector3(0.0, -0.05, 0.0)
			m.rotation.y = h.randf() * TAU
			corps.add_child(m)
			poses += 1
		k += pas_mur
	# Modèles absents (copie sans les fichiers 3D, mod incomplet) : une haie simple à la place.
	if poses == 0:
		var haie := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(boite.size.x, 2.2, boite.size.z)
		bm.material = _materiau(Donnees.couleur(def.get("couleur_mur"), Color(0.30, 0.40, 0.24)))
		haie.mesh = bm
		haie.position.y = 1.1
		corps.add_child(haie)
	corps.add_to_group("estompable")
	corps.set_meta("rayon_estompe", 1.2)
	corps.set_meta("hauteur_estompe", 2.6)


## Chaque impasse garde une récompense du détour (coffre), dans l'ordre de la liste ; s'il y a plus de
## récompenses que d'impasses, les dernières vont dans les coffres déjà posés (même total, rien d'ajouté).
func _recompenses(_h: RandomNumberGenerator) -> void:
	var impasses: Array = plan.impasses
	var liste: Array = Labyrinthe.repartir_recompenses(def.get("recompenses", []), impasses.size())
	for i in mini(liste.size(), impasses.size()):
		var c: Vector2i = impasses[i]
		var id := "sauv_%s_%s_%d" % [etage_parent.id_etage if etage_parent else "?", id_troncon, i]
		_coffre(id, centre_cellule(c) + Vector3(0.0, 0.0, 0.0), liste[i], _angle_vers_centre(centre_cellule(c)))


## Les groupes de la zone, chacun dans une cellule qui n'est pas une impasse.
func _ennemis(h: RandomNumberGenerator) -> void:
	var groupes: Array = def.get("groupes", [])
	var libres: Array = []
	for y in plan.n:
		for x in plan.n:
			var c := Vector2i(x, y)
			if not c in plan.impasses:
				libres.append(c)
	for i in groupes.size():
		if libres.is_empty():
			break
		var c: Vector2i = libres.pop_at(h.randi_range(0, libres.size() - 1))
		var id := "sauv_%s_%s_g%d" % [etage_parent.id_etage if etage_parent else "?", id_troncon, i]
		_ajouter_ennemi(id, centre_cellule(c) + Vector3(h.randf_range(-2.0, 2.0), 0.0, h.randf_range(-2.0, 2.0)), str(groupes[i]))


## Un peu de décor dans les cellules (coins), sans gêner le passage au centre.
func _decor_libre(h: RandomNumberGenerator) -> void:
	var sortes: Array = def.get("decor", [])
	if sortes.is_empty():
		return
	var par_cellule := int(def.get("decor_par_cellule", 2))
	# Les impasses (coffres) et la cellule par où l'on y entre : la caméra y passe.
	var pres_coffres: Array = plan.impasses.duplicate()
	for e in plan.ouverts:
		if e[0] in plan.impasses and not e[1] in pres_coffres:
			pres_coffres.append(e[1])
		elif e[1] in plan.impasses and not e[0] in pres_coffres:
			pres_coffres.append(e[0])
	for y in plan.n:
		for x in plan.n:
			var c := Vector2i(x, y)
			for k in par_cellule:
				var coin := Vector3((1 if h.randf() < 0.5 else -1) * cote_cellule * 0.3, 0.0, (1 if h.randf() < 0.5 else -1) * cote_cellule * 0.3)
				var pos := centre_cellule(c) + coin
				var sorte: String = str(sortes[h.randi_range(0, sortes.size() - 1)])
				# Rien de haut dans une impasse : la caméra s'y retourne vers le coffre.
				if c in pres_coffres and sorte in DECOR_HAUT:
					continue
				if sorte == "arbre":
					var tronc := _materiau(Color(0.40, 0.30, 0.22))
					var feuille := _materiau(Donnees.couleur(def.get("feuillage"), Color(0.32, 0.45, 0.25)))
					_ajouter_arbre(pos, h.randf_range(0.9, 1.3), tronc, feuille)
				else:
					var n := _poser(sorte, pos, h.randf() * TAU, {}, sorte in DECOR_SOLIDE)
					# Un arbre du catalogue : seul son tronc arrête le héros.
					if n and sorte in DECOR_HAUT and not sorte in DECOR_SOLIDE:
						var corps := n as StaticBody3D
						if corps == null:
							corps = StaticBody3D.new()
							corps.position = pos
							add_child(corps)
						var col := CollisionShape3D.new()
						var tronc := CylinderShape3D.new()
						tronc.radius = 0.35
						tronc.height = 2.0
						col.shape = tronc
						col.position.y = 1.0
						corps.add_child(col)
