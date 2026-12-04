## Moteur de combat sans écran (audit du 03/12, C-1 ; plan studio é13 ; SUIVI P-204) : les règles du combat
## (ordre des tours, mise en place, Moral, statuts, effets du début de tour, cibles, bouclier, fin) tournent
## sans aucune scène ni nœud, ainsi que la fusion héros + créature et les dégâts pris pour un allié (lot 2a),
## les actions sans jet : soin, relever, passer, effet (lot 2b), ce qui suit un coup avec les réactions d'éléments (lot 2c),
## le coup lui-même : confusion, dégâts portés, survies, furie, suites, vaincu, jet d'apprivoisement (lot 2d),
## les gardiens : charge, embrasement, repousse, phases, renforts, silence (lot 2e),
## l'IA des combattants joués par le jeu : options, choix, hasard, possession (lot 2f),
## et un combat entier joué par le moteur seul : boucle, Fortune, Blessure grave, objets (lot 3).
## Ce test ne crée pas l'arène : il joue même un petit combat complet avec le moteur seul.
## Lancer : godot --headless --path . -s tests/test_moteur_combat.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne lit que des données : ni sauvegarde ni options (Partie.sans_sauvegarde posé par principe).
extends SceneTree

const Moteur := preload("res://scripts/combat/moteur_combat.gd")
const Combattant := preload("res://scripts/combat/combattant.gd")
const Regles := preload("res://scripts/combat/regles.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")

var ok := 0
var echecs: PackedStringArray = []


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func bete(id: String, camp: String, vit: int, autres := {}) -> RefCounted:
	var d := {"id": id, "nom": id, "camp": camp, "vitesse": vit, "pv_max": 100, "attaque": 20, "defense": 10, "volonte": 0}
	d.merge(autres, true)
	return Combattant.creer(d)


func moteur(liste: Array, graine := 1) -> RefCounted:
	var m = Moteur.new()
	m.combattants = liste
	m.rng.seed = graine
	return m


## Un combat complet avec le moteur seul : chacun frappe d'une Attaque le premier ennemi valide.
func combat_seul(graine: int) -> Dictionary:
	var a := bete("a", "heros", 12)
	var b := bete("b", "heros", 9, {"rangee": "arriere"})
	var x := bete("x", "ennemis", 11)
	var y := bete("y", "ennemis", 8, {"attaque": 25})
	var m = moteur([a, b, x, y], graine)
	m.preparer()
	var attaque: Dictionary = Donnees.entree("competences", "competences", "attaque")
	var tours := 0
	var trace: PackedStringArray = []
	while m.issue() == "" and tours < 500:
		var c = m.prochain()
		c.debut_tour()
		m.effets_debut(c)
		if c.vivant() and not m.sonne(c) and m.statut_bloque(c) == "":
			m.sous_nombre(c)
			var cibles: Array = m.cibles_valides(c, attaque, "ennemis" if c.camp == "heros" else "heros")
			if not cibles.is_empty():
				var cible = cibles[0]
				var res := Regles.resoudre(Regles.prevoir(c, cible, attaque), m.rng)
				var montant: int = int(res.montant) - m.absorber(cible, int(res.montant))
				cible.pv = maxi(0, cible.pv - montant)
				trace.append("%s>%s:%d" % [c.id, cible.id, montant])
				if not cible.vivant():
					m.moral_chute(cible)
		c.fin_tour()
		tours += 1
	return {"issue": m.issue(), "tours": tours, "trace": ",".join(trace)}


## Un combat entier joué par la boucle du moteur (lot 3) : héros et ennemis choisis par l'IA du moteur.
func combat_entier(graine: int) -> Dictionary:
	var a := bete("a", "heros", 12)
	var b := bete("b", "heros", 9, {"rangee": "arriere"})
	var x := bete("x", "ennemis", 11)
	var y := bete("y", "ennemis", 8, {"attaque": 25})
	var m = moteur([a, b, x, y], graine)
	m.competences = Donnees.table("competences", "competences")
	var issue: String = m.jouer(func(_c): return {}, false, 400)
	return {"issue": issue, "actions": m.historique.size(), "trace": str(m.historique.map(func(h): return "%d%s%d" % [h.acteur, h.competence, h.cible]))}


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var nb_noeuds := root.get_child_count()

	# Règle du fichier : le moteur ne touche ni aux nœuds, ni à l'écran, ni au son, et n'attend rien.
	var code := FileAccess.get_file_as_string("res://scripts/combat/moteur_combat.gd")
	var interdits := ["extends Node", "Node3D", "Label", "await ", "_ecrire(", "_bulle(", "Sons.", "get_tree", "create_tween", "noeud"]
	var trouves := interdits.filter(func(t): return code.contains(t))
	verifier("Le moteur n'a ni nœud, ni écran, ni son, ni attente", code.begins_with("extends RefCounted") and trouves.is_empty(), str(trouves))
	var arene := FileAccess.get_file_as_string("res://scripts/combat/arene_base.gd")
	verifier("L'arène garde ses combattants et son hasard dans le moteur", arene.contains("return moteur.combattants")
		and arene.contains("return moteur.rng"))

	# Ordre des tours : le plus rapide ouvre ; la prévision de la barre du haut est le vrai ordre.
	var r := bete("rapide", "heros", 20)
	var l := bete("lent", "ennemis", 10)
	var m = moteur([r, l])
	m.preparer()
	verifier("Jauge de départ = VIT × 10", is_equal_approx(r.jauge, 200.0) and is_equal_approx(l.jauge, 100.0), "%s / %s" % [r.jauge, l.jauge])
	var prevu: Array = m.prevision_tours(6).map(func(x): return x.id)
	var joue: Array = []
	for i in 6:
		joue.append(m.prochain().id)
	verifier("La prévision des 6 prochains tours est le vrai ordre", prevu == joue, "%s / %s" % [prevu, joue])
	verifier("Deux fois plus rapide = deux fois plus de tours", joue.count("rapide") == 4 and joue.count("lent") == 2, str(joue))

	# Attaque surprise : tout le groupe joue avant l'ennemi.
	var h1 := bete("h1", "heros", 5)
	var h2 := bete("h2", "heros", 7)
	var e1 := bete("e1", "ennemis", 30)
	m = moteur([h1, h2, e1])
	var ev: Array = m.preparer(true)
	var ordre: Array = [m.prochain().id, m.prochain().id, m.prochain().id]
	verifier("Attaque surprise : les héros jouent d'abord, même plus lents", ordre[2] == "e1" and ev.any(func(e): return str(e.get("texte", "")).begins_with("Attaque surprise")), str(ordre))

	# Passifs posés au début : Veille (régénération) et Présence (Moral protégé pour l'équipe).
	var g := bete("g", "heros", 10, {"speciaux": {"regen_permanent": 0.05, "presence": 0.2}})
	var g2 := bete("g2", "heros", 10)
	m = moteur([g, g2, bete("e", "ennemis", 10)])
	m.preparer()
	verifier("Veille et Présence posées au début du combat", g.effets.any(func(e): return e.id == "veille")
		and is_equal_approx(g2.reduction_moral, 0.2))

	# Moral : sous-nombre et chute d'un allié.
	var seul := bete("seul", "heros", 10)
	var en1 := bete("en1", "ennemis", 10)
	var en2 := bete("en2", "ennemis", 10)
	m = moteur([seul, en1, en2])
	var perd: bool = m.sous_nombre(seul)
	var garde: bool = m.sous_nombre(en1)
	verifier("Sous-nombre : seul contre deux, −5 de Moral ; le camp nombreux ne perd rien", perd and not garde
		and is_equal_approx(seul.moral, 95.0) and is_equal_approx(en1.moral, 100.0), "%s / %s" % [seul.moral, en1.moral])
	en2.pv = 0
	m.moral_chute(en2)
	verifier("Un combattant tombe : −15 pour ses alliés, +10 pour ses ennemis (100 au plus)", is_equal_approx(en1.moral, 85.0)
		and is_equal_approx(seul.moral, 100.0), "%s / %s" % [en1.moral, seul.moral])

	# Cibles : corps à corps sur la rangée avant, allonge, provocation.
	var av := bete("av", "ennemis", 10)
	var ar := bete("ar", "ennemis", 10, {"rangee": "arriere"})
	var lancier := bete("lancier", "heros", 10, {"speciaux": {"allonge": 1.0}})
	var epee := bete("epee", "heros", 10)
	m = moteur([av, ar, lancier, epee])
	var melee := {"type": "degats", "portee": "melee"}
	verifier("Corps à corps : seule la rangée avant ; l'allonge atteint l'arrière", m.cibles_valides(epee, melee, "ennemis") == [av]
		and m.cibles_valides(lancier, melee, "ennemis").size() == 2 and ar.couvert)
	epee.ajouter_effet({"id": "provoc", "stat": "provoque", "valeur": 1.0, "tours": 2}, false)
	verifier("Provocation : l'ennemi ne peut viser que le provocateur", m.cibles_valides(av, {"type": "degats"}, "heros") == [epee])

	# Bouclier et protection.
	epee.ajouter_effet({"id": "bouclier", "stat": "bouclier", "valeur": 30.0, "tours": 3}, false)
	var a1: int = m.absorber(epee, 20)
	var a2: int = m.absorber(epee, 20)
	verifier("Le bouclier absorbe 20 puis les 10 qui restent, puis disparaît", a1 == 20 and a2 == 10
		and not epee.effets.any(func(e): return e.stat == "bouclier"), "%d %d" % [a1, a2])
	lancier.ajouter_effet({"id": "protege", "stat": "protege", "valeur": 1.0, "tours": 2, "par": "epee"}, false)
	verifier("Protection : le protecteur debout est trouvé", m.protecteur(lancier) == epee)

	# Effets du début de tour : brûlure jusqu'à la chute (événements rendus à l'arène).
	var brule := bete("brule", "heros", 10)
	brule.pv = 5
	brule.ajouter_effet({"id": "brulure", "stat": "brulure", "valeur": 0.1, "tours": 3}, false)
	var allie := bete("allie", "heros", 10)
	m = moteur([brule, allie, bete("e", "ennemis", 10)])
	ev = m.effets_debut(brule)
	verifier("Brûlure : 10 % des PV max perdus, bulle et chute rendues, Moral des alliés touché", brule.pv == 0
		and ev.any(func(e): return e.quoi == "bulle" and e.texte == "−10") and ev.any(func(e): return e.quoi == "tombe")
		and is_equal_approx(allie.moral, 85.0), str(ev.map(func(e): return e.quoi)))

	# Statuts qui font perdre le tour.
	var dort := bete("dort", "heros", 10)
	dort.ajouter_effet({"id": "sommeil", "stat": "sommeil", "valeur": 1.0, "tours": 2}, false)
	var assomme := bete("assomme", "heros", 10)
	assomme.ajouter_effet({"id": "sonne", "stat": "sonne", "valeur": -1.0, "tours": 1}, false)
	m = moteur([dort, assomme])
	verifier("Sommeil : tour perdu ; Sonné : tour perdu une fois, puis l'effet part", m.statut_bloque(dort) == "sommeil"
		and m.sonne(assomme) and not m.sonne(assomme))

	# Fin du combat.
	var hx := bete("hx", "heros", 10)
	var ex := bete("ex", "ennemis", 10)
	m = moteur([hx, ex])
	var i1: String = m.issue()
	ex.pv = 0
	var i2: String = m.issue()
	ex.pv = 10
	hx.enfui = true
	var i3: String = m.issue()
	verifier("Fin : en cours, victoire, défaite", i1 == "" and i2 == "victoire" and i3 == "defaite", "%s/%s/%s" % [i1, i2, i3])

	# Fusion héros + créature (lot 2a) : jauge, fusion, fin de fusion, sans écran.
	var heros := bete("hf", "heros", 10, {"role": "tank"})
	var bete_f := bete("cf", "heros", 10, {"role": "tank", "creature": true, "maitre": "hf"})
	var autre := bete("af", "heros", 10)
	m = moteur([heros, bete_f, autre, bete("ef", "ennemis", 10)])
	var mx := float(m.cfg_fusion().get("max", 100))
	ev = m.gagner_fusion(bete_f, 0.5, "inflige")
	var mi_chemin := float(m.jauge_fusion.get("hf", 0.0))
	var ev_plein: Array = m.gagner_fusion(heros, 10.0, "subi")
	verifier("Jauge de fusion : la créature remplit celle de son héros, « Fusion prête » une fois pleine",
		ev.is_empty() and mi_chemin > 0.0 and mi_chemin < mx and is_equal_approx(float(m.jauge_fusion.hf), mx)
		and ev_plein.any(func(e): return str(e.get("texte", "")) == "Fusion prête") and m.fusion_possible(heros), "%s / %s" % [mi_chemin, ev_plein])
	verifier("Même rôle (tank + tank) : l'aperçu le dit", m.apercu_fusion(heros).get("meme", false) and m.apercu_fusion(heros).cle == "tank+tank")
	var fu: Dictionary = m.fusionner(heros)
	verifier("Fusion : la créature quitte le terrain, le héros porte l'effet, la jauge repart à 0",
		not fu.is_empty() and bete_f.enfui and heros.modificateur("fusion") > 0.0 and m.fusions.has("hf")
		and is_equal_approx(float(m.jauge_fusion.hf), 0.0) and not m.fusion_possible(heros), str(fu.keys()))
	for i in 4:
		heros.fin_tour()
	var finies: Array = m.fusions_finies()
	var fin: Dictionary = m.fin_fusion("hf")
	verifier("Fin de fusion : après sa durée, la créature revient et le héros perd ses effets de fusion",
		finies == ["hf"] and not fin.is_empty() and not bete_f.enfui and not m.fusions.has("hf")
		and not heros.effets.any(func(e): return str(e.get("id", "")).begins_with("fusion")), str(finies))
	# Dégâts pris à la place d'un allié : Lien vital, puis Couverture sous 30 % des PV.
	autre.ajouter_effet({"id": "lien", "stat": "lien", "valeur": 0.5, "tours": 2, "par": "hf"}, false)
	var pv_h: int = heros.pv
	var en: Dictionary = m.encaisser(autre, 40)
	verifier("Lien vital : le lanceur prend la moitié des dégâts de l'allié lié", en.reste == 20 and heros.pv == pv_h - 20
		and en.evenements.size() == 2, str(en))
	autre.effets.clear()
	autre.pv = 20
	heros.speciaux = {"couverture": 0.25}
	var couv: Dictionary = m.encaisser(autre, 40)
	verifier("Couverture : sous 30 % de ses PV, un allié prend une part du coup", couv.reste == 30, str(couv))

	# Actions sans jet (lot 2b) : soin, relever, passer, effet.
	var soigneur := bete("soigneur", "heros", 10)
	var blesse := bete("blesse", "heros", 10)
	blesse.pv = 40
	blesse.ajouter_effet({"id": "poison", "stat": "brulure", "valeur": 0.05, "tours": 3}, false)
	m = moteur([soigneur, blesse, bete("e", "ennemis", 10)])
	var so: Dictionary = m.soigner(soigneur, blesse, {"min": 80})
	ev = m.soin_suite(soigneur, blesse, {"purge_soin": true, "bouclier_pct": 10}, {"min": 80})
	verifier("Soin : 80 PV rendus mais 60 utiles (PV max), purge du poison, bouclier de 10 %", so.soigne == 80 and so.utile == 60
		and blesse.pv == 100 and not blesse.effets.any(func(e): return e.id == "poison")
		and blesse.effets.any(func(e): return e.stat == "bouclier" and is_equal_approx(float(e.valeur), 10.0)), str(so))
	blesse.ajouter_effet({"id": "soins_moins", "stat": "soins_recus", "valeur": -0.5, "tours": 2}, false)
	blesse.pv = 10
	verifier("Soins reçus −50 % : un soin de 40 rend 20", int(m.soigner(soigneur, blesse, {"min": 40}).soigne) == 20)
	var tombe := bete("tombe", "heros", 10)
	tombe.pv = 0
	tombe.moral = 10.0
	tombe.ajouter_effet({"id": "brule", "stat": "brulure", "valeur": 0.1, "tours": 3}, false)
	tombe.ajouter_effet({"id": "blessure_x", "stat": "attaque", "valeur": -0.1, "tours": 99, "blessure": true}, false)
	m.combattants.append(tombe)
	verifier("Relever : l'allié à terre est une cible valide", m.cibles_valides(soigneur, {"cible": "allie_ko", "type": "relever"}, "heros") == [tombe])
	m.relever(tombe, {"pv_pct": 30})
	verifier("Relever : 30 % des PV, Moral 50 au moins, effets retirés sauf ses blessures", tombe.pv == 30 and is_equal_approx(tombe.moral, 50.0)
		and tombe.effets.size() == 1 and tombe.effets[0].has("blessure"))
	verifier("Passer : garde la moitié de sa jauge", is_equal_approx(m.passer(soigneur, {}), 0.5) and is_equal_approx(soigneur.jauge, 500.0))
	var ami := bete("ami", "heros", 10)
	var lanceur := bete("lanceur", "heros", 10, {"speciaux": {"buffs_plus": 1}})
	m = moteur([lanceur, ami, bete("e", "ennemis", 10)])
	var ef: Dictionary = m.appliquer_effet(lanceur, ami, {"effets": [{"id": "garde", "stat": "protege", "valeur": 1.0, "tours": 2}], "moral": -20.0})
	var pose: Array = ami.effets.filter(func(e): return e.id == "garde")
	verifier("Effet : protection posée par le lanceur, durée +1 (passif), Moral −20, bulles rendues", pose.size() == 1
		and str(pose[0].par) == "lanceur" and int(pose[0].tours) == 3 and is_equal_approx(ami.moral, 80.0)
		and ef.textes.size() == 2 and ef.evenements.any(func(e): return e.quoi == "bulle_effet"), str(ef.textes))

	# Après un coup et réactions d'éléments (lot 2c).
	var pyro := bete("pyro", "heros", 10, {"magie": 30})
	var cible_r := bete("cible_r", "ennemis", 10, {"pv_max": 300, "resistance": 5})
	var voisin := bete("voisin", "ennemis", 10, {"pv_max": 300})
	m = moteur([pyro, cible_r, voisin])
	m.apres_coup_b(pyro, cible_r, {"element": "feu"}, 20)
	verifier("Un coup de Feu laisse sa trace sur la cible", m.trace_de(cible_r) == "feu")
	ev = m.apres_coup_b(pyro, cible_r, {"element": "vent"}, 40)
	verifier("Vent sur une cible marquée Feu : Brasier, la trace s'efface, la rangée brûle (moitié des dégâts)",
		m.trace_de(cible_r) == "" and voisin.pv == 300 - 20 and ev.any(func(e): return str(e.get("texte", "")) == "Brasier !")
		and ev.any(func(e): return e.quoi == "son"), str(voisin.pv))
	var epineux := bete("epineux", "ennemis", 10)
	epineux.ajouter_effet({"id": "epines", "stat": "renvoi", "valeur": 0.5, "tours": 3}, false)
	var brute := bete("brute", "heros", 10)
	brute.pv = 10
	var soutien := bete("soutien", "heros", 10)
	soutien.pv = 50
	m = moteur([brute, soutien, epineux])
	m.apres_coup_a(brute, epineux, {"portee": "melee", "drain": 0.5, "drain_vers": "allie"}, 40)
	# 10 PV − 20 d'épines = 1 PV (les épines ne tuent pas) ; puis le Drain (20) va au plus blessé : lui-même (1 %).
	verifier("Épines : 20 renvoyés sans tuer (1 PV) ; Drain vers l'allié le plus blessé", brute.pv == 21 and soutien.pv == 50,
		"%d / %d" % [brute.pv, soutien.pv])
	var riposteur := bete("riposteur", "ennemis", 10, {"attaque": 200})
	riposteur.ajouter_effet({"id": "rip", "stat": "riposte", "valeur": 1.0, "tours": 3}, false)
	var fragile := bete("fragile", "heros", 10)
	fragile.pv = 5
	var allie_f := bete("allie_f", "heros", 10)
	m = moteur([fragile, allie_f, riposteur])
	ev = m.apres_coup_a(fragile, riposteur, {"portee": "melee"}, 10)
	verifier("Riposte : l'attaquant tombe, son équipe perd du Moral, il disparaît", not fragile.vivant()
		and ev.any(func(e): return e.quoi == "cache") and allie_f.moral < 100.0)
	var dormeur := bete("dormeur", "ennemis", 10)
	dormeur.ajouter_effet({"id": "sommeil", "stat": "sommeil", "valeur": 1.0, "tours": 3}, false)
	m = moteur([pyro, dormeur])
	ev = m.apres_coup_b(pyro, dormeur, {"effets_cible": [{"id": "lent", "stat": "vitesse", "valeur": -0.2, "tours": 2}]}, 10)
	verifier("Un coup réveille la cible et pose ses effets (Lenteur)", dormeur.modificateur("sommeil") <= 0.0
		and dormeur.effets.any(func(e): return e.id == "lent") and ev.any(func(e): return e.quoi == "bulle_effet"))

	# Lot 2d : le coup lui-même et l'apprivoisement.
	var P = load("res://scripts/systeme/partie.gd")
	var attaque_c: Dictionary = Donnees.entree("competences", "competences", "attaque")
	var confus := bete("confus", "heros", 10)
	confus.ajouter_effet({"id": "confusion", "stat": "confusion", "valeur": 1.0, "tours": 99}, false)
	var visee := bete("visee", "ennemis", 10)
	var autre_c := bete("autre_c", "heros", 10)
	m = moteur([confus, visee, autre_c], 7)
	var detournes := 0
	for i in 400:
		if not m.confusion(confus, attaque_c, visee).evenements.is_empty():
			detournes += 1
	var chance_c := float(m.regles_statuts().get("confusion_chance", 40))
	verifier("Confusion : la vraie chance affichée (%d %%) est tenue sur 400 coups" % int(chance_c),
		absf(detournes / 4.0 - chance_c) < 8.0, str(detournes))
	var m_a = moteur([confus, visee, autre_c], 99)
	var m_b = moteur([confus, visee, autre_c], 99)
	var suite_a: PackedStringArray = []
	var suite_b: PackedStringArray = []
	for i in 20:
		suite_a.append(str(m_a.confusion(confus, attaque_c, visee).cible.id))
		suite_b.append(str(m_b.confusion(confus, attaque_c, visee).cible.id))
	verifier("Confusion : même graine, mêmes cibles", suite_a == suite_b)
	var frappe := bete("frappe", "heros", 10)
	var cible_d := bete("cible_d", "ennemis", 10)
	m = moteur([frappe, cible_d])
	var coup: Dictionary = m.porter_coup(frappe, cible_d, {"nourrit": false}, {"montant": 30, "critique": false})
	verifier("Un coup qui porte : 30 dégâts, cas « coup »", coup.cas == "coup" and int(coup.montant) == 30 and cible_d.pv == 70)
	var heros_d := bete("heros_d", "heros", 10)
	P.dieu = true
	coup = m.porter_coup(cible_d, heros_d, {"nourrit": false}, {"montant": 30, "critique": false})
	P.dieu = false
	verifier("Mode dieu : aucun dégât pour un héros", coup.cas == "dieu" and heros_d.pv == 100)
	heros_d.pv = 80
	coup = m.porter_coup(cible_d, heros_d, {"nourrit": true}, {"montant": 30, "critique": false})
	verifier("L'élément nourrit : +PV (plafonnés) et action suivante renforcée", coup.cas == "nourrit" and heros_d.pv == 100
		and heros_d.effets.any(func(e): return e.stat == "nourri"))
	heros_d.ajouter_effet({"id": "citadelle", "stat": "invulnerable", "valeur": 1, "tours": 2}, false)
	coup = m.porter_coup(cible_d, heros_d, {"nourrit": false}, {"montant": 500, "critique": false})
	verifier("Citadelle : intouchable", coup.cas == "intouchable" and heros_d.pv == 100)
	var tenace := bete("tenace", "ennemis", 10)
	tenace.speciaux = {"tenir_bon": 1.0}
	m = moteur([frappe, tenace])
	m.porter_coup(frappe, tenace, {"nourrit": false}, {"montant": 500, "critique": false})
	var une_fois: bool = tenace.pv == 1
	m.porter_coup(frappe, tenace, {"nourrit": false}, {"montant": 500, "critique": false})
	verifier("Tenir bon : 1 PV une seule fois par combat", une_fois and not tenace.vivant(), str(tenace.pv))
	var ours := bete("ours", "ennemis", 10)
	ours.speciaux = {"furie": 1.0}
	m = moteur([frappe, ours])
	coup = m.porter_coup(frappe, ours, {"nourrit": false}, {"montant": 60, "critique": false})
	m.porter_coup(frappe, ours, {"nourrit": false}, {"montant": 500, "critique": false})
	verifier("Furie (Bjarki) sous 50 % : ATQ +30 %, et l'Égide le garde à 1 PV", ours.pv == 1
		and ours.effets.any(func(e): return e.id == "furie") and coup.evenements.any(func(e): return str(e.get("texte", "")) == "Furie"), str(ours.pv))
	var cible_s := bete("cible_s", "ennemis", 10)
	var lanceur_s := bete("lanceur_s", "heros", 10)
	m = moteur([lanceur_s, cible_s])
	m.suites_coup(lanceur_s, cible_s, {"effets_soi": [{"id": "elan", "stat": "attaque", "valeur": 0.1, "tours": 2}]}, 40, true)
	verifier("Suites d'un critique : la cible perd 5 de Moral, le lanceur_s prend ses effets sur soi",
		cible_s.moral == 95.0 and lanceur_s.effets.any(func(e): return e.id == "elan"), str(cible_s.moral))
	var seuil_b := float(Donnees.valeur("blessures", "seuil_pct", 25))
	verifier("Blessure grave possible : seulement sur un critique ennemi au-delà du seuil (%d %%)" % int(seuil_b),
		m.blessure_possible(lanceur_s, cible_s, int(seuil_b) + 1, true) and not m.blessure_possible(lanceur_s, cible_s, int(seuil_b) + 1, false)
		and not m.blessure_possible(lanceur_s, cible_s, int(seuil_b) - 1, true) and not m.blessure_possible(lanceur_s, lanceur_s, 90, true))
	var affame := bete("affame", "heros", 10)
	affame.speciaux = {"faim": 0.2, "second_souffle": 300.0}
	affame.pv = 50
	var proie := bete("proie", "ennemis", 10)
	var compagne := bete("compagne", "ennemis", 10)
	m = moteur([affame, proie, compagne])
	proie.pv = 0
	ev = m.vaincu(affame, proie)
	verifier("Vaincu : Faim (+20 % des PV), Second souffle (+300 de jauge), Moral des alliés de la proie en baisse",
		affame.pv == 70 and affame.jauge == 300.0 and compagne.moral < 100.0 and ev.size() == 2, "%d / %.0f" % [affame.pv, affame.jauge])
	m = moteur([affame, proie], 5)
	verifier("Apprivoiser : 100 % réussit toujours, 0 % jamais", m.jet_capture({"touche": 100.0}) and not m.jet_capture({"touche": 0.0}))

	# Lot 2e : les gardiens.
	var comps_toutes: Dictionary = Donnees.table("competences", "competences")
	var gard := bete("gard", "ennemis", 10, {"pv_max": 1000, "competences": ["attaque", "coup_lourd"],
		"gardien": {"charge": {"premier": 2, "tous_les": 3, "element": "feu", "mult": 2.0, "part": 0.1}, "embrasement": {"apres_tours": 2, "bonus_par_tour": 0.1},
			"phases": [{"nom": "Une", "repousse": 0.05}, {"nom": "Deux", "seuil": 0.5, "competences": ["attaque"], "regles": {"cible_rangee": "avant"}}]}})
	var heros_g := bete("heros_g", "heros", 10)
	var arriere_g := bete("arriere_g", "heros", 10, {"rangee": "arriere"})
	m = moteur([heros_g, arriere_g, gard])
	m.competences = comps_toutes
	var prem: Dictionary = m.charge_gardien(gard)
	var deux: Dictionary = m.charge_gardien(gard)
	var trois: Dictionary = m.charge_gardien(gard)
	verifier("Charge du gardien : rien au 1er tour, il charge au 2e (seuil = 10 % des PV, élément affiché), et la charge part au 3e",
		prem.is_empty() and deux.has("charge") and int(deux.charge.seuil) == 100 and str(deux.charge.element) == "feu"
		and trois.has("dechaine") and not gard.has_meta("charge"), str([prem, deux.keys(), trois.keys()]))
	m.charge_gardien(gard)
	m.charge_gardien(gard)
	var recharge: Dictionary = m.charge_gardien(gard)
	var brisee_eau: bool = m.suivre_charge(gard, {"element": "eau"}, 500)
	var brisee_peu: bool = m.suivre_charge(gard, {"element": "feu"}, 60)
	var brisee: bool = m.suivre_charge(gard, {"element": "feu"}, 60)
	verifier("Charge brisée : seuls les dégâts de l'élément affiché comptent, cumulés ; le gardien est sonné, compté pour l'Écho",
		recharge.has("charge") and not brisee_eau and not brisee_peu and brisee and gard.modificateur("sonne") != 0.0 and m.charges_brisees == 1)
	verifier("Embrasement : seuil selon la Vitesse (2 tours à VIT 10), puis +10 % d'ATQ et de Magie par tour",
		m.seuil_embrasement(gard) == 2 and m.embraser(gard).is_empty() and m.embraser(gard).is_empty() and not m.embraser(gard).is_empty()
		and gard.effets.any(func(e): return str(e.get("id", "")) == "embrasement_attaque") and m.embrase(gard))
	var gard2 := bete("gard2", "ennemis", 10, {"pv_max": 1000, "gardien": {"phases": [{"nom": "Une", "repousse": 0.05, "regles": {"coupe_repousse": {"alterations": true}}}]}})
	m = moteur([heros_g, gard2])
	m.competences = comps_toutes
	gard2.pv = 500
	var rep: Dictionary = m.repousse(gard2)
	gard2.ajouter_effet({"id": "saigne", "stat": "pv_tour", "valeur": -0.02, "tours": 3, "saignement": true}, false)
	var rep_coupee: Dictionary = m.repousse(gard2)
	verifier("Repousse : +5 % des PV max (solo), coupée par un saignement", int(rep.gain) == 50 and gard2.pv == 550
		and str(rep_coupee.coupee) == "il saigne", str([rep, rep_coupee]))
	m = moteur([heros_g, arriere_g, gard])
	m.competences = comps_toutes
	gard.phase = 0
	gard.pv = 400
	var franchies: Array = m.phases_franchies()
	var opts: Array = m.filtrer_cibles_regles(gard, [{"id": "attaque", "cible": heros_g}, {"id": "attaque", "cible": arriere_g}])
	verifier("Phase franchie sous son seuil : nouvelles compétences, règle « rangée avant seule »", franchies.size() == 1 and gard.phase == 1
		and gard.competences == ["attaque"] and opts.size() == 1 and opts[0].cible == heros_g)
	var renforts: Array = m.ajouter_renforts(gard, [{"id": "r1", "nom": "Racine", "pv_max": 30}, {"id": "r2", "nom": "Racine", "pv_max": 30}])
	verifier("Renforts : ajoutés au combat dans le camp du gardien, rangée avant, nommés A et B", renforts.size() == 2
		and m.combattants.has(renforts[1]) and renforts[0].camp == "ennemis" and renforts[0].invocation and renforts[1].nom == "Racine B")
	var muet := bete("muet", "heros", 10)
	muet.ajouter_effet({"id": "silence", "stat": "silence", "valeur": 1.0, "tours": 2}, false)
	var sort_magique := ""
	for id in comps_toutes:
		if comps_toutes[id].get("type", "") == "degats" and comps_toutes[id].get("nature", "") == "magique":
			sort_magique = str(id)
			break
	verifier("Silence : bloque un sort magique, jamais l'Attaque ni Défendre", m.silence_bloque(muet, sort_magique)
		and not m.silence_bloque(muet, "attaque") and not m.silence_bloque(muet, "defendre"), sort_magique)

	# Lot 2f : l'IA des combattants joués par le jeu.
	var loup_ia := bete("loup_ia", "ennemis", 10, {"competences": ["attaque", "defendre", "passer"]})
	var h1_ia := bete("h1_ia", "heros", 10)
	var h2_ia := bete("h2_ia", "heros", 10)
	m = moteur([h1_ia, h2_ia, loup_ia], 3)
	m.competences = comps_toutes
	var opts_ia: Array = m.options_ia(loup_ia)
	verifier("Options de l'IA : chaque compétence sur chaque cible valide, jamais « passer »",
		opts_ia.filter(func(o): return o.id == "attaque").size() == 2 and not opts_ia.any(func(o): return o.id == "passer")
		and opts_ia.any(func(o): return o.id == "defendre" and o.cible == loup_ia), str(opts_ia.map(func(o): return "%s>%s" % [o.id, o.cible.id])))
	var choix_ia: Dictionary = m.choisir_ia(loup_ia)
	verifier("L'IA choisit une action parmi ses options", not choix_ia.is_empty() and opts_ia.any(func(o): return o.id == choix_ia.id and o.cible == choix_ia.cible))
	var g_ia := bete("g_ia", "ennemis", 10, {"competences": ["attaque", "defendre"], "gardien": {"phases": [{"nom": "Une"}]}})
	g_ia.set_meta("action_entree", "defendre")
	m = moteur([h1_ia, g_ia], 3)
	m.competences = comps_toutes
	var entree: Dictionary = m.choisir_ia(g_ia)
	verifier("Première action d'une phase : jouée une fois, puis l'IA choisit seule", str(entree.get("id", "")) == "defendre" and not g_ia.has_meta("action_entree"))
	var ma = moteur([h1_ia, h2_ia, loup_ia], 11)
	var mb = moteur([h1_ia, h2_ia, loup_ia], 11)
	ma.competences = comps_toutes
	mb.competences = comps_toutes
	var hasard_a: PackedStringArray = []
	var hasard_b: PackedStringArray = []
	for i in 15:
		var xa: Dictionary = ma.choix_aleatoire(loup_ia)
		var xb: Dictionary = mb.choix_aleatoire(loup_ia)
		hasard_a.append("%s>%s" % [xa.id, xa.cible.id])
		hasard_b.append("%s>%s" % [xb.id, xb.cible.id])
	verifier("Choix au hasard (possession, confusion) : tiré avec la graine du combat, rejouable", hasard_a == hasard_b)
	var possede := bete("possede", "heros", 10)
	possede.speciaux = {"possede": 30.0}
	m = moteur([possede, loup_ia], 4)
	var nb_poss := 0
	for i in 400:
		if m.possession(possede).possede:
			nb_poss += 1
	verifier("Possession : la vraie chance affichée (30 %) est tenue sur 400 tours", absf(nb_poss / 4.0 - 30.0) < 7.0, str(nb_poss))

	# Lot 3 : un combat entier joué par le moteur (boucle, IA, Fortune, Blessure grave, objets).
	var h_fo := bete("h_fo", "heros", 10)
	var cr_fo := bete("cr_fo", "heros", 10, {"creature": true, "maitre": "h_fo"})
	var en_fo := bete("en_fo", "ennemis", 10)
	m = moteur([h_fo, cr_fo, en_fo])
	m.preparer_fortune()
	verifier("Fortune : 1 point par héros, partagé avec sa créature, dépensé une fois", m.fortune.get("h_fo", 0) == 1
		and m.proprio_fortune(cr_fo) == "h_fo" and m.fortune_auto(cr_fo) and not m.fortune_auto(h_fo) and m.proprio_fortune(en_fo) == "")
	var bless_g := bete("bless_g", "heros", 10)
	m = moteur([bless_g], 6)
	var id_bl: String = m.tirer_blessure()
	var bl: Dictionary = m.appliquer_blessure(bless_g, id_bl)
	verifier("Blessure grave : tirée dans blessures.json, ses effets restent (marqués), −10 de Moral", id_bl != ""
		and bless_g.blessures().has(id_bl) and bless_g.moral == 90.0 and float(bl.pct) > 0.0, id_bl)
	var soigne := bete("soigne", "heros", 10)
	soigne.pv = 20
	m = moteur([soigne])
	var eo: Dictionary = m.effet_objet(soigne, {"soin_pct": 30}, soigne)
	verifier("Objet : un Baume (30 % des PV max) soigne sans écran", soigne.pv == 50 and not (eo.textes as PackedStringArray).is_empty(), str(soigne.pv))
	var bombe_c := bete("bombe_c", "ennemis", 10, {"elements": ["flore"]})
	bombe_c.pv = 5
	var voisin_b := bete("voisin_b", "ennemis", 10)
	m = moteur([soigne, bombe_c, voisin_b])
	m.effet_objet(soigne, {"bombe": {"element": "feu", "degats": 10}}, bombe_c)
	verifier("Objet : la bombe frappe la rangée de la cible (Feu ×2 sur la Flore), et la cible tombe", not bombe_c.vivant() and voisin_b.pv == 90, str(voisin_b.pv))
	var fin_a := combat_entier(77)
	var fin_b := combat_entier(77)
	verifier("Combat entier joué par le moteur (boucle, IA des deux camps) : il se termine", fin_a.issue != "" and fin_a.actions > 0, str(fin_a))
	verifier("Combat entier : même graine, même combat, action pour action", fin_a.trace == fin_b.trace and fin_a.issue == fin_b.issue)

	# Un combat complet, moteur seul, rejouable à l'identique avec la même graine.
	var c1 := combat_seul(42)
	var c2 := combat_seul(42)
	verifier("Un combat complet tourne avec le moteur seul et se termine", c1.issue != "" and c1.tours < 500, str(c1))
	verifier("Même graine, même combat (rejouable pour le jeu en ligne)", c1.trace == c2.trace and c1.issue == c2.issue)
	verifier("Aucun nœud créé pendant tout le test", root.get_child_count() == nb_noeuds)

	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
