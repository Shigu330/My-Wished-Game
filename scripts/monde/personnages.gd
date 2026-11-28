extends RefCounted
## Fabrique le visuel 3D d'un personnage humain d'après donnees/apparences.json :
## le modèle VRoid (.vrm), les animations humanoïdes communes (Quaternius, CC0)
## et les accessoires accrochés aux os (bouclier, arme, casque…).
## Sert à l'exploration (héros, ennemis sur la carte) et à l'arène.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const SHADER_TOON := preload("res://shaders/toon.gdshader")
const SHADER_CONTOUR := preload("res://shaders/contour.gdshader")

## Animations humanoïdes (Quaternius, CC0), déjà converties au squelette standard de Godot.
const ANIMATIONS := "res://assets/animations/UAL1_Standard.glb"
const ANIMS_UTILES := ["Idle", "Walk", "Jog_Fwd", "Sprint"]

## Chemin de remplacement d'un modèle (tests sans importeur VRM) : modèle -> autre fichier.
static var substitutions := {}


static func apparence(id: String) -> Dictionary:
	return Donnees.entree("apparences", "apparences", id)


## Apparence d'un combattant (champ « apparence » de combattants.json, sinon son identifiant).
static func apparence_combattant(id_combattant: String) -> String:
	var d := Donnees.entree("combattants", "combattants", id_combattant)
	return str(d.get("apparence", id_combattant if not apparence(id_combattant).is_empty() else ""))


## Le modèle d'une apparence, avec animations et accessoires, ou null s'il n'y a pas de fichier
## (l'appelant garde alors sa capsule). « animations » reçoit l'AnimationPlayer s'il y en a un.
static func creer(id_apparence: String) -> Node3D:
	var a := apparence(id_apparence)
	if a.is_empty():
		return null
	var chemin: String = str(a.get("modele", ""))
	chemin = str(substitutions.get(chemin, chemin))
	if chemin == "" or not ResourceLoader.exists(chemin):
		return null
	var scene := load(chemin) as PackedScene
	if scene == null:
		return null
	var racine := scene.instantiate() as Node3D
	if racine == null:
		return null
	racine.name = "Personnage"
	var lecteur := brancher_animations(racine)
	if lecteur:
		racine.set_meta("animations", lecteur)
	ajouter_accessoires(racine, a.get("accessoires", []))
	return racine


static func animations_de(modele: Node) -> AnimationPlayer:
	return modele.get_meta("animations") if modele and modele.has_meta("animations") else null


static func _squelette(racine: Node) -> Skeleton3D:
	var squelettes := racine.find_children("*", "Skeleton3D", true, false)
	return squelettes[0] if not squelettes.is_empty() else null


## Copie les animations communes sur le squelette du modèle, en recalant les chemins des pistes.
static func brancher_animations(racine: Node) -> AnimationPlayer:
	var squelette := _squelette(racine)
	if squelette == null or squelette.find_bone("Hips") == -1:
		push_warning("Squelette non humanoïde, animations désactivées.")
		return null
	var source := load(ANIMATIONS) as PackedScene
	if source == null:
		push_warning("Animations introuvables : " + ANIMATIONS)
		return null
	var instance := source.instantiate()
	var lecteur_source := instance.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var lecteur := AnimationPlayer.new()
	lecteur.name = "Animations"
	racine.add_child(lecteur)
	var chemin := str(racine.get_path_to(squelette))
	var bibliotheque := AnimationLibrary.new()
	for nom in ANIMS_UTILES:
		if lecteur_source == null or not lecteur_source.has_animation(nom):
			continue
		var anim: Animation = lecteur_source.get_animation(nom).duplicate(true)
		for i in range(anim.get_track_count() - 1, -1, -1):
			var os := anim.track_get_path(i).get_concatenated_subnames()
			if os == "" or squelette.find_bone(os) == -1:
				anim.remove_track(i)
			else:
				anim.track_set_path(i, NodePath(chemin + ":" + os))
		anim.loop_mode = Animation.LOOP_LINEAR
		bibliotheque.add_animation(nom, anim)
	lecteur.add_animation_library("", bibliotheque)
	instance.free()
	if lecteur.has_animation("Idle"):
		lecteur.play("Idle")
	return lecteur


## Accroche chaque accessoire à son os. Sa place est donnée dans l'espace du personnage
## au repos ; on la convertit dans l'espace de l'os pour qu'il suive ensuite l'animation.
static func ajouter_accessoires(racine: Node3D, liste: Array) -> void:
	var squelette := _squelette(racine)
	if squelette == null:
		return
	# Passage du squelette à la racine du modèle (le modèle VRM peut être tourné ou mis à l'échelle).
	var vers_racine := Transform3D()
	var n: Node = squelette
	while n != null and n != racine:
		if n is Node3D:
			vers_racine = (n as Node3D).transform * vers_racine
		n = n.get_parent()
	var attaches := {}
	for acc in liste:
		var os: String = str(acc.get("os", "Hips"))
		var idx := squelette.find_bone(os)
		if idx == -1:
			push_warning("Os introuvable pour l'accessoire %s : %s" % [acc.get("nom", "?"), os])
			continue
		if not attaches.has(os):
			var attache := BoneAttachment3D.new()
			attache.name = "Attache_" + os
			attache.bone_name = os
			squelette.add_child(attache)
			attaches[os] = attache
		var objet := _objet(acc)
		if objet == null:
			continue
		var repos: Transform3D = vers_racine * squelette.get_bone_global_rest(idx)
		var p = acc.get("position", [0, 0, 0])
		var r = acc.get("rotation", [0, 0, 0])
		var e = acc.get("echelle", [1, 1, 1])
		var base := Basis.from_euler(Vector3(deg_to_rad(r[0]), deg_to_rad(r[1]), deg_to_rad(r[2])))
		base = base.scaled(Vector3(e[0], e[1], e[2])) if e is Array else base.scaled(Vector3.ONE * float(e))
		var voulu := Transform3D(base, repos.origin + Vector3(p[0], p[1], p[2]))
		objet.transform = repos.affine_inverse() * voulu
		attaches[os].add_child(objet)


static func _objet(acc: Dictionary) -> Node3D:
	var chemin: String = str(acc.get("objet", ""))
	if chemin != "" and ResourceLoader.exists(chemin):
		var s := load(chemin) as PackedScene
		if s:
			return s.instantiate() as Node3D
	var forme: Dictionary = acc.get("forme", {})
	if forme.is_empty():
		return null
	var mesh: Mesh
	if forme.has("boite"):
		var b := BoxMesh.new()
		b.size = Vector3(forme.boite[0], forme.boite[1], forme.boite[2])
		mesh = b
	elif forme.has("cylindre"):
		var c := CylinderMesh.new()
		c.top_radius = forme.cylindre[0]
		c.bottom_radius = forme.cylindre[0]
		c.height = forme.cylindre[1]
		mesh = c
	elif forme.has("cone"):
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = forme.cone[0]
		c.height = forme.cone[1]
		mesh = c
	elif forme.has("sphere"):
		var s := SphereMesh.new()
		s.radius = forme.sphere[0]
		s.height = forme.sphere[0] * 2.0
		mesh = s
	elif forme.has("tore"):
		var t := TorusMesh.new()
		t.inner_radius = forme.tore[0]
		t.outer_radius = forme.tore[1]
		mesh = t
	else:
		return null
	var couleur := Donnees.couleur(acc.get("couleur"), Color(0.5, 0.5, 0.5))
	if acc.get("brille", false):
		var m := StandardMaterial3D.new()
		m.albedo_color = couleur
		m.emission_enabled = true
		m.emission = couleur
		m.emission_energy_multiplier = 1.4
		mesh.set("material", m)
	else:
		var m := ShaderMaterial.new()
		m.shader = SHADER_TOON
		m.set_shader_parameter("couleur", couleur)
		var contour := ShaderMaterial.new()
		contour.shader = SHADER_CONTOUR
		m.next_pass = contour
		mesh.set("material", m)
	var mi := MeshInstance3D.new()
	mi.name = str(acc.get("nom", "Accessoire"))
	mi.mesh = mesh
	return mi
