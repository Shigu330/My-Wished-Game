extends Button
## Un bouton avec une infobulle encadrée (texte BBCode) : voir Infobulle.sur_bouton().

var bb := ""
var bordure := Color(0, 0, 0, 0)


func _make_custom_tooltip(_for_text: String) -> Object:
	return load("res://scripts/interface/infobulle.gd").panneau(bb, bordure)
