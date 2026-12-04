extends SceneTree
## Outil M-2 (plan studio é5 ; audit du 03/12, M-2 ; SUIVI P-224) : relève, étage par étage, les modèles du
## catalogue que le décor demande (la tour de l'étage puis chacun de ses tronçons, bâtis d'un coup), et les
## écrit dans donnees/modeles_etages.json (hors bêtes et modèles de combat, gardés partout). L'étage ne préchauffe ensuite que son décor, plus les modèles qui
## ne sont le décor d'aucun étage (bêtes, monstres, objets : un combat peut en montrer n'importe lequel).
## Lancer : godot --headless --path . -s tests/outil_modeles_etages.gd             (affiche les listes)
##          godot --headless --path . -s tests/outil_modeles_etages.gd -- --ecrire  (réécrit le fichier)
##          … -- --etage etage_2                                               (un seul étage)
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, Options.sans_ecriture).

const FICHIER := "res://donnees/modeles_etages.json"

## Les modèles demandés par le décor de chaque étage : {etage_1: [noms triés], …}. Sert aussi au test
## tests/test_modeles_etages.gd (liste à jour).
static func relever(arbre: SceneTree, ids: Array) -> Dictionary:
	var Modeles = load("res://scripts/monde/modeles.gd")
	var r := {}
	for id in ids:
		Modeles._demandes.clear()
		var source := GDScript.new()
		# L'étage sans son _ready (ni héros, ni caméra, ni préchauffage) : sa tour et ses tronçons seulement.
		source.source_code = "extends \"res://scripts/monde/etage.gd\"\nfunc _ready() -> void:\n\t_troncons = Etages.troncons(id_etage)\n\t_creer_tour()\n"
		source.reload()
		var et: Node3D = source.new()
		et.id_etage = str(id)
		arbre.root.add_child(et)
		await arbre.process_frame
		for t in et._troncons:
			et._charger_maintenant(str(t.id))
			await arbre.process_frame
		# Seuls comptent les noms du catalogue (modeles.json) qui ne peuvent pas paraître en combat : les autres sont
		# préchauffés et gardés partout de toute façon. Sur le PC, les soldats Meshy demandent leur propre nom
		# (eclaireur_imperial…), qui n'est pas un modèle du catalogue : le relevé est ainsi le même partout.
		var catalogue: Dictionary = load("res://scripts/systeme/donnees.gd").table("modeles", "modeles")
		var combat: Dictionary = Modeles.noms_combat()
		var noms: Array = Modeles._demandes.keys().map(func(n): return str(n)).filter(func(n): return catalogue.has(n) and not combat.has(n))
		noms.sort()
		r[str(id)] = noms
		et.queue_free()
		await arbre.process_frame
	return r


func _initialize() -> void:
	var O = load("res://scripts/systeme/options.gd")
	O.sans_ecriture = true
	O._lu = true
	O._valeurs = O.DEFAUTS.duplicate(true)
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	P.equipe = ["kael"]
	P.sans_rencontres = true
	_derouler.call_deferred()


func _derouler() -> void:
	var args := OS.get_cmdline_user_args()
	var ids: Array = load("res://scripts/systeme/donnees.gd").table("etages", "etages").keys()
	var i := args.find("--etage")
	if i >= 0 and i + 1 < args.size():
		ids = [args[i + 1]]
	var listes := await relever(self, ids)
	for id in listes:
		print("%s : %d modèles  %s" % [id, listes[id].size(), ", ".join(listes[id])])
	if "--ecrire" in args:
		var tout := {"_info": "Modèles du décor de chaque étage (tour et tronçons), relevés par tests/outil_modeles_etages.gd -- --ecrire. L'étage ne préchauffe que les siens et ceux qui ne sont le décor d'aucun étage (bêtes, monstres, objets) ; le décor des autres étages est retiré du cache. Un modèle oublié ici se charge quand même à la demande (SUIVI P-224).", "etages": listes}
		var f := FileAccess.open(ProjectSettings.globalize_path(FICHIER), FileAccess.WRITE)
		f.store_string(JSON.stringify(tout, "\t") + "\n")
		f.close()
		print("Écrit : ", FICHIER)
	quit(0)
