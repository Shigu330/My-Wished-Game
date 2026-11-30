extends SceneTree
## Captures des altérations en combat : une icône par effet, le chiffre dessus, l'infobulle chiffrée.
## Lancer : godot --path . -s res://tests/capture_alterations.gd -- <dossier de sortie>
## Pose à la main des buffs, débuffs, statuts, un bouclier, une charge et deux effets sur la même stat,
## puis prend alterations_combat.png (l'écran) et alterations_infobulle.png (une infobulle ouverte).
## Ne touche pas à la sauvegarde (Partie.sans_sauvegarde = true).
var n := 0
var P
var sortie := "user://"
var bulle: Control


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	var Creature = load("res://scripts/creatures/creature.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	var betes := {"aren": "renard_roux", "kael": "ours_brun", "lys": "rainette", "sena": "chouette_effraie"}
	for h in betes:
		var cr: Dictionary = Creature.nouvelle(betes[h])
		if not cr.is_empty():
			P.etat_heros(h).creature = cr
	P.lancer_combat(self, "res://scenes/etages/etage_1.tscn", Vector3.ZERO, "sergent_dabrel", "sergent_dabrel")


func _poser(arene) -> void:
	var cs: Array = arene.combattants
	var heros: Array = cs.filter(func(c): return c.camp == "heros")
	var ennemis: Array = cs.filter(func(c): return c.camp == "ennemis")
	if heros.size() > 0:
		heros[0].ajouter_effet({"id": "cri", "nom": "Cri de guerre", "stat": "attaque", "valeur": 0.3, "tours": 3}, false)
		heros[0].ajouter_effet({"id": "tonique", "nom": "Tonique", "stat": "attaque", "valeur": 0.2, "tours": 2}, false)
		heros[0].ajouter_effet({"id": "garde_haute", "nom": "Garde haute", "stat": "defense", "valeur": 0.25, "tours": 2}, false)
		heros[0].ajouter_effet({"id": "poison", "nom": "Morsure", "stat": "brulure", "valeur": 0.05, "tours": 3}, false)
	if heros.size() > 1:
		heros[1].ajouter_effet({"id": "egide", "nom": "Égide", "stat": "bouclier", "valeur": 48.0, "tours": 3}, false)
		heros[1].ajouter_effet({"id": "provoc", "nom": "Provocation", "stat": "provoque", "valeur": 1.0, "tours": 2}, false)
		heros[1].moral = 40.0
	if heros.size() > 2:
		heros[2].ajouter_effet({"id": "regen", "nom": "Rosée", "stat": "regen", "valeur": 0.06, "tours": 3}, false)
		heros[2].ajouter_effet({"id": "trace", "stat": "trace", "valeur": 1.0, "tours": 2, "element": "eau", "nom_element": "Eau"}, false)
	if heros.size() > 3:
		heros[3].ajouter_effet({"id": "silence", "nom": "Bâillon", "stat": "silence", "valeur": 1.0, "tours": 2}, false)
		heros[3].ajouter_effet({"id": "vit", "nom": "Plume", "stat": "vitesse", "valeur": 0.2, "tours": 4}, false)
	if ennemis.size() > 0:
		var e0 = ennemis[0]
		e0.ajouter_effet({"id": "charge", "stat": "charge", "valeur": 0.0, "tours": 3, "cumul": 40, "seuil": 120, "element": "feu", "nom_element": "Feu"}, false)
		e0.ajouter_effet({"id": "brise", "nom": "Brise-armure", "stat": "defense", "valeur": -0.3, "tours": 2}, false)
		e0.ajouter_effet({"id": "brulure", "nom": "Brasier", "stat": "brulure", "valeur": 0.04, "tours": 3}, false)
		e0.ajouter_effet({"id": "marque", "nom": "Marque du feu", "stat": "marque", "valeur": 0.2, "tours": 2, "element": "feu", "nom_element": "Feu"}, false)
	if ennemis.size() > 1:
		ennemis[1].ajouter_effet({"id": "sommeil", "nom": "Berceuse", "stat": "sommeil", "valeur": 1.0, "tours": 2}, false)
		ennemis[1].ajouter_effet({"id": "aveugle", "nom": "Poudre", "stat": "aveugle", "valeur": 1.0, "tours": 3}, false)
		ennemis[1].moral = 20.0
	if ennemis.size() > 2:
		ennemis[2].ajouter_effet({"id": "entaille", "stat": "brulure", "valeur": 0.05, "tours": 3, "saignement": true, "blessure": "entaille"}, false)
		ennemis[2].ajouter_effet({"id": "lent", "nom": "Glu", "stat": "vitesse", "valeur": -0.25, "tours": 2}, false)
	arene._cible_actuelle = ennemis[0] if ennemis.size() > 0 else null
	arene._maj_interface()


func _process(_d):
	n += 1
	var arene = current_scene
	if n == 400 and arene and arene.get("combattants") != null:
		_poser(arene)
	if n == 430:
		root.get_viewport().get_texture().get_image().save_png(sortie + "alterations_combat.png")
	if n == 432 and arene:
		# Ouvre l'infobulle de la première altération du premier héros, posée à côté de son icône.
		var ic: Control = null
		for c in arene.combattants:
			if c.camp == "heros":
				var boite: Control = arene._cartes.get(c, {}).get("effets")
				if boite and boite.get_child_count() > 0:
					ic = boite.get_child(0)
				break
		if ic:
			bulle = ic._make_custom_tooltip("")
			root.add_child(bulle)
			bulle.position = Vector2(ic.get_global_rect().position.x, 220)
	if n == 460:
		root.get_viewport().get_texture().get_image().save_png(sortie + "alterations_infobulle.png")
		print("CAPTURE OK : ", sortie)
		quit()
	return false
