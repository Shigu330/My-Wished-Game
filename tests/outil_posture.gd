extends SceneTree
## Outil (SUIVI P-147, AU-13) : la posture au repos d'un héros, os par os, comparée à l'Idle d'UAL1 joué sur
## le mannequin UAL1. Mesure, après quelques images d'Idle : l'inclinaison du buste (bassin → cou) et de la
## tête (cou → tête) par rapport à la verticale, la hauteur de chaque pied et du bassin. Puis refait la mesure
## en coupant une piste à la fois (modificateurs du squelette : pose de prise, regard…).
## Lancer : godot --headless --path . -s tests/outil_posture.gd -- [id_heros]
## Ne touche ni à la sauvegarde ni aux options.

var Pe
var id := "kael"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		id = args[0]
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	load("res://scripts/systeme/donnees.gd").assurer()
	Pe = load("res://scripts/monde/personnages.gd")
	_derouler.call_deferred()


func _images(n: int) -> void:
	for i in n:
		await process_frame


static func _pos(sq: Skeleton3D, os: String) -> Vector3:
	var i := sq.find_bone(os)
	return (sq.global_transform * sq.get_bone_global_pose(i)).origin if i != -1 else Vector3.INF


## Mesures d'une posture : angles du buste et de la tête à la verticale (degrés), pieds et bassin (m).
static func mesurer(sq: Skeleton3D) -> Dictionary:
	var hanches := _pos(sq, "Hips")
	var cou := _pos(sq, "Neck")
	var tete := _pos(sq, "Head")
	var pg := _pos(sq, "LeftFoot")
	var pd := _pos(sq, "RightFoot")
	var buste := rad_to_deg((cou - hanches).angle_to(Vector3.UP)) if cou != Vector3.INF else -1.0
	var t := rad_to_deg((tete - cou).angle_to(Vector3.UP)) if tete != Vector3.INF else -1.0
	return {"buste": snappedf(buste, 0.1), "tete": snappedf(t, 0.1), "pied_g": snappedf(pg.y, 0.01), "pied_d": snappedf(pd.y, 0.01),
		"bassin": snappedf(hanches.y, 0.01), "ecart_pieds": snappedf(absf(pg.y - pd.y), 0.01)}


func _derouler() -> void:
	# 1. Le mannequin UAL1 qui joue son Idle.
	var ual: Node3D = load("res://assets/animations/UAL1_Standard.glb").instantiate()
	root.add_child(ual)
	var ap: AnimationPlayer = ual.find_children("*", "AnimationPlayer", true, false)[0]
	ap.play("Idle")
	await _images(20)
	var sq_ual: Skeleton3D = ual.find_children("*", "Skeleton3D", true, false)[0]
	print("POSTURE mannequin UAL1 Idle : ", mesurer(sq_ual))
	ual.queue_free()
	# 2. Le héros tel que créé par le jeu.
	var m: Node3D = Pe.creer(Pe.apparence_combattant(id), false, id)
	root.add_child(m)
	var lecteur: AnimationPlayer = Pe.animations_de(m)
	if lecteur:
		lecteur.play("Idle")
	await _images(20)
	var sq: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
	print("POSTURE %s tel quel : %s" % [id, str(mesurer(sq))])
	var modifs := sq.find_children("*", "SkeletonModifier3D", true, false)
	print("POSTURE modificateurs du squelette : ", modifs.map(func(x): return "%s (%s)" % [x.name, x.get_class()]))
	# 3. Une piste à la fois : chaque modificateur coupé seul.
	for x in modifs:
		(x as SkeletonModifier3D).active = false
		await _images(6)
		print("POSTURE sans %s : %s" % [x.name, str(mesurer(sq))])
		(x as SkeletonModifier3D).active = true
	# 4. Sans animation du tout (pose de repos du modèle).
	if lecteur:
		lecteur.stop()
		sq.reset_bone_poses()
		await _images(4)
		print("POSTURE %s pose de repos (sans Idle) : %s" % [id, str(mesurer(sq))])
	print("POSTURE échelle du modèle %s, du squelette %s" % [str(m.scale), str(sq.global_transform.basis.get_scale().snapped(Vector3(0.01, 0.01, 0.01)))])
	quit()
