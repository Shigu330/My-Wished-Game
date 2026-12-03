extends SceneTree
## Correction P-161 (03/12) : un tronçon chargé en marchant se bâtit sur plusieurs images (zone_base.souffler),
## caché et sans jeu tant qu'il n'est pas fini (etage.gd › _chantiers). Avant, tout se faisait en une image :
## 140 à 320 ms d'à-coup dès que le héros arrivait à 32 m d'un tronçon.
## Vérifie, à l'étage 1, sur la clairière (bois, sentiers, groupes de la disposition, relief) puis sur le bois :
## - pendant la construction, le tronçon est caché, ne joue pas (ni collisions, ni rencontres) et n'est pas
##   dans les tronçons chargés (minimap, retours de combat) ;
## - la construction prend plusieurs images, puis le tronçon apparaît et joue ;
## - fini, il est identique à un tronçon bâti d'un coup : mêmes nœuds (type, place, taille), même carte ;
## - pressé (le héros approche), il finit tout à l'image suivante, visible et jouable tout de suite.
## Lancer : godot --headless --path . -s tests/test_construction_etalee.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const TRONCONS := ["clairiere", "bois"]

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
	var lignes: Array = []
	for x in n.find_children("*", "", true, false):
		var l := x.get_class()
		if x is Node3D:
			var t: Transform3D = inv * (x as Node3D).global_transform
			l += " %s %s %s" % [str(t.origin.snapped(Vector3.ONE * 0.001)), str(t.basis.get_scale().snapped(Vector3.ONE * 0.001)),
				str(t.basis.get_euler().snapped(Vector3.ONE * 0.001))]
			l += " vis" if (x as Node3D).visible else " cache"
		if x is CollisionObject3D:
			l += " couche %d" % (x as CollisionObject3D).collision_layer
		if x is MeshInstance3D and (x as MeshInstance3D).mesh:
			l += " maillage %d" % (x as MeshInstance3D).mesh.get_surface_count()
		lignes.append(l)
	lignes.sort()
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


func _derouler() -> void:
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
		if not _pret.is_empty():
			var emp_b: Array = _pret[0][1]
			var diff: Array = []
			for k in 3:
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
