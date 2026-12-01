## Poste impérial › les rondes ne voient pas à travers les tentes (SUIVI P-106, audit AU-25 du 01/12).
## Une ronde regarde vers le héros caché derrière une vraie tente du Poste : pas repéré. Sans la tente,
## au même endroit : repéré. Tout près (contact) : toujours repéré, tente ou pas.
## Lancer : godot --headless --path . -s tests/test_rondes_vue.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde, emplacement 9).
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []
var P
var zone: Node3D
var ronde: Node3D
var tente: Node3D
var heros: Node3D
var etape := 0
var images := 0
var vue := {}


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P.sans_rencontres = true


func _process(_d: float) -> bool:
	images += 1
	match etape:
		0:
			zone = load("res://scripts/monde/zones/poste.gd").new()
			root.add_child(zone)
			etape = 1
			images = 0
		1:
			if images < 10:
				return false
			heros = zone.get("heros")
			var Ronde = load("res://scripts/monde/ronde.gd")
			for n in zone.get_children():
				if n.get_script() == Ronde and ronde == null:
					ronde = n
				if n.get_meta("tente", false) and tente == null:
					tente = n
			verifier("Le Poste a ses rondes", ronde != null)
			verifier("Le Poste a une tente solide", tente is StaticBody3D)
			if ronde == null or not tente is StaticBody3D or heros == null:
				return _fin()
			ronde.set_process(false)  # on la place à la main
			# On passe par le côté le plus étroit de la tente : la ronde d'un côté, le héros de l'autre,
			# tous deux hors de la toile.
			var r := 0.0
			var dir := Vector3.BACK
			for c in tente.get_children():
				if c is CollisionShape3D and c.shape is BoxShape3D:
					var s: Vector3 = (c.shape as BoxShape3D).size
					var b: Basis = c.global_transform.basis.orthonormalized()
					dir = Vector3(b.x.x, 0.0, b.x.z).normalized() if s.x < s.z else Vector3(b.z.x, 0.0, b.z.z).normalized()
					r = minf(s.x, s.z) / 2.0 + 0.45
			verifier("La tente a une boîte de collision", r > 0.0)
			var p: Vector3 = tente.global_position
			var place := p + dir * r
			ronde.global_transform = Transform3D(Basis.looking_at(-dir), place)  # elle regarde la tente
			heros.global_position = p - dir * r
			vue["dir"] = dir
			vue["distance"] = 2.0 * r
			etape = 2
			images = 0
		2:
			if images < 2:
				return false
			heros.global_position = ronde.global_position - vue.dir * vue.distance
			verifier("Le héros est dans la portée et dans le cône de la ronde", vue.distance < ronde.PORTEE, "%.1f m" % vue.distance)
			verifier("P-106 : derrière la tente, la ronde ne voit pas le héros", not ronde.voit(heros))
			verifier("P-106 : la tente coupe la ligne de vue", ronde.ligne_coupee(heros))
			# Tout près : repéré, tente ou pas.
			var garde: Vector3 = ronde.global_position
			heros.global_position = garde + Vector3(0.6, 0.0, 0.5).rotated(Vector3.UP, ronde.rotation.y)
			verifier("Tout près (contact), la ronde voit toujours le héros", ronde.voit(heros))
			# Dos tourné : hors du cône, pas vu, même sans obstacle.
			heros.global_position = garde + vue.dir * 3.0
			verifier("Dans le dos de la ronde, pas repéré", not ronde.voit(heros))
			tente.queue_free()
			etape = 3
			images = 0
		3:
			if images < 3:
				return false
			heros.global_position = ronde.global_position - vue.dir * vue.distance
			verifier("Sans la tente, au même endroit, la ronde voit le héros", ronde.voit(heros))
			return _fin()
	return false


func _fin() -> bool:
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)
	return true


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom + ("" if detail == "" else " (" + detail + ")"))
		print("ÉCHEC  ", nom, "" if detail == "" else " (" + detail + ")")
