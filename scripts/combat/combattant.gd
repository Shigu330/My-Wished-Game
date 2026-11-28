extends RefCounted
## Données d'un combattant (héros, créature ou ennemi).

var nom := ""
var camp := "heros"  # "heros" ou "ennemis"
var role := ""  # tank, soin, degats, soutien
var elements: Array = ["neutre"]
var rangee := "avant"  # "avant" ou "arriere"
var pv_max := 100
var pv := 100
var attaque := 10
var defense := 5
var vitesse := 10
var competences: Array = []  # identifiants de compétences
var couleur := Color.WHITE

# État de combat
var defend := false
var provoque := 0  # tours restants où il attire les attaques
var bonus_attaque := 0  # tours restants avec +30 % d'attaque
var noeud: Node3D = null  # visuel dans l'arène
var etiquette: Label3D = null


func vivant() -> bool:
	return pv > 0


func element_principal() -> String:
	return elements[0]


static func creer(donnees: Dictionary) -> RefCounted:
	var c = load("res://scripts/combat/combattant.gd").new()
	for cle in donnees:
		c.set(cle, donnees[cle])
	c.pv = c.pv_max
	return c
