extends RefCounted
## Modèles Meshy (lot de la nuit du 03/12/2026) : s'ils sont présents, ils remplacent le modèle d'une
## apparence (héros, PNJ humains : donnees/meshy.json › apparences) ou d'une entrée du catalogue
## (donnees/meshy.json › modeles, même clé que modeles.json).
##
## Les fichiers Meshy ne sont pas dans le dépôt public (licence privée du compte) : ils vivent sur le PC
## dans res://assets/meshy/ (ignoré par Git). Quand un fichier manque, rien ne change : le jeu garde
## l'ancien modèle (VRM, pack gratuit). Un mod peut retirer une ligne de meshy.json pour revenir à l'ancien.
##
## Les modèles Meshy humanoïdes ont le squelette Meshy (24 os), recalé à l'import sur le squelette
## humanoïde de Godot (assets/animations/meshy_bone_map.tres, pose A redressée) : ils jouent donc les
## mêmes animations communes que les VRM (UAL1, Quaternius). Les autres (bêtes, gardiens, décor) sont fixes.

const Donnees := preload("res://scripts/systeme/donnees.gd")

## Champs du catalogue propres à l'ancien fichier (orientation, teinte, morceaux, noms d'animations
## du pack) : ils ne valent plus pour le modèle Meshy et sont retirés de l'entrée.
const CHAMPS_DU_PACK := ["fichiers", "fichier", "rotation_x", "rotation_y", "teinte", "gris", "masquer",
	"sans_surfaces", "animations", "sans_animations", "echelle"]

## Rôles des animations (Modeles.jouer) -> animation commune, pour un modèle Meshy humanoïde.
const ROLES := {"Idle": "Idle", "Walk": "Walk", "Run": "Jog_Fwd", "Attack": "Sword_Attack",
	"Hit": "Hit_Chest", "Death": "Death01"}

## Contour noir des modèles Meshy (shader toon gardé). Coupé par défaut : leur maillage a des détails fins
## (yeux, nez, doigts) que la coque inversée du contour (2 cm) recouvre, et le visage devenait des taches
## blanches. Une entrée peut le remettre avec « contour »: true (meshy.json, ou ses « reglages »).
const CONTOUR := false

## Les textures Meshy ont déjà leur modelé et des couleurs claires : sous l'éclairage toon du jeu (face éclairée
## pleine lumière), la peau et les tissus clairs tournaient au blanc. Ce facteur sur la couleur les ramène
## au rendu du fichier (essai côte à côte du 03/12 : 0,85 rend la peau crème d'origine).
const LUMIERE := 0.85

## Tests : vrai pour faire comme si aucun fichier Meshy n'était présent.
static var desactive := false

## Créatures Meshy animées (lot 1, 03/12) : une entrée de « modeles » avec « anime »: true garde les clips de son
## fichier ; « roles » dit quel clip joue chaque rôle du jeu (Idle, Walk, Run, Attack, Hit, Death). Les rôles de
## « roles_requis » (par défaut ROLES_REQUIS) doivent exister dans le fichier : sinon le jeu garde l'ancien modèle
## (animé, du pack) et le note ici pour toute la partie.
const ROLES_REQUIS := ["Idle", "Walk", "Attack", "Death"]
static var incomplets := {}


## L'entrée Meshy de « cle » dans la table « table » (apparences ou modeles), ou {} si elle n'existe pas
## ou si son fichier manque sur cette machine.
static func entree(table: String, cle: String) -> Dictionary:
	if desactive or cle == "":
		return {}
	var e := Donnees.entree("meshy", table, cle)
	var f := str(e.get("fichier", ""))
	if f == "" or not ResourceLoader.exists(f):
		return {}
	return e


## Entrée du catalogue modeles.json avec le modèle Meshy à la place du fichier d'origine (si présent).
static func catalogue(nom: String, e: Dictionary) -> Dictionary:
	var m := entree("modeles", nom)
	if m.is_empty() or incomplets.has(nom):
		return e
	var r := e.duplicate(true)
	for k in CHAMPS_DU_PACK:
		r.erase(k)
	r["fichiers"] = [str(m.fichier)]
	r["meshy"] = true
	r["contour"] = CONTOUR
	r["teinte"] = [LUMIERE, LUMIERE, LUMIERE]
	r.merge(m.get("reglages", {}), true)
	# Lot 2 : « anime »: false = modèle fixe (sans squelette) qui bouge quand même (scripts/monde/mouvement_fixe.gd).
	if m.has("anime") and not bool(m.anime):
		r["mouvement_fixe"] = true
	if m.get("anime", false):
		r["meshy_anime"] = true
		r["animations"] = (m.get("roles", {}) as Dictionary).duplicate()
		r["roles_requis"] = m.get("roles_requis", ROLES_REQUIS)
	return r


## Lot 5a (03/12) : accessoire tenu (arme, bouclier) remplacé par son modèle Meshy (donnees/meshy.json ›
## accessoires, clé = chemin de l'ancien objet). Les « reglages » de l'entrée remplacent ceux de l'apparence
## (prise, retournement, rotation : le fichier Meshy n'a pas la même orientation que celui du pack).
## Sans fichier sur la machine, l'accessoire reste celui du pack.
static func accessoire(acc: Dictionary) -> Dictionary:
	var m := entree("accessoires", str(acc.get("objet", "")))
	if m.is_empty():
		return acc
	var r := acc.duplicate(true)
	r["objet"] = str(m.fichier)
	r["meshy"] = true
	r.merge(m.get("reglages", {}), true)
	return r


## Retire les morceaux parasites des fichiers Meshy : la sphère d'aide « Icosphere » livrée avec le squelette,
## et le lecteur d'animations du fichier (un seul clip de pose, qui masquerait les animations communes),
## sauf pour un modèle « anime » : ses clips sont ceux qu'il joue.
static func nettoyer(racine: Node, garder_animations := false) -> void:
	for n in racine.find_children("Icosphere*", "MeshInstance3D", true, false):
		n.get_parent().remove_child(n)
		n.free()
	if garder_animations:
		return
	for a in racine.find_children("*", "AnimationPlayer", true, false):
		a.get_parent().remove_child(a)
		a.free()


## Animations communes pour un modèle Meshy humanoïde chargé par le catalogue, avec ses rôles
## (Idle, Walk…). Rend l'AnimationPlayer, ou null si le squelette n'est pas humanoïde.
static func animer(modele: Node3D) -> AnimationPlayer:
	if modele.find_children("*", "Skeleton3D", true, false).is_empty():
		return null  # modèle fixe (bête, serpent, arbre…)
	var Personnages = load("res://scripts/monde/personnages.gd")
	var lecteur: AnimationPlayer = Personnages.brancher_animations(modele)
	if lecteur == null:
		return null
	var noms := {}
	for role in ROLES:
		if lecteur.has_animation(ROLES[role]):
			noms[role] = ROLES[role]
	modele.set_meta("noms_animations", noms)
	if modele.get_parent():
		modele.get_parent().set_meta("noms_animations", noms)
	return lecteur
