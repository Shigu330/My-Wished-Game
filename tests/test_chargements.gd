## Chargements de scripts à l'exécution (plan studio é16 ; audit du 03/12, G-4 ; SUIVI P-223, lot G-4) :
##   - aucune fonction appelée à chaque image (_process, _physics_process, _draw) ne charge un script ;
##   - partie.gd et etage.gd ne gardent que les chargements à l'exécution qui évitent une boucle,
##     chacun avec sa raison écrite juste au-dessus ;
##   - les scripts qui préchargent maintenant leurs voisins se chargent sans erreur.
## Lancer : godot --headless --path . -s tests/test_chargements.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne lit que les sources ; pose Partie.sans_sauvegarde comme tous les tests (n'écrit ni la sauvegarde ni options.json).
extends SceneTree

const PAR_IMAGE := ["_process", "_physics_process", "_draw"]

var ok := 0
var echecs: PackedStringArray = []


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


static func scripts(dossier: String) -> PackedStringArray:
	var l: PackedStringArray = []
	for f in DirAccess.get_files_at(dossier):
		if f.ends_with(".gd"):
			l.append(dossier.path_join(f))
	for d in DirAccess.get_directories_at(dossier):
		l.append_array(scripts(dossier.path_join(d)))
	return l


## Les lignes qui chargent un script à l'exécution (pas un preload, pas une constante).
static func chargements(lignes: PackedStringArray) -> Array:
	var re := RegEx.create_from_string("(?<![a-z_])load\\(\"res://")
	var r := []
	for i in lignes.size():
		var l := lignes[i]
		if re.search(l) != null and not l.contains("preload(") and not l.strip_edges().begins_with("const "):
			r.append(i)
	return r


static func fonction_de(lignes: PackedStringArray, i: int) -> String:
	var re := RegEx.create_from_string("^(static )?func (\\w+)")
	for k in range(i, -1, -1):
		var m := re.search(lignes[k])
		if m != null:
			return m.get_string(2)
	return ""


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	# 1. Rien n'est chargé à chaque image.
	var par_image: PackedStringArray = []
	for f in scripts("res://scripts"):
		var lignes := FileAccess.get_file_as_string(f).split("\n")
		for i in chargements(lignes):
			if fonction_de(lignes, i) in PAR_IMAGE:
				par_image.append("%s:%d" % [f.get_file(), i + 1])
	verifier("Aucune fonction appelée à chaque image ne charge un script", par_image.is_empty(), str(par_image))

	# 2. partie.gd et etage.gd : seuls restent les chargements qui évitent une boucle, avec leur raison.
	for f in ["res://scripts/systeme/partie.gd", "res://scripts/monde/etage.gd"]:
		var lignes := FileAccess.get_file_as_string(f).split("\n")
		var sans_raison: PackedStringArray = []
		for i in chargements(lignes):
			if i == 0 or not lignes[i - 1].contains("boucle"):
				sans_raison.append("%d: %s" % [i + 1, lignes[i].strip_edges()])
		verifier("%s : chaque chargement à l'exécution qui reste dit pourquoi (boucle)" % f.get_file(), sans_raison.is_empty(), str(sans_raison))
	var partie := FileAccess.get_file_as_string("res://scripts/systeme/partie.gd")
	var lp := partie.split("\n")
	var restants := chargements(lp).map(func(i): return lp[i])
	verifier("partie.gd précharge les créatures et lit les lieux par sa constante Etages",
		partie.contains("const Creature := preload(\"res://scripts/creatures/creature.gd\")")
		and not restants.any(func(l): return l.contains("creature.gd") or l.contains("etages.gd")), str(restants))
	# Les deux boucles annoncées existent bien : precedemment.gd et butin.gd préchargent partie.gd.
	verifier("Les deux chargements gardés dans partie.gd évitent vraiment une boucle (precedemment.gd et butin.gd préchargent partie.gd)",
		FileAccess.get_file_as_string("res://scripts/interface/precedemment.gd").contains("preload(\"res://scripts/systeme/partie.gd\")")
		and FileAccess.get_file_as_string("res://scripts/systeme/butin.gd").contains("preload(\"res://scripts/systeme/partie.gd\")"))

	# 3. Les scripts touchés se chargent sans erreur.
	var casses: PackedStringArray = []
	for f in ["res://scripts/systeme/partie.gd", "res://scripts/monde/etage.gd", "res://scripts/interface/hud.gd", "res://scripts/interface/minimap.gd"]:
		var s = load(f)
		if s == null or not (s as Script).can_instantiate():
			casses.append(f.get_file())
	verifier("partie.gd, etage.gd, hud.gd et minimap.gd se chargent sans erreur", casses.is_empty(), str(casses))

	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
