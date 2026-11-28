extends RefCounted
## Les modèles 3D des packs gratuits (Kenney, Quaternius, KayKit…), rendus au style du jeu.
##
## donnees/modeles.json associe un nom de catalogue (« arbre_vert », « renard », « villageoise »…)
## à un ou plusieurs fichiers .glb, avec leur taille voulue et leurs animations. Un mod peut
## remplacer n'importe quel modèle en changeant ce fichier. Si un fichier manque, instancier()
## rend null et l'appelant garde ses formes simples.
##
## Chaque matériau du modèle devient le shader toon commun (couleur et texture gardées),
## pour que des packs différents aient l'air du même jeu.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Silhouettes := preload("res://scripts/monde/silhouettes.gd")
const SHADER_TOON := preload("res://shaders/toon.gdshader")
const SHADER_CONTOUR := preload("res://shaders/contour.gdshader")

## Noms d'animations reconnus dans les packs, par rôle (on prend la première qui existe).
const ALIAS := {
	"Idle": ["Idle", "Idle_A", "Idle_Neutral", "Idle_Loop", "idle", "Standing", "Eating", "Idle_2"],
	"Walk": ["Walk", "Walking", "Walk_Loop", "walk", "Walk_A"],
	"Run": ["Run", "Running", "Gallop", "Run_Loop", "run", "Jog_Fwd", "Sprint"],
	"Attack": ["Attack", "Attack_Headbutt", "Attack_Kick", "Punch", "Sword_Attack", "Bite", "attack"],
	"Hit": ["HitReact", "Hit_React", "RecieveHit", "ReceiveHit", "Hit", "Damage"],
	"Death": ["Death", "Dying", "Die", "death"],
}

static var _cache := {}


## Une entrée du catalogue : {fichiers: [..], hauteur, rotation_y, estompable, animations: {Idle: "..."}}.
static func entree(nom: String) -> Dictionary:
	return Donnees.entree("modeles", "modeles", nom)


static func existe(nom: String) -> bool:
	for f in _fichiers(entree(nom)):
		if ResourceLoader.exists(f):
			return true
	return false


static func _fichiers(e: Dictionary) -> Array:
	var f = e.get("fichiers", e.get("fichier", []))
	return f if f is Array else [f]


## Instancie le modèle « nom » (variante choisie par « variante », un entier quelconque).
## Rend null si le catalogue ou le fichier manque.
static func instancier(nom: String, variante := 0) -> Node3D:
	var e := entree(nom)
	var fichiers := _fichiers(e).filter(func(f): return ResourceLoader.exists(str(f)))
	if fichiers.is_empty():
		return null
	var chemin := str(fichiers[absi(variante) % fichiers.size()])
	var scene: PackedScene = _cache.get(chemin)
	if scene == null:
		scene = load(chemin) as PackedScene
		if scene == null:
			return null
		_cache[chemin] = scene
	var modele := scene.instantiate() as Node3D
	if modele == null:
		return null
	var racine := Node3D.new()
	racine.name = nom.capitalize().replace(" ", "")
	racine.add_child(modele)
	modele.rotation_degrees.y = float(e.get("rotation_y", 0.0))
	styliser(modele, bool(e.get("estompable", false)), bool(e.get("contour", true)))
	# Taille : hauteur voulue en mètres (ou échelle fixe), posé au sol.
	var boite := englobant(modele)
	if e.has("hauteur") and boite.size.y > 0.001:
		modele.scale = Vector3.ONE * float(e.hauteur) / boite.size.y
	elif e.has("echelle"):
		modele.scale = Vector3.ONE * float(e.echelle)
	boite = englobant(modele)
	modele.position.y -= boite.position.y
	if bool(e.get("centrer", false)):
		modele.position.x -= boite.get_center().x
		modele.position.z -= boite.get_center().z
	racine.set_meta("taille", boite.size)
	var lecteur := _animations(modele, e.get("animations", {}))
	if lecteur:
		racine.set_meta("animations", lecteur)
		jouer(racine, "Idle")
	return racine


## Joue une animation par son rôle (Idle, Walk, Run, Attack, Hit, Death). Rend vrai si elle existe.
static func jouer(racine: Node, role: String, vitesse := 1.0) -> bool:
	var lecteur: AnimationPlayer = racine.get_meta("animations") if racine and racine.has_meta("animations") else null
	if lecteur == null:
		return false
	var noms: Dictionary = racine.get_meta("noms_animations", {})
	var nom := str(noms.get(role, ""))
	if nom == "" or not lecteur.has_animation(nom):
		return false
	lecteur.play(nom, 0.2, vitesse)
	return true


## Trouve l'AnimationPlayer du modèle et associe les rôles (Idle, Walk…) à ses animations.
static func _animations(modele: Node, imposees: Dictionary) -> AnimationPlayer:
	var lecteurs := modele.find_children("*", "AnimationPlayer", true, false)
	if lecteurs.is_empty():
		return null
	var lecteur := lecteurs[0] as AnimationPlayer
	var liste := lecteur.get_animation_list()
	var noms := {}
	for role in ALIAS:
		var choisi := str(imposees.get(role, ""))
		if choisi == "" or not lecteur.has_animation(choisi):
			choisi = ""
			for a in ALIAS[role]:
				for n in liste:
					# Les packs préfixent parfois : « AnimalArmature|Idle ».
					if n == a or n.ends_with("|" + a) or n.ends_with("_" + a):
						choisi = n
						break
				if choisi != "":
					break
		if choisi != "":
			noms[role] = choisi
			var anim := lecteur.get_animation(choisi)
			if role in ["Idle", "Walk", "Run"]:
				anim.loop_mode = Animation.LOOP_LINEAR
	var racine := modele.get_parent() if modele.get_parent() else modele
	racine.set_meta("noms_animations", noms)
	modele.set_meta("noms_animations", noms)
	return lecteur


## Remplace les matériaux par le shader toon (couleur et texture d'origine gardées).
static func styliser(n: Node, estompable := false, contour := true) -> void:
	var toon: Shader = SHADER_TOON if estompable else Silhouettes.fixe(SHADER_TOON)
	var ligne: Shader = SHADER_CONTOUR if estompable else Silhouettes.fixe(SHADER_CONTOUR)
	var deja := {}
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for s in m.mesh.get_surface_count():
			var source: Material = m.get_surface_override_material(s)
			if source == null:
				source = m.mesh.surface_get_material(s)
			if deja.has(source):
				m.set_surface_override_material(s, deja[source])
				continue
			var t := ShaderMaterial.new()
			t.shader = toon
			var couleur := Color.WHITE
			var texture: Texture2D = null
			var brille := false
			if source is BaseMaterial3D:
				couleur = (source as BaseMaterial3D).albedo_color
				texture = (source as BaseMaterial3D).albedo_texture
				brille = (source as BaseMaterial3D).emission_enabled
			if brille:
				# Les parties lumineuses (cristaux, flammes) gardent leur matériau.
				deja[source] = source
				continue
			t.set_shader_parameter("couleur", couleur)
			if texture:
				t.set_shader_parameter("texture_couleur", texture)
			if contour:
				var c := ShaderMaterial.new()
				c.shader = ligne
				t.next_pass = c
			deja[source] = t
			m.set_surface_override_material(s, t)


## Boîte englobante de tous les maillages, dans l'espace du parent de « n ».
static func englobant(n: Node3D) -> AABB:
	var boite := AABB()
	var premiere := true
	var base := n.get_parent() as Node3D
	var inverse := base.global_transform.affine_inverse() if base and base.is_inside_tree() else Transform3D.IDENTITY
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var t := _transform_vers(m, base)
		var b := t * m.mesh.get_aabb()
		boite = b if premiere else boite.merge(b)
		premiere = false
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var b := _transform_vers(n, base) * (n as MeshInstance3D).mesh.get_aabb()
		boite = b if premiere else boite.merge(b)
	return boite


## Transformation d'un nœud vers l'espace de « base », sans passer par l'arbre de scène.
static func _transform_vers(n: Node3D, base: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var x: Node = n
	while x != null and x != base:
		if x is Node3D:
			t = (x as Node3D).transform * t
		x = x.get_parent()
	return t
