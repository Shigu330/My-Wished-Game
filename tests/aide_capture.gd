extends RefCounted
## Aide commune des scripts de capture (P-212, 04/12) : poser le héros sur le vrai sol (le relief a
## changé depuis que les points ont été écrits) et hors des solides, et choisir une vue dégagée.
## Rien ici ne touche au jeu : seulement aux captures.

const Pas := preload("res://scripts/monde/pas.gd")


## Le sol sous « p » (global) : un rayon vers le bas depuis 60 m plus haut, qui ignore le héros,
## les zones (Area3D) et ce qui n'est pas du sol (un toit, un arbre : on garde le plus bas des solides
## larges ; à défaut, le premier touché). Rend p tel quel si rien n'est touché.
static func sol(monde: World3D, p: Vector3, exclus: Array[RID] = []) -> Vector3:
	if monde == null:
		return p
	var espace := monde.direct_space_state
	var depart := Vector3(p.x, p.y + 60.0, p.z)
	var ex := exclus.duplicate()
	var touche := Vector3.INF
	for k in 8:
		var q := PhysicsRayQueryParameters3D.create(depart, Vector3(p.x, p.y - 60.0, p.z))
		q.exclude = ex
		q.collide_with_areas = false
		var r := espace.intersect_ray(q)
		if r.is_empty():
			break
		touche = r.position
		# Une normale presque verticale : c'est du sol (ou un plancher) ; sinon on passe à travers.
		if (r.normal as Vector3).y > 0.7 and not _est_haut(r.collider):
			return touche
		ex.append(r.rid)
	return touche if touche != Vector3.INF else p


## Un toit ou un auvent : un corps dont le dessus est loin au-dessus de la base de son nœud.
static func _est_haut(corps: Object) -> bool:
	var n := corps as Node3D
	return n != null and n.has_meta("hauteur_estompe") and float(n.get_meta("hauteur_estompe")) > 2.5


## Pose le héros (CharacterBody3D) sur le sol en « p », sur une place libre à moins de « rayon_max » m.
## Rend la position choisie.
static func poser_heros(h: Node3D, p: Vector3, rayon_max := 3.0) -> Vector3:
	var ex: Array[RID] = []
	if h is CollisionObject3D:
		ex.append((h as CollisionObject3D).get_rid())
	var monde := h.get_world_3d()
	var au_sol := sol(monde, p, ex)
	var libre := Pas.place_libre(h, au_sol, rayon_max)
	libre = sol(monde, libre, ex)
	h.global_position = libre + Vector3(0.0, 0.05, 0.0)
	if h is CharacterBody3D:
		(h as CharacterBody3D).velocity = Vector3.ZERO
	return libre


## Combien de choses bouchent la vue de « oeil » vers « cible » : solides (rayons à trois hauteurs)
## et décors estompables (arbres, sans collision au feuillage) traversés par la ligne. 0 : dégagé.
static func gene(monde: World3D, arbre: SceneTree, oeil: Vector3, cible: Vector3, exclus: Array[RID] = []) -> int:
	var n := 0
	var espace := monde.direct_space_state
	for dh in [0.0, 0.8, -0.6]:
		var q := PhysicsRayQueryParameters3D.create(oeil, cible + Vector3(0.0, dh, 0.0))
		q.exclude = exclus
		q.collide_with_areas = false
		if not espace.intersect_ray(q).is_empty():
			n += 1
	var a := Vector2(oeil.x, oeil.z)
	var ab := Vector2(cible.x, cible.z) - a
	var l2 := maxf(ab.length_squared(), 0.0001)
	for d in arbre.get_nodes_in_group("estompable"):
		var nd := d as Node3D
		if nd == null or not nd.is_inside_tree():
			continue
		var p2 := Vector2(nd.global_position.x, nd.global_position.z)
		var t := clampf((p2 - a).dot(ab) / l2, 0.0, 1.0)
		if t < 0.95 and (a + ab * t).distance_to(p2) <= float(nd.get_meta("rayon_estompe", 1.0)) + 0.3:
			n += 1
	return n


## Vrai si un objet visible (même sans collision : cristal, feuillage bas, accessoire) occupe la place
## d'un corps debout en « p » (global) : une boîte de « rayon » autour de l'axe, des pieds à 1,8 m.
## Le sol, les très grands maillages (paroi, relief) et les textes ne comptent pas.
static func encombre(racine: Node, p: Vector3, rayon := 0.45) -> bool:
	var corps := AABB(p + Vector3(-rayon, 0.25, -rayon), Vector3(rayon * 2.0, 1.55, rayon * 2.0))
	for g in racine.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if gi is Label3D or gi is MultiMeshInstance3D or gi is GPUParticles3D or gi is CPUParticles3D \
				or not gi.is_visible_in_tree() or gi.is_in_group("heros") or _dans_le_groupe(gi, "heros"):
			continue
		var b := gi.global_transform * gi.get_aabb()
		if b.size.length() > 12.0 or b.size.length() < 0.2:
			continue
		if b.intersects(corps):
			return true
	return false


static func _dans_le_groupe(n: Node, groupe: String) -> bool:
	var p := n.get_parent()
	while p:
		if p.is_in_group(groupe):
			return true
		p = p.get_parent()
	return false


## Vrai si « p » est au niveau du relief (pas sur une racine, un rocher ou un toit).
static func au_niveau_du_sol(p: Vector3) -> bool:
	return absf(p.y - Pas._hauteur(p)) < 0.6


## Vrai si rien de solide n'est au-dessus de « p » (à plus de 2,2 m) : sinon on est sous un toit, sous une
## passerelle ou DANS un grand corps creux (le tronc central : une sphère posée dedans ne le touche pas).
static func a_ciel_ouvert(monde: World3D, p: Vector3, exclus: Array[RID] = []) -> bool:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0.0, 60.0, 0.0), p + Vector3(0.0, 2.2, 0.0))
	q.exclude = exclus
	q.collide_with_areas = false
	return monde.direct_space_state.intersect_ray(q).is_empty()


## Vrai s'il y a du sol sous « p » (un rayon vers le bas touche un solide à moins de 3 m du relief) :
## hors de la tour, derrière la paroi, il n'y a que le vide.
static func a_du_sol(monde: World3D, p: Vector3, exclus: Array[RID] = []) -> bool:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 4.0, p.z), Vector3(p.x, p.y - 4.0, p.z))
	q.exclude = exclus
	q.collide_with_areas = false
	var r := monde.direct_space_state.intersect_ray(q)
	return not r.is_empty() and absf((r.position as Vector3).y - Pas._hauteur(p)) < 3.0
