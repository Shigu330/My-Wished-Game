## Tests des évolutions mythiques et des légendaires uniques (animaux.json › mythes, legendaires.json).
## Lancer : godot --headless --path . -s tests/test_legendaires.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.
extends SceneTree

const ELEMENTS := ["feu", "vent", "foudre", "eau", "flore", "terre", "faune"]

var D; var Cr; var R; var C; var P
var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	D = load("res://scripts/systeme/donnees.gd")
	Cr = load("res://scripts/creatures/creature.gd")
	R = load("res://scripts/combat/regles.gd")
	C = load("res://scripts/combat/combattant.gd")
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	load("res://scripts/combat/elements.gd").charger()
	D.assurer()
	_mythes()
	_vouivre()
	_capture()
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


## Chaque animal a un mythe (avec sa source) pour ses 7 éveils et sa forme légendaire.
func _mythes() -> void:
	var animaux: Dictionary = D.table("animaux", "animaux")
	verifier("21 animaux du Pacte", animaux.size() == 21, str(animaux.size()))
	var manques: PackedStringArray = []
	for id in animaux:
		var a: Dictionary = animaux[id]
		for cle in ELEMENTS + ["legendaire"]:
			var m: Dictionary = a.get("mythes", {}).get(cle, {})
			if str(m.get("mythe", "")) == "" or str(m.get("source", "")) == "" or str(m.get("recit", "")) == "":
				manques.append("%s/%s" % [id, cle])
		for el in ELEMENTS:
			if str(a.get("eveils", {}).get(el, "")) == "":
				manques.append("%s/eveil %s" % [id, el])
	verifier("Mythe, récit et source pour chaque éveil et chaque légendaire", manques.is_empty(), ", ".join(manques))
	var renard: Dictionary = Cr.nouvelle("renard_roux")
	renard.niveau = 35
	renard.eveil = "feu"
	renard.forme = {"type": "legendaire", "elements": ["feu"]}
	verifier("Renard légendaire : Kyūbi", Cr.nom(renard).begins_with("Kyūbi"), Cr.nom(renard))
	var loup: Dictionary = Cr.nouvelle("loup_gris")
	loup.eveil = "faune"
	verifier("Loup éveillé Faune : Bête du Gévaudan", Cr.nom(loup) == "Bête du Gévaudan", Cr.nom(loup))
	verifier("La Vouivre n'est pas proposée au Pacte", not animaux.has("vouivre"))


## Une légendaire unique : pas d'expérience, pas d'évolution, plus forte qu'une créature de son niveau.
func _vouivre() -> void:
	verifier("La Vouivre existe (legendaires.json)", not Cr.animal("vouivre").is_empty())
	var v: Dictionary = Cr.nouvelle("vouivre")
	v.niveau = 18
	verifier("Elle est unique", Cr.est_unique(v))
	verifier("Elle a ses compétences de départ", "sig_escarboucle" in v.competences, str(v.competences))
	verifier("Nom : La Vouivre", Cr.nom(v) == "La Vouivre", Cr.nom(v))
	verifier("Éléments Feu + Terre", Cr.elements(v) == ["feu", "terre"], str(Cr.elements(v)))
	var ev: Array = Cr.gagner_xp(v, 100000)
	verifier("Pas d'expérience ni d'évolution", ev.is_empty() and int(v.niveau) == 18 and str(v.eveil) == "" and v.forme.is_empty())
	var fv: Dictionary = Cr.fiche_combat(v, "", "arriere")
	var t: Dictionary = Cr.nouvelle("taureau")
	t.niveau = 18
	var ft: Dictionary = Cr.fiche_combat(t, "", "avant")
	verifier("Plus forte qu'un animal du même niveau (MAG)", int(fv.magie) > int(ft.magie), "%d contre %d" % [fv.magie, ft.magie])
	verifier("Pouvoir posé au combat (neutre sans héros)", not (fv.get("pouvoir", {}) as Dictionary).is_empty())
	var sans := int(fv.magie)
	P.drapeaux["sort_mere_racine"] = "libere"
	P.drapeaux["sort_ondoire"] = "honore"
	var f2: Dictionary = Cr.fiche_combat(v, "", "arriere")
	verifier("Deux Échos : plus forte, et Gerbe de braise apprise", int(f2.magie) > sans and "gerbe_de_braise" in f2.competences_toutes,
		"%d → %d" % [sans, f2.magie])
	P.drapeaux.erase("sort_mere_racine")
	P.drapeaux.erase("sort_ondoire")
	verifier("Description sans évolution", Cr.description_evolution(v).begins_with("Légendaire unique"))


## Capture : rien sans l'escarboucle ; avec, la panique n'aide pas.
func _capture() -> void:
	var v: Dictionary = Cr.nouvelle("vouivre")
	v.niveau = 18
	var d: Dictionary = Cr.fiche_combat(v, "", "arriere")
	d.camp = "ennemis"
	var cible = C.creer(d)
	cible.animal = "vouivre"
	cible.sauvage = true
	cible.pv = int(cible.pv_max * 0.1)
	var lanceur = C.creer({"nom": "Héros", "pv_max": 100, "attaque": 20, "magie": 20, "precision": 100, "elements": ["neutre"]})
	var comp: Dictionary = D.entree("competences", "competences", "apprivoiser").duplicate()
	comp.id = "apprivoiser"
	P.inventaire.erase("escarboucle")
	var r: Dictionary = R.prevoir(lanceur, cible, comp)
	verifier("Sans escarboucle : 0 %", is_zero_approx(float(r.touche)), str(r.touche))
	P.ajouter_objet("escarboucle", 1)
	r = R.prevoir(lanceur, cible, comp)
	verifier("Avec l'escarboucle : une vraie chance, plafonnée à 80 %", float(r.touche) > 0.0 and float(r.touche) <= 80.0, str(r.touche))
	verifier("Le moral n'aide pas", is_zero_approx(float(r.bonus_moral)))
	P.inventaire.erase("escarboucle")
