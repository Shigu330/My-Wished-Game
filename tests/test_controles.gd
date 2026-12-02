## Touches par défaut et remappage (scripts/systeme/controles.gd).
## Les touches sont PHYSIQUES : « Avancer » est la touche en haut à gauche des lettres,
## Z sur un AZERTY, W sur un QWERTY. Le nom affiché suit la disposition (texte_touche).
## Lancer : godot --headless --path . -s tests/test_controles.gd
## N'écrit ni la sauvegarde ni options.json.
extends SceneTree

var C
var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	C = load("res://scripts/systeme/controles.gd")
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	_defauts()
	_remappage()
	_menu_equipe()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append("%s %s" % [nom, detail])
		print("ÉCHEC  ", nom, " ", detail)


## Les touches réglées par jonathan sont celles par défaut.
func _defauts() -> void:
	verifier("Avancer : touche physique W (Z en AZERTY), une seule", C.ACTIONS.haut.touches[0] == KEY_W and not KEY_Z in C.ACTIONS.haut.touches)
	verifier("Gauche : touche physique A (Q en AZERTY)", C.ACTIONS.gauche.touches[0] == KEY_A)
	verifier("Caméra gauche : touche physique Q (A en AZERTY)", C.ACTIONS.camera_gauche.touches == [KEY_Q])
	verifier("Caméra droite : touche physique E", C.ACTIONS.camera_droite.touches == [KEY_E])
	verifier("Interagir : F, puis Espace et Entrée", C.ACTIONS.interagir.touches == [KEY_F, KEY_SPACE, KEY_ENTER])
	# Pas deux actions d'exploration sur la même touche.
	var exploration := ["haut", "bas", "gauche", "droite", "camera_gauche", "camera_droite", "camera_haut", "camera_bas", "interagir", "marcher", "equipe", "carte", "pause"]
	var vues := {}
	var doublons: PackedStringArray = []
	for a in exploration:
		for t in C.ACTIONS[a].touches:
			if vues.has(t):
				doublons.append("%s/%s" % [vues[t], a])
			vues[t] = a
	verifier("Aucune touche partagée hors combat", doublons.is_empty(), ", ".join(doublons))
	# Installées en touches physiques, sans keycode logique (sinon AZERTY et QWERTY divergent).
	C.installer(true)
	var logiques: PackedStringArray = []
	for a in C.ACTIONS:
		for ev in InputMap.action_get_events(a):
			if ev is InputEventKey and (ev.keycode != KEY_NONE or ev.physical_keycode == KEY_NONE):
				logiques.append(a)
	verifier("Toutes les touches sont physiques", logiques.is_empty(), ", ".join(logiques))
	verifier("Avancer réagit à la touche physique W", InputMap.event_is_action(_touche(KEY_W), "haut"))


func _touche(physique: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = physique
	ev.pressed = true
	return ev


## Remapper garde les touches de secours (Espace, Entrée, flèches) sauf si une autre action les prend.
func _remappage() -> void:
	verifier("Interagir sur G : G, Espace, Entrée", C.touches_de("interagir", {"interagir": KEY_G}) == [KEY_G, KEY_SPACE, KEY_ENTER])
	verifier("Avancer sur T : T et ↑", C.touches_de("haut", {"haut": KEY_T}) == [KEY_T, KEY_UP])
	verifier("Une touche de secours prise ailleurs est retirée", C.touches_de("interagir", {"interagir": KEY_G, "pause": KEY_SPACE}) == [KEY_G, KEY_ENTER])
	# Les anciens réglages de jonathan (avant que ces touches deviennent celles par défaut).
	var jonathan := {"camera_droite": 69, "camera_gauche": 81, "interagir": 70}
	verifier("Ses réglages donnent les touches par défaut", C.touches_de("interagir", jonathan) == C.ACTIONS.interagir.touches
		and C.touches_de("camera_droite", jonathan) == [KEY_E] and C.touches_de("camera_gauche", jonathan) == [KEY_Q])


## Menu Équipe (SUIVI P-104) : personnage précédent / suivant et Voie secondaire sont des actions remappables.
func _menu_equipe() -> void:
	verifier("Personnage précédent : Q par défaut", C.ACTIONS.has("personnage_precedent") and C.ACTIONS.personnage_precedent.touches == [KEY_Q])
	verifier("Personnage suivant : E par défaut", C.ACTIONS.has("personnage_suivant") and C.ACTIONS.personnage_suivant.touches == [KEY_E])
	verifier("Voie secondaire : S par défaut", C.ACTIONS.has("voie_secondaire") and C.ACTIONS.voie_secondaire.touches == [KEY_S])
	C.installer(true)
	verifier("La touche physique E déclenche « personnage suivant »", InputMap.event_is_action(_touche(KEY_E), "personnage_suivant"))
	verifier("Remappable : personnage suivant sur R", C.touches_de("personnage_suivant", {"personnage_suivant": KEY_R}) == [KEY_R])
	# Dans le menu, pas deux actions du menu sur la même touche.
	var menu := ["personnage_precedent", "personnage_suivant", "voie_secondaire", "equipe", "carte", "pause"]
	var vues := {}
	var doublons: PackedStringArray = []
	for a in menu:
		for t in C.ACTIONS[a].touches:
			if vues.has(t):
				doublons.append("%s/%s" % [vues[t], a])
			vues[t] = a
	verifier("Aucune touche partagée dans le menu Équipe", doublons.is_empty(), ", ".join(doublons))
	var src: String = load("res://scripts/menu/menu_equipe.gd").source_complete()  # toutes les couches (découpage P-47)
	verifier("Le menu Équipe ne lit plus Q, E ni S en dur",
		not src.contains("physical_keycode in [KEY_Q, KEY_E]") and not src.contains("physical_keycode == KEY_S")
		and not src.contains("keyboard_get_label_from_physical(KEY_Q)"))
