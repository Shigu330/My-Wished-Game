extends RefCounted
## Musiques et bruitages, lus dans donnees/sons.json (moddable).
## Un fichier absent ne fait rien : le jeu tourne aussi sans aucun son (tests, mods partiels).
## Les lecteurs vivent dans un nœud « Sons » à la racine, qui survit aux changements de scène.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const DOSSIERS := {"musiques": "res://assets/audio/musique/", "effets": "res://assets/audio/effets/"}
const EXTENSIONS := ["ogg", "mp3", "wav"]
const FONDU := 1.2

static var _noeud: Node = null
static var _lecteurs_musique: Array = []
static var _actif := 0
static var _musique := ""
static var _cache := {}
static var _pool: Array = []


static func _racine() -> Node:
	if _noeud != null and is_instance_valid(_noeud):
		return _noeud
	var arbre := Engine.get_main_loop() as SceneTree
	if arbre == null:
		return null
	_noeud = Node.new()
	_noeud.name = "Sons"
	_noeud.process_mode = Node.PROCESS_MODE_ALWAYS
	arbre.root.add_child.call_deferred(_noeud)
	_lecteurs_musique = []
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Musique"
		_noeud.add_child(p)
		_lecteurs_musique.append(p)
	_pool = []
	for i in 8:
		var e := AudioStreamPlayer.new()
		e.bus = "Effets"
		_noeud.add_child(e)
		_pool.append(e)
	return _noeud


static func _flux(table: String, id: String) -> Array:
	var cle := table + "/" + id
	if _cache.has(cle):
		return _cache[cle]
	var res := [null, 0.0, true]
	var d := Donnees.entree("sons", table, id)
	if not d.is_empty():
		for ext in EXTENSIONS:
			var chemin := "%s%s.%s" % [DOSSIERS[table], str(d.get("fichier", id)), ext]
			if ResourceLoader.exists(chemin):
				var s = load(chemin)
				if s is AudioStream:
					res = [s, float(d.get("volume", 0.0)), bool(d.get("boucle", true))]
					break
	_cache[cle] = res
	return res


## Change de musique en fondu. "" coupe la musique. Rejouer la même ne la relance pas.
static func musique(id: String) -> void:
	if id == _musique or DisplayServer.get_name() == "headless":
		return
	if _racine() == null:
		return
	_musique = id
	var ancien: AudioStreamPlayer = _lecteurs_musique[_actif]
	if ancien.playing:
		var t := ancien.create_tween()
		t.tween_property(ancien, "volume_db", -40.0, FONDU)
		t.tween_callback(ancien.stop)
	if id == "":
		return
	var f := _flux("musiques", id)
	if f[0] == null:
		return
	_actif = 1 - _actif
	var p: AudioStreamPlayer = _lecteurs_musique[_actif]
	var flux: AudioStream = f[0]
	if flux is AudioStreamWAV:
		var w := flux as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD if f[2] else AudioStreamWAV.LOOP_DISABLED
		if f[2] and w.loop_end <= 0:
			w.loop_end = int(w.get_length() * w.mix_rate)
	elif "loop" in flux:
		flux.set("loop", f[2])
	p.stream = flux
	p.volume_db = -40.0
	p.play.call_deferred()
	p.create_tween().tween_property(p, "volume_db", f[1], FONDU)


static func musique_actuelle() -> String:
	return _musique


## Joue un bruitage (s'il existe). hauteur : légère variation pour éviter la répétition.
static func jouer(id: String, variation := 0.06) -> void:
	if DisplayServer.get_name() == "headless" or _racine() == null:
		return
	var f := _flux("effets", id)
	if f[0] == null:
		return
	for p in _pool:
		var lecteur: AudioStreamPlayer = p
		if not lecteur.playing:
			lecteur.stream = f[0]
			lecteur.volume_db = f[1]
			lecteur.pitch_scale = randf_range(1.0 - variation, 1.0 + variation)
			lecteur.play.call_deferred()
			return
