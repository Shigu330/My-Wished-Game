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
	"camera_droite": {"nom": "Tourner la caméra (droite)", "touches": [KEY_E], "axe": JOY_AXIS_RIGHT_X, "sens": 1.0, "bouton": JOY_BUTTON_INVALID},
	"camera_haut": {"nom": "Caméra : regarder plus loin (aussi la souris)", "touches": [KEY_PAGEUP], "axe": JOY_AXIS_RIGHT_Y, "sens": -1.0, "bouton": JOY_BUTTON_INVALID},
	"camera_bas": {"nom": "Caméra : regarder de plus haut (aussi la souris)", "touches": [KEY_PAGEDOWN], "axe": JOY_AXIS_RIGHT_Y, "sens": 1.0, "bouton": JOY_BUTTON_INVALID},
	"marcher": {"nom": "Marcher (approcher sans bruit)", "touches": [KEY_SHIFT], "bouton": JOY_BUTTON_LEFT_STICK},
	"interagir": {"nom": "Parler, examiner", "touches": [KEY_F, KEY_SPACE, KEY_ENTER], "bouton": JOY_BUTTON_A},
	"se_defendre": {"nom": "Combat : se défendre", "touches": [KEY_D], "bouton": JOY_BUTTON_X},
	"passer": {"nom": "Combat : passer", "touches": [KEY_P], "bouton": JOY_BUTTON_Y},
	# P-151 : passer de la rangée avant à la rangée arrière (ou l'inverse), coûte le tour.
	"changer_rangee": {"nom": "Combat : changer de rangée", "touches": [KEY_G], "bouton": JOY_BUTTON_INVALID},
	"equipe": {"nom": "Équipe", "touches": [KEY_I], "bouton": JOY_BUTTON_Y},
	"vitesse_combat": {"nom": "Combat : vitesse ×2", "touches": [KEY_V], "bouton": JOY_BUTTON_RIGHT_SHOULDER},
	"combat_auto": {"nom": "Combat : automatique", "touches": [KEY_O], "bouton": JOY_BUTTON_LEFT_SHOULDER},
	# P-14 : rejoue les ordres du tour précédent de toute l'équipe (confort, aucune aide en plus).
	"repeter_tour": {"nom": "Combat : répéter le tour", "touches": [KEY_R], "bouton": JOY_BUTTON_RIGHT_STICK},
	"carte": {"nom": "Agrandir la carte", "touches": [KEY_TAB], "bouton": JOY_BUTTON_BACK},
	"pause": {"nom": "Menu pause", "touches": [KEY_ESCAPE], "bouton": JOY_BUTTON_START},
	# Menu Équipe (SUIVI P-104) : avant, des touches fixes hors du menu des touches.
	"personnage_precedent": {"nom": "Équipe : personnage précédent", "touches": [KEY_Q], "bouton": JOY_BUTTON_INVALID},
	"personnage_suivant": {"nom": "Équipe : personnage suivant", "touches": [KEY_E], "bouton": JOY_BUTTON_INVALID},
	"voie_secondaire": {"nom": "Équipe : Voie secondaire (aussi le clic droit)", "touches": [KEY_S], "bouton": JOY_BUTTON_INVALID},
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
		var touches: Array = touches_de(nom, perso)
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


## Touches d'une action : la touche choisie par le joueur remplace la première touche par défaut ;
## les autres (flèches, Espace, Entrée) restent, sauf si une autre action en a fait sa touche.
static func touches_de(nom: String, perso: Dictionary) -> Array:
	var defaut: Array = ACTIONS[nom].touches
	if not perso.has(nom):
		return defaut.duplicate()
	var prises: Array = []
	for autre in perso:
		if autre != nom:
			prises.append(int(perso[autre]))
	var liste: Array = [int(perso[nom])]
	for t in defaut.slice(1):
		if not int(t) in liste and not int(t) in prises:
			liste.append(int(t))
	return liste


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
	# Un écran ouvert avant l'installation des touches (outil, test, menu ouvert seul) : on les installe
	# d'abord, sinon les aides affichaient des trous (« Échap ou  : fermer »).
	if not InputMap.has_action(nom) and ACTIONS.has(nom):
		installer()
	if not InputMap.has_action(nom):
		return ""
	for ev in InputMap.action_get_events(nom):
		if ev is InputEventKey:
			t.append(texte_touche(ev.physical_keycode))
	return ", ".join(t)


## Première touche d'une action, pour les aides à l'écran (« Z : avancer »).
static func touche(nom: String) -> String:
	return texte_touches(nom).get_slice(", ", 0)


## Change la touche principale d'une action (les touches de secours et la manette restent).
static func remapper(nom: String, touche: Key) -> void:
	var perso: Dictionary = Options.valeur("controles", {}).duplicate()
	perso[nom] = int(touche)
	Options.changer("controles", perso)
	installer(true)


static func reinitialiser() -> void:
	Options.changer("controles", {})
	installer(true)
