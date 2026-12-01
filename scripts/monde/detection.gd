extends RefCounted
## Détection de la faune de la carte, par espèce (SUIVI P-90), lue dans donnees/detection.json.
## Trois sens, des chiffres visibles au Codex :
##   - vue : un cône devant la bête (portée, demi-angle) ; de dos, elle ne voit rien ;
##   - ouïe : tout autour, à sa portée si le héros court, à « ouie_marche » de cette portée s'il marche,
##     et pas du tout s'il est immobile ;
##   - odorat : tout autour, à sa portée (pas de vent).
## Le contact, lui, lance toujours le combat (SUIVI P-89).

const Donnees := preload("res://scripts/systeme/donnees.gd")


## Les chiffres d'une espèce : {vue, angle, ouie, odorat}, ceux par défaut si l'espèce n'en a pas.
static func reglage(espece: String) -> Dictionary:
	var r: Dictionary = Donnees.valeur("detection", "defaut", {}).duplicate()
	for k in ["vue", "angle", "ouie", "odorat"]:
		r[k] = float(r.get(k, 0.0))
	var e: Dictionary = Donnees.entree("detection", "especes", espece)
	for k in e:
		r[k] = float(e[k])
	return r


static func regle(nom: String, defaut: float) -> float:
	return float(Donnees.valeur("detection", "regles", {}).get(nom, defaut))


## Portée de l'ouïe selon la vitesse du héros (m/s) : pleine s'il court, réduite s'il marche, nulle à l'arrêt.
static func portee_ouie(r: Dictionary, vitesse_heros: float) -> float:
	if vitesse_heros <= regle("vitesse_immobile", 0.2):
		return 0.0
	if vitesse_heros > regle("vitesse_course", 3.0):
		return float(r.ouie)
	return float(r.ouie) * regle("ouie_marche", 0.5)


## Par quel sens la bête repère-t-elle le héros ? "vue", "ouie", "odorat", ou "" si elle ne le repère pas.
## « regard » : la direction où la bête regarde ; « vers_heros » : de la bête vers le héros (à plat tous les deux).
static func sens_repere(r: Dictionary, regard: Vector3, vers_heros: Vector3, vitesse_heros: float) -> String:
	regard.y = 0.0
	vers_heros.y = 0.0
	var d := vers_heros.length()
	if d < float(r.vue) and (d < 0.01 or regard.length() < 0.01 or rad_to_deg(regard.angle_to(vers_heros)) <= float(r.angle)):
		return "vue"
	if d < portee_ouie(r, vitesse_heros):
		return "ouie"
	if d < float(r.odorat):
		return "odorat"
	return ""


## Texte du Codex : les chiffres de détection de l'espèce.
static func texte_codex(espece: String) -> String:
	var r := reglage(espece)
	var t := "[b]Détection[/b] : vue %s m sur %d° devant elle (rien de dos)" % [_m(r.vue), int(round(float(r.angle) * 2.0))]
	t += " · ouïe %s m si tu cours, %s m si tu marches" % [_m(r.ouie), _m(float(r.ouie) * regle("ouie_marche", 0.5))]
	t += " · odorat %s" % ("%s m tout autour" % _m(r.odorat) if float(r.odorat) > 0.0 else "aucun")
	return t


static func _m(v) -> String:
	var f := float(v)
	return ("%d" % int(f)) if is_equal_approx(f, round(f)) else ("%.1f" % f).replace(".", ",")
