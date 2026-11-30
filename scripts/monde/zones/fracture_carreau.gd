extends "res://scripts/monde/zone_base.gd"
## Étage 3 · Le Carreau de la mine : on sort de l'escalier du Gouffre sur l'esplanade où l'Empire
## trie le cristal. Rails, wagonnets, tentes de la garnison, des Cavés qui poussent les chariots
## sous le fouet. Au nord, la bouche des galeries. Une faille coupe le carreau à l'ouest.

const Mine := preload("res://scripts/monde/mine.gd")
const Boutique := preload("res://scripts/systeme/boutique.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const GALERIES := "res://scenes/zones/fracture_galeries.tscn"
## Le haut de l'escalier qui vient du Gouffre d'Ondoire (étage 2).
const ESCALIER := Vector3(20.0, 0.0, 21.0)
## La bouche des galeries, au nord, vers le tronçon voisin.
const BOUCHE := Vector3(8.0, 0.0, -27.0)
const FAILLE := Vector3(-6.0, 0.0, 4.0)
const RAYONS_FAILLE := Vector2(4.0, 11.0)


func _init() -> void:
	couleur_sol = Color(0.42, 0.36, 0.30)
	vie = {"couleur_feuillage": Color(0.37, 0.34, 0.31), "couleur_feuillage_2": Color(0.42, 0.39, 0.35), "herbes": 30, "fleurs": 0, "plantes": 6, "lucioles": 10, "betes": 2, "oiseaux": 0,
		"couleur_herbe": Color(0.40, 0.40, 0.30),
		"faune_sol": [["blaireau", "neutre", 10, 11], ["pangolin", "proie", 10, 11], ["tortue", "proie", 10, 11]]}
	bords_fermes = ["ouest"]
	points_arrivee["depart"] = ESCALIER + Vector3(-3.0, 1.0, 0.0)
	points_arrivee["escalier"] = ESCALIER + Vector3(-3.0, 1.0, 0.0)


func _construire_decor() -> void:
	var roche_mat := _materiau(Color(0.40, 0.34, 0.29))
	var h := RandomNumberGenerator.new()
	h.seed = 3301

	# Le chemin : de l'escalier vers l'ouest, puis au nord jusqu'aux galeries, le long des rails.
	_ajouter_bande(Vector3(12.0, 0.0, 21.0), Vector2(16.0, 3.0), Color(0.52, 0.45, 0.36))
	_ajouter_bande(Vector3(6.0, 0.0, 2.0), Vector2(3.5, 40.0), Color(0.52, 0.45, 0.36))
	Mine.rails(self, Vector3(8.5, 0.0, 22.0), Vector3(8.5, 0.0, -30.0))
	Mine.rails(self, Vector3(8.5, 0.0, 6.0), Vector3(24.0, 0.0, 6.0))
	Mine.wagonnet(self, Vector3(8.5, 0.0, -6.0), 0.0)
	Mine.wagonnet(self, Vector3(8.5, 0.0, 12.0), 0.0, false)
	Mine.wagonnet(self, Vector3(18.0, 0.0, 6.0), PI / 2.0)

	_escalier_arrivee()
	_cristal_palier(ESCALIER + Vector3(-4.0, 0.0, -3.5))

	# La faille : on la traverse sur une passerelle de planches.
	var passage := [{"a": FAILLE + Vector3(-RAYONS_FAILLE.x - 1.0, 0.0, -2.0), "b": FAILLE + Vector3(RAYONS_FAILLE.x + 1.0, 0.0, -2.0), "l": 2.0}]
	Mine.faille(self, FAILLE, RAYONS_FAILLE, passage)
	Mine.passerelle(self, FAILLE + Vector3(-RAYONS_FAILLE.x - 1.0, 0.0, -2.0), FAILLE + Vector3(RAYONS_FAILLE.x + 1.0, 0.0, -2.0))

	# La bouche des galeries : deux étais et la roche de part et d'autre.
	Mine.etai(self, BOUCHE + Vector3(0.0, 0.0, 1.0), 0.0, 4.2, 3.6)
	Mine.etai(self, BOUCHE + Vector3(0.0, 0.0, -2.0), 0.0, 4.2, 3.6)
	Mine.paroi(self, Vector3(-4.0, 0.0, -25.0), Vector3(5.2, 0.0, -25.0), 5.0)
	Mine.paroi(self, Vector3(11.0, 0.0, -25.0), Vector3(29.0, 0.0, -25.0), 5.0)

	# Le camp de la garnison : tentes, caisses de cristal trié, tonneaux.
	for t in [[Vector3(20.0, 0.0, -12.0), 0.3], [Vector3(25.0, 0.0, -4.0), -0.2], [Vector3(15.0, 0.0, -18.0), 0.1]]:
		_batiment("tente", t[0], t[1], Color(0.45, 0.25, 0.22))
	for k in 5:
		_poser("caisse", Vector3(14.0 + k * 1.3, 0.0, 9.0 + (k % 2) * 1.1), k * 0.4)
	_poser("tonneau", Vector3(22.0, 0.0, 9.5), 0.0)
	_poser("sacs", Vector3(21.0, 0.0, 2.0), 0.5)
	_poser("torche", Vector3(5.0, 0.0, -22.0), 0.0)
	_poser("torche", Vector3(11.5, 0.0, -22.0), 0.0)
	_poser("torche", Vector3(16.0, 0.0, 16.0), 0.0)
	_poser("pelle", Vector3(3.0, 0.0, -12.0), 0.8)

	# Éboulis, cristaux et rochers partout ailleurs.
	for k in 30:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.0) or pres_du_coeur(p, 3.0) or p.distance_to(ESCALIER) < 6.0 or _dans_faille(p, 2.5) or (p.x > 12.0 and p.z < 0.0 and p.z > -24.0):
			continue
		if k % 3 == 0:
			Mine.cristaux(self, p, h, Color(0.86, 0.72, 0.50), 3, 0.8, k % 2 == 0)
		else:
			_ajouter_roche(p, h.randf_range(0.7, 1.6), roche_mat)

	_feu_de_camp(ESCALIER + Vector3(-2.0, 0.0, 5.0))

	# Les Cavés au travail : ils poussent les wagonnets sous l'œil des gardes.
	_ajouter_pnj("Cavé épuisé", PackedStringArray([
		"Ne t'arrête pas devant moi, ils comptent les wagonnets.",
		"Ça fait trois ans qu'ils sont descendus d'en haut. Avant, on prenait le cristal qu'il fallait pour les lampes. Pas plus.",
		"Maintenant on creuse jour et nuit, et tout part vers le haut, vers un endroit qu'ils appellent Ostrade.",
	]), Vector3(10.5, 0.0, -4.0), Color(0.50, 0.46, 0.42), 0.0, "pnj_cave")
	_ajouter_pnj("Cavée au tri", PackedStringArray([
		"Le cristal ambré, c'est pour eux. Le pâle, ils le jettent. On en fait des lampes, en cachette.",
		"Les nôtres se cachent au refuge, de l'autre côté des galeries. Ceux qui ont pu fuir.",
		"Le contremaître Varn tient les clés du cachot. Et le garçon aux yeux gris tient Varn.",
	]), Vector3(16.5, 0.0, 10.5), Color(0.52, 0.46, 0.40), 0.0, "pnj_cave")

	_bastien()
	_dabrel()

	# La garnison garde l'entrée des galeries.
	_ajouter_ennemi("carreau_garnison", Vector3(7.0, 0.0, -16.0), "garnison_carreau")

	# Au sud-ouest, derrière la faille : une tortue éveillée par le cristal.
	_elite("carreau_eveille", Vector3(-18.0, 0.0, 18.0), "eveille_carreau", {"pano_roc_tete": 1, "anneau_geode": 1, "grand_baume": 1, "eclats": 140})

	_gravure("carreau", Vector3(-14.0, 0.0, -4.0), 0.6)
	_coffre("carreau", Vector3(27.0, 0.0, -21.0), {"grand_baume": 2, "remede": 1, "eclats": 120}, PI)


func _dans_faille(p: Vector3, marge := 0.0) -> bool:
	return Vector2((p.x - FAILLE.x) / (RAYONS_FAILLE.x + marge), (p.z - FAILLE.z) / (RAYONS_FAILLE.y + marge)).length() < 1.0


## Bastien, déjà là, comme toujours. Il en sait trop sur les mines.
func _bastien() -> void:
	_ajouter_pnj("Bastien, marchand ambulant", PackedStringArray(), Vector3(15.0, 0.0, 17.0), Color(0.70, 0.55, 0.25), 0.0, "pnj_bastien",
		"E : parler", func():
			if not Partie.drapeaux.get("bastien_fracture", false):
				Partie.drapeaux["bastien_fracture"] = true
				await _dire("Bastien", [
					"Encore vous ! Vous montez vite, pour des gens qui n'ont jamais quitté leur hameau.",
					"Les soldats me laissent passer : je leur vends du tabac, ils ne regardent pas ma charrette.",
					"Un conseil gratuit ? Ne traînez pas devant les galeries. Le garçon aux yeux gris n'aime pas les visiteurs.",
				])
			if Quetes.finie("eclat_bastien"):
				await Boutique.ouvrir(self, "bastien")
			else:
				await _dire("Bastien", ["Ma charrette est restée tout en bas, à la route. Revenez me voir là-bas d'abord."]))


## Dabrel, s'il a été épargné au Poste : il a déserté et se cache derrière les tentes.
func _dabrel() -> void:
	if str(Partie.drapeaux.get("sort_dabrel", "")) != "epargne":
		return
	_ajouter_pnj("Dabrel, déserteur", PackedStringArray(), Vector3(26.5, 0.0, -9.0), Color(0.55, 0.30, 0.28), 0.0, "dabrel",
		"E : parler", func():
			if not Partie.drapeaux.get("dabrel_fracture", false):
				Partie.drapeaux["dabrel_fracture"] = true
				Partie.drapeaux["dabrel_ronde"] = true
				Partie.ajouter_objet("grand_baume", 2)
				await _dire("Dabrel", [
					"Toi. Tu m'as laissé la vie, au Poste. Je ne suis pas retourné chez eux.",
					"Ici, je suis un déserteur. S'ils me trouvent, c'est la corde. Alors écoute vite.",
					"Les rondes des galeries ne regardent que devant elles. Passe dans leur dos.",
					"Mieux : le garde de la grande galerie me doit une fière chandelle. Je lui parle ce soir. Sa ronde sera ailleurs, et la porte de la galerie restera ouverte.",
					"Varn, le contremaître, garde la clé du cachot à sa ceinture. Dans le cachot, il y a un grand Cavé qui ne baisse jamais les yeux. Et un des tiens, je crois.",
					"Et méfie-toi de Sorin. Il a ton âge, et sa bête n'a plus de couleur. Tiens, des baumes. Je n'en aurai plus besoin.",
				])
				return
			await _dire("Dabrel", ["Je reste ici. Quand tout ça sera fini, je descendrai à Souchebrune. Peut-être qu'on voudra d'un bûcheron de plus."]))


## Le haut de l'escalier du Gouffre : une fosse de pierre dont les marches descendent vers l'étage 2.
func _escalier_arrivee() -> void:
	var pierre := _materiau(Color(0.34, 0.31, 0.29))
	var corps := StaticBody3D.new()
	corps.position = ESCALIER
	add_child(corps)
	for m in [[Vector3(0.0, 0.5, -2.2), Vector3(5.0, 1.0, 0.6)], [Vector3(0.0, 0.5, 2.2), Vector3(5.0, 1.0, 0.6)], [Vector3(2.5, 0.5, 0.0), Vector3(0.6, 1.0, 5.0)]]:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = m[1]
		b.material = pierre
		mi.mesh = b
		mi.position = m[0]
		corps.add_child(mi)
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = m[1]
		col.shape = f
		col.position = m[0]
		corps.add_child(col)
	var fond := MeshInstance3D.new()
	var bf := BoxMesh.new()
	bf.size = Vector3(3.6, 0.02, 3.6)
	var noir := StandardMaterial3D.new()
	noir.albedo_color = Color(0.03, 0.04, 0.05)
	bf.material = noir
	fond.mesh = bf
	fond.position = Vector3(0.6, 0.01, 0.0)
	corps.add_child(fond)
	_marquer_bati(ESCALIER, Vector2(5.0, 5.0), Color(0.42, 0.40, 0.38))
	_ajouter_lieu("Escalier du Gouffre", PackedStringArray([
		"Les marches descendent vers le Gouffre d'Ondoire. On entend encore l'eau, tout en bas.",
		"Ici, l'air est sec et sent la poussière de roche.",
	]), ESCALIER + Vector3(-1.5, 0.0, 2.8), "E : regarder", Callable(), 1.4)
	_ajouter_passage(BOUCHE + Vector3(0.0, 1.0, -1.5), Vector3(4.0, 2.0, 2.0), GALERIES, "depuis_carreau", "Galeries de cristal")
