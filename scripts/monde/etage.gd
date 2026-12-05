extends "res://scripts/monde/zone_base.gd"
## Un étage de la tour d'un seul tenant : une seule carte, sans écran de chargement.
##
## Les zones (hameau, bois, route, poste…) sont des « tronçons » posés côte à côte
## (donnees/etages.json). Pendant que le héros marche, les tronçons proches sont chargés
## en arrière-plan (ResourceLoader.load_threaded_request) et les lointains sont retirés.
## L'étage porte ce qui dure : héros, caméra, ambiance, dialogues, sauvegarde automatique.
## La sauvegarde garde la scène de l'étage et la position dans son monde.

const CharteUI := preload("res://scripts/systeme/charte.gd")
const Sol := preload("res://scripts/monde/sol.gd")
const Racines := preload("res://scripts/monde/racines.gd")
const Voute := preload("res://scripts/monde/voute.gd")
const Eau := preload("res://scripts/monde/eau.gd")
## Hauteur du tronc de la racine maîtresse (plus haute sous une voûte : il monte dans l'oculus).
var _hauteur_tronc := 90.0
## Voûte de l'étage (etages.json › « voute »), son centre et le rayon de la paroi : les puits de lumière en partent.
var _voute: Dictionary = {}
var _centre_voute := Vector3.ZERO
var _rayon_paroi := 0.0

## Un tronçon est chargé quand le héros est à moins de CHARGE mètres de son bord,
## et retiré au-delà de DECHARGE (l'écart évite de charger et retirer en boucle).
const CHARGE := 32.0
const DECHARGE := 52.0

signal troncon_change(id: String, nom: String)
## Correction P-161 : un tronçon bâti sur plusieurs images est fini (il apparaît et compte pour le jeu).
signal troncon_pret(noeud: Node)

@export var id_etage := "etage_1"

var _troncons: Array = []
## id -> nœud du tronçon chargé
var _charges := {}
## id -> chemin de la scène en cours de chargement
var _en_cours := {}
## Correction P-161 : id -> nœud du tronçon en construction sur plusieurs images (caché, sans jeu). Il ne passe
## dans _charges (minimap, combats, retraits) qu'une fois fini.
var _chantiers := {}
## À cette distance (m), un tronçon encore en construction finit d'un coup.
const PRESSE := 12.0
var troncon_actuel := ""
var _bandeau: Label
var _bandeau_anim: Tween


func _ready() -> void:
	_demarre = true
	Outils.installer(get_tree())
	Partie.charger()
	_creer_controles()
	_creer_ambiance()
	add_child(BoiteDialogue.new())
	# M-2 (P-224) : le décor des autres étages quitte la mémoire ; seul celui de cet étage se préchauffe.
	var retires := Modeles.vider_hors_etage(id_etage)
	Modeles.prechauffer(id_etage)
	Personnages.prechauffer()
	var t0 := Time.get_ticks_usec()
	Modeles.terminer()
	Personnages.terminer()
	Journal.info("Mesure : modèles prêts en %.0f ms au début de l'étage (%d à préchauffer, %d fichiers retirés du cache)." % [(Time.get_ticks_usec() - t0) / 1000.0, Modeles.noms_a_prechauffer(id_etage).size(), retires])
	_creer_tour()
	_troncons = Etages.troncons(id_etage)
	if _troncons.is_empty():
		push_error("Étage sans tronçon : " + id_etage)
		return
	heros = _creer_heros()
	heros.global_position = _position_depart()
	heros.regarder_vers(_sens_depart)
	_creer_camera(heros)
	_creer_minimap()
	_creer_bandeau()
	_actualiser()
	_carte_etage()
	var minuterie := Timer.new()
	minuterie.wait_time = 0.25
	minuterie.autostart = true
	minuterie.timeout.connect(_actualiser)
	add_child(minuterie)
	_creer_sauvegarde_auto()


## Mesure : chaque image trop longue (à-coup visible) est notée dans le journal.
func _process(delta: float) -> void:
	if delta > 0.045 and Engine.get_process_frames() > 30:
		Journal.info("Image lente : %.0f ms (tronçon %s, %d en chargement)." % [delta * 1000.0, troncon_actuel, _en_cours.size()])


## Retour d'un combat : l'étage avait été mis de côté (voir Partie.lancer_combat), il reprend
## là où il était. Les vaincus quittent la carte ; une zone dont le décor en dépend est rebâtie.
func reprendre_apres_combat() -> void:
	if heros == null:
		return
	if Partie.arrivee != "":
		heros.global_position = _position_depart()
		heros.regarder_vers(_sens_depart)
	elif Partie.a_une_position:
		heros.global_position = Partie.position + Vector3(0.0, 0.3, 0.0)
	heros.velocity = Vector3.ZERO
	heros.bloque = false
	Partie.repit_jusqu = Time.get_ticks_msec() + Partie.REPIT_MS
	if heros.camera:
		heros.camera.make_current()
	for id in _charges.keys():
		var z = _charges[id]
		if Partie.combat_ennemi in z.rebatir_apres:
			recharger_troncon(id)
		else:
			z.retirer_vaincus()
	_actualiser()
	_musique_lieu()


func chemin_scene() -> String:
	return scene_file_path


## Sens du regard à l'arrivée par un passage (SUIVI P-73), calculé par _position_depart.
var _sens_depart := Vector3.ZERO


func _position_depart() -> Vector3:
	_sens_depart = Vector3.ZERO
	var a := Partie.arrivee
	Partie.arrivee = ""
	if a != "":
		# « troncon/point » (ex. hameau/depart), ou un point du premier tronçon.
		var parties := a.split("/")
		var id_t: String = parties[0] if parties.size() > 1 else str(_troncons[0].id)
		var point: String = parties[parties.size() - 1]
		var n := _charger_maintenant(id_t)
		if n and n.points_arrivee.has(point):
			_sens_depart = n.sens_arrivee(n.points_arrivee[point])
			return n.position + n.points_arrivee[point]
	if Partie.zone == scene_file_path and Partie.a_une_position:
		var t := Etages.troncon_a(id_etage, Partie.position)
		if not t.is_empty():
			_charger_maintenant(t.id)
			return Partie.position + Vector3(0.0, 0.3, 0.0)
	var premier := _charger_maintenant(str(_troncons[0].id))
	return premier.position + premier.points_arrivee.get("depart", Vector3(0.0, 1.0, 0.0))


# --- La tour : la racine maîtresse au centre, la paroi tout autour ---

## Ce qui ne bouge jamais dans l'étage : le cœur (racine maîtresse, avec la Montée dedans),
## le sol entre les zones et la paroi de la tour, visible au loin, veinée de cristal.
func _creer_tour() -> void:
	var c := Etages.coeur(id_etage)
	var rayon_paroi := float(Etages.etage(id_etage).get("paroi", 0.0))
	if rayon_paroi > 0.0:
		var centre: Vector3 = c.pos if not c.is_empty() else Vector3.ZERO
		# Sol de l'étage, sous les zones et leurs lisières.
		var sol := MeshInstance3D.new()
		var disque := CylinderMesh.new()
		disque.top_radius = rayon_paroi + 4.0
		disque.bottom_radius = rayon_paroi + 4.0
		disque.height = 0.1
		disque.radial_segments = 64
		# Un seul sol pour tout l'étage : les couleurs des zones s'y fondent, sans jointure.
		var zones: Array = []
		for t in Etages.troncons(id_etage):
			zones.append({"centre": Vector2(t.origine.x, t.origine.z), "demi": t.taille / 2.0,
				"couleur": t.sol, "feuilles": t.feuilles})
		disque.material = Sol.materiau_sol(zones, Color(0.30, 0.38, 0.25), Etages.etage(id_etage).get("grain", {}))
		Sol.varier(disque.material, id_etage)
		# Un tronçon sculpté (relief.gd) a son propre sol : le disque plat s'efface sous lui.
		var carres: Array = []
		for t in Etages.troncons(id_etage):
			if not Relief.donnees_de(str(t.scene).get_file().get_basename()).is_empty():
				carres.append({"centre": Vector2(t.origine.x, t.origine.z), "demi": t.taille / 2.0})
		# 30 cm de moins sur les côtés libres (le sol plat passe sous le bord du relief), rien entre deux reliefs.
		Sol.trouer(disque.material, Sol.trous_reliefs(carres))
		sol.mesh = disque
		sol.position = centre + Vector3(0.0, -0.052, 0.0)
		add_child(sol)
		# La paroi : un grand cylindre de pierre vu de l'intérieur.
		var paroi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = rayon_paroi
		cyl.bottom_radius = rayon_paroi
		cyl.height = 90.0
		cyl.radial_segments = 72
		cyl.cap_top = false
		cyl.cap_bottom = false
		cyl.flip_faces = true
		# Pierre plus sombre que la voûte : en caméra basse, la paroi se détache de l'horizon clair.
		# Paroi en vraie roche à deux échelles, plus sombre et moussue en bas (é18 b, T-3) quand l'étage le demande.
		var falaise := _materiau_falaise(centre.y)
		cyl.material = falaise if falaise else _materiau_paroi()
		paroi.mesh = cyl
		paroi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		paroi.position = centre + Vector3(0.0, 45.0, 0.0)
		add_child(paroi)
		# On ne passe pas la paroi : un anneau de blocs invisibles, juste derrière.
		var mur := StaticBody3D.new()
		mur.position = centre
		for i in 72:
			var a := TAU * i / 72.0
			var col := CollisionShape3D.new()
			var bloc := BoxShape3D.new()
			bloc.size = Vector3(TAU * rayon_paroi / 72.0 + 0.6, 12.0, 2.0)
			col.shape = bloc
			col.position = Vector3(cos(a), 0.0, sin(a)) * (rayon_paroi - 0.5) + Vector3(0.0, 6.0, 0.0)
			col.rotation.y = -a + PI / 2.0
			mur.add_child(col)
		add_child(mur)
		# Veines de cristal et contreforts sur la paroi.
		# Sans lueur et dans la roche (P-39 puis P-40) : même faible, l'émission et leurs 30 cm en avant
		# de la paroi les faisaient lire comme des traits cyan de pluie. Ce sont des strates de la même
		# pierre, un peu plus froides, enfoncées dans la paroi.
		var veine := _materiau_paroi() as StandardMaterial3D
		veine.albedo_color = Color(0.30, 0.37, 0.39) * (2.0 if veine.detail_enabled else 1.0)
		# Contreforts : la même roche en strates que la paroi, un peu plus sombre.
		var pierre: Material = _materiau_falaise(centre.y, 0.85)
		if pierre == null:
			pierre = _materiau_paroi(0.85)
		for i in 24:
			var a := TAU * i / 24.0
			var dir := Vector3(cos(a), 0.0, sin(a))
			var contrefort := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(5.0, 90.0, 3.0)
			b.material = pierre
			contrefort.mesh = b
			contrefort.position = centre + dir * (rayon_paroi - 1.2) + Vector3(0.0, 45.0, 0.0)
			contrefort.rotation.y = -a + PI / 2.0
			# Pas d'ombre : la lumière vient de la voûte, et leurs ombres de 90 m barraient le sol en grands rectangles.
			contrefort.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(contrefort)
			var v := MeshInstance3D.new()
			var bv := BoxMesh.new()
			bv.size = Vector3(0.5, 30.0 + (i % 3) * 14.0, 0.3)
			bv.material = veine
			v.mesh = bv
			var a2 := a + TAU / 48.0
			v.position = centre + Vector3(cos(a2), 0.0, sin(a2)) * (rayon_paroi - 0.08) + Vector3(0.0, bv.size.y / 2.0 + 4.0, 0.0)
			v.rotation.y = -a2 + PI / 2.0
			v.rotation.z = (i % 5 - 2) * 0.08
			# P-28 : la paroi ne projette pas d'ombre, mais ces veines (30 à 58 m de haut) si : chacune jetait une
			# longue bande d'ombre en diagonale sur le sol, sans objet visible (clairière de l'étage 1, Pompes de l'étage 6).
			v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(v)
		_relief(centre, rayon_paroi)
		# La voûte de roche au-dessus de l'étage (etages.json › « voute »), avec son oculus de cristal.
		var voute = Etages.etage(id_etage).get("voute", null)
		if voute is Dictionary:
			Voute.construire(self, centre, rayon_paroi, voute, _materiau_paroi(0.8))
			_voute = voute
			_centre_voute = centre
			_rayon_paroi = rayon_paroi
			# Le tronc de la racine maîtresse monte jusque dans l'oculus (sinon il s'arrête en l'air).
			_hauteur_tronc = maxf(_hauteur_tronc, float(voute.get("hauteur_sommet", Voute.DEFAUTS.hauteur_sommet)) + 8.0)
	_reperes(c)
	if not c.is_empty():
		match str(c.get("type", "racine")):
			"cascade":
				_cascade_maitresse(c.pos, c.rayon)
			"fracture":
				_fracture_maitresse(c.pos, c.rayon)
			"fournaise":
				_fournaise_maitresse(c.pos, c.rayon)
			"tourbillon":
				_tourbillon_maitre(c.pos, c.rayon)
			"orage":
				_orage_maitre(c.pos, c.rayon)
			"faite":
				_faite_maitre(c.pos, c.rayon)
			"aucun":
				pass
			_:
				_racine_maitresse(c.pos, c.rayon)


## La racine maîtresse : un tronc colossal qui monte jusqu'au plafond de l'étage.
## La Montée est à l'intérieur ; sa porte est posée par le Poste impérial.
func _racine_maitresse(pos: Vector3, rayon: float) -> void:
	var corps := StaticBody3D.new()
	corps.name = "RacineMaitresse"
	corps.position = pos
	# Écorce texturée (sillons), répétée autour du tronc et sur sa hauteur (T-4) : un carreau fait 4 m de large et
	# 8 m de haut (étirée dans le sens du tronc), au lieu de 9 m sur 7 qui en faisaient de gros galets clairs ; à 3 m
	# sur 5, les sillons se fondaient dans la brume dès la caméra du jeu (essai sur le PC du 04/12).
	var ecorce := Racines.materiau_ecorce(Vector2(roundf(TAU * rayon / 4.0), maxf(1.0, roundf(_hauteur_tronc / 8.0))))
	# Pas de contour : la caméra peut passer dans le tronc (héros au nord), et la coque
	# de contour se verrait alors de l'intérieur.
	var tronc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = rayon * 0.8
	cyl.bottom_radius = rayon
	cyl.height = _hauteur_tronc
	cyl.radial_segments = 40
	cyl.material = ecorce
	tronc.mesh = cyl
	tronc.position.y = _hauteur_tronc / 2.0
	# Sous le plafond de cristal, la lumière vient de partout : le tronc ne noie pas la zone d'ombre.
	tronc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	corps.add_child(tronc)
	# Les racines, noueuses et moussues, qui plongent dans le sol tout autour
	# (décalées pour laisser la porte de la Montée, côté Poste, entre deux racines).
	corps.add_child(Racines.construire(rayon))
	# Mousse et cristal : le cœur de l'étage vit encore.
	var mousse := ShaderMaterial.new()
	mousse.shader = SHADER_TOON
	mousse.set_shader_parameter("couleur", Color(0.26, 0.40, 0.22))
	# 03/12 : une seule boule de 4,4 m, à 0,9 × rayon, sortait de 2 m du tronc ; dans la brume elle se lisait
	# comme une forme verte qui flotte devant lui. Chaque plaque de mousse est maintenant une grappe de petites
	# bosses aplaties, enfoncées dans l'écorce (le tronc s'affine vers le haut : on suit sa surface).
	var h_m := RandomNumberGenerator.new()
	h_m.seed = 4417
	for i in 7:
		var a := TAU * i / 7.0
		var y_m := 16.0 + (i % 3) * 7.0
		for k in 5:
			var a_k := a + h_m.randf_range(-0.07, 0.07)
			var y_k := y_m + h_m.randf_range(-1.6, 1.6)
			var r_tronc := rayon * (1.0 - 0.2 * y_k / _hauteur_tronc)
			var m := MeshInstance3D.new()
			var s := SphereMesh.new()
			s.radius = h_m.randf_range(0.7, 1.2)
			s.height = s.radius * 2.0
			s.radial_segments = 12
			s.rings = 6
			s.material = mousse
			m.mesh = s
			m.position = Vector3(cos(a_k), 0.0, sin(a_k)) * (r_tronc - s.radius * 0.35) + Vector3(0.0, y_k, 0.0)
			m.rotation.y = -a_k
			m.scale = Vector3(0.5, 1.3, 1.1)
			# Pas d'ombre : perchées à 16-30 m, elles jetaient de grosses ombres ovales sur les chemins
			# loin du tronc, sans objet visible au-dessus (P-39).
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			corps.add_child(m)
	var col := CollisionShape3D.new()
	var forme := CylinderShape3D.new()
	forme.radius = rayon + 0.6
	forme.height = 20.0
	col.shape = forme
	col.position.y = 10.0
	corps.add_child(col)
	corps.add_to_group("estompable")
	corps.set_meta("rayon_estompe", rayon)
	corps.set_meta("hauteur_estompe", 90.0)
	add_child(corps)


## Le cœur des Bassins : une colonne d'eau qui tombe du plafond dans un puits sans fond,
## cerclé de pierres des bâtisseurs et de cristaux.
func _cascade_maitresse(pos: Vector3, rayon: float) -> void:
	var corps := StaticBody3D.new()
	corps.name = "PuitsDesBassins"
	corps.position = pos
	add_child(corps)
	# Margelle : un anneau de blocs de pierre.
	var pierre := _materiau(Color(0.38, 0.40, 0.41), false)
	for i in 28:
		var a := TAU * i / 28.0
		var bloc := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(2.9, 1.0 + (i % 3) * 0.15, 1.4)
		b.material = pierre
		bloc.mesh = b
		bloc.position = Vector3(cos(a), 0.0, sin(a)) * rayon + Vector3(0.0, 0.5, 0.0)
		bloc.rotation.y = -a + PI / 2.0
		corps.add_child(bloc)
	# L'eau du puits, sombre, et la colonne qui tombe du plafond.
	var eau := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = rayon - 0.6
	d.bottom_radius = rayon - 0.6
	d.height = 0.05
	d.radial_segments = 48
	d.material = Eau.materiau(Color(0.10, 0.30, 0.42, 0.92), Color(0.02, 0.08, 0.14))
	eau.mesh = d
	eau.position.y = 0.3
	corps.add_child(eau)
	var colonne := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = rayon * 0.45
	cyl.bottom_radius = rayon * 0.55
	cyl.height = 90.0
	cyl.radial_segments = 32
	cyl.cap_top = false
	cyl.cap_bottom = false
	var mc := StandardMaterial3D.new()
	mc.albedo_color = Color(0.72, 0.90, 0.97, 0.45)
	mc.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mc.emission_enabled = true
	mc.emission = Color(0.50, 0.78, 0.90)
	mc.emission_energy_multiplier = 0.45
	mc.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cyl.material = mc
	colonne.mesh = cyl
	colonne.position.y = 45.0
	colonne.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	corps.add_child(colonne)
	# Cristaux à demi noyés autour de la margelle.
	var cristal := StandardMaterial3D.new()
	cristal.albedo_color = Color(0.62, 0.89, 0.88)
	cristal.emission_enabled = true
	cristal.emission = Color(0.62, 0.89, 0.88)
	cristal.emission_energy_multiplier = 1.4
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		var k := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.9, 2.4 + (i % 2) * 1.2, 0.9)
		pm.material = cristal
		k.mesh = pm
		k.position = Vector3(cos(a), 0.0, sin(a)) * (rayon + 1.4) + Vector3(0.0, 1.2, 0.0)
		k.rotation.z = (i % 3 - 1) * 0.25
		corps.add_child(k)
	var col := CollisionShape3D.new()
	var forme := CylinderShape3D.new()
	forme.radius = rayon + 0.7
	forme.height = 6.0
	col.shape = forme
	col.position.y = 3.0
	corps.add_child(col)


## Le cœur de la Fracture : un gouffre fendu jusqu'au fond de la tour, d'où monte une colonne
## de cristal veinée de lumière ambrée. Les mines de l'Empire mordent dedans.
func _fracture_maitresse(pos: Vector3, rayon: float) -> void:
	var corps := StaticBody3D.new()
	corps.name = "FractureMaitresse"
	corps.position = pos
	add_child(corps)
	var roche := _materiau(Color(0.30, 0.26, 0.23), false)
	for i in 30:
		var a := TAU * i / 30.0
		var bloc := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(2.6, 0.8 + (i % 4) * 0.35, 1.6)
		b.material = roche
		bloc.mesh = b
		bloc.position = Vector3(cos(a), 0.0, sin(a)) * rayon + Vector3(0.0, b.size.y / 2.0, 0.0)
		bloc.rotation = Vector3(0.0, -a + PI / 2.0, (i % 3 - 1) * 0.12)
		corps.add_child(bloc)
	# Le vide : noir, avec une lueur de braise tout au fond.
	var trou := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = rayon - 0.4
	d.bottom_radius = rayon - 0.4
	d.height = 0.05
	d.radial_segments = 48
	var noir := StandardMaterial3D.new()
	noir.albedo_color = Color(0.02, 0.015, 0.01)
	noir.emission_enabled = true
	noir.emission = Color(0.85, 0.45, 0.20)
	noir.emission_energy_multiplier = 0.18
	d.material = noir
	trou.mesh = d
	trou.position.y = 0.05
	corps.add_child(trou)
	# La colonne de cristal qui monte jusqu'au plafond, fendue et entamée par les mines.
	var cristal := StandardMaterial3D.new()
	cristal.albedo_color = Color(0.78, 0.66, 0.48, 0.85)
	cristal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cristal.emission_enabled = true
	cristal.emission = Color(0.95, 0.72, 0.42)
	cristal.emission_energy_multiplier = 0.6
	for k in 3:
		var col := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = rayon * (0.22 - k * 0.04)
		cyl.bottom_radius = rayon * (0.30 - k * 0.05)
		cyl.height = 90.0
		cyl.radial_segments = 6
		cyl.material = cristal
		col.mesh = cyl
		col.position = Vector3(cos(k * 2.1), 0.0, sin(k * 2.1)) * rayon * 0.18 * k + Vector3(0.0, 45.0, 0.0)
		col.rotation.z = (k - 1) * 0.03
		col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		corps.add_child(col)
	var lumiere := OmniLight3D.new()
	lumiere.light_color = Color(0.95, 0.70, 0.40)
	lumiere.light_energy = 2.0
	lumiere.omni_range = rayon * 2.2
	lumiere.position.y = 4.0
	corps.add_child(lumiere)
	var forme := CylinderShape3D.new()
	forme.radius = rayon + 0.6
	forme.height = 6.0
	var cs := CollisionShape3D.new()
	cs.shape = forme
	cs.position.y = 3.0
	corps.add_child(cs)


## Le cœur des Fournaises : un lac de lave cerclé de basalte, d'où monte une colonne de fumée
## traversée d'étincelles. Toute la chaleur de l'étage vient de là.
func _fournaise_maitresse(pos: Vector3, rayon: float) -> void:
	var corps := StaticBody3D.new()
	corps.name = "FournaiseMaitresse"
	corps.position = pos
	add_child(corps)
	var basalte := _materiau(Color(0.18, 0.16, 0.15), false)
	for i in 30:
		var a := TAU * i / 30.0
		var bloc := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(2.6, 0.9 + (i % 3) * 0.3, 1.5)
		b.material = basalte
		bloc.mesh = b
		bloc.position = Vector3(cos(a), 0.0, sin(a)) * rayon + Vector3(0.0, b.size.y / 2.0, 0.0)
		bloc.rotation.y = -a + PI / 2.0
		corps.add_child(bloc)
	var lave := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = rayon - 0.4
	d.bottom_radius = rayon - 0.4
	d.height = 0.05
	d.radial_segments = 48
	var ml := StandardMaterial3D.new()
	ml.albedo_color = Color(1.0, 0.42, 0.12)
	ml.emission_enabled = true
	ml.emission = Color(1.0, 0.38, 0.08)
	ml.emission_energy_multiplier = 1.6
	d.material = ml
	lave.mesh = d
	lave.position.y = 0.2
	lave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	corps.add_child(lave)
	var fumee := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = rayon * 0.9
	cyl.bottom_radius = rayon * 0.4
	cyl.height = 90.0
	cyl.radial_segments = 24
	cyl.cap_top = false
	cyl.cap_bottom = false
	var mf := StandardMaterial3D.new()
	mf.albedo_color = Color(0.20, 0.15, 0.13, 0.45)
	mf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mf.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cyl.material = mf
	fumee.mesh = cyl
	fumee.position.y = 45.0
	fumee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	corps.add_child(fumee)
	var etincelles := CPUParticles3D.new()
	etincelles.amount = 60
	etincelles.lifetime = 4.0
	etincelles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	etincelles.emission_sphere_radius = rayon * 0.6
	etincelles.direction = Vector3.UP
	etincelles.spread = 15.0
	etincelles.gravity = Vector3(0.0, 2.0, 0.0)
	etincelles.initial_velocity_min = 2.0
	etincelles.initial_velocity_max = 5.0
	var pm := SphereMesh.new()
	pm.radius = 0.06
	pm.height = 0.12
	var me := StandardMaterial3D.new()
	me.albedo_color = Color(1.0, 0.7, 0.3)
	me.emission_enabled = true
	me.emission = Color(1.0, 0.6, 0.2)
	me.emission_energy_multiplier = 3.0
	pm.material = me
	etincelles.mesh = pm
	etincelles.position.y = 1.0
	corps.add_child(etincelles)
	var lumiere := OmniLight3D.new()
	lumiere.light_color = Color(1.0, 0.55, 0.25)
	lumiere.light_energy = 2.6
	lumiere.omni_range = rayon * 2.4
	lumiere.position.y = 3.0
	corps.add_child(lumiere)
	var forme := CylinderShape3D.new()
	forme.radius = rayon + 0.6
	forme.height = 6.0
	var cs := CollisionShape3D.new()
	cs.shape = forme
	cs.position.y = 3.0
	corps.add_child(cs)


## Le cœur des Hauts-Vents : un puits de nuages, et un cyclone d'anneaux pâles qui tourne
## jusqu'au plafond. On sent son souffle dans tout l'étage.
func _tourbillon_maitre(pos: Vector3, rayon: float) -> void:
	var corps := StaticBody3D.new()
	corps.name = "TourbillonMaitre"
	corps.position = pos
	add_child(corps)
	var pierre := _materiau(Color(0.70, 0.72, 0.74), false)
	for i in 24:
		var a := TAU * i / 24.0
		var bloc := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(3.0, 0.6 + (i % 3) * 0.2, 1.2)
		b.material = pierre
		bloc.mesh = b
		bloc.position = Vector3(cos(a), 0.0, sin(a)) * rayon + Vector3(0.0, b.size.y / 2.0, 0.0)
		bloc.rotation.y = -a + PI / 2.0
		corps.add_child(bloc)
	var nuages := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = rayon - 0.4
	d.bottom_radius = rayon - 0.4
	d.height = 0.05
	d.radial_segments = 48
	var mn := StandardMaterial3D.new()
	mn.albedo_color = Color(0.92, 0.95, 1.0)
	mn.emission_enabled = true
	mn.emission = Color(0.80, 0.86, 0.95)
	mn.emission_energy_multiplier = 0.5
	d.material = mn
	nuages.mesh = d
	nuages.position.y = 0.1
	corps.add_child(nuages)
	var pivot := Node3D.new()
	corps.add_child(pivot)
	var mv := StandardMaterial3D.new()
	mv.albedo_color = Color(0.95, 0.97, 1.0, 0.28)
	mv.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mv.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mv.cull_mode = BaseMaterial3D.CULL_DISABLED
	for k in 12:
		var anneau := MeshInstance3D.new()
		var t := TorusMesh.new()
		var r := rayon * (0.35 + 0.05 * k)
		t.inner_radius = r - 0.6
		t.outer_radius = r
		t.material = mv
		anneau.mesh = t
		anneau.position = Vector3(sin(k * 1.3) * 0.8, 3.0 + k * 7.0, cos(k * 1.3) * 0.8)
		anneau.rotation = Vector3(0.12 * sin(k), 0.0, 0.12 * cos(k))
		anneau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(anneau)
	var tw := create_tween().set_loops()
	tw.tween_property(pivot, "rotation:y", TAU, 6.0).from(0.0)
	var forme := CylinderShape3D.new()
	forme.radius = rayon + 0.6
	forme.height = 6.0
	var cs := CollisionShape3D.new()
	cs.shape = forme
	cs.position.y = 3.0
	corps.add_child(cs)


## Le cœur du Ciel captif : la sphère d'orage du cœur de la tour, prise dans un pylône de cuivre,
## saignée par les tuyaux des pompes impériales. Sa lumière tremble comme un pouls.
func _orage_maitre(pos: Vector3, rayon: float) -> void:
	var corps := StaticBody3D.new()
	corps.name = "OrageMaitre"
	corps.position = pos
	add_child(corps)
	var cuivre := _materiau(Color(0.62, 0.40, 0.24), false)
	var fer := _materiau(Color(0.24, 0.24, 0.28), false)
	for i in 28:
		var a := TAU * i / 28.0
		var bloc := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(2.8, 0.7, 1.2)
		b.material = fer
		bloc.mesh = b
		bloc.position = Vector3(cos(a), 0.0, sin(a)) * rayon + Vector3(0.0, 0.35, 0.0)
		bloc.rotation.y = -a + PI / 2.0
		corps.add_child(bloc)
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4.0
		var pied := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.35
		c.bottom_radius = 0.6
		c.height = 22.0
		c.material = cuivre
		pied.mesh = c
		pied.position = Vector3(cos(a), 0.0, sin(a)) * rayon * 0.55 + Vector3(0.0, 11.0, 0.0)
		pied.rotation = Vector3(sin(a) * 0.22, 0.0, -cos(a) * 0.22)
		corps.add_child(pied)
	var sphere := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = rayon * 0.32
	s.height = rayon * 0.64
	var ms := StandardMaterial3D.new()
	ms.albedo_color = Color(0.70, 0.62, 1.0)
	ms.emission_enabled = true
	ms.emission = Color(0.62, 0.55, 1.0)
	ms.emission_energy_multiplier = 2.2
	s.material = ms
	sphere.mesh = s
	sphere.position.y = 16.0
	sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	corps.add_child(sphere)
	# Les tuyaux de l'Empire, qui partent de la sphère vers les quatre coins.
	for i in 6:
		var a := TAU * i / 6.0
		var tuyau := MeshInstance3D.new()
		var t := CylinderMesh.new()
		t.top_radius = 0.4
		t.bottom_radius = 0.4
		t.height = rayon * 1.3
		t.material = fer
		tuyau.mesh = t
		tuyau.position = Vector3(cos(a), 0.0, sin(a)) * rayon * 0.55 + Vector3(0.0, 9.0, 0.0)
		tuyau.rotation = Vector3(0.0, -a, PI / 2.0 - 0.6)
		corps.add_child(tuyau)
	var lumiere := OmniLight3D.new()
	lumiere.light_color = Color(0.70, 0.65, 1.0)
	lumiere.light_energy = 2.5
	lumiere.omni_range = rayon * 2.6
	lumiere.position.y = 14.0
	corps.add_child(lumiere)
	var tw := create_tween().set_loops()
	tw.tween_property(lumiere, "light_energy", 0.6, 0.12)
	tw.tween_property(lumiere, "light_energy", 3.2, 0.08)
	tw.tween_property(lumiere, "light_energy", 2.0, 1.6)
	var forme := CylinderShape3D.new()
	forme.radius = rayon + 0.6
	forme.height = 6.0
	var cs := CollisionShape3D.new()
	cs.shape = forme
	cs.position.y = 3.0
	corps.add_child(cs)


## Emmène le héros à un point d'un autre tronçon du même étage (barque, passage secret), en fondu.
func teleporter(id_t: String, point: String) -> void:
	if heros == null:
		return
	heros.bloque = true
	var calque := CanvasLayer.new()
	calque.layer = 60
	add_child(calque)
	var voile := ColorRect.new()
	voile.color = Color(0.02, 0.04, 0.06, 0.0)
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	calque.add_child(voile)
	var t := create_tween()
	t.tween_property(voile, "color:a", 1.0, 0.6)
	await t.finished
	var n := _charger_maintenant(id_t)
	if n:
		var pt: Vector3 = n.points_arrivee.get(point, n.points_arrivee.get("depart", Vector3(0.0, 1.0, 0.0)))
		heros.global_position = n.position + pt
		heros.regarder_vers(n.sens_arrivee(pt))
		heros.velocity = Vector3.ZERO
	_actualiser()
	await get_tree().create_timer(0.3).timeout
	var t2 := create_tween()
	t2.tween_property(voile, "color:a", 0.0, 0.6)
	await t2.finished
	calque.queue_free()
	heros.bloque = false


# --- Chargement au fur et à mesure ---

func _actualiser() -> void:
	if heros == null:
		return
	var p := heros.global_position
	for t in _troncons:
		var d := Etages.distance(t, p)
		if _chantiers.has(t.id):
			if d <= PRESSE:
				_presser(_chantiers[t.id])
			continue
		if d <= CHARGE and not _charges.has(t.id) and not _en_cours.has(t.id):
			if ResourceLoader.load_threaded_request(t.scene) == OK:
				_en_cours[t.id] = t.scene
			else:
				push_error("Tronçon introuvable : " + t.scene)
		elif d > DECHARGE and _charges.has(t.id):
			_retirer(t.id)
	for id in _en_cours.keys():
		var chemin: String = _en_cours[id]
		match ResourceLoader.load_threaded_get_status(chemin):
			ResourceLoader.THREAD_LOAD_LOADED:
				_en_cours.erase(id)
				if Etages.distance(_troncon(id), heros.global_position) <= DECHARGE:
					_instancier(id, ResourceLoader.load_threaded_get(chemin), true)
			ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				_en_cours.erase(id)
				push_error("Chargement du tronçon impossible : " + chemin)
	# Sécurité : le sol sous le héros doit toujours exister.
	var ici := Etages.troncon_a(id_etage, p)
	if not ici.is_empty():
		if _chantiers.has(ici.id):
			_finir_d_un_coup(_chantiers[ici.id])
		elif not _charges.has(ici.id):
			_charger_maintenant(ici.id)
		if ici.id != troncon_actuel:
			var premier := troncon_actuel == ""
			troncon_actuel = ici.id
			troncon_change.emit(ici.id, ici.nom)
			_musique_lieu()
			if not premier:
				_annoncer(ici.nom)


## Musique du tronçon (« musique » dans etages.json), sinon celle de l'étage.
func _musique_lieu() -> void:
	var t := _troncon(troncon_actuel)
	# Une piste propre au lieu si elle existe (« lieu_poste »…), sinon celle du tronçon, puis de l'étage.
	Sons.musique_parmi(["lieu_" + str(t.get("id", "")), str(t.get("musique", "")), str(Etages.etage(id_etage).get("musique", ""))])
	Sons.ambiance(Sons.premier_present("effets", ["amb_" + str(t.get("id", "")), "amb_" + str(id_etage)]))


func _troncon(id: String) -> Dictionary:
	for t in _troncons:
		if t.id == id:
			return t
	return {}


## Charge un tronçon tout de suite (au départ, ou si le héros arrive plus vite que le chargement).
func _charger_maintenant(id: String) -> Node3D:
	if _charges.has(id):
		return _charges[id]
	if _chantiers.has(id):
		return _finir_d_un_coup(_chantiers[id])
	var t := _troncon(id)
	if t.is_empty():
		return null
	var scene: PackedScene
	if _en_cours.has(id):
		scene = ResourceLoader.load_threaded_get(_en_cours[id])
		_en_cours.erase(id)
	else:
		scene = load(t.scene)
	return _instancier(id, scene)


## « etale » (chargement en marchant, correction P-161) : le tronçon se bâtit sur plusieurs images, caché et sans
## jeu (ni collisions, ni rencontres, ni minimap) jusqu'à troncon_construit.
func _instancier(id: String, scene: PackedScene, etale := false) -> Node3D:
	if scene == null or _charges.has(id) or _chantiers.has(id):
		return _charges.get(id, _chantiers.get(id))
	var t := _troncon(id)
	var t0 := Time.get_ticks_usec()
	var n := scene.instantiate() as Node3D
	if n == null:
		return null
	if not "etage_parent" in n:
		push_error("Le tronçon %s n'est pas une zone (zone_base.gd)." % id)
		n.free()
		return null
	n.name = "Troncon_" + id
	n.etage_parent = self
	n.id_troncon = id
	n.heros = heros
	n.position = t.origine
	if etale:
		n.construction_etalee = true
		n.visible = false
		n.process_mode = Node.PROCESS_MODE_DISABLED
		n.set_meta("debut_construction", t0)
		_chantiers[id] = n
		add_child(n)
		# Sa première image de travail est celle-ci : le reste suit, image après image.
		Journal.info("Tronçon en construction : %s (%.1f ms pour cette image)." % [id, (Time.get_ticks_usec() - t0) / 1000.0])
		return n
	add_child(n)
	_charges[id] = n
	Rendu.styliser_lumieres(n, Rendu.style_etage(id_etage))
	Journal.info("Tronçon chargé : %s (%.1f ms)." % [id, (Time.get_ticks_usec() - t0) / 1000.0])
	return n


## Appelé par le tronçon (zone_base) quand sa construction est finie : il apparaît et le jeu le prend en compte.
func troncon_construit(n: Node) -> void:
	var id := str(n.id_troncon)
	if _chantiers.get(id) != n:
		return
	_chantiers.erase(id)
	n.visible = true
	n.process_mode = Node.PROCESS_MODE_INHERIT
	_charges[id] = n
	Rendu.styliser_lumieres(n, Rendu.style_etage(id_etage))
	troncon_pret.emit(n)
	Journal.info("Tronçon chargé : %s (en %.1f ms sur %d images)." % [id, (Time.get_ticks_usec() - int(n.get_meta("debut_construction", 0))) / 1000.0, n._souffle_images + 1])


## Le héros approche d'un tronçon encore en construction : il finit tout à l'image suivante, comme avant
## (sans attendre), et son sol porte déjà le héros.
## Le héros approche (PRESSE) : la construction accélère (budget plus grand par image), toujours cachée et sans
## jeu. Mesure du 03/12 : tout finir d'un coup à 12 m coûtait encore une image de 142 à 150 ms (bois, étang).
func _presser(n: Node) -> Node3D:
	if not n.construction_pressee:
		n.construction_pressee = true
		Journal.info("Tronçon pressé : %s." % n.id_troncon)
	return n


## Le héros est dans le tronçon (ou une arrivée le demande) : le reste se bâtit d'un coup, comme avant P-161 ;
## le tronçon est visible et jouable tout de suite.
func _finir_d_un_coup(n: Node) -> Node3D:
	if not n.construction_urgente:
		n.construction_urgente = true
		n.construction_pressee = true
		n.visible = true
		n.process_mode = Node.PROCESS_MODE_INHERIT
		Journal.info("Tronçon fini d'un coup (héros dedans) : %s." % n.id_troncon)
	return n


func _retirer(id: String) -> void:
	var n: Node = _charges[id]
	_charges.erase(id)
	remove_child(n)
	n.queue_free()
	Journal.info("Tronçon retiré : %s." % id)


## Reconstruit un tronçon (son décor a changé : cage ouverte, ennemi parti…).
func recharger_troncon(id: String) -> void:
	if _charges.has(id):
		_retirer(id)
	_charger_maintenant(id)
	if heros:
		heros.bloque = false


func troncons_charges() -> Array:
	return _charges.keys()


# --- Pour la minimap ---

func zones_carte() -> Array:
	return _charges.values()


## Tous les tronçons de l'étage : ceux qui sont chargés avec leur sol, les autres en silhouette.
func terrains_carte() -> Array:
	var liste: Array = []
	for t in _troncons:
		var demi: float = t.taille / 2.0
		var n: Node = _charges.get(t.id)
		liste.append({"rect": Rect2(t.origine.x - demi, t.origine.z - demi, t.taille, t.taille), "nom": t.nom,
			"couleur": n.couleur_sol if n else null, "charge": n != null})
	return liste


func nom_lieu() -> String:
	var t := _troncon(troncon_actuel)
	return t.nom if not t.is_empty() else str(Etages.etage(id_etage).get("nom", ""))


# --- Nom du lieu, quand on passe d'un tronçon à l'autre ---

func _creer_bandeau() -> void:
	var calque := CanvasLayer.new()
	calque.layer = 5
	add_child(calque)
	_bandeau = Label.new()
	_bandeau.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_bandeau.offset_top = 70.0
	_bandeau.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bandeau.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bandeau.add_theme_font_override("font", CharteUI.police("titre"))
	_bandeau.add_theme_font_size_override("font_size", 38)
	_bandeau.add_theme_color_override("font_color", CharteUI.couleur("or_pale"))
	_bandeau.add_theme_color_override("font_outline_color", CharteUI.couleur("nuit"))
	_bandeau.add_theme_constant_override("outline_size", 10)
	_bandeau.modulate.a = 0.0
	_bandeau.mouse_filter = Control.MOUSE_FILTER_IGNORE
	calque.add_child(_bandeau)


## À la première arrivée sur un étage : son illustration peinte en plein écran, avec son nom,
## quelques secondes (assets/ui/illustrations/<étage>.webp). Une touche ou un clic la passe.
func _carte_etage() -> void:
	var cle := "vu_" + id_etage
	var chemin := "res://assets/ui/illustrations/%s.webp" % id_etage
	if Partie.drapeaux.get(cle, false) or not ResourceLoader.exists(chemin):
		return
	Partie.drapeaux[cle] = true
	var calque := CanvasLayer.new()
	calque.layer = 70
	add_child(calque)
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.mouse_filter = Control.MOUSE_FILTER_STOP
	racine.modulate.a = 0.0
	calque.add_child(racine)
	var fond := ColorRect.new()
	fond.color = CharteUI.couleur("nuit")
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.add_child(fond)
	var image := TextureRect.new()
	image.texture = load(chemin)
	image.set_anchors_preset(Control.PRESET_FULL_RECT)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	racine.add_child(image)
	var g := Gradient.new()
	g.set_color(0, Color(CharteUI.couleur("nuit"), 0.0))
	g.set_color(1, Color(CharteUI.couleur("nuit"), 0.9))
	var tg := GradientTexture2D.new()
	tg.gradient = g
	tg.width = 4
	tg.height = 128
	tg.fill_from = Vector2(0.0, 0.55)
	tg.fill_to = Vector2(0.0, 1.0)
	var voile := TextureRect.new()
	voile.texture = tg
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	voile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	voile.stretch_mode = TextureRect.STRETCH_SCALE
	racine.add_child(voile)
	var nom := Label.new()
	nom.text = str(Etages.etage(id_etage).get("nom", ""))
	nom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	nom.offset_top = -130.0
	nom.offset_bottom = -70.0
	nom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nom.add_theme_font_override("font", CharteUI.police("titre"))
	nom.add_theme_font_size_override("font_size", 46)
	nom.add_theme_color_override("font_color", CharteUI.couleur("or_pale"))
	nom.add_theme_color_override("font_outline_color", CharteUI.couleur("nuit"))
	nom.add_theme_constant_override("outline_size", 10)
	racine.add_child(nom)
	var t := create_tween()
	t.tween_property(racine, "modulate:a", 1.0, 0.8)
	t.tween_interval(3.0)
	t.tween_property(racine, "modulate:a", 0.0, 1.0)
	t.tween_callback(calque.queue_free)
	racine.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and t.is_valid():
			t.kill()
			calque.queue_free())


func _annoncer(nom: String) -> void:
	# Le HUD d'exploration annonce déjà le lieu en haut à gauche.
	if get_tree().get_first_node_in_group("hud") != null:
		return
	_bandeau.text = nom
	if _bandeau_anim:
		_bandeau_anim.kill()
	_bandeau_anim = create_tween()
	_bandeau_anim.tween_property(_bandeau, "modulate:a", 1.0, 0.6)
	_bandeau_anim.tween_interval(2.2)
	_bandeau_anim.tween_property(_bandeau, "modulate:a", 0.0, 1.0)


## Le sommet vivant : une colline ronde d'herbe haute, couronnée de pierres levées gravées de bêtes,
## avec au milieu un grand cerf de pierre dorée, les bois tournés vers le ciel.
func _faite_maitre(pos: Vector3, rayon: float) -> void:
	var corps := StaticBody3D.new()
	corps.name = "FaiteMaitre"
	corps.position = pos
	add_child(corps)
	var herbe := _materiau(Color(0.46, 0.56, 0.30), false)
	var pierre := _materiau(Color(0.70, 0.68, 0.60), false)
	var colline := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = rayon
	sp.height = rayon * 0.7
	sp.material = herbe
	colline.mesh = sp
	colline.position.y = 0.0
	corps.add_child(colline)
	for i in 12:
		var a := TAU * i / 12.0
		var menhir := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(1.2, 4.5 + float(i % 3), 0.8)
		b.material = pierre
		menhir.mesh = b
		menhir.position = Vector3(cos(a), 0.0, sin(a)) * (rayon + 1.0) + Vector3(0.0, b.size.y / 2.0, 0.0)
		menhir.rotation.y = -a
		menhir.rotation.z = (i % 4 - 1.5) * 0.05
		corps.add_child(menhir)
	var or_mat := StandardMaterial3D.new()
	or_mat.albedo_color = Color(0.92, 0.78, 0.42)
	or_mat.metallic = 0.6
	or_mat.roughness = 0.35
	or_mat.emission_enabled = true
	or_mat.emission = Color(0.95, 0.80, 0.40)
	or_mat.emission_energy_multiplier = 0.35
	# Le cerf : un corps, un cou, une tête, quatre pattes et deux grands bois.
	var morceaux := [
		[Vector3(0.0, 6.4, 0.0), Vector3(2.2, 1.8, 4.6)],
		[Vector3(0.0, 8.2, 2.2), Vector3(1.0, 2.6, 1.0)],
		[Vector3(0.0, 9.4, 3.0), Vector3(0.9, 0.9, 1.6)],
	]
	for px in [-0.7, 0.7]:
		for pz in [-1.7, 1.7]:
			morceaux.append([Vector3(px, 4.2, pz), Vector3(0.45, 3.0, 0.45)])
	for m in morceaux:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = m[1]
		bm.material = or_mat
		mi.mesh = bm
		mi.position = m[0]
		corps.add_child(mi)
	for cote in [-1.0, 1.0]:
		for k in 3:
			var bois := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.08
			c.bottom_radius = 0.16
			c.height = 2.4 - k * 0.5
			c.material = or_mat
			bois.mesh = c
			bois.position = Vector3(cote * (0.6 + k * 0.5), 10.6 + k * 0.6, 2.8 - k * 0.3)
			bois.rotation.z = -cote * (0.5 + k * 0.2)
			corps.add_child(bois)
	var lumiere := OmniLight3D.new()
	lumiere.light_color = Color(1.0, 0.86, 0.55)
	lumiere.light_energy = 1.4
	lumiere.omni_range = rayon * 2.2
	lumiere.position.y = 9.0
	corps.add_child(lumiere)
	var forme := CylinderShape3D.new()
	forme.radius = rayon + 0.6
	forme.height = 6.0
	var cs := CollisionShape3D.new()
	cs.shape = forme
	cs.position.y = 3.0
	corps.add_child(cs)


# --- Guidage par le décor (refonte, lot 3) ---

## Relief au pied de la paroi : collines de terre et grands rochers, hors des tronçons (on n'y marche pas).
## En caméra basse, ils dessinent une ligne d'horizon au lieu d'un mur uni. Le sol des tronçons ne change pas.
func _relief(centre: Vector3, rayon_paroi: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id_etage + "_relief")
	var tons: Dictionary = Etages.etage(id_etage).get("relief", {})
	var terre := _materiau(Color(str(tons.get("terre", "#4a4a36"))), false)
	var nb := int(tons.get("collines", 56))
	for i in nb:
		var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / nb
		var dir := Vector3(cos(a), 0.0, sin(a))
		var r := rng.randf_range(9.0, 20.0)
		var pos := centre + dir * (rayon_paroi - r * 0.55)
		if _dans_un_troncon(pos, r * 0.9):
			continue
		# Colline : une sphère aplatie, à moitié enterrée.
		var colline := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = r
		sph.height = r * 2.0
		sph.radial_segments = 20
		sph.rings = 10
		sph.material = terre
		colline.mesh = sph
		colline.scale = Vector3(1.0, rng.randf_range(0.35, 0.75), rng.randf_range(0.8, 1.2))
		colline.rotation.y = -a
		colline.position = pos + Vector3(0.0, -r * 0.15, 0.0)
		colline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(colline)
		# Un ou deux grands rochers dessus, pour casser la ligne.
		for k in rng.randi_range(0, 2):
			var nom := "rocher_anguleux" if rng.randf() < 0.5 else "rocher"
			var roc := Modeles.instancier(nom, rng.randi(), {"hauteur": rng.randf_range(5.0, 13.0)})
			if roc == null:
				continue
			var off := Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5)) * r
			var p2 := pos + off
			if _dans_un_troncon(p2, 3.0):
				roc.queue_free()
				continue
			roc.position = p2 + Vector3(0.0, r * 0.25, 0.0)
			roc.rotation.y = rng.randf() * TAU
			add_child(roc)


## Vrai si un disque (pos, marge) touche un tronçon de l'étage (là où l'on marche).
func _dans_un_troncon(pos: Vector3, marge: float) -> bool:
	for t in Etages.troncons(id_etage):
		var o: Vector3 = t.origine
		var demi := float(t.taille) / 2.0 + marge
		if absf(pos.x - o.x) < demi and absf(pos.z - o.z) < demi:
			return true
	return false


## Repères lointains (etages.json › reperes) : des puits de lumière qui tombent de la voûte, visibles
## de loin et au travers de la brume. Sans liste, un seul puits marque le cœur (la Montée).
## Chaque repère : {type: "puits", pos: [x, y, z], rayon, couleur, drapeau (facultatif : n'apparaît qu'avec ce drapeau)}.
func _reperes(c: Dictionary) -> void:
	var liste: Array = Etages.etage(id_etage).get("reperes", [])
	if liste.is_empty() and not c.is_empty():
		# Autour de la racine maîtresse (plus large qu'elle) : la lumière baigne son pied, où est la porte de la Montée.
		liste = [{"type": "puits", "pos": [c.pos.x, 0.0, c.pos.z], "rayon": c.rayon * 1.6}]
	# Style de l'étage (etages.json › style › puits) : des puits de jour en plus, au-dessus des lieux qui en demandent un.
	liste = liste + Array(Rendu.style_etage(id_etage).get("puits", []))
	for r in liste:
		var d: Dictionary = r
		if d.has("drapeau") and not Partie.drapeaux.get(str(d.drapeau), false):
			continue
		var p = d.get("pos", [0, 0, 0])
		var pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
		match str(d.get("type", "puits")):
			_:
				_puits_de_lumiere(pos, float(d.get("rayon", 6.0)), Color(str(d.get("couleur", "#cfeff0"))), hauteur_plafond(pos))
	# Sous une voûte : un large cône de lumière tombe de l'oculus, très doux (on est souvent dedans).
	if not _voute.is_empty():
		var ro := Voute.rayon_oculus(_voute, _rayon_paroi)
		_puits_de_lumiere(_centre_voute * Vector3(1, 0, 1), ro * 0.55, Color(str(_voute.get("cristal", Voute.DEFAUTS.cristal))),
			Voute.hauteur_plafond(_voute, _rayon_paroi, ro), ro * 0.95, 0.09, "Lumiere_oculus", false)


## Hauteur de la voûte au-dessus de « pos » (88 m sans voûte, la hauteur de la paroi).
## Les tronçons s'en servent pour ce qui tombe du plafond (filets d'eau de l'étang).
func hauteur_plafond(pos: Vector3) -> float:
	if _voute.is_empty():
		return 88.0
	var d := Vector2(pos.x - _centre_voute.x, pos.z - _centre_voute.z).length()
	return Voute.hauteur_plafond(_voute, _rayon_paroi, d) + 2.0


const SHADER_PUITS := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec4 couleur : source_color = vec4(0.8, 0.94, 0.94, 1.0);
uniform float force = 0.28;
// Axe de la colonne (x, z du centre, y de son pied), rayons en bas et en haut, hauteur : pour savoir si la
// caméra est dedans (P-231).
uniform vec3 pied = vec3(0.0);
uniform vec2 rayons = vec2(6.0, 7.5);
uniform float haut = 88.0;
varying vec3 pos_monde;
void vertex() {
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	// Plus dense en haut (la voûte), s'efface au sol ; bords doux ; lente poussière qui descend.
	float h = UV.y;
	float bord = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.4);
	float pous = 0.75 + 0.25 * sin(pos_monde.y * 0.35 + TIME * 0.8 + sin(pos_monde.x * 0.7) * 2.0);
	// Le haut se fond dans la voûte au lieu de s'arrêter net (P-231 : bout arrondi vu d'en dessous).
	float a = bord * smoothstep(0.0, 0.1, h) * smoothstep(1.0, 0.75, h) * mix(1.0, 0.35, h) * pous;
	// Caméra dans la colonne (P-231, grand lot v30 : voile vert laiteux sur tout l'écran près de la stèle de la
	// Clairière) : on est dans la lumière, on ne voit plus la colonne, seulement un reste ; et rien ne s'allume à
	// moins de quelques mètres de la caméra.
	vec3 cam = CAMERA_POSITION_WORLD;
	float r_cam = mix(rayons.x, rayons.y, clamp((cam.y - pied.y) / max(haut, 1.0), 0.0, 1.0));
	float dedans = 1.0 - smoothstep(r_cam * 0.8, r_cam * 1.15, length(cam.xz - pied.xz));
	a *= mix(1.0, 0.2, dedans);
	a *= smoothstep(1.5, 8.0, distance(cam, pos_monde));
	ALBEDO = couleur.rgb * force * a;
}
"""
static var _shader_puits: Shader = null


func _puits_de_lumiere(pos: Vector3, rayon: float, couleur: Color, haut := 88.0, rayon_haut := -1.0, force := 0.28, nom := "", tache_au_sol := true) -> void:
	if _shader_puits == null:
		_shader_puits = Shader.new()
		_shader_puits.code = SHADER_PUITS
	var mat := ShaderMaterial.new()
	mat.shader = _shader_puits
	mat.set_shader_parameter("couleur", couleur)
	mat.set_shader_parameter("force", force)
	var r_haut := rayon_haut if rayon_haut > 0.0 else rayon * 1.25
	mat.set_shader_parameter("pied", to_global(pos) if is_inside_tree() else pos)
	mat.set_shader_parameter("rayons", Vector2(rayon, r_haut))
	mat.set_shader_parameter("haut", haut)
	var colonne := MeshInstance3D.new()
	if nom != "":
		colonne.name = nom
	var cyl := CylinderMesh.new()
	cyl.top_radius = r_haut
	cyl.bottom_radius = rayon
	cyl.height = haut
	cyl.radial_segments = 32
	cyl.cap_top = false
	cyl.cap_bottom = false
	cyl.material = mat
	colonne.mesh = cyl
	colonne.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	colonne.position = pos + Vector3(0.0, haut / 2.0, 0.0)
	add_child(colonne)
	if not tache_au_sol:
		return
	# La tache de lumière au sol.
	var tache := OmniLight3D.new()
	tache.light_color = couleur
	tache.light_energy = 2.8  # P-27 (était 2,0) : la tache au sol se voit de nouveau depuis P-26
	tache.omni_range = rayon * 2.2
	tache.position = pos + Vector3(0.0, 3.0, 0.0)
	tache.shadow_enabled = false
	Rendu.styliser_puits(tache, Rendu.style_etage(id_etage))
	add_child(tache)


const SHADER_PAROI := preload("res://shaders/paroi.gdshader")


## Paroi en vraie falaise (plan studio é18 b, T-3 ; SUIVI P-202) : quand « roche_paroi » de l'étage donne une
## « seconde » échelle, la roche est mêlée à deux échelles (« taille » et « seconde », m), avec les mêmes strates
## que l'ancienne paroi, un bas plus sombre et moussu (« mousse », « hauteur_mousse » m, « force_mousse ») et un haut
## un peu plus clair. « gris » : la texture est en niveaux de gris (moyenne 0,5), teintée par « teinte ».
## Sans « seconde », null : l'ancien matériau (_materiau_paroi) reste.
func _materiau_falaise(sol_y: float, teinte := 1.0) -> ShaderMaterial:
	var r: Dictionary = Etages.etage(id_etage).get("roche_paroi", {})
	var chemin := str(r.get("couleur", ""))
	if not r.has("seconde") or chemin == "" or not ResourceLoader.exists(chemin):
		return null
	var m := ShaderMaterial.new()
	m.shader = SHADER_PAROI
	m.set_shader_parameter("roche", load(chemin))
	m.set_shader_parameter("gris", bool(r.get("gris", false)))
	var c := Color.html(str(r.get("teinte", "#ffffff"))).srgb_to_linear() * teinte * float(r.get("clarte", 1.0))
	c.a = 1.0
	m.set_shader_parameter("teinte", c)
	m.set_shader_parameter("taille", maxf(float(r.get("taille", 6.0)), 0.1))
	m.set_shader_parameter("seconde", maxf(float(r.get("seconde", 1.5)), 0.1))
	m.set_shader_parameter("part_seconde", clampf(float(r.get("part_seconde", 0.45)), 0.0, 1.0))
	var normale := str(r.get("normale", ""))
	if normale != "" and ResourceLoader.exists(normale):
		m.set_shader_parameter("roche_normale", load(normale))
		m.set_shader_parameter("avec_normale", true)
		m.set_shader_parameter("force_relief", float(r.get("relief", 1.0)))
	# Les strates de l'ancienne paroi, douces (0,7 à 1,15) : elles ne font que varier la roche.
	var bruit := FastNoiseLite.new()
	bruit.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	bruit.frequency = 0.02
	bruit.fractal_octaves = 4
	var strates := NoiseTexture2D.new()
	strates.width = 512
	strates.height = 512
	strates.seamless = true
	strates.noise = bruit
	var rampe := Gradient.new()
	rampe.set_color(0, Color(0.7, 0.68, 0.66))
	rampe.set_color(1, Color(1.15, 1.12, 1.08))
	strates.color_ramp = rampe
	m.set_shader_parameter("strates", strates)
	m.set_shader_parameter("sol_y", sol_y)
	m.set_shader_parameter("mousse", Color.html(str(r.get("mousse", "#33452a"))).srgb_to_linear())
	m.set_shader_parameter("hauteur_mousse", float(r.get("hauteur_mousse", 7.0)))
	m.set_shader_parameter("force_mousse", clampf(float(r.get("force_mousse", 0.6)), 0.0, 1.0))
	return m


## Pierre de la paroi : strates horizontales et taches de roche (bruit), plus sombre en bas.
## Elle se lit comme un mur rocheux au loin, au lieu d'un fond gris plat de la couleur du ciel.
func _materiau_paroi(teinte := 1.0) -> Material:
	var bruit := FastNoiseLite.new()
	bruit.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	bruit.frequency = 0.02
	bruit.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.noise = bruit
	var rampe := Gradient.new()
	rampe.set_color(0, Color(0.22, 0.20, 0.19))
	rampe.set_color(1, Color(1.35, 1.28, 1.2))
	tex.color_ramp = rampe
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.40, 0.36, 0.32) * teinte
	m.albedo_texture = tex
	# Strates : le bruit, très étiré en largeur, en coordonnées du monde (même échelle partout).
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.012, 0.09, 0.012)
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_BACK
	if not _roche_paroi(m, tex, teinte):
		_grain_paroi(m)
	return m


## « roche_paroi » de l'étage (donnees/etages.json, 03/12) : la vraie roche en couleur et sa carte de relief, en
## projection triplanaire du monde, « taille » mètres par carreau ; les strates de bruit passent en détail (grandes
## variations, plus sombre en bas). Remplace « grain_paroi » quand elle est donnée.
## {"couleur": chemin, "normale": chemin, "taille": m, "teinte": "#rrggbb" (multiplie la couleur), "relief": 0..2}
func _roche_paroi(m: StandardMaterial3D, strates: Texture2D, teinte: float) -> bool:
	var r: Dictionary = Etages.etage(id_etage).get("roche_paroi", {})
	var chemin := str(r.get("couleur", ""))
	if chemin == "" or not ResourceLoader.exists(chemin):
		return false
	m.albedo_texture = load(chemin)
	# « clarte » (> 1 permis) : la roche CC0 est sombre en moyenne ; sous la brume, elle doit rester lisible.
	var c := Color.html(str(r.get("teinte", "#ffffff"))) * teinte * float(r.get("clarte", 1.0))
	c.a = 1.0
	m.albedo_color = c
	var normale := str(r.get("normale", ""))
	if normale != "" and ResourceLoader.exists(normale):
		m.normal_enabled = true
		m.normal_texture = load(normale)
		m.normal_scale = float(r.get("relief", 1.0))
	var taille := maxf(float(r.get("taille", 4.0)), 0.1)
	m.uv1_scale = Vector3.ONE / taille
	m.detail_enabled = true
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	# Strates plus douces que l'ancienne paroi : elles ne font que varier la roche (0,7 à 1,15).
	var douces := strates.duplicate() as NoiseTexture2D
	if douces:
		var rampe := Gradient.new()
		rampe.set_color(0, Color(0.7, 0.68, 0.66))
		rampe.set_color(1, Color(1.15, 1.12, 1.08))
		douces.color_ramp = rampe
		m.detail_albedo = douces
	else:
		m.detail_albedo = strates
	m.uv2_triplanar = true
	m.uv2_world_triplanar = true
	m.uv2_scale = Vector3(0.012, 0.09, 0.012)
	return true


static var _grains_paroi := {}


## « grain_paroi » de l'étage (donnees/etages.json, P-154 lot 4) : la matière de la roche (assets/textures/decor),
## multipliée sur les strates, en coordonnées du monde. « force » (0..1) règle le contraste du grain.
func _grain_paroi(m: StandardMaterial3D) -> void:
	var g: Dictionary = Etages.etage(id_etage).get("grain_paroi", {})
	var chemin := str(g.get("texture", ""))
	if chemin == "" or not ResourceLoader.exists(chemin):
		return
	var force := clampf(float(g.get("force", 0.45)), 0.0, 1.0)
	var cle := "%s|%.2f" % [chemin, force]
	if not _grains_paroi.has(cle):
		var source := load(chemin) as Texture2D
		var img: Image = source.get_image() if source else null
		if img == null:
			return
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGB8)
		# Contraste ramené vers le gris moyen (0,5) : à force 0, plus de grain.
		img.adjust_bcs(1.0, force, 1.0)
		img.generate_mipmaps()
		_grains_paroi[cle] = ImageTexture.create_from_image(img)
	m.detail_enabled = true
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	m.detail_albedo = _grains_paroi[cle]
	m.uv2_triplanar = true
	m.uv2_world_triplanar = true
	var taille := maxf(float(g.get("taille", 3.0)), 0.1)
	m.uv2_scale = Vector3.ONE / taille
	# Le grain a une moyenne de 0,5 : la couleur est doublée pour garder la même teinte moyenne.
	m.albedo_color = Color(m.albedo_color.r * 2.0, m.albedo_color.g * 2.0, m.albedo_color.b * 2.0)
