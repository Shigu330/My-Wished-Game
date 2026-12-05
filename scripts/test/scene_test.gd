extends "res://scripts/monde/zone_base.gd"
## Zone de départ : le Bois de Cendre (formes provisoires).

const ROUTE := "res://scenes/zones/route.tscn"
const PACTE := "res://scenes/pacte/pacte.tscn"
## Le Cercle du Pacte, au nord-est du bois, au pied de la racine maîtresse (le cœur de la tour).
const CERCLE := Vector3(6.0, 0.0, -18.0)
const HAMEAU := "res://scenes/zones/souchebrune.tscn"
const CLAIRIERE := "res://scenes/zones/clairiere.tscn"
const Quetes := preload("res://scripts/systeme/quetes.gd")
## Les traces du grand sanglier, de la sente jusqu'à sa tanière (on les suit une à une).
const TRACES := [Vector3(-6.0, 0.0, -1.5), Vector3(-12.0, 0.0, 3.5), Vector3(-18.0, 0.0, 0.5), Vector3(-22.0, 0.0, -7.5), Vector3(-20.5, 0.0, -14.5)]
const TEXTES_TRACES := [
	["De larges empreintes fendues, profondes, et des poils raides accrochés à l'écorce. Elles partent vers l'ouest.", "Un sanglier. Un gros. Plus gros que tous ceux du bois."],
	["La terre est retournée sur un grand cercle : il a fouillé ici. Les traces repartent vers le nord-ouest."],
	["Un tronc lacéré à hauteur de poitrine. Les marques luisent un peu, comme de la sève fraîche. Les traces filent vers le nord."],
	["Des fougères écrasées, une coulée dans les broussailles. L'odeur est forte, maintenant."],
	["Les traces se perdent entre des rochers moussus, au fond du bois. On entend un souffle lourd."],
]
const TANIERE := Vector3(-22.5, 0.0, -21.0)
## Le trésor des bâtisseurs : entre deux pierres jumelles, là où le bois descend vers le pré, côté couchant.
const TRESOR := Vector3(-8.0, 0.0, 23.0)


func _init() -> void:
	# Le bois grise : moins de fleurs, des lisières mêlées de cendre, quelques lucioles.
	vie = {"herbes": 480, "fleurs": 30, "papillons": 2, "lucioles": 6, "betes": 4, "couleur_feuillage_2": Color(0.46, 0.46, 0.44),
		"faune_sol": [["renard_roux", "predateur", 2, 4], ["sanglier", "predateur", 2, 5], ["ecureuil_roux", "proie", 2, 4]],
		"faune_air": [["chouette_effraie", "neutre", 3, 6]]}
	points_arrivee["depuis_route"] = Vector3(0.0, 1.0, -24.0)
	points_arrivee["cercle"] = CERCLE + Vector3(-2.5, 1.0, 1.5)
	points_arrivee["depuis_hameau"] = Vector3(24.0, 1.0, 0.0)
	points_arrivee["depuis_clairiere"] = Vector3(0.0, 1.0, 24.0)


func _construire_decor() -> void:
	var tronc_mat := _materiau(Color(0.38, 0.27, 0.20))
	# Le sort de la Mère-Racine change le bois : il reverdit (Libérer) ou devient tout gris (Absorber).
	var sort_racine := str(Partie.drapeaux.get("sort_mere_racine", ""))
	var feuille := {"libere": Color(0.24, 0.48, 0.28), "absorbe": Color(0.47, 0.47, 0.45)}.get(sort_racine, Color(0.20, 0.38, 0.26)) as Color
	var feuille_mat := _materiau(feuille)
	var roche_mat := _materiau(Color(0.50, 0.50, 0.54))

	# Le sentier arrive du hameau à l'est, puis tourne vers le nord et la route marchande :
	# il fait le tour de la racine maîtresse, au nord-est.
	_ajouter_bande(Vector3(16.0, 0.0, 0.0), Vector2(28.0, 4.0), Color(0.55, 0.45, 0.32))
	_ajouter_bande(Vector3(0.0, 0.0, -14.0), Vector2(4.0, 32.0), Color(0.55, 0.45, 0.32))
	_ajouter_bande(Vector3(3.0, 0.0, -11.0), Vector2(3.0, 2.5), Color(0.55, 0.45, 0.32))
	# Une sente plus étroite part au sud, du coude du sentier jusqu'au bord, vers la Clairière des cerfs (P-229 : elle
	# commençait 10 m plus loin et s'arrêtait 2 m avant le bord, deux trous dans le chemin).
	_ajouter_bande(Vector3(0.0, 0.0, 16.0), Vector2(2.5, 28.0), Color(0.52, 0.44, 0.32))

	# Graine fixe : la forêt est la même à chaque lancement.
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 330
	for i in 45:
		var pos := Vector3(hasard.randf_range(-27.0, 27.0), 0.0, hasard.randf_range(-27.0, 27.0))
		if pos.length() < 5.0 or (absf(pos.x) < 3.0 and pos.z < 0.0) or (absf(pos.z) < 3.0 and pos.x > 0.0) or pos.distance_to(CERCLE) < 5.0 or (absf(pos.x) < 3.5 and pos.z > 14.0):
			continue  # clairière au départ, chemin et Cercle dégagés
		_ajouter_arbre(pos, hasard.randf_range(0.8, 1.5), tronc_mat, feuille_mat)
	for i in 12:
		var pos := Vector3(hasard.randf_range(-25.0, 25.0), 0.0, hasard.randf_range(-25.0, 25.0))
		if absf(pos.x) > 2.5 and absf(pos.z) > 2.5:
			_ajouter_roche(pos, hasard.randf_range(0.3, 0.8), roche_mat)

	var pacte_fait: bool = Partie.drapeaux.get("pacte_fait", false)
	var eq := Partie.equipe_active()
	var nom_h := Partie.nom_heros(str(eq[0])) if not eq.is_empty() else "petit"
	var plusieurs := eq.size() > 1
	var lignes_ysolde := PackedStringArray([
		("Vous voilà, tous les %d. Je vous ai vus grandir, et cette nuit les pierres vous ont appelés." % eq.size()) if plusieurs
			else "Te voilà, %s. Je te connais depuis toujours, et cette nuit les pierres ont prononcé ton nom." % nom_h,
		"J'ai vu une lueur au Cercle du Pacte, juste avant l'aube. Il ne s'était rien passé de tel depuis des siècles.",
		"Les éclaireurs de l'Empire ont été vus au nord. Ils cherchent les anciens cristaux, et le bois grise partout où ils passent.",
		"Le Cercle se dresse au nord-est, au pied de la racine maîtresse. Va : ta créature t'y attend.",
	])
	if pacte_fait:
		lignes_ysolde = PackedStringArray([
			"Les pierres du Cercle ont brillé cette nuit. Le pacte est scellé, alors.",
			"Prends soin de tes compagnons. Ils grandiront avec ce que tu leur apprendras.",
			"Le sentier au nord fait le tour de la racine jusqu'à la route marchande. Bonne chance.",
			"Et méfie-toi à l'ouest du bois : j'ai vu des traces de sanglier larges comme ma main. Il a la sève dans le sang, celui-là.",
		])
	if not pacte_fait:
		_ajouter_pnj("Ysolde, garde-forestière", lignes_ysolde, Vector3(3.0, 0.0, -3.0), Color(0.30, 0.45, 0.70), 0.0, "pnj_ysolde")
	else:
		# Après le pacte, Ysolde a un service à demander : compter les arbres morts du Cercle.
		_ajouter_pnj("Ysolde, garde-forestière", PackedStringArray(), Vector3(3.0, 0.0, -3.0), Color(0.30, 0.45, 0.70), 0.0, "pnj_ysolde",
			"E : parler", func():
				if Quetes.etat("arbres_ysolde") == "":
					await Quetes._dire(get_tree().get_first_node_in_group("boite_dialogue"), "Ysolde", Array(lignes_ysolde))
				elif Quetes.finie("arbres_ysolde"):
					# Ensuite, elle change avec nos choix : fière, inquiète ou effrayée (donnees/reactions.json).
					await _dire("Ysolde", _replique_palier(Donnees.valeur("reactions", "ysolde", [])))
					return
				await Quetes.parler(self, "arbres_ysolde", "Ysolde"))

	# Les cinq arbres morts autour du Cercle : le gris qui gagne (la quête d'Ysolde les fait compter).
	for p in [Vector3(11.5, 0.0, -14.5), Vector3(12.5, 0.0, -20.5), Vector3(9.5, 0.0, -25.0), Vector3(4.0, 0.0, -25.5), Vector3(11.0, 0.0, -9.5)]:
		# P-243 : chaque arbre lit son contour de tronc (collision) : on souffle entre deux (construction en marchant).
		if not await souffler():
			return
		_poser("arbre_mort", p, p.x * 0.7, {"hauteur": 4.2, "gris": 0.8}, true)

	# Une gravure des bâtisseurs, derrière le Cercle.
	_gravure("cercle", CERCLE + Vector3(-4.5, 0.0, -3.5), 0.4)

	# Le sureau : des buissons aux grappes noires, au bord du chemin (baies pour Pernelle).
	var n_sureau := 0
	for p in [Vector3(-5.5, 0.0, 6.0), Vector3(-13.0, 0.0, -4.0), Vector3(7.5, 0.0, 9.5), Vector3(-4.5, 0.0, -21.0)]:
		_sureau(p, "bois_sureau_%d" % n_sureau)
		n_sureau += 1

	# Le Cercle du Pacte : quatre pierres levées, une par Appelé. Celles des Appelés liés brillent.
	var lies := 0
	for id in Partie.equipe_active():
		if Partie.a_une_creature(str(id)):
			lies += 1
	for i in 4:
		var angle := TAU * i / 4.0 + PI / 4.0
		# Pierre levée : un vrai rocher étiré en menhir ; une gravure de sève s'allume si l'Appelé est lié.
		var menhir := _poser("rocher", CERCLE + Vector3(cos(angle) * 2.2, 0.0, sin(angle) * 2.2), -angle, {"hauteur": 1.1}, true)
		if menhir:
			(menhir.get_child(0) as Node3D).scale = Vector3(0.8, 1.8 + 0.25 * (i % 2), 0.8)
			if i < lies:
				var veine := MeshInstance3D.new()
				var tb := BoxMesh.new()
				tb.size = Vector3(0.08, 1.1, 0.08)
				tb.material = Silhouettes.lumineux(Color(0.62, 0.89, 0.88), 1.8)
				veine.mesh = tb
				var vers_centre := -Vector3(cos(angle), 0.0, sin(angle))
				veine.position = CERCLE + Vector3(cos(angle) * 2.2, 1.1, sin(angle) * 2.2) + vers_centre * 0.42
				add_child(veine)
			continue
		var pierre := MeshInstance3D.new()
		var boite := BoxMesh.new()
		boite.size = Vector3(0.6, 1.8 + 0.3 * (i % 2), 0.5)
		boite.material = roche_mat
		pierre.mesh = boite
		pierre.position = CERCLE + Vector3(cos(angle) * 2.2, boite.size.y / 2.0, sin(angle) * 2.2)
		pierre.rotation.y = -angle
		if i < lies:
			var gravure := StandardMaterial3D.new()
			gravure.albedo_color = Color(0.62, 0.89, 0.88)
			gravure.emission_enabled = true
			gravure.emission = Color(0.62, 0.89, 0.88)
			gravure.emission_energy_multiplier = 1.6
			boite.material = gravure
		add_child(pierre)
	_ajouter_bande(CERCLE + Vector3(0.0, 0.01, 0.0), Vector2(3.0, 3.0), Color(0.45, 0.42, 0.48) if not pacte_fait else Color(0.62, 0.52, 0.30))
	if pacte_fait:
		_ajouter_lieu("Cercle du Pacte", PackedStringArray([("%d pierre(s) brillent sur quatre. Le pacte est scellé. Les autres Appelés n'ont pas encore répondu…" % lies) if lies < 4 else "Les quatre pierres brillent. Le pacte des Appelés est scellé."]),
			CERCLE, "E : examiner", Callable(), 2.6)
	else:
		_ajouter_lieu("Cercle du Pacte", PackedStringArray([
			"Quatre pierres levées, une par Appelé. Au centre, la terre est nue et tiède.",
			"Quand les Appelés entrent dans le cercle, leurs pierres se mettent à luire…",
		]), CERCLE, "E : entrer dans le cercle", func():
			Partie.sauver(chemin_scene(), heros.global_position)
			get_tree().change_scene_to_file.call_deferred(PACTE), 2.6)

	_traces()
	_tresor()

	# Bêtes sauvages : on peut les apprivoiser en combat. Elles reviennent au prochain lancement.
	_ajouter_ennemi("foret_renard", Vector3(-9.0, 0.0, -9.0), "renard_sauvage")
	_ajouter_ennemi("foret_sangliers", Vector3(-11.0, 0.0, 9.0), "sangliers_sauvages")

	_ajouter_passage(Vector3(28.5, 1.0, 0.0), Vector3(2.0, 2.0, 4.0), HAMEAU, "depuis_bois", "Hameau de Souchebrune")
	_ajouter_passage(Vector3(0.0, 1.0, -28.5), Vector3(4.0, 2.0, 2.0), ROUTE, "depuis_foret", "Route marchande")
	_ajouter_passage(Vector3(0.0, 1.0, 28.5), Vector3(4.0, 2.0, 2.0), CLAIRIERE, "depuis_bois", "Clairière des cerfs")


## Un buisson de sureau : on y cueille une baie (une seule fois).
func _sureau(p: Vector3, id_lieu: String) -> void:
	# En fleurs tant qu'on peut y cueillir ; un buisson nu une fois cueilli (SUIVI P-76).
	# Son nom flottant : « Baie de sureau », puis « (pris) » (P-171).
	_nom_recoltable(id_lieu, "baie_sureau", p, 1.5)
	if Quetes.ramasse(id_lieu):
		_poser("buisson", p, p.z, {"teinte": [0.75, 0.85, 0.7], "hauteur": 1.1})
		return
	# é19 : le sureau Meshy porte ses grappes ; le buisson fleuri et ses sphères restent en repli.
	# P-242 : le buisson fleuri est toujours posé, et le sureau l'« habille » (Zone._modele_ajuste) quand son fichier
	# est là : le décor demande le même modèle avec ou sans Meshy (tests des récoltes et des modèles par étage).
	var fleuri := _poser("buisson_fleuri", p, p.z, {"teinte": [0.75, 0.85, 0.7], "hauteur": 1.1})
	var grappes := Node3D.new()
	grappes.position = p
	var habit := _modele_ajuste("sureau", self, p, p.z, Vector3(0.0, 1.6, 0.0))
	if habit:
		grappes.visible = false
		if fleuri:
			fleuri.visible = false
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.08, 0.16)
	mat.roughness = 0.3
	for k in 6:
		var b := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.06
		s.height = 0.12
		s.radial_segments = 8
		s.rings = 4
		s.material = mat
		b.mesh = s
		var a := TAU * k / 6.0
		b.position = Vector3(cos(a) * 0.42, 0.7 + (k % 3) * 0.12, sin(a) * 0.42)
		grappes.add_child(b)
	add_child(grappes)
	var ref := {}  # le lieu, retrouvé par la fonction après coup
	ref.lieu = _ajouter_lieu("Sureau", PackedStringArray(), p, "E : cueillir", func():
		await Quetes.ramasser(self, id_lieu, "baie_sureau", 1, "Une grappe de baies noires, bien mûres.")
		grappes.queue_free()
		if is_instance_valid(fleuri):
			fleuri.queue_free()
		if is_instance_valid(habit):
			habit.queue_free()
		_poser("buisson", p, p.z, {"teinte": [0.75, 0.85, 0.7], "hauteur": 1.1})
		ref.lieu.queue_free(), 0.0)


# --- Les traces du sanglier des chênaies ---

## Une seule trace à la fois : on l'examine, la suivante apparaît plus loin. Au bout, la tanière.
func _traces() -> void:
	_taniere()
	_trace_suivante()


func _trace_suivante() -> void:
	var n := int(Partie.drapeaux.get("traces_bois", 0))
	if n >= TRACES.size():
		_elite("bois_eveille", TANIERE + Vector3(2.5, 0.0, 2.5), "eveille_bois",
			{"defense_chene": 1, "baume": 2, "eclats": 60})
		return
	var p: Vector3 = TRACES[n]
	var vers: Vector3 = (TRACES[n + 1] if n + 1 < TRACES.size() else TANIERE) - p
	var marques := _empreintes(p, vers.normalized())
	var ref := {}
	ref.lieu = _lieu_discret("Traces", PackedStringArray(), p, "E : examiner", func():
		await _dire("Traces", TEXTES_TRACES[n])
		Partie.drapeaux["traces_bois"] = n + 1
		marques.queue_free()
		ref.lieu.queue_free()
		_trace_suivante(), 1.8)


## Des empreintes de sabot fendu, en file, dans la direction donnée.
func _empreintes(p: Vector3, dir: Vector3) -> Node3D:
	var n := Node3D.new()
	var mat := _materiau(Color(0.20, 0.15, 0.11), false)
	var cote := dir.cross(Vector3.UP)
	for k in 5:
		for s in [-1.0, 1.0]:
			var m := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.14
			c.bottom_radius = 0.14
			c.height = 0.02
			c.radial_segments = 8
			c.material = mat
			m.mesh = c
			m.scale = Vector3(1.0, 1.0, 1.7)
			m.position = p + dir * (k * 0.7 - 1.4) + cote * s * (0.07 + 0.18 * (k % 2)) + Vector3(0.0, 0.02, 0.0)
			m.rotation.y = atan2(dir.x, dir.z)
			n.add_child(m)
	add_child(n)
	return n


## La tanière : des rochers moussus autour d'un creux sombre, au fond du bois.
func _taniere() -> void:
	_poser("rocher", TANIERE + Vector3(-1.6, 0.0, 0.0), 0.3, {"hauteur": 1.6}, true)
	_poser("rocher", TANIERE + Vector3(1.4, 0.0, -0.8), 1.9, {"hauteur": 1.9}, true)
	_poser("rocher", TANIERE + Vector3(0.0, 0.0, -1.8), 0.9, {"hauteur": 1.4}, true)
	var creux := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = 0.9
	d.bottom_radius = 0.9
	d.height = 0.02
	d.material = _materiau(Color(0.10, 0.08, 0.07), false)
	creux.mesh = d
	creux.position = TANIERE + Vector3(0.0, 0.03, -0.6)
	add_child(creux)
	_poser("champignons", TANIERE + Vector3(1.8, 0.0, 0.9), 0.4)


# --- Le trésor des bâtisseurs (indices sur trois gravures) ---

func _tresor() -> void:
	# Les deux pierres jumelles, toujours là ; ce qui dort entre elles, une seule fois.
	_poser("rocher", TRESOR + Vector3(-1.1, 0.0, 0.0), 0.2, {"hauteur": 1.7}, true)
	_poser("rocher", TRESOR + Vector3(1.1, 0.0, 0.0), 0.2, {"hauteur": 1.7}, true)
	if Partie.drapeaux.get("tresor_batisseurs", false):
		return
	var ref := {}
	ref.lieu = _lieu_discret("Terre meuble", PackedStringArray(), TRESOR, "E : creuser", func():
		Partie.drapeaux["tresor_batisseurs"] = true
		Partie.ajouter_objet("eclat_batisseur", 1)
		Partie.ajouter_argent(150)
		Journal.info("Trésor des bâtisseurs trouvé.")
		await _dire("Entre les pierres jumelles", [
			"La terre est plus souple ici, comme si on l'avait remuée il y a très longtemps et que rien n'avait voulu y repousser.",
			"Sous une dalle gravée : une petite boîte de pierre. Dedans, un cristal taillé qui bat doucement, et des éclats anciens.",
			"Reçu : Éclat des bâtisseurs × 1, 150 Éclats.",
		])
		ref.lieu.queue_free(), 1.3)

