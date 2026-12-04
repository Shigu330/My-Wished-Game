extends SceneTree
## Compétences des créatures (SUIVI P-79) : chaque espèce a sa liste par niveau (animaux.json ›
## apprend), plus de tirage au hasard ; un seul soin par bête (celui de son élément) ; une bête
## capturée ou sauvage connaît sa liste jusqu'à son niveau ; rien ne s'oublie (répertoire).
## Avant : souvent trois soins identiques au choix, et une bête capturée sans compétence (jonathan, 30/11).
## Lancer : godot --headless --path . -s tests/test_competences_creatures.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

var echecs: PackedStringArray = []
var nb := 0


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


func _initialize() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	var D = load("res://scripts/systeme/donnees.gd")
	D.assurer()
	P.reinitialiser()
	var Cr = load("res://scripts/creatures/creature.gd")
	var comps: Dictionary = D.table("competences", "competences")
	var animaux: Dictionary = D.table("animaux", "animaux")
	var maxi := int(Cr.reglages().get("max_competences", 6))
	var especes := 0
	for id in animaux:
		var a: Dictionary = animaux[id]
		if a.get("legendaire_unique", false) or Cr.est_unique({"animal": id}):
			continue
		especes += 1
		var liste: Array = Cr.liste_apprentissage(str(id))
		var el := str(a.get("affinite", ""))
		var ids: Array = liste.map(func(x): return x[1])
		var inconnues := ids.filter(func(x): return not comps.has(x) or not comps[x].get("creature", false))
		verifier("%s : une liste d'au moins 6 compétences de créature, toutes connues" % id, liste.size() >= 6 and inconnues.is_empty(), "%d ; %s" % [liste.size(), ", ".join(inconnues)])
		var doublons := ids.filter(func(x): return ids.count(x) > 1 or x in a.get("competences_depart", []))
		verifier("%s : aucune compétence en double (liste et départ)" % id, doublons.is_empty(), ", ".join(doublons))
		var soins := ids.filter(func(x): return str(comps.get(x, {}).get("type", "")) == "soin")
		var soins_autres := soins.filter(func(x): return str(comps[x].get("element", "")) != el)
		verifier("%s : au plus un soin, de son élément" % id, soins.size() <= 1 and soins_autres.is_empty(), ", ".join(soins))
		var de_son_element := ids.filter(func(x): return str(comps.get(x, {}).get("element", "")) == el).size()
		verifier("%s : sa liste tient surtout à son élément (%s)" % [id, el], de_son_element * 2 >= ids.size(), "%d / %d" % [de_son_element, ids.size()])
		var role := str(a.get("role", ""))
		var renforts := ids.filter(func(x): return str(comps.get(x, {}).get("type", "")) in ["effet", "soin"]).size()
		var attaques := ids.filter(func(x): return str(comps.get(x, {}).get("type", "")) == "degats").size()
		verifier("%s (%s) : des attaques et des renforts selon son rôle" % [id, role], attaques >= 2 and renforts >= (3 if role in ["soin", "soutien", "tank"] else 2), "%d attaques, %d renforts" % [attaques, renforts])
		# Bête capturée au niveau 20 : toute sa liste jusqu'au niveau 20, 6 actives au plus.
		var c: Dictionary = Cr.nouvelle(str(id), 20)
		var attendues := ids.filter(func(x): return liste[ids.find(x)][0] <= 20)
		var manque := attendues.filter(func(x): return not x in Cr.repertoire(c))
		verifier("%s niveau 20 : connaît sa liste jusqu'au niveau 20, %d actives" % [id, maxi], manque.is_empty() and c.competences.size() == mini(maxi, Cr.repertoire(c).size()), "manque %s ; %d actives" % [", ".join(manque), c.competences.size()])
	verifier("Toutes les espèces vérifiées", especes >= 21, str(especes))
	# --- Montée de niveau : la compétence prévue, plus de tirage ---
	var r: Dictionary = Cr.nouvelle("loup_gris")
	var prevue: Array = Cr.liste_apprentissage("loup_gris")[0]
	var ev: Array = []
	while int(r.niveau) < int(prevue[0]):
		ev.append_array(Cr.monter_niveau(r))
	var app := ev.filter(func(x): return x.type == "apprendre")
	verifier("Loup niveau %d : apprend %s (sa liste), et rien d'autre" % [prevue[0], prevue[1]], app.size() == 1 and str(app[0].get("id", "")) == prevue[1], str(app))
	verifier("Le tirage au hasard n'existe plus (Creature.propositions)", not Cr.new().has_method("propositions") and not FileAccess.get_file_as_string("res://scripts/combat/arene.gd").contains("Creature.propositions"))
	# --- Répertoire : rien ne s'oublie ---
	var b: Dictionary = Cr.nouvelle("renard_roux", 36)
	var connues: Array = Cr.repertoire(b).duplicate()
	var hors: Array = connues.filter(func(x): return not x in b.competences)
	verifier("Renard niveau 36 : 6 actives, le reste au répertoire", b.competences.size() == maxi and hors.size() == connues.size() - maxi, "%d connues, %d actives" % [connues.size(), b.competences.size()])
	var points_avant: Dictionary = b.points.duplicate()
	var sortante: String = b.competences[0]
	verifier("Activer une compétence du répertoire à la place d'une active", Cr.activer(b, hors[0], sortante) and hors[0] in b.competences and not sortante in b.competences)
	verifier("L'active remplacée reste au répertoire", sortante in Cr.repertoire(b))
	verifier("Changer d'active ne redonne pas de points d'élément", b.points == points_avant, "%s / %s" % [b.points, points_avant])
	verifier("Renvoyer une active au répertoire", Cr.desactiver(b, hors[0]) and not hors[0] in b.competences and hors[0] in Cr.repertoire(b))
	var une: Dictionary = Cr.nouvelle("loup_gris")
	while une.competences.size() > 1:
		Cr.desactiver(une, une.competences[0])
	verifier("Il reste toujours au moins une active", not Cr.desactiver(une, une.competences[0]) and une.competences.size() == 1)
	# Apprendre sans place libre ni remplacement : au répertoire, avec ses points.
	var plein: Dictionary = Cr.nouvelle("tortue", 36)
	var actives: Array = plein.competences.duplicate()
	var pts := float(plein.points.get("vent", 0.0))
	Cr.apprendre(plein, "vent_arriere")
	verifier("Apprise sans place : au répertoire, actives inchangées, points donnés", "vent_arriere" in Cr.repertoire(plein) and plein.competences == actives and float(plein.points.get("vent", 0.0)) > pts)
	# --- Ancienne sauvegarde : rattrapée au chargement ---
	var vieille := {"animal": "cerf_elaphe", "niveau": 17, "xp": 0, "competences": ["charge", "fouet_lianes", "soin_eau"], "points": {"flore": 2.0}, "eveil": "", "forme": {}}
	P.portees = [vieille]
	P._traits_anciennes_creatures()
	var lc: Array = Cr.liste_apprentissage("cerf_elaphe").filter(func(x): return x[0] <= 17).map(func(x): return x[1])
	verifier("Ancienne sauvegarde : la bête connaît sa liste jusqu'à son niveau, rien n'est perdu",
		lc.all(func(x): return x in vieille.repertoire) and "soin_eau" in vieille.repertoire and vieille.competences.size() <= maxi, str(vieille.repertoire))
	P.portees = []
	# --- Combat : capture et bêtes sauvages passent le niveau ---
	verifier("Capture : la bête est créée à son niveau (moteur_combat.gd, C-1 lot 2d)", FileAccess.get_file_as_string("res://scripts/combat/moteur_combat.gd").contains("Creature.nouvelle(cible.animal, int(cible.niveau))"))
	verifier("Bête sauvage : créée à son niveau (composition.gd, C-1 lot 3)", FileAccess.get_file_as_string("res://scripts/combat/composition.gd").contains("Creature.nouvelle(id.get(\"animal\", \"\"), int(id.get(\"niveau\", 1)))"))
	verifier("Oublier quelle compétence ? : détail et comparaison avec la nouvelle (arene.gd)", FileAccess.get_file_as_string("res://scripts/combat/arene.gd").contains("func _comparer_competences("))
	P.reinitialiser()
	print("%d tests, %d échec(s)" % [nb, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
