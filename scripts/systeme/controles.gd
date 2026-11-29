extends RefCounted
## Actions de jeu et leurs touches. Toutes les touches sont remappables (menu Options),
## les changements vont dans user://options.json. Le code lit seulement les noms d'actions.
##
## Disposition du clavier : les touches sont des touches PHYSIQUES (leur place sur le clavier,
## repérée sur un clavier QWERTY). KEY_W est donc la touche en haut à gauche des lettres :
## Z sur un AZERTY, W sur un QWERTY. Une seule touche par direction, et le nom affiché est
## toujours celui de la disposition du joueur (texte_touche).

const Options := preload("res://scripts/systeme/options.gd")

## action -> {nom affiché, touches clavier par défaut, axe et sens du stick, bouton manette}
const ACTIONS := {
	"haut": {"nom": "Avancer", "touches": [KEY_W, KEY_UP], "axe": JOY_AXIS_LEFT_Y, "sens": -1.0, "bouton": JOY_BUTTON_DPAD_UP},
	"bas": {"nom": "Reculer", "touches": [KEY_S, KEY_DOWN], "axe": JOY_AXIS_LEFT_Y, "sens": 1.0, "bouton": JOY_BUTTON_DPAD_DOWN},
	"gauche": {"nom": "Aller à gauche", "touches": [KEY_A, KEY_LEFT], "axe": JOY_AXIS_LEFT_X, "sens": -1.0, "bouton": JOY_BUTTON_DPAD_LEFT},
	"droite": {"nom": "Aller à droite", "touches": [KEY_D, KEY_RIGHT], "axe": JOY_AXIS_LEFT_X, "sens": 1.0, "bouton": JOY_BUTTON_DPAD_RIGHT},
	"camera_gauche": {"nom": "Tourner la caméra (gauche)", "touches": [KEY_Q], "axe": JOY_AXIS_RIGHT_X, "sens": -1.0, "bouton": JOY_BUTTON_INVALID},
	"camera_droite": {"nom": "Tourner la caméra (droite)", "touches": [KEY_R], "axe": JOY_AXIS_RIGHT_X, "sens": 1.0, "bouton": JOY_BUTTON_INVALID},
	"camera_haut": {"nom": "Caméra : regarder plus loin (aussi la molette)", "touches": [KEY_PAGEUP], "axe": JOY_AXIS_RIGHT_Y, "sens": -1.0, "bouton": JOY_BUTTON_INVALID},
	"camera_bas": {"nom": "Caméra : regarder de plus haut (aussi la molette)", "touches": [KEY_PAGEDOWN], "axe": JOY_AXIS_RIGHT_Y, "sens": 1.0, "bouton": JOY_BUTTON_INVALID},
	"interagir": {"nom": "Parler, examiner", "touches": [KEY_E, KEY_SPACE, KEY_ENTER], "bouton": JOY_BUTTON_A},
	"se_defendre": {"nom": "Combat : se défendre", "touches": [KEY_D], "bouton": JOY_BUTTON_X},
	"passer": {"nom": "Combat : passer", "touches": [KEY_P], "bouton": JOY_BUTTON_Y},
	"equipe": {"nom": "Équipe", "touches": [KEY_I], "bouton": JOY_BUTTON_Y},
	"vitesse_combat": {"nom": "Combat : vitesse ×2", "touches": [KEY_V], "bouton": JOY_BUTTON_RIGHT_SHOULDER},
	"combat_auto": {"nom": "Combat : automatique", "touches": [KEY_O], "bouton": JOY_BUTTON_LEFT_SHOULDER},
	"carte": {"nom": "Agrandir la carte", "touches": [KEY_TAB], "bouton": JOY_BUTTON_BACK},
	"pause": {"nom": "Menu pause", "touches": [KEY_ESCAPE], "bouton": JOY_BUTTON_START},
}

static var _installe := false


## Crée les actions (touches par défaut), puis applique les touches choisies par le joueur.
static func installer(forcer := false) -> void:
	if _installe and not forcer:
		return
	_installe = true
	var perso: Dictionary = Options.valeur("controles", {})
	for nom in ACTIONS:
		var a: Dictionary = ACTIONS[nom]
		if InputMap.has_action(nom):
			InputMap.erase_action(nom)
		InputMap.add_action(nom, 0.3)
		var touches: Array = a.touches
		if perso.has(nom):
			touches = [int(perso[nom])]
		for t in touches:
			var ev := InputEventKey.new()
			ev.physical_keycode = int(t)
			InputMap.action_add_event(nom, ev)
		if a.has("axe"):
			var stick := InputEventJoypadMotion.new()
			stick.axis = a.axe
			stick.axis_value = a.sens
			InputMap.action_add_event(nom, stick)
		if a.bouton != JOY_BUTTON_INVALID:
			var b := InputEventJoypadButton.new()
			b.button_index = a.bouton
			InputMap.action_add_event(nom, b)


## Nom d'une touche physique selon la disposition du joueur (Z sur AZERTY, W sur QWERTY).
static func texte_touche(physique: Key) -> String:
	var k := DisplayServer.keyboard_get_label_from_physical(physique) if DisplayServer.get_name() != "headless" else KEY_NONE
	if k == KEY_NONE:
		k = physique
	return OS.get_keycode_string(k).replace("Up", "↑").replace("Down", "↓").replace("Left", "←").replace("Right", "→") \
		.replace("Space", "Espace").replace("Enter", "Entrée").replace("Escape", "Échap")


## Texte des touches clavier d'une action, ex. « Z, ↑ » sur AZERTY.
static func texte_touches(nom: String) -> String:
	var t: PackedStringArray = []
	if not InputMap.has_action(nom):
		return ""
	for ev in InputMap.action_get_events(nom):
		if ev is InputEventKey:
			t.append(texte_touche(ev.physical_keycode))
	return ", ".join(t)


## Première touche d'une action, pour les aides à l'écran (« Z : avancer »).
static func touche(nom: String) -> String:
	return texte_touches(nom).get_slice(", ", 0)


## Remplace les touches clavier d'une action par une seule touche (la manette ne change pas).
static func remapper(nom: String, touche: Key) -> void:
	var perso: Dictionary = Options.valeur("controles", {}).duplicate()
	perso[nom] = int(touche)
	Options.changer("controles", perso)
	installer(true)


static func reinitialiser() -> void:
	Options.changer("controles", {})
	installer(true)
