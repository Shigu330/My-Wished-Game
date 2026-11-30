extends RefCounted
## Effets visuels des compétences en combat (Binbun FX, CC0 : assets/vfx/binbun/).
## Le choix des effets est dans donnees/effets_sorts.json (moddable) : par élément, un projectile
## (il vole du lanceur à la cible), une frappe (posée sur la cible) et un impact (quand le coup porte).
## Les effets Binbun ne se déplacent ni ne se libèrent seuls : on les pose, on les teinte à la couleur
## de l'élément, on les fait voler (tween), puis on les retire après « duree ».
## Rien ne joue dans le simulateur d'équilibrage ; « animations réduites » garde seulement les impacts.

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const Options := preload("res://scripts/systeme/options.gd")

static var _scenes := {}


static func _actif() -> bool:
	return not Partie.simulation and DisplayServer.get_name() != "headless"


static func _dans_arbre(parent: Node) -> bool:
	return is_instance_valid(parent) and parent.is_inside_tree()


static func _reduit() -> bool:
	return bool(Options.valeur("animations_reduites"))


static func _effet(cle: String) -> Dictionary:
	if cle == "":
		return {}
	return Donnees.table("effets_sorts", "effets").get(cle, {})


static func _element(comp: Dictionary) -> String:
	var e := str(comp.get("element", "neutre"))
	return e if Donnees.table("effets_sorts", "elements").has(e) else "neutre"


static func _couleur(el: String) -> Color:
	return Elements.couleur(el) if el != "neutre" else Color(0.92, 0.90, 0.84)


static func _scene(chemin: String) -> PackedScene:
	if not _scenes.has(chemin):
		_scenes[chemin] = load(chemin) if ResourceLoader.exists(chemin) else null
	return _scenes[chemin]


## Pose un effet (cle de effets_sorts.json) à « pos », teinté de « couleur ». Rend le nœud, ou null.
static func poser(parent: Node3D, cle: String, pos: Vector3, couleur: Color) -> Node3D:
	var e := _effet(cle)
	if e.is_empty() or not _actif():
		return null
	# Arène déjà quittée (fin de combat, retour au monde) : rien à poser.
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var ps := _scene(str(e.get("scene", "")))
	if ps == null:
		return null
	var fx := ps.instantiate() as Node3D
	if fx == null:
		return null
	# Avant l'entrée dans l'arbre : pas de lecture automatique (elle se lancerait deux fois).
	if "autoplay" in fx:
		fx.autoplay = false
	if "one_shot" in fx:
		fx.one_shot = true
	fx.scale = Vector3.ONE * float(e.get("echelle", 1.0))
	parent.add_child(fx)
	fx.global_position = pos if bool(e.get("sol", false)) else pos + Vector3(0.0, float(e.get("hauteur", 0.0)), 0.0)
	_teinter(fx, couleur.darkened(clampf(float(e.get("assombrir", 0.0)), 0.0, 1.0)))
	# Effets ponctuels (animation « main ») : on les lance ; les effets entretenus (« open ») tournent seuls.
	if fx.has_method("play") and (_a_anim(fx, "main") or _a_anim(fx, "oneshot")):
		fx.play()
	_retirer_apres(fx, float(e.get("duree", 1.2)))
	return fx


static func _a_anim(fx: Node, nom: String) -> bool:
	var ap := fx.get_node_or_null("AnimationPlayer") as AnimationPlayer
	return ap != null and ap.has_animation(nom)


static func _teinter(fx: Node, couleur: Color) -> void:
	var clair := couleur.lerp(Color.WHITE, 0.45)
	var sombre := couleur.darkened(0.35)
	for prop in [["primary_color", couleur], ["secondary_color", clair], ["tertiary_color", sombre], ["light_color", couleur]]:
		if prop[0] in fx:
			fx.set(prop[0], prop[1])
	# Shaders additifs : une lueur trop forte blanchit tout sur un sol clair.
	var lueur := float(Donnees.valeur("effets_sorts", "reglages", {}).get("emission", 0.9))
	if "emission" in fx and float(fx.get("emission")) > lueur:
		fx.set("emission", lueur)
	# Lumière des effets : plafonnée (énergie 5 d'origine, trop forte sur un sol clair).
	var lumiere := float(Donnees.valeur("effets_sorts", "reglages", {}).get("lumiere", 2.0))
	if "light_energy" in fx and float(fx.get("light_energy")) > lumiere:
		fx.set("light_energy", lumiere)


## Retire l'effet après sa durée : les effets entretenus se referment d'abord (emitting = false).
static func _retirer_apres(fx: Node3D, duree: float) -> void:
	var arbre := fx.get_tree()
	if arbre == null:
		return
	# Référence faible : la lambda ne garde pas l'effet, qui peut être libéré avec l'arène avant la fin du minuteur.
	var ref: WeakRef = weakref(fx)
	arbre.create_timer(duree, true, false, false).timeout.connect(_fermer.bind(ref, arbre))


static func _fermer(ref: WeakRef, arbre: SceneTree) -> void:
	var fx := ref.get_ref() as Node3D
	if fx == null or not is_instance_valid(fx):
		return
	if "emitting" in fx and _a_anim(fx, "close"):
		fx.emitting = false
		arbre.create_timer(0.6).timeout.connect(_liberer.bind(ref))
	else:
		fx.queue_free()


static func _liberer(ref: WeakRef) -> void:
	var fx := ref.get_ref() as Node
	if fx != null and is_instance_valid(fx):
		fx.queue_free()


static func _centre(noeud: Node3D) -> Vector3:
	var h := float(Donnees.valeur("effets_sorts", "reglages", {}).get("hauteur_cible", 0.9))
	return noeud.global_position + Vector3(0.0, h, 0.0)


## Au lancement d'une compétence offensive : un projectile vole jusqu'à la cible (à distance),
## ou une frappe se pose sur elle (corps à corps, foudre, séisme…). À attendre avant le résultat.
static func lancer(parent: Node3D, acteur, cible, comp: Dictionary) -> void:
	if not _actif() or not _dans_arbre(parent) or acteur.noeud == null or cible.noeud == null or _reduit():
		return
	var el := _element(comp)
	var couleur := _couleur(el)
	var regle: Dictionary = Donnees.table("effets_sorts", "elements").get(el, {})
	var physique := str(comp.get("nature", "physique")) == "physique" and el == "neutre"
	var distance := str(comp.get("portee", "")) == "distance" or str(comp.get("nature", "")) == "magique"
	var projectile := ""
	var frappe := str(regle.get("frappe", ""))
	if physique:
		var ph: Dictionary = Donnees.table("effets_sorts", "physique")
		projectile = str(ph.get("distance", "")) if distance else ""
		frappe = "" if distance else str(ph.get("melee_heros" if (acteur.camp == "heros" and not acteur.creature) else "melee", ""))
	elif distance:
		projectile = str(regle.get("projectile", ""))
	elif frappe == "":
		# Sort au corps à corps (Taille ardente…) : une frappe teintée, jamais un projectile.
		var ph: Dictionary = Donnees.table("effets_sorts", "physique")
		frappe = str(regle.get("melee", ph.get("melee_heros" if (acteur.camp == "heros" and not acteur.creature) else "melee", "")))
	if projectile != "" and not _effet(projectile).is_empty():
		var lancer_cle := str(regle.get("lancer", ""))
		if lancer_cle != "" and not physique:
			var cast := poser(parent, lancer_cle, _centre(acteur.noeud), couleur)
			if cast:
				cast.basis = _vers(_centre(acteur.noeud), _centre(cible.noeud)).scaled(cast.scale)
		await _voler(parent, projectile, _centre(acteur.noeud), _centre(cible.noeud), couleur)
	elif frappe != "":
		var e := _effet(frappe)
		var pos: Vector3 = cible.noeud.global_position if bool(e.get("sol", false)) else _centre(cible.noeud)
		var fx := poser(parent, frappe, pos + _recul(e, acteur, cible), couleur)
		if fx and bool(e.get("vers_lanceur", false)):
			fx.basis = _vers(_centre(acteur.noeud), _centre(cible.noeud)).scaled(fx.scale)


## Avance une frappe vers le lanceur (sinon elle disparaît derrière la cible).
static func _recul(e: Dictionary, acteur, cible) -> Vector3:
	if not bool(e.get("vers_lanceur", false)):
		return Vector3.ZERO
	var dir: Vector3 = acteur.noeud.global_position - cible.noeud.global_position
	dir.y = 0.0
	if dir.length() < 0.01:
		return Vector3.ZERO
	var d := float(Donnees.valeur("effets_sorts", "reglages", {}).get("recul_frappe", 0.6))
	return dir.normalized() * minf(d, dir.length() * 0.5)


## Orientation : l'axe +X local (sens des effets Binbun) vers la cible.
static func _vers(de: Vector3, a: Vector3) -> Basis:
	var dir := a - de
	dir.y = 0.0
	if dir.length() < 0.01:
		return Basis.IDENTITY
	return Basis.looking_at(dir.normalized(), Vector3.UP) * Basis(Vector3.UP, PI / 2.0)


static func _voler(parent: Node3D, cle: String, de: Vector3, a: Vector3, couleur: Color) -> void:
	var fx := poser(parent, cle, de, couleur)
	if fx == null:
		return
	var echelle := fx.scale
	fx.basis = _vers(de, a).scaled(echelle)
	var duree := float(Donnees.valeur("effets_sorts", "reglages", {}).get("vol", 0.32))
	var t := fx.create_tween()
	t.tween_property(fx, "global_position", a, duree)
	# On attend un minuteur et pas t.finished : si l'effet est libéré avant (mod, durée courte),
	# le tween meurt sans finir et le combat resterait bloqué.
	await fx.get_tree().create_timer(duree, false).timeout


## Quand le coup porte : un impact de la couleur de l'élément, et un grand impact sur un critique.
static func impact(parent: Node3D, cible, comp: Dictionary, critique := false) -> void:
	if not _actif() or not _dans_arbre(parent) or cible.noeud == null:
		return
	var el := _element(comp)
	var regle: Dictionary = Donnees.table("effets_sorts", "elements").get(el, {})
	poser(parent, str(regle.get("impact", "")), _centre(cible.noeud), _couleur(el))
	if critique:
		poser(parent, "critique", _centre(cible.noeud), _couleur(el).lerp(Color(1.0, 0.85, 0.4), 0.5))


## Soins, relève et effets : un bouclier doux sur l'allié, une charge sombre sur l'ennemi.
static func soutien(parent: Node3D, acteur, cible, comp: Dictionary) -> void:
	if not _actif() or not _dans_arbre(parent) or cible.noeud == null or _reduit():
		return
	var s: Dictionary = Donnees.table("effets_sorts", "soutien")
	var type := str(comp.get("type", ""))
	var cle := str(s.get(type, ""))
	if type == "effet":
		cle = str(s.get("effet_allie" if acteur.camp == cible.camp else "effet_ennemi", ""))
	var el := _element(comp)
	var couleur := _couleur(el) if el != "neutre" else (Color(0.55, 0.95, 0.6) if type in ["soin", "relever"] else Color(0.85, 0.80, 1.0))
	poser(parent, cle, cible.noeud.global_position, couleur)
