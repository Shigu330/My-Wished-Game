extends CharacterBody3D
## Héros contrôlé par le joueur : déplacement relatif à la caméra.

@export var vitesse := 5.0
@export var acceleration := 30.0
@export var camera: Camera3D

## Le visuel à faire pivoter (le futur modèle VRoid remplacera la capsule).
@export var modele: Node3D

## Lecteur d'animations du modèle (attente, marche, course), branché par la scène.
var animations: AnimationPlayer

## Vrai pendant un dialogue : le héros ne bouge plus.
var bloque := false

const Sons := preload("res://scripts/systeme/sons.gd")
const Options := preload("res://scripts/systeme/options.gd")
## Vitesse en marchant (touche « Marcher ») : sous le seuil de course de la détection des bêtes
## (donnees/detection.json › regles › vitesse_course), leur ouïe ne porte alors qu'à moitié (SUIVI P-91).
const VITESSE_MARCHE := 2.0
## Vrai quand le héros marche (touche maintenue, ou basculée selon l'option « marche_bascule »).
var marche := false
## Temps avant le prochain bruit de pas.
var _pas := 0.0

var gravite: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	add_to_group("heros")


## Tourne le héros et la caméra vers « dir » (à plat), sans transition : à l'arrivée dans une zone,
## on regarde vers l'intérieur, dos au passage d'où l'on vient (SUIVI P-73).
func regarder_vers(dir: Vector3) -> void:
	dir.y = 0.0
	if dir.length() < 0.01:
		return
	dir = dir.normalized()
	if modele:
		modele.rotation.y = atan2(dir.x, dir.z)
	load("res://scripts/joueur/camera_suivi.gd").angle = atan2(-dir.x, -dir.z)


func _physics_process(delta: float) -> void:
	var entree := Input.get_vector("gauche", "droite", "haut", "bas")
	if bloque:
		entree = Vector2.ZERO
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

	_lire_marche()
	var cible := direction * (VITESSE_MARCHE if marche else vitesse)
	velocity.x = move_toward(velocity.x, cible.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, cible.z, acceleration * delta)

	if not is_on_floor():
		velocity.y -= gravite * delta

	if modele and direction.length() > 0.1:
		var angle := atan2(direction.x, direction.z)
		modele.rotation.y = lerp_angle(modele.rotation.y, angle, 12.0 * delta)

	move_and_slide()
	_choisir_animation()
	_bruit_de_pas(delta)


## Touche « Marcher » : maintenir (par défaut) ou basculer (option « marche_bascule »).
func _lire_marche() -> void:
	if not InputMap.has_action("marcher"):
		marche = false
		return
	if Options.valeur("marche_bascule", false):
		if Input.is_action_just_pressed("marcher"):
			marche = not marche
	else:
		marche = Input.is_action_pressed("marcher")


## Bruits de pas (sons.json › effets › pas, silencieux sans fichier), plus serrés en courant.
func _bruit_de_pas(delta: float) -> void:
	var v := Vector2(velocity.x, velocity.z).length()
	if v < 0.2 or not is_on_floor():
		_pas = 0.0
		return
	_pas -= delta
	if _pas <= 0.0:
		_pas = 0.34 if v > 3.0 else 0.5
		Sons.jouer_parmi(["pas"], 0.12)


func _choisir_animation() -> void:
	if animations == null:
		return
	var vitesse_sol := Vector2(velocity.x, velocity.z).length()
	var voulue := "Idle"
	if vitesse_sol > 3.0:
		voulue = "Jog_Fwd"
	elif vitesse_sol > 0.2:
		voulue = "Walk"
	if animations.has_animation(voulue) and animations.current_animation != voulue:
		animations.play(voulue, 0.2)
