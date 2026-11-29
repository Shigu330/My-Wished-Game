extends RefCounted
## Options du joueur (graphismes, audio, contrôles, langue), gardées dans user://options.json.
## Valables pour tous les emplacements de sauvegarde.

const FICHIER := "user://options.json"
const DEFAUTS := {
	"volume_general": 80,
	"volume_musique": 70,
	"volume_effets": 80,
	"volume_ambiance": 70,
	"volume_interface": 70,
	"volume_creatures": 80,
	"plein_ecran": false,
	"resolution": "1280x720",
	"ombres": 2,  # 0 = aucune, 1 = douces (légères), 2 = nettes
	"images_max": 60,  # 0 = sans limite
	"sensibilite_camera": 100,
	"animations_reduites": false,
	"tremblements_reduits": false,
	"symboles_elements": true,
	"vsync": true,
	"echelle_3d": 0,  # 0 = automatique (selon l'appareil, voir plateforme.json)
	"taille_texte": 100,
	"hud": "complet",  # interface en exploration : complet, epure, aucun
	"langue": "fr",
	"controles": {},
}
## Langues prévues : seul le français est écrit pour l'instant.
const LANGUES := {"fr": "Français", "en": "English (partiel)"}
const RESOLUTIONS := ["1280x720", "1600x900", "1920x1080", "2560x1440"]
## Taille de la carte des ombres selon le réglage « ombres ».
const TAILLE_OMBRES := {1: 2048, 2: 4096}

static var _valeurs := {}
static var _lu := false


static func _lire() -> void:
	if _lu:
		return
	_lu = true
	_valeurs = DEFAUTS.duplicate(true)
	if FileAccess.file_exists(FICHIER):
		var d = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
		if d is Dictionary:
			for k in d:
				_valeurs[k] = d[k]


static func valeur(cle: String, defaut = null):
	_lire()
	return _valeurs.get(cle, DEFAUTS.get(cle, defaut))


static func changer(cle: String, v) -> void:
	_lire()
	_valeurs[cle] = v
	var f := FileAccess.open(FICHIER, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_valeurs, "\t"))


static func _bus(nom: String) -> int:
	var i := AudioServer.get_bus_index(nom)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, nom)
		AudioServer.set_bus_send(i, "Master")
	return i


static func _volume(bus: String, pourcent: float) -> void:
	var i := _bus(bus)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(0.0001, pourcent / 100.0)))
	AudioServer.set_bus_mute(i, pourcent <= 0.0)


## Applique tout (au lancement et après chaque changement dans le menu).
static func appliquer(fenetre: Window) -> void:
	_volume("Master", float(valeur("volume_general")))
	_volume("Musique", float(valeur("volume_musique")))
	_volume("Effets", float(valeur("volume_effets")))
	_volume("Ambiance", float(valeur("volume_ambiance")))
	_volume("Interface", float(valeur("volume_interface")))
	_volume("Creatures", float(valeur("volume_creatures")))
	Engine.max_fps = int(valeur("images_max"))
	var ombres := int(valeur("ombres"))
	if ombres > 0:
		RenderingServer.directional_shadow_atlas_set_size(int(TAILLE_OMBRES.get(ombres, 4096)), true)
	_suivre_lumieres(fenetre)
	for l in fenetre.find_children("*", "Light3D", true, false):
		_regler_lumiere(l)
	if DisplayServer.get_name() != "headless":
		var plein := bool(valeur("plein_ecran"))
		var mode_voulu := DisplayServer.WINDOW_MODE_FULLSCREEN if plein else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode_voulu:
			DisplayServer.window_set_mode(mode_voulu)
		if not plein:
			var r := str(valeur("resolution")).split("x")
			if r.size() == 2:
				var ecran := DisplayServer.screen_get_usable_rect()
				var taille := Vector2i(mini(int(r[0]), ecran.size.x), mini(int(r[1]), ecran.size.y))
				if DisplayServer.window_get_size() != taille:
					DisplayServer.window_set_size(taille)
					DisplayServer.window_set_position(ecran.position + (ecran.size - taille) / 2)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if valeur("vsync") else DisplayServer.VSYNC_DISABLED)
	if float(valeur("echelle_3d")) > 0.0:
		fenetre.scaling_3d_scale = clampf(float(valeur("echelle_3d")) / 100.0, 0.5, 1.0)
	fenetre.content_scale_factor = clampf(float(valeur("taille_texte")) / 100.0, 1.0, 1.3)
	TranslationServer.set_locale(str(valeur("langue")))
	load("res://scripts/systeme/donnees.gd").activer_langue(str(valeur("langue")))


static var _suivi := false


## Chaque lumière ajoutée plus tard (zones, combats) suit le réglage des ombres.
static func _suivre_lumieres(fenetre: Window) -> void:
	if _suivi or fenetre.get_tree() == null:
		return
	_suivi = true
	fenetre.get_tree().node_added.connect(func(n: Node):
		if n is Light3D:
			_regler_lumiere.call_deferred(n))


## Ombres coupées (réglage 0) ou douces (1) : la lumière garde ses ombres prévues sinon.
static func _regler_lumiere(l) -> void:
	if not is_instance_valid(l) or not l is Light3D:
		return
	var ombres := int(valeur("ombres"))
	if ombres == 0:
		if l.shadow_enabled:
			l.set_meta("ombre_prevue", true)
		l.shadow_enabled = false
	elif l.get_meta("ombre_prevue", false):
		l.shadow_enabled = true
	if l is DirectionalLight3D and ombres == 1 and l.shadow_enabled:
		l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS


## Multiplicateur de la caméra (rotation au stick droit / aux touches).
static func sensibilite() -> float:
	return clampf(float(valeur("sensibilite_camera")) / 100.0, 0.25, 3.0)
