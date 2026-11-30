extends RefCounted
## Les étages de la tour (donnees/etages.json) : chaque étage est une seule carte faite
## de tronçons (les zones), chargés autour du héros. Ce script ne fait que lire les données
## et convertir les positions ; le chargement lui-même est dans etage.gd.

const Donnees := preload("res://scripts/systeme/donnees.gd")


static func etages() -> Dictionary:
	return Donnees.table("etages", "etages")


static func etage(id: String) -> Dictionary:
	return etages().get(id, {})


## Tronçons d'un étage, triés par « ordre » : [{id, nom, scene, origine: Vector3, taille, ordre, sol, feuilles, musique}].
static func troncons(id_etage: String) -> Array:
	var liste: Array = []
	var t: Dictionary = etage(id_etage).get("troncons", {})
	for id in t:
		var e: Dictionary = t[id]
		var o = e.get("origine", [0, 0, 0])
		liste.append({
			"id": str(id),
			"nom": str(e.get("nom", id)),
			"scene": str(e.get("scene", "")),
			"origine": Vector3(o[0], o[1], o[2]) if o is Array and o.size() == 3 else Vector3.ZERO,
			"taille": float(e.get("taille", 60.0)),
			"ordre": int(e.get("ordre", 99)),
			"sol": Color.html(str(e.get("sol", "#5c7a4c"))),
			"feuilles": float(e.get("feuilles", 0.0)),
			"musique": str(e.get("musique", "")),
		})
	liste.sort_custom(func(a, b): return a.ordre < b.ordre)
	return liste


## Le cœur de la tour (la racine maîtresse) : {pos: Vector3, rayon} ou {} si l'étage n'en a pas.
static func coeur(id_etage: String) -> Dictionary:
	var c = etage(id_etage).get("coeur", null)
	if not c is Dictionary:
		return {}
	var p = c.get("pos", [0, 0, 0])
	return {"pos": Vector3(p[0], p[1], p[2]), "rayon": float(c.get("rayon", 12.0))}


## L'étage et le tronçon dont la scène est cette zone : {etage, scene_etage, troncon} ou {}.
static func troncon_de_scene(scene: String) -> Dictionary:
	for id_e in etages():
		for t in troncons(id_e):
			if t.scene == scene:
				return {"etage": id_e, "scene_etage": str(etage(id_e).get("scene", "")), "troncon": t}
	return {}


## L'identifiant de l'étage dont c'est la scène, ou "".
static func etage_de_scene(scene: String) -> String:
	for id_e in etages():
		if str(etage(id_e).get("scene", "")) == scene:
			return id_e
	return ""


## Le tronçon qui contient ce point (coordonnées de l'étage), ou {}.
static func troncon_a(id_etage: String, pos: Vector3) -> Dictionary:
	var meilleur := {}
	var d_min := INF
	for t in troncons(id_etage):
		var d := distance(t, pos)
		if d < d_min:
			d_min = d
			meilleur = t
	return meilleur if d_min <= 0.5 else {}


## Distance horizontale d'un point au carré du tronçon (0 à l'intérieur).
static func distance(t: Dictionary, pos: Vector3) -> float:
	var demi: float = t.taille / 2.0
	var o: Vector3 = t.origine
	var dx := maxf(absf(pos.x - o.x) - demi, 0.0)
	var dz := maxf(absf(pos.z - o.z) - demi, 0.0)
	return Vector2(dx, dz).length()


## Nom du lieu à afficher (menu Charger, minimap) pour une scène et une position.
static func nom_lieu(scene: String, pos: Vector3, noms_zones := {}) -> String:
	var e := etage_de_scene(scene)
	if e != "":
		var t := troncon_a(e, pos)
		return t.nom if not t.is_empty() else str(etage(e).get("nom", "?"))
	var t2 := troncon_de_scene(scene)
	if not t2.is_empty():
		return t2.troncon.nom
	return str(noms_zones.get(scene, "?"))
