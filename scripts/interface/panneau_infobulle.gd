extends PanelContainer
## Un cadre (jeton de l'ordre des tours…) avec une infobulle calculée au survol : « fournisseur » rend un
## Control (comme Infobulle.riche()) ou du BBCode (encadré par Infobulle.panneau()). Voir bouton_infobulle.gd.

var fournisseur := Callable()


func _make_custom_tooltip(_for_text: String) -> Object:
	if not fournisseur.is_valid():
		return null
	var r = fournisseur.call()
	if r is Control:
		return r
	return load("res://scripts/interface/infobulle.gd").panneau(str(r))
