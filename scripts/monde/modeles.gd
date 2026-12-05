extends RefCounted
## Les modèles 3D des packs gratuits (Kenney, Quaternius, KayKit…), rendus au style du jeu.
##
## donnees/modeles.json associe un nom de catalogue (« arbre_vert », « renard », « villageoise »…)
## à un ou plusieurs fichiers .glb, avec leur taille voulue et leurs animations. Un mod peut
## remplacer n'importe quel modèle en changeant ce fichier. Si un fichier manque, instancier()
## rend null et l'appelant garde ses formes simples.
##
## Chaque matériau du modèle devient le shader toon commun (couleur et texture gardées),
## pour que des packs différents aient l'air du même jeu.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Silhouettes := preload("res://scripts/monde/silhouettes.gd")
const SHADER_TOON := preload("res://shaders/toon.gdshader")
const SHADER_CONTOUR := preload("res://shaders/contour.gdshader")
const Meshy := preload("res://scripts/monde/meshy.gd")
const MouvementFixe := preload("res://scripts/monde/mouvement_fixe.gd")

## Noms d'animations reconnus dans les packs, par rôle (on prend la première qui existe).
const ALIAS := {
	"Idle": ["Idle", "Idle_A", "Idle_Neutral", "Idle_Loop", "idle", "Standing", "Flying_Idle", "Flying", "Eating", "Idle_2"],
	"Walk": ["Walk", "Walking", "Walk_Loop", "walk", "Walk_A", "WalkSlow", "Fast_Flying", "Flying", "Jump"],
	"Run": ["Run", "Running", "Gallop", "Run_Loop", "run", "Jog_Fwd", "Sprint", "Fast_Flying", "Flying", "Jump"],
	"Attack": ["Attack", "Attack_Headbutt", "Attack_Kick", "Headbutt", "Bite_Front", "Punch", "Sword_Slash", "SwordSlash", "Sword_Attack", "Dagger_Attack", "Bite", "attack", "Jump"],
	"Hit": ["HitReact", "Hit_React", "HitRecieve", "RecieveHit", "ReceiveHit", "Idle_HitReact_Left", "Hit", "Damage"],
	"Death": ["Death", "Dying", "Die", "death"],
}

static var _cache := {}
## Matériaux toon déjà faits, partagés entre toutes les copies d'un modèle.
static var _materiaux := {}


## Fichiers demandés en arrière-plan par prechauffer().
static var _en_attente := {}
## Noms du catalogue demandés à instancier() depuis le début (outil M-2 : tests/outil_modeles_etages.gd).
static var _demandes := {}


## Mémoire par étage (M-2, SUIVI P-224) : les modèles qui ne sont QUE le décor d'autres étages
## (donnees/modeles_etages.json, relevé par tests/outil_modeles_etages.gd). Un modèle qui peut paraître en combat
## (animal, modèle d'un combattant, forme légendaire) n'y est jamais : un combat peut montrer n'importe quelle bête.
## Vide pour un étage sans liste (étage d'un mod) : tout se préchauffe et rien n'est retiré, comme avant.
static func hors_etage(id_etage: String) -> Dictionary:
	var listes := Donnees.table("modeles_etages", "etages")
	if not listes.has(id_etage):
		return {}
	var miens := {}
	for n in listes[id_etage]:
		miens[str(n)] = true
	var combat := noms_combat()
	var r := {}
	for e in listes:
		for n in listes[e]:
			if not miens.has(str(n)) and not combat.has(str(n)):
				r[str(n)] = true
	return r


## Les modèles qu'un combat peut montrer : animaux, leurs formes légendaires, modèles des combattants.
static func noms_combat() -> Dictionary:
	var r := {}
	for a in Donnees.table("animaux", "animaux"):
		r[str(a)] = true
		r[str(a) + "_legendaire"] = true
	for c in Donnees.table("combattants", "combattants").values():
		if c is Dictionary and str(c.get("modele", "")) != "":
			r[str(c.modele)] = true
	return r


## Les noms du catalogue à préchauffer pour cet étage (tout le catalogue si id_etage est vide).
static func noms_a_prechauffer(id_etage := "") -> Array:
	var hors := hors_etage(id_etage) if id_etage != "" else {}
	return Donnees.table("modeles", "modeles").keys().map(func(n): return str(n)).filter(func(n): return not hors.has(n))


## Fichiers d'un modèle du catalogue, paliers de détail compris.
static func _fichiers_complets(nom: String) -> Array:
	var e := entree(nom)
	var r: Array = _fichiers(e).map(func(f): return str(f))
	for p in e.get("paliers", []):
		if p is Array and p.size() > 1:
			r.append(str(p[1]))
	return r


## Retire du cache le décor des autres étages (au début d'un étage) : il ne reste en mémoire que ce que cet étage
## peut montrer. Un fichier partagé avec un modèle gardé reste. Ce qui est retiré se relit à la demande s'il sert.
static func vider_hors_etage(id_etage: String) -> int:
	var hors := hors_etage(id_etage)
	if hors.is_empty():
		return 0
	var gardes := {}
	for n in Donnees.table("modeles", "modeles"):
		if not hors.has(str(n)):
			for f in _fichiers_complets(str(n)):
				gardes[f] = true
	var retires := 0
	for n in hors:
		for f in _fichiers_complets(n):
			if not gardes.has(f) and _cache.has(f):
				_cache.erase(f)
				retires += 1
			elif not gardes.has(f) and _en_attente.has(f):
				# Lancé au menu (tout le catalogue) : on le récupère pour clore la demande, puis on ne le garde pas.
				_en_attente.erase(f)
				ResourceLoader.load_threaded_get(f)
				retires += 1
	for cle in _maillages.keys():
		if hors.has(str(cle).get_slice("|", 0)):
			_maillages.erase(cle)
	return retires


## Lit en arrière-plan les modèles du catalogue (au menu : tous ; au début d'un étage : ceux de noms_a_prechauffer),
## pour que les tronçons se construisent ensuite sans aller chercher sur le disque.
static func prechauffer(id_etage := "") -> void:
	# Sans affichage (--headless : tests, outils), le rendu factice n'accepte pas qu'un autre fil crée des maillages
	# (P-221 : « Attempting to initialize the wrong RID », parfois un plantage, seulement avec les vrais modèles,
	# donc sur le PC). On n'y précharge pas : les modèles se lisent alors à la demande, comme avant le préchargement.
	if DisplayServer.get_name() == "headless":
		return
	for nom in noms_a_prechauffer(id_etage):
		for f in _fichiers(entree(str(nom))):
			var chemin := str(f)
			if _cache.has(chemin) or _en_attente.has(chemin) or not ResourceLoader.exists(chemin):
				continue
			if ResourceLoader.load_threaded_request(chemin, "PackedScene", true) == OK:
				_en_attente[chemin] = true


## Attend la fin des chargements lancés par prechauffer() (au début d'un étage, sous le
## fondu d'entrée) : plus rien ne se charge ensuite en pleine marche.
static func terminer() -> void:
	for chemin in _en_attente.keys():
		_en_attente.erase(chemin)
		var scene := ResourceLoader.load_threaded_get(chemin) as PackedScene
		if scene:
			_cache[chemin] = scene


## Une entrée du catalogue : {fichiers: [..], hauteur, rotation_x (redresse un modèle couché), rotation_y, estompable, animations: {Idle: "..."}}.
static func entree(nom: String) -> Dictionary:
	# Un modèle Meshy présent sur la machine (donnees/meshy.json) remplace le fichier du pack.
	return Meshy.catalogue(nom, Donnees.entree("modeles", "modeles", nom))


static func existe(nom: String) -> bool:
	for f in _fichiers(entree(nom)):
		if _present(str(f)):
			return true
	return false


## Un fichier du jeu (res://), ou un .glb/.gltf apporté par un mod (dossier hors du jeu).
static func _present(chemin: String) -> bool:
	if chemin.begins_with("res://"):
		return ResourceLoader.exists(chemin)
	return FileAccess.file_exists(chemin) and chemin.get_extension().to_lower() in ["glb", "gltf"]


## Modèle d'un mod, lu à l'exécution (GLTFDocument) puis gardé en cache comme une scène.
static func _charger_externe(chemin: String) -> PackedScene:
	var doc := GLTFDocument.new()
	var etat := GLTFState.new()
	if doc.append_from_file(chemin, etat) != OK:
		push_warning("Modèle de mod illisible : " + chemin)
		return null
	var n := doc.generate_scene(etat)
	if n == null:
		return null
	var ps := PackedScene.new()
	for x in n.find_children("*", "", true, false):
		x.owner = n
	ps.pack(n)
	n.free()
	return ps


static func _fichiers(e: Dictionary) -> Array:
	var f = e.get("fichiers", e.get("fichier", []))
	return f if f is Array else [f]


## Scène d'un fichier de palier, par le même cache que les modèles (null si elle ne se charge pas).
static func _instance(chemin: String) -> Node3D:
	var scene: PackedScene = _cache.get(chemin)
	if scene == null:
		scene = load(chemin) as PackedScene
		if scene == null:
			return null
		_cache[chemin] = scene
	return scene.instantiate() as Node3D


## Tranches de distance des paliers : le modèle détaillé jusqu'au premier palier, chaque palier jusqu'au suivant,
## le dernier sans limite. Distances en mètres = facteur × taille (plus grande dimension) ; 10 % de marge pour
## qu'un modèle à la limite ne clignote pas. Les ombres suivent (une instance hors de sa tranche n'est pas dessinée).
static func _distances_paliers(niveaux: Array, paliers: Array, taille: float) -> void:
	var propres: Array = []
	for i in niveaux.size():
		var gi: Array = (niveaux[i] as Node).find_children("*", "GeometryInstance3D", true, false)
		if i == 0:
			# Le modèle détaillé contient les paliers (enfants) : on ne garde que ses propres maillages.
			gi = gi.filter(func(g): return not niveaux.slice(1).any(func(p): return p.is_ancestor_of(g)))
		propres.append(gi)
	for i in niveaux.size():
		var debut := 0.0 if i == 0 else float(paliers[i - 1][0]) * taille
		var fin := float(paliers[i][0]) * taille if i < paliers.size() else 0.0
		# Marges à 0 (P-209, 04/12) : avec le fondu coupé, une marge sert d'hystérésis, et un palier caché
		# n'apparaît qu'une fois la marge franchie. Un modèle créé (ou une caméra posée) près d'une limite
		# n'avait alors AUCUN palier visible (maison invisible entre 16,2 et 19,8 m).
		for g in propres[i]:
			var gg := g as GeometryInstance3D
			gg.visibility_range_begin = debut
			gg.visibility_range_begin_margin = 0.0
			gg.visibility_range_end = fin
			gg.visibility_range_end_margin = 0.0
			gg.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


## Instancie le modèle « nom » (variante choisie par « variante », un entier quelconque).
## « reglages » remplace des champs du catalogue (hauteur, gris, teinte, estompable…).
## Rend null si le catalogue ou le fichier manque.
static func instancier(nom: String, variante := 0, reglages := {}) -> Node3D:
	_demandes[nom] = true
	var e := entree(nom).duplicate()
	e.merge(reglages, true)
	var fichiers := _fichiers(e).filter(func(f): return _present(str(f)))
	if fichiers.is_empty():
		return null
	var chemin := str(fichiers[absi(variante) % fichiers.size()])
	var scene: PackedScene = _cache.get(chemin)
	if scene == null and _en_attente.has(chemin):
		# Préchargé en arrière-plan : on le récupère (sans relire le disque s'il est prêt).
		_en_attente.erase(chemin)
		scene = ResourceLoader.load_threaded_get(chemin) as PackedScene
		if scene:
			_cache[chemin] = scene
	if scene == null:
		scene = (load(chemin) if chemin.begins_with("res://") else _charger_externe(chemin)) as PackedScene
		if scene == null:
			return null
		_cache[chemin] = scene
	var modele := scene.instantiate() as Node3D
	if modele == null:
		return null
	if e.get("meshy", false):
		Meshy.nettoyer(modele, bool(e.get("meshy_anime", false)))
		if e.get("retirer_socle", false):
			Meshy.retirer_socle(modele)
	# « masquer » : des morceaux du modèle à retirer (ex. l'épée nue d'un habitant paisible).
	for morceau in e.get("masquer", []):
		var n := modele.find_child(str(morceau), true, false)
		if n:
			n.get_parent().remove_child(n)
			n.free()
	# « sans_surfaces » : des matières du modèle à retirer (ex. les fleurs d'un buisson, SUIVI P-76).
	var sans: Array = e.get("sans_surfaces", [])
	if not sans.is_empty():
		for mi in modele.find_children("*", "MeshInstance3D", true, false):
			_retirer_surfaces(mi as MeshInstance3D, sans)
	# Paliers de détail (meshy.json › paliers) : chaque fichier plus léger devient un enfant du modèle (même repère,
	# même échelle), visible seulement dans sa tranche de distance ; voir _distances_paliers.
	var niveaux: Array = [modele]
	for p in e.get("paliers", []):
		var pal := _instance(str(p[1]))
		if pal == null:
			continue
		Meshy.nettoyer(pal, false)
		if not sans.is_empty():
			for mi in pal.find_children("*", "MeshInstance3D", true, false):
				_retirer_surfaces(mi as MeshInstance3D, sans)
		pal.name = "Palier%d" % niveaux.size()
		modele.add_child(pal)
		niveaux.append(pal)
	var racine := Node3D.new()
	racine.name = nom.capitalize().replace(" ", "")
	racine.set_meta("modele", nom)  # le nom se perd entre frères homonymes ; la meta reste (tests)
	racine.add_child(modele)
	# On redresse d'abord (autour de X), puis on tourne vers l'avant (autour de Y).
	modele.basis = Basis(Vector3.UP, deg_to_rad(float(e.get("rotation_y", 0.0)))) \
		* Basis(Vector3.RIGHT, deg_to_rad(float(e.get("rotation_x", 0.0)))) * modele.basis
	styliser(modele, bool(e.get("estompable", false)), bool(e.get("contour", true)),
		float(e.get("gris", 0.0)), _couleur(e.get("teinte")), e.get("grain", {}))
	if not bool(e.get("ombre", true)):
		for mi in modele.find_children("*", "GeometryInstance3D", true, false):
			(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Taille : hauteur voulue en mètres (ou échelle fixe), posé au sol.
	var boite := englobant(modele)
	if e.has("hauteur") and boite.size.y > 0.001:
		modele.scale = Vector3.ONE * float(e.hauteur) / boite.size.y
	elif e.has("echelle"):
		modele.scale = Vector3.ONE * float(e.echelle)
	# « largeur_max » (mètres) : un modèle plat et large (pile de planches KayKit) ne dépasse pas cette emprise ;
	# on le réduit en entier (03/12 : les piles de la scierie faisaient 3 m de large pour 0,9 m de haut).
	if e.has("largeur_max"):
		boite = englobant(modele)
		var large := maxf(boite.size.x, boite.size.z)
		if large > float(e.largeur_max):
			modele.scale *= float(e.largeur_max) / large
	boite = englobant(modele)
	modele.position.y -= boite.position.y
	if bool(e.get("centrer", false)):
		modele.position.x -= boite.get_center().x
		modele.position.z -= boite.get_center().z
	racine.set_meta("taille", boite.size)
	if niveaux.size() > 1:
		_distances_paliers(niveaux, e.paliers, maxf(boite.size.y, maxf(boite.size.x, boite.size.z)))
	if e.has("lod_bias"):
		for g in modele.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).lod_bias = float(e.lod_bias)
	# Centre au sol (pivot de la chute de secours, SUIVI P-99).
	racine.set_meta("centre", Vector3.ZERO if bool(e.get("centrer", false)) else Vector3(boite.get_center().x, 0.0, boite.get_center().z))
	var lecteur := _animations(modele, e.get("animations", {}))
	# Créature Meshy animée : s'il lui manque un rôle indispensable, on reprend l'ancien modèle (repli).
	if e.get("meshy_anime", false):
		racine.set_meta("flanc", true)
		var noms_m: Dictionary = racine.get_meta("noms_animations", {})
		# Squelettes (lot « squelettes 1 ») : un clip qui dérive (l'os racine part et ne revient pas) est écarté.
		var squelettes := modele.find_children("*", "Skeleton3D", true, false)
		var ecartes: Array = []
		for role in noms_m.keys():
			# « en_place » (meshy.json) : ce clip perd son déplacement au sol avant d'être jugé (réaction au coup).
			if role in e.get("en_place", []) and not squelettes.is_empty() and lecteur.has_animation(str(noms_m[role])):
				var nom_clip := str(noms_m[role])
				var a := lecteur.get_animation(nom_clip).duplicate(true)
				Meshy.en_place(a, squelettes[0])
				for nb in lecteur.get_animation_library_list():
					var bib := lecteur.get_animation_library(nb)
					if bib.has_animation(nom_clip):
						bib.remove_animation(nom_clip)
						bib.add_animation(nom_clip, a)
			if squelettes.is_empty() or not Meshy.clip_valide(lecteur, str(noms_m[role]), str(role), squelettes[0]):
				ecartes.append(role)
				noms_m.erase(role)
		racine.set_meta("clips_ecartes", ecartes)
		modele.set_meta("noms_animations", noms_m)
		var manquent: Array = (e.get("roles_requis", Meshy.ROLES_REQUIS) as Array).filter(func(r): return not noms_m.has(str(r)))
		if lecteur == null or not manquent.is_empty():
			push_warning("Modèle Meshy « %s » : rôles sans clip %s, l'ancien modèle reste." % [nom, str(manquent)])
			Meshy.incomplets[nom] = true
			racine.free()
			return instancier(nom, variante, reglages)
	# Modèle Meshy humanoïde (sans animations dans son fichier) : les animations communes des héros.
	if lecteur == null and e.get("meshy", false):
		lecteur = Meshy.animer(modele)
	# « sans_animations » : des rôles du pack à ne pas jouer (ex. une Death qui enfonce la bête dans le sol).
	var noms_gardes: Dictionary = racine.get_meta("noms_animations", {})
	for role in e.get("sans_animations", []):
		noms_gardes.erase(str(role))
	if lecteur:
		racine.set_meta("animations", lecteur)
		jouer(racine, "Idle")
		# Squelette Meshy sans clip d'attaque, de coup reçu ou de mort (quadrupèdes) : ces gestes restent ceux
		# d'aujourd'hui, procéduraux (élan, recul, chute sur le flanc) ; la bête ne se fige jamais en combat.
		if e.get("meshy_anime", false) and ["Attack", "Hit", "Death"].any(func(r): return not noms_gardes.has(r)):
			var mg := MouvementFixe.new()
			mg.name = "MouvementFixe"
			mg.gestes_seuls = true
			racine.add_child(mg)
			mg.installer(racine)
			racine.set_meta("mouvement", mg)
	elif e.get("mouvement_fixe", false):
		# Modèle Meshy fixe : mouvement procédural (respiration, rebond, élan, recul), en attendant ses animations.
		var mv := MouvementFixe.new()
		mv.name = "MouvementFixe"
		racine.add_child(mv)
		mv.installer(racine)
		racine.set_meta("mouvement", mv)
	return racine


static var _maillages := {}


## Maillages stylisés d'un modèle, pour un MultiMesh (herbes, fleurs, lisière) :
## [[maillage, transformation dans le modèle], …]. Vide si le modèle manque.
## Retire d'un maillage les surfaces dont la matière porte un de ces noms.
static func _retirer_surfaces(mi: MeshInstance3D, noms: Array) -> void:
	var source := mi.mesh as ArrayMesh
	if source == null:
		return
	var garder: Array = []
	for i in source.get_surface_count():
		var mat := source.surface_get_material(i)
		if mat == null or not mat.resource_name in noms:
			garder.append(i)
	if garder.size() == source.get_surface_count():
		return
	var neuf := ArrayMesh.new()
	for i in garder:
		neuf.add_surface_from_arrays(source.surface_get_primitive_type(i), source.surface_get_arrays(i))
		neuf.surface_set_material(neuf.get_surface_count() - 1, source.surface_get_material(i))
	mi.mesh = neuf


static func maillages(nom: String, variante := 0, reglages := {}) -> Array:
	var cle := "%s|%d|%s" % [nom, variante, str(reglages)]
	if _maillages.has(cle):
		return _maillages[cle]
	var liste: Array = []
	var r := instancier(nom, variante, reglages)
	if r:
		for mi in r.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.mesh == null:
				continue
			var mesh := m.mesh.duplicate() as Mesh
			for s in mesh.get_surface_count():
				var mat := m.get_surface_override_material(s)
				if mat and mesh is ArrayMesh:
					(mesh as ArrayMesh).surface_set_material(s, mat)
			liste.append([mesh, _transform_vers(m, r)])
		r.free()
	_maillages[cle] = liste
	return liste


## Nombre de variantes (fichiers présents) d'un modèle.
static func nb_variantes(nom: String) -> int:
	return _fichiers(entree(nom)).filter(func(f): return _present(str(f))).size()


## Joue une animation par son rôle (Idle, Walk, Run, Attack, Hit, Death). Rend vrai si elle existe.
## Sans Death jouable, la bête tombe sur le flanc et reste posée au sol (chute de secours, SUIVI P-99).
static func jouer(racine: Node, role: String, vitesse := 1.0) -> bool:
	if racine == null:
		return false
	if racine.has_meta("chute") and role != "Death":
		_relever(racine)
	var lecteur: AnimationPlayer = racine.get_meta("animations") if racine.has_meta("animations") else null
	var noms: Dictionary = racine.get_meta("noms_animations", {})
	var nom := str(noms.get(role, ""))
	var a_clip := lecteur != null and nom != "" and lecteur.has_animation(nom)
	# Modèle fixe à mouvement procédural (P-154, lot 2) : il joue chaque rôle ; la mort reste la chute sur le flanc.
	# Squelette sans le clip de ce rôle (squelettes 1) : même chose, par-dessus ses clips de repos et de marche.
	if racine.has_meta("mouvement") and not a_clip:
		var mv = racine.get_meta("mouvement")
		if role == "Death":
			mv.arreter()
			return _chute(racine)
		mv.jouer(role)
		if lecteur and role in ["Idle", "Walk", "Run"] and noms.has("Idle"):
			lecteur.play(str(noms.Idle), 0.2, vitesse)
		return true
	if not a_clip:
		return role == "Death" and _chute(racine)
	lecteur.play(nom, 0.2, vitesse)
	if role == "Death":
		_mort_au_sol(racine, lecteur.get_animation(nom).length / maxf(vitesse, 0.01))
	return true


## Clip de mort (squelettes 2) : les clips Meshy enfoncent le corps dans le sol ou le laissent en l'air
## (Loup-Mort : -0,3 m à +0,26 m selon la bête). À la fin du clip, le corps posé est ramené sur le sol.
static func _mort_au_sol(racine: Node, duree: float) -> void:
	if not racine is Node3D or racine.get_child_count() == 0 or not racine.is_inside_tree() or racine.has_meta("chute"):
		return
	var modele := racine.get_child(0) as Node3D
	if modele == null:
		return
	racine.set_meta("chute", modele.transform)
	var tw := racine.create_tween()
	racine.set_meta("chute_tween", tw)
	tw.tween_interval(duree)
	tw.tween_callback(func() -> void:
		var bas := bas_pose(racine, modele.transform)
		if absf(bas) > 0.01:
			var t2 := racine.create_tween()
			racine.set_meta("chute_tween", t2)
			t2.tween_property(modele, "position:y", modele.position.y - bas, 0.2))


## Hauteur (repère de la racine) du point le plus bas du corps dans sa pose actuelle, si le modèle avait la
## transformation « m » : sommets des maillages déformés par le squelette (un sommet sur quatre).
static func bas_pose(racine: Node, m: Transform3D) -> float:
	var bas := INF
	for v in sommets_pose(racine):
		bas = minf(bas, (m * v).y)
	return 0.0 if bas == INF else bas


## Points du corps dans sa pose actuelle, dans le repère du modèle (transformation du modèle non comprise) :
## sommets déformés par le squelette (un sur quatre), ou les coins de la boîte d'un maillage sans squelette.
static func sommets_pose(racine: Node) -> PackedVector3Array:
	var modele := racine.get_child(0) as Node3D
	var r := PackedVector3Array()
	for mi in modele.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		if inst.mesh == null or not inst.visible:
			continue
		var t := modele.transform * _transform_vers(inst, modele)
		if inst.skin == null:
			# Maillage sans squelette : les coins de sa boîte, comme Modeles.englobant (jamais sous le sol).
			var bo := inst.get_aabb()
			for c in 8:
				r.append(t * bo.get_endpoint(c))
			continue
		var maillage: Mesh = inst.bake_mesh_from_current_skeleton_pose()
		if maillage == null:
			maillage = inst.mesh
		for su in maillage.get_surface_count():
			var sommets: PackedVector3Array = maillage.surface_get_arrays(su)[Mesh.ARRAY_VERTEX]
			for k in range(0, sommets.size(), 4):
				r.append(t * sommets[k])
	# Repère du modèle : on retire sa transformation actuelle (bas_pose applique celle qu'on lui donne).
	var inv := modele.transform.affine_inverse()
	for k in r.size():
		r[k] = inv * r[k]
	return r


## Chute de secours : la bête bascule de 85° sur le flanc (autour de son axe avant-arrière, Z : les bêtes
## regardent vers +Z ; un modèle fixe, sur son côté le plus étroit), autour de son centre au sol. La hauteur finale vient du corps posé lui-même (sommets
## déformés par le squelette) : le flanc touche le sol, rien dessous, rien en l'air (squelettes 2, 03/12 ;
## avant, la bête basculait parfois sur le nez, les pattes en l'air, et restait au-dessus du sol).
const ANGLE_CHUTE := 85.0
static func _chute(racine: Node) -> bool:
	if not racine is Node3D or not racine.has_meta("taille") or racine.get_child_count() == 0 or not racine.is_inside_tree():
		return false
	if racine.has_meta("chute"):
		return true
	var modele := racine.get_child(0) as Node3D
	if modele == null:
		return false
	var pivot: Vector3 = racine.get_meta("centre", Vector3.ZERO)
	var depart := modele.transform
	racine.set_meta("chute", depart)
	var lecteur: AnimationPlayer = racine.get_meta("animations") if racine.has_meta("animations") else null
	if lecteur:
		lecteur.pause()
	# Modèle fixe : sur son côté le plus étroit, comme avant (une forme large comme l'éboulis ne lève pas un bras
	# au ciel), la boîte entière au-dessus du sol. Bête à squelette animé (quadrupèdes Meshy) : des quatre côtés
	# (flancs, nez, dos), celui où le corps couché est le plus bas. Correction P-162 (03/12) : « sur le flanc
	# autour de Z » laissait l'écureuil, assis dans son repos, debout sur la tête, queue dressée (0,59 m de haut
	# une fois « couché », pour 0,57 m debout) ; le blaireau levait les pattes à 0,84 m.
	var t: Vector3 = racine.get_meta("taille")
	var flanc := bool(racine.get_meta("flanc", false))
	var fin := deg_to_rad(ANGLE_CHUTE)
	var basculer := func(axe: Vector3, a: float, leve: float) -> Transform3D:
		return Transform3D(Basis.IDENTITY, pivot + Vector3(0.0, leve, 0.0)) * Transform3D(Basis(axe, a), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot) * depart
	var axe := Vector3.BACK if t.x <= t.z else Vector3.RIGHT
	var leve := 0.0
	if flanc:
		var points := sommets_pose(racine)
		var meilleur := INF
		for candidat in [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]:
			var m: Transform3D = basculer.call(candidat, fin, 0.0)
			var bas := INF
			var haut := -INF
			for v in points:
				var y := (m * v).y
				bas = minf(bas, y)
				haut = maxf(haut, y)
			# Les flancs passent en premier ; un autre côté ne gagne que s'il couche le corps 3 cm plus bas.
			var h := haut - bas + (0.0 if candidat in [Vector3.BACK, Vector3.FORWARD] else 0.03)
			if h < meilleur:
				meilleur = h
				axe = candidat
				leve = -bas
	else:
		var avant := modele.transform
		modele.transform = basculer.call(axe, fin, 0.0)
		leve = maxf(-bas_pose(racine, modele.transform), -englobant(modele).position.y)
		modele.transform = avant
	racine.set_meta("chute_axe", axe)
	var tw := racine.create_tween()
	racine.set_meta("chute_tween", tw)
	tw.tween_method(func(p: float) -> void:
		var a := fin * p
		modele.transform = basculer.call(axe, a, leve * sin(a) / sin(fin)),
		0.0, 1.0, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return true


## Après une chute de secours (la bête revient : Destin, nouvelle partie), on la remet debout.
static func _relever(racine: Node) -> void:
	var tw = racine.get_meta("chute_tween", null)
	if tw is Tween and (tw as Tween).is_valid():
		(tw as Tween).kill()
	(racine.get_child(0) as Node3D).transform = racine.get_meta("chute")
	racine.remove_meta("chute")
	racine.remove_meta("chute_tween")


## Trouve l'AnimationPlayer du modèle et associe les rôles (Idle, Walk…) à ses animations.
static func _animations(modele: Node, imposees: Dictionary) -> AnimationPlayer:
	var lecteurs := modele.find_children("*", "AnimationPlayer", true, false)
	if lecteurs.is_empty():
		return null
	var lecteur := lecteurs[0] as AnimationPlayer
	var liste := lecteur.get_animation_list()
	var noms := {}
	for role in ALIAS:
		var choisi := str(imposees.get(role, ""))
		if choisi == "" or not lecteur.has_animation(choisi):
			choisi = ""
			# D'abord le nom exact (les packs préfixent parfois : « AnimalArmature|Idle »),
			# puis un suffixe (« Man_Idle », « Frog_Attack »).
			for passe in 2:
				for a in ALIAS[role]:
					for n in liste:
						if n == a or n.ends_with("|" + a) or (passe == 1 and n.ends_with("_" + a)):
							choisi = n
							break
					if choisi != "":
						break
				if choisi != "":
					break
		if choisi != "":
			noms[role] = choisi
			var anim := lecteur.get_animation(choisi)
			if role in ["Idle", "Walk", "Run"]:
				anim.loop_mode = Animation.LOOP_LINEAR
	var racine := modele.get_parent() if modele.get_parent() else modele
	racine.set_meta("noms_animations", noms)
	modele.set_meta("noms_animations", noms)
	return lecteur


## Remplace les matériaux par le shader toon (couleur et texture d'origine gardées).
## « gris » désature (bois de cendre), « teinte » multiplie la couleur (pelage d'une autre bête).
## « grain » (P-154 lot 4) : la matière des murs et des toits, {"mur": texture, "toit": texture, "force": 0..1,
## "taille": mètres}, textures de assets/textures/decor ; voir shaders/toon.gdshader (GRAIN).
static func styliser(n: Node, estompable := false, contour := true, gris := 0.0, teinte := Color.WHITE, grain := {}) -> void:
	var toon: Shader = SHADER_TOON if estompable else Silhouettes.fixe(SHADER_TOON)
	var grain_mur: Texture2D = _texture_grain(str(grain.get("mur", "")))
	var grain_toit: Texture2D = _texture_grain(str(grain.get("toit", grain.get("mur", ""))))
	if grain_mur == null and grain_toit != null:
		grain_mur = grain_toit
	if grain_mur:
		toon = avec_grain(toon)
	var ligne: Shader = SHADER_CONTOUR if estompable else Silhouettes.fixe(SHADER_CONTOUR)
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for s in m.mesh.get_surface_count():
			var source: Material = m.get_surface_override_material(s)
			if source == null:
				source = m.mesh.surface_get_material(s)
			var cle := [source.get_instance_id() if source else 0, estompable, contour, snappedf(gris, 0.01), teinte.to_html(), grain.hash()]
			if _materiaux.has(cle):
				m.set_surface_override_material(s, _materiaux[cle])
				continue
			var couleur := Color.WHITE
			var texture: Texture2D = null
			var relief: Texture2D = null
			var decoupe := 0.0
			var deux_faces := false
			if source is BaseMaterial3D:
				var b := source as BaseMaterial3D
				if b.emission_enabled:
					# Les parties lumineuses (cristaux, flammes) gardent leur matériau.
					_materiaux[cle] = source
					continue
				couleur = b.albedo_color
				texture = b.albedo_texture
				# Le relief du modèle d'origine (carte de normales) est gardé par le toon (P-37).
				if b.normal_enabled and b.normal_texture:
					relief = b.normal_texture
				# Feuillages et herbes : texture trouée, vue des deux côtés, sans contour.
				if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and texture:
					decoupe = b.alpha_scissor_threshold if b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.5
				deux_faces = b.cull_mode == BaseMaterial3D.CULL_DISABLED or decoupe > 0.0
			var t := ShaderMaterial.new()
			t.shader = _deux_faces(toon) if deux_faces else toon
			if relief:
				t.shader = Silhouettes.avec_relief(t.shader)
			if decoupe > 0.0:
				t.set_shader_parameter("coupe_alpha", decoupe)
				# Feuillages : passage ombre/lumière large, pour que chaque bouquet de feuilles prenne
				# du modelé (sinon une texture d'une seule couleur devient un aplat, P-39).
				t.set_shader_parameter("douceur", 0.2)
				t.set_shader_parameter("seuil_ombre", 0.58)
			t.set_shader_parameter("couleur", Color(couleur.r * teinte.r, couleur.g * teinte.g, couleur.b * teinte.b, couleur.a))
			if gris > 0.0:
				t.set_shader_parameter("gris", gris)
			if texture:
				t.set_shader_parameter("texture_couleur", texture)
			if relief:
				t.set_shader_parameter("texture_normale", relief)
			if grain_mur:
				t.set_shader_parameter("grain_mur", grain_mur)
				t.set_shader_parameter("grain_toit", grain_toit if grain_toit else grain_mur)
				t.set_shader_parameter("force_grain", float(grain.get("force", 0.45)))
				var chemin_mur := str(grain.get("mur", grain.get("toit", "")))
				t.set_shader_parameter("taille_grain", repetition_grain(grain, chemin_mur))
				t.set_shader_parameter("taille_grain_toit", repetition_grain(grain, str(grain.get("toit", chemin_mur))))
			if contour and decoupe <= 0.0:
				var c := ShaderMaterial.new()
				c.shader = ligne
				Silhouettes.teinter_contour(c, t.get_shader_parameter("couleur"), texture)
				t.next_pass = c
			_materiaux[cle] = t
			m.set_surface_override_material(s, t)


static var _variantes := {}
static var _grains := {}


## Côté d'une répétition du grain d'une image, en mètres (bible de style 5b, P-200) : « taille » si le modèle la
## donne, sinon la classe de l'image dans donnees/echelle.json › textures (fines 2 m, moyennes 3 m), sinon 2 m.
static func repetition_grain(grain: Dictionary, chemin: String) -> float:
	if grain.has("taille"):
		return float(grain.taille)
	var tx = Donnees.valeur("echelle", "textures", {})
	if tx is Dictionary:
		var images: Dictionary = tx.get("images_modeles", {})
		for c in images:
			if chemin.get_file() in (images[c] as Array):
				return float(tx.get("classes", {}).get(c, {}).get("repetition", 2.0))
	return 2.0


## Variante du shader avec le grain de matière (murs, toits) : voir styliser().
static func avec_grain(shader: Shader) -> Shader:
	if not _grains.has(shader):
		var v := Shader.new()
		v.code = shader.code.replace("shader_type spatial;", "shader_type spatial;
#define GRAIN")
		_grains[shader] = v
	return _grains[shader]


## Texture de grain (assets/textures/decor), ou null si le chemin est vide ou le fichier absent.
static func _texture_grain(chemin: String) -> Texture2D:
	if chemin == "" or not ResourceLoader.exists(chemin):
		if chemin != "":
			push_warning("Grain de matière introuvable : " + chemin)
		return null
	return load(chemin) as Texture2D


## Variante du shader qui dessine aussi l'envers des faces (feuilles, herbes en plans).
static func _deux_faces(shader: Shader) -> Shader:
	if not _variantes.has(shader):
		var v := Shader.new()
		v.code = shader.code.replace("shader_type spatial;", "shader_type spatial;\nrender_mode cull_disabled;")
		_variantes[shader] = v
	return _variantes[shader]


## Couleur d'un champ du catalogue : "#RRGGBB", [r, g, b] ou rien (blanc).
static func _couleur(v) -> Color:
	if v is String and v != "":
		return Color.html(v)
	if v is Array and v.size() >= 3:
		return Color(float(v[0]), float(v[1]), float(v[2]))
	return Color.WHITE


## Moitiés de maillage déjà coupées, par maillage et hauteur de coupe : [bas, haut] (ArrayMesh ou null).
static var _coupes := {}


## Coupe un modèle du catalogue (la racine rendue par instancier) en deux, à la hauteur relative « coupe »
## (0 = sol, 1 = sommet) : les triangles dont le centre est au-dessus passent dans un pivot posé sur l'arête
## arrière (−Z) à cette hauteur. Rend ce pivot, ou null s'il n'y a rien à couper. Sert aux coffres (SUIVI P-173) :
## un modèle Meshy est d'un seul morceau, et le couvercle doit pouvoir s'ouvrir (rotation.x négative).
static func separer_couvercle(racine: Node3D, coupe: float) -> Node3D:
	var b := englobant(racine.get_child(0) as Node3D)
	if b.size.y <= 0.001:
		return null
	var y_coupe := b.position.y + b.size.y * clampf(coupe, 0.05, 0.95)
	var pivot := Node3D.new()
	pivot.name = "Charniere"
	pivot.position = Vector3(b.get_center().x, y_coupe, b.position.z)
	var vers_pivot := pivot.transform.affine_inverse()
	var a_couvercle := false
	for n in racine.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var t := _transform_vers(mi, racine)
		var moities := _couper(mi.mesh, t, y_coupe)
		if moities[1] == null:
			continue
		var haut := MeshInstance3D.new()
		haut.mesh = moities[1]
		haut.transform = vers_pivot * t
		haut.material_override = mi.material_override
		haut.cast_shadow = mi.cast_shadow
		haut.visibility_range_begin = mi.visibility_range_begin
		haut.visibility_range_begin_margin = mi.visibility_range_begin_margin
		haut.visibility_range_end = mi.visibility_range_end
		haut.visibility_range_end_margin = mi.visibility_range_end_margin
		haut.lod_bias = mi.lod_bias
		for s in mini(mi.get_surface_override_material_count(), haut.get_surface_override_material_count()):
			haut.set_surface_override_material(s, mi.get_surface_override_material(s))
		pivot.add_child(haut)
		a_couvercle = true
		if moities[0] == null:
			mi.visible = false
		else:
			var matieres: Array = []
			for s in mi.get_surface_override_material_count():
				matieres.append(mi.get_surface_override_material(s))
			mi.mesh = moities[0]
			for s in mini(matieres.size(), mi.get_surface_override_material_count()):
				mi.set_surface_override_material(s, matieres[s])
	if not a_couvercle:
		pivot.free()
		return null
	racine.add_child(pivot)
	return pivot


## Les deux moitiés d'un maillage (repère « t » vers la racine), coupé à y_coupe ; mises en cache.
## Les sommets restent partagés : seule la liste des triangles change.
static func _couper(mesh: Mesh, t: Transform3D, y_coupe: float) -> Array:
	var cle := "%d|%.3f|%s" % [mesh.get_instance_id(), y_coupe, str(t)]
	if _coupes.has(cle):
		return _coupes[cle]
	var bas := ArrayMesh.new()
	var haut := ArrayMesh.new()
	var n_bas := 0
	var n_haut := 0
	for s in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var tableaux := mesh.surface_get_arrays(s)
		var sommets: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = tableaux[Mesh.ARRAY_INDEX] if tableaux[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if indices.is_empty():
			indices.resize(sommets.size())
			for i in sommets.size():
				indices[i] = i
		var i_bas := PackedInt32Array()
		var i_haut := PackedInt32Array()
		for k in range(0, indices.size() - 2, 3):
			var y := ((t * sommets[indices[k]]).y + (t * sommets[indices[k + 1]]).y + (t * sommets[indices[k + 2]]).y) / 3.0
			var cible := i_haut if y > y_coupe else i_bas
			cible.append(indices[k])
			cible.append(indices[k + 1])
			cible.append(indices[k + 2])
		n_bas += i_bas.size()
		n_haut += i_haut.size()
		var mat := mesh.surface_get_material(s)
		# Une moitié sans triangle sur cette surface en garde un vide (0, 0, 0) : les numéros de surface
		# restent alignés avec les matières posées par styliser (set_surface_override_material).
		for paire in [[bas, i_bas], [haut, i_haut]]:
			if (paire[1] as PackedInt32Array).is_empty():
				paire[1] = PackedInt32Array([0, 0, 0])
			var copie := tableaux.duplicate()
			copie[Mesh.ARRAY_INDEX] = paire[1]
			(paire[0] as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, copie)
			(paire[0] as ArrayMesh).surface_set_material((paire[0] as ArrayMesh).get_surface_count() - 1, mat)
	var r := [bas if n_bas > 0 else null, haut if n_haut > 0 else null]
	_coupes[cle] = r
	return r


## Boîte englobante de tous les maillages, dans l'espace du parent de « n ».
static func englobant(n: Node3D) -> AABB:
	var boite := AABB()
	var premiere := true
	var base := n.get_parent() as Node3D
	var inverse := base.global_transform.affine_inverse() if base and base.is_inside_tree() else Transform3D.IDENTITY
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var t := _transform_vers(m, base)
		var b := t * m.mesh.get_aabb()
		boite = b if premiere else boite.merge(b)
		premiere = false
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var b := _transform_vers(n, base) * (n as MeshInstance3D).mesh.get_aabb()
		boite = b if premiere else boite.merge(b)
	return boite


## P-243 : contour du pied d'un arbre (tronc, racines hautes), pour une collision qui suit le tronc visible : un tronc
## Meshy creux et large (arbre mort du Bois) dépassait de plus d'un mètre le cylindre de 0,25 m, et le héros y
## entrait. Pour chaque secteur de 22,5° autour de l'axe (l'origine de « racine »), le sommet le plus éloigné entre
## 0,05 et 1,9 m au-dessus du sol et à moins de « rayon_max » de l'axe ; chacun est posé en bas (0) et en haut (2 m)
## d'un prisme, dans le repère du parent de « racine » (son échelle propre comprise). Les paliers de détail ne comptent
## pas. Les sommets d'un fichier ne sont lus qu'une fois (au plus ~20 000, un sur n) : ensuite, un arbre du même
## modèle ne coûte presque rien. Rend un tableau vide si moins de 3 secteurs ont un tronc.
const SECTEURS_PIED := 16
const TRANCHES_PIED := 24
static var _pieds := {}
static func contour_pied(racine: Node3D, rayon_max: float) -> PackedVector3Array:
	var maillages: Array = []
	var cle := ""
	for mi in racine.find_children("*", "MeshInstance3D", true, false):
		var palier := false
		var x: Node = mi
		while x != racine and x != null:
			if str(x.name).begins_with("Palier"):
				palier = true
			x = x.get_parent()
		var m := (mi as MeshInstance3D).mesh
		if palier or m == null:
			continue
		var t := _transform_vers(mi as Node3D, racine)
		maillages.append([t, m])
		cle += "%d %s;" % [m.get_instance_id(), str(t)]
	var e := racine.transform.basis.get_scale().y
	if maillages.is_empty() or e <= 0.0:
		return PackedVector3Array()
	# Dans le repère de « racine » : la bande et le rayon voulus, divisés par son échelle propre.
	cle += "%.3f" % (rayon_max / e)
	var cellules: Dictionary = _pieds.get(cle, {})
	if not _pieds.has(cle):
		var total := 0
		for paire in maillages:
			for s in (paire[1] as Mesh).get_surface_count():
				total += (paire[1] as Mesh).surface_get_array_len(s)
		var pas := maxi(1, total / 20000)
		var r_max := rayon_max / e
		var tranche := 2.0 / e / TRANCHES_PIED
		for paire in maillages:
			var t: Transform3D = paire[0]
			var m: Mesh = paire[1]
			for s in m.get_surface_count():
				var sommets: PackedVector3Array = m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
				for i in range(0, sommets.size(), pas):
					var p: Vector3 = t * sommets[i]
					var k := floori(p.y / tranche)
					if k < 0 or k >= TRANCHES_PIED:
						continue
					var d := Vector2(p.x, p.z)
					var r := d.length()
					if r > r_max or r < 0.001:
						continue
					var c := Vector2i(int(posmod(floori(d.angle() / TAU * SECTEURS_PIED), SECTEURS_PIED)), k)
					if r > (cellules.get(c, Vector3.ZERO) as Vector3).length():
						cellules[c] = p
		_pieds[cle] = cellules
	var loin: Array = []
	loin.resize(SECTEURS_PIED)
	loin.fill(Vector2.ZERO)
	for c in cellules:
		var p: Vector3 = racine.transform * (cellules[c] as Vector3)
		if p.y < 0.05 or p.y > 1.9:
			continue
		var d := Vector2(p.x - racine.position.x, p.z - racine.position.z)
		if d.length() > (loin[(c as Vector2i).x] as Vector2).length():
			loin[(c as Vector2i).x] = d
	var points := PackedVector3Array()
	for d in loin:
		if (d as Vector2).length() > 0.0:
			points.append(Vector3(d.x + racine.position.x, 0.0, d.y + racine.position.z))
			points.append(Vector3(d.x + racine.position.x, 2.0, d.y + racine.position.z))
	return points if points.size() >= 6 else PackedVector3Array()


## Transformation d'un nœud vers l'espace de « base », sans passer par l'arbre de scène.
static func _transform_vers(n: Node3D, base: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var x: Node = n
	while x != null and x != base:
		if x is Node3D:
			t = (x as Node3D).transform * t
		x = x.get_parent()
	return t
