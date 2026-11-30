extends SceneTree
## Profilage du rendu (SUIVI P-44) : place le héros au centre d'une zone, puis mesure le temps
## d'image et ce que la carte graphique dessine (appels de dessin, objets, triangles) en coupant
## un réglage à la fois : ombres, contours, occlusion (SSAO), éclat, brume, herbes, bêtes.
## Lancer : godot --path . -s res://tests/mesure_rendu.gd -- [etage_1] [tronçon] [combat]
##   ex. : godot --path . -s res://tests/mesure_rendu.gd -- etage_1 bosquet
## Avec « combat », la mesure se fait dans l'arène d'un combat lancé depuis ce tronçon.
## Résultat dans la console (lignes « MESURE ») ; ne touche ni à la sauvegarde ni aux options.
## Lancer en fenêtre (pas --headless) : sans rendu, les temps n'ont pas de sens.
## La synchronisation verticale et la limite d'images sont coupées pendant la mesure (en mémoire
## seulement) : sinon, fenêtre en arrière-plan ou session verrouillée, Windows cale chaque image
## sur ~130 ms et tous les réglages semblent coûter pareil.
var P
var etage := "etage_1"
var troncon := "bosquet"
var combat := false
var images := 0
var etape := -1
var t_etape := 0.0
var cumul := 0.0
var n_images := 0
var pire := 0.0
var appels := 0.0
var objets := 0.0
var triangles := 0.0
var base := 0.0
var _gardes := {}
const CHAUFFE := 2.0   # secondes avant de mesurer une étape (le temps que tout se pose)
const DUREE := 4.0     # secondes mesurées par étape
const ETAPES := ["tout", "sans ombres", "sans contours", "sans SSAO", "sans éclat", "sans brume",
	"sans herbes ni fleurs (multimaillages)", "sans bêtes ni personnages", "sans post-effets ni ombres ni contours", "tout (contrôle)"]


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		etage = args[0]
	if args.size() > 1:
		troncon = args[1]
	combat = args.has("combat")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_" + etage] = true


func _origine() -> Vector3:
	for x in load("res://scripts/monde/etages.gd").troncons(etage):
		if str(x.id) == troncon:
			return x.origine
	return Vector3.ZERO


func _process(d):
	images += 1
	# Partie lancée à la 3e image (voir capture_rendu.gd).
	if images == 3:
		if combat:
			var Creature = load("res://scripts/creatures/creature.gd")
			var betes := {"aren": "renard_roux", "kael": "ours_brun", "lys": "rainette", "sena": "chouette_effraie"}
			for h in betes:
				var cr: Dictionary = Creature.nouvelle(betes[h])
				if not cr.is_empty():
					P.etat_heros(h).creature = cr
			P.lancer_combat(self, "res://scenes/etages/%s.tscn" % etage, _origine(), "sergent_dabrel", "sergent_dabrel")
		else:
			P.aller(self, "res://scenes/etages/%s.tscn" % etage, "")
	if images <= 3:
		return false
	if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED or Engine.max_fps != 0:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	var sc = current_scene
	if sc == null:
		return false
	if etape == -1:
		if not combat:
			if sc.get("heros") == null:
				return false
			sc.heros.global_position = _origine() + Vector3(0, 0.5, 0)
		etape = 0
		t_etape = 0.0
		_appliquer(0)
		return false
	t_etape += d
	if t_etape < CHAUFFE:
		return false
	cumul += d
	n_images += 1
	pire = maxf(pire, d)
	appels += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	objets += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	triangles += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	if t_etape < CHAUFFE + DUREE:
		return false
	var ms := cumul / maxf(n_images, 1) * 1000.0
	if etape == 0:
		base = ms
	print("MESURE %s/%s%s | %-40s | %6.1f ms (%4.0f %%) | pire %5.0f ms | %5.0f appels | %5.0f objets | %8.0f triangles" % [
		etage, troncon, " (combat)" if combat else "", ETAPES[etape], ms, ms / maxf(base, 0.001) * 100.0,
		pire * 1000.0, appels / n_images, objets / n_images, triangles / n_images])
	_appliquer(-etape)
	etape += 1
	cumul = 0.0
	n_images = 0
	pire = 0.0
	appels = 0.0
	objets = 0.0
	triangles = 0.0
	t_etape = 0.0
	if etape >= ETAPES.size():
		_compter()
		print("MESURE OK")
		quit()
		return false
	_appliquer(etape)
	return false


## Coupe (k > 0) ou rétablit (k < 0) le réglage de l'étape |k|.
func _appliquer(k: int) -> void:
	var on := k < 0
	var e := absi(k)
	var env: Environment = null
	var we := root.find_children("*", "WorldEnvironment", true, false)
	if not we.is_empty():
		env = (we[0] as WorldEnvironment).environment
	if e == 1 or e == 8:
		for l in root.find_children("*", "Light3D", true, false):
			if on:
				(l as Light3D).shadow_enabled = _gardes.get(l.get_instance_id(), false)
			else:
				_gardes[l.get_instance_id()] = (l as Light3D).shadow_enabled
				(l as Light3D).shadow_enabled = false
	if e == 2 or e == 8:
		for g in root.find_children("*", "GeometryInstance3D", true, false):
			_contours(g, on)
	if env:
		for r in [[3, "ssao_enabled"], [4, "glow_enabled"], [5, "fog_enabled"]]:
			if e == r[0] or e == 8:
				if on:
					env.set(r[1], _gardes.get(r[1], false))
				else:
					_gardes[r[1]] = env.get(r[1])
					env.set(r[1], false)
	if e == 6:
		for m in root.find_children("*", "MultiMeshInstance3D", true, false):
			(m as Node3D).visible = on
	if e == 7:
		for n in root.find_children("*", "Skeleton3D", true, false):
			var p := (n as Node).get_parent() as Node3D
			if p:
				p.visible = on


func _contours(g: Node, on: bool) -> void:
	if g is MeshInstance3D:
		var m := g as MeshInstance3D
		if m.mesh == null:
			return
		for s in m.mesh.get_surface_count():
			var mat := m.get_active_material(s)
			if mat == null:
				continue
			if on:
				if _gardes.has(mat):
					mat.next_pass = _gardes[mat]
			elif mat.next_pass != null:
				_gardes[mat] = mat.next_pass
				mat.next_pass = null


## Ce qui compose la scène : de quoi voir d'où viennent les appels de dessin.
func _compter() -> void:
	var mi := root.find_children("*", "MeshInstance3D", true, false)
	var ombres := 0
	var surfaces := 0
	var contours := 0
	var par_modele := {}
	for n in mi:
		var m := n as MeshInstance3D
		if not m.is_visible_in_tree() or m.mesh == null:
			continue
		if m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			ombres += 1
			var cle := m.mesh.resource_path.get_file().get_slice("::", 0)
			if cle == "":
				cle = m.mesh.get_class() + " " + str(m.get_parent().name)
			par_modele[cle] = int(par_modele.get(cle, 0)) + 1
		surfaces += m.mesh.get_surface_count()
		for s in m.mesh.get_surface_count():
			var mat := m.get_active_material(s)
			if mat and mat.next_pass:
				contours += 1
	var mm := root.find_children("*", "MultiMeshInstance3D", true, false)
	var inst := 0
	for n in mm:
		var x := n as MultiMeshInstance3D
		if x.multimesh:
			inst += x.multimesh.visible_instance_count if x.multimesh.visible_instance_count >= 0 else x.multimesh.instance_count
	var lum := root.find_children("*", "Light3D", true, false)
	var lum_ombre := 0
	for l in lum:
		if (l as Light3D).shadow_enabled:
			lum_ombre += 1
	print("MESURE scène : %d maillages (%d surfaces, %d avec contour, %d projettent une ombre), %d multimaillages (%d instances), %d lumières (%d avec ombre), %d squelettes" % [
		mi.size(), surfaces, contours, ombres, mm.size(), inst, lum.size(), lum_ombre, root.find_children("*", "Skeleton3D", true, false).size()])
	var cles := par_modele.keys()
	cles.sort_custom(func(a, b): return par_modele[a] > par_modele[b])
	for c in cles.slice(0, 15):
		print("MESURE ombres : %4d × %s" % [par_modele[c], c])
