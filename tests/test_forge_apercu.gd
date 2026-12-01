extends SceneTree
## Forge avec aperçu (SUIVI P-70, lot 4) : avant / après un niveau de forge (ilvl et chaque stat de base sur
## sa ligne, avec l'écart), ce que la fiche du porteur y gagne, et les ingrédients un par ligne, possédés (✓)
## ou manquants (✗) avec ce qu'on a ; recettes : ingrédients cochés, résultat coloré par sa qualité.
## Lancer : godot --headless --path . -s tests/test_forge_apercu.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Qualite := preload("res://scripts/systeme/qualite.gd")

var echecs: PackedStringArray = []
var nb := 0
var P
var V
var A
var n := 0
var _zone: Node3D
var f = null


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
	A = load("res://scripts/systeme/artisanat.gd")
	P.equipe = ["aren"]
	P.drapeaux["pacte_fait"] = true
	V.etat("aren").equipement = {"arme": "lame_des_marees"}
	P.inventaire = {"baie_sureau": 1, "poussiere_cristal": 5}
	P.argent = 2000
	P.artisanat = {}
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "clairiere"
	_zone = load("res://scenes/zones/clairiere.tscn").instantiate()
	root.add_child(_zone)


func _process(_d: float) -> bool:
	n += 1
	if n == 10:
		f = load("res://scripts/systeme/forge.gd").new()
		f.nom_forgeron = "Forge"
		_zone.add_child(f)
	if n == 14:
		f._onglet = 0
		f._montrer("lame_des_marees")
		var t: String = f._detail.text
		var eq: Dictionary = Donnees.entree("objets", "objets", "lame_des_marees").equipement
		var a1f := snappedf(float(eq.stats.attaque) * A.mult_pour("lame_des_marees", 1), 0.1)
		var a1 := int(round(a1f))
		verifier("Forger : l'ilvl avant → après", t.contains("ilvl[/color] %d → [b]%d[/b]" % [Qualite.ilvl("lame_des_marees"), Qualite.ilvl("lame_des_marees") + 1]))
		verifier("Forger : l'Attaque de base avant → après sur sa ligne", t.contains("ATQ[/color] %d → [b]%s[/b]" % [int(eq.stats.attaque), f._dixieme(a1f)]), t)
		verifier("Forger : l'écart est en vert, au dixième", t.contains("[color=#9ee6b0](+%s)" % f._dixieme(a1f - float(eq.stats.attaque))), t)
		verifier("Un dixième ne s'écrit que s'il existe", f._dixieme(7.0) == "7" and f._dixieme(7.28) == "7,3")
		verifier("Forger : la Précision a aussi sa ligne", t.contains("PRÉ[/color]"))
		verifier("Forger : la fiche du porteur est donnée", t.contains("Aren, qui la porte : "))
		verifier("Forger : l'aperçu ne change pas le niveau de forge", A.niveau_forge("lame_des_marees") == 0 and not P.artisanat.get("lame_des_marees", {}).has("forge"))
		verifier("Forger : les Éclats sont cochés (on en a assez)", t.contains("✓ ") and t.contains("Éclats[/color]"))
		var c: Dictionary = A.cout_forge("lame_des_marees")
		verifier("Forger : chaque ingrédient dit ce qu'on possède", t.contains("(tu en as 2000)") and t.contains("(tu en as 5)"))
		# Sans poussière : la ligne est rouge et barrée d'une croix.
		P.inventaire.erase("poussiere_cristal")
		f._montrer("lame_des_marees")
		var t2: String = f._detail.text
		verifier("Forger sans poussière : ✗ en rouge sur l'ingrédient manquant", t2.contains("[color=#f29a8f]✗ %d × Poussière de cristal" % int(c.materiaux.get("poussiere_cristal", 1))), t2)
		verifier("Forger sans poussière : « Il manque » reste écrit", t2.contains("Il manque"))
		P.inventaire["poussiere_cristal"] = 5
		# Une pièce du sac (non portée) : pas de ligne de fiche.
		P.inventaire["epee_fer"] = 1
		f._montrer("epee_fer")
		verifier("Pièce non portée : pas de ligne de fiche", not str(f._detail.text).contains("qui la porte"))
		# Forger pour de vrai : l'aperçu était juste.
		var avant_atq := int(round(float(eq.stats.attaque) * A.mult_forge("lame_des_marees")))
		f._valider("lame_des_marees")
		verifier("Forger : le niveau monte de 1", A.niveau_forge("lame_des_marees") == 1)
		verifier("Forger : l'Attaque de base vaut ce que l'aperçu montrait", int(round(float(eq.stats.attaque) * A.mult_forge("lame_des_marees"))) == a1 and a1 >= avant_atq)
		verifier("Forger : l'ilvl monte de 1", Qualite.ilvl("lame_des_marees") == int(eq.niveau) + int(Qualite.fiche(Qualite.de("lame_des_marees")).ilvl) + 1)
	if n == 18:
		# Recettes : ingrédients cochés, résultat coloré.
		f._onglet = 4
		f._montrer_recette("baume")
		var t3: String = f._detail.text
		verifier("Recette : le résultat a la couleur de sa qualité", t3.contains("[color=#%s]Baume" % Qualite.hexa("baume")), t3)
		verifier("Recette : ingrédient manquant en ✗ avec ce qu'on a", t3.contains("✗ 3 × ") and t3.contains("(tu en as 1)"), t3)
		P.inventaire["baie_sureau"] = 3
		f._montrer_recette("baume")
		verifier("Recette : ingrédient suffisant en ✓", str(f._detail.text).contains("✓ 3 × "))
		f._remplir()
	if n == 20:
		var bs: Array = f.find_children("*", "Button", true, false).filter(func(b): return (b as Button).text.begins_with("Baume"))
		verifier("Recettes : la ligne du baume est là", bs.size() == 1)
		if bs.size() == 1:
			verifier("Recettes : la ligne a l'infobulle du résultat", str(bs[0].get("bb")).contains("Baume"))
		P.inventaire["baie_sureau"] = 0
		f._remplir()
	if n == 22:
		var bs2: Array = f.find_children("*", "Button", true, false).filter(func(b): return (b as Button).text.begins_with("Baume"))
		verifier("Recettes : il manque 1 ingrédient, compté", bs2.size() == 1 and (bs2[0] as Button).text.contains("il manque 1 ingrédient"), str(bs2.map(func(b): return b.text)))
		print("%d tests, %d échec(s)" % [nb, echecs.size()])
		quit(1 if echecs.size() > 0 else 0)
	return false
