extends "res://scripts/monde/zone_base.gd"
## Étage 7 · La Porte : au bout du sommet, la Porte de la tour, fermée depuis la Grande Cendrée.
## L'Aînée, la toute première bête, y est enchaînée. Puis la Légate et Morne, sa chimère faite de
## trois gardiens bus. Le dernier dilemme se joue ici, et la Porte s'ouvre sur le Dehors.

const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const FIN_TOUR := "res://scenes/menu/fin_tour.tscn"
const PORTE := Vector3(-16.0, 0.0, 16.0)
const AINEE := Vector3(-6.0, 0.0, 4.0)
const LEGATE := Vector3(-12.0, 0.0, 10.0)

var _scene_lancee := false


func _init() -> void:
	couleur_sol = Color(0.47, 0.53, 0.33)
	vie = {"herbes": 300, "fleurs": 90, "plantes": 12, "papillons": 6, "lucioles": 4, "betes": 0, "oiseaux": 5,
		"couleur_herbe": Color(0.52, 0.60, 0.32),
		"faune_air": [["aigle_royal", "neutre", 24, 25]]}
	bords_fermes = ["est"]
	points_arrivee["depart"] = Vector3(-10.0, 1.0, -26.0)
	points_arrivee["depuis_qg"] = Vector3(-10.0, 1.0, -26.0)


func _sort_ainee() -> String:
	return str(Partie.drapeaux.get("sort_ainee", ""))


func _fin() -> String:
	return str(Partie.drapeaux.get("dilemme_legate", ""))


func _construire_decor() -> void:
	var roche_mat := _materiau(Color(0.66, 0.64, 0.58))
	var tronc_mat := _materiau(Color(0.42, 0.34, 0.24))
	var feuille_mat := _materiau(Color(0.46, 0.60, 0.30))
	var h := RandomNumberGenerator.new()
	h.seed = 7704
	_ajouter_bande(Vector3(-10.0, 0.0, -14.0), Vector2(3.0, 26.0), Color(0.60, 0.54, 0.40))
	_ajouter_bande(Vector3(-8.0, 0.0, 6.0), Vector2(16.0, 16.0), Color(0.64, 0.60, 0.50))
	_porte()
	for k in 30:
		var p := Vector3(h.randf_range(-27.0, 27.0), 0.0, h.randf_range(-27.0, 27.0))
		if sur_chemin(p, 2.5) or pres_du_coeur(p, 4.0) or p.distance_to(Vector3(-10.0, 0.0, 8.0)) < 15.0:
			continue
		if k % 3 == 0:
			_ajouter_roche(p, h.randf_range(0.6, 1.3), roche_mat)
		else:
			_ajouter_arbre(p, h.randf_range(0.8, 1.3), tronc_mat, feuille_mat)
	_feu_de_camp(Vector3(-4.0, 0.0, -14.0))
	_gravure("porte", PORTE + Vector3(5.0, 0.0, -3.0), -PI / 4.0)
	_coffre("porte", Vector3(18.0, 0.0, 22.0), {"pano_fourrure_bijou": 1, "grand_baume": 4, "remede": 3, "eclats": 400}, -PI * 0.75)
	_sorin_seul()
	if _sort_ainee() == "":
		_ainee()
	else:
		_apres_ainee()
		_legate()


## La Porte : deux piliers immenses et un battant de pierre gravé, fermé depuis toujours.
func _porte() -> void:
	var pierre := _materiau(Color(0.74, 0.72, 0.64))
	var corps := StaticBody3D.new()
	corps.position = PORTE
	corps.rotation.y = PI / 4.0
	add_child(corps)
	var ouverte: bool = _fin() != "" and Partie.drapeaux.get("porte_ouverte", false)
	var morceaux := [[Vector3(-4.5, 6.0, 0.0), Vector3(2.0, 12.0, 2.0)], [Vector3(4.5, 6.0, 0.0), Vector3(2.0, 12.0, 2.0)], [Vector3(0.0, 12.6, 0.0), Vector3(11.0, 1.6, 2.4)]]
	if not ouverte:
		morceaux.append([Vector3(0.0, 5.0, 0.0), Vector3(7.0, 10.0, 0.8)])
	for m in morceaux:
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
	var lueur := MeshInstance3D.new()
	var bl := BoxMesh.new()
	bl.size = Vector3(6.6, 9.6, 0.05)
	bl.material = Silhouettes.lumineux(Color(0.95, 0.88, 0.70) if not ouverte else Color(0.70, 0.72, 0.74), 0.5 if not ouverte else 1.2)
	lueur.mesh = bl
	lueur.position = Vector3(0.0, 5.0, -0.45)
	corps.add_child(lueur)
	_marquer_bati(PORTE, Vector2(11.0, 3.0), Color(0.74, 0.72, 0.64))


# --- L'Aînée ---

func _ainee() -> void:
	var liberes := Partie.compter_sorts("libere")
	var absorbes := Partie.compter_sorts("absorbe")
	var bete: Node3D = Modeles.instancier("ainee", 24)
	_chaines()
	if "porte_ainee" in Partie.ennemis_vaincus:
		if bete:
			bete.position = AINEE + Vector3(0.0, 0.1, 0.0)
			bete.rotation = Vector3(0.0, 0.4, 0.2)
			add_child(bete)
		_ajouter_lieu("L'Aînée, à terre", PackedStringArray(), AINEE + Vector3(2.5, 0.0, 2.5), "E : t'approcher", _parler_ainee, 4.0)
		return
	if liberes >= 4:
		if bete:
			bete.position = AINEE
			add_child(bete)
			Modeles.jouer(bete, "Idle")
		_ajouter_lieu("L'Aînée, enchaînée", PackedStringArray(), AINEE + Vector3(2.5, 0.0, 2.5), "E : t'approcher", _delivrer_ainee, 4.4)
		return
	if bete:
		bete.position.y = 0.1
		Modeles.jouer(bete, "Idle")
	_ajouter_ennemi("porte_ainee", AINEE, "ainee_rage" if absorbes >= 4 else "ainee", bete, 3.2)


func _chaines() -> void:
	var fer := _materiau(Color(0.24, 0.24, 0.26))
	for a in [0.4, 2.2, 3.9, 5.4]:
		var bout := AINEE + Vector3(cos(a), 0.0, sin(a)) * 5.0
		var pieu := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.15
		c.bottom_radius = 0.25
		c.height = 1.6
		c.material = fer
		pieu.mesh = c
		pieu.position = bout + Vector3(0.0, 0.8, 0.0)
		add_child(pieu)
		var chaine := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.12, 0.12, 4.6)
		b.material = fer
		chaine.mesh = b
		chaine.position = AINEE + (bout - AINEE) / 2.0 + Vector3(0.0, 1.0, 0.0)
		chaine.rotation.y = atan2(bout.x - AINEE.x, bout.z - AINEE.z)
		add_child(chaine)


## Quatre gardiens libérés ou plus : l'Aînée sent ce que tu as fait, et ne se bat pas.
func _delivrer_ainee() -> void:
	await _dire("L'Aînée", [
		"Le grand cerf lève la tête. Ses bois touchent presque le linteau de la Porte. Les chaînes de l'Empire lui scient le cou.",
		"Il ne charge pas. Il te regarde, puis il regarde ta créature, longtemps.",
		"Une voix, sans bouche, très vieille : « Tu sens la Mère-Racine. Et l'eau d'Ondoire. Et le vent d'Haute-Aile. Tu les as laissés partir. »",
		"« Ouvre mes chaînes, petit. Je ne me battrai pas contre celui qui libère. »",
		"Tu fais sauter les pieux un par un. Les chaînes tombent dans l'herbe.",
	])
	if not "porte_ainee" in Partie.ennemis_vaincus:
		Partie.ennemis_vaincus.append("porte_ainee")
	await _parler_ainee()


func _parler_ainee() -> void:
	var lignes := [
		"L'Aînée se couche dans l'herbe, la tête basse. Sa voix sort de partout à la fois.",
		"« Les bâtisseurs m'ont faite avant le cristal. Avant les éléments. J'étais une bête, simplement, et le monde me suffisait. »",
		"« Vos créatures du Pacte naissent sans élément parce qu'elles sont mes enfants. Les bêtes du premier Pacte. Elles peuvent vivre sans le cristal. »",
		"« Dehors, la terre est morte parce qu'on a bu sa sève. Mes enfants, eux, n'ont besoin de rien boire. Peut-être qu'ils peuvent la faire repousser. »",
	]
	if "lys" in Partie.equipe_active():
		lignes.append("Lys pose la main sur le flanc de l'Aînée. « Elle ne prend rien. Elle rend. Tu sens ? C'est ça, que je cherchais. »")
	await _dire("L'Aînée", lignes)
	var i := await BoiteChoix.demander(self, "Le sort de l'Aînée",
		"La première bête de la tour est devant toi, sans chaînes. C'est la dernière gardienne. Son sort comptera dans la fin de la tour.",
		[
			{"texte": "La libérer", "detail": "Elle s'endort dans un souffle et part devant toi, vers le Dehors. Toutes les bêtes du sommet la suivront. · Alignement : Bon +15"},
			{"texte": "L'honorer", "detail": "Elle reste à la Porte et la garde, libre. Elle te laisse un andouiller de ses bois. · Alignement : 0"},
			{"texte": "L'absorber", "detail": "Boire la première bête : +30 PV, +4 ATQ, +4 MAG pour chaque héros, et une Marque du Chaos. Plus aucun faon ne naîtra ici. · Alignement : Chaos −15"},
		])
	var sorts := ["libere", "honore", "absorbe"]
	var deltas := [15, 0, -15]
	_choix_equipe("sort_ainee", sorts[i], deltas[i])
	Partie.drapeaux["sort_ainee"] = sorts[i]
	match i:
		0:
			Partie.ajouter_objet("souffle_ainee")
			await _dire("L'Aînée", ["Elle se relève, et devient de plus en plus légère, jusqu'à n'être qu'un souffle tiède dans une corne que tu tiens.", "Reçu : Premier souffle."])
		1:
			Partie.ajouter_objet("ramure_ainee")
			await _dire("L'Aînée", ["Elle se relève et va se poster près de la Porte, la tête haute. Un andouiller tombe de ses bois, à tes pieds.", "Reçu : Ramure de l'Aînée."])
		2:
			for id in Partie.equipe_active():
				_renforcer(str(id), {"pv_max": 30, "attaque": 4, "magie": 4})
				Partie.etat_heros(str(id)).choix["marque_chaos"] = true
			await _dire("L'Aînée", ["Tu poses la main entre ses bois. Toute la vie du sommet te traverse, chaude, énorme.", "Quand tu retires la main, il n'y a plus qu'un grand cerf de pierre grise. Les oiseaux se sont tus."])
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


func _apres_ainee() -> void:
	match _sort_ainee():
		"honore":
			var bete: Node3D = Modeles.instancier("ainee", 24)
			if bete:
				bete.position = PORTE + Vector3(7.0, 0.0, -4.0)
				bete.rotation.y = -0.8
				add_child(bete)
				Modeles.jouer(bete, "Idle")
			_ajouter_lieu("L'Aînée", PackedStringArray(["Elle garde la Porte, libre. Quand tu passes, elle baisse la tête, comme on salue."]), PORTE + Vector3(7.0, 0.0, -4.0), "E : regarder", Callable(), 4.4)
		"absorbe":
			_ajouter_lieu("Cerf de pierre", PackedStringArray(["Une statue grise, couchée dans l'herbe. Les chaînes de l'Empire sont encore autour de son cou."]), AINEE, "E : regarder", Callable(), 2.0)


# --- La Légate et Morne ---

func _legate() -> void:
	var vaincue: bool = "porte_legate" in Partie.ennemis_vaincus
	if not vaincue:
		if Partie.drapeaux.get("legate_porte", false):
			var morne: Node3D = Modeles.instancier("morne", 26)
			if morne:
				morne.position.y = 0.1
				Modeles.jouer(morne, "Idle")
			var scelle := Partie.compter_sorts("honore") >= 3
			_ajouter_ennemi("porte_legate", LEGATE, "legate_morne_scellee" if scelle else "legate_morne", morne, 3.4)
		else:
			_ajouter_pnj("La Légate", PackedStringArray(), LEGATE + Vector3(0.0, 0.0, -1.0), Color(0.75, 0.35, 0.35), 0.0, "pnj_legate")
			var zone := Area3D.new()
			zone.position = LEGATE + Vector3(2.0, 1.0, -9.0)
			var forme := CollisionShape3D.new()
			var bf := BoxShape3D.new()
			bf.size = Vector3(12.0, 2.0, 3.0)
			forme.shape = bf
			zone.add_child(forme)
			add_child(zone)
			zone.body_entered.connect(func(c: Node3D) -> void:
				if not c.is_in_group("heros") or _scene_lancee:
					return
				_scene_lancee = true
				_scene_legate())
		return
	if _fin() == "":
		_ajouter_pnj("La Légate, à terre", PackedStringArray(), LEGATE, Color(0.75, 0.35, 0.35), 0.0, "pnj_legate", "E : t'approcher", _dilemme)
		return
	_ajouter_lieu("La Porte", PackedStringArray(), PORTE + Vector3(2.5, 0.0, -2.5), "E : ouvrir la Porte" if not Partie.drapeaux.get("porte_ouverte", false) else "E : sortir", _ouvrir, 2.6)
	match _fin():
		"convaincre":
			_ajouter_pnj("Ismara Vorn", PackedStringArray(["Elle écrit, assise sur une pierre. Des ordres de retrait, un par un, signés de sa main."]), LEGATE, Color(0.75, 0.35, 0.35), 0.0, "pnj_legate")
		"renvoyer":
			_ajouter_lieu("Traces de bottes", PackedStringArray(["La Légate est repartie par l'escalier des soldats, seule. Elle n'a pas regardé derrière elle."]), LEGATE, "E : regarder", Callable(), 1.4)
		_:
			_ajouter_lieu("Manteau rouge", PackedStringArray(["Un manteau rouge dans l'herbe, vide. Rien d'autre n'est resté d'Ismara Vorn."]), LEGATE, "E : regarder", Callable(), 1.4)


func _scene_legate() -> void:
	heros.bloque = true
	var lignes := [
		"La Légate t'attend devant la Porte, seule. Derrière elle, quelque chose de gris se déplie : trois têtes, des ailes, des bois, des écailles. Morne.",
		"« Sept étages. Je te l'accorde, Appelé : tu es plus têtu que Sorin. »",
		"« Tu sais ce qu'il y a derrière cette Porte ? Ostrade. Des enfants qui respirent dans des masques. Et toi, tu gardes le cristal pour des bêtes. »",
	]
	if Partie.compter_sorts("absorbe") >= 4:
		lignes.append("« … Mais tu as bu tes gardiens, toi aussi. Je le sens d'ici. Nous ne sommes pas si différents. »")
	match str(Partie.drapeaux.get("champion_service", "")):
		"rendu":
			lignes.append("« Le champion de la Fosse. Tu m'as donné l'Archive, et tu viens quand même me barrer la route ? Tu joues sur deux tables, Appelé. »")
		"rompu":
			lignes.append("« Brasque t'avait fait champion. Et tu as tiré l'épée sur mes officiers. Je n'aime pas les dettes impayées. »")
	if Partie.drapeaux.get("sorin_sauve", false):
		lignes.append("Sorin sort de derrière toi, l'épée à la main. La Légate le regarde à peine. « Toi. Tu aurais dû rester à terre. »")
	if Quetes_finie("colliers_faitiers"):
		lignes.append("Sur la colline, des silhouettes se lèvent dans l'herbe, l'arc à la main. Les Faîtiers.")
	if str(Partie.drapeaux.get("dilemme_bassins", "")) == "dire":
		lignes.append("Des harpons cognent contre la pierre de l'escalier. Les Mareux sont montés, comme ils l'avaient promis. « On a une dette, Appelé. »")
	if str(Partie.drapeaux.get("dilemme_fournaises", "")) == "retourner":
		lignes.append("Derrière eux, des marteaux encore rouges. Les Forgerons libres de la Fosse. « Personne ne viendra plus nous prendre. Pas même elle. »")
	if Partie.compter_sorts("libere") >= 3:
		lignes.append("Autour de toi, l'air se met à bouger : les gardiens que tu as libérés sont venus. Tu les sens sans les voir.")
	lignes.append("« Finissons-en. »")
	await _dire("La Légate", lignes)
	Partie.drapeaux["legate_porte"] = true
	Partie.sauver(chemin_scene(), heros.global_position)
	heros.bloque = false
	recharger()


func Quetes_finie(id: String) -> bool:
	return str(Partie.drapeaux.get("quete_" + id, "")) == "finie"


## Le dernier dilemme : la Légate est vaincue.
func _dilemme() -> void:
	var peut_convaincre: bool = str(Partie.drapeaux.get("dilemme_vents", "")) == "dire" or Partie.drapeaux.get("pompes_partagees", false)
	var lignes := [
		"La Légate est à genoux dans l'herbe. Morne s'est défait autour d'elle en cendre grise. Elle respire mal.",
		"« Alors ? Tu as gagné. Fais ce que tu as à faire. »",
	]
	if peut_convaincre:
		lignes.append("Tu sais des choses qu'elle ne veut pas entendre : la voix des bâtisseurs, les courbes de Hesk. Elle les entendra peut-être de toi.")
	await _dire("La Légate", lignes)
	var options := []
	var ids := []
	if peut_convaincre:
		options.append({"texte": "La convaincre", "detail": "Lui faire entendre l'Archive et les relevés de Hesk. Elle retire ses troupes de la tour. · Alignement : Bon +15"})
		ids.append("convaincre")
	options.append({"texte": "La renvoyer", "detail": "La laisser repartir vaincue, avec un message pour Ostrade : cette tour ne se rend pas. · Alignement : 0"})
	ids.append("renvoyer")
	options.append({"texte": "Absorber Morne", "detail": "Boire la chimère : trois tours d'un coup. +40 PV et +5 à toutes les stats de combat pour chaque héros, Marque du Chaos. Attention : la Légate en mourra. · Alignement : Chaos −20"})
	ids.append("absorber")
	var texte := "Ismara Vorn est vaincue. Morne n'est plus qu'une cendre qui cherche une gorge où entrer."
	var i := await BoiteChoix.demander(self, "La Légate est vaincue", texte, options)
	var id: String = ids[i]
	var delta: int = {"convaincre": 15, "renvoyer": 0, "absorber": -20}[id]
	_choix_equipe("dilemme_legate", id, delta)
	Partie.drapeaux["dilemme_legate"] = id
	match id:
		"convaincre":
			var parole := [
				"Tu lui racontes. Les cinq voix de l'Archive. La cendre qui revient autour d'Ostrade, au rythme des pompes.",
				"Elle ne t'interrompt pas. À la fin, elle sort de son manteau une feuille pliée : la lettre qu'elle n'a jamais envoyée.",
				"« Je le savais. Je voulais quelqu'un pour me dire que j'avais tort, et que ce n'était pas trop tard. »",
				"« Je retire mes troupes. Pas pour toi. Pour les enfants d'Ostrade, qui méritent mieux qu'un monde mort. »",
			]
			if Partie.drapeaux.get("pompes_partagees", false) and Partie.drapeaux.get("sorin_sauve", false):
				parole.append("Sorin s'approche. Pour la première fois, elle baisse les yeux devant lui. « Une trêve, alors. Un peu de cristal, ce que la tour peut donner. Et l'Empire s'en va. »")
			await _dire("Ismara Vorn", parole)
		"renvoyer":
			await _dire("La Légate", [
				"Tu la relèves et tu lui montres l'escalier des soldats.",
				"« Dis-leur à Ostrade : cette tour ne se rend pas. »",
				"Elle ramasse son épée sans un mot. « Ils enverront quelqu'un d'autre. Quelqu'un de pire. » Et elle s'en va.",
			])
		"absorber":
			for h in Partie.equipe_active():
				_renforcer(str(h), {"pv_max": 40, "attaque": 5, "defense": 5, "magie": 5, "resistance": 5, "vitesse": 5})
				Partie.etat_heros(str(h)).choix["marque_chaos"] = true
			await _dire("Morne", [
				"Tu tends la main vers la cendre. Morne vient, comme un chien qui reconnaît un nouveau maître.",
				"Trois tours entrent en toi. Des forêts, des fleuves, des montagnes, tous morts, qui crient en même temps.",
				"La Légate te regarde faire. « Alors c'était ça… » Elle ferme les yeux, et ne les rouvre plus.",
			])
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


func _ouvrir() -> void:
	Partie.drapeaux["porte_ouverte"] = true
	await _dire("La Porte", [
		"Tu poses les mains sur la pierre. Elle est tiède. Quelque part derrière, le vent siffle.",
		"La Porte s'ouvre, lentement, pour la première fois depuis la Grande Cendrée.",
		"Derrière, un dernier escalier taillé dans la roche remonte, droit, vers une lumière grise. Le sommet de la tour touche la surface du monde.",
	])
	heros.bloque = true
	Partie.sauver(chemin_scene(), heros.global_position)
	Partie.zone = chemin_scene()
	get_tree().change_scene_to_file.call_deferred(FIN_TOUR)


## Sorin, laissé dans l'orage, est monté quand même. Troisième combat (Scénario › Sorin), puis son sort :
## le laisser partir vers sa tour morte, l'achever, ou boire ce qui reste de Fané.
const SORIN := Vector3(6.0, 0.0, -18.0)


func _sorin_seul() -> void:
	if str(Partie.drapeaux.get("sorin_pompes", "")) != "laisse":
		return
	match str(Partie.drapeaux.get("sorin_destin", "")):
		"parti":
			_ajouter_lieu("Traces de pas", PackedStringArray(["Des traces de pas dans l'herbe, vers le bord du Faîte. Sorin est parti vers sa tour morte."]), SORIN, "E : regarder", Callable(), 1.0)
			return
		"mort":
			_ajouter_lieu("Une pierre", PackedStringArray(["Une pierre plantée dans l'herbe. Deux noms gravés à la pointe d'une épée : « Sorin. Fané. »"]), SORIN, "E : lire", Callable(), 1.2)
			return
		"absorbe":
			_ajouter_lieu("Cendre froide", PackedStringArray(["Un cercle d'herbe grise, là où Sorin était. Il est parti sans un mot, plus léger et plus vide."]), SORIN, "E : regarder", Callable(), 1.0)
			return
	if not "porte_sorin" in Partie.ennemis_vaincus:
		_ajouter_ennemi("porte_sorin", SORIN, "faite_sorin", null, 1.8)
		_ajouter_lieu("Sorin", PackedStringArray([
			"Sorin t'attend sur le chemin. Il a survécu à l'orage. Autour de lui, une brume grise colle encore à ses bras : ce que la Légate n'a pas pris de Fané.",
			"« Tu m'as laissé là-bas. Elle aussi. Alors je vais lui prendre la Porte moi-même, et toi d'abord. »",
		]), SORIN + Vector3(2.5, 0.0, 2.0), "E : écouter", Callable(), 1.6)
		return
	_ajouter_lieu("Sorin, à genoux", PackedStringArray(), SORIN, "E : t'approcher", _sort_sorin, 1.6)


func _sort_sorin() -> void:
	var lignes := [
		"Sorin est à genoux. La brume grise se défait autour de lui, lentement. Il essaie de la retenir avec ses mains.",
		"« C'est tout ce qui reste de lui. Ne la prends pas. S'il te plaît. »",
	]
	if "kael" in Partie.equipe_active():
		lignes.append("Kael baisse son arme. « On était pareils, toi et moi. J'ai juste eu plus de chance. »")
	await _dire("Sorin", lignes)
	var i := await BoiteChoix.demander(self, "Le sort de Sorin",
		"Sorin ne se relèvera pas seul. Ce choix est sans retour.",
		[
			{"texte": "Le laisser partir", "detail": "Il descend vers le bord du Faîte et part seul vers le Reliquaire des Saules, sa tour morte. · Alignement : 0"},
			{"texte": "L'achever", "detail": "Il ne servira plus jamais l'Empire. Ni personne. · Alignement : Chaos −10"},
			{"texte": "Boire ce qui reste de Fané", "detail": "Tu prends la brume grise. Reçu : Cendre de Fané (accessoire, ATQ et MAG +8, drains +10 %, VOL −10 %). Emprise +15 pour chaque héros. · Alignement : Chaos −15"},
		])
	var destins := ["parti", "mort", "absorbe"]
	_choix_equipe("sorin_destin", destins[i], [0, -10, -15][i])
	Partie.drapeaux["sorin_destin"] = destins[i]
	match i:
		0:
			await _dire("Sorin", ["Il se relève, sans te regarder. « Les Saules sont morts. Mais il y avait des graines, dans le sol. Peut-être. »", "Il s'éloigne vers le bord du Faîte, et ne se retourne pas."])
		1:
			await _dire("Sorin", ["Il ferme les yeux avant le coup. La brume grise s'envole, et se perd dans le vent.", "Tu graves son nom sur une pierre, à côté de celui de sa créature."])
		2:
			Partie.ajouter_objet("cendre_de_fane")
			for h in Partie.equipe_active():
				load("res://scripts/systeme/alignement.gd").ajouter_emprise(str(h), 15.0)
			await _dire("Sorin", ["Tu tends la main. La brume vient à toi, docile, froide. Sorin crie, puis se tait.", "Quand tu te retournes, il marche déjà vers le bord, vide. Tu ne sais pas s'il ira loin.", "Reçu : Cendre de Fané."])
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()


func _renforcer(id: String, bonus: Dictionary) -> void:
	Partie.renforcer(id, bonus)
