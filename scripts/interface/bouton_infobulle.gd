extends Button
## Un bouton avec une infobulle encadrée (texte BBCode) : voir Infobulle.sur_bouton() et Infobulle.dynamique().

var bb := ""
var bordure := Color(0, 0, 0, 0)
## Texte calculé à l'ouverture de l'infobulle (Callable qui rend du BBCode ; vide = pas d'infobulle).
var fournisseur := Callable()


func _make_custom_tooltip(_for_text: String) -> Object:
	var t := bb
	if fournisseur.is_valid():
		t = str(fournisseur.call())
	return load("res://scripts/interface/infobulle.gd").panneau(t, bordure)
