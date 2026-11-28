extends RefCounted
## Symboles des éléments (Charte du Reliquaire), dessinés depuis leur tracé SVG
## à la taille et à la couleur voulues, puis gardés en mémoire.

const SVG := {
	"feu": '<path fill="C" d="M12.5 2c.6 3.4 3 5 4.6 7.3A7.2 7.2 0 0 1 12 21.5 7 7 0 0 1 5 14.6c0-2.6 1.2-4.4 2.6-5.9.2 1.7.9 3 2.2 3.6-.4-3.9.8-7.6 2.7-10.3z"/>',
	"eau": '<path fill="C" d="M12 2.2c-3.4 4.8-6.6 8.4-6.6 12.4a6.6 6.6 0 0 0 13.2 0c0-4-3.2-7.6-6.6-12.4z"/>',
	"vent": '<path fill="none" stroke="C" stroke-width="2.2" stroke-linecap="round" d="M3 8.5h10.5a3 3 0 1 0-3-3M3 12.5h15a3 3 0 1 1-3 3M3 16.5h7"/>',
	"foudre": '<path fill="C" d="M14 1.8 4.2 13.6h6.4l-1.4 8.6 10.6-12.6h-6.6z"/>',
	"flore": '<path fill="C" d="M4.5 19.5C4.5 9.6 10.4 4 20 4c0 9.7-5.6 15.5-15.5 15.5z"/><path fill="none" stroke="#0d1218" stroke-width="1.5" stroke-linecap="round" d="M5.5 18.5 14 10"/>',
	"terre": '<path fill="C" d="M1.8 20.5 9 6.5l4.3 7.2 2.3-3.6 6.6 10.4z"/>',
	"faune": '<g fill="C"><ellipse cx="12" cy="16" rx="5" ry="4.4"/><ellipse cx="5.2" cy="10.6" rx="2.1" ry="2.6"/><ellipse cx="9.3" cy="6.4" rx="2.1" ry="2.7"/><ellipse cx="14.7" cy="6.4" rx="2.1" ry="2.7"/><ellipse cx="18.8" cy="10.6" rx="2.1" ry="2.6"/></g>',
	"neutre": '<circle cx="12" cy="12" r="7.5" fill="none" stroke="C" stroke-width="2.4"/>',
}

static var _cache := {}


## Symbole d'un élément ; un élément inconnu (ajouté par un mod) prend le cercle neutre.
static func element(e: String, taille: int, couleur: Color) -> Texture2D:
	var cle := "%s|%d|%s" % [e, taille, couleur.to_html()]
	if _cache.has(cle):
		return _cache[cle]
	var trace: String = SVG.get(e, SVG["neutre"])
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24">%s</svg>' % trace.replace('"C"', '"#%s"' % couleur.to_html(false))
	var img := Image.new()
	var tex: Texture2D = null
	if img.load_svg_from_string(svg, taille / 24.0) == OK:
		tex = ImageTexture.create_from_image(img)
	_cache[cle] = tex
	return tex
