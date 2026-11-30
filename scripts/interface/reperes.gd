extends RefCounted
## Icônes des repères (minicarte, grande carte, boussole) : de vraies icônes (game-icons.net, CC BY 3.0)
## sur une pastille sombre cerclée de la couleur du type. Réglages dans donnees/reperes.json (moddable).

const Charte := preload("res://scripts/systeme/charte.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Alterations := preload("res://scripts/interface/alterations.gd")

static var _cache := {}


## Type d'affichage d'une entrée de carte : lieu, passage, passage_ferme, pnj, ennemi, ennemi_sauvage.
static func genre(e: Dictionary) -> String:
	var t := str(e.get("type", "lieu"))
	if t == "passage" and not e.get("ouvert", true):
		return "passage_ferme"
	if t == "ennemi" and e.get("sauvage", false):
		return "ennemi_sauvage"
	return t


## Nom de l'icône d'une entrée de carte.
static func icone(e: Dictionary) -> String:
	if str(e.get("icone", "")) != "":
		return str(e.icone)
	var texte := str(e.get("texte", "")).to_lower()
	var t := str(e.get("type", "lieu"))
	if t in ["lieu", "passage"] and texte != "":
		for m in Donnees.valeur("reperes", "mots", []):
			if m is Array and m.size() >= 2 and texte.contains(str(m[0])):
				return str(m[1])
	var g := genre(e)
	var types: Dictionary = Donnees.valeur("reperes", "types", {})
	return str(types.get(g, types.get(g.get_slice("_", 0), "position-marker")))


static func couleur(e: Dictionary) -> Color:
	var nom := str(Donnees.valeur("reperes", "couleurs", {}).get(genre(e), "cristal"))
	return Color(nom) if nom.begins_with("#") else Charte.couleur(nom)


## La pastille d'un repère, en texture : disque sombre, anneau de couleur, icône claire.
static func texture(e: Dictionary, taille: int) -> Texture2D:
	var nom := icone(e)
	var coul := couleur(e)
	var k := "%s|%s|%d" % [nom, coul.to_html(), taille]
	if _cache.has(k):
		return _cache[k]
	var trace := Alterations.trace(nom)
	var clair := coul.lerp(Color.WHITE, 0.25)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">' \
		+ '<circle cx="256" cy="256" r="236" fill="#0d1218" fill-opacity="0.92" stroke="#%s" stroke-width="34"/>' % coul.to_html(false) \
		+ '<g transform="translate(106 106) scale(0.586)">%s</g></svg>' % trace.replace('"C"', '"#%s"' % clair.to_html(false))
	var img := Image.new()
	var tex: Texture2D = null
	if img.load_svg_from_string(svg, taille / 512.0) == OK:
		tex = ImageTexture.create_from_image(img)
	_cache[k] = tex
	return tex
