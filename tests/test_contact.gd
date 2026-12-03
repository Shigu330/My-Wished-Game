## Contact = combat (SUIVI P-89) : un monstre collé au héros lance toujours le combat. Le contact d'un ennemi de la
## carte qui arrive pendant le répit d'après combat (ou un dialogue) n'est plus perdu : le combat part dès que c'est
## permis, si le héros le touche encore. Une grande bête (ours, loup, taureau) touche le héros à la taille de son corps.
## Lancer : godot --headless --path . -s tests/test_contact.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde).
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []
var P
var zone
var heros
var etape := 0
var images := 0
var loin: Area3D
var pres: Area3D
var depart := Vector3.ZERO
var corps_ennemi: Node3D


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.sans_rencontres = false
	_tests_faune()


## Faune : distance de contact selon la taille du corps de la bête.
func _tests_faune() -> void:
	var F = load("res://scripts/monde/faune.gd")
	var petite := Node3D.new()
	var m1 := MeshInstance3D.new()
	var b1 := BoxMesh.new()
	b1.size = Vector3(0.4, 0.3, 0.6)
	m1.mesh = b1
	petite.add_child(m1)
	var grande := Node3D.new()
	var m2 := MeshInstance3D.new()
	var b2 := BoxMesh.new()
	b2.size = Vector3(1.2, 1.6, 3.0)
	m2.mesh = b2
	grande.add_child(m2)
	var d1: float = F.demi_longueur(petite, petite)
	var d2: float = F.demi_longueur(grande, grande)
	verifier("Demi-longueur d'une petite bête (0,6 m de long) : 0,3 m", is_equal_approx(d1, 0.3), str(d1))
	verifier("Demi-longueur d'une grande bête (3 m de long) : 1,5 m", is_equal_approx(d2, 1.5), str(d2))
	verifier("Petite bête : contact à 1,1 m au moins (comme avant)", clampf(d1 + F.RAYON_HEROS, F.CONTACT, 2.6) == F.CONTACT)
	verifier("Grande bête : contact au bord de son corps (1,9 m)", is_equal_approx(clampf(d2 + F.RAYON_HEROS, F.CONTACT, 2.6), 1.9))
	verifier("La faune utilise la distance de contact de la bête", load("res://scripts/monde/faune.gd").source_code.contains("ecart.length() < contact"))
	petite.free()
	grande.free()


func _process(_d: float) -> bool:
	images += 1
	match etape:
		0:
			# Une zone sauvage dans l'arbre (avec son vrai héros) et deux zones de contact : une sur lui, une loin.
			zone = load("res://scripts/monde/zones/sauvage.gd").new()
			root.add_child(zone)
			heros = zone.heros
			pres = _zone_contact(heros.global_position)
			loin = _zone_contact(heros.global_position + Vector3(20, 0, 0))
			P.combat_ennemi = ""
			depart = heros.global_position
			# P-118 : un ennemi de la carte à 3 m devant le héros, pendant le répit ; le héros marche vers lui.
			P.repit_jusqu = Time.get_ticks_msec() + 60000
			zone._ajouter_ennemi("test_corps", zone.to_local(depart + Vector3(0, 0, -3)), "flore_cerfs")
			etape = 10
			images = 0
		10:
			if images < 5:
				return false
			corps_ennemi = null
			for n in zone.get_children():
				if n.has_meta("id_ennemi") and str(n.get_meta("id_ennemi")) == "test_corps":
					corps_ennemi = n
			verifier("P-118 : l'ennemi de la carte a un corps solide", corps_ennemi != null and corps_ennemi.get_node_or_null("Corps") is AnimatableBody3D)
			if corps_ennemi == null:
				_fin()
				return false
			if corps_ennemi.has_meta("ronde"):
				corps_ennemi.get_meta("ronde").kill()
			heros.regarder_vers(corps_ennemi.global_position - heros.global_position)
			Input.action_press("haut")
			etape = 11
			images = 0
		11:
			if images < 90:
				return false
			Input.action_release("haut")
			var e: Vector3 = corps_ennemi.global_position - heros.global_position
			e.y = 0.0
			var r: float = (corps_ennemi.get_node("Corps").get_child(0).shape as CylinderShape3D).radius
			verifier("P-118 : pendant le répit, le héros reste au bord du corps (pas de traversée)", e.length() >= r + 0.3, "%.2f m, rayon %.2f" % [e.length(), r])
			verifier("P-118 : pendant le répit, pas de combat malgré le contact", P.combat_ennemi == "" and not heros.bloque, P.combat_ennemi)
			var zc: Area3D = null
			for c in corps_ennemi.get_children():
				if c is Area3D:
					zc = c
			verifier("P-118 : au bord du corps, le héros est bien dans la zone de contact", zc != null and zc.overlaps_body(heros))
			corps_ennemi.queue_free()
			heros.global_position = depart
			heros.velocity = Vector3.ZERO
			P.repit_jusqu = 0
			etape = 1
			images = 0
		1:
			# Sans répit : un ennemi loin du héros ne lance rien, et ne reste pas en attente.
			if images < 3:
				return false
			zone._contact_ennemi(loin.get_parent(), loin, "test_loin", "flore_cerfs")
			etape = 2
			images = 0
		2:
			if images < 5:
				return false
			verifier("L'ennemi loin du héros ne lance rien", P.combat_ennemi == "" and not heros.bloque, P.combat_ennemi)
			verifier("L'ennemi loin ne reste pas en attente", not loin.has_meta("contact_en_attente"))
			P.repit_jusqu = Time.get_ticks_msec() + 60000
			verifier("Le répit empêche une rencontre", not zone.rencontre_possible())
			zone._contact_ennemi(pres.get_parent(), pres, "test_pres", "flore_cerfs")
			etape = 3
			images = 0
		3:
			if images < 10:
				return false
			verifier("Pendant le répit, le contact attend (pas de combat)", P.combat_ennemi == "" and not heros.bloque, P.combat_ennemi)
			verifier("Le contact en attente est noté sur la zone", pres.has_meta("contact_en_attente"))
			# Une 2e entrée dans la zone pendant l'attente ne lance pas un 2e combat.
			zone._contact_ennemi(pres.get_parent(), pres, "test_pres", "flore_cerfs")
			P.repit_jusqu = 0
			etape = 4
			images = 0
		4:
			# On regarde à l'image même où le combat part (le changement de scène vient juste après).
			if P.combat_ennemi == "" and images < 30:
				return false
			verifier("Fin du répit, héros toujours au contact : le combat part", P.combat_ennemi == "test_pres", P.combat_ennemi)
			verifier("Le héros est bloqué pour le combat", heros.bloque)
			verifier("Le contact n'est plus en attente", not pres.has_meta("contact_en_attente"))
			verifier("Même règle partout : lancer_rencontre passe par rencontre_possible()",
				load("res://scripts/monde/zone_base.gd").source_complete().contains("if not rencontre_possible():"))
			_fin()
	return false


func _zone_contact(pos: Vector3) -> Area3D:
	var ennemi := Node3D.new()
	ennemi.position = pos - zone.global_position
	var a := Area3D.new()
	var f := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 1.0
	f.shape = s
	f.position.y = 0.8
	a.add_child(f)
	ennemi.add_child(a)
	zone.add_child(ennemi)
	return a


func _fin() -> void:
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	# Le combat lancé ouvrirait l'arène : on s'arrête avant.
	quit(1 if echecs.size() > 0 else 0)


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom + ("" if detail == "" else " (" + detail + ")"))
		print("ÉCHEC  ", nom, "" if detail == "" else " (" + detail + ")")
