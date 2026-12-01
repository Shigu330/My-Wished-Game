extends SceneTree
## Échange de compétence d'une créature (SUIVI P-134) : avec 6 actives, choisir une compétence du répertoire
## la met en attente ; la consigne « attend sa place » reste affichée, le curseur va sur la première active,
## et choisir une active fait l'échange sans rien oublier. Avant : la consigne s'effaçait aussitôt.
## Lancer : godot --headless --path . -s tests/test_echange_competence.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const Donnees := preload("res://scripts/systeme/donnees.gd")

var echecs: PackedStringArray = []
var nb := 0
var P
var C
var n := 0
var _zone: Node3D
var m = null
var etat: Dictionary
var neuve := ""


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
	C = load("res://scripts/creatures/creature.gd")
	P.mode_solo = "seul"
	P.equipe = ["kael"]
	P.drapeaux["pacte_fait"] = true
	etat = C.nouvelle("renard_roux", 20)
	P.etat_heros("kael").creature = etat
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "clairiere"
	_zone = load("res://scenes/zones/clairiere.tscn").instantiate()
	root.add_child(_zone)


func _bouton(cle: String, apres_titre := "") -> Button:
	var vu := apres_titre == ""
	for x in m._contenu.find_children("*", "", true, false):
		if x is Label and apres_titre != "" and str(x.text).begins_with(apres_titre):
			vu = true
		if vu and x is Button and x.has_meta("cle") and str(x.get_meta("cle")) == cle:
			return x
	return null


func _process(_d: float) -> bool:
	n += 1
	if n == 10:
		m = load("res://scripts/menu/menu_equipe.gd").new()
		_zone.add_child(m)
	if n == 14:
		m._sel = "creature_kael"
		m._choisir_onglet(m.ONGLETS.find("Compétences"))
	if n == 18:
		var maxi := int(C.reglages().get("max_competences", 6))
		var rep: Array = C.repertoire(etat).filter(func(x): return not x in etat.competences)
		verifier("Le renard niveau 20 a %d actives et au moins une au répertoire" % maxi, etat.competences.size() == maxi and not rep.is_empty(), "%s / %s" % [str(etat.competences), str(rep)])
		if rep.is_empty():
			print("%d tests, %d échec(s)" % [nb, echecs.size()])
			quit(1)
			return true
		neuve = str(rep[0])
		var b := _bouton("comp_" + neuve, "RÉPERTOIRE")
		verifier("Sa ligne est dans le répertoire", b != null)
		if b:
			b.pressed.emit()
	if n == 22:
		var f = root.gui_get_focus_owner()
		verifier("Elle attend sa place", str(m._echange) == neuve)
		verifier("Le curseur va sur la première active", f != null and f.has_meta("cle") and str(f.get_meta("cle")) == "comp_" + str(etat.competences[0]), str(f.get_meta("cle")) if f and f.has_meta("cle") else "aucun")
		verifier("La consigne « attend sa place » reste affichée, avec l'active qu'Entrée remplacerait", str(m._detail.text).contains("attend sa place") and str(m._detail.text).contains("elle remplace"), m._detail.get_parsed_text().left(160))
		var a := _bouton("comp_" + str(etat.competences[0]))
		var sortante := str(etat.competences[0])
		if a:
			a.pressed.emit()
		verifier("Choisir l'active fait l'échange, rien ne s'oublie", neuve in etat.competences and not sortante in etat.competences and sortante in C.repertoire(etat), str(etat.competences))
		verifier("Plus rien n'attend", str(m._echange) == "")
		print("%d tests, %d échec(s)" % [nb, echecs.size()])
		quit(1 if echecs.size() > 0 else 0)
	return false
