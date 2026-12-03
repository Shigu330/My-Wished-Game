extends SceneTree
## Test de charge, un palier (03/12) : charge un lieu du vrai jeu (ou un combat), multiplie ses modèles 3D, puis mesure
## pendant que la caméra tourne autour du héros : images par seconde (moyenne, pire 1 %), mémoire vidéo et vive,
## temps de chargement. Écrit <sortie>/<nom>.json et <nom>.png, puis quitte (code 0).
## Lancer EN FENÊTRE (pas --headless : sans rendu, les mesures n'ont pas de sens) :
##   godot --path . -s res://tests/outils/test_charge.gd -- <sortie> <nom> <etage_N> <tronçon> <multiplicateur> [<groupe ennemi>]
##   ex. : godot --path . -s res://tests/outils/test_charge.gd -- C:/captures/charge zone_x2 etage_1 hameau 2
## Avec un groupe ennemi (« fosse_sans_fond »…), le palier se joue dans l'arène de ce combat, équipe complète.
## « Multiplicateur » k : chaque modèle 3D posé (bêtes, habitants, décors, combattants) reçoit k − 1 copies
## autour de lui (rendu et animations doublés ; pas leur intelligence). k = 1 : le lieu tel quel.
## Les paliers enchaînés et le tableau : tests/outils/charge_paliers.gd.
## Synchronisation verticale et limite d'images coupées en mémoire (on mesure ce que la machine peut, pas 60).
## Partie de test en mémoire : Partie.sans_sauvegarde, emplacement 9 ; n'écrit ni la sauvegarde ni options.json.
## Carte graphique : ne pas lancer pendant une génération de l'Atelier IA ni pendant que jonathan joue.

const CHAUFFE := 3.0   # secondes avant de mesurer (tout se pose, les ombres se calculent)
const DUREE := 12.0    # secondes mesurées (un tour complet de caméra)

var P
var sortie := "user://charge/"
var nom := "palier"
var etage := "etage_1"
var troncon := "hameau"
var mult := 1
var groupe := ""
var images := 0
var t_depart := 0
var charge_ms := -1.0
var t := 0.0
var temps: PackedFloat32Array = []
var copies := 0
var origines := 0
var vram_max := 0.0
var capture_faite := false
var sauter_image := false
var stats := {}
var Camera


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() >= 5:
		sortie = a[0].trim_suffix("/").trim_suffix("\\") + "/"
		nom = a[1]
		etage = a[2]
		troncon = a[3]
		mult = maxi(1, int(a[4]))
	if a.size() >= 6:
		groupe = a[5]
	DirAccess.make_dir_recursive_absolute(sortie)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.emplacement = 9
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_" + etage] = true
	Camera = load("res://scripts/joueur/camera_suivi.gd")


func _origine() -> Vector3:
	for x in load("res://scripts/monde/etages.gd").troncons(etage):
		if str(x.id) == troncon:
			return x.origine
	return Vector3.ZERO


func _process(d):
	images += 1
	if images == 3:
		t_depart = Time.get_ticks_msec()
		if groupe != "":
			var Creature = load("res://scripts/creatures/creature.gd")
			var betes := {"aren": "renard_roux", "kael": "ours_brun", "lys": "rainette", "sena": "chouette_effraie"}
			for h in betes:
				var cr: Dictionary = Creature.nouvelle(betes[h])
				if not cr.is_empty():
					P.etat_heros(h).creature = cr
			P.lancer_combat(self, "res://scenes/etages/%s.tscn" % etage, _origine(), groupe, groupe)
		else:
			P.aller(self, "res://scenes/etages/%s.tscn" % etage, "")
	if images <= 3:
		return false
	if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED or Engine.max_fps != 0:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	if charge_ms < 0.0:
		if not _pret():
			return false
		charge_ms = Time.get_ticks_msec() - t_depart
		_multiplier()
		return false
	if groupe == "" and current_scene and current_scene.get("heros"):
		current_scene.heros.global_position.x = _origine().x
		current_scene.heros.global_position.z = _origine().z
	Camera.angle += d * TAU / DUREE
	t += d
	if t < CHAUFFE:
		return false
	# L'image qui suit la capture paie la lecture de l'écran (~140 ms) : elle n'est pas comptée.
	if not sauter_image:
		temps.append(d)
	sauter_image = false
	vram_max = maxf(vram_max, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	if not capture_faite and t >= CHAUFFE + DUREE * 0.4:
		capture_faite = true
		sauter_image = true
		root.get_viewport().get_texture().get_image().save_png(sortie + nom + ".png")
		stats = {
			"appels": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"objets": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			"triangles_dessines": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		}
	if t < CHAUFFE + DUREE:
		return false
	_ecrire()
	quit(0)
	return true


## Le lieu est prêt : héros posé et tronçons voisins chargés ; ou l'arène est ouverte avec ses combattants.
func _pret() -> bool:
	var sc = current_scene
	if sc == null:
		return false
	if groupe != "":
		var arene = get_first_node_in_group("arene")
		return arene != null and not arene.combattants.is_empty() and images > 10
	if sc.get("heros") == null or not str(sc.scene_file_path).ends_with(etage + ".tscn"):
		return false
	if not sc.has_meta("charge_place"):
		sc.set_meta("charge_place", true)
		sc.heros.global_position = _origine() + Vector3(0, 0.5, 0)
		return false
	var en_cours = sc.get("_en_cours")
	return en_cours is Dictionary and (en_cours as Dictionary).is_empty() and (sc.get("_charges") as Dictionary).size() > 0


## Chaque modèle 3D posé reçoit (mult − 1) copies autour de lui, avec ses animations.
func _multiplier() -> void:
	var cibles: Array = []
	for n in current_scene.find_children("*", "Node3D", true, false):
		var n3 := n as Node3D
		if not n3.is_visible_in_tree():
			continue
		if n3.has_meta("modele") or n3.name == "Personnage":
			# Pas les sous-modèles d'un modèle déjà compté.
			var p := n3.get_parent()
			var dedans := false
			while p:
				if p.has_meta("modele") or p.name == "Personnage":
					dedans = true
					break
				p = p.get_parent()
			if not dedans:
				cibles.append(n3)
	origines = cibles.size()
	if mult <= 1:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	for n3 in cibles:
		var parent := (n3 as Node3D).get_parent()
		for k in mult - 1:
			var c := (n3 as Node3D).duplicate(Node.DUPLICATE_SCRIPTS | Node.DUPLICATE_USE_INSTANTIATION) as Node3D
			if c == null:
				continue
			var ang := rng.randf() * TAU
			var r := rng.randf_range(1.5, 4.0)
			parent.add_child(c)
			c.global_transform = (n3 as Node3D).global_transform
			c.global_position += Vector3(cos(ang) * r, 0.0, sin(ang) * r)
			_rejouer(n3, c, rng)
			copies += 1


## La copie rejoue l'animation de l'original, décalée dans le temps.
func _rejouer(original: Node, copie: Node, rng: RandomNumberGenerator) -> void:
	var lo := original.find_children("*", "AnimationPlayer", true, false)
	var lc := copie.find_children("*", "AnimationPlayer", true, false)
	for i in mini(lo.size(), lc.size()):
		var a := lo[i] as AnimationPlayer
		var b := lc[i] as AnimationPlayer
		if a.is_playing() and b.has_animation(a.current_animation):
			b.play(a.current_animation)
			b.seek(rng.randf() * maxf(b.current_animation_length, 0.01), true)


func _memoire_processus() -> Array:
	var out: Array = []
	# Sans guillemets dans la commande (Windows les découpe mal) : deux lignes, mémoire actuelle puis pic.
	var cmd := "(Get-Process -Id %d).WorkingSet64; (Get-Process -Id %d).PeakWorkingSet64" % [OS.get_process_id(), OS.get_process_id()]
	OS.execute("powershell", ["-NoProfile", "-Command", cmd], out)
	var morceaux: PackedStringArray = str(out[0] if not out.is_empty() else "").strip_edges().split("\n", false)
	return [float(morceaux[0].strip_edges()) if morceaux.size() > 0 else 0.0, float(morceaux[1].strip_edges()) if morceaux.size() > 1 else 0.0]


func _ecrire() -> void:
	var ms: Array = []
	var somme := 0.0
	for x in temps:
		ms.append(x * 1000.0)
		somme += x
	ms.sort()
	ms.reverse()
	var n1 := maxi(1, int(ceil(ms.size() * 0.01)))
	var pire1 := 0.0
	for i in n1:
		pire1 += ms[i]
	pire1 /= n1
	var mem := _memoire_processus()
	var Rec = load("res://tests/outils/recensement_charge.gd")
	var centre: Vector3 = current_scene.heros.global_position if current_scene and current_scene.get("heros") else Vector3.ZERO
	var compte: Dictionary = Rec.compter(current_scene, centre)
	compte.erase("noms")
	var r := {
		"nom": nom, "etage": etage, "troncon": troncon, "multiplicateur": mult, "combat": groupe,
		"chargement_ms": charge_ms, "images": temps.size(),
		"ips_moyenne": temps.size() / maxf(somme, 0.0001),
		"ips_pire_1pc": 1000.0 / maxf(pire1, 0.0001),
		"pire_image_ms": ms[0] if not ms.is_empty() else 0.0,
		"vram_mo": vram_max / 1048576.0,
		"textures_mo": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"ram_mo": mem[0] / 1048576.0, "ram_pic_mo": mem[1] / 1048576.0,
		"ram_godot_mo": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"modeles_origine": origines, "copies": copies,
		"carte": RenderingServer.get_video_adapter_name(),
	}
	r.merge(stats)
	r.merge(compte)
	var f := FileAccess.open(sortie + nom + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify(r, "\t"))
	f.close()
	print("CHARGE ", JSON.stringify(r))
