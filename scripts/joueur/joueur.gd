extends CharacterBody3D
## Héros contrôlé par le joueur : déplacement relatif à la caméra.

@export var vitesse := 5.0
@export var acceleration := 30.0
@export var camera: Camera3D

## Le visuel à faire pivoter (le futur modèle VRoid remplacera la capsule).
@export var modele: Node3D

var gravite: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _physics_process(delta: float) -> void:
	var entree := Input.get_vector("gauche", "droite", "haut", "bas")
	var direction := Vector3.ZERO

	if camera:
		var avant := -camera.global_transform.basis.z
		avant.y = 0.0
		avant = avant.normalized()
		var cote := camera.global_transform.basis.x
		cote.y = 0.0
		cote = cote.normalized()
		direction = cote * entree.x - avant * entree.y
	else:
		direction = Vector3(entree.x, 0.0, entree.y)

	var cible := direction * vitesse
	velocity.x = move_toward(velocity.x, cible.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, cible.z, acceleration * delta)

	if not is_on_floor():
		velocity.y -= gravite * delta

	if modele and direction.length() > 0.1:
		var angle := atan2(direction.x, direction.z)
		modele.rotation.y = lerp_angle(modele.rotation.y, angle, 12.0 * delta)

	move_and_slide()
