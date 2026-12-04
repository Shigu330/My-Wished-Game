## Clés admises dans l'état des héros (plan studio é16 ; audit du 03/12, P-1 ; SUIVI P-223, lot P-1) :
##   - toute clé de l'état d'un héros lue ou écrite dans scripts/ est dans Partie.CLES_HEROS ;
##   - une partie qui passe par les règles qui écrivent cet état (Voie, niveau, équipement, besace,
##     améliorations, renfort, nom, apparence, Emprise, marques, serments) n'y laisse aucune autre clé.
## Lancer : godot --headless --path . -s tests/test_etat_cles.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde).
extends SceneTree

const Partie := preload("res://scripts/systeme/partie.gd")
const Voies := preload("res://scripts/systeme/voies.gd")
const Alignement := preload("res://scripts/systeme/alignement.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")

## Méthodes de Dictionary : jamais des clés.
const METHODES := ["get", "has", "erase", "keys", "values", "duplicate", "merge", "size", "clear", "is_empty", "has_all", "find_key"]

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


## Clés lues ou écrites sur l'état d'un héros : directement (etat_heros(id).cle, ["cle"], .get("cle"))
## ou par une variable qui reçoit cet état dans la même fonction (var e := Partie.etat_heros(id)).
static func cles_du_code() -> Dictionary:
	var direct := RegEx.create_from_string("(?:etat_heros|(?<![\\w])etat|Voies\\.etat|V\\.etat)\\([^()]*\\)(?:\\.(?:get|has|erase)\\(\"([a-z_]+)\"|\\.([a-z_]+)\\b|\\[\"([a-z_]+)\"\\])")
	var affecte := RegEx.create_from_string("var (\\w+)(?:\\s*:\\s*Dictionary)?\\s*:?=\\s*(?:[\\w.]+\\.)?(?:etat_heros|etat)\\([^()]*\\)\\s*$")
	var r := {}
	for f in scripts("res://scripts"):
		# artisanat.gd a sa propre fonction etat() (l'état d'une pièce), qui n'est pas celui d'un héros.
		if f.get_file() in ["artisanat.gd"]:
			continue
		var src := FileAccess.get_file_as_string(f)
		for m in direct.search_all(src):
			var k := m.get_string(1) + m.get_string(2) + m.get_string(3)
			if not k in METHODES:
				r[k] = f.get_file()
		var lignes := src.split("\n")
		for i in lignes.size():
			var m := affecte.search(lignes[i].strip_edges())
			if m == null:
				continue
			# La variable vaut l'état du héros jusqu'à la fin de sa fonction ou jusqu'à ce qu'elle soit réutilisée.
			var v := m.get_string(1)
			var acces := RegEx.create_from_string("\\b%s(?:\\.(?:get|has|erase)\\(\"([a-z_]+)\"|\\.([a-z_]+)\\b|\\[\"([a-z_]+)\"\\])" % v)
			var reutilise := RegEx.create_from_string("(for %s in|var %s\\b|func\\(%s\\b)" % [v, v, v])
			for j in range(i + 1, lignes.size()):
				var l := lignes[j]
				if l.begins_with("func ") or l.begins_with("static func ") or reutilise.search(l) != null:
					break
				for a in acces.search_all(l):
					var k := a.get_string(1) + a.get_string(2) + a.get_string(3)
					if not k in METHODES:
						r[k] = f.get_file()
	return r


func _initialize() -> void:
	Partie.sans_sauvegarde = true
	# 1. Le code ne lit ni n'écrit aucune clé hors de la liste.
	var trouvees := cles_du_code()
	var inconnues: PackedStringArray = []
	for k in trouvees:
		if not k in Partie.CLES_HEROS:
			inconnues.append("%s (%s)" % [k, trouvees[k]])
	verifier("Toute clé de l'état d'un héros lue ou écrite dans le code est admise (Partie.CLES_HEROS)", inconnues.is_empty(), str(inconnues))
	verifier("Le relevé du code trouve bien les clés courantes (voie, niveau, equipement, besace, creature, marques)",
		["voie", "niveau", "equipement", "besace", "creature", "marques"].all(func(k): return trouvees.has(k)), str(trouvees.keys()))
	var doublons := Partie.CLES_HEROS.filter(func(k): return Partie.CLES_HEROS.count(k) > 1)
	verifier("La liste des clés admises n'a pas de doublon", doublons.is_empty(), str(doublons))

	# 2. Une partie qui passe par les règles qui écrivent l'état n'y laisse que des clés admises.
	Partie.reinitialiser()
	var ids: Array = Donnees.table("voies", "heros").keys()
	for id in ids:
		id = str(id)
		Voies.etat(id)
		Voies.gagner_xp(id, 5000)
		Voies.basculer_besace(id, "baume")
		for st in ["attaque", "pv_max"]:
			Voies.ameliorer(id, st)
		Partie.renforcer(id, {"attaque": 2})
		Partie.renommer_heros(id, "Essai")
		Alignement.ajouter_emprise(id, 10.0)
		var libres := Alignement.serments_libres(id)
		if not libres.is_empty():
			Alignement.preter_serment(id, str(libres[0]))
		var e := Voies.etat(id)
		for em in Voies.EMPLACEMENTS:
			if e.equipement.has(em):
				var o := str(e.equipement[em])
				Voies.equiper(id, em, "")
				Voies.equiper(id, em, o)
	var en_trop: PackedStringArray = []
	for id in Partie.heros:
		for k in Partie.heros[id]:
			if not str(k) in Partie.CLES_HEROS:
				en_trop.append("%s.%s" % [id, k])
	verifier("Après Voie, niveaux, équipement, besace, améliorations, renfort, nom, Emprise et serments : aucune clé non admise",
		en_trop.is_empty() and Partie.heros.size() >= 4, str(en_trop))
	Partie.reinitialiser()

	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
