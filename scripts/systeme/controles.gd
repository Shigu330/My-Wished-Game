extends RefCounted
## Actions de jeu et leurs touches. Toutes les touches sont remappables (menu Options),
## les changements vont dans user://options.json. Le code lit seulement les noms d'actions.

const Options := preload("res://scripts/systeme/options.gd")

## action -> {nom affiché, touches clavier par défaut, axe et sens du stick, bouton manette}
const ACTIONS := {
	"haut": {"nom": "Avancer", "touches": [KEY_Z, KEY_W, KEY_UP], "axe": JOY_AXIS_LEFT_Y, "sens": -1.0, "bouton": JOY_BUTTON_DPAD_UP},
	"bas": {"nom": "Reculer", "touches": [KEY_S, KEY_DOWN], "axe": JOY_AXIS_LEFT_Y, "sens": 1.0, "bouton": JOY_BUTTON_DPAD_DOWN},
	"gauche": {"nom": "Aller à gauche", "touches": [KEY_Q, KEY_A, KEY_LEFT], "axe": JOY_AXIS_LEFT_X, "sens": -1.0, "bouton": JOY_BUTTON_DPAD_LEFT},
	"droite": {"nom": "Aller à droite", "touches": [KEY_D, KEY_RIGHT], "axe": JOY_AXIS_LEFT_X, "sens": 1.0, "bouton": JOY_BUTTON_DPAD_RIGHT},
	"interagir": {"nom": "Parler, examiner", "touches": [KEY_E, KEY_SPACE, KEY_ENTER], "bouton": JOY_BUTTON_A},
	"se_defendre": {"nom": "Combat : se défendre", "touches": [KEY_D], "bouton": JOY_BUTTON_X},
	"passer": {"nom": "Combat : passer", "touches": [KEY_P], "bouton": JOY_BUTTON_Y},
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
		var b := InputEventJoypadButton.new()
		b.button_index = a.bouton
		InputMap.action_add_event(nom, b)


## Texte des touches clavier d'une action, ex. « Z, W, Haut ».
static func texte_touches(nom: String) -> String:
	var t: PackedStringArray = []
	for ev in InputMap.action_get_events(nom):
		if ev is InputEventKey:
			t.append(OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(ev.physical_keycode)))
	return ", ".join(t)


## Remplace les touches clavier d'une action par une seule touche (la manette ne change pas).
static func remapper(nom: String, touche: Key) -> void:
	var perso: Dictionary = Options.valeur("controles", {}).duplicate()
	perso[nom] = int(touche)
	Options.changer("controles", perso)
	installer(true)


static func reinitialiser() -> void:
	Options.changer("controles", {})
	installer(true)
