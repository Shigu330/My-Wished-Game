extends RefCounted
## Changements de scène (audit du 03/12, G-2), sortis de partie.gd : le fondu au noir entre deux lieux, et le
## monde (un étage) mis de côté pendant un combat puis remis tel quel au retour. Ne connaît pas l'état de la
## partie : Partie.aller() décide où aller, ce module fait le passage.

## Le monde mis de côté pendant un combat (un étage) : on le retrouve tel quel au retour,
## sans tout reconstruire.
static var monde_garde: Node = null
## Fondu au noir entre deux lieux (refonte, lot 6) : l'écran s'assombrit, la scène change,
## puis l'image revient. Plus court avec « animations réduites » ; sans fondu au tout premier lancement, ni
## pour les outils de capture (« outil » : Partie.sans_sauvegarde, avec des arguments).
static func fondu(arbre: SceneTree, changer: Callable, outil := false) -> void:
	var Options = load("res://scripts/systeme/options.gd")
	var court := bool(Options.valeur("animations_reduites", false))
	if arbre.current_scene == null or outil and OS.get_cmdline_user_args().size() > 0:
		# Démarrage, ou outils de capture : pas de fondu (les images comptent les trames).
		changer.call_deferred()
		return
	var couche := CanvasLayer.new()
	couche.layer = 120
	couche.process_mode = Node.PROCESS_MODE_ALWAYS
	var noir := ColorRect.new()
	noir.color = Color(0.03, 0.04, 0.06, 0.0)
	noir.set_anchors_preset(Control.PRESET_FULL_RECT)
	noir.mouse_filter = Control.MOUSE_FILTER_STOP
	couche.add_child(noir)
	arbre.root.add_child.call_deferred(couche)
	var aller_noir := func():
		var t := couche.create_tween()
		t.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		t.tween_property(noir, "color:a", 1.0, 0.08 if court else 0.2)
		await t.finished
		var ancienne := arbre.current_scene
		changer.call()
		# On attend que la nouvelle scène soit en place, puis qu'elle ait vécu quelques trames
		# (héros animé, HUD posé, herbe et habitants chargés) avant de rendre l'image.
		var n := 0
		while n < 300 and (arbre.current_scene == null or arbre.current_scene == ancienne):
			await arbre.process_frame
			n += 1
		var debut := Time.get_ticks_msec()
		n = 0
		while n < 10 or Time.get_ticks_msec() - debut < 300:
			await arbre.process_frame
			n += 1
		var t2 := couche.create_tween()
		t2.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		t2.tween_property(noir, "color:a", 0.0, 0.12 if court else 0.35)
		t2.tween_callback(couche.queue_free)
	couche.ready.connect(aller_noir)


static func garder_monde(arbre: SceneTree) -> void:
	oublier_monde()
	var sc := arbre.current_scene
	if sc == null or not sc.has_method("reprendre_apres_combat"):
		return
	arbre.root.remove_child(sc)
	arbre.current_scene = null
	monde_garde = sc


static func oublier_monde() -> void:
	if monde_garde and is_instance_valid(monde_garde):
		monde_garde.queue_free()
	monde_garde = null


## Remet en place le monde gardé (s'il s'agit bien de « cible ») au lieu de le recharger.
static func reprendre_monde(arbre: SceneTree, cible: String) -> bool:
	if monde_garde == null or not is_instance_valid(monde_garde) or monde_garde.scene_file_path != cible:
		oublier_monde()
		return false
	var monde := monde_garde
	monde_garde = null
	var ancien := arbre.current_scene
	if ancien:
		arbre.root.remove_child(ancien)
		ancien.queue_free()
	arbre.root.add_child(monde)
	arbre.current_scene = monde
	monde.reprendre_apres_combat()
	return true
