extends "res://scripts/monde/zone_base.gd"
## Étage 5 · Le Sanctuaire des Veilleurs : une île plus haute, battue par le vent, où vit encore
## Aïla, la dernière Veilleuse du vent. Elle garde la clé de l'Archive des bâtisseurs, à l'ouest,
## et les plumes d'or des migrateurs qui entrent par la brèche du plafond.

const Mine := preload("res://scripts/monde/mine.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const Boutique := preload("res://scripts/systeme/boutique.gd")
const QUAI := "res://scenes/zones/vents_quai.tscn"
const ARCHIVE := "res://scenes/zones/vents_archive.tscn"
const SANCTUAIRE := Vector3(12.0, 0.0, -10.0)


func _init() -> void:
	couleur_sol = Color(0.48, 0.55, 0.44)
	vie = {"herbes": 300, "fleurs": 60, "plantes": 14, "papillons": 3, "lucioles": 0, "betes": 0, "oiseaux": 5,
		"couleur_herbe": Color(0.50, 0.60, 0.42),
		"faune_air": [["martinet_noir", "proie", 16, 17], ["chouette_effraie", "neutre", 16, 17], ["aigle_royal", "neutre", 17, 18]]}
	points_arrivee["depart"] = Vector3(8.0, 1.0, 26.0)
	points_arrivee["depuis_quai"] = Vector3(8.0, 1.0, 26.0)
	points_arrivee["depuis_archive"] = Vector3(-26.0, 1.0, -6.0)


func _banni() -> bool:
	return str(Partie.drapeaux.get("dilemme_vents", "")) == "pomper"


func _construire_decor() -> void:
	_rumeur("veilleurs")
	var roche_mat := _materiau(Color(0.68, 0.68, 0.66))
	var tronc_mat := _materiau(Color(0.42, 0.34, 0.26))
	var feuille_mat := _materiau(Color(0.44, 0.58, 0.40))
	var h := RandomNumberGenerator.new()
	h.seed = 5502
	_ajouter_bande(Vector3(8.0, 0.0, 12.0), Vector2(3.0, 34.0), Color(0.64, 0.60, 0.50))
	_ajouter_bande(Vector3(-8.0, 0.0, -6.0), Vector2(36.0, 3.0), Color(0.64, 0.60, 0.50))
	_ajouter_bande(SANCTUAIRE, Vector2(14.0, 10.0), Color(0.64, 0.60, 0.50))
	Mine.vide(self, Vector3(22.0, 0.0, 14.0), Vector2(5.0, 8.0))
	Mine.vide(self, Vector3(-14.0, 0.0, -22.0), Vector2(8.0, 4.0))
	# Le sanctuaire : des maisons de pierre blanche, une tour de guet, des girouettes partout.
	for m in [[SANCTUAIRE + Vector3(-6.0, 0.0, -8.0), 0.0], [SANCTUAIRE + Vector3(7.0, 0.0, -7.0), -0.3], [SANCTUAIRE + Vector3(9.0, 0.0, 5.0), PI / 2.0]]:
		_batiment("maison_pierre", m[0], m[1], Color(0.74, 0.74, 0.72), {"hauteur": 4.5})
	_batiment("tour_cloche", SANCTUAIRE + Vector3(-9.0, 0.0, 4.0), 0.0, Color(0.70, 0.70, 0.68))
	for k in 5:
		_girouette(SANCTUAIRE + Vector3(-6.0 + k * 3.0, 0.0, 5.5), k)
	for k in 30:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 4.0) or p.distance_to(SANCTUAIRE) < 12.0 or p.distance_to(Vector3(22.0, 0.0, 14.0)) < 10.0 or p.distance_to(Vector3(-14.0, 0.0, -22.0)) < 10.0:
			continue
		if k % 3 == 0:
			_ajouter_arbre(p, h.randf_range(0.7, 1.1), tronc_mat, feuille_mat)
		else:
			_ajouter_roche(p, h.randf_range(0.6, 1.3), roche_mat)
	_feu_de_camp(SANCTUAIRE + Vector3(-2.0, 0.0, 8.0))
	_aila()
	_reserve()
	_bastien()
	_ajouter_pnj("Novice veilleur", PackedStringArray([
		"Nous étions cent, autrefois. Il n'y a plus qu'Aïla, et moi, et je ne sais même pas encore lire les voix.",
		"L'Archive est à l'ouest. Les hommes de l'aigle y fouillent depuis des mois. Ils cherchent comment les bâtisseurs tiraient le cristal.",
	]), SANCTUAIRE + Vector3(4.0, 0.0, 3.0), Color(0.62, 0.66, 0.74), 1.5, "pnj_veilleur")
	_plume("veilleurs_plume", Vector3(26.0, 0.0, -24.0))
	_elite("veilleurs_eveille", Vector3(-20.0, 0.0, 18.0), "eveille_veilleurs", {"pano_plume_bouclier": 1, "anneau_plume": 1, "grand_baume": 1, "eclats": 220})
	_gravure("veilleurs", SANCTUAIRE + Vector3(0.0, 0.0, -5.0), 0.0)
	_coffre("veilleurs", Vector3(26.0, 0.0, 26.0), {"grand_baume": 2, "remede": 2, "eclats": 220}, -PI * 0.75)
	_ajouter_passage(Vector3(8.0, 1.0, 28.5), Vector3(4.0, 2.0, 2.0), QUAI, "depuis_veilleurs", "Quai des nuées")
	_ajouter_passage(Vector3(-28.5, 1.0, -6.0), Vector3(2.0, 2.0, 4.0), ARCHIVE, "depuis_veilleurs", "Archive des bâtisseurs")


func _girouette(pos: Vector3, k: int) -> void:
	var fer := _materiau(Color(0.36, 0.36, 0.38))
	var poteau := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.04
	c.bottom_radius = 0.06
	c.height = 3.0
	c.material = fer
	poteau.mesh = c
	poteau.position = pos + Vector3(0.0, 1.5, 0.0)
	add_child(poteau)
	var fleche := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(1.0, 0.25, 0.04)
	b.material = _materiau(Color(0.80, 0.68, 0.40), false)
	fleche.mesh = b
	fleche.position = pos + Vector3(0.0, 3.0, 0.0)
	add_child(fleche)
	var tw := create_tween().set_loops()
	tw.tween_property(fleche, "rotation:y", TAU, 3.0 + k * 0.7).from(0.0)


func _plume(id: String, pos: Vector3) -> void:
	if Quetes.ramasse(id):
		return
	var p := MeshInstance3D.new()
	var b := PrismMesh.new()
	b.size = Vector3(0.12, 0.6, 0.04)
	b.material = Silhouettes.lumineux(Color(1.0, 0.82, 0.35), 1.4)
	p.mesh = b
	p.position = pos + Vector3(0.0, 0.35, 0.0)
	p.rotation.z = 0.5
	add_child(p)
	var ref := {}
	ref.lieu = _lieu_discret("Plume d'or", PackedStringArray(), pos, "E : ramasser", func():
		await Quetes.ramasser(self, id, "plume_or", 1, "Une plume de migrateur, dorée au bout. Le vent essaie de te la reprendre.")
		p.queue_free()
		ref.lieu.queue_free(), 1.4, 0.8)


func _aila() -> void:
	_ajouter_pnj("Aïla, dernière Veilleuse", PackedStringArray(), SANCTUAIRE + Vector3(-1.0, 0.0, -2.0), Color(0.70, 0.74, 0.84), 0.0, "pnj_aila",
		"E : parler", _parler_aila)


func _parler_aila() -> void:
	if _banni():
		await _dire("Aïla", ["Tu as volé la méthode. Tu as fait ce qu'ils ont fait.", "Quitte mon île."])
		return
	if str(Partie.drapeaux.get("champion_service", "")) == "rendu" and not Partie.drapeaux.get("aila_service", false):
		Partie.drapeaux["aila_service"] = true
		await _dire("Aïla", ["Des soldats ont été vus sur le sentier de l'Archive. Ils connaissaient le chemin. Ils connaissaient le mot.", "Quelqu'un leur a donné. Je ne te demande pas qui. Je te regarde, c'est tout."])
	await Quetes.parler(self, "plumes_migrateurs", "Aïla")
	match str(Partie.drapeaux.get("dilemme_vents", "")):
		"garder":
			Partie.pv_manquants = {}
			await _dire("Aïla", ["Le sanctuaire est à toi, gardien du secret. Repose-toi.", "Toute l'équipe est soignée."])
		"dire":
			await _dire("Aïla", ["Les voix passent par les cristaux de chaque palier, maintenant. En bas, on pleure. On crie. On comprend.", "Je ne sais pas si tu as eu raison. Mais tu as eu le courage."])
		_:
			if "sena" in Partie.equipe_active() and not Partie.drapeaux.get("sena_aila", false):
				Partie.drapeaux["sena_aila"] = true
				await _dire("Aïla", [
					"Toi, le petit qui lit. Tu lis l'écriture des bâtisseurs mieux que moi, je le vois à tes yeux.",
					"L'Archive te parlera. Mais ce qu'elle dit, tu ne pourras plus l'oublier. Sois sûr de vouloir savoir.",
				])


func _reserve() -> void:
	_ajouter_pnj("Oren, gardien de la réserve", PackedStringArray(), SANCTUAIRE + Vector3(5.0, 0.0, -2.5), Color(0.62, 0.66, 0.74), 0.0, "pnj_veilleur",
		"E : parler", func():
			if _banni():
				await _dire("Oren", ["La réserve est fermée. Pour toi, elle le restera."])
				return
			await Boutique.ouvrir(self, "vents"))
	_enclume_forge("Oren, gardien de la réserve", SANCTUAIRE + Vector3(7.5, 0.0, -1.0), 10, func():
		return "La réserve est fermée. Pour toi, elle le restera." if _banni() else "")


func _bastien() -> void:
	var sort := str(Partie.drapeaux.get("sort_bastien", ""))
	if sort == "denonce":
		return
	_ajouter_pnj("Bastien, marchand ambulant", PackedStringArray(), SANCTUAIRE + Vector3(-5.0, 0.0, 6.0), Color(0.70, 0.55, 0.25), 0.0, "pnj_bastien",
		"E : parler", func():
			if sort == "pardonne":
				await _dire("Bastien", ["Les Hauts-Vents ! Je n'étais jamais monté si haut. Plus de rapports, juste de la marchandise. C'est reposant."])
			elif sort == "piege":
				await _dire("Bastien", ["Mon dernier rapport dit que vous êtes repartis vers les Racines. La capitaine Hald l'a cru. Ha !"])
			else:
				await _dire("Bastien", ["Le vent est bon pour les affaires, ici."])
			if Quetes.finie("eclat_bastien"):
				await Boutique.ouvrir(self, "bastien"))
