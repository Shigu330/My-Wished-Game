extends SceneTree
## Repères de la boussole et de la carte (SUIVI P-81) : chaque repère a sa catégorie (quêtes, sorties,
## services, coffres, lectures, habitants, bêtes, autres) ; par défaut la boussole ne montre que les quêtes
## et les sorties, la carte tout ; les Options choisissent, catégorie par catégorie, pour l'une et l'autre.
## Lancer : godot --headless --path . -s tests/test_reperes_options.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (options en mémoire seulement).

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Options := preload("res://scripts/systeme/options.gd")
const Reperes := preload("res://scripts/interface/reperes.gd")

var echecs: PackedStringArray = []
var nb := 0
var P
var n := 0
var _zone: Node3D
var _pan = null


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


func _initialize() -> void:
	Options.sans_ecriture = true
	Options._lu = true
	Options._valeurs = Options.DEFAUTS.duplicate(true)
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	Donnees.assurer()
	P.equipe = ["aren"]
	P.drapeaux = {"pacte_fait": true}
	_categories()
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "souchebrune"
	_zone = load("res://scenes/zones/souchebrune.tscn").instantiate()
	root.add_child(_zone)


func _categories() -> void:
	var ids: Array = Reperes.categories().map(func(c): return str(c.id))
	verifier("Les 8 catégories sont en données", ids == ["quetes", "sorties", "services", "coffres", "lectures", "habitants", "betes", "autres"], str(ids))
	var mauvais: Array = (Donnees.valeur("reperes", "categories_icones", {}) as Dictionary).values().filter(func(c): return not ids.has(c))
	verifier("Chaque icône renvoie à une catégorie qui existe", mauvais.is_empty(), str(mauvais))
	verifier("Un coffre est un coffre", Reperes.categorie({"type": "lieu", "texte": "Coffre"}) == "coffres")
	verifier("Une forge est un service", Reperes.categorie({"type": "lieu", "texte": "Forge de Pernelle"}) == "services")
	verifier("Un feu de camp est un service", Reperes.categorie({"type": "lieu", "texte": "Feu de camp"}) == "services")
	verifier("Une stèle est une lecture", Reperes.categorie({"type": "lieu", "texte": "Stèle gravée"}) == "lectures")
	verifier("Un passage est une sortie", Reperes.categorie({"type": "passage", "texte": "Vers la route"}) == "sorties")
	verifier("Un ennemi est une bête", Reperes.categorie({"type": "ennemi", "texte": "Sanglier"}) == "betes")
	verifier("Un lieu sans mot connu : autres", Reperes.categorie({"type": "lieu", "texte": "Grand chêne"}) == "autres")
	verifier("Par défaut, la boussole ne montre que les quêtes et les sorties", Reperes.montrees("boussole") == ["quetes", "sorties"], str(Reperes.montrees("boussole")))
	verifier("Par défaut, la carte montre tout", Reperes.montrees("carte").size() == 8)
	verifier("Coffre : pas sur la boussole, mais sur la carte", not Reperes.montre({"type": "lieu", "texte": "Coffre"}, "boussole") and Reperes.montre({"type": "lieu", "texte": "Coffre"}, "carte"))


func _hud():
	return root.get_tree().get_first_node_in_group("hud")


func _pnj(debut: String):
	for x in _zone.find_children("*", "Node3D", true, false):
		if str(x.get("nom")).begins_with(debut) and x.has_method("actualiser_marque"):
			return x
	return null


func _process(_d: float) -> bool:
	n += 1
	if n == 10:
		var h = _hud()
		verifier("Le HUD est là", h != null)
		if h == null:
			quit(1)
			return true
		# Tout le hameau découvert : le héros va à chaque repère.
		var heros: Node3D = h.source.heros
		var depart := heros.global_position
		for z in h.source.zones_carte():
			for e in z.carte:
				if e is Dictionary and e.get("type", "") in ["lieu", "passage"]:
					var pos: Vector3 = e.noeud.global_position if e.has("noeud") and is_instance_valid(e.noeud) else z.global_position + e.get("pos", Vector3.ZERO)
					heros.global_position = pos
					h._actualiser_reperes()
		heros.global_position = depart
		h._actualiser_reperes()
		var cats: Array = h._reperes.map(func(r): return Reperes.categorie(r))
		verifier("Boussole par défaut : ni coffre, ni service, ni lecture", not cats.has("coffres") and not cats.has("services") and not cats.has("lectures"), str(cats))
		verifier("Boussole par défaut : les sorties y sont", cats.has("sorties"), str(cats))
		verifier("Boussole : Pernelle, qui a un service à demander, y est (quête)", h._reperes.any(func(r): return str(r.texte).begins_with("Pernelle")), str(h._reperes.map(func(r): return r.texte)))
		verifier("Boussole : un habitant sans quête n'y est pas", not h._reperes.any(func(r): return str(r.texte).begins_with("Mère Hulotte") and Reperes.categorie(r) == "habitants"))
		var p = _pnj("Pernelle")
		var cles: Array = (P.drapeaux.get("lieux_connus", {}) as Dictionary).keys().filter(func(k): return str(k).begins_with("pnj|"))
		verifier("Un PNJ croisé est retenu une fois, sans sa position (il se déplace)", cles.size() == 4 and cles.all(func(k): return str(k).count("|") == 2), str(cles))
		verifier("Le repère de Pernelle a la couleur de sa marque", p != null and Reperes.couleur({"type": "pnj", "noeud": p}).is_equal_approx(Color.html("#f2c14e")))
		# Les Options : on montre les coffres sur la boussole, on cache les sorties.
		_pan = load("res://scripts/menu/panneau_options.gd").new()
		root.add_child(_pan)
	if n == 14:
		var cb_coffre := _case("boussole|coffres")
		var cb_sortie := _case("boussole|sorties")
		var cb_carte := _case("carte|habitants")
		verifier("Options : une case par catégorie, pour la boussole et la carte", _pan.find_children("*", "CheckButton", true, false).filter(func(c): return c.has_meta("repere")).size() == 16)
		verifier("Options : les cases reflètent les défauts", cb_coffre and not cb_coffre.button_pressed and cb_sortie and cb_sortie.button_pressed and cb_carte and cb_carte.button_pressed)
		cb_coffre.button_pressed = true
		cb_sortie.button_pressed = false
		cb_carte.button_pressed = false
		verifier("Options : le choix est gardé", Reperes.montrees("boussole").has("coffres") and not Reperes.montrees("boussole").has("sorties") and not Reperes.montrees("carte").has("habitants"))
		verifier("Options : rien n'est écrit sur le disque dans les tests", Options.sans_ecriture)
		var h = _hud()
		h._actualiser_reperes()
		var cats: Array = h._reperes.map(func(r): return Reperes.categorie(r))
		verifier("Boussole : les coffres découverts apparaissent", cats.has("coffres"), str(cats))
		verifier("Boussole : les sorties sont cachées", not cats.has("sorties"), str(cats))
		verifier("Carte : un habitant caché n'est plus montré", not Reperes.montre({"type": "pnj", "texte": "Tobie"}, "carte"))
		print("%d tests, %d échec(s)" % [nb, echecs.size()])
		quit(1 if echecs.size() > 0 else 0)
	return false


func _case(cle: String) -> CheckButton:
	for c in _pan.find_children("*", "CheckButton", true, false):
		if str(c.get_meta("repere", "")) == cle:
			return c
	return null
