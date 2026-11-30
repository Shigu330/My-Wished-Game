extends "res://scripts/monde/zone_base.gd"
## Étage 4 · La Grande Cheminée : le conduit qui monte vers les Hauts-Vents. L'Empire en garde la
## porte : on ne passe qu'avec un titre de la Fosse, ou quand les soldats ont fui. Au pied de
## l'escalier, la chaleur est telle qu'il faut ouvrir les trois soupapes des bâtisseurs, dans
## le bon ordre (la stèle des coulées le dit : fort, doux, puis égal).

const Mine := preload("res://scripts/monde/mine.gd")
const FOSSE := "res://scenes/zones/fournaises_fosse.tscn"
const FIN_DEMO := "res://scenes/menu/fin_demo.tscn"
const ETAGE_5 := "res://scenes/etages/etage_5.tscn"
const PORTE := Vector3(-10.0, 0.0, -14.0)
const ESCALIER := Vector3(-22.0, 0.0, 20.0)
## Les trois soupapes : [nom, position, taille du volant]. Bon ordre : grande, petite, moyenne.
const SOUPAPES := [["Grande soupape", Vector3(-4.0, 0.0, 12.0), 1.0], ["Petite soupape", Vector3(-12.0, 0.0, 6.0), 0.45], ["Soupape moyenne", Vector3(-20.0, 0.0, 10.0), 0.7]]
const BON_ORDRE := [0, 1, 2]

var _ordre: Array = []
var _fin_lancee := false


func _init() -> void:
	couleur_sol = Color(0.28, 0.25, 0.23)
	vie = {"couleur_feuillage": Color(0.30, 0.26, 0.24), "couleur_feuillage_2": Color(0.36, 0.31, 0.28), "herbes": 0, "fleurs": 0, "plantes": 0, "lucioles": 14, "betes": 1, "oiseaux": 0,
		"faune_sol": [["bouc", "proie", 14, 15]]}
	bords_fermes = ["est"]
	points_arrivee["depart"] = Vector3(-10.0, 1.0, -26.0)
	points_arrivee["depuis_fosse"] = Vector3(-10.0, 1.0, -26.0)
	# Un peu à l'écart de la gravure, qu'on aurait sinon juste sous le nez en arrivant (SUIVI P-73).
	points_arrivee["sommet"] = ESCALIER + Vector3(1.5, 1.0, -3.5)


## Ouverte après la finale de la Fosse, ou si Bastien, piégé, a envoyé la garnison attendre ailleurs.
func _porte_ouverte() -> bool:
	return "fosse_finale" in Partie.ennemis_vaincus or str(Partie.drapeaux.get("sort_bastien", "")) == "piege"


func _construire_decor() -> void:
	var roche_mat := _materiau(Color(0.22, 0.19, 0.18))
	var h := RandomNumberGenerator.new()
	h.seed = 4404
	_ajouter_bande(Vector3(-10.0, 0.0, -21.0), Vector2(3.0, 16.0), Color(0.38, 0.33, 0.29))
	_ajouter_bande(Vector3(-12.0, 0.0, 4.0), Vector2(3.0, 32.0), Color(0.38, 0.33, 0.29))

	# La muraille de l'Empire, d'un bord à l'autre, et sa porte.
	Mine.paroi(self, Vector3(-30.0, 0.0, -14.0), Vector3(-12.5, 0.0, -14.0), 5.0, 2.0, Color(0.30, 0.24, 0.22))
	Mine.paroi(self, Vector3(-7.5, 0.0, -14.0), Vector3(30.0, 0.0, -14.0), 5.0, 2.0, Color(0.30, 0.24, 0.22))
	_porte()

	# Le pied de la cheminée : un grand conduit de briques qui monte dans la fumée.
	var conduit := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 5.0
	c.bottom_radius = 6.5
	c.height = 60.0
	c.radial_segments = 20
	c.cap_bottom = false
	c.material = _materiau(Color(0.34, 0.22, 0.18))
	conduit.mesh = c
	conduit.position = ESCALIER + Vector3(-4.0, 34.0, 4.0)
	conduit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(conduit)
	_soupapes()
	_escalier(Partie.drapeaux.get("soupapes_cheminee", false))

	for k in 26:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 3.0) or p.distance_to(ESCALIER) < 9.0 or absf(p.z + 14.0) < 3.0:
			continue
		var proche := false
		for s in SOUPAPES:
			if p.distance_to(s[1]) < 3.5:
				proche = true
		if proche:
			continue
		if k % 4 == 0:
			Mine.cristaux(self, p, h, Color(1.0, 0.55, 0.25), 3, 0.8, true)
		else:
			_ajouter_roche(p, h.randf_range(0.8, 1.7), roche_mat)

	_ajouter_pnj("Vieux soufflier", PackedStringArray([
		"Les soupapes ? Avant l'Empire, c'était mon métier. Il y en a trois, et une seule façon de les ouvrir.",
		"Mon maître disait : comme on souffle sur la braise. Le reste, c'est écrit sur une stèle, du côté des coulées.",
		"Si tu te trompes, la vapeur te le dira. Fort.",
	]), Vector3(-6.0, 0.0, 2.0), Color(0.55, 0.42, 0.32), 0.0, "pnj_forgeron")
	_gravure("cheminee", ESCALIER + Vector3(5.0, 0.0, -4.0), -0.6)
	_coffre("cheminee", Vector3(20.0, 0.0, 24.0), {"pano_braise_corps": 1, "rite_purification": 1, "grand_baume": 2, "remede": 1, "eclats": 200}, -PI * 0.75)
	_feu_de_camp(Vector3(-2.0, 0.0, -22.0))
	_ajouter_passage(Vector3(-10.0, 1.0, -28.5), Vector3(4.0, 2.0, 2.0), FOSSE, "depuis_cheminee", "La Fosse")


func _porte() -> void:
	var corps := StaticBody3D.new()
	add_child(corps)
	if _porte_ouverte():
		var lignes: PackedStringArray
		match str(Partie.drapeaux.get("dilemme_fournaises", "")):
			"retourner":
				lignes = PackedStringArray(["La porte est grande ouverte. Les soldats ont jeté leurs piques en fuyant. Des Forgerons montent la garde, maintenant."])
			"champion":
				lignes = PackedStringArray(["Les soldats se mettent au garde-à-vous sur ton passage. « Champion. »"])
			_:
				if not "fosse_finale" in Partie.ennemis_vaincus:
					lignes = PackedStringArray(["Personne. Le poste de garde est vide, la grille levée.", "Sur la table, un ordre froissé : « Appelés attendus à la cheminée demain à l'aube. Toute la garnison au pied de la Fosse. » L'écriture de Bastien."])
				else:
					lignes = PackedStringArray(["Tu montres le jeton de fer. Le garde s'écarte sans un mot."])
		_ajouter_lieu("Porte de la cheminée", lignes, PORTE + Vector3(3.0, 0.0, 1.5), "E : regarder", Callable(), 2.4)
		return
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = Vector3(5.2, 4.0, 1.0)
	col.shape = f
	col.position = PORTE + Vector3(0.0, 2.0, 0.0)
	corps.add_child(col)
	var grille := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(5.0, 3.6, 0.2)
	b.material = _materiau(Color(0.18, 0.18, 0.20))
	grille.mesh = b
	grille.position = PORTE + Vector3(0.0, 1.8, 0.0)
	add_child(grille)
	_ajouter_pnj("Garde de la porte", PackedStringArray([
		"Halte. La cheminée est fermée par ordre de la Légate.",
		"Personne ne monte, sauf les champions de la Fosse. Tu as un titre ? Non ? Alors demi-tour.",
	]), PORTE + Vector3(0.0, 0.0, -1.6), Color(0.55, 0.30, 0.28), 0.0, Personnages.apparence_combattant("forgeron_imperial"))


# --- L'énigme des soupapes ---

func _soupapes() -> void:
	var fer := _materiau(Color(0.30, 0.28, 0.28))
	var cuivre := _materiau(Color(0.62, 0.40, 0.24))
	var resolu: bool = Partie.drapeaux.get("soupapes_cheminee", false)
	for i in SOUPAPES.size():
		var s: Array = SOUPAPES[i]
		var pos: Vector3 = s[1]
		var tuyau := MeshInstance3D.new()
		var t := CylinderMesh.new()
		t.top_radius = 0.25
		t.bottom_radius = 0.3
		t.height = 1.4
		t.material = fer
		tuyau.mesh = t
		tuyau.position = pos + Vector3(0.0, 0.7, 0.0)
		add_child(tuyau)
		var volant := MeshInstance3D.new()
		var v := TorusMesh.new()
		v.inner_radius = float(s[2]) * 0.75
		v.outer_radius = float(s[2])
		v.material = cuivre
		volant.mesh = v
		volant.position = pos + Vector3(0.0, 1.5, 0.0)
		add_child(volant)
		if resolu:
			continue
		var idx := i
		_ajouter_lieu(str(s[0]), PackedStringArray(), pos + Vector3(0.0, 0.0, 1.2), "E : tourner le volant", func(): _tourner(idx), 2.2)


func _tourner(i: int) -> void:
	if Partie.drapeaux.get("soupapes_cheminee", false):
		return
	_ordre.append(i)
	var k := _ordre.size() - 1
	if _ordre[k] != BON_ORDRE[k]:
		_ordre.clear()
		Sons.jouer("rate")
		await _dire(str(SOUPAPES[i][0]), ["Un jet de vapeur brûlante jaillit du tuyau, en sifflant. Les trois volants reviennent en arrière d'un coup.", "Il faut tout recommencer."])
		return
	Sons.jouer("porte")
	if _ordre.size() < BON_ORDRE.size():
		await _dire(str(SOUPAPES[i][0]), ["Le volant tourne. Un souffle d'air chaud passe dans le tuyau, puis un grondement, plus loin, dans la cheminée."])
		return
	Partie.drapeaux["soupapes_cheminee"] = true
	await _dire(str(SOUPAPES[i][0]), [
		"La troisième soupape s'ouvre. Toute la cheminée respire d'un coup, comme un soufflet géant.",
		"Au pied de l'escalier, le mur de chaleur se déchire. L'air devient presque frais.",
	])
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


## L'escalier vers l'étage 5, dans le conduit : barré par un mur de chaleur tant que les soupapes sont fermées.
func _escalier(ouvert: bool) -> void:
	var pierre := _materiau(Color(0.32, 0.24, 0.20))
	var corps := StaticBody3D.new()
	corps.position = ESCALIER
	add_child(corps)
	for k in 6:
		var marche := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(3.0, 0.3 * (k + 1), 0.8)
		b.material = pierre
		marche.mesh = b
		marche.position = Vector3(0.0, 0.15 * (k + 1), 0.8 * k)
		corps.add_child(marche)
	_marquer_bati(ESCALIER + Vector3(0.0, 0.0, 2.0), Vector2(3.0, 5.0), Color(0.42, 0.34, 0.30))
	if not ouvert:
		var chaleur := MeshInstance3D.new()
		var bc := BoxMesh.new()
		bc.size = Vector3(3.4, 4.0, 0.3)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1.0, 0.5, 0.2, 0.35)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.emission_enabled = true
		m.emission = Color(1.0, 0.45, 0.15)
		m.emission_energy_multiplier = 1.2
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bc.material = m
		chaleur.mesh = bc
		chaleur.position = ESCALIER + Vector3(0.0, 2.0, -0.6)
		chaleur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(chaleur)
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(3.2, 4.0, 0.8)
		col.shape = f
		col.position = Vector3(0.0, 2.0, -0.6)
		corps.add_child(col)
		_ajouter_lieu("Mur de chaleur", PackedStringArray([
			"L'air tremble devant l'escalier, rouge comme une bouche de four. Ta peau se met à cuire à trois pas.",
			"Trois tuyaux sortent de la roche, non loin, chacun avec un volant de cuivre.",
		]), ESCALIER + Vector3(2.0, 0.0, -2.0), "E : examiner", Callable(), 1.6)
		return
	carte.append({"type": "passage", "pos": ESCALIER, "texte": "Escalier", "ouvert": true})
	var zone := Area3D.new()
	zone.position = ESCALIER + Vector3(0.0, 1.0, -0.6)
	var forme := CollisionShape3D.new()
	var bf := BoxShape3D.new()
	bf.size = Vector3(3.0, 2.0, 1.4)
	forme.shape = bf
	zone.add_child(forme)
	add_child(zone)
	zone.body_entered.connect(func(c: Node3D) -> void:
		if not c.is_in_group("heros") or _fin_lancee:
			return
		_fin_lancee = true
		c.bloque = true
		Partie.sauver(chemin_scene(), points_arrivee["sommet"] + global_position)
		if ResourceLoader.exists(ETAGE_5):
			Partie.changer_zone(get_tree(), ETAGE_5, "")
		else:
			Partie.zone = chemin_scene()
			get_tree().change_scene_to_file.call_deferred(FIN_DEMO))
