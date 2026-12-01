extends SceneTree
## Marques de quête au-dessus des PNJ (SUIVI P-78) : « ! » quand un donneur a un service à demander,
## « ? » gris quand il attend encore, « ? » doré quand on a ce qu'il attend, « … » quand il a un mot sur
## l'étape en cours du fil principal ; rien quand c'est fini, avant la quête qui doit venir d'abord, ou
## quand un choix l'a fait taire. Dans la scène : la marque suit l'état sans recharger la zone.
## Lancer : godot --headless --path . -s tests/test_marques_quete.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const Donnees := preload("res://scripts/systeme/donnees.gd")

var echecs: PackedStringArray = []
var nb := 0
var P
var Q
var n := 0
var _zone: Node3D
var _t := 0.0
var _etape := 0


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	Donnees.assurer()
	Q = load("res://scripts/systeme/quetes.gd")
	P.equipe = ["aren"]
	_vierge()
	_donnees()
	_etats()
	_vierge()
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "souchebrune"
	_zone = load("res://scenes/zones/souchebrune.tscn").instantiate()
	root.add_child(_zone)


func _vierge() -> void:
	P.drapeaux = {"pacte_fait": true}
	P.inventaire = {}
	P.bestiaire = {}


func _donnees() -> void:
	var manque: Array = ["prendre", "en_cours", "rendre", "fil"].filter(func(m): return str(Q.style_marque(m).get("signe", "")) == "")
	verifier("Chaque marque a son signe et sa couleur en données", manque.is_empty(), str(manque))
	var suites: Array = []
	for id in Donnees.table("quetes", "quetes"):
		var q: Dictionary = Q.quete(str(id))
		if q.has("suite_de") and Q.quete(str(q.suite_de)).is_empty():
			suites.append(id)
	verifier("Chaque « suite_de » nomme une quête qui existe", suites.is_empty(), str(suites))


func _etats() -> void:
	verifier("Pernelle a un service à demander : « prendre »", Q.marque("Pernelle, marchande") == "prendre")
	verifier("Un PNJ sans quête ni indice : rien", Q.marque("Personne, passant") == "" and Q.marque("") == "")
	P.drapeaux["quete_baies_pernelle"] = "en_cours"
	verifier("Quête prise, baies pas encore là : « en_cours »", Q.marque("Pernelle, marchande") == "en_cours")
	P.inventaire["baie_sureau"] = 3
	verifier("Les baies au sac : « rendre »", Q.marque("Pernelle, marchande") == "rendre")
	P.drapeaux["quete_baies_pernelle"] = "finie"
	verifier("Quête finie : plus de marque", Q.marque("Pernelle, marchande") == "")
	# Deux quêtes chez Maëlle : la seconde attend la première.
	verifier("Maëlle : la fleur d'abord (« prendre »)", Q.marque("Maëlle, cueilleuse") == "prendre")
	P.drapeaux["quete_fleur_maelle"] = "en_cours"
	verifier("La fleur en cours : la fièvre ne se propose pas encore (« en_cours »)", Q.marque("Maëlle, cueilleuse") == "en_cours")
	P.drapeaux["quete_fleur_maelle"] = "finie"
	verifier("La fleur rendue : la fièvre se propose (« prendre »)", Q.marque("Maëlle, cueilleuse") == "prendre")
	# Une quête confiée par quelqu'un d'autre ne se prend pas chez son destinataire.
	P.drapeaux["quete_eclat_bastien"] = "finie"
	verifier("La lettre d'Odile ne se prend pas chez Bastien", Q.marque("Bastien, marchand ambulant") == "")
	P.drapeaux["quete_lettre_odile"] = "en_cours"
	P.inventaire["lettre_odile"] = 1
	verifier("La lettre en main : Bastien attend ce qu'on a (« rendre »)", Q.marque("Bastien, marchand ambulant") == "rendre")
	# Un choix fait taire le donneur.
	verifier("Hesk a un service à demander", Q.marque("Hesk, ingénieure des pompes") == "prendre")
	P.drapeaux["dilemme_orage"] = "surcharger"
	verifier("Après le choix des pompes, Hesk se tait : pas de marque", Q.marque("Hesk, ingénieure des pompes") == "")
	P.drapeaux["dilemme_vents"] = "pomper"
	verifier("Aïla bannit le héros : pas de marque", Q.marque("Aïla, dernière Veilleuse") == "")
	# Le fil principal : « … » chez Mère Hulotte pendant l'étape du compagnon.
	verifier("Mère Hulotte a un mot sur le fil principal (« fil »)", Q.marque("Mère Hulotte, l'ancienne") == "fil")
	P.bestiaire = {"cerf": {"captures": 1}}
	load("res://scripts/systeme/principale.gd").avancer()
	verifier("Étape suivante : Mère Hulotte n'a plus de marque", Q.marque("Mère Hulotte, l'ancienne") == "")
	# Une vraie quête passe avant le mot du fil principal.
	P.drapeaux["quete_baies_pernelle"] = ""
	P.inventaire.erase("baie_sureau")
	verifier("Pernelle : sa quête passe avant le fil principal", Q.marque("Pernelle, marchande") == "prendre")


func _pnj(debut: String):
	for x in _zone.find_children("*", "Node3D", true, false):
		if str(x.get("nom")).begins_with(debut) and x.has_method("actualiser_marque"):
			return x
	return null


func _process(d: float) -> bool:
	n += 1
	_t += d
	if n == 10:
		var p = _pnj("Pernelle")
		verifier("Pernelle est dans le hameau", p != null)
		if p == null:
			quit(1)
			return true
		verifier("Au-dessus de Pernelle : « ! » doré", p._marque != null and p._marque.visible and p._marque.text == "!", str(p._marque.text) if p._marque else "pas de marque")
		verifier("La marque est au-dessus du nom", p._marque.position.y > float(p.hauteur_nom))
		var lit = _pnj("Lit de paille")
		verifier("Un lieu (lit) n'a pas de marque", lit == null or lit._marque == null)
		# La quête prise : la marque change toute seule (au plus une demi-seconde).
		P.drapeaux["quete_baies_pernelle"] = "en_cours"
		_t = 0.0
		_etape = 1
	if _etape == 1 and _t > 0.8:
		_etape = 2
		var p = _pnj("Pernelle")
		verifier("Quête prise : « ? » gris, sans recharger la zone", p._marque.visible and p._marque.text == "?" and p._marque.modulate.is_equal_approx(Color.html("#9aa3ad")), p._marque.text)
		P.drapeaux["quete_baies_pernelle"] = "finie"
		_t = 0.0
	if _etape == 2 and _t > 0.8:
		_etape = 3
		var p = _pnj("Pernelle")
		verifier("Quête finie : la marque disparaît", not p._marque.visible)
		print("%d tests, %d échec(s)" % [nb, echecs.size()])
		quit(1 if echecs.size() > 0 else 0)
	return false
