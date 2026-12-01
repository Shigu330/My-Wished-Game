extends RefCounted
## Qualité des objets (donnees/qualites.json) : couleur, nom et niveau d'objet (ilvl).
## Une seule source pour la bordure de l'icône, le fond et le nom coloré, partout.

const Donnees := preload("res://scripts/systeme/donnees.gd")


static func objet(id: String) -> Dictionary:
	return Donnees.entree("objets", "objets", id)


## Clé de qualité d'un objet : la rareté d'une pièce, « quete » pour un objet de quête, sinon « commun ».
static func de(id: String) -> String:
	var o := objet(id)
	if o.get("quete", false):
		return "quete"
	var r := str(o.get("equipement", {}).get("rarete", "commun"))
	return r if Donnees.valeur("qualites", "qualites", {}).has(r) else "commun"


static func fiche(cle: String) -> Dictionary:
	return Donnees.valeur("qualites", "qualites", {}).get(cle, {})


static func couleur_de(cle: String) -> Color:
	return Donnees.couleur(fiche(cle).get("couleur"), Color("c9ced6"))


static func couleur(id: String) -> Color:
	return couleur_de(de(id))


static func nom(id: String) -> String:
	return str(fiche(de(id)).get("nom", de(id).capitalize()))


static func rang(id: String) -> int:
	return int(fiche(de(id)).get("rang", 1))


## Niveau d'objet d'une pièce : niveau + bonus de qualité + niveau de forge. -1 si ce n'est pas une pièce.
static func ilvl(id: String) -> int:
	var eq: Dictionary = objet(id).get("equipement", {})
	if eq.is_empty():
		return -1
	var Artisanat = load("res://scripts/systeme/artisanat.gd")
	return int(eq.get("niveau", 1)) + int(fiche(de(id)).get("ilvl", 0)) + int(Artisanat.niveau_forge(id))


## Le détail du calcul de l'ilvl, pour l'infobulle : « niveau 4 + Rare 4 + forge 2 ».
static func detail_ilvl(id: String) -> String:
	var eq: Dictionary = objet(id).get("equipement", {})
	if eq.is_empty():
		return ""
	var Artisanat = load("res://scripts/systeme/artisanat.gd")
	var t := "niveau %d + %s %d" % [int(eq.get("niveau", 1)), nom(id), int(fiche(de(id)).get("ilvl", 0))]
	var nf := int(Artisanat.niveau_forge(id))
	if nf > 0:
		t += " + forge %d" % nf
	return t


## Hexa de la couleur, pour le BBCode.
static func hexa(id: String) -> String:
	return couleur(id).to_html(false)
