extends "res://scripts/monde/zone_base.gd"
## Étage 7 · Le Quartier de la Légate : une palissade, une caserne et le bureau d'Ismara Vorn,
## posés sur l'herbe du sommet. Deux rondes tournent autour ; passer sans être vu permet de
## surprendre la garnison. Sorin, s'il a été sauvé, connaît la relève de la garde.

const Mine := preload("res://scripts/monde/mine.gd")
const Ronde := preload("res://scripts/monde/ronde.gd")
const PORTE := "res://scenes/zones/faite_porte.tscn"
const COUR := Vector3(-10.0, 0.0, -14.0)
const BUREAU := Vector3(-18.0, 0.0, -20.0)

var _repere := false


func _init() -> void:
	couleur_sol = Color(0.44, 0.48, 0.32)
	vie = {"herbes": 260, "fleurs": 30, "plantes": 10, "papillons": 3, "lucioles": 2, "betes": 0, "oiseaux": 3,
		"couleur_herbe": Color(0.48, 0.55, 0.30),
		"faune_air": [["aigle_royal", "neutre", 23, 24]]}
	points_arrivee["depart"] = Vector3(26.0, 1.0, -6.0)
	points_arrivee["depuis_enclos"] = Vector3(26.0, 1.0, -6.0)
	points_arrivee["depuis_porte"] = Vector3(-10.0, 1.0, 25.0)


func _construire_decor() -> void:
	var roche_mat := _materiau(Color(0.62, 0.60, 0.54))
	var h := RandomNumberGenerator.new()
	h.seed = 7703
	_ajouter_bande(Vector3(8.0, 0.0, -6.0), Vector2(38.0, 3.0), Color(0.56, 0.50, 0.40))
	_ajouter_bande(Vector3(-10.0, 0.0, 11.0), Vector2(3.0, 34.0), Color(0.56, 0.50, 0.40))
	_ajouter_bande(COUR, Vector2(16.0, 12.0), Color(0.52, 0.48, 0.40))
	# La palissade du quartier, ouverte au sud (la route) et à l'est (la porte des soldats).
	var bois := Color(0.40, 0.32, 0.24)
	Mine.paroi(self, Vector3(-26.0, 0.0, -26.0), Vector3(6.0, 0.0, -26.0), 3.5, 0.8, bois)
	Mine.paroi(self, Vector3(-26.0, 0.0, -26.0), Vector3(-26.0, 0.0, -2.0), 3.5, 0.8, bois)
	Mine.paroi(self, Vector3(6.0, 0.0, -26.0), Vector3(6.0, 0.0, -9.0), 3.5, 0.8, bois)
	Mine.paroi(self, Vector3(-26.0, 0.0, -2.0), Vector3(-13.0, 0.0, -2.0), 3.5, 0.8, bois)
	Mine.paroi(self, Vector3(-7.0, 0.0, -2.0), Vector3(6.0, 0.0, -2.0), 3.5, 0.8, bois)
	_batiment("caserne", COUR + Vector3(8.0, 0.0, -8.0), PI * 0.5, Color(0.55, 0.30, 0.28))
	_batiment("maison_pierre", BUREAU, 0.0, Color(0.62, 0.40, 0.36), {"hauteur": 5.0})
	for p in [COUR + Vector3(-5.0, 0.0, 4.0), COUR + Vector3(5.0, 0.0, 4.0), Vector3(6.0, 0.0, -4.0), Vector3(-14.0, 0.0, -0.5)]:
		_poser("torche", p, 0.0)
	_poser("tente", COUR + Vector3(-6.0, 0.0, -2.0), 0.4)
	_poser("caisse", COUR + Vector3(4.0, 0.0, -1.0), 0.3)
	_poser("tonneau", COUR + Vector3(5.0, 0.0, 0.0), 0.0)
	for k in 26:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 4.0) or (p.x < 8.0 and p.z < 0.0):
			continue
		_ajouter_roche(p, h.randf_range(0.6, 1.2), roche_mat)
	_feu_de_camp(Vector3(-4.0, 0.0, 20.0))
	_rondes()
	_sorin()
	_garnison()
	_gravure("qg", BUREAU + Vector3(0.0, 0.0, 3.2), 0.0)
	_coffre("qg", Vector3(-24.0, 0.0, -24.0), {"pano_fourrure_bouclier": 1, "grand_baume": 3, "remede": 3, "eclats": 320}, PI / 4.0)
	_ajouter_passage(Vector3(-10.0, 1.0, 28.5), Vector3(4.0, 2.0, 2.0), PORTE, "depuis_qg", "La Porte")


# --- Infiltration ---

func _rondes() -> void:
	if "qg_garnison" in Partie.ennemis_vaincus:
		return
	var chemins := {
		"qg_ronde_1": [Vector3(4.0, 0.0, -6.0), Vector3(20.0, 0.0, -6.0), Vector3(20.0, 0.0, 6.0), Vector3(4.0, 0.0, 6.0)],
		"qg_ronde_2": [Vector3(-20.0, 0.0, 2.0), Vector3(-2.0, 0.0, 2.0)],
	}
	for id in chemins:
		if id in Partie.ennemis_vaincus:
			continue
		var r := Node3D.new()
		r.set_script(Ronde)
		r.zone = self
		r.id_rencontre = id
		r.groupe = "gardes_faite"
		r.apparence = Personnages.apparence_combattant("garde_legate")
		r.points = chemins[id]
		add_child(r)
		carte.append({"type": "ennemi", "noeud": r, "texte": "Ronde impériale", "sauvage": false})


func heros_repere() -> void:
	_repere = true


## La garnison est surprise si aucune ronde n'a vu le héros, ou si Sorin a donné la relève.
func surprise_contre(id: String) -> bool:
	return id == "qg_garnison" and (not _repere or Partie.drapeaux.get("sorin_releve", false))


func _garnison() -> void:
	if not "qg_garnison" in Partie.ennemis_vaincus:
		var groupe := "garnison_qg_reduite" if Partie.drapeaux.get("flotte_detruite", false) else "garnison_qg"
		_ajouter_ennemi("qg_garnison", COUR, groupe)
		return
	_ajouter_lieu("Bureau de la Légate", PackedStringArray(), BUREAU + Vector3(2.5, 0.0, 3.5), "E : fouiller", _bureau, 1.8)


func _bureau() -> void:
	var nouveau: bool = not Partie.drapeaux.get("bureau_legate", false)
	Partie.drapeaux["bureau_legate"] = true
	var lignes := [
		"Un bureau rangé au millimètre. Des cartes de sept tours, cinq barrées d'un trait rouge.",
		"Un carnet, écrit serré : « Ostrade, hiver de mes neuf ans. Ma mère m'a donné sa part de pain. Elle est morte au printemps. Plus jamais. »",
		"Une lettre de l'Empereur, jamais ouverte, et une autre qu'elle n'a jamais envoyée : « Les relevés de Hesk sont justes. Je le sais. Je ne peux pas m'arrêter maintenant. »",
	]
	if nouveau and "sena" in Partie.equipe_active():
		lignes.append("Sena recopie la dernière lettre dans son carnet. « Elle sait. Elle sait depuis le début. »")
	await _dire("Bureau de la Légate", lignes)


func _sorin() -> void:
	if not Partie.drapeaux.get("sorin_sauve", false):
		return
	_ajouter_pnj("Sorin", PackedStringArray(), Vector3(16.0, 0.0, -3.0), Color(0.50, 0.50, 0.46), 0.0, "pnj_sorin",
		"E : parler", func():
			Partie.drapeaux["sorin_releve"] = true
			await _dire("Sorin", [
				"Tu es venu. Bien.",
				"La relève de la garde, c'est au prochain coup de cloche. Pendant ce temps, la garnison mange dans la cour, le dos tourné. Entre par l'est, et frappe avant qu'ils se lèvent.",
				"Après, je te suivrai à la Porte. Elle a pris Fané. Je veux être là quand elle répondra de ça.",
			]))
