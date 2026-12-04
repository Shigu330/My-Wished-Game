## Cohérence des drapeaux (plan studio, temps 1b, étape é12 ; audit du 03/12, G-3) : les drapeaux de la partie
## (Partie.drapeaux) sont des textes écrits à la main dans le code et les données. Une faute de frappe bloque une
## quête sans bruit. Ce test lit tous les scripts (scripts/**/*.gd) et toutes les données (donnees/*.json) :
##   - tout drapeau lu (code, ou données : « drapeau » et {"type": "drapeau", "cle": …}) est écrit quelque part ;
##   - tout drapeau écrit est lu quelque part ;
##   - les drapeaux construits (« coffre_ » + id, « voix_%d »…) comptent par leur début.
## Les cas connus (« CONNUS » ci-dessous, chacun avec sa raison) sont tolérés et doivent disparaître de la liste
## quand ils sont réglés ; tout nouveau cas fait échouer le test.
## Lancer : godot --headless --path . -s tests/test_drapeaux.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne lit que des fichiers : ni sauvegarde ni options (Partie.sans_sauvegarde posé par principe).
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []

## Cas connus (04/12), notés au plan (SUIVI P-201).
const CONNUS := {
	"lu:arene_bordure_essai": "réglage d'essai du cercle de l'arène, posé à la main par la console (commande « drapeau »)",
	"ecrit:fin_demo": "fin de la démo atteinte : rien ne la relit encore (le succès « fin_demo » est à part)",
	"ecrit:titre_racines": "Cœur des Racines vaincu : rien ne le relit encore (le succès est à part)",
	"ecrit:forgerons_allies": "choix de la Fosse (« retourner ») sans suite dans le jeu pour l'instant",
	"ecrit:double_jeu": "choix de la Fosse (« champion ») sans suite dans le jeu pour l'instant",
}

const AFFECTATION := "\\s*(?:=(?!=)|\\+=|-=)"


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


## Lit le code : {ecrits, lus, prefixes_ecrits, prefixes_lus} (dictionnaires clé → fichier).
static func lire_code(textes: Dictionary) -> Dictionary:
	var r := {"ecrits": {}, "lus": {}, "prefixes_ecrits": {}, "prefixes_lus": {}}
	var motifs := {
		"ecrits": ["drapeaux\\[\\s*\"([^\"%]+)\"\\s*\\]" + AFFECTATION, "drapeaux\\.([a-z_0-9]+)" + AFFECTATION],
		"lus": ["drapeaux(?:\\.get|\\.has)\\(\\s*\"([^\"%]+)\"\\s*[,)]", "drapeaux\\[\\s*\"([^\"%]+)\"\\s*\\](?!" + AFFECTATION + ")",
			"drapeaux\\.([a-z_0-9]+)\\b(?!" + AFFECTATION + "|\\s*\\()"],
		"prefixes_ecrits": ["drapeaux\\[\\s*\"([a-z_0-9]*)(?:%[a-z])?\"\\s*[+%][^\\]]*\\]" + AFFECTATION, "var \\w+\\s*:?=\\s*\"([a-z_0-9]+_)\"\\s*\\+"],
		"prefixes_lus": ["drapeaux(?:\\.get\\(|\\.has\\(|\\[)\\s*\"([a-z_0-9]*)(?:%[a-z])?\"\\s*[+%]", "var \\w+\\s*:?=\\s*\"([a-z_0-9]+_)\"\\s*\\+"],
	}
	var regex := {}
	for sorte in motifs:
		regex[sorte] = (motifs[sorte] as Array).map(func(m): return RegEx.create_from_string(m))
	for f in textes:
		for ligne in str(textes[f]).split("\n"):
			if ligne.strip_edges().begins_with("#") or not ligne.contains("drapeaux") and not ligne.contains("var "):
				continue
			for sorte in regex:
				for re in regex[sorte]:
					for m in re.search_all(ligne):
						var cle: String = m.get_string(1)
						if cle in ["get", "has", "erase", "merge", "keys", "clear", "duplicate", "size", "is_empty"]:
							continue
						if cle != "":
							r[sorte][cle] = str(f).get_file()
	return r


## Drapeaux cités par les données : « drapeau »: "x" et {"type": "drapeau", "cle": "x"}.
static func lire_donnees(o, fichier: String, sortie: Dictionary) -> void:
	if o is Dictionary:
		if str(o.get("type", "")) == "drapeau" and o.get("cle") is String and o.cle != "":
			sortie[o.cle] = fichier
		for k in o:
			if k == "drapeau" and o[k] is String and o[k] != "":
				sortie[o[k]] = fichier
			lire_donnees(o[k], fichier, sortie)
	elif o is Array:
		for v in o:
			lire_donnees(v, fichier, sortie)


static func commence_par(cle: String, prefixes: Dictionary) -> bool:
	for p in prefixes:
		if cle.begins_with(str(p)):
			return true
	return false


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var textes := {}
	for f in scripts("res://scripts"):
		textes[f] = FileAccess.get_file_as_string(f)
	var code := lire_code(textes)
	var donnees := {}
	for f in DirAccess.get_files_at("res://donnees"):
		if f.ends_with(".json"):
			lire_donnees(JSON.parse_string(FileAccess.get_file_as_string("res://donnees/" + f)), f, donnees)
	print("   %d drapeaux écrits, %d lus dans le code, %d cités par les données, %d débuts construits." % [
		code.ecrits.size(), code.lus.size(), donnees.size(), code.prefixes_ecrits.size()])
	verifier("Le relevé trouve les drapeaux (plus de 50 écrits et lus, des données, des débuts)",
		code.ecrits.size() > 50 and code.lus.size() > 50 and donnees.size() > 5 and code.prefixes_ecrits.size() > 10)

	# Le relevé lui-même sur un exemple : il doit voir chaque forme.
	var essai := lire_code({"essai.gd": "\tPartie.drapeaux[\"a_ecrit\"] = true\n\tif Partie.drapeaux.get(\"b_lu\", false): pass\n" +
		"\tPartie.drapeaux[\"coffre_\" + id] = true\n\tx = Partie.drapeaux[\"c_lu\"]\n\tPartie.drapeaux.d_ecrit = 1\n# Partie.drapeaux[\"commentaire\"] = 1\n"})
	verifier("Le relevé voit chaque forme (écrit, lu, début construit) et saute les commentaires",
		essai.ecrits.has("a_ecrit") and essai.ecrits.has("d_ecrit") and essai.lus.has("b_lu") and essai.lus.has("c_lu")
		and essai.prefixes_ecrits.has("coffre_") and not essai.ecrits.has("commentaire") and not essai.lus.has("a_ecrit"), str(essai))

	var trouves := {}
	for cle in code.lus:
		if not code.ecrits.has(cle) and not commence_par(cle, code.prefixes_ecrits):
			trouves["lu:" + cle] = "lu (%s), jamais écrit" % code.lus[cle]
	for cle in donnees:
		if not code.ecrits.has(cle) and not commence_par(cle, code.prefixes_ecrits):
			trouves["lu:" + cle] = "cité par %s, jamais écrit" % donnees[cle]
	for cle in code.ecrits:
		if not code.lus.has(cle) and not donnees.has(cle) and not commence_par(cle, code.prefixes_lus):
			trouves["ecrit:" + cle] = "écrit (%s), jamais lu" % code.ecrits[cle]
	var nouveaux: Array = []
	for k in trouves:
		if not CONNUS.has(k):
			nouveaux.append("%s : %s" % [k, trouves[k]])
	verifier("Tout drapeau lu est écrit quelque part (hors cas connus)", not nouveaux.any(func(x): return x.begins_with("lu:")),
		" ; ".join(nouveaux))
	verifier("Tout drapeau écrit est lu quelque part (hors cas connus)", not nouveaux.any(func(x): return x.begins_with("ecrit:")),
		" ; ".join(nouveaux))
	var regles: PackedStringArray = []
	for k in CONNUS:
		if not trouves.has(k):
			regles.append(k)
	verifier("Aucun cas connu n'est déjà réglé (sinon l'enlever de CONNUS)", regles.is_empty(), ", ".join(regles))
	for k in CONNUS:
		print("   cas connu : %s : %s" % [k, CONNUS[k]])

	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
