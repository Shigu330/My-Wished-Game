extends SceneTree
## Fil principal (SUIVI P-72) : étapes en données, conditions, ordre, validation automatique avec une
## notification qui ne bloque pas, indices des PNJ nommés pendant leur étape seulement, section du journal,
## affichage à l'écran, et état gardé dans les drapeaux (donc dans la sauvegarde).
## Lancer : godot --headless --path . -s tests/test_principale.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const Donnees := preload("res://scripts/systeme/donnees.gd")

var echecs: PackedStringArray = []
var nb := 0
var P
var V
var F
var n := 0
var _zone: Node3D
var m = null
var _toasts_avant := 0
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
	V = load("res://scripts/systeme/voies.gd")
	F = load("res://scripts/systeme/principale.gd")
	P.equipe = ["aren"]
	_vierge()
	_donnees()
	_conditions()
	_indices()
	_sauvegarde()
	# La scène : HUD (validation toute seule) et journal.
	_vierge()
	P.drapeaux["pacte_fait"] = true
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "clairiere"
	_zone = load("res://scenes/zones/clairiere.tscn").instantiate()
	root.add_child(_zone)


func _vierge() -> void:
	P.drapeaux = {}
	P.bestiaire = {}
	P.reserve = []
	P.artisanat = {}
	P.inventaire = {"baume": 2}
	var e: Dictionary = P.etat_heros("aren")
	e.erase("besace")
	e.erase("rangee")
	V.etat("aren")["secondaires"] = []


func _donnees() -> void:
	var l: Array = F.etapes()
	verifier("Les étapes viennent des données", l.size() >= 10, str(l.size()))
	var ids := {}
	var types_ok := ["capture", "besace", "rangee", "forge", "drapeau", "gardien", "secondaire", "reserve"]
	var mauvais: Array = []
	for e in l:
		ids[str(e.get("id", ""))] = true
		if not types_ok.has(str((e.get("condition", {}) as Dictionary).get("type", ""))) or str(e.get("titre", "")) == "" or str(e.get("journal", "")) == "":
			mauvais.append(e.get("id", "?"))
	verifier("Chaque étape a un titre, une note de journal et une condition connue", mauvais.is_empty(), str(mauvais))
	verifier("Pas deux étapes avec le même id", ids.size() == l.size())
	var gardiens: Array = l.filter(func(e): return str(e.condition.type) == "gardien").map(func(e): return int(e.condition.etage))
	verifier("Les 7 gardiens de la tour sont des étapes, dans l'ordre", gardiens == [1, 2, 3, 4, 5, 6, 7], str(gardiens))
	# Les PNJ des indices existent dans les zones (début du nom, avant la virgule).
	var zones := ""
	for f in DirAccess.get_files_at("res://scripts/monde/zones"):
		if f.ends_with(".gd"):
			zones += FileAccess.get_file_as_string("res://scripts/monde/zones/" + f)
	var absents: Array = []
	for e in l:
		for pnj in (e.get("indices", {}) as Dictionary):
			if not zones.contains("_ajouter_pnj(\"%s" % pnj):
				absents.append(pnj)
	verifier("Chaque PNJ d'un indice existe dans une zone", absents.is_empty(), str(absents))
	# Aucune récompense de puissance.
	var recompense: bool = l.any(func(e): return e.has("recompense") or e.has("xp") or e.has("objets"))
	verifier("Aucune étape ne donne de récompense de puissance", not recompense)


func _conditions() -> void:
	verifier("Au début : 0 étape faite, la première en cours", F.nb_faites() == 0 and str(F.courante().get("id", "")) == "compagnon")
	verifier("Avant le pacte, rien ne se valide", F.avancer().is_empty())
	P.drapeaux["pacte_fait"] = true
	verifier("Sans capture, l'étape du compagnon reste en cours", F.avancer().is_empty() and F.nb_faites() == 0)
	# L'ordre compte : une étape plus loin remplie ne passe pas avant.
	P.etat_heros("aren")["rangee"] = "arriere"
	verifier("Une étape plus loin déjà remplie n'est pas validée avant son tour", F.avancer().is_empty() and F.nb_faites() == 0)
	verifier("Une besace par défaut ne compte pas (il faut l'avoir réglée)", not F.remplie(F.etapes()[1]))
	P.bestiaire = {"cerf": {"vu": true, "captures": 1}}
	var v: Array = F.avancer()
	verifier("Une capture valide le compagnon", v.size() >= 1 and v[0] == "Un compagnon de route", str(v))
	verifier("La besace est maintenant en cours", str(F.courante().get("id", "")) == "besace")
	P.etat_heros("aren")["besace"] = ["baume"]
	v = F.avancer()
	verifier("Besace réglée, puis la rangée déjà choisie : deux étapes d'un coup", v.size() == 2 and F.nb_faites() == 3, str(v))
	verifier("Les étapes faites sont listées dans l'ordre", F.faites().map(func(e): return e.id) == ["compagnon", "besace", "rangee"])
	verifier("Une date est notée pour chaque étape faite", (P.drapeaux.get("principale_dates", {}) as Dictionary).size() == 3)
	P.artisanat = {"epee_fer": {"forge": 1}}
	F.avancer()
	verifier("Un niveau de forge valide la forge", str(F.courante().get("id", "")) == "mere_racine")
	P.drapeaux[P.SORTS_GARDIENS[0]] = "vaincue"
	F.avancer()
	verifier("Le gardien de l'étage 1 valide la Mère-Racine", str(F.courante().get("id", "")) == "foyer")
	P.drapeaux["a_dormi_foyer"] = true
	F.avancer()
	verifier("Dormir au foyer valide l'étape du foyer", str(F.courante().get("id", "")) == "secondaire")
	V.etat("aren")["secondaires"] = ["eclaireur"]
	P.reserve = [{"espece": "cerf"}]
	F.avancer()
	verifier("Une Voie secondaire, puis une bête en réserve", str(F.courante().get("id", "")) == "ondoire", str(F.courante().get("id", "")))
	for i in range(1, 7):
		P.drapeaux[P.SORTS_GARDIENS[i]] = "vaincu"
	F.avancer()
	verifier("Les gardiens 2 à 7 mènent au bout du fil", F.courante().is_empty() and F.nb_faites() == F.etapes().size())
	verifier("Au bout, avancer ne fait plus rien", F.avancer().is_empty())


func _indices() -> void:
	_vierge()
	verifier("Avant le pacte, aucun indice", F.indice("Mère Hulotte, l'ancienne").is_empty())
	P.drapeaux["pacte_fait"] = true
	verifier("Étape en cours : Mère Hulotte en parle (nom complet du PNJ)", not F.indice("Mère Hulotte, l'ancienne").is_empty())
	verifier("Tobie en parle aussi", not F.indice("Tobie, bûcheron").is_empty())
	verifier("Pernelle n'en dit rien tant que ce n'est pas son étape", F.indice("Pernelle, marchande").is_empty())
	P.bestiaire = {"cerf": {"captures": 1}}
	F.avancer()
	verifier("Étape suivante : Mère Hulotte se tait, Pernelle parle de la besace",
		F.indice("Mère Hulotte, l'ancienne").is_empty() and not F.indice("Pernelle, marchande").is_empty())
	verifier("Un PNJ inconnu ne dit rien", F.indice("Personne, passant").is_empty())


func _sauvegarde() -> void:
	# L'état vit dans les drapeaux, écrits tels quels dans la sauvegarde (JSON) : il revient après un aller-retour.
	var avant: int = F.nb_faites()
	var relu = JSON.parse_string(JSON.stringify(P.drapeaux))
	P.drapeaux = relu
	verifier("L'avancée revient après un aller-retour de sauvegarde", F.nb_faites() == avant and avant >= 1 and str(F.courante().get("id", "")) == "besace")


func _hud():
	return root.get_tree().get_first_node_in_group("hud")


func _process(_d: float) -> bool:
	n += 1
	_t += _d
	if n == 10:
		var h = _hud()
		verifier("Le HUD est là", h != null)
		_toasts_avant = h._toasts.get_child_count() if h else 0
		# On remplit la condition : le HUD doit valider tout seul, sans rien bloquer.
		P.bestiaire = {"cerf": {"captures": 1}}
		_t = 0.0
		_etape = 1
	# Le HUD vérifie une fois par seconde : on attend la validation (5 s au plus).
	if _etape == 1 and (F.nb_faites() == 1 or _t > 5.0):
		_etape = 2
		n = 199
	if n == 200 and _etape == 2:
		var h = _hud()
		verifier("Le HUD valide l'étape tout seul", F.nb_faites() == 1, str(F.nb_faites()))
		var textes: Array = []
		if h:
			for t in h._toasts.find_children("*", "Label", true, false):
				textes.append(t.text)
		verifier("Une notification l'annonce", h != null and h._toasts.get_child_count() > _toasts_avant and str(textes).contains("Fil principal : Un compagnon de route"), str(textes))
		verifier("La notification dit l'étape suivante", str(textes).contains("La besace"), str(textes))
		verifier("Le héros n'est pas bloqué par la notification", not (h.source.heros.bloque if h and h.source else false))
		_zone.add_child(preload("res://scripts/menu/menu_equipe.gd").new())
	if n == 210:
		for x in _zone.get_children():
			if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
				m = x
		verifier("Le menu s'ouvre", m != null)
		if m == null:
			quit(1)
			return true
		m._choisir_onglet(m.ONGLETS.find("Journal"))
	if n == 214:
		var titres: Array = m._contenu.find_children("*", "Label", true, false).map(func(l): return l.text)
		verifier("Journal : la section du fil principal est en tête", str(titres).contains("FIL PRINCIPAL · 1 / %d" % F.etapes().size()), str(titres.slice(0, 8)))
		var notes: Array = m._contenu.find_children("*", "Control", true, false).filter(func(c): return c is Label or c is RichTextLabel).map(func(l): return l.text)
		verifier("Journal : l'étape en cours et sa note", str(notes).contains("La besace") and str(notes).contains("besace"))
		var faites: Array = m._contenu.find_children("*", "Label", true, false).filter(func(l): return l.has_meta("principale_faites"))
		verifier("Journal : les étapes faites sont rappelées", faites.size() == 1 and faites[0].text.contains("Un compagnon de route"))
		var b := _bouton("suivre_principale")
		verifier("Journal : bouton pour afficher l'étape à l'écran", b != null)
		if b:
			b.pressed.emit()
	if n == 218:
		verifier("Afficher à l'écran suit le fil principal", str(P.drapeaux.get("quete_suivie", "")) == "principale")
		var h = _hud()
		if h:
			h._actualiser_suivi()
			verifier("Le HUD montre l'étape suivie, sans flèche", h._suivi.visible and str(h._suivi_titre.text) == "Fil principal · La besace", str(h._suivi_titre.text))
		var b := _bouton("suivre_principale")
		if b:
			b.pressed.emit()
	if n == 222:
		verifier("Ne plus afficher : rien n'est suivi", str(P.drapeaux.get("quete_suivie", "")) == "")
		print("%d tests, %d échec(s)" % [nb, echecs.size()])
		quit(1 if echecs.size() > 0 else 0)
	return false


func _bouton(cle: String) -> Button:
	for b in m._contenu.find_children("*", "Button", true, false):
		if str(b.get_meta("cle", "")) == cle:
			return b
	return null
