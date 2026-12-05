extends SceneTree
## Correction P-161 (03/12) : un tronçon chargé en marchant se bâtit sur plusieurs images (zone_base.souffler),
## caché et sans jeu tant qu'il n'est pas fini (etage.gd › _chantiers). Avant, tout se faisait en une image :
## 140 à 320 ms d'à-coup dès que le héros arrivait à 32 m d'un tronçon.
## Vérifie, à l'étage 1, sur la clairière (bois, sentiers, groupes de la disposition, relief) puis sur le bois :
## - pendant la construction, le tronçon est caché, ne joue pas (ni collisions, ni rencontres) et n'est pas
##   dans les tronçons chargés (minimap, retours de combat) ;
## - la construction prend plusieurs images, puis le tronçon apparaît et joue ;
## - fini, il est identique à un tronçon bâti d'un coup : mêmes nœuds (type, place, taille), même carte ;
##   place, taille et angles comparés avec une tolérance motivée (P-172, voir TOLERANCES), bien sous ce qui se voit ;
## - pressé (le héros approche), il finit tout à l'image suivante, visible et jouable tout de suite.
## Lancer : godot --headless --path . -s tests/test_construction_etalee.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

## La Route (P-169, 05/12) : son décor coûtait 52 à 55 ms en une image, soldat et marchand compris.
const TRONCONS := ["clairiere", "bois", "route"]

var ok := 0
var echecs: PackedStringArray = []
var P
var _pret: Array = []


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _initialize() -> void:
	var O = load("res://scripts/systeme/options.gd")
	O.sans_ecriture = true
	O._lu = true
	O._valeurs = O.DEFAUTS.duplicate(true)
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	P.equipe = ["kael"]
	P.sans_rencontres = true
	load("res://scripts/systeme/donnees.gd").assurer()
	create_timer(240.0, true, false, true).timeout.connect(func():
		print("ÉCHEC  garde-fou : test interrompu au bout de 240 s")
		quit(1))
	_derouler.call_deferred()


## Le tronçon tel qu'il est bâti : chaque nœud (type, place et taille par rapport au tronçon, visible ou non,
## collisions), triés ; plus la carte (minimap) et les emprises. Les noms automatiques (@Node@123) changent
## d'une instance à l'autre : on ne les compare pas.
static func empreinte(n: Node3D) -> Array:
	var inv := n.global_transform.affine_inverse()
	var lignes: Array = noeuds(n)
	lignes.sort_custom(func(a, b): return a[0] < b[0])
	# Dans la carte et les emprises, un nœud se compare par son type et sa place, un nom automatique par « @ ».
	var carte: Array = n.carte.map(func(e):
		var d: Dictionary = e.duplicate()
		if d.get("noeud") is Node3D:
			d["noeud"] = "%s %s" % [d.noeud.get_class(), str((inv * (d.noeud as Node3D).global_transform).origin.snapped(Vector3.ONE * 0.001))]
		return str(d))
	carte.sort()
	var emp: Array = n.emprises.map(func(e):
		var nom := str(e.get("nom"))
		return "%s %s %.3f" % ["@" if nom.begins_with("@") else nom, str((e.pos as Vector3).snapped(Vector3.ONE * 0.001)), float(e.rayon)])
	emp.sort()
	return [lignes, carte, emp]


## Chaque nœud du tronçon : [clé, nombres]. La clé dit ce qui doit être exactement pareil (type, visible ou non,
## couche de collision, nombre de surfaces) ; les nombres (place, taille, angles par rapport au tronçon) se
## comparent avec une tolérance (P-172, voir TOLERANCES).
static func noeuds(n: Node3D) -> Array:
	var inv := n.global_transform.affine_inverse()
	var r: Array = []
	for x in n.find_children("*", "", true, false):
		var cle := x.get_class()
		var nombres := PackedFloat64Array()
		# P-169 : ce qu'un squelette porte (os, objet tenu en main) suit l'animation du moment, pas la construction :
		# sans les fichiers Meshy, les habitants de la Route sont des modèles de repli animés. On compare son type et
		# sa visibilité, pas sa pose ; le personnage lui-même reste comparé à sa place.
		if x is Node3D and _porte_par_squelette(x, n):
			cle += " vis" if (x as Node3D).visible else " cache"
		elif x is Node3D:
			var t: Transform3D = inv * (x as Node3D).global_transform
			var e := t.basis.get_scale()
			var a := t.basis.get_euler()
			nombres = PackedFloat64Array([t.origin.x, t.origin.y, t.origin.z, e.x, e.y, e.z, a.x, a.y, a.z])
			cle += " vis" if (x as Node3D).visible else " cache"
		if x is CollisionObject3D:
			cle += " couche %d" % (x as CollisionObject3D).collision_layer
		if x is MeshInstance3D and (x as MeshInstance3D).mesh:
			cle += " maillage %d" % (x as MeshInstance3D).mesh.get_surface_count()
		r.append([cle, nombres])
	return r


static func _porte_par_squelette(x: Node, racine: Node) -> bool:
	var p := x.get_parent()
	while p != null and p != racine:
		if p is Skeleton3D:
			return true
		p = p.get_parent()
	return false


## Tolérances de la comparaison (P-172, 04/12). Le même tronçon bâti deux fois donne parfois des nombres qui ne
## diffèrent qu'au dernier chiffre d'un calcul en flottants simples (vu : une échelle de 94,08701 contre 94,08801,
## écart relatif 1,1e-5, que l'arrondi au millième faisait tomber de part et d'autre). On tolère :
## - place : 0,5 mm (un nœud déplacé de 1 mm ou plus est toujours une différence) ;
## - taille : 2e-5 en relatif, soit 0,002 % (une taille changée de 0,01 % ou plus est toujours une différence) ;
## - angles : 1e-4 rad (0,006°).
const TOLERANCES := {"place": 0.0005, "taille_rel": 0.00002, "angle": 0.0001}


static func memes_nombres(a: PackedFloat64Array, b: PackedFloat64Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		var ecart := absf(a[i] - b[i])
		if i < 3 and ecart > TOLERANCES.place:
			return false
		if i >= 3 and i < 6 and ecart > TOLERANCES.taille_rel * maxf(absf(a[i]), absf(b[i])):
			return false
		if i >= 6:
			# Angles : même angle à 2π près.
			ecart = absf(angle_difference(a[i], b[i]))
			if ecart > TOLERANCES.angle:
				return false
	return true


## Les nœuds de « a » sans jumeau dans « b » (même clé, nombres dans la tolérance), puis ceux de « b » sans jumeau.
static func differences(a: Array, b: Array) -> Array:
	var restants := {}
	for e in b:
		if not restants.has(e[0]):
			restants[e[0]] = []
		restants[e[0]].append(e[1])
	var seuls: Array = []
	for e in a:
		var liste: Array = restants.get(e[0], [])
		var trouve := -1
		for i in liste.size():
			if memes_nombres(e[1], liste[i]):
				trouve = i
				break
		if trouve == -1:
			seuls.append("%s %s / —" % [e[0], str(e[1])])
		else:
			liste.remove_at(trouve)
	for cle in restants:
		for nb in restants[cle]:
			seuls.append("— / %s %s" % [cle, str(nb)])
	return seuls


## Deux nœuds faits ici, pour juger la comparaison elle-même (P-172).
func _paire(place_b: Vector3, taille_b: float, angle_b := 0.0) -> Array:
	var r: Array = []
	for i in 2:
		var racine := Node3D.new()
		var x := MeshInstance3D.new()
		var y := Node3D.new()
		racine.add_child(x)
		racine.add_child(y)
		x.position = Vector3(1, 2, 3) if i == 0 else place_b
		x.scale = Vector3.ONE * (94.08701 if i == 0 else taille_b)
		x.rotation.y = 0.5 if i == 0 else 0.5 + angle_b
		y.position = Vector3(-4, 0, 7)
		root.add_child(racine)
		r.append(noeuds(racine))
		racine.free()
	return r


func _tests_tolerance() -> void:
	var p := _paire(Vector3(1, 2, 3), 94.08801)
	verifier("Comparaison : 94,08701 contre 94,08801 (écart d'arrondi vu le 03/12) est la même taille",
		differences(p[0], p[1]).is_empty(), str(differences(p[0], p[1])))
	p = _paire(Vector3(1, 2, 3), 94.08701)
	p[1].reverse()
	verifier("Comparaison : l'ordre des nœuds ne compte pas", differences(p[0], p[1]).is_empty(), str(differences(p[0], p[1])))
	p = _paire(Vector3(1.001, 2, 3), 94.08701)
	verifier("Comparaison : un nœud déplacé de 1 mm est une différence", differences(p[0], p[1]).size() == 2,
		str(differences(p[0], p[1])))
	p = _paire(Vector3(1, 2, 3), 94.08701 * 1.0001)
	verifier("Comparaison : une taille changée de 0,01 % est une différence", differences(p[0], p[1]).size() == 2,
		str(differences(p[0], p[1])))
	p = _paire(Vector3(1, 2, 3), 94.08701, 0.001)
	verifier("Comparaison : un angle changé de 0,06° est une différence", differences(p[0], p[1]).size() == 2,
		str(differences(p[0], p[1])))


func _derouler() -> void:
	_tests_tolerance()
	# Un étage 1 sans son _ready (ni héros, ni préchauffage des modèles en arrière-plan) : seuls ses tronçons
	# servent ici, bâtis à la main.
	var source := GDScript.new()
	source.source_code = "extends \"res://scripts/monde/etage.gd\"
func _ready() -> void:
	_troncons = Etages.troncons(id_etage)
"
	source.reload()
	var et: Node3D = source.new()
	et.id_etage = "etage_1"
	root.add_child(et)
	await process_frame
	if et._troncons.is_empty() or not et.has_method("troncon_construit"):
		verifier("L'étage 1 a ses tronçons", false, str(et._troncons.size()))
		_finir()
		return
	et.troncon_pret.connect(func(n): _pret.append([n, empreinte(n)]))
	for id in TRONCONS:
		if et._charges.has(id):
			et._retirer(id)
		await process_frame
		var t: Dictionary = et._troncon(id)
		var scene: PackedScene = load(t.scene)
		# 1. Bâti d'un coup, comme avant (arrivée, téléportation) : fini au retour de l'appel.
		var a: Node3D = et._instancier(id, scene)
		var emp_a := empreinte(a)
		var nb_a := a.find_children("*", "", true, false).size()
		et._retirer(id)
		await process_frame
		# 2. Bâti en marchant : plusieurs images, caché et sans jeu jusqu'au bout.
		_pret.clear()
		var b: Node3D = et._instancier(id, scene, true)
		verifier("%s en construction : caché, sans jeu, hors des tronçons chargés (minimap, combats)" % id,
			not b.visible and b.process_mode == Node.PROCESS_MODE_DISABLED and et._chantiers.has(id) and not et._charges.has(id)
				and not et.zones_carte().has(b),
			"visible %s, mode %d, chantier %s, chargé %s" % [str(b.visible), b.process_mode, str(et._chantiers.has(id)), str(et._charges.has(id))])
		var images := 0
		var dans_physique := -1
		var touches := -1
		var presents := 0
		while _pret.is_empty() and images < 900:
			await process_frame
			images += 1
			if images == 3 and _pret.is_empty():
				# En pleine construction : ni mur ni zone de rencontre ne doivent exister pour la physique.
				await physics_frame
				dans_physique = _dans_physique(b).size()
				presents = b.find_children("*", "CollisionObject3D", true, false).size()
				touches = _sondes(et, b)
			if _pret.is_empty() and (b.visible or et._charges.has(id)):
				break
		verifier("%s en construction : murs et zones de rencontre hors de la physique (rien ne bloque ni ne déclenche)" % id,
			presents > 0 and dans_physique == 0 and touches == 0, "%d objets déjà posés, %d dans l'espace physique, %d touchés par les sondes" % [presents, dans_physique, touches])
		await physics_frame
		print("       physique de %s en construction : %d objets de collision posés, %d dans l'espace, %d sondes touchées ; une fois bâti : %d dans l'espace, %d sondes"
			% [id, presents, dans_physique, touches, _dans_physique(b).size(), _sondes(et, b)])
		verifier("%s une fois bâti : murs et zones de rencontre de retour dans la physique" % id,
			not _pret.is_empty() and _dans_physique(b).size() > 0 and _sondes(et, b) > 0, "%d objets, %d touchés" % [_dans_physique(b).size(), _sondes(et, b)])
		verifier("%s bâti en marchant : sur plusieurs images, puis visible et jouable" % id,
			not _pret.is_empty() and images > 3 and b.visible and b.process_mode == Node.PROCESS_MODE_INHERIT and et._charges.get(id) == b,
			"%d images, prêt %s" % [images, str(not _pret.is_empty())])
		if id == "route":
			verifier("Route bâtie en marchant : son décor se pose sur plusieurs images (avant : 52 à 55 ms en une seule)",
				b.images_decor >= 2, "%d image(s)" % b.images_decor)
		if not _pret.is_empty():
			var emp_b: Array = _pret[0][1]
			var diff: Array = differences(emp_a[0], emp_b[0]).slice(0, 3)
			for k in [1, 2]:
				if emp_a[k] != emp_b[k]:
					for i in maxi(emp_a[k].size(), emp_b[k].size()):
						var la: String = emp_a[k][i] if i < emp_a[k].size() else "—"
						var lb: String = emp_b[k][i] if i < emp_b[k].size() else "—"
						if la != lb:
							diff.append("%s / %s" % [la, lb])
							break
			verifier("%s bâti en marchant est identique au chargement d'un coup (%d nœuds, carte, emprises)" % [id, nb_a],
				diff.is_empty() and emp_a[0].size() == emp_b[0].size(),
				"%d / %d nœuds ; %s" % [emp_a[0].size(), emp_b[0].size(), str(diff)])
		et._retirer(id)
		await process_frame
	# 3. Pressé (héros à 12 m) : la construction accélère, toujours cachée et sans jeu jusqu'au bout.
	var id_p: String = TRONCONS[1]
	_pret.clear()
	var lent: Node3D = et._instancier(id_p, load(et._troncon(id_p).scene), true)
	var images_lent := 0
	while _pret.is_empty() and images_lent < 900:
		await process_frame
		images_lent += 1
	et._retirer(id_p)
	await process_frame
	_pret.clear()
	var c: Node3D = et._instancier(id_p, load(et._troncon(id_p).scene), true)
	await process_frame
	et._presser(c)
	var cache_tout_du_long := true
	var images_p := 0
	while _pret.is_empty() and images_p < 900:
		await process_frame
		images_p += 1
		if _pret.is_empty() and (c.visible or c.process_mode != Node.PROCESS_MODE_DISABLED):
			cache_tout_du_long = false
	print("       pressé : %s fini en %d images (%d sans presser)" % [id_p, images_p, images_lent])
	verifier("Pressé (héros à 12 m), le tronçon reste caché et sans jeu jusqu'au bout", cache_tout_du_long and not _pret.is_empty())
	verifier("Pressé, il finit en moins d'images qu'au rythme normal", images_p < images_lent, "%d contre %d" % [images_p, images_lent])
	verifier("Pressé, il passe ensuite dans les tronçons chargés (minimap), visible et jouable",
		et._charges.get(id_p) == c and et.zones_carte().has(c) and c.visible and c.process_mode == Node.PROCESS_MODE_INHERIT)
	et._retirer(id_p)
	await process_frame
	# 4. Héros dedans : le reste se bâtit d'un coup, comme avant (visible et jouable tout de suite).
	_pret.clear()
	var u: Node3D = et._instancier(id_p, load(et._troncon(id_p).scene), true)
	await process_frame
	et._finir_d_un_coup(u)
	var tout_de_suite: bool = u.visible and u.process_mode == Node.PROCESS_MODE_INHERIT
	var images_u := 0
	while _pret.is_empty() and images_u < 30:
		await process_frame
		images_u += 1
	verifier("Héros dedans, un tronçon en construction est visible et jouable tout de suite, et fini à l'image suivante",
		tout_de_suite and not _pret.is_empty() and images_u <= 1, "visible et jouable %s, fini en %d image(s)" % [str(tout_de_suite), images_u])
	verifier("Héros dedans, il passe dans les tronçons chargés (minimap)", et._charges.get(id_p) == u and et.zones_carte().has(u))
	_finir()


## Les objets de collision (murs, obstacles, zones de rencontre) du tronçon qui sont dans un espace physique.
func _dans_physique(n: Node) -> Array:
	var dedans: Array = []
	for o in n.find_children("*", "CollisionObject3D", true, false):
		var espace: RID = PhysicsServer3D.area_get_space(o.get_rid()) if o is Area3D else PhysicsServer3D.body_get_space(o.get_rid())
		if espace.is_valid():
			dedans.append(o)
	return dedans


## Sondes : un point au centre de chaque forme de collision du tronçon (40 au plus) ; combien touchent
## un objet du tronçon (corps ou zone) ?
func _sondes(et: Node3D, n: Node) -> int:
	var etat := et.get_world_3d().direct_space_state
	var touches := 0
	var formes := n.find_children("*", "CollisionShape3D", true, false)
	for f in formes.slice(0, 40):
		var q := PhysicsPointQueryParameters3D.new()
		q.position = f.global_position
		q.collide_with_areas = true
		for r in etat.intersect_point(q, 8):
			if r.collider is Node and n.is_ancestor_of(r.collider):
				touches += 1
				break
	return touches


func _finir() -> void:
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)
