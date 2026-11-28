extends Camera3D
## Caméra de dessus inclinée qui suit le héros en douceur.

@export var cible: Node3D
@export var decalage := Vector3(0.0, 5.5, 5.5)
@export var reactivite := 6.0


func _ready() -> void:
	if cible:
		global_position = cible.global_position + decalage
		look_at(cible.global_position + Vector3(0.0, 0.9, 0.0))


func _process(delta: float) -> void:
	if not cible:
		return
	var voulu := cible.global_position + decalage
	global_position = global_position.lerp(voulu, 1.0 - exp(-reactivite * delta))
	look_at(cible.global_position + Vector3(0.0, 0.9, 0.0))
