extends SceneTree
## Cadrage du menu Équipe (plainte de jonathan du 02/12) : le texte descriptif du bas (_detail, sous la
## liste qui défile) doit rester entièrement visible, quelle que soit la fenêtre et la taille du texte.
## Mesure _detail.get_global_rect() contre la zone visible, sur Statistiques, Compétences, Voies et
## Équipement, à 1280x720, 1920x1080 et 1280x720 avec taille_texte 130 (content_scale_factor 1,3).
## Vérifie aussi qu'une ligne de stat et une ligne d'effet spécial ont une infobulle non vide, et que les
## Voies (ouverte et fermée) ont une infobulle riche.
## Lancer : godot --headless --path . -s tests/test_cadrage_equipe.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9, réglages en mémoire).

const ONGLETS := ["Statistiques", "Compétences", "Voies", "Équipement"]
const CAS := [[Vector2i(1280, 720), 1.0], [Vector2i(1920, 1080), 1.0], [Vector2i(1280, 720), 1.3]]

var ok := 0
var echecs: PackedStringArray = []
var P
var m = null


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/combat/elements.gd").charger()
	P.reinitialiser()
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	var Creature = load("res://scripts/creatures/creature.gd")
	var betes := {"aren": "renard_roux", "kael": "ours_brun", "lys": "rainette", "sena": "chouette_effraie"}
	for h in betes:
		var cr: Dictionary = Creature.nouvelle(betes[h])
		if not cr.is_empty():
			P.etat_heros(h).creature = cr
	_derouler.call_deferred()


func _attendre(n := 3) -> void:
	for i in n:
		await process_frame


func _ouvrir(taille: Vector2i, echelle: float) -> void:
	if m and is_instance_valid(m):
		m.queue_free()
		await _attendre(2)
	root.size = taille
	root.content_scale_factor = echelle
	m = load("res://scripts/menu/menu_equipe.gd").new()
	m.selection_depart = "lys"
	root.add_child(m)
	await _attendre(4)


## Le bas de page est-il entièrement dans la zone visible ?
func _detail_visible() -> Array:
	var zone: Rect2 = root.get_visible_rect()
	var r: Rect2 = m._detail.get_global_rect()
	var dedans := r.size.y > 0.0 and r.position.y >= zone.position.y - 0.5 and r.end.y <= zone.end.y + 0.5 \
		and r.position.x >= zone.position.x - 0.5 and r.end.x <= zone.end.x + 0.5
	return [dedans, "détail %s, zone %s" % [str(r), str(zone)]]


## Remplit le bas de page comme au survol : la première ligne qui prend le focus.
func _focus_premiere_ligne() -> void:
	for b in m._contenu.find_children("*", "Button", true, false):
		if b.visible and b.focus_mode != Control.FOCUS_NONE and not b.disabled:
			b.grab_focus()
			break
	await _attendre(3)


## Le bas de page le plus long qu'on trouve sur l'onglet : on essaie chaque ligne, on garde la pire.
func _pire_detail() -> Array:
	var pire := [true, ""]
	var lignes: Array = m._contenu.find_children("*", "Button", true, false)
	var n := 0
	for b in lignes:
		if n >= 40:
			break
		if not b.visible or b.focus_mode == Control.FOCUS_NONE:
			continue
		b.grab_focus()
		await _attendre(2)
		n += 1
		var v: Array = _detail_visible()
		if not v[0]:
			return v
		pire = v
	return pire


func _derouler() -> void:
	for c in CAS:
		var taille: Vector2i = c[0]
		var echelle: float = c[1]
		await _ouvrir(taille, echelle)
		var nom_cas := "%dx%d, texte %d %%" % [taille.x, taille.y, int(echelle * 100)]
		for o in ONGLETS:
			m._choisir_onglet(m.ONGLETS.find(o))
			await _attendre(3)
			await _focus_premiere_ligne()
			var v: Array = await _pire_detail()
			verifier("%s · %s : le bas de page est entièrement visible" % [nom_cas, o], v[0], v[1])
	# Infobulles : une ligne de stat et une ligne d'effet spécial (Statistiques de Lys).
	await _ouvrir(Vector2i(1280, 720), 1.0)
	m._choisir_onglet(m.ONGLETS.find("Statistiques"))
	await _attendre(3)
	var stat_b: Button = null
	var effet_b: Button = null
	var element_b: Button = null
	for b in m._contenu.find_children("*", "Button", true, false):
		var st := str(b.get_meta("stat", ""))
		if st == "":
			continue
		if effet_b == null and st.begins_with("sp:"):
			effet_b = b
		elif element_b == null and st.begins_with("el:"):
			element_b = b
		elif stat_b == null and not st.contains(":"):
			stat_b = b
	# Sans effet spécial (héros neuf), la ligne « par élément » : même famille de détail (_detail_special).
	if effet_b == null:
		effet_b = element_b
	verifier("Une ligne de stat existe (Statistiques)", stat_b != null)
	if stat_b:
		stat_b.grab_focus()
		await _attendre(2)
		var tip = stat_b._make_custom_tooltip("")
		verifier("Ligne de stat : infobulle non vide", tip != null and _texte(tip) != "", str(tip))
		if tip:
			tip.free()
	verifier("Une ligne d'effet spécial (ou par élément) existe", effet_b != null)
	if effet_b:
		effet_b.grab_focus()
		await _attendre(2)
		var tip2 = effet_b._make_custom_tooltip("")
		# Infobulle riche (02/12) : titre, valeur en grand, calcul en colonnes ; elle reprend les chiffres du bas de page.
		var cle_e := str(effet_b.get_meta("stat", ""))
		var nom_e: String = m.EffetsSpeciaux.nom(cle_e.trim_prefix("sp:")) if cle_e.begins_with("sp:") else m.Elements.nom(cle_e.trim_prefix("el:"))
		verifier("Ligne d'effet spécial (%s) : infobulle riche non vide, avec le nom de l'effet" % cle_e, tip2 != null and _texte(tip2).contains(nom_e), _texte(tip2) if tip2 else "nulle")
		if tip2:
			tip2.free()
	# Voies (02/12) : infobulle riche d'une Voie ouverte (nom + Maîtrise) et d'une Voie fermée (condition).
	m._choisir_onglet(m.ONGLETS.find("Voies"))
	await _attendre(3)
	var ouverte: Button = null
	var fermee: Button = null
	for b in m._contenu.find_children("*", "Button", true, false):
		var cle := str(b.get_meta("cle", ""))
		if not cle.begins_with("voie_"):
			continue
		var ferme := false
		for l in b.find_children("*", "Label", true, false):
			if (l as Label).text.contains("fermée"):
				ferme = true
		if ferme and fermee == null:
			fermee = b
		elif not ferme and ouverte == null:
			ouverte = b
	for paire in [[ouverte, "ouverte", "Maîtrise"], [fermee, "fermée", "Pour l'ouvrir"]]:
		var bv: Button = paire[0]
		var nom_v: String = str(m.Voies.voie(str(bv.get_meta("cle")).trim_prefix("voie_")).get("nom", "?")) if bv else "?"
		var tip3 = bv._make_custom_tooltip("") if bv else null
		var txt3 := _texte(tip3) if tip3 else ""
		verifier("Voie %s : infobulle riche avec son nom et « %s »" % [paire[1], paire[2]],
			tip3 is PanelContainer and txt3.contains(nom_v) and txt3.contains(paire[2]), txt3.left(200))
		if tip3:
			tip3.free()
	# Fond des infobulles (02/12) : la fenêtre d'infobulle de Godot ne dessine plus son rectangle sombre
	# autour de notre cadre arrondi (on simule cette fenêtre : une Window qui reçoit le panneau).
	var fen := Window.new()
	root.add_child(fen)
	var pan: Control = m.Infobulle.riche({"titre": "Essai", "valeur": "1"})
	fen.add_child(pan)
	var sb := fen.get_theme_stylebox("panel")
	verifier("Infobulle : la fenêtre qui la porte n'a plus de fond (StyleBoxEmpty, fond transparent)",
		sb is StyleBoxEmpty and fen.transparent_bg, "%s, transparent %s" % [str(sb), str(fen.transparent_bg)])
	fen.queue_free()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)


## Tout le texte d'une infobulle (simple : un RichTextLabel ; riche : des Label et des RichTextLabel).
func _texte(tip: Object) -> String:
	var morceaux: PackedStringArray = []
	for r in (tip as Node).find_children("*", "", true, false):
		if r is Label or r is RichTextLabel:
			morceaux.append(str(r.text))
	return " ".join(morceaux).strip_edges()
