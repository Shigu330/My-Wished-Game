extends SkeletonModifier3D
## Pose de prise d'un bâton (ou d'une arme d'hast) : après l'animation, l'avant-bras est relevé
## vers l'avant, coude plié, comme quand on tient un bâton debout à côté de soi.
## Calculé en directions du monde du squelette : marche quel que soit le repère des os du modèle.

## « Right » ou « Left ».
var cote := "Right"
## Avant-bras : part vers l'avant (0 = pendant comme l'animation, 1 = tout à fait à l'horizontale).
var relevement := 0.8
## Bras : un peu écarté du corps pour que le bâton ne traverse pas la hanche.
var ecart := 0.12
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


func _process_modification_with_delta(_delta: float) -> void:
	var sq := get_skeleton()
	if sq == null or _bras == -1 or _avant_bras == -1 or _main == -1:
		return
	# Directions du personnage dans l'espace du squelette : haut, avant, côté du bras.
	var haut := Vector3.UP
	var avant := Vector3(0, 0, 1)
	var hanches := sq.find_bone("Hips")
	var epaule := sq.get_bone_global_pose(_bras).origin
	var dehors := Vector3(epaule.x - (sq.get_bone_global_pose(hanches).origin.x if hanches != -1 else 0.0), 0, 0).normalized()
	if dehors.length() < 0.5:
		dehors = Vector3(-1 if cote == "Right" else 1, 0, 0)
	# Bras : presque pendant, un peu écarté et un peu vers l'avant.
	_orienter(sq, _bras, _avant_bras, -haut + dehors * ecart + avant * 0.15)
	# Avant-bras : relevé vers l'avant.
	_orienter(sq, _avant_bras, _main, (-haut * (1.0 - relevement) + avant * relevement + dehors * 0.1))
	# Poignet : l'objet tenu se redresse, presque vertical, un peu vers l'extérieur (loin du visage).
	if axe_main != Vector3.ZERO:
		var g := sq.get_bone_global_pose(_main)
		var actuel := (g.basis * axe_main).normalized()
		var voulu := (haut + dehors * 0.12 + avant * 0.06).normalized()
		var nouvelle := Basis(Quaternion(actuel, voulu)) * g.basis
		var base_parent := sq.get_bone_global_pose(_avant_bras).basis
		sq.set_bone_pose_rotation(_main, (base_parent.inverse() * nouvelle).get_rotation_quaternion())
