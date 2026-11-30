extends "res://scripts/monde/zone_base.gd"
## Étage 6 · Les Passerelles de l'orage : on sort de l'escalier de cristal sur un plancher de fer
## posé au-dessus des nuages. Personne ne vit ici. Des tuyaux de cuivre courent vers le cœur de la
## tour, au nord-ouest, et l'Empire garde les ponts.

const Mine := preload("res://scripts/monde/mine.gd")
const Orage := preload("res://scripts/monde/orage.gd")
const STATION := "res://scenes/zones/orage_station.tscn"
const ESCALIER := Vector3(20.0, 0.0, 21.0)
const GOUFFRE := Vector3(8.0, 0.0, -4.0)
const RAYONS := Vector2(12.0, 4.0)
const TROU_B := Vector3(-16.0, 0.0, 14.0)


func _init() -> void:
	couleur_sol = Color(0.44, 0.44, 0.47)
	vie = {"couleur_feuillage": Color(0.34, 0.35, 0.38), "couleur_feuillage_2": Color(0.40, 0.41, 0.44), "herbes": 0, "fleurs": 0, "plantes": 0, "papillons": 0, "lucioles": 6, "betes": 0, "oiseaux": 2,
		"faune_air": [["milan_noir", "neutre", 19, 20]]}
	bords_fermes = ["ouest"]
	points_arrivee["depart"] = ESCALIER + Vector3(-3.0, 1.0, 0.0)
	points_arrivee["escalier"] = ESCALIER + Vector3(-3.0, 1.0, 0.0)


func _construire_decor() -> void:
	var fer := _materiau(Color(0.30, 0.30, 0.33))
	var h := RandomNumberGenerator.new()
	h.seed = 6601
	_ajouter_bande(Vector3(14.0, 0.0, 21.0), Vector2(14.0, 3.0), Color(0.46, 0.44, 0.42))
	_ajouter_bande(Vector3(8.0, 0.0, 2.0), Vector2(3.0, 40.0), Color(0.46, 0.44, 0.42))
	_escalier_arrivee()
	_cristal_palier(ESCALIER + Vector3(-4.0, 0.0, -3.5))
	# Le grand gouffre de nuages, qu'on traverse sur un pont de fer.
	var a := GOUFFRE + Vector3(0.0, 0.0, RAYONS.y + 1.0)
	var b := GOUFFRE + Vector3(0.0, 0.0, -RAYONS.y - 1.0)
	Mine.vide(self, GOUFFRE, RAYONS, [{"a": a, "b": b, "l": 2.4}])
	Mine.passerelle(self, a, b, 2.4)
	Mine.vide(self, TROU_B, Vector2(7.0, 5.0))
	# Les tuyaux de cuivre filent vers le cœur, au nord-ouest.
	Orage.tuyau(self, Vector3(26.0, 0.0, -20.0), Vector3(12.0, 0.0, -20.0))
	Orage.tuyau(self, Vector3(4.0, 0.0, -20.0), Vector3(-26.0, 0.0, -20.0))
	Orage.tuyau(self, Vector3(-4.0, 0.0, 26.0), Vector3(-4.0, 0.0, 4.0), 0.28)
	for p in [Vector3(14.0, 0.0, 8.0), Vector3(-6.0, 0.0, -12.0), Vector3(22.0, 0.0, -8.0), Vector3(-22.0, 0.0, -2.0)]:
		Orage.pylone(self, p, h.randf_range(6.0, 9.0))
	for k in 26:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 4.0) or p.distance_to(ESCALIER) < 6.0 or absf(p.z + 20.0) < 2.0 \
				or _dans(p, GOUFFRE, RAYONS, 2.0) or p.distance_to(TROU_B) < 9.0:
			continue
		if k % 3 == 0:
			_poser("caisse", p, h.randf() * TAU)
		else:
			_ajouter_roche(p, h.randf_range(0.5, 1.0), fer)
	Orage.eclairs(self, 6611)
	_feu_de_camp(ESCALIER + Vector3(-2.0, 0.0, 5.0))
	if not Partie.drapeaux.get("lys_orage", false) and "lys" in Partie.equipe_active():
		_ajouter_lieu("Le silence", PackedStringArray(), ESCALIER + Vector3(-6.0, 0.0, 0.0), "E : écouter Lys", func():
			Partie.drapeaux["lys_orage"] = true
			await _dire("Lys", [
				"Lys s'est arrêtée en haut des marches. Elle a posé la main sur le fer du plancher.",
				"« Tu sens ? Ça bat. Comme un pouls, mais trop vite. Comme quelqu'un qui a de la fièvre. »",
				"« C'est la tour. Quelqu'un lui tire du sang. »",
			]), 1.6)
	_ajouter_ennemi("passerelles_gardes", GOUFFRE + Vector3(0.0, 0.0, -RAYONS.y - 3.0), "gardes_passerelles")
	_ajouter_ennemi("passerelles_automates", Vector3(-12.0, 0.0, -8.0), "automates")
	Orage.capteur(self, "capteur_passerelles", Vector3(-22.0, 0.0, -14.0))
	_gravure("passerelles", Vector3(10.5, 0.0, -14.0), -PI / 2.0)
	_coffre("passerelles", Vector3(26.0, 0.0, 26.0), {"pano_orage_corps": 1, "rite_purification": 1, "grand_baume": 2, "remede": 2, "eclats": 260}, -PI * 0.75)
	_ajouter_passage(Vector3(8.0, 1.0, -28.5), Vector3(4.0, 2.0, 2.0), STATION, "depuis_passerelles", "Station de Hesk")


func _dans(p: Vector3, c: Vector3, r: Vector2, marge: float) -> bool:
	return Vector2((p.x - c.x) / (r.x + marge), (p.z - c.z) / (r.y + marge)).length() < 1.0


func _escalier_arrivee() -> void:
	var pierre := _materiau(Color(0.56, 0.58, 0.64))
	var corps := StaticBody3D.new()
	corps.position = ESCALIER
	add_child(corps)
	for m in [[Vector3(0.0, 0.5, -2.2), Vector3(5.0, 1.0, 0.6)], [Vector3(0.0, 0.5, 2.2), Vector3(5.0, 1.0, 0.6)], [Vector3(2.5, 0.5, 0.0), Vector3(0.6, 1.0, 5.0)]]:
		var mi := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = m[1]
		bx.material = pierre
		mi.mesh = bx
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
	bf.material = Silhouettes.lumineux(Color(0.70, 0.75, 1.0), 0.6)
	fond.mesh = bf
	fond.position = Vector3(0.6, 0.01, 0.0)
	corps.add_child(fond)
	_marquer_bati(ESCALIER, Vector2(5.0, 5.0), Color(0.56, 0.58, 0.64))
	_ajouter_lieu("Escalier de cristal", PackedStringArray([
		"Les marches de cristal descendent vers le nid de Haute-Aile, dans le vent.",
		"Ici, l'air sent le fer chaud. Il n'y a pas un brin d'herbe.",
	]), ESCALIER + Vector3(-1.5, 0.0, 2.8), "E : regarder", Callable(), 1.4)
