extends RefCounted
## Options du joueur (graphismes, audio, contrôles, langue), gardées dans user://options.json.
## Valables pour tous les emplacements de sauvegarde.

const FICHIER := "user://options.json"
const DEFAUTS := {
	"volume_general": 80,
	"volume_musique": 70,
	"volume_effets": 80,
	"plein_ecran": false,
	"vsync": true,
	"echelle_3d": 0,  # 0 = automatique (selon l'appareil, voir plateforme.json)
	"taille_texte": 100,
	"langue": "fr",
	"controles": {},
}
## Langues prévues : seul le français est écrit pour l'instant.
const LANGUES := {"fr": "Français", "en": "English (plus tard)"}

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
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if valeur("plein_ecran") else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if valeur("vsync") else DisplayServer.VSYNC_DISABLED)
	if float(valeur("echelle_3d")) > 0.0:
		fenetre.scaling_3d_scale = clampf(float(valeur("echelle_3d")) / 100.0, 0.5, 1.0)
	fenetre.content_scale_factor = clampf(float(valeur("taille_texte")) / 100.0, 1.0, 1.3)
	TranslationServer.set_locale(str(valeur("langue")))
