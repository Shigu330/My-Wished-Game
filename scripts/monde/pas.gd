extends RefCounted
## Pas : fait avancer un PNJ, une ronde, une bête ou un ennemi de la carte sans traverser
## les murs, les maisons ni les rochers (tout ce qui a un corps physique).
## Le héros est un CharacterBody3D et glisse déjà seul ; les autres bougeaient par
## « position += » et passaient à travers tout (SUIVI P-25).
##
## On lance une sphère à hauteur de hanche dans la direction voulue : le sol, les marches basses
## et les pentes passent dessous, les murs l'arrêtent. Si le chemin direct est bloqué, on essaie
## chaque axe séparément : le marcheur glisse le long du mur au lieu de s'y coller.
## Le héros n'est pas un obstacle (sinon un PNJ resterait collé à lui).

## Hauteur du centre de la sphère au-dessus des pieds.
const HAUTEUR := 0.75
## Rayon par défaut d'un marcheur (une personne, un loup).
const RAYON := 0.35
## Distance gardée entre le marcheur et le mur.
const MARGE := 0.06

## Le relief (relief.gd) n'est pas un mur : on le suit par la hauteur, sans le heurter.
const COUCHE_RELIEF := 512
const MASQUE := 0xFFFFFFFF & ~COUCHE_RELIEF

static var _formes := {}
static var _relief: GDScript = null


static func _hauteur(p: Vector3) -> float:
	if _relief == null:
		_relief = load("res://scripts/monde/relief.gd")
	return _relief.hauteur_monde(p)


static func _forme(rayon: float) -> SphereShape3D:
	if not _formes.has(rayon):
		var s := SphereShape3D.new()
		s.radius = rayon
		_formes[rayon] = s
	return _formes[rayon]


## Fraction (0 à 1) du mouvement « deplacement » (global) que la sphère peut faire depuis « depart ».
static func libre(monde: World3D, depart: Vector3, deplacement: Vector3, rayon := RAYON, exclus: Array[RID] = []) -> float:
	if monde == null or deplacement.length_squared() < 1e-8:
		return 1.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _forme(rayon)
	q.transform = Transform3D(Basis(), depart + Vector3(0.0, HAUTEUR, 0.0))
	q.motion = deplacement
	q.collision_mask = MASQUE
	q.collide_with_areas = false
	q.collide_with_bodies = true
	q.exclude = exclus
	var r := monde.direct_space_state.cast_motion(q)
	if r.is_empty():
		return 1.0
	return clampf(r[0], 0.0, 1.0)


## Les corps à ignorer : les héros, et le corps du marcheur lui-même (un PNJ a une capsule
## pour que le héros ne le traverse pas ; elle bouge avec lui).
static func _exclus(noeud: Node) -> Array[RID]:
	var ex: Array[RID] = []
	for c in noeud.find_children("*", "CollisionObject3D", true, false):
		ex.append(c.get_rid())
	for h in noeud.get_tree().get_nodes_in_group("heros"):
		if h is CollisionObject3D:
			ex.append(h.get_rid())
	return ex


## Déplace « noeud » de « voulu » (vecteur dans le repère de son parent, à plat) sans traverser
## les solides. Rend le déplacement vraiment fait (dans le repère du parent).
## On s'arrête toujours à MARGE du mur : une sphère déjà au contact n'est plus vue par le lancer
## (Godot ignore ce qu'elle touche déjà), et la marche suivante passerait à travers.
static func avancer(noeud: Node3D, voulu: Vector3, rayon := RAYON) -> Vector3:
	voulu.y = 0.0
	if voulu.length_squared() < 1e-10 or not noeud.is_inside_tree():
		return Vector3.ZERO
	var monde := noeud.get_world_3d()
	var vers_global: Basis = noeud.get_parent().global_transform.basis if noeud.get_parent() is Node3D else Basis()
	var ex := _exclus(noeud)
	# Chemin direct d'abord ; s'il est barré, chaque axe à part (on glisse le long du mur).
	var fait := _essai(noeud, monde, vers_global, voulu, rayon, ex)
	if fait.length() >= voulu.length() * 0.999:
		return fait
	fait = Vector3.ZERO
	for morceau in [Vector3(voulu.x, 0.0, 0.0), Vector3(0.0, 0.0, voulu.z)]:
		fait += _essai(noeud, monde, vers_global, morceau, rayon, ex)
	return fait


static func _essai(noeud: Node3D, monde: World3D, vers_global: Basis, morceau: Vector3, rayon: float, ex: Array[RID]) -> Vector3:
	var longueur := morceau.length()
	if longueur < 1e-5:
		return Vector3.ZERO
	var global := vers_global * morceau
	var f := libre(monde, noeud.global_position, global * ((longueur + MARGE) / longueur), rayon, ex)
	var possible := minf(longueur, f * (longueur + MARGE) - MARGE)
	if possible <= 1e-4:
		return Vector3.ZERO
	var pas_local := morceau * (possible / longueur)
	# Jamais entrer dans un solide ; mais un marcheur déjà dedans (posé contre un autre PNJ,
	# par exemple) a le droit d'en sortir.
	if dans_un_solide(monde, noeud.global_position + vers_global * pas_local, rayon, ex) \
			and not dans_un_solide(monde, noeud.global_position, rayon, ex):
		return Vector3.ZERO
	# Sur un relief, le marcheur monte et descend avec le sol (sans rien changer ailleurs).
	var avant := _hauteur(noeud.global_position)
	noeud.position += pas_local
	noeud.position.y += _hauteur(noeud.global_position) - avant
	return pas_local


## Vrai si une sphère (un peu plus petite que le marcheur) posée en « pos » touche un solide.
static func dans_un_solide(monde: World3D, pos: Vector3, rayon := RAYON, exclus: Array[RID] = []) -> bool:
	if monde == null:
		return false
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _forme(rayon * 0.9)
	q.transform = Transform3D(Basis(), pos + Vector3(0.0, HAUTEUR, 0.0))
	q.collision_mask = MASQUE
	q.collide_with_areas = false
	q.exclude = exclus
	return not monde.direct_space_state.intersect_shape(q, 1).is_empty()


## Jusqu'où (en mètres, au plus « longueur ») on peut marcher de « depart » (global) dans
## « direction » (globale, à plat) sans toucher un solide. Sert aux ennemis de la carte, dont
## la ronde est un aller-retour fixe calculé une fois.
static func portee(noeud: Node, depart: Vector3, direction: Vector3, longueur: float, rayon := RAYON) -> float:
	direction.y = 0.0
	if direction.length_squared() < 1e-8 or not noeud.is_inside_tree():
		return longueur
	var monde: World3D = noeud.get_viewport().world_3d if noeud.get_viewport() else null
	# Déjà contre un solide au départ : le lancer ne le verrait pas (Godot ignore ce qu'il touche
	# déjà). On reste sur place.
	if dans_un_solide(monde, depart, rayon, _exclus(noeud)):
		return 0.0
	var f := libre(monde, depart, direction.normalized() * longueur, rayon, _exclus(noeud))
	return maxf(0.0, longueur * f - 0.1)


## Une place libre près de « pos » (globale) : pos elle-même si elle l'est, sinon le point le plus
## proche (jusqu'à « rayon_max ») hors des solides. Sert aux ennemis posés contre un arbre.
static func place_libre(noeud: Node, pos: Vector3, rayon_max := 2.0, rayon := RAYON) -> Vector3:
	var monde: World3D = noeud.get_viewport().world_3d if noeud.get_viewport() else null
	var ex := _exclus(noeud)
	if not dans_un_solide(monde, pos, rayon, ex):
		return pos
	var d := 0.25
	while d <= rayon_max:
		for k in 8:
			var a := TAU * k / 8.0
			var essai := pos + Vector3(cos(a), 0.0, sin(a)) * d
			if not dans_un_solide(monde, essai, rayon, ex):
				return essai
		d += 0.25
	return pos
