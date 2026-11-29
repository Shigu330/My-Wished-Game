## Compétences réservées à un alignement : une face Bon ou Chaos, ou une Voie du Pacte,
## n'est utilisable que par un héros du bon alignement, quel que soit le chemin (Voie, compétence
## apprise en route, créature liée, Écho de légendaire).
## Lancer : godot --headless --path . -s tests/test_alignement_competences.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.
extends SceneTree

const JAUGES := {"bon": 60, "neutre": 0, "chaos": -60}

var D; var V; var P; var Cr; var Al
var ok := 0
var echecs: PackedStringArray = []
## face -> alignement ("bon" ou "chaos") ; face -> compétence de base.
var faces := {}
var bases := {}


func _initialize() -> void:
	D = load("res://scripts/systeme/donnees.gd")
	V = load("res://scripts/systeme/voies.gd")
	P = load("res://scripts/systeme/partie.gd")
	Cr = load("res://scripts/creatures/creature.gd")
	Al = load("res://scripts/systeme/alignement.gd")
	P.sans_sauvegarde = true
	load("res://scripts/combat/elements.gd").charger()
	D.assurer()
	var comps: Dictionary = D.table("competences", "competences")
	for k in comps:
		var f: Dictionary = comps[k].get("faces", {})
		for al in f:
			faces[str(f[al])] = str(al)
			bases[str(f[al])] = str(k)
	verifier("Des compétences à faces existent", faces.size() >= 20, str(faces.size()))
	_faces()
	_heros_appris()
	_voies_pacte()
	_creatures()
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


func _aligner(id: String, al: String) -> void:
	P.etat_heros(id).alignement = JAUGES[al]


## Faces d'un autre alignement que al dans une liste de compétences.
func _interdites(liste: Array, al: String) -> Array:
	return liste.filter(func(x): return faces.has(str(x)) and faces[str(x)] != al)


## Voies.face : la base et chacune de ses faces donnent la face de l'alignement du héros.
func _faces() -> void:
	var fautes: PackedStringArray = []
	for al in JAUGES:
		_aligner("kael", al)
		for f in faces:
			var b: String = bases[f]
			var attendu := str(D.entree("competences", "competences", b).get("faces", {}).get(al, b))
			for x in [b, f]:
				var obtenu: String = V.face(x, "kael")
				if obtenu != attendu:
					fautes.append("%s/%s→%s (attendu %s)" % [al, x, obtenu, attendu])
	verifier("Une face apprise directement suit l'alignement du héros", fautes.is_empty(), ", ".join(fautes))
	verifier("Alignement.face_de reconnaît les faces", Al.face_de("drain") == "chaos" and Al.face_de("soin_beni") == "bon")


## Compétences apprises en route : un héros Bon ne garde pas Drain, un héros Chaos pas Soin béni.
func _heros_appris() -> void:
	var e: Dictionary = P.etat_heros("kael")
	var avant: Array = e.get("competences_apprises", []).duplicate()
	e.competences_apprises = faces.keys()
	for al in JAUGES:
		_aligner("kael", al)
		var fiche: Dictionary = V.fiche("kael")
		var mauvaises := _interdites(fiche.get("competences_toutes", []), al)
		verifier("Héros %s : aucune face d'un autre alignement dans sa fiche" % al, mauvaises.is_empty(), str(mauvaises))
	e.competences_apprises = avant


## Voies du Pacte : en sommeil (ni compétences ni passifs ni bonus) hors de leur alignement.
func _voies_pacte() -> void:
	var e: Dictionary = V.etat("lys")
	var sauve := e.duplicate(true)
	var pactes := {}
	for k in V.voies():
		if V.voie(k).get("pacte", false):
			pactes[k] = str(V.voie(k).get("condition", {}).get("alignement", ""))
	verifier("3 Voies du Pacte, une par alignement", pactes.size() == 3 and pactes.values().has("bon") and pactes.values().has("neutre") and pactes.values().has("chaos"), str(pactes))
	e.niveau = 60
	for k in pactes:
		e.maitrise[k] = 99999.0
		e.voie = k
		e.voie_pacte = k
		var actives: Array = []
		var passifs: Array = []
		for r in V.voie(k).get("rangs", {}).values():
			actives.append_array(r.get("actives", []))
			if r.has("passif"):
				passifs.append(str(r.passif))
		for al in JAUGES:
			_aligner("lys", al)
			var fiche: Dictionary = V.fiche("lys")
			var toutes: Array = fiche.get("competences_toutes", [])
			var presentes := actives.filter(func(x): return V.face(str(x), "lys") in toutes)
			var passifs_actifs := passifs.filter(func(p): return Al.a_passif("lys", str(p)))
			if al == pactes[k]:
				verifier("%s, héros %s : compétences et passifs ouverts" % [k, al], presentes.size() == actives.size() and passifs_actifs.size() == passifs.size() and not V.en_sommeil("lys", k),
					"%s / %s" % [str(presentes), str(passifs_actifs)])
			else:
				verifier("%s, héros %s : Voie en sommeil" % [k, al], presentes.is_empty() and passifs_actifs.is_empty() and V.en_sommeil("lys", k),
					"%s / %s" % [str(presentes), str(passifs_actifs)])
		# Bonus propres à la Voie (Dévoreur : ATQ/MAG par tranche d'Emprise).
		if k == "devoreur":
			P.etat_heros("lys").emprise = 50.0
			for al in ["bon", "chaos"]:
				_aligner("lys", al)
				var b: Dictionary = Al.bonus("lys")
				var a_bonus: bool = b.mods.any(func(m): return str(m[2]).begins_with("Dévoreur"))
				verifier("Dévoreur, héros %s : bonus d'Emprise %s" % [al, "actif" if al == "chaos" else "coupé"], a_bonus == (al == "chaos"))
	for cle in sauve:
		e[cle] = sauve[cle]
	for cle in e.keys():
		if not sauve.has(cle):
			e.erase(cle)


## Créature liée : ses compétences à faces (et celles des Échos de la Vouivre) suivent son héros.
func _creatures() -> void:
	var c: Dictionary = Cr.nouvelle("renard_roux")
	c.competences = ["soin_feu", "bucher", "feu_de_foyer"] + faces.keys().filter(func(x): return x in ["drain", "soin_beni"])
	for al in JAUGES:
		_aligner("sena", al)
		var f: Dictionary = Cr.fiche_combat(c, "sena", "avant")
		var mauvaises := _interdites(f.competences, al)
		verifier("Créature d'un héros %s : aucune face d'un autre alignement" % al, mauvaises.is_empty(), str(mauvaises))
	# Aucune source de données n'enseigne une face directement (Échos, objets, quêtes…).
	var fautes: PackedStringArray = []
	var dir := DirAccess.open("res://donnees")
	for fn in dir.get_files():
		if not fn.ends_with(".json") or fn == "competences.json":
			continue
		var txt := FileAccess.get_file_as_string("res://donnees/" + fn)
		for x in faces:
			if txt.contains("\"competence\": \"%s\"" % x) or txt.contains("\"apprend\": \"%s\"" % x):
				fautes.append("%s : %s" % [fn, x])
	verifier("Aucune donnée n'apprend une face Bon ou Chaos directement", fautes.is_empty(), ", ".join(fautes))
	var vouivre: Dictionary = D.entree("legendaires", "legendaires", "vouivre")
	var echo4 := str(vouivre.get("echos", [])[3].get("competence", "")) if vouivre.get("echos", []).size() > 3 else ""
	verifier("Vouivre, Écho 4 : Glaise (à faces) et plus Sable mouvant", echo4 == "soin_terre", echo4)
