extends SceneTree
## Outil de mesure (pas utilisé par le jeu) : traverse l'étage 1 à vitesse de marche
## (hameau → bois → route → poste → hameau) et résume les à-coups.
## Lancer : godot --path . -s res://scripts/test/mesure_chargement.gd
## La sauvegarde du joueur n'est jamais écrite. Le détail va dans le journal (user://logs/jeu.log, lignes « Mesure » et « Image lente »).

var P
var chemin := [Vector3(30, 1, 30), Vector3(-30, 1, 30), Vector3(-30, 1, -30), Vector3(30, 1, -30), Vector3(30, 1, 30)]
var seg := 0
var t := 0.0
var attente := 0.0
var lentes: Array = []
var pire := 0.0
var images := 0


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true  # ne touche jamais à la sauvegarde du joueur
	P._charge = true
	P.equipe = ["kael"]
	P.etat_heros("kael").creature = load("res://scripts/creatures/creature.gd").nouvelle("renard_roux")
	P.drapeaux["pacte_fait"] = true
	P.sans_rencontres = true
	P.aller(self, "res://scenes/etages/etage_1.tscn", "")


func _process(d: float) -> bool:
	var sc = current_scene
	if sc == null or not ("heros" in sc) or sc.heros == null:
		return false
	attente += d
	if attente < 3.0:
		return false
	images += 1
	if d > 0.034:
		lentes.append("%.0f ms (%s)" % [d * 1000.0, sc.troncon_actuel])
	pire = maxf(pire, d)
	t += d
	var a: Vector3 = chemin[seg]
	var b: Vector3 = chemin[seg + 1]
	var duree := a.distance_to(b) / 5.0
	if t >= duree:
		t = 0.0
		seg += 1
		if seg >= chemin.size() - 1:
			print("MESURE : %d images, %d au-dessus de 34 ms, pire %.0f ms." % [images, lentes.size(), pire * 1000.0])
			for l in lentes:
				print("  lente : ", l)
			quit()
		return false
	sc.heros.global_position = a.lerp(b, t / duree)
	return false
