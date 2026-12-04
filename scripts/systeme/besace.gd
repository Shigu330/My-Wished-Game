extends RefCounted
## Besace de combat des héros (donnees/objets.json, « besace ») : les objets de combat qu'un héros
## emporte (audit du 03/12, P-2 ; SUIVI P-223, lot P-2). L'état vit dans Partie.etat_heros(id).besace.

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")


static func objet(id: String) -> Dictionary:
	return Donnees.entree("objets", "objets", id)


static func besace_regles() -> Dictionary:
	return Donnees.valeur("objets", "besace", {"emplacements": 6, "par_emplacement": 5})


## Objets de combat qu'emporte le héros. Jamais réglée : les premiers objets de combat du sac.
static func besace(id: String) -> Array:
	var e := Partie.etat_heros(id)
	if e.has("besace"):
		return e.besace
	var l: Array = []
	var ids: Array = Partie.inventaire.keys()
	ids.sort()
	for o in ids:
		if objet(str(o)).get("combat", false) and l.size() < int(besace_regles().get("emplacements", 6)):
			l.append(str(o))
	return l


## Met l'objet dans la besace du héros, ou l'en retire. Renvoie faux si la besace est pleine.
static func basculer_besace(id: String, id_objet: String) -> bool:
	var l: Array = besace(id).duplicate()
	if id_objet in l:
		l.erase(id_objet)
	elif l.size() >= int(besace_regles().get("emplacements", 6)):
		return false
	else:
		l.append(id_objet)
	Partie.etat_heros(id).besace = l
	return true
