## Sena part en Héraut (SUIVI P-103, audit AU-12 du 01/12, choix de jonathan le 01/12) : sa flûte remplace
## l'arc. Son apparence de base porte la flûte (plus d'« Arc court »), comme l'équipement visible de sa Voie,
## et son étui à rouleaux ne se pose plus au même endroit que la flûte rangée ni que les autres armes à la hanche.
## Lancer : godot --headless --path . -s tests/test_sena_heraut.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde).
extends SceneTree

## Écart minimal (m) entre l'étui et une arme rangée sur le même os.
const ECART := 0.1
var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	var D = load("res://scripts/systeme/donnees.gd")
	D.assurer()
	P.reinitialiser()
	var Voies = load("res://scripts/systeme/voies.gd")
	var Pe = load("res://scripts/monde/personnages.gd")
	var depart: Dictionary = D.entree("voies", "heros", "sena")
	verifier("Sena part sur la Voie du Héraut", str(depart.get("voie", "")) == "heraut", str(depart.get("voie", "")))
	var arme := str(depart.get("equipement", {}).get("arme", ""))
	var fam := str(Voies.objet(arme).get("equipement", {}).get("famille", ""))
	verifier("Son arme de départ est un instrument", fam == "instrument", "%s : %s" % [arme, fam])
	var base: Array = D.valeur("apparences", "apparences", {}).get("sena", {}).get("accessoires", [])
	var gabarits: Dictionary = D.valeur("apparences", "equipement_visible", {})
	var noms_base := _noms(base.filter(func(x): return str(x.get("role", "")) == "arme"))
	var noms_voie := _noms(gabarits.get("arme_" + fam, []))
	verifier("Apparence de base : l'arme montrée est celle de sa Voie", noms_base == noms_voie, "%s / %s" % [noms_base, noms_voie])
	verifier("Plus d'« Arc court » dans l'apparence de Sena", not "Arc court" in _noms(base))
	var portes: Array = Pe.accessoires_equipes(base, "sena")
	var noms_portes := _noms(portes)
	verifier("En jeu, Sena tient la flûte et garde son étui", "Flûte" in noms_portes and "Étui à rouleaux" in noms_portes, str(noms_portes))
	var etui := {}
	for x in base:
		if str(x.get("nom", "")) == "Étui à rouleaux":
			etui = x
	verifier("L'étui à rouleaux existe", not etui.is_empty())
	var trop_pres: PackedStringArray = []
	for cle in gabarits:
		if not str(cle).begins_with("arme_") or not gabarits[cle] is Array:
			continue
		for x in gabarits[cle]:
			var place: Dictionary = x.get("repos", x)
			if str(place.get("os", "")) != str(etui.get("os", "-")):
				continue
			var d := _vec(place.get("position", [0, 0, 0])).distance_to(_vec(etui.get("position", [0, 0, 0])))
			if d < ECART:
				trop_pres.append("%s (%.2f m)" % [x.get("nom", "?"), d])
	verifier("Aucune arme rangée ne se pose sur l'étui (écart ≥ %.2f m)" % ECART, trop_pres.is_empty(), ", ".join(trop_pres))
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)


func _noms(liste: Array) -> PackedStringArray:
	var r: PackedStringArray = []
	for x in liste:
		r.append(str(x.get("nom", "")))
	return r


func _vec(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array and a.size() == 3 else Vector3.ZERO


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom + ("" if detail == "" else " (" + detail + ")"))
		print("ÉCHEC  ", nom, "" if detail == "" else " (" + detail + ")")
