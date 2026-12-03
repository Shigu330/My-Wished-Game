extends SceneTree
## Textures des modèles Meshy en mémoire vidéo compressée (lot 5b, 03/12). Godot extrait les images des .glb Meshy
## (couleur _0, métal/rugosité _1, relief _2) et les importe d'abord sans perte, donc non compressées en mémoire
## vidéo : 3 images de 2048² par modèle, +2,3 Go de mémoire vidéo avec la nature et les petits objets du lot 5b.
## Cet outil réécrit leurs .import : compression « VRAM » (la carmap de relief en mode carte normale) et, par
## dossier, une taille maximale (donnees/meshy.json › textures › taille_max ; ex. 1024 pour la nature, semée dense).
## Les fichiers Meshy ne sont que sur le PC (assets/meshy/ ignoré par Git) : il faut lancer l'outil sur chaque copie
## (dont wt_export, avant l'export), après un premier import qui extrait les images, puis réimporter :
##   godot --headless --path . --import
##   godot --headless --path . -s res://tests/outils/textures_meshy.gd
##   godot --headless --path . --import
## Affiche « TEXTURES MESHY : N fichiers réglés, M déjà bons ». Ne touche ni à la sauvegarde ni aux options.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const RACINE := "res://assets/meshy"

var regles := 0
var bons := 0


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var reglages: Dictionary = Donnees.table("meshy", "textures")
	var tailles: Dictionary = reglages.get("taille_max", {})
	_parcourir(RACINE, tailles)
	print("TEXTURES MESHY : %d fichiers réglés, %d déjà bons" % [regles, bons])
	quit()


func _parcourir(dossier: String, tailles: Dictionary) -> void:
	for s in DirAccess.get_directories_at(dossier):
		_parcourir(dossier.path_join(s), tailles)
	var taille := int(tailles.get(dossier.trim_prefix(RACINE + "/").get_slice("/", 0), 0))
	for f in DirAccess.get_files_at(dossier):
		if f.ends_with(".png.import") or f.ends_with(".jpg.import"):
			_regler(dossier.path_join(f), taille)


## Une image extraite d'un .glb Meshy : <modèle>_<n>.<ext> ; n = 2 est la carte de relief (normalTexture).
func _regler(chemin: String, taille: int) -> void:
	var c := ConfigFile.new()
	if c.load(chemin) != OK or str(c.get_value("remap", "importer", "")) != "texture":
		return
	var base := chemin.get_file().trim_suffix(".import").get_basename()
	var relief := base.ends_with("_2")
	var voulu := {"compress/mode": 2, "compress/normal_map": 1 if relief else 0, "process/size_limit": taille,
		"mipmaps/generate": true}
	var change := false
	for k in voulu:
		if c.get_value("params", k, null) != voulu[k]:
			c.set_value("params", k, voulu[k])
			change = true
	if change:
		c.save(chemin)
		regles += 1
	else:
		bons += 1
