extends "res://scripts/monde/zone_base.gd"
## Étage 2 · Les Lacs en escalier : un lac bas, et au nord le lac du haut, retenu par un mur
## de pierre et une vanne des bâtisseurs. L'Empire a son camp entre les deux.
## Contre la vanne flotte un éclaireur noyé : sur lui, la pièce à l'aigle et la lettre qui
## trahit la Doyenne. Si l'écluse a été ouverte, le lac du haut s'est vidé sur le camp.

const Eau := preload("res://scripts/monde/eau.gd")
const MAREUIL := "res://scenes/zones/mareuil.tscn"
## Le lac du haut : un bassin de pierre surélevé, au nord.
const HAUT := Vector3(-2.0, 0.0, -19.0)
const TAILLE_HAUT := Vector2(40.0, 13.0)
const HAUTEUR_MUR := 2.6
## La vanne, au milieu du mur sud du bassin.
const VANNE := Vector3(-2.0, 0.0, -12.2)
## Le lac bas.
const BAS := Vector3(6.0, 0.0, 12.0)
const TAILLE_BAS := Vector2(24.0, 14.0)
## Le camp impérial, à l'ouest.
const CAMP := Vector3(-16.0, 0.0, 4.0)
## L'éclaireur noyé, échoué au pied de la vanne.
const NOYE := Vector3(1.2, 0.0, -10.6)


func _init() -> void:
	couleur_sol = Color(0.37, 0.46, 0.36)
	vie = {"herbes": 380, "fleurs": 40, "plantes": 40, "papillons": 3, "betes": 4, "oiseaux": 2,
		"couleur_herbe": Color(0.36, 0.50, 0.32),
		"faune_sol": [["rainette", "proie", 7, 8], ["loutre", "proie", 7, 8], ["anguille_electrique", "neutre", 8, 9]],
		"faune_air": [["heron_cendre", "neutre", 8, 9]]}
	points_arrivee["depart"] = Vector3(25.0, 1.0, 8.0)
	points_arrivee["depuis_mareuil"] = Vector3(25.0, 1.0, 8.0)


func _construire_decor() -> void:
	var tronc_mat := _materiau(Color(0.38, 0.30, 0.24))
	var feuille_mat := _materiau(Color(0.26, 0.45, 0.36))
	var roche_mat := _materiau(Color(0.50, 0.52, 0.54))
	var h := RandomNumberGenerator.new()
	h.seed = 2203
	var ouverte: bool = Partie.drapeaux.get("ecluse_ouverte", false)

	_bassin_haut(ouverte)
	# Le lac bas : plus grand si l'écluse a été ouverte (le bas de la zone est noyé).
	var taille_bas := TAILLE_BAS + (Vector2(10.0, 6.0) if ouverte else Vector2.ZERO)
	Eau.lac(self, BAS, taille_bas)
	for k in 30:
		var a := h.randf() * TAU
		Eau.roseaux(self, BAS + Vector3(cos(a) * (taille_bas.x / 2.0 + 1.0), 0.0, sin(a) * (taille_bas.y / 2.0 + 1.0)), h)

	# Chemin : de Mareuil (est) vers la vanne, en longeant le lac bas par le nord.
	_ajouter_bande(Vector3(18.0, 0.0, 0.0), Vector2(22.0, 3.0), Color(0.55, 0.50, 0.40))
	_ajouter_bande(Vector3(6.0, 0.0, -4.0), Vector2(3.0, 10.0), Color(0.55, 0.50, 0.40))
	_ajouter_bande(Vector3(-4.0, 0.0, -8.0), Vector2(22.0, 3.0), Color(0.55, 0.50, 0.40))

	for i in 36:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 4.0) or _occupe(p, ouverte):
			continue
		_ajouter_arbre(p, h.randf_range(0.8, 1.3), tronc_mat, feuille_mat)
	for p in [Vector3(22.0, 0.0, -14.0), Vector3(-24.0, 0.0, 20.0), Vector3(14.0, 0.0, -22.0)]:
		_ajouter_roche(p, 1.0, roche_mat)

	_camp(ouverte)
	_noye()

	# Au sud-ouest, un héron éveillé par les marées pêche dans les roseaux.
	_elite("lacs_eveille", Vector3(-20.0, 0.0, 22.0), "eveille_lacs", {"pano_maree_tete": 1, "voile_brume": 1, "eclats": 120})

	_gravure("lacs", VANNE + Vector3(-5.0, 0.0, 1.6), 0.0)
	_coffre("lacs", Vector3(-26.0, 0.0, -6.0), {"pano_maree_corps": 1, "lame_des_marees": 1, "grand_baume": 1}, PI * 0.5)

	_ajouter_passage(Vector3(28.5, 1.0, 8.0), Vector3(2.0, 2.0, 4.0), MAREUIL, "depuis_lacs", "Mareuil")
	# Le passage caché de l'étage (fragment de sceau ou créature éveillée à l'élément).
	_passage_cache("etage_2", Vector3(-20.0, 0.0, 20.0), "eau", {"animal": "loutre", "niveau": 11}, "dehors_2_bouteille")


func _occupe(p: Vector3, ouverte: bool) -> bool:
	var tb := TAILLE_BAS + (Vector2(10.0, 6.0) if ouverte else Vector2.ZERO)
	if absf(p.x - BAS.x) < tb.x / 2.0 + 2.5 and absf(p.z - BAS.z) < tb.y / 2.0 + 2.5:
		return true
	if absf(p.x - HAUT.x) < TAILLE_HAUT.x / 2.0 + 2.5 and absf(p.z - HAUT.z) < TAILLE_HAUT.y / 2.0 + 2.5:
		return true
	return p.distance_to(CAMP) < 9.0


## Le bassin du haut : un mur de pierre, l'eau tout en haut, la vanne au milieu.
func _bassin_haut(ouverte: bool) -> void:
	var pierre := _materiau(Color(0.36, 0.37, 0.37))
	var mousse := _materiau(Color(0.30, 0.44, 0.30))
	var mur := StaticBody3D.new()
	add_child(mur)
	var demi := TAILLE_HAUT / 2.0
	var cotes := [
		[Vector3(HAUT.x, 0.0, HAUT.z + demi.y), Vector3(TAILLE_HAUT.x + 1.0, HAUTEUR_MUR, 1.0)],
		[Vector3(HAUT.x, 0.0, HAUT.z - demi.y), Vector3(TAILLE_HAUT.x + 1.0, HAUTEUR_MUR, 1.0)],
		[Vector3(HAUT.x - demi.x, 0.0, HAUT.z), Vector3(1.0, HAUTEUR_MUR, TAILLE_HAUT.y)],
		[Vector3(HAUT.x + demi.x, 0.0, HAUT.z), Vector3(1.0, HAUTEUR_MUR, TAILLE_HAUT.y)],
	]
	for c in cotes:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = c[1]
		b.material = pierre
		mi.mesh = b
		mi.position = c[0] + Vector3(0.0, HAUTEUR_MUR / 2.0, 0.0)
		mur.add_child(mi)
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = c[1]
		col.shape = f
		col.position = mi.position
		mur.add_child(col)
	# Le dessus du bassin est fermé (on ne monte pas dans l'eau).
	var col_haut := CollisionShape3D.new()
	var fh := BoxShape3D.new()
	fh.size = Vector3(TAILLE_HAUT.x, HAUTEUR_MUR, TAILLE_HAUT.y)
	col_haut.shape = fh
	col_haut.position = HAUT + Vector3(0.0, HAUTEUR_MUR / 2.0, 0.0)
	mur.add_child(col_haut)
	# Mousse en bas du mur.
	var bm := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(TAILLE_HAUT.x + 1.1, 0.5, 1.1)
	bb.material = mousse
	bm.mesh = bb
	bm.position = Vector3(HAUT.x, 0.25, HAUT.z + demi.y)
	add_child(bm)
	_marquer_bati(HAUT, TAILLE_HAUT + Vector2(1.0, 1.0), Color(0.45, 0.47, 0.48))
	# L'eau du haut : pleine, ou presque vide (vase) si l'écluse a été ouverte.
	var eau := MeshInstance3D.new()
	eau.set_meta("surface_bloquante", true)  # bassin fermé par ses murs : on voit qu'on n'y entre pas
	var p := PlaneMesh.new()
	p.size = TAILLE_HAUT - Vector2(0.4, 0.4)
	if ouverte:
		p.material = _materiau(Color(0.32, 0.30, 0.24), false)
		eau.position = HAUT + Vector3(0.0, 0.4, 0.0)
	else:
		p.material = Eau.materiau()
		eau.position = HAUT + Vector3(0.0, HAUTEUR_MUR - 0.25, 0.0)
	eau.mesh = p
	add_child(eau)
	# La vanne : deux montants, une porte de bois cerclée de fer, un levier.
	var bois := _materiau(Color(0.40, 0.30, 0.20))
	var fer := _materiau(Color(0.25, 0.26, 0.28))
	for s in [-1.0, 1.0]:
		var montant := MeshInstance3D.new()
		var mb := BoxMesh.new()
		mb.size = Vector3(0.6, HAUTEUR_MUR + 1.2, 0.8)
		mb.material = pierre
		montant.mesh = mb
		montant.position = VANNE + Vector3(s * 1.6, (HAUTEUR_MUR + 1.2) / 2.0, -0.3)
		add_child(montant)
	var porte := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(2.6, HAUTEUR_MUR, 0.3)
	pb.material = bois
	porte.mesh = pb
	porte.position = VANNE + Vector3(0.0, HAUTEUR_MUR / 2.0 + (HAUTEUR_MUR - 0.4 if ouverte else 0.0), -0.1)
	add_child(porte)
	var levier := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.12, 1.2, 0.12)
	lb.material = fer
	levier.mesh = lb
	levier.position = VANNE + Vector3(2.4, 0.6, 0.6)
	levier.rotation.x = -0.6 if ouverte else 0.6
	add_child(levier)
	if ouverte:
		Eau.cascade(self, VANNE + Vector3(0.0, 0.0, 0.3), 2.2, 1.0)
		_ajouter_lieu("Vanne ouverte", PackedStringArray([
			"La vanne est levée. Le lac du haut n'est plus qu'une vase grise où sèchent des poissons.",
			"En bas, l'eau a tout recouvert : le camp, les champs de roseaux, le chemin des Mareux.",
		]), VANNE + Vector3(2.4, 0.0, 1.4), "E : regarder", Callable(), 1.6)
	else:
		_ajouter_lieu("Vanne des bâtisseurs", PackedStringArray([
			"Une porte de bois noir, cerclée de fer, retient tout le lac du haut. Le levier est rouillé, mais il tient.",
			"Si on le tirait, l'eau dévalerait sur tout ce qui est en bas : le camp de l'aigle… et les champs des Mareux.",
		]), VANNE + Vector3(2.4, 0.0, 1.4), "E : examiner", Callable(), 1.6)


## Le camp impérial : tentes, palissade, torches. Noyé si l'écluse a été ouverte.
func _camp(ouverte: bool) -> void:
	if ouverte:
		for k in 4:
			var debris := _poser("caisse", CAMP + Vector3(-3.0 + k * 2.0, 0.0, k % 2 * 1.5), k * 0.7)
			if debris:
				debris.rotation.z = 0.4 * (k % 3 - 1)
		var tente := _poser("tente", CAMP + Vector3(1.0, 0.0, -2.0), 0.3)
		if tente:
			tente.rotation.z = 0.35
		_ajouter_lieu("Camp noyé", PackedStringArray([
			"Il ne reste du camp qu'une tente couchée et des caisses brisées, couvertes de vase.",
			"Une bannière à l'aigle flotte dans une flaque.",
		]), CAMP, "E : regarder", Callable(), 1.4)
		_coffre("lacs_camp", CAMP + Vector3(3.5, 0.0, 3.0), {"eclats": 90, "baume": 2}, 0.4)
		return
	for p in [Vector3(-3.0, 0.0, -2.5), Vector3(3.0, 0.0, -2.5), Vector3(0.0, 0.0, 3.0)]:
		_poser("tente", CAMP + p, atan2(-p.x, -p.z))
	for p in [Vector3(-5.0, 0.0, 0.0), Vector3(5.0, 0.0, 0.0)]:
		_poser("torche", CAMP + p, 0.0)
	_poser("caisse", CAMP + Vector3(-1.5, 0.0, 0.5), 0.2)
	_poser("caisse", CAMP + Vector3(-1.0, 0.0, 1.2), 0.9)
	_poser("tonneau", CAMP + Vector3(1.5, 0.0, 0.8), 0.0)
	_marquer_bati(CAMP, Vector2(11.0, 9.0), Color(0.55, 0.20, 0.22))
	var vaincu := "lacs_camp" in Partie.ennemis_vaincus
	if not vaincu:
		_ajouter_ennemi("lacs_camp", CAMP + Vector3(0.0, 0.0, 5.5), "camp_ecluse")
	else:
		_coffre("lacs_camp", CAMP + Vector3(0.0, 0.0, 0.0), {"eclats": 120, "grand_baume": 1, "harpon_mareux": 1}, 0.0)


## L'éclaireur noyé, contre la vanne : la pièce à l'aigle et la lettre de la Doyenne.
func _noye() -> void:
	if Partie.drapeaux.get("noye_fouille", false):
		return
	var corps := Node3D.new()
	corps.position = NOYE
	add_child(corps)
	var ap := Personnages.apparence_combattant("eclaireur_imperial")
	var perso: Node3D = Personnages.creer(ap, true) if ap != "" else null
	if perso:
		perso.rotation = Vector3(-PI / 2.0, 0.6, 0.0)
		perso.position.y = 0.25
		corps.add_child(perso)
	var ref := {}
	ref.lieu = _ajouter_lieu("Éclaireur noyé", PackedStringArray(), NOYE + Vector3(0.0, 0.0, 1.2), "E : fouiller", func():
		Partie.drapeaux["noye_fouille"] = true
		Partie.ajouter_objet("piece_aigle", 1)
		Partie.ajouter_objet("lettre_doyenne", 1)
		await _dire("Éclaireur noyé", [
			"Un soldat à l'aigle, gonflé par l'eau. Il a dû glisser du mur, la nuit. Personne n'est venu le chercher.",
			"Dans sa bourse : une pièce de métal sombre, frappée d'un aigle aux ailes de flammes. Dans la tour, personne ne frappe de monnaie.",
			"Dans sa veste, une lettre scellée : « La Doyenne livrera les revenants au prochain passage de la barque. En échange, le village ne sera pas touché. »",
			"Reçu : Pièce à l'aigle, Lettre scellée d'un aigle.",
		])
		corps.queue_free()
		ref.lieu.queue_free(), 1.4)
