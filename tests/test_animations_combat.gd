extends SceneTree
## Gestes de combat des héros (SUIVI P-48) : la table donnees/animations_combat.json ne nomme que des
## animations de la bibliothèque UAL1, chaque famille d'arme a son geste, et dans une vraie arène le héros
## joue le bon geste pour une attaque à l'arme, un sort, un coup reçu, une esquive et un K.O.
## Sans les modèles Git LFS (copie du cloud), les tests qui demandent le modèle du héros sont « SAUTÉS ».
## Lancer : godot --headless --path . -s tests/test_animations_combat.gd
## Affiche chaque test « OK », « ÉCHEC » ou « SAUTÉ », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9).

const UAL := "res://assets/animations/UAL1_Standard.glb"

var ok := 0
var sautes := 0
var echecs: PackedStringArray = []
var P
var D


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func sauter(nom: String) -> void:
	sautes += 1
	print("SAUTÉ  " + nom + "  (modèles Git LFS absents)")


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	D = load("res://scripts/systeme/donnees.gd")
	D.assurer()
	load("res://scripts/combat/elements.gd").charger()
	P.reinitialiser()
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("ÉCHEC  garde-fou : test interrompu au bout de 120 s")
		quit(1))
	_derouler.call_deferred()


func _noms_table() -> Array:
	return load("res://scripts/monde/personnages.gd").anims_combat()


func _derouler() -> void:
	# 1. La table ne nomme que des animations de la bibliothèque.
	var noms: Array = _noms_table()
	var connues: Array = []
	var ual_ok := ResourceLoader.exists(UAL) and not FileAccess.get_file_as_string(UAL).begins_with("version https://git-lfs")
	if ual_ok:
		var s = load(UAL)
		if s:
			var inst: Node = s.instantiate()
			for ap in inst.find_children("*", "AnimationPlayer", true, false):
				connues.append_array(Array((ap as AnimationPlayer).get_animation_list()))
			inst.free()
	if connues.is_empty():
		sauter("Chaque geste de la table existe dans UAL1")
	else:
		var absents: Array = noms.filter(func(n): return not n in connues)
		verifier("Chaque geste de la table (%d) existe dans la bibliothèque UAL1" % noms.size(), noms.size() >= 6 and absents.is_empty(), str(absents))
	# 2. Chaque famille d'arme a son geste (ou celui par défaut).
	var attaque: Dictionary = D.table("animations_combat", "attaque")
	var familles: Dictionary = load("res://scripts/systeme/voies.gd").NOMS_FAMILLES
	var sans: Array = []
	for f in familles:
		if not attaque.has(f) and not attaque.has("defaut"):
			sans.append(f)
	verifier("Chaque famille d'arme (%d) a son geste d'attaque" % familles.size(), sans.is_empty() and attaque.has("poings") and attaque.has("defaut"), str(sans))
	verifier("Sort, coup reçu, esquive et K.O. ont leur geste",
		str(D.valeur("animations_combat", "sort", "")) != "" and not str(D.valeur("animations_combat", "coup_recu", "")).is_empty()
		and str(D.valeur("animations_combat", "esquive", "")) != "" and str(D.valeur("animations_combat", "ko", "")) != "")
	# 3. Dans une vraie arène : Kael (épée) joue le bon geste.
	P.equipe = ["kael"]
	P.combat_groupe = "sangliers_sauvages"
	var arene = load("res://scenes/combat/arene.tscn").instantiate()
	root.add_child(arene)
	for i in 8:
		await process_frame
	var kael = null
	for x in arene.combattants:
		if x.camp == "heros" and not x.creature:
			kael = x
	var a_modele: bool = kael != null and kael.noeud != null and kael.noeud.has_meta("modele") and load("res://scripts/monde/personnages.gd").animations_de(kael.noeud.get_meta("modele")) != null
	var cas := [["Attack", "attaque à l'arme"], ["Sort", "sort"], ["Hit", "coup reçu"], ["Esquive", "esquive"], ["Death", "K.O."]]
	for c in cas:
		if not a_modele:
			sauter("Kael en arène : %s" % c[1])
			continue
		var attendu: String = arene.geste_de(kael, c[0])
		var joue: bool = arene._animer(kael, c[0], false)
		var lecteur: AnimationPlayer = load("res://scripts/monde/personnages.gd").animations_de(kael.noeud.get_meta("modele"))
		verifier("Kael en arène : %s → %s" % [c[1], lecteur.current_animation if lecteur else "?"],
			joue and attendu != "" and lecteur.current_animation == str(kael.noeud.get_meta("geste")) and lecteur.has_animation(attendu), attendu)
	if a_modele:
		var arme := str(load("res://scripts/systeme/voies.gd").objet(str(load("res://scripts/systeme/voies.gd").etat("kael").equipement.get("arme", ""))).get("equipement", {}).get("famille", "poings"))
		var att = attaque.get(arme, attaque.get("defaut"))
		var attendus: Array = att if att is Array else [att]
		verifier("L'attaque suit l'arme de Kael (%s → %s)" % [arme, str(attendus)], arene.geste_de(kael, "Attack") in attendus, arene.geste_de(kael, "Attack"))
	else:
		sauter("L'attaque suit l'arme de Kael")
	arene.queue_free()
	await process_frame
	# P-147 (AU-13) : au repos (Idle), le héros se tient droit, tête relevée (avant : tête à 29° de la verticale).
	var Pe = load("res://scripts/monde/personnages.gd")
	var m: Node3D = Pe.creer(Pe.apparence_combattant("kael"), false, "kael")
	var lecteur_m: AnimationPlayer = Pe.animations_de(m) if m else null
	if m == null or lecteur_m == null or not lecteur_m.has_animation("Idle"):
		sauter("Au repos, Kael se tient droit (buste et tête)")
		if m:
			m.free()
	else:
		root.add_child(m)
		lecteur_m.play("Idle")
		for i in 20:
			await process_frame
		var sq: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
		var mes: Dictionary = load("res://tests/outil_posture.gd").mesurer(sq)
		verifier("Au repos, Kael se tient droit : buste à %s°, tête à %s° de la verticale (avant : 29°)" % [str(mes.buste), str(mes.tete)],
			float(mes.buste) < 8.0 and float(mes.tete) < 18.0, str(mes))
		m.queue_free()
		await process_frame
	print("\n%d tests, %d échec(s), %d sauté(s)." % [ok + echecs.size(), echecs.size(), sautes])
	quit(1 if echecs.size() > 0 else 0)
