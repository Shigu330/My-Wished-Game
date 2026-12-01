extends SceneTree
## Auto-équiper (SUIVI P-70, lot 3) : la meilleure tenue d'un héros parmi ce qu'il porte et le sac, selon le
## rôle de sa Voie et sa rangée, panoplies comprises ; jamais de pièce maudite ; un aperçu qui ne change rien,
## puis Valider qui pose la tenue sans perdre ni dupliquer de pièce ; et l'écran du menu Équipe.
## Lancer : godot --headless --path . -s tests/test_auto_equiper.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const AE := preload("res://scripts/systeme/auto_equiper.gd")

var echecs: PackedStringArray = []
var nb := 0
var P
var V
var n := 0
var _zone: Node3D
var m = null


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


## Toutes les pièces (sac + portées) de ces héros : rien ne doit se perdre ni se dupliquer.
func _total(ids: Array) -> Dictionary:
	var t := {}
	for o in P.inventaire:
		t[str(o)] = int(P.inventaire[o])
	for h in ids:
		for em in V.etat(str(h)).equipement:
			var o2 := str(V.etat(str(h)).equipement[em])
			t[o2] = int(t.get(o2, 0)) + 1
	for k in t.keys():
		if int(t[k]) == 0:
			t.erase(k)
	return t


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	Donnees.assurer()
	V = load("res://scripts/systeme/voies.gd")
	P.equipe = ["aren", "kael"]
	P.drapeaux["pacte_fait"] = true
	_donnees()
	_proposer()
	_panoplie()
	_appliquer()
	# L'écran.
	P.equipe = ["aren"]
	V.etat("aren").equipement = {"arme": "epee_fer"}
	P.inventaire = {"epee_bucheronne": 1, "lame_affamee": 1}
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "clairiere"
	_zone = load("res://scenes/zones/clairiere.tscn").instantiate()
	root.add_child(_zone)


func _donnees() -> void:
	var roles := {}
	for v in Donnees.table("voies", "voies"):
		roles[str(Donnees.entree("voies", "voies", v).get("role", ""))] = true
	var r := AE.regles()
	var manque: Array = roles.keys().filter(func(x): return not (r.roles as Dictionary).has(x))
	verifier("Chaque rôle de Voie a ses poids", manque.is_empty(), str(manque))
	var stats_ok: bool = V.STATS.all(func(s): return (r.poids as Dictionary).has(s))
	verifier("Chaque stat de la fiche a un poids", stats_ok)
	verifier("Les deux rangées ont leurs poids", (r.rangees as Dictionary).has("avant") and (r.rangees as Dictionary).has("arriere"))
	verifier("Un rempart (tank) tient plus à la Défense qu'une lame", AE.poids("aren", "defense") > AE.poids("kael", "defense"))
	verifier("Une lame tient plus à l'Attaque qu'un rempart", AE.poids("kael", "attaque") > AE.poids("aren", "attaque"))
	var e: Dictionary = V.etat("aren")
	e.rangee = "arriere"
	var d_arr: float = AE.poids("aren", "defense")
	e.rangee = "avant"
	verifier("En rangée avant, la Défense compte plus qu'en arrière", AE.poids("aren", "defense") > d_arr)


func _proposer() -> void:
	V.etat("aren").equipement = {"arme": "epee_fer"}
	P.inventaire = {"epee_bucheronne": 1, "lame_affamee": 1, "masque_sans_visage": 1, "capuche_cuir": 1}
	var avant_eq: Dictionary = V.etat("aren").equipement.duplicate()
	var avant_sac: Dictionary = P.inventaire.duplicate()
	var pr: Dictionary = AE.proposer("aren")
	verifier("L'aperçu ne change pas l'équipement", V.etat("aren").equipement == avant_eq)
	verifier("L'aperçu ne change pas le sac", P.inventaire == avant_sac)
	verifier("Une meilleure épée du sac est proposée", str(pr.tenue.get("arme", "")) == "epee_bucheronne", str(pr.tenue))
	verifier("Une pièce maudite n'est jamais proposée", not pr.tenue.values().has("lame_affamee") and not pr.tenue.values().has("masque_sans_visage"))
	verifier("Un emplacement vide reçoit une pièce du sac", str(pr.tenue.get("tete", "")) == "capuche_cuir", str(pr.tenue))
	verifier("Le score monte", float(pr.score) > float(pr.score_avant))
	verifier("Les changements listent l'ancienne et la nouvelle pièce", (pr.changements as Array).any(func(c): return c.em == "arme" and c.avant == "epee_fer" and c.apres == "epee_bucheronne"))
	verifier("Les écarts de la fiche sont donnés (ATQ en hausse)", float(pr.deltas.get("attaque", 0.0)) > 0.0, str(pr.deltas))
	# Une seule bague dans le sac : pas dans les deux emplacements d'accessoire.
	V.etat("aren").equipement = {}
	P.inventaire = {"anneau_seve": 1}
	var pr2: Dictionary = AE.proposer("aren")
	var nb_anneaux: int = pr2.tenue.values().filter(func(o): return o == "anneau_seve").size()
	verifier("Une pièce en un exemplaire n'est posée qu'une fois", nb_anneaux == 1, str(pr2.tenue))
	# Deux mains : pas de main gauche.
	V.etat("aren").equipement = {"arme": "epee_fer", "main_gauche": "bouclier_bois"}
	P.inventaire = {"hache_bucheron": 1}
	var pr3: Dictionary = AE.proposer("aren")
	if str(pr3.tenue.get("arme", "")) == "hache_bucheron":
		verifier("Arme à deux mains : la main gauche est libérée", not pr3.tenue.has("main_gauche"))
	else:
		verifier("Arme à deux mains : un rempart garde épée et bouclier", pr3.tenue.get("main_gauche", "") == "bouclier_bois", str(pr3.tenue))


func _panoplie() -> void:
	V.etat("aren").equipement = {"arme": "epee_fer", "main_gauche": "bouclier_bois", "corps": "tunique_lin"}
	P.inventaire = {"pano_ecorce_tete": 1, "pano_ecorce_corps": 1, "pano_ecorce_bouclier": 1, "pano_ecorce_bijou": 1, "capuche_cuir": 1}
	var pr: Dictionary = AE.proposer("aren")
	var n_pano: int = pr.tenue.values().filter(func(o): return str(V.objet(str(o)).get("panoplie", "")) == "pano_ecorce").size()
	verifier("Auto-équiper complète la panoplie à 4 pièces", n_pano == 4, str(pr.tenue))
	# Une panoplie sans son bonus à 4 : le score ne la force pas si une autre pièce vaut plus.
	var deux := 0.0
	var e: Dictionary = V.etat("aren")
	var sauve: Dictionary = e.equipement.duplicate()
	var t4: Dictionary = pr.tenue.duplicate()
	var s4: float = AE.score("aren", t4)
	verifier("score() remet l'équipement comme avant", e.equipement == sauve)
	var t3 := t4.duplicate()
	t3.erase("tete")
	verifier("Retirer une pièce de la panoplie fait baisser le score (bonus à 4 pièces)", AE.score("aren", t3) + deux < s4)


func _appliquer() -> void:
	V.etat("aren").equipement = {"arme": "epee_fer"}
	P.inventaire = {"epee_bucheronne": 1, "capuche_cuir": 1, "baume": 2}
	var total_avant := _total(["aren"])
	var pr: Dictionary = AE.proposer("aren")
	verifier("Valider pose la tenue", AE.appliquer("aren", pr))
	var eq: Dictionary = V.etat("aren").equipement
	verifier("Après validation, l'équipement est la tenue proposée", str(eq.get("arme", "")) == str(pr.tenue.get("arme", "")) and str(eq.get("tete", "")) == str(pr.tenue.get("tete", "")))
	verifier("Aucune pièce perdue ni dupliquée", _total(["aren"]) == total_avant, "%s / %s" % [_total(["aren"]), total_avant])
	verifier("L'ancienne épée retourne au sac", int(P.inventaire.get("epee_fer", 0)) == 1)
	verifier("Une seconde fois : rien à changer", (AE.proposer("aren").changements as Array).is_empty())
	# Le sac a changé depuis l'aperçu : on ne pose rien.
	V.etat("aren").equipement = {"arme": "epee_fer"}
	P.inventaire = {"epee_bucheronne": 1}
	var pr2: Dictionary = AE.proposer("aren")
	P.inventaire.erase("epee_bucheronne")
	verifier("Sac changé depuis l'aperçu : rien n'est posé", not AE.appliquer("aren", pr2) and str(V.etat("aren").equipement.get("arme", "")) == "epee_fer")
	# Deux héros : le second ne prend pas ce que le premier porte.
	P.inventaire = {"epee_bucheronne": 1}
	V.etat("aren").equipement = {"arme": "epee_fer"}
	V.etat("kael").equipement = {}
	AE.appliquer("aren", AE.proposer("aren"))
	var pk: Dictionary = AE.proposer("kael")
	verifier("Un autre héros ne reçoit pas une pièce déjà portée", not pk.tenue.values().has("epee_bucheronne"), str(pk.tenue))


func _process(_d: float) -> bool:
	n += 1
	if n == 10:
		_zone.add_child(preload("res://scripts/menu/menu_equipe.gd").new())
	if n == 20:
		for x in _zone.get_children():
			if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
				m = x
		verifier("Le menu Équipe s'ouvre", m != null)
		if m == null:
			quit(1)
			return true
		m._choisir_onglet(m.ONGLETS.find("Équipement"))
	if n == 22:
		var b := _bouton("auto_equiper")
		verifier("Équipement : le bouton Auto-équiper est là", b != null)
		if b:
			b.pressed.emit()
	if n == 24:
		var lignes: Array = m._contenu.find_children("*", "RichTextLabel", true, false).filter(func(l): return l.has_meta("changement"))
		verifier("Aperçu : une ligne par changement", lignes.size() == 1 and (lignes[0] as RichTextLabel).text.contains("Épée de Souchebrune"), str(lignes.map(func(l): return l.text)))
		verifier("Aperçu : rien n'a encore changé", str(V.etat("aren").equipement.get("arme", "")) == "epee_fer")
		verifier("Aperçu : boutons Valider et Annuler", _bouton("auto_valider") != null and _bouton("auto_annuler") != null)
		_bouton("auto_annuler").pressed.emit()
	if n == 26:
		verifier("Annuler : rien ne change et l'aperçu se ferme", str(V.etat("aren").equipement.get("arme", "")) == "epee_fer" and m._auto_apercu.is_empty() and _bouton("auto_equiper") != null)
		_bouton("auto_equiper").pressed.emit()
	if n == 28:
		_bouton("auto_valider").pressed.emit()
	if n == 30:
		verifier("Valider : la meilleure épée est portée", str(V.etat("aren").equipement.get("arme", "")) == "epee_bucheronne")
		verifier("Valider : la pièce maudite reste au sac", int(P.inventaire.get("lame_affamee", 0)) == 1)
		verifier("Valider : retour à la liste des emplacements", m._auto_apercu.is_empty() and _bouton("auto_equiper") != null)
	if n == 32:
		print("%d tests, %d échec(s)" % [nb, echecs.size()])
		quit(1 if echecs.size() > 0 else 0)
	return false


func _bouton(cle: String) -> Button:
	for b in m._contenu.find_children("*", "Button", true, false):
		if str(b.get_meta("cle", "")) == cle:
			return b
	return null
