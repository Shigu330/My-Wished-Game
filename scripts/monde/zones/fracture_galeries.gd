extends "res://scripts/monde/zone_base.gd"
## Étage 3 · Les Galeries de cristal : la mine elle-même. Des piliers de roche, des veines qui
## luisent, deux rondes qui ne regardent que devant elles. Le 4e Appelé est enchaîné au milieu,
## comme une bête de somme. Au nord-est, la loge du contremaître Varn, qui garde la clé du
## cachot ; au nord-ouest, le cachot où Joran, le frère d'Aren, attend depuis six ans.

const Mine := preload("res://scripts/monde/mine.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const Ronde := preload("res://scripts/monde/ronde.gd")
const Eau := preload("res://scripts/monde/eau.gd")
const Vouivre := preload("res://scripts/monde/vouivre.gd")
const PACTE := "res://scenes/pacte/pacte.tscn"
const CARREAU := "res://scenes/zones/fracture_carreau.tscn"
const REFUGE := "res://scenes/zones/fracture_refuge.tscn"
const LOGE := Vector3(21.0, 0.0, -21.0)
const CACHOT := Vector3(-14.0, 0.0, -21.0)
const CHAINES := Vector3(2.0, 0.0, -14.0)
## La source de la Vouivre (légendaire unique), au sud-est, et la rive où elle pose son escarboucle.
const SOURCE := Vector3(21.0, 0.0, 13.0)
const RIVE := Vector3(15.6, 0.0, 15.2)
## Les cristaux de lampe pour Mère Brune : [id de ramassage, position].
const LAMPES := [["galeries_lampe_1", Vector3(-22.0, 0.0, 6.0)], ["galeries_lampe_2", Vector3(26.5, 0.0, 4.0)], ["galeries_lampe_3", Vector3(-4.0, 0.0, -27.0)],
	["galeries_lampe_4", Vector3(14.0, 0.0, 22.0)], ["galeries_lampe_5", Vector3(-12.0, 0.0, -6.0)]]

var _repere := false


func _init() -> void:
	couleur_sol = Color(0.32, 0.29, 0.27)
	vie = {"couleur_feuillage": Color(0.37, 0.34, 0.31), "couleur_feuillage_2": Color(0.42, 0.39, 0.35), "herbes": 0, "fleurs": 0, "plantes": 0, "lucioles": 18, "betes": 1, "oiseaux": 0,
		"faune_sol": [["blaireau", "neutre", 11, 12], ["pangolin", "proie", 11, 12]]}
	points_arrivee["depart"] = Vector3(8.0, 1.0, 26.0)
	points_arrivee["depuis_carreau"] = Vector3(8.0, 1.0, 26.0)
	points_arrivee["depuis_refuge"] = Vector3(-26.0, 1.0, -8.0)


func _construire_decor() -> void:
	var roche_mat := _materiau(Color(0.30, 0.27, 0.25))
	var h := RandomNumberGenerator.new()
	h.seed = 3302
	var effondre := str(Partie.drapeaux.get("dilemme_fracture", "")) == "effondrer"

	# Les voies : du carreau (sud) vers le refuge (ouest), avec les rails de la mine.
	_ajouter_bande(Vector3(8.0, 0.0, 12.0), Vector2(3.5, 34.0), Color(0.42, 0.37, 0.32))
	_ajouter_bande(Vector3(-9.0, 0.0, -6.0), Vector2(38.0, 3.5), Color(0.42, 0.37, 0.32))
	Mine.rails(self, Vector3(8.5, 0.0, 30.0), Vector3(8.5, 0.0, -4.0))
	Mine.rails(self, Vector3(8.5, 0.0, -6.5), Vector3(-30.0, 0.0, -6.5))
	Mine.wagonnet(self, Vector3(8.5, 0.0, 6.0), 0.0)
	Mine.wagonnet(self, Vector3(-18.0, 0.0, -6.5), PI / 2.0, false)
	for z in [24.0, 16.0, 8.0, 0.0]:
		Mine.etai(self, Vector3(8.0, 0.0, z), 0.0, 4.4, 3.4)
	for x in [-2.0, -12.0, -22.0]:
		Mine.etai(self, Vector3(x, 0.0, -6.0), PI / 2.0, 4.4, 3.4)

	# La loge de Varn (nord-est) : murée, une seule entrée au sud.
	Mine.paroi(self, Vector3(12.0, 0.0, -30.0), Vector3(12.0, 0.0, -12.0), 5.0)
	Mine.paroi(self, Vector3(12.0, 0.0, -12.0), Vector3(18.0, 0.0, -12.0), 5.0)
	Mine.paroi(self, Vector3(24.0, 0.0, -12.0), Vector3(30.0, 0.0, -12.0), 5.0)
	_batiment("tente", LOGE + Vector3(3.0, 0.0, -4.0), PI, Color(0.45, 0.25, 0.22))
	_poser("caisse", LOGE + Vector3(-4.0, 0.0, -3.0), 0.3)
	_poser("tonneau", LOGE + Vector3(-5.0, 0.0, 1.0), 0.0)
	_poser("tonnelet", LOGE + Vector3(-5.8, 0.0, -0.4), 0.4)
	_poser("caisse", LOGE + Vector3(-3.0, 0.0, -4.2), 0.2)
	_poser("gravats", Vector3(13.2, 0.0, -21.0), 0.4)
	_poser("gravats", Vector3(-26.0, 0.0, -9.0), 1.7)
	_poser("torche", LOGE + Vector3(-2.0, 0.0, 6.0), 0.0)
	_poser("torche", LOGE + Vector3(2.5, 0.0, 6.0), 0.0)
	if effondre:
		# La galerie s'est effondrée : la loge est ensevelie sous les éboulis.
		for k in 6:
			_ajouter_roche(Vector3(19.0 + k * 1.0, 0.0, -12.5 + (k % 2) * 1.2), 1.6, roche_mat)
		var bouche := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(6.0, 4.0, 3.0)
		col.shape = f
		col.position = Vector3(21.0, 2.0, -12.0)
		bouche.add_child(col)
		add_child(bouche)

	# Le cachot (nord-ouest) : une niche dans la roche, fermée de barreaux.
	Mine.paroi(self, CACHOT + Vector3(-5.0, 0.0, -4.0), CACHOT + Vector3(5.0, 0.0, -4.0), 4.0, 1.6)
	Mine.paroi(self, CACHOT + Vector3(-5.0, 0.0, -4.0), CACHOT + Vector3(-5.0, 0.0, 3.0), 4.0, 1.6)
	Mine.paroi(self, CACHOT + Vector3(5.0, 0.0, -4.0), CACHOT + Vector3(5.0, 0.0, 3.0), 4.0, 1.6)
	_cachot()

	# Piliers de roche et veines de cristal, partout où on ne passe pas.
	for k in 46:
		var p := Vector3(h.randf_range(-28.0, 28.0), 0.0, h.randf_range(-28.0, 28.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 3.0) or (p.x > 10.0 and p.z < -10.0) or p.distance_to(CACHOT) < 8.0 or p.distance_to(CHAINES) < 5.0 or p.distance_to(SOURCE) < 9.0:
			continue
		if k % 4 == 0:
			Mine.cristaux(self, p, h, Color(0.86, 0.72, 0.50) if k % 8 == 0 else Color(0.62, 0.89, 0.88), 4, 1.0, true)
		elif k % 4 == 1:
			_pilier(p, h, roche_mat)
		else:
			_ajouter_roche(p, h.randf_range(0.8, 1.8), roche_mat)

	for l in LAMPES:
		_lampe(str(l[0]), l[1])

	_appele()
	_varn()

	if not effondre:
		_rondes()
	if str(Partie.drapeaux.get("dilemme_fracture", "")) == "liberer" and not "galeries_revolte" in Partie.ennemis_vaincus:
		# La révolte : la garnison se masse dans la galerie pour reprendre la mine.
		_ajouter_ennemi("galeries_revolte", Vector3(-2.0, 0.0, -6.0), "revolte_caves")
		rebatir_apres.append("galeries_revolte")
	if Partie.drapeaux.get("dilemme_fracture", "") == "liberer" and "galeries_revolte" in Partie.ennemis_vaincus:
		_ajouter_pnj("Mineur libre", PackedStringArray([
			"Plus de fouet, plus de comptes. On creuse ce qu'il faut pour les lampes, et on s'arrête.",
			"Joran dit qu'on va rouvrir l'ancienne galerie, celle des bâtisseurs. Pour voir ce qu'ils cachaient.",
		]), Vector3(6.0, 0.0, 2.0), Color(0.52, 0.46, 0.40), 2.0, "pnj_cave")

	# Au sud-ouest, un pangolin éveillé dort sur une veine de cristal.
	_elite("galeries_eveille", Vector3(-8.0, 0.0, 14.0), "eveille_galeries", {"pano_roc_bouclier": 1, "pelisse_pangolin": 1, "grand_baume": 1, "eclats": 160})

	_source_vouivre()

	_gravure("galeries", Vector3(-26.0, 0.0, -14.0), PI / 2.0)
	_coffre("galeries", Vector3(27.0, 0.0, 26.0), {"pano_roc_corps": 1, "rite_purification": 1, "marteau_batisseurs": 1, "grand_baume": 1}, -PI * 0.75)

	_ajouter_passage(Vector3(8.0, 1.0, 28.5), Vector3(4.0, 2.0, 2.0), CARREAU, "depuis_galeries", "Carreau de la mine")
	_ajouter_passage(Vector3(-28.5, 1.0, -6.0), Vector3(2.0, 2.0, 4.0), REFUGE, "depuis_galeries", "Refuge des Cavés")
	# Le passage caché de l'étage (fragment de sceau ou créature éveillée à l'élément).
	_passage_cache("etage_3", Vector3(20.0, 0.0, -20.0), "terre", {"animal": "pangolin", "niveau": 14}, "dehors_3_lampe")


## Un pilier de roche qui monte vers le plafond, solide.
func _pilier(p: Vector3, h: RandomNumberGenerator, mat: Material) -> void:
	var corps := StaticBody3D.new()
	corps.position = p
	add_child(corps)
	var r := h.randf_range(0.8, 1.5)
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r * 0.7
	c.bottom_radius = r
	c.height = 8.0
	c.radial_segments = 7
	c.material = mat
	mi.mesh = c
	mi.position.y = 4.0
	corps.add_child(mi)
	var col := CollisionShape3D.new()
	var f := CylinderShape3D.new()
	f.radius = r
	f.height = 8.0
	col.shape = f
	col.position.y = 4.0
	corps.add_child(col)
	_marquer_bati(p, Vector2(r * 2.0, r * 2.0), Color(0.24, 0.22, 0.20), true)


## Un cristal de lampe au pied d'une paroi (quête de Mère Brune).
func _lampe(id: String, pos: Vector3) -> void:
	if Quetes.ramasse(id):
		return
	var h := RandomNumberGenerator.new()
	h.seed = hash(id)
	var grappe := Mine.cristaux(self, pos, h, Color(0.80, 0.95, 0.90), 2, 0.5, true)
	var ref := {}
	ref.lieu = _lieu_discret("Cristal pâle", PackedStringArray(), pos, "E : détacher", func():
		await Quetes.ramasser(self, id, "cristal_lampe", 1, "Un éclat de cristal pâle. Il luit doucement dans la main, sans chaleur.")
		grappe.queue_free()
		ref.lieu.queue_free(), 1.4, 0.8)


# --- Infiltration : deux rondes dans les galeries ---

func _rondes() -> void:
	var chemins := {
		# Le long de la grande galerie, entre le cachot et la loge.
		"galeries_ronde_1": [Vector3(-16.0, 0.0, -10.0), Vector3(6.0, 0.0, -10.0)],
		# Autour du 4e Appelé enchaîné.
		"galeries_ronde_2": [Vector3(-3.0, 0.0, -19.0), Vector3(7.0, 0.0, -19.0), Vector3(7.0, 0.0, -10.5), Vector3(-3.0, 0.0, -10.5)],
	}
	for id in chemins:
		if id in Partie.ennemis_vaincus:
			continue
		# Dabrel épargné a fait déplacer la ronde de la grande galerie.
		if id == "galeries_ronde_1" and Partie.drapeaux.get("dabrel_ronde", false):
			continue
		var r := Node3D.new()
		r.set_script(Ronde)
		r.zone = self
		r.id_rencontre = id
		r.groupe = "ronde_galeries"
		r.apparence = Personnages.apparence_combattant("garde_mine")
		r.points = chemins[id]
		add_child(r)
		carte.append({"type": "ennemi", "noeud": r, "texte": "Ronde impériale", "sauvage": false})


func heros_repere() -> void:
	_repere = true


## Varn, surpris si aucune ronde n'a vu le héros.
func surprise_contre(id: String) -> bool:
	return id == "galeries_varn" and not _repere


# --- Le contremaître Varn et la clé du cachot ---

func _varn() -> void:
	if not "galeries_varn" in Partie.ennemis_vaincus:
		_ajouter_ennemi("galeries_varn", LOGE, "contremaitre_varn")
		return
	if Partie.inventaire.has("cle_cachot") or Partie.drapeaux.get("joran_libre", false) or str(Partie.drapeaux.get("dilemme_fracture", "")) == "effondrer":
		return
	_ajouter_lieu("Varn, à terre", PackedStringArray(), LOGE, "E : fouiller", func():
		Partie.ajouter_objet("cle_cachot")
		await _dire("Contremaître Varn", [
			"Le contremaître est assis contre la roche, le souffle court. Il ne cherche plus son fouet.",
			"« Prends-la, la clé. De toute façon, Sorin me fera pendre pour ça. »",
			"« Ton grand Cavé, là, au cachot… Six ans qu'il refuse de baisser les yeux. Je n'ai jamais compris d'où il tenait ça. »",
			"Reçu : Clé du cachot.",
		])
		Partie.sauver(chemin_scene(), heros.global_position)
		recharger(), 1.8)


# --- Le cachot de Joran ---

func _cachot() -> void:
	var fer := _materiau(Color(0.22, 0.22, 0.24))
	var ouvert: bool = Partie.drapeaux.get("joran_libre", false)
	var mort: bool = Partie.drapeaux.get("joran_mort", false)
	for k in 9:
		if ouvert and k >= 3 and k <= 5:
			continue
		var barreau := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.06
		c.bottom_radius = 0.06
		c.height = 3.0
		c.material = fer
		barreau.mesh = c
		barreau.position = CACHOT + Vector3(-4.0 + k * 1.0, 1.5, 3.0)
		add_child(barreau)
	var corps := StaticBody3D.new()
	add_child(corps)
	if not ouvert:
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(9.0, 3.0, 0.4)
		col.shape = f
		col.position = CACHOT + Vector3(0.0, 1.5, 3.0)
		corps.add_child(col)
	if mort:
		for k in 4:
			_ajouter_roche(CACHOT + Vector3(-3.0 + k * 2.0, 0.0, 0.0), 1.5, _materiau(Color(0.30, 0.27, 0.25)))
		_ajouter_lieu("Cachot effondré", PackedStringArray([
			"La voûte du cachot s'est écroulée. Entre deux blocs, une main, et une manche de laine grise.",
			"Personne n'a eu le temps de lui ouvrir.",
		]), CACHOT + Vector3(0.0, 0.0, 4.5), "E : regarder", Callable(), 2.0)
		return
	if ouvert:
		_ajouter_lieu("Cachot ouvert", PackedStringArray(["La grille est ouverte. Sur la roche, des traits gravés à l'ongle : six ans de jours comptés."]), CACHOT + Vector3(0.0, 0.0, 4.5), "E : regarder", Callable(), 2.0)
		return
	# Contre la grille : on lui parle à travers les barreaux (avant, trop au fond : hors de portée, SUIVI P-83).
	_ajouter_pnj("Prisonnier du cachot", PackedStringArray(), CACHOT + Vector3(0.0, 0.0, 2.2), Color(0.50, 0.44, 0.38), 0.0, "pnj_joran",
		"E : parler", _parler_joran)


func _parler_joran() -> void:
	var aren := "aren" in Partie.equipe_active()
	if not Partie.inventaire.has("cle_cachot"):
		var lignes := [
			"Le grand Cavé lève la tête. Une barbe, des épaules de bûcheron, des yeux qui ne baissent pas.",
			"« Tu n'es pas un garde. Tu as la démarche de chez nous… de là-haut. Non, de là-bas. D'en bas. »",
			"« La clé est chez Varn. Il dort dans sa loge, au nord-est, avec sa garde. »",
		]
		if aren:
			lignes.append("Aren s'est arrêté net. Il regarde le prisonnier comme on regarde un revenant.")
		await _dire("Prisonnier du cachot", lignes)
		return
	Partie.ajouter_objet("cle_cachot", -1)
	Partie.drapeaux["joran_libre"] = true
	if aren:
		await _dire("Joran", [
			"La clé tourne. Le prisonnier se lève, très lentement. Il dépasse Aren d'une tête.",
			"« … Aren ? Le petit Aren ? Tu portes la hache de père. »",
			"Aren ne dit rien. Il le serre contre lui, longtemps. Les gardes pourraient arriver. Ça n'a pas d'importance.",
			"« Six ans. J'ai monté la Montée pour trouver d'où venait la cendre. Je suis tombé sur eux. »",
			"« Je vais au refuge. Les Cavés m'écoutent. Viens me voir là-bas, frère. On a une mine à reprendre. »",
		])
	else:
		await _dire("Joran", [
			"La clé tourne. Le prisonnier se lève, très lentement.",
			"« Je m'appelle Joran. Je suis de Souchebrune, comme toi, je le sens à ta voix. J'avais un petit frère, là-bas. Aren. »",
			"« Je vais au refuge. Les Cavés m'écoutent. Viens me voir là-bas : on a une mine à reprendre. »",
		])
	Journal.info("Joran est libre.")
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


# --- Le 4e Appelé, enchaîné au milieu des galeries ---

func _prochain_appele() -> String:
	var eq := Partie.equipe_active()
	for id in Donnees.valeur("groupes", "equipe_depart", []):
		if not str(id) in eq:
			return str(id)
	return ""


func _appele() -> void:
	var fer := _materiau(Color(0.22, 0.22, 0.24))
	var poteau := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.15
	c.bottom_radius = 0.2
	c.height = 2.4
	c.material = _materiau(Color(0.36, 0.27, 0.18))
	poteau.mesh = c
	poteau.position = CHAINES + Vector3(0.0, 1.2, -0.8)
	add_child(poteau)
	var chaine := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.08, 0.08, 1.0)
	b.material = fer
	chaine.mesh = b
	chaine.position = CHAINES + Vector3(0.0, 0.5, -0.3)
	add_child(chaine)
	var prisonnier := _prochain_appele()
	if Partie.drapeaux.get("appele_fracture", false) or prisonnier == "":
		_ajouter_lieu("Poteau vide", PackedStringArray(["La chaîne pend dans la poussière. Quelqu'un a gratté un cercle de pierres levées sur le poteau."]), CHAINES, "E : regarder", Callable(), 2.2)
		return
	var nom_p := Partie.nom_heros(str(prisonnier))
	_ajouter_pnj("%s, enchaîné" % nom_p, PackedStringArray(), CHAINES, Color(0.5, 0.6, 0.75), 0.0, Personnages.apparence_combattant(prisonnier),
		"E : briser la chaîne", func(): _delivrer(prisonnier))


func _delivrer(id: String) -> void:
	Partie.drapeaux["appele_fracture"] = true
	var nom_p := Partie.nom_heros(str(id))
	if Partie.mode_solo == "seul":
		await _dire(nom_p, [
			"La chaîne cède au troisième coup. %s se frotte les poignets." % nom_p,
			"« Ils me faisaient pousser les wagonnets, parce que ma créature n'est pas encore née. Une bête de somme, voilà ce que j'étais. »",
			"« Merci. Mais je dois retrouver ma pierre du Cercle seul. On se reverra plus haut, au palier. »",
		])
		Partie.sauver(chemin_scene(), heros.global_position)
		recharger()
		return
	await _dire(nom_p, [
		"La chaîne cède au troisième coup. %s se frotte les poignets." % nom_p,
		"« Ils me faisaient pousser les wagonnets, parce que ma créature n'est pas encore née. Une bête de somme, voilà ce que j'étais. »",
		"« Attends… Tu sens ? Tout en bas, une pierre du Cercle s'allume. Pour moi. »",
	])
	Partie.equipe = Partie.equipe_active().duplicate()
	Partie.equipe.append(id)
	Journal.info("%s rejoint l'équipe." % nom_p)
	Partie.retour_pacte = chemin_scene()
	Partie.sauver(chemin_scene(), heros.global_position)
	get_tree().change_scene_to_file.call_deferred(PACTE)


# --- La Vouivre, légendaire unique (legendaires.json › vouivre) ---

func _source_vouivre() -> void:
	var liee := str(Partie.drapeaux.get("legendaire_vouivre", "")) == "liee"
	Eau.mare(self, SOURCE, Vector2(4.2, 3.4), [], Color(0.12, 0.22, 0.26, 0.9))
	var h := RandomNumberGenerator.new()
	h.seed = 1943
	Mine.cristaux(self, SOURCE + Vector3(4.6, 0.0, -2.8), h, Color(0.95, 0.45, 0.30), 3, 0.8, true)
	Mine.cristaux(self, SOURCE + Vector3(-1.5, 0.0, -4.4), h, Color(0.86, 0.72, 0.50), 3, 0.9, true)
	var pierre := _materiau(Color(0.36, 0.33, 0.31))
	_piece(self, BoxMesh, Vector3(1.1, 0.5, 0.9), RIVE + Vector3(0.0, 0.25, 0.0), pierre)
	# L'indice, à la dure : une gravure de mineur sur la paroi, près de la source.
	_lieu_discret("Gravure de mineur", PackedStringArray([
		"Un serpent ailé gratté dans la roche, une pierre ronde sur le front. Dessous, une main malhabile a écrit :",
		"« Quand l'eau lui couvre les yeux, elle ne voit plus rien. Sa pierre, elle la laisse sur la rive. »",
		"Et plus bas, d'une autre main : « Bertil l'a regardée en face. On n'a retrouvé que ses bottes. »",
	]), SOURCE + Vector3(2.5, 0.0, 6.2), "E : lire", Callable(), 1.6)
	if liee:
		_ajouter_lieu("Source calme", PackedStringArray(["L'eau est immobile. Sur la rive, la pierre plate garde une trace ronde, comme brûlée."]),
			RIVE, "E : regarder", Callable(), 1.4)
		return
	# Une escarboucle prise et pas encore liée : la Vouivre l'a reprise pendant l'absence du héros.
	if int(Partie.inventaire.get("escarboucle", 0)) > 0:
		Partie.ajouter_objet("escarboucle", -int(Partie.inventaire.get("escarboucle", 0)))
	var gemme := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.16
	s.height = 0.26
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.15, 0.1)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.3, 0.15)
	m.emission_energy_multiplier = 3.0
	s.material = m
	gemme.mesh = s
	gemme.position = RIVE + Vector3(0.0, 0.62, 0.0)
	add_child(gemme)
	var lueur := OmniLight3D.new()
	lueur.light_color = Color(1.0, 0.35, 0.2)
	lueur.light_energy = 1.8
	lueur.omni_range = 4.0
	lueur.position = RIVE + Vector3(0.0, 1.0, 0.0)
	add_child(lueur)
	var bete := Vouivre.new()
	bete.zone = self
	bete.position = SOURCE
	add_child(bete)
	carte.append({"type": "ennemi", "noeud": bete, "texte": "???", "sauvage": true})
	_lieu_discret("Pierre rouge", PackedStringArray(), RIVE, "E : prendre", func():
		if bete.plonge():
			Partie.ajouter_objet("escarboucle", 1)
			gemme.queue_free()
			lueur.queue_free()
			Sons.jouer("objet")
			await _vouivre_combat(bete, [
				"Tu refermes la main sur la pierre. Elle est chaude comme une braise, et elle bat comme un cœur.",
				"L'eau de la source se met à bouillir. Une tête de serpent en jaillit, aveugle, ailes déployées : la Vouivre.",
				"Elle a senti que sa pierre est partie. Sans elle, elle ne voit rien. Mais elle se battra.",
				"Reçu : Escarboucle. Tant que tu la portes, elle peut se lier à toi.",
			])
		else:
			vouivre_voit(bete), 1.4, 0.9)


## Elle a vu le héros : elle surgit, et le combat commence sans espoir de la lier.
func vouivre_voit(bete: Node3D) -> void:
	await _vouivre_combat(bete, [
		"La tête du serpent se tourne vers toi. Sur son front, il n'y a qu'un creux rouge : sa pierre est sur la rive.",
		"Elle t'a vu. Elle siffle, et l'eau se met à fumer.",
	])


func _vouivre_combat(bete: Node3D, lignes: Array) -> void:
	heros.bloque = true
	bete.surgir()
	Partie.voir_animal("vouivre")
	await _dire("La Vouivre", lignes)
	heros.bloque = false
	if not lancer_rencontre("legendaire_vouivre", "legendaire_vouivre"):
		heros.bloque = false
