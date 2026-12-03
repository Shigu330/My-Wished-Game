extends Node
## Mouvement procédural d'un modèle fixe (modèle Meshy sans squelette, P-154, lot 2). En attendant les vraies
## animations (il suffira alors de passer « anime »: true dans donnees/meshy.json), le modèle bouge quand même :
## - repos : respiration (le corps gonfle un peu) et léger balancement ;
## - marche, course : petit rebond, le corps penche un peu en avant ;
## - attaque : élan vers l'avant (+Z, là où regarde la bête) puis retour ;
## - coup reçu : recul et inclinaison, puis retour ;
## - mort : la chute sur le flanc de Modeles (_chute), ce nœud s'arrête.
## Les amplitudes suivent la taille du modèle (meta « taille » de la racine).

var modele: Node3D
var base := Transform3D.IDENTITY
var taille := Vector3.ONE
var mode := "Idle"
var t := 0.0
var geste := ""
var t_geste := 0.0
var arrete := false
var phase := 0.0
## Squelettes (lot « squelettes 1 ») : le modèle a ses clips de repos et de marche ; ce nœud ne joue que les
## gestes sans clip (élan d'attaque, recul du coup reçu), sans respiration ni rebond.
var gestes_seuls := false

const DUREE_ATTAQUE := 0.5
const DUREE_COUP := 0.4


func installer(racine: Node3D) -> void:
	modele = racine.get_child(0) as Node3D
	base = modele.transform
	taille = racine.get_meta("taille", Vector3.ONE)
	phase = randf() * TAU


func jouer(role: String) -> void:
	match role:
		"Attack", "Hit":
			geste = role
			t_geste = 0.0
		"Walk", "Run":
			mode = role
		_:
			mode = "Idle"
	arrete = false


func arreter() -> void:
	arrete = true
	if modele:
		modele.transform = base


func _process(delta: float) -> void:
	if arrete or modele == null or not is_instance_valid(modele):
		return
	t += delta
	var h := maxf(0.05, taille.y)
	var long := maxf(0.05, maxf(taille.x, taille.z))
	var pos := Vector3.ZERO
	var rot := Vector3.ZERO
	var echelle_y := 1.0
	match "" if gestes_seuls else mode:
		"":
			if geste == "":
				return
		"Walk", "Run":
			var f := 2.2 if mode == "Walk" else 3.4
			pos.y = absf(sin((t + phase) * TAU * f / 2.0)) * h * (0.04 if mode == "Walk" else 0.07)
			rot.x = deg_to_rad(4.0 if mode == "Walk" else 7.0) * sin((t + phase) * TAU * f)
		_:
			echelle_y = 1.0 + 0.02 * sin((t + phase) * TAU / 2.6)
			rot.z = deg_to_rad(1.5) * sin((t + phase) * TAU / 4.0)
	if geste != "":
		t_geste += delta
		var duree := DUREE_ATTAQUE if geste == "Attack" else DUREE_COUP
		var k := clampf(t_geste / duree, 0.0, 1.0)
		var bosse := sin(k * PI)
		if geste == "Attack":
			pos.z += long * 0.35 * bosse
			rot.x += deg_to_rad(10.0) * bosse
		else:
			pos.z -= long * 0.12 * bosse
			rot.x -= deg_to_rad(14.0) * bosse
		if k >= 1.0:
			geste = ""
	var tourne := Basis.from_euler(rot)
	modele.transform = Transform3D(tourne * base.basis.scaled(Vector3(1.0, echelle_y, 1.0)), base.origin + pos)
