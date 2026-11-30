extends RefCounted
## Gestes de métier des habitants (SUIVI P-41) : puiser, ramasser, travailler à genoux, discuter,
## s'asseoir… Ce sont des animations de la bibliothèque humanoïde commune (Quaternius, CC0),
## ajoutées au lecteur d'animations d'un habitant la première fois qu'il en a besoin.
## Ça ne marche que pour les modèles importés avec la même table d'os (ual_bone_map.tres, squelette
## « GeneralSkeleton ») : les habitants Quaternius. Les autres gardent leur repos.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const ANIMATIONS := "res://assets/animations/UAL1_Standard.glb"
## Les animations de la bibliothèque (noms après import), pour vérifier les données sans la charger.
const CONNUES := ["Crouch_Fwd", "Crouch_Idle", "Dance", "Driving", "Fixing_Kneeling", "Idle", "Idle_Talking",
	"Idle_Torch", "Interact", "Jog_Fwd", "PickUp_Table", "Push", "Sitting_Idle", "Sitting_Talking",
	"Spell_Simple_Idle", "Sprint", "Sword_Idle", "Walk", "Walk_Formal"]

static var _source: Node = null
static var _lecteur_source: AnimationPlayer = null


## Le nom d'animation d'un geste (donnees/routines.json › gestes), ou le geste lui-même.
static func animation(geste: String) -> String:
	return str(Donnees.entree("routines", "gestes", geste).get("animation", geste)) \
		if Donnees.entree("routines", "gestes", geste) is Dictionary else geste


## Ajoute l'animation « nom » au lecteur du modèle (méta « animations ») et la joue.
## Rend faux si le modèle n'a pas de squelette humanoïde ou si l'animation manque.
static func jouer(visuel: Node, nom: String) -> bool:
	if visuel == null or not visuel.has_meta("animations"):
		return false
	var lecteur: AnimationPlayer = visuel.get_meta("animations")
	var cle := "gestes/" + nom
	if not lecteur.has_animation(cle) and not _ajouter(visuel, lecteur, nom):
		return false
	lecteur.play(cle, 0.3)
	return true


static func _ajouter(visuel: Node, lecteur: AnimationPlayer, nom: String) -> bool:
	var squelette: Skeleton3D = null
	# Seulement un squelette importé avec la table d'os commune (renommé « GeneralSkeleton ») :
	# sur un autre squelette, même avec un os « Hips », les poses de repos diffèrent et le corps
	# se tord (vu sur Mère Hulotte et Joran, P-41).
	for s in visuel.find_children("*", "Skeleton3D", true, false):
		if s.name == "GeneralSkeleton" and (s as Skeleton3D).find_bone("Hips") != -1:
			squelette = s
			break
	if squelette == null:
		return false
	var source := _animation_source(nom)
	if source == null:
		return false
	var racine := lecteur.get_node_or_null(lecteur.root_node)
	if racine == null:
		return false
	var chemin := str(racine.get_path_to(squelette))
	var anim: Animation = source.duplicate(true)
	for i in range(anim.get_track_count() - 1, -1, -1):
		var os := anim.track_get_path(i).get_concatenated_subnames()
		if os == "" or squelette.find_bone(os) == -1:
			anim.remove_track(i)
		else:
			anim.track_set_path(i, NodePath(chemin + ":" + os))
	anim.loop_mode = Animation.LOOP_LINEAR
	var bibliotheque: AnimationLibrary
	if lecteur.has_animation_library("gestes"):
		bibliotheque = lecteur.get_animation_library("gestes")
	else:
		bibliotheque = AnimationLibrary.new()
		lecteur.add_animation_library("gestes", bibliotheque)
	bibliotheque.add_animation(nom, anim)
	return true


static func _animation_source(nom: String) -> Animation:
	if _lecteur_source == null:
		if not ResourceLoader.exists(ANIMATIONS):
			return null
		var scene := load(ANIMATIONS) as PackedScene
		if scene == null:
			return null
		_source = scene.instantiate()
		_lecteur_source = _source.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if _lecteur_source == null:
			return null
	return _lecteur_source.get_animation(nom) if _lecteur_source.has_animation(nom) else null
