extends SkeletonModifier3D
## Pose de prise d'un bâton (ou d'une arme d'hast) : après l'animation, le bras s'écarte un peu,
## le coude se plie à peine, et le bâton se tient debout sur le côté en suivant le balancement du bras.
## Calculé en directions du monde du squelette : marche quel que soit le repère des os du modèle.

## « Right » ou « Left ».
var cote := "Right"
## Bras écarté du corps (degrés), pour que le bâton passe sur le côté et non devant.
var ecart_degres := 14.0
## Avant-bras un peu plié vers l'avant (degrés).
var pli_degres := 20.0
## Part du redressement du bâton (1 = toujours vertical, 0 = suit tout le bras).
var redressement := 0.75
## Axe de l'objet tenu, dans le repère de l'os de la main (0 = ne pas redresser le poignet).
var axe_main := Vector3.ZERO

var _bras := -1
var _avant_bras := -1
var _main := -1


func _ready() -> void:
	_skeleton_changed(null, get_skeleton())


func _skeleton_changed(_ancien: Skeleton3D, nouveau: Skeleton3D) -> void:
	if nouveau == null:
		return
	_bras = nouveau.find_bone(cote + "UpperArm")
	_avant_bras = nouveau.find_bone(cote + "LowerArm")
	_main = nouveau.find_bone(cote + "Hand")


## Tourne l'os pour que sa direction (vers l'os enfant) devienne « voulu », en gardant ses enfants.
func _orienter(sq: Skeleton3D, os: int, enfant: int, voulu: Vector3) -> void:
	var g := sq.get_bone_global_pose(os)
	var actuel := sq.get_bone_global_pose(enfant).origin - g.origin
	if actuel.length() < 0.0001 or voulu.length() < 0.0001:
		return
	var q := Quaternion(actuel.normalized(), voulu.normalized())
	var nouvelle := Basis(q) * g.basis
	var parent := sq.get_bone_parent(os)
	var base_parent := sq.get_bone_global_pose(parent).basis if parent != -1 else Basis()
	sq.set_bone_pose_rotation(os, (base_parent.inverse() * nouvelle).get_rotation_quaternion())


## Tourne l'os d'un angle (degrés) vers une direction, par-dessus l'animation (le balancement reste).
func _pencher(sq: Skeleton3D, os: int, enfant: int, vers: Vector3, angle: float) -> void:
	var g := sq.get_bone_global_pose(os)
	var actuel := (sq.get_bone_global_pose(enfant).origin - g.origin).normalized()
	var axe := actuel.cross(vers.normalized())
	if axe.length() < 0.001:
		return
	var nouvelle := Basis(axe.normalized(), deg_to_rad(angle)) * g.basis
	var parent := sq.get_bone_parent(os)
	var base_parent := sq.get_bone_global_pose(parent).basis if parent != -1 else Basis()
	sq.set_bone_pose_rotation(os, (base_parent.inverse() * nouvelle).get_rotation_quaternion())


func _process_modification_with_delta(_delta: float) -> void:
	var sq := get_skeleton()
	if sq == null or _bras == -1 or _avant_bras == -1 or _main == -1:
		return
	var haut := Vector3.UP
	var avant := Vector3(0, 0, 1)
	var hanches := sq.find_bone("Hips")
	var epaule := sq.get_bone_global_pose(_bras).origin
	var dehors := Vector3(epaule.x - (sq.get_bone_global_pose(hanches).origin.x if hanches != -1 else 0.0), 0, 0).normalized()
	if dehors.length() < 0.5:
		dehors = Vector3(-1 if cote == "Right" else 1, 0, 0)
	# Le bras garde l'animation (il se balance en marchant), un peu écarté du corps
	# pour que le bâton passe sur le côté ; l'avant-bras se plie à peine.
	_pencher(sq, _bras, _avant_bras, dehors, ecart_degres)
	_pencher(sq, _avant_bras, _main, avant, pli_degres)
	# Poignet : le bâton se redresse le long du corps, un peu vers l'extérieur, en gardant
	# une part du mouvement du bras (il suit le balancement).
	if axe_main != Vector3.ZERO:
		var g := sq.get_bone_global_pose(_main)
		var actuel := (g.basis * axe_main).normalized()
		var voulu := (haut + dehors * 0.15).normalized()
		var q := Quaternion().slerp(Quaternion(actuel, voulu), redressement)
		var nouvelle := Basis(q) * g.basis
		var base_parent := sq.get_bone_global_pose(_avant_bras).basis
		sq.set_bone_pose_rotation(_main, (base_parent.inverse() * nouvelle).get_rotation_quaternion())
