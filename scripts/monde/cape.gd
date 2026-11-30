extends MeshInstance3D
## Cape en tissu d'un personnage (forme « cape » de donnees/apparences.json).
##
## Le maillage est fabriqué ici : une étoffe épaisse, arrondie autour du dos, qui s'évase
## vers le bas, avec des plis réguliers et un ourlet un peu irrégulier. Elle bouge au vent
## (shaders/cape.gdshader) et se soulève derrière le porteur quand il court : ce script mesure
## sa vitesse et la passe au shader (« elan »).
##
## forme.cape = [largeur au col, largeur à l'ourlet, longueur], en mètres.
## Réglages facultatifs de l'accessoire : « plis » (nombre), « profondeur_plis », « evasement »
## (écart du bas par rapport au dos), « arrondi » (rayon autour du dos), « epaisseur »,
## « couleur », « doublure » (couleur intérieure), « lisere » (couleur d'un liseré près du bas).
## L'origine est au milieu du col ; la cape pend vers -Y, l'arrière est vers -Z.
##
## Collisions : le tissu ne traverse pas le porteur. À chaque image, des capsules suivent ses
## os (torse, épaules, bras, cuisses, tibias) et le shader en repousse l'étoffe, toujours par
## l'arrière. Les capsules du torse sont aplaties vers l'arrière (section elliptique : le dos est
## plus près de la colonne que les flancs ne le sont), pour que la cape se pose sur le dos.
## Réglages : « corps » (multiplie tous les rayons, 1 par défaut) et « marge » (mètres ajoutés à
## chaque rayon, 0.015 par défaut).

const SHADER_CAPE := preload("res://shaders/cape.gdshader")
const SHADER_CONTOUR_CAPE := preload("res://shaders/cape_contour.gdshader")
const Donnees := preload("res://scripts/systeme/donnees.gd")

var _derniere := Vector3.ZERO
var _elan := 0.0
var _pret := false
# Aplomb : la cape suit le torse en tournant, mais pend toujours comme au repos (le tissu ne
# bascule pas vers le ciel quand le porteur se penche en avant pour courir).
var _base_locale := Basis()
var _inclinaison := 8.0
var _roulis := 0.0
var _porteur: Node3D
var _squelette: Skeleton3D
var _corps := 1.0
var _marge := 0.015
# [os de départ, os d'arrivée, rayon en mètres, rayon vers l'arrière (facultatif, = rayon sinon)] ;
# un os absent du modèle est sauté. Torse mesuré sur Kael (maillage skinné, repos et course) :
# dos à 0,11-0,13 m de l'axe des os, flancs à 0,13-0,15 m ; fesses à 0,12-0,13 m derrière la
# ligne des hanches.
const CAPSULES := [
	["Hips", "Spine", 0.15, 0.115], ["Spine", "Chest", 0.15, 0.115], ["Chest", "UpperChest", 0.15, 0.115],
	["UpperChest", "Neck", 0.14, 0.115], ["Chest", "Neck", 0.14, 0.115],
	["LeftUpperLeg", "RightUpperLeg", 0.2, 0.14],
	["LeftUpperArm", "RightUpperArm", 0.075],
	["LeftUpperArm", "LeftLowerArm", 0.07], ["RightUpperArm", "RightLowerArm", 0.07],
	["LeftLowerArm", "LeftHand", 0.09], ["RightLowerArm", "RightHand", 0.09],
	["LeftUpperLeg", "LeftLowerLeg", 0.085], ["RightUpperLeg", "RightLowerLeg", 0.085],
	["LeftLowerLeg", "LeftFoot", 0.065], ["RightLowerLeg", "RightFoot", 0.065],
]
const CAPSULES_MAX := 16
# Paires d'os retenues pour ce squelette : [idx a, idx b, rayon, rayon arrière].
var _paires: Array = []


static func creer(acc: Dictionary) -> MeshInstance3D:
	var f: Array = acc.get("forme", {}).get("cape", [0.34, 0.46, 0.6])
	var cape: MeshInstance3D = (load("res://scripts/monde/cape.gd") as GDScript).new()
	cape.name = str(acc.get("nom", "Cape"))
	cape.mesh = _maillage(float(f[0]), float(f[1]), float(f[2]), acc)
	var couleur := Donnees.couleur(acc.get("couleur"), Color(0.71, 0.28, 0.17))
	var m := ShaderMaterial.new()
	m.shader = SHADER_CAPE
	m.set_shader_parameter("couleur", couleur)
	m.set_shader_parameter("couleur_doublure", Donnees.couleur(acc.get("doublure"), couleur.darkened(0.45)))
	if acc.has("lisere"):
		m.set_shader_parameter("couleur_lisere", Donnees.couleur(acc.get("lisere"), Color(0.79, 0.66, 0.38)))
		m.set_shader_parameter("lisere", 1.0)
	var contour := ShaderMaterial.new()
	contour.shader = SHADER_CONTOUR_CAPE
	m.next_pass = contour
	cape.material_override = m
	# Le mouvement sort un peu de la boîte d'origine : on l'élargit pour ne pas la voir disparaître.
	cape.extra_cull_margin = 0.4
	# Inclinaison vers l'arrière de la cape qui pend (degrés) : réglage « inclinaison ».
	cape.set("_inclinaison", float(acc.get("inclinaison", 8.0)))
	cape.set("_roulis", float(acc.get("rotation", [0, 0, 0])[2]))
	cape.set("_corps", float(acc.get("corps", 1.0)))
	cape.set("_marge", float(acc.get("marge", 0.015)))
	var ep := float(acc.get("epaisseur", 0.012))
	m.set_shader_parameter("epaisseur_tissu", ep)
	contour.set_shader_parameter("epaisseur_tissu", ep)
	# Les collisions suivent l'animation : on les calcule après elle.
	cape.process_priority = 100
	return cape


## Cap (rotation autour de la verticale) d'une base : pris sur la ligne des épaules (axe X),
## qui reste horizontale même quand le torse se penche en avant.
static func _cap(b: Basis) -> float:
	var x := b.x
	return atan2(-x.z, x.x)


func _aplomb() -> void:
	var parent := get_parent() as Node3D
	if parent == null:
		return
	var rigide := parent.global_transform.basis.orthonormalized() * _base_locale
	var bas := (-rigide.y).normalized()
	# Cap du porteur (plus stable que celui du torse, qui se tord à la course) ; à défaut, celui du torse.
	var cap := _cap(_porteur.global_transform.basis) if is_instance_valid(_porteur) else _cap(rigide)
	# Base voulue : cap du porteur, tissu penché de « inclinaison » vers l'arrière, puis le
	# roulis de l'accessoire (rotation Z d'apparences.json, la cape un peu sur une épaule).
	var b := Basis(Vector3.UP, cap) * Basis(Vector3.RIGHT, deg_to_rad(_inclinaison)) * Basis(Vector3.BACK, deg_to_rad(_roulis))
	var gt := global_transform
	gt.basis = b.scaled(gt.basis.get_scale())
	global_transform = gt


func _process(delta: float) -> void:
	var p := global_position
	if not _pret:
		_base_locale = transform.basis.orthonormalized()
		# Le porteur : le premier ancêtre qui porte les animations (racine du personnage).
		var n := get_parent()
		while n != null and not n.has_meta("animations"):
			n = n.get_parent()
		_porteur = n as Node3D
		_preparer_collisions()
		_derniere = p
		_pret = true
		return
	_aplomb()
	var v := Vector2(p.x - _derniere.x, p.z - _derniere.z).length() / maxf(delta, 0.0001)
	_derniere = p
	# Marche ~2 m/s : la cape se décolle un peu ; course ~5 m/s : elle vole derrière.
	var cible := clampf((v - 0.3) / 5.0, 0.0, 1.0)
	_elan = lerpf(_elan, cible, clampf(delta * (4.0 if cible > _elan else 1.6), 0.0, 1.0))
	set_instance_shader_parameter("elan", _elan)
	_collisions()


func _preparer_collisions() -> void:
	var n := get_parent()
	while n != null and not n is Skeleton3D:
		n = n.get_parent()
	_squelette = n as Skeleton3D
	_paires.clear()
	if _squelette == null:
		return
	var chest_seul := _squelette.find_bone("UpperChest") == -1
	for c in CAPSULES:
		# Le segment Chest→Neck ne sert que si UpperChest manque (sinon doublon).
		if c[0] == "Chest" and c[1] == "Neck" and not chest_seul:
			continue
		var a := _squelette.find_bone(c[0])
		var b := _squelette.find_bone(c[1])
		if a == -1 or b == -1:
			continue
		if _paires.size() >= CAPSULES_MAX:
			push_warning("Cape : trop de capsules, %s→%s ignorée." % [c[0], c[1]])
			continue
		_paires.append([a, b, float(c[2]), float(c[3]) if c.size() > 3 else float(c[2])])


func _collisions() -> void:
	var m := material_override as ShaderMaterial
	if m == null or _squelette == null or _paires.is_empty():
		return
	# Des os vers l'espace de la cape (celui des sommets dans le shader).
	var vers_cape := global_transform.affine_inverse() * _squelette.global_transform
	var echelle := global_transform.basis.get_scale().x
	var pa := PackedVector3Array()
	var pb := PackedVector3Array()
	var pr := PackedFloat32Array()
	var prb := PackedFloat32Array()
	prb.resize(CAPSULES_MAX)
	pa.resize(CAPSULES_MAX)
	pb.resize(CAPSULES_MAX)
	pr.resize(CAPSULES_MAX)
	for k in _paires.size():
		var q: Array = _paires[k]
		pa[k] = vers_cape * _squelette.get_bone_global_pose(q[0]).origin
		pb[k] = vers_cape * _squelette.get_bone_global_pose(q[1]).origin
		pr[k] = (float(q[2]) * _corps + _marge) / maxf(echelle, 0.0001)
		prb[k] = (float(q[3]) * _corps + _marge) / maxf(echelle, 0.0001)
	for mat: ShaderMaterial in [m, m.next_pass as ShaderMaterial]:
		if mat == null:
			continue
		mat.set_shader_parameter("nb_capsules", _paires.size())
		mat.set_shader_parameter("capsule_a", pa)
		mat.set_shader_parameter("capsule_b", pb)
		mat.set_shader_parameter("capsule_r", pr)
		mat.set_shader_parameter("capsule_rb", prb)


## Position d'un point du tissu (u de gauche à droite, v du col à l'ourlet), face extérieure.
static func _point(u: float, v: float, haut: float, bas: float, longueur: float, r: Dictionary) -> Vector3:
	var largeur := lerpf(haut, bas, v)
	var x := (u - 0.5) * largeur
	# Arrondi autour du dos : les bords reviennent vers l'avant (+Z), le milieu reste derrière.
	var rayon: float = r.arrondi
	var angle := x / rayon
	var pos := Vector3(rayon * sin(angle), 0.0, rayon * (1.0 - cos(angle)))
	# L'étoffe s'écarte du dos en descendant, et se creuse en plis de plus en plus marqués.
	var pli := 0.5 - 0.5 * cos(u * TAU * r.plis)
	pos.z -= r.evasement * v * v + r.profondeur_plis * pli * (0.25 + 0.75 * v)
	# Ourlet un peu irrégulier, plus long au milieu du dos.
	var ourlet := (0.025 * sin(u * 23.0) + 0.04 * (1.0 - absf(u - 0.5) * 2.0)) * pow(v, 6.0)
	pos.y = -v * longueur - ourlet
	return pos


static func _maillage(haut: float, bas: float, longueur: float, acc: Dictionary) -> ArrayMesh:
	var mesh := _construire(haut, bas, longueur, acc, false)
	# Le sens des triangles décide de celui des normales : on vérifie au milieu du dos que la
	# face extérieure regarde bien vers l'arrière (-Z) ; sinon on refait le maillage à l'envers.
	var arrays := mesh.surface_get_arrays(0)
	var sommets: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normales: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var couleurs: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var cible := _point(0.5, 0.5, haut, bas, longueur, {"plis": float(acc.get("plis", 5)), "profondeur_plis": float(acc.get("profondeur_plis", 0.035)), "evasement": float(acc.get("evasement", 0.12)), "arrondi": float(acc.get("arrondi", 0.2))})
	var meilleur := -1
	var dist := INF
	for k in sommets.size():
		if couleurs[k].r < 0.5 and sommets[k].distance_to(cible) < dist:
			dist = sommets[k].distance_to(cible)
			meilleur = k
	if meilleur >= 0 and normales[meilleur].z > 0.0:
		mesh = _construire(haut, bas, longueur, acc, true)
	return mesh


static func _construire(haut: float, bas: float, longueur: float, acc: Dictionary, inverser: bool) -> ArrayMesh:
	var r := {
		"plis": float(acc.get("plis", 5)),
		"profondeur_plis": float(acc.get("profondeur_plis", 0.035)),
		"evasement": float(acc.get("evasement", 0.12)),
		"arrondi": float(acc.get("arrondi", 0.2)),
	}
	var epaisseur := float(acc.get("epaisseur", 0.012))
	var nu := 28
	var nv := 18
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Deux faces (dehors, puis doublure décalée vers le corps) et les tranches qui les relient :
	# une étoffe fermée, pour que le contour noir l'entoure proprement.
	var dehors := []
	var dedans := []
	for j in nv + 1:
		var ligne_a := []
		var ligne_b := []
		for i in nu + 1:
			var p := _point(float(i) / nu, float(j) / nv, haut, bas, longueur, r)
			ligne_a.append(p)
			ligne_b.append(p + Vector3(0.0, 0.0, epaisseur))
		dehors.append(ligne_a)
		dedans.append(ligne_b)
	# COLOR.r = 1 sur la doublure (sa couleur) ; COLOR.g = 1 sur tout sommet posé côté corps,
	# tranches comprises : le shader de collision le repousse moins loin que la face extérieure.
	var ajouter := func(a: Vector3, ua: Vector2, b: Vector3, ub: Vector2, c: Vector3, uc: Vector2, interieur: float, cotes: Vector3) -> void:
		var g := Vector3.ONE if interieur > 0.5 else cotes
		var sommets := [[a, ua, g.x], [c, uc, g.z], [b, ub, g.y]] if inverser else [[a, ua, g.x], [b, ub, g.y], [c, uc, g.z]]
		for s in sommets:
			st.set_color(Color(interieur, s[2], 0.0))
			st.set_uv(s[1])
			st.add_vertex(s[0])
	var uvp := func(i: int, j: int) -> Vector2: return Vector2(float(i) / nu, float(j) / nv)
	for j in nv:
		for i in nu:
			# Face extérieure puis doublure : ordres inverses, pour des normales opposées.
			ajouter.call(dehors[j][i], uvp.call(i, j), dehors[j][i + 1], uvp.call(i + 1, j), dehors[j + 1][i], uvp.call(i, j + 1), 0.0, Vector3.ZERO)
			ajouter.call(dehors[j][i + 1], uvp.call(i + 1, j), dehors[j + 1][i + 1], uvp.call(i + 1, j + 1), dehors[j + 1][i], uvp.call(i, j + 1), 0.0, Vector3.ZERO)
			ajouter.call(dedans[j][i], uvp.call(i, j), dedans[j + 1][i], uvp.call(i, j + 1), dedans[j][i + 1], uvp.call(i + 1, j), 1.0, Vector3.ZERO)
			ajouter.call(dedans[j][i + 1], uvp.call(i + 1, j), dedans[j + 1][i], uvp.call(i, j + 1), dedans[j + 1][i + 1], uvp.call(i + 1, j + 1), 1.0, Vector3.ZERO)
	# Tranches : bords gauche et droit (gauche et droit dans des sens opposés), col et ourlet.
	for j in nv:
		for i in [0, nu]:
			var a: Vector3 = dehors[j][i]
			var b: Vector3 = dehors[j + 1][i]
			var c: Vector3 = dedans[j][i]
			var d: Vector3 = dedans[j + 1][i]
			if i == 0:
				ajouter.call(a, uvp.call(i, j), b, uvp.call(i, j + 1), c, uvp.call(i, j), 0.0, Vector3(0, 0, 1))
				ajouter.call(b, uvp.call(i, j + 1), d, uvp.call(i, j + 1), c, uvp.call(i, j), 0.0, Vector3(0, 1, 1))
			else:
				ajouter.call(a, uvp.call(i, j), c, uvp.call(i, j), b, uvp.call(i, j + 1), 0.0, Vector3(0, 1, 0))
				ajouter.call(b, uvp.call(i, j + 1), c, uvp.call(i, j), d, uvp.call(i, j + 1), 0.0, Vector3(0, 1, 1))
	for i in nu:
		for j in [0, nv]:
			var a: Vector3 = dehors[j][i]
			var b: Vector3 = dehors[j][i + 1]
			var c: Vector3 = dedans[j][i]
			var d: Vector3 = dedans[j][i + 1]
			if j == nv:
				ajouter.call(a, uvp.call(i, j), b, uvp.call(i + 1, j), c, uvp.call(i, j), 0.0, Vector3(0, 0, 1))
				ajouter.call(b, uvp.call(i + 1, j), d, uvp.call(i + 1, j), c, uvp.call(i, j), 0.0, Vector3(0, 1, 1))
			else:
				ajouter.call(a, uvp.call(i, j), c, uvp.call(i, j), b, uvp.call(i + 1, j), 0.0, Vector3(0, 1, 0))
				ajouter.call(b, uvp.call(i + 1, j), c, uvp.call(i, j), d, uvp.call(i + 1, j), 0.0, Vector3(0, 1, 1))
	st.index()
	st.generate_normals()
	return st.commit()
