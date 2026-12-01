extends SceneTree
## Échap et infobulles (SUIVI P-132) : une infobulle ouverte prend l'Échap pour se fermer ; le garde
## (garde_echap.gd) le renvoie, et un seul appui ferme la forge, la boutique ou le menu Équipe. Sans infobulle,
## le garde ne renvoie rien.
## Lancer : godot --headless --path . -s tests/test_garde_echap.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Garde := preload("res://scripts/interface/garde_echap.gd")

var echecs: PackedStringArray = []
var nb := 0
var P
var n := 0
var _zone: Node3D
var _ecran: Node = null
var _bulle: Window = null
var _etape := 0
var _quoi := ["forge", "boutique", "menu"]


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
	P.equipe = ["aren"]
	P.drapeaux["pacte_fait"] = true
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "clairiere"
	_zone = load("res://scenes/zones/clairiere.tscn").instantiate()
	root.add_child(_zone)


## Une fausse infobulle : une fenêtre intégrée qui porte un panneau d'Infobulle.panneau().
func _ouvrir_bulle() -> void:
	_bulle = Window.new()
	_bulle.size = Vector2i(200, 100)
	_bulle.add_child(load("res://scripts/interface/infobulle.gd").panneau("Une infobulle"))
	root.add_child(_bulle)
	_bulle.show()


func _ouvrir(quoi: String) -> Node:
	match quoi:
		"forge":
			var f = load("res://scripts/systeme/forge.gd").new()
			f.nom_forgeron = "Forge"
			_zone.add_child(f)
			return f
		"boutique":
			var b = load("res://scripts/systeme/boutique.gd").new()
			b.id_boutique = "pernelle"
			_zone.add_child(b)
			return b
		_:
			var m = load("res://scripts/menu/menu_equipe.gd").new()
			_zone.add_child(m)
			return m


func _ferme(e) -> bool:
	return not is_instance_valid(e) or e.is_queued_for_deletion() or not e.is_inside_tree()


func _process(_d: float) -> bool:
	n += 1
	if n < 10:
		return false
	var quoi: String = _quoi[_etape / 7] if _etape / 7 < _quoi.size() else ""
	if quoi == "":
		verifier("Le panneau d'infobulle porte son repère", load("res://scripts/interface/infobulle.gd").panneau("x").has_meta("infobulle"))
		print("%d tests, %d échec(s)" % [nb, echecs.size()])
		quit(1 if echecs.size() > 0 else 0)
		return true
	match _etape % 7:
		0:
			_ecran = _ouvrir(quoi)
			_ouvrir_bulle()
		1:
			verifier("%s : le garde d'Échap est là" % quoi, _ecran.get_node_or_null("GardeEchap") != null)
			verifier("%s : l'infobulle est vue ouverte" % quoi, Garde.infobulle_ouverte(root))
			# Échap : l'infobulle se ferme et garde la touche (seul l'état d'Input le voit).
			_bulle.hide()
			Input.action_press("ui_cancel")
		2:
			Input.action_release("ui_cancel")
		3:
			verifier("%s : un seul Échap, l'infobulle ouverte, ferme l'écran" % quoi, _ferme(_ecran))
			_bulle.queue_free()
			paused = false
			# Sans infobulle, un Échap gardé par quelqu'un d'autre ne ferme rien.
			_ecran = _ouvrir(quoi)
		4:
			Input.action_press("ui_cancel")
		5:
			Input.action_release("ui_cancel")
		6:
			verifier("%s : sans infobulle, le garde ne renvoie rien" % quoi, not _ferme(_ecran))
			if is_instance_valid(_ecran):
				if _ecran.has_method("fermer"):
					_ecran.fermer()
				else:
					_ecran.queue_free()
			paused = false
	_etape += 1
	return false
