## Inventaire de l'expérience (outil d'équilibrage, SUIVI P-88) : charge chaque étage dans le vrai jeu,
## passe par tous ses tronçons et liste chaque ennemi posé sur la carte (patrouilles, élites, faune,
## bêtes rares, chasses, rôdeurs…) avec son groupe, son expérience, ses niveaux et s'il revient.
## Lancer : godot --headless --path . -s tests/inventaire_xp.gd -- <fichier de sortie .json> [etage_1,etage_2]
## Ne touche ni à la sauvegarde ni aux options (sans_sauvegarde, sans_rencontres).
extends SceneTree
var n := 0
var P
var sortie := "user://inventaire_xp.json"
var etages: Array = []
var i_etage := 0
var i_tr := 0
var t := 0
var troncons: Array = []
var vus := {}
var res := {}


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0]
	etages = (args[1].split(",") if args.size() > 1 else PackedStringArray(["etage_1", "etage_2", "etage_3", "etage_4", "etage_5", "etage_6", "etage_7"]))
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["kael"]
	P.drapeaux["pacte_fait"] = true


func _relever(noeud: Node, etage: String) -> void:
	if noeud.has_meta("id_ennemi"):
		var id := str(noeud.get_meta("id_ennemi"))
		var g := str(noeud.get_meta("groupe", ""))
		if g == "" and noeud.get("groupe") != null:
			g = str(noeud.get("groupe"))
		if not vus.has(id):
			var D = load("res://scripts/systeme/donnees.gd")
			var info: Dictionary = D.entree("groupes", "groupes", g)
			vus[id] = true
			res[etage].append({"id": id, "groupe": g, "troncon": str(troncons[i_tr].id) if i_tr < troncons.size() else "",
				"xp": int(info.get("xp", 40)), "menace": str(info.get("menace", "")), "max": int(info.get("max", 0)),
				"ennemis": info.get("ennemis", []), "revient": P.revient(id, g)})
	for c in noeud.get_children():
		_relever(c, etage)


func _process(_d):
	n += 1
	if i_etage >= etages.size():
		var f := FileAccess.open(sortie, FileAccess.WRITE)
		f.store_string(JSON.stringify(res, "\t"))
		f.close()
		print("INVENTAIRE OK : ", sortie)
		quit()
		return false
	var etage: String = etages[i_etage]
	if not res.has(etage):
		res[etage] = []
		P.drapeaux["vu_" + etage] = true
		troncons = load("res://scripts/monde/etages.gd").troncons(etage)
		i_tr = 0
		t = 0
		P.aller(self, "res://scenes/etages/%s.tscn" % etage, "")
		return false
	var sc = current_scene
	if sc == null or sc.get("heros") == null or str(sc.get("id_etage")) != etage:
		return false
	t += 1
	if i_tr >= troncons.size():
		_relever(sc, etage)
		print("%s : %d ennemis" % [etage, res[etage].size()])
		i_etage += 1
		return false
	if t == 1:
		sc.heros.global_position = troncons[i_tr].origine + Vector3(0, 0.5, 0)
	elif t >= 120:
		_relever(sc, etage)
		i_tr += 1
		t = 0
	return false
