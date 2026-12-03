extends Node3D
## Une ronde : un garde qui suit un chemin en boucle et regarde devant lui.
## Son regard est un cône au sol (rouge pâle) : y entrer, ou le toucher, lance le combat.
## Pour l'infiltration du Poste : passer derrière les rondes permet de surprendre le sergent.

const Partie := preload("res://scripts/systeme/partie.gd")
const Personnages := preload("res://scripts/monde/personnages.gd")
const Pas := preload("res://scripts/monde/pas.gd")

const PORTEE := 6.5
const ANGLE := deg_to_rad(38.0)
const CONTACT := 1.2

var zone: Node = null
var id_rencontre := ""
var groupe := ""
var points: Array = []      # positions (locales à la zone), en boucle
var vitesse := 1.7
var pause_coins := 1.2     # temps d'arrêt à chaque point, à regarder autour
var apparence := ""

var _cible := 1
var _pause := 0.0
var _modele: Node3D = null
var _anims: AnimationPlayer = null
var _cone: MeshInstance3D = null
var _mat_cone: StandardMaterial3D = null
var _alerte: Label3D = null
var _lance := false
var _heros: Node3D = null
var _t := 0.0
var _bloque := 0.0


func _ready() -> void:
	set_meta("id_ennemi", id_rencontre)
	if points.size() > 0:
		position = points[0]
	if apparence != "":
		_modele = Personnages.creer(apparence, true)
	if _modele:
		_modele.rotation.y = PI  # le modèle regarde vers +Z ; la ronde regarde vers -Z
		add_child(_modele)
		_anims = Personnages.animations_de(_modele)
	else:
		var corps := MeshInstance3D.new()
		var c := CapsuleMesh.new()
		c.radius = 0.35
		c.height = 1.6
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.55, 0.16, 0.20)
		c.material = m
		corps.mesh = c
		corps.position.y = 0.8
		add_child(corps)
	_creer_cone()
	_alerte = Label3D.new()
	_alerte.text = "!"
	_alerte.font_size = 96
	_alerte.outline_size = 18
	_alerte.modulate = Color(1.0, 0.35, 0.3)
	_alerte.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_alerte.no_depth_test = true
	_alerte.position.y = 2.75
	_alerte.visible = false
	add_child(_alerte)
	# Nom et niveau du groupe, toujours affichés (SUIVI P-171).
	load("res://scripts/monde/etiquettes_monstres.gd").poser(zone, self, groupe, 1.85)
	_jouer("Walk")


## Le cône de regard : un éventail plat, posé au ras du sol.
func _creer_cone() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	for i in n:
		var a0 := -ANGLE + 2.0 * ANGLE * i / n
		var a1 := -ANGLE + 2.0 * ANGLE * (i + 1) / n
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(sin(a1), 0.0, -cos(a1)) * PORTEE)
		st.add_vertex(Vector3(sin(a0), 0.0, -cos(a0)) * PORTEE)
	_cone = MeshInstance3D.new()
	_cone.mesh = st.commit()
	_mat_cone = StandardMaterial3D.new()
	_mat_cone.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_cone.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_cone.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_cone.albedo_color = Color(0.95, 0.30, 0.25, 0.24)
	_mat_cone.render_priority = 1
	_cone.material_override = _mat_cone
	_cone.position.y = 0.14
	_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cone)


func _jouer(nom: String) -> void:
	if _anims and _anims.has_animation(nom) and _anims.current_animation != nom:
		_anims.play(nom)


## Direction du regard (dans le plan), selon l'orientation de la ronde.
func _regard() -> Vector3:
	return -global_transform.basis.z.normalized()


func _process(delta: float) -> void:
	if _lance or points.size() < 2:
		return
	_t += delta
	if _heros == null or not is_instance_valid(_heros):
		_heros = get_tree().get_first_node_in_group("heros")
	# Marche d'un point à l'autre, avec une pause pour regarder autour.
	if _pause > 0.0:
		_pause -= delta
		rotation.y += sin(_t * 1.6) * delta * 0.9
		_jouer("Idle")
	else:
		var vers: Vector3 = points[_cible]
		var d := vers - position
		d.y = 0.0
		if d.length() < 0.15:
			_cible = (_cible + 1) % points.size()
			_pause = pause_coins
		else:
			var dir := d.normalized()
			var voulu := dir * minf(vitesse * delta, d.length())
			var fait := Pas.avancer(self, voulu)
			# Un solide entre deux points de la ronde : après une seconde, il passe au point suivant.
			_bloque = _bloque + delta if fait.length() < voulu.length() * 0.3 else 0.0
			if _bloque > 1.0:
				_bloque = 0.0
				_cible = (_cible + 1) % points.size()
				_pause = pause_coins
			var vise := atan2(-dir.x, -dir.z)
			rotation.y = lerp_angle(rotation.y, vise, minf(1.0, delta * 6.0))
			_jouer("Walk")
	if _heros == null:
		return
	var ecart := _heros.global_position - global_position
	ecart.y = 0.0
	var dist := ecart.length()
	var vu := voit(_heros)
	# Le cône rougit quand le héros s'en approche.
	var proche := dist < PORTEE + 2.0 and _regard().angle_to(ecart.normalized()) < ANGLE + 0.25
	_mat_cone.albedo_color.a = lerpf(_mat_cone.albedo_color.a, 0.40 if proche else 0.24, minf(1.0, delta * 5.0))
	if vu:
		_reperer()


## La ronde voit-elle ce corps ? Tout près (CONTACT) : toujours. Sinon, il faut qu'il soit dans le cône
## et qu'aucun solide visible (tente, mur, rocher) ne coupe la ligne de vue (SUIVI P-106 : avant, on
## était repéré à travers la toile des tentes).
func voit(corps: Node3D) -> bool:
	var ecart := corps.global_position - global_position
	ecart.y = 0.0
	var dist := ecart.length()
	if dist < CONTACT:
		return true
	if dist >= PORTEE or _regard().angle_to(ecart.normalized()) >= ANGLE:
		return false
	return not ligne_coupee(corps)


## Un solide visible entre les yeux de la ronde (1,5 m) et le torse du corps (1 m) ?
## Ne coupent pas la vue : les personnages (héros, bêtes, ennemis de la carte), les zones et les murs
## invisibles (bord de zone : aucun maillage dedans).
func ligne_coupee(corps: Node3D) -> bool:
	if not is_inside_tree() or get_world_3d() == null:
		return false
	var espace := get_world_3d().direct_space_state
	var depuis := global_position + Vector3(0.0, 1.5, 0.0)
	var vers := corps.global_position + Vector3(0.0, 1.0, 0.0)
	var exclus: Array[RID] = []
	if corps is CollisionObject3D:
		exclus.append((corps as CollisionObject3D).get_rid())
	for _i in 8:
		var q := PhysicsRayQueryParameters3D.create(depuis, vers)
		q.exclude = exclus
		var r := espace.intersect_ray(q)
		if r.is_empty():
			return false
		var obstacle = r.collider
		if obstacle is CharacterBody3D or obstacle is RigidBody3D or obstacle is AnimatableBody3D \
				or obstacle.find_children("*", "GeometryInstance3D", true, false).is_empty():
			exclus.append((obstacle as CollisionObject3D).get_rid())
			continue
		return true
	return false


func _reperer() -> void:
	if zone == null or not zone.has_method("lancer_rencontre"):
		return
	_alerte.visible = true
	_mat_cone.albedo_color = Color(1.0, 0.25, 0.2, 0.45)
	if zone.has_method("heros_repere"):
		zone.heros_repere()
	if zone.lancer_rencontre(id_rencontre, groupe):
		_lance = true
