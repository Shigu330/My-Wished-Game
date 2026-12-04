extends SceneTree
## Inventaire des modèles de l'étage 1 (SUIVI P-173) : dans chaque lieu construit, ce qui s'affiche avec une forme
## simple (boîte, cylindre, prisme, sphère, capsule) ou avec un ancien modèle alors qu'un modèle Meshy existe.
## Outil de mesure (pas un test) ; le test qui le garde est tests/test_modeles_meshy_partout.gd.
## Lancer : godot --headless --path . -s tests/inventaire_modeles.gd  (avec les modèles Meshy présents).
## Écrit une ligne « INV » par trouvaille : lieu, catégorie, objet, source, nombre.

const LIEUX := [
	"res://scenes/zones/souchebrune.tscn", "res://scenes/test/scene_test.tscn", "res://scenes/zones/route.tscn",
	"res://scenes/zones/poste.tscn", "res://scenes/zones/clairiere.tscn", "res://scenes/zones/etang.tscn",
	"res://scenes/zones/sauvage/etage_1_fourres.tscn", "res://scenes/zones/sauvage/etage_1_taillis.tscn",
	"res://scenes/zones/sauvage/etage_1_combe.tscn", "res://scenes/zones/sauvage/etage_1_vergers.tscn",
	"res://scenes/zones/sauvage/etage_1_aulnes.tscn", "res://scenes/zones/sauvage/etage_1_bosquet.tscn",
	"res://scenes/zones/montee.tscn",
]

var P
var _i := 0
var _n := 0
var _zone: Node3D = null


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true


func _process(_d: float) -> bool:
	_n += 1
	if _zone == null:
		if _i >= LIEUX.size():
			print("INV : FINI")
			quit()
			return false
		P.zone = LIEUX[_i]
		_zone = load(LIEUX[_i]).instantiate()
		root.add_child(_zone)
		_n = 0
		return false
	if _n < 4:
		return false
	for l in inventaire(_zone):
		print("INV\t%s" % "\t".join(l))
	if OS.get_environment("INV_DETAIL") == "1":
		for l in detail_formes(_zone):
			print("FORME\t%s" % "\t".join(l))
	_zone.queue_free()
	_zone = null
	_i += 1
	return false


## Le chemin d'un nœud dans la zone, en noms (sans les nœuds anonymes « @… »).
static func chemin(z: Node, n: Node) -> String:
	var parts: Array = []
	var x := n
	while x != null and x != z:
		var s := str(x.name)
		parts.push_front(s.get_slice("@", 0) if s.begins_with("@") else s)
		x = x.get_parent()
	return "/".join(parts)


## Vrai si le nœud est sous un modèle du catalogue (meta « modele ») ou un personnage.
static func sous_modele(z: Node, n: Node) -> bool:
	var x := n.get_parent()
	while x != null and x != z:
		if x.has_meta("modele") or str(x.name) == "Personnage" or str(x.scene_file_path) != "":
			return true
		x = x.get_parent()
	return false


## Le fichier d'où vient un modèle posé (premier descendant instancié d'un fichier), "" sinon.
static func fichier_de(n: Node) -> String:
	if str(n.scene_file_path) != "":
		return str(n.scene_file_path)
	for c in n.find_children("*", "", true, false):
		if str(c.scene_file_path) != "":
			return str(c.scene_file_path)
	return ""


static func inventaire(z: Node3D) -> Array:
	var Meshy = load("res://scripts/monde/meshy.gd")
	var lieu := str(z.scene_file_path).get_file().get_basename()
	var compte := {}
	var ajouter := func(cle: Array) -> void:
		var k := "\t".join(cle)
		compte[k] = int(compte.get(k, 0)) + 1
	for n in z.find_children("*", "", true, false):
		# (a) Formes simples hors de tout modèle.
		if n is MeshInstance3D and (n as MeshInstance3D).mesh is PrimitiveMesh and not sous_modele(z, n):
			var m: Mesh = (n as MeshInstance3D).mesh
			if m is PlaneMesh or m is QuadMesh or m is RibbonTrailMesh or m is TubeTrailMesh:
				continue
			var parent := n.get_parent()
			var groupe := str(parent.name) if parent != z else str(n.name)
			ajouter.call([lieu, "forme_simple", groupe.get_slice("@", 0) if groupe.begins_with("@") else groupe, m.get_class()])
		# (b) Modèles du catalogue : Meshy ou ancien pack.
		if n.has_meta("modele"):
			var cle := str(n.get_meta("modele"))
			var f := fichier_de(n)
			var a_meshy: bool = not Meshy.entree("modeles", cle).is_empty()
			if f.contains("/meshy/"):
				ajouter.call([lieu, "meshy", cle, "meshy"])
			elif a_meshy:
				ajouter.call([lieu, "ancien_avec_meshy", cle, f])
			else:
				ajouter.call([lieu, "ancien_sans_meshy", cle, f])
		# (c) Personnages (habitants) : Meshy, VRM ou capsule.
		if str(n.name) == "Personnage" and n is Node3D:
			var f := fichier_de(n)
			ajouter.call([lieu, "personnage", chemin(z, n.get_parent()).get_slice("/", 0), "meshy" if f.contains("/meshy/") else f])
		if n.get("se_tourne") == true and n.get("visuel") == null:
			ajouter.call([lieu, "capsule", str(n.get("nom")), "capsule"])
	var r: Array = []
	for k in compte:
		var l: Array = Array(k.split("\t"))
		l.append(str(compte[k]))
		r.append(l)
	r.sort()
	return r


## Détail des formes simples : un groupe = le parent anonyme qui les porte (un objet composé), avec sa position,
## sa taille, la couleur de sa première matière et les indices voisins (métas, étiquettes, nom des corps).
static func detail_formes(z: Node3D) -> Array:
	var lieu := str(z.scene_file_path).get_file().get_basename()
	var groupes := {}
	for n in z.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not (mi.mesh is PrimitiveMesh) or sous_modele(z, mi) or mi.mesh is PlaneMesh or mi.mesh is QuadMesh:
			continue
		var g: Node = mi.get_parent()
		if g == z or not str(g.name).begins_with("@"):
			g = mi
		if not groupes.has(g):
			groupes[g] = []
		groupes[g].append(mi)
	var r: Array = []
	for g in groupes:
		var boite := AABB()
		var premiere := true
		var formes := {}
		var couleur := ""
		for mi in groupes[g]:
			var b: AABB = mi.global_transform * mi.get_aabb()
			boite = b if premiere else boite.merge(b)
			premiere = false
			formes[mi.mesh.get_class().replace("Mesh", "")] = int(formes.get(mi.mesh.get_class().replace("Mesh", ""), 0)) + 1
			if couleur == "":
				var m = mi.material_override if mi.material_override else mi.mesh.surface_get_material(0)
				if m is StandardMaterial3D:
					couleur = (m as StandardMaterial3D).albedo_color.to_html(false)
		var indices: Array = []
		var x: Node = g
		while x != null and x != z and indices.size() < 3:
			if not str(x.name).begins_with("@"):
				indices.append(str(x.name))
			for k in x.get_meta_list():
				indices.append("meta:" + str(k))
			x = x.get_parent()
		for c in g.get_parent().get_children() if g.get_parent() else []:
			if c is Label3D:
				indices.append("etiq:" + (c as Label3D).text.get_slice("
", 0))
			elif c is CollisionObject3D and not str(c.name).begins_with("@"):
				indices.append("corps:" + str(c.name))
		var p: Vector3 = boite.get_center()
		r.append([lieu, "%d,%d,%d" % [roundi(p.x), roundi(p.y), roundi(p.z)], "%.1fx%.1fx%.1f" % [boite.size.x, boite.size.y, boite.size.z],
			str(formes).replace(" ", ""), couleur, ",".join(indices)])
	r.sort_custom(func(a, b): return a[2] > b[2])
	return r
