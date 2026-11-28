extends Node3D
## Arène de combat au tour par tour (prototype de l'étape 3).
## 4 héros contre un groupe d'ennemis. Ordre des tours selon la vitesse, formation
## avant / arrière, éléments d'après la « Boussole des éléments ».
## Toutes les stats, les effets et les prévisions de dégâts sont affichés.

const Elements := preload("res://scripts/combat/elements.gd")
const Combattant := preload("res://scripts/combat/combattant.gd")
const Regles := preload("res://scripts/combat/regles.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Outils := preload("res://scripts/systeme/outils.gd")
const Creature := preload("res://scripts/creatures/creature.gd")
const Rencontres := preload("res://scripts/combat/rencontres.gd")
const Controles := preload("res://scripts/systeme/controles.gd")
const SHADER_TOON := preload("res://shaders/toon.gdshader")
const SHADER_CONTOUR := preload("res://shaders/contour.gdshader")

## Compétences, héros et ennemis : lus dans donnees/*.json (voir docs/MODDING.md).
var COMPETENCES := {}

# Palette de l'interface.
const C_FOND := Color(0.075, 0.065, 0.09, 0.90)
const C_FOND_CLAIR := Color(0.14, 0.12, 0.16, 0.95)
const C_BRONZE := Color(0.56, 0.43, 0.25)
const C_OR := Color(0.93, 0.76, 0.42)
const C_TEXTE := Color(0.93, 0.90, 0.84)
const C_GRIS := Color(0.62, 0.59, 0.66)
const C_ALLIE := Color(0.45, 0.68, 0.95)
const C_ENNEMI := Color(0.92, 0.38, 0.33)
const C_BUFF := Color(0.50, 0.90, 0.55)
const C_DEBUFF := Color(1.0, 0.50, 0.45)

## Une action validée : {acteur, competence, cible} (acteur et cible = index dans combattants).
## Toutes les actions passent par soumettre_action(), qu'elles viennent de l'écran,
## d'un autre joueur (plus tard, en ligne) ou de l'IA : c'est ce qui permettra la coop et le PvP.
signal _action_validee(action: Dictionary)

## Hasard du combat à graine connue : même graine + mêmes actions = même combat.
var rng := RandomNumberGenerator.new()
var graine := 0
## Actions jouées dans l'ordre (pour rejouer ou synchroniser un combat).
var historique: Array = []

var combattants: Array = []
var _fini := false
var _actif = null
var _ordre_box: HBoxContainer
var _menu: VBoxContainer
var _titre_menu: Label
var _journal: RichTextLabel
var _fiche: RichTextLabel
var _fiche_panneau: PanelContainer
var _banniere: Label
var _lignes_journal: PackedStringArray = []
var _cartes := {}  # combattant -> {panneau, barre, pv, effets}
var _anneau_actif: MeshInstance3D
var _anneau_cible: MeshInstance3D


func _ready() -> void:
	add_to_group("arene")
	graine = Partie.combat_graine if Partie.combat_graine != 0 else randi()
	Partie.combat_graine = 0
	rng.seed = graine
	Outils.installer(get_tree())
	# L'interface est dessinée pour 1280×720 et s'agrandit avec la fenêtre.
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	get_tree().root.content_scale_size = Vector2i(1280, 720)
	_creer_decor()
	_creer_equipes()
	_creer_interface()
	_maj_interface()
	_boucle_combat()


# --- Déroulement ---

func _boucle_combat() -> void:
	_ecrire("[color=#%s]Des ennemis surgissent ![/color]" % C_ENNEMI.to_html(false))
	await get_tree().create_timer(0.8).timeout
	# Jauge de départ = VIT × 10 : les plus rapides ouvrent.
	for c in combattants:
		c.jauge = c.stat("vitesse") * 10.0
	while not _fini:
		var c = _prochain()
		if c == null:
			break
		c.debut_tour()
		_actif = c
		_maj_ordre(c)
		_maj_interface()
		_placer_anneau(_anneau_actif, c)
		if await _moral_debut_tour(c):
			if c.camp == "heros":
				await _tour_joueur(c)
			else:
				await _tour_ennemi(c)
		c.fin_tour()
		_maj_interface()
		_verifier_fin()
		await get_tree().create_timer(0.35).timeout


## Jauge de tour (Règles du Pacte) : chaque instant, jauge += VIT ; à 1000, on joue et on repart à 0.
const JAUGE_TOUR := 1000.0
## Actions de base, pour tous (héros et créatures) : Se défendre et Passer.
const ACTIONS_COMMUNES := ["defendre", "passer"]


## Avance le temps jusqu'au prochain combattant prêt et le renvoie (sa jauge repart à 0).
func _prochain():
	var vivants := combattants.filter(func(x): return x.vivant())
	if vivants.is_empty():
		return null
	var choisi = null
	var t_min := INF
	for x in vivants:
		var t: float = maxf(0.0, JAUGE_TOUR - x.jauge) / maxf(1.0, x.stat("vitesse"))
		if t < t_min - 0.000001:
			t_min = t
			choisi = x
	for x in vivants:
		x.jauge += x.stat("vitesse") * t_min
	choisi.jauge = 0.0
	return choisi


## Les n prochains tours, simulés sans rien changer (pour la barre du haut).
func _prevision_tours(n: int) -> Array:
	var vivants := combattants.filter(func(x): return x.vivant())
	var jauges := {}
	for x in vivants:
		jauges[x] = x.jauge
	var liste: Array = []
	while liste.size() < n and not vivants.is_empty():
		var choisi = null
		var t_min := INF
		for x in vivants:
			var t: float = maxf(0.0, JAUGE_TOUR - jauges[x]) / maxf(1.0, x.stat("vitesse"))
			if t < t_min - 0.000001:
				t_min = t
				choisi = x
		for x in vivants:
			jauges[x] += x.stat("vitesse") * t_min
		jauges[choisi] = 0.0
		liste.append(choisi)
	return liste


## Moral au début du tour : sous-nombre, puis Panique (vraie chance, affichée en %).
## Renvoie false si le combattant ne joue pas ce tour.
func _moral_debut_tour(c) -> bool:
	var miens := combattants.filter(func(x): return x.camp == c.camp and x.vivant()).size()
	var autres := combattants.filter(func(x): return x.camp != c.camp and x.vivant()).size()
	if miens < autres:
		c.perdre_moral(5.0)
	if c.etat_moral() != "panique":
		return true
	if rng.randf() * 100.0 >= Combattant.CHANCE_PANIQUE:
		return true
	if c.sauvage:
		c.enfui = true
		_bulle(c, "S'enfuit", C_GRIS)
		_ecrire("%s panique (%d %%) et s'enfuit." % [c.nom, int(Combattant.CHANCE_PANIQUE)])
		var t := create_tween()
		t.tween_property(c.noeud, "position:x", c.noeud.position.x - 6.0, 0.5)
		t.tween_callback(func(): c.noeud.visible = false)
	else:
		_bulle(c, "Panique", C_DEBUFF)
		_ecrire("%s panique (%d %%) et perd son tour." % [c.nom, int(Combattant.CHANCE_PANIQUE)])
	await get_tree().create_timer(0.6).timeout
	return false


## Moral quand un combattant tombe : −15 pour ses alliés (−30 de plus pour sa créature), +10 pour ses ennemis.
func _moral_chute(tombe) -> void:
	for x in combattants:
		if x == tombe or not x.vivant():
			continue
		if x.camp == tombe.camp:
			x.perdre_moral(15.0)
			if x.creature and x.maitre == tombe.id:
				x.perdre_moral(30.0)
		else:
			x.gagner_moral(10.0)


func _tour_joueur(c) -> void:
	# Chaque héros a un contrôleur : « local » aujourd'hui, un joueur en ligne plus tard.
	# Une créature obéit au joueur de son héros.
	var proprio: String = c.maitre if c.creature else c.id
	if Partie.controleur(proprio) == "local":
		_menu_competences(c)
	else:
		_ecrire("En attente de %s…" % Partie.nom_joueur(Partie.controleur(proprio)))
	var action: Dictionary = await _action_validee
	_vider_menu()
	_fiche_panneau.visible = false
	_anneau_cible.visible = false
	await _executer_action(action)


## Point d'entrée unique des actions. Refuse une action invalide (mauvais tour,
## compétence inconnue, cible impossible) : un joueur distant ne peut pas tricher.
func soumettre_action(action: Dictionary) -> bool:
	var ia := int(action.get("acteur", -1))
	var ic := int(action.get("cible", -1))
	var id_comp: String = action.get("competence", "")
	if ia < 0 or ia >= combattants.size() or combattants[ia] != _actif:
		return false
	var c = combattants[ia]
	if not (id_comp in c.competences or id_comp in ACTIONS_COMMUNES) or not COMPETENCES.has(id_comp):
		return false
	var comp: Dictionary = COMPETENCES[id_comp]
	if ic < 0 or ic >= combattants.size():
		return false
	var cible = combattants[ic]
	if comp.cible == "soi":
		if cible != c:
			return false
	else:
		var camp: String = c.camp if comp.cible == "allie" else ("ennemis" if c.camp == "heros" else "heros")
		if not cible in _cibles_valides(c, comp, camp):
			return false
	_action_validee.emit({"acteur": ia, "competence": id_comp, "cible": ic})
	return true


func _action(acteur, id_comp: String, cible) -> Dictionary:
	return {"acteur": combattants.find(acteur), "competence": id_comp, "cible": combattants.find(cible)}


func _executer_action(action: Dictionary) -> void:
	historique.append(action)
	await _executer(combattants[action.acteur], action.competence, combattants[action.cible])


func _tour_ennemi(c) -> void:
	await get_tree().create_timer(0.5).timeout
	var id: String = c.competences[rng.randi_range(0, c.competences.size() - 1)]
	var comp: Dictionary = COMPETENCES[id]
	var camp := "ennemis" if comp.cible == "allie" else "heros"
	var cibles := _cibles_valides(c, comp, camp)
	if comp.cible == "soi":
		cibles = [c]
	if cibles.is_empty():
		return
	# Évite de nourrir une cible si une autre est possible.
	if comp.type == "degats":
		var utiles := cibles.filter(func(x): return not Regles.prevoir(c, x, comp).nourrit)
		if not utiles.is_empty():
			cibles = utiles
	await _executer_action(_action(c, id, cibles[rng.randi_range(0, cibles.size() - 1)]))


func _verifier_fin() -> void:
	if _fini:
		return
	var heros_debout := combattants.any(func(c): return c.camp == "heros" and c.vivant())
	var ennemis_debout := combattants.any(func(c): return c.camp == "ennemis" and c.vivant())
	if not ennemis_debout:
		_fin_combat(true)
	elif not heros_debout:
		_fin_combat(false)


func _fin_combat(victoire: bool) -> void:
	_fini = true
	_vider_menu()
	_anneau_actif.visible = false
	_banniere.text = "Victoire" if victoire else "Défaite"
	_banniere.add_theme_color_override("font_color", C_OR if victoire else C_ENNEMI)
	_banniere.visible = true
	_banniere.modulate.a = 0.0
	create_tween().tween_property(_banniere, "modulate:a", 1.0, 0.4)
	_ecrire("Le groupe l'emporte." if victoire else "Le groupe se replie au dernier refuge.")
	await get_tree().create_timer(1.5).timeout
	if victoire:
		await _experience()
	else:
		await get_tree().create_timer(1.0).timeout
	Partie.terminer_combat(get_tree(), victoire)


# --- Expérience et apprentissage (après une victoire) ---

signal _choix_fin(valeur: String)


func _experience() -> void:
	var groupe := Donnees.entree("groupes", "groupes", Partie.combat_groupe)
	var xp := int(groupe.get("xp", 40))
	var lignes: PackedStringArray = ["[b]Expérience : +%d pour chaque créature[/b]" % xp]
	var a_apprendre: Array = []  # [id_heros, …] une entrée par compétence à choisir
	for c in combattants:
		if not c.creature:
			continue
		var etat := Partie.creature(c.maitre)
		var avant := Creature.nom(etat)
		for ev in Creature.gagner_xp(etat, xp):
			match ev.type:
				"niveau":
					lignes.append("%s passe au niveau [b]%d[/b]." % [Creature.nom(etat), ev.niveau])
				"eveil", "forme":
					lignes.append("[color=#%s][b]Évolution ![/b] %s devient %s.[/color]" % [C_OR.to_html(false), avant, ev.nom])
					avant = ev.nom
					Partie.Plateforme.debloquer_succes("premiere_evolution")
				"apprendre":
					a_apprendre.append(c.maitre)
		lignes.append("[color=#%s]%s : XP %d / %d[/color]" % [C_GRIS.to_html(false), Creature.nom(etat), int(etat.xp),
			Creature.xp_pour_niveau_suivant(int(etat.niveau))])
	if lignes.size() == 1:
		return  # aucune créature dans l'équipe
	_montrer_fiche("\n".join(lignes))
	if a_apprendre.is_empty():
		_vider_menu()
		_titre_menu.text = "Fin du combat"
		_bouton("Continuer", C_TEXTE, func(): _choix_fin.emit(""))
		_focus_premier()
		await _choix_fin
		return
	for id_heros in a_apprendre:
		await _choisir_competence(id_heros)


## La créature d'un héros choisit une compétence parmi trois propositions.
func _choisir_competence(id_heros: String) -> void:
	var etat := Partie.creature(id_heros)
	var props := Creature.propositions(etat, 3, rng)
	if props.is_empty():
		return
	_vider_menu()
	_titre_menu.text = "%s apprend…" % Creature.nom(etat)
	for id in props:
		var comp: Dictionary = COMPETENCES.get(id, {})
		if comp.is_empty():
			continue
		var b := _bouton_competence(comp, func(): _choix_fin.emit(id))
		b.focus_entered.connect(func(): _montrer_fiche(_fiche_competence(null, comp) + "\n\n" + _texte_points(etat, id)))
	_bouton("Passer", C_GRIS, func(): _choix_fin.emit(""))
	_focus_premier()
	var choisi: String = await _choix_fin
	if choisi == "":
		return
	if etat.competences.size() >= int(Creature.reglages().get("max_competences", 6)):
		_vider_menu()
		_titre_menu.text = "Oublier quelle compétence ?"
		for id in etat.competences:
			_bouton(COMPETENCES.get(id, {}).get("nom", id), C_TEXTE, func(): _choix_fin.emit(id))
		_bouton("Garder les anciennes", C_GRIS, func(): _choix_fin.emit(""))
		_focus_premier()
		var oubli: String = await _choix_fin
		if oubli == "":
			return
		Creature.apprendre(etat, choisi, oubli)
	else:
		Creature.apprendre(etat, choisi)
	Journal.info("%s apprend %s." % [Creature.nom(etat), choisi])


## Effet d'une compétence sur l'évolution : parts d'éléments avant et après.
func _texte_points(etat: Dictionary, id_comp: String) -> String:
	var copie := etat.duplicate(true)
	copie.competences = []  # pour contourner la limite pendant la simulation
	Creature.apprendre(copie, id_comp)
	var avant := ", ".join(Creature.parts(etat).map(func(x): return "%s %d %%" % [Elements.nom(x[0]), int(round(x[1] * 100))]))
	var apres := ", ".join(Creature.parts(copie).map(func(x): return "%s %d %%" % [Elements.nom(x[0]), int(round(x[1] * 100))]))
	return "[b]Évolution[/b]\nPoints d'élément maintenant : %s\nAprès : %s\n[color=#%s]%s[/color]" % [
		avant if avant != "" else "aucun", apres if apres != "" else "aucun", C_GRIS.to_html(false), Creature.description_evolution(etat)]


# --- Règles ---

func _cibles_valides(acteur, comp: Dictionary, camp_cible: String) -> Array:
	var cibles := combattants.filter(func(c): return c.camp == camp_cible and c.vivant())
	if comp.type == "capture":
		return cibles.filter(func(c): return c.sauvage)
	if camp_cible != acteur.camp:
		var provocateurs := cibles.filter(func(c): return c.provoque())
		if not provocateurs.is_empty() and acteur.camp == "ennemis":
			return provocateurs
		if comp.get("portee", "") == "melee":
			var avant := cibles.filter(func(c): return c.rangee == "avant")
			if not avant.is_empty():
				return avant
	return cibles


func _executer(acteur, id: String, cible) -> void:
	var comp: Dictionary = COMPETENCES[id]
	var coul := _couleur_comp(comp).to_html(false)
	var r := Regles.prevoir(acteur, cible, comp)
	match comp.type:
		"degats":
			await _elan(acteur, cible)
			var res := Regles.resoudre(r, rng)
			if not res.touche:
				_bulle(cible, "Raté", C_GRIS)
				_ecrire("%s · [color=#%s]%s[/color] → %s : raté." % [acteur.nom, coul, comp.nom, cible.nom])
			elif res.get("pare", false):
				_bulle(cible, "PARÉ", C_OR)
				acteur.perdre_moral(5.0)
				_ecrire("%s · [color=#%s]%s[/color] → %s : [color=#%s]paré ![/color]" % [acteur.nom, coul, comp.nom, cible.nom, C_OR.to_html(false)])
			elif Partie.dieu and cible.camp == "heros" and not r.nourrit:
				_bulle(cible, "0", C_GRIS)
				_ecrire("%s · [color=#%s]%s[/color] → %s : aucun dégât (mode dieu)." % [acteur.nom, coul, comp.nom, cible.nom])
			elif r.nourrit:
				cible.pv = mini(cible.pv_max, cible.pv + res.montant)
				_bulle(cible, "+%d" % res.montant, C_BUFF)
				_ecrire("%s · [color=#%s]%s[/color] → %s : [color=#%s]l'élément le nourrit, +%d PV[/color]." % [
					acteur.nom, coul, comp.nom, cible.nom, C_BUFF.to_html(false), res.montant])
			else:
				cible.pv = maxi(0, cible.pv - res.montant)
				var texte := str(res.montant)
				var col := C_TEXTE
				if r.mult > 1.0:
					col = Color(1.0, 0.62, 0.30)
				elif r.mult < 1.0:
					col = C_GRIS
				if res.critique:
					texte = "%d !" % res.montant
					col = C_OR
					_bulle(cible, "CRITIQUE", C_OR, 0.9)
				_bulle(cible, texte, col)
				_secouer(cible)
				if res.critique:
					cible.perdre_moral(5.0)
				var note := ""
				if r.mult > 1.0:
					note = " · efficace ×%.1f" % r.mult
				elif r.mult < 1.0:
					note = " · résisté ×%.1f" % r.mult
				if res.critique:
					note += " · critique"
				_ecrire("%s · [color=#%s]%s[/color] → %s : [b]%d[/b] dégâts%s." % [acteur.nom, coul, comp.nom, cible.nom, res.montant, note])
				if not cible.vivant():
					_moral_chute(cible)
					_ecrire("[color=#%s]%s est vaincu.[/color]" % [C_GRIS.to_html(false), cible.nom])
					var t := create_tween()
					t.tween_property(cible.noeud, "scale", Vector3(1.0, 0.05, 1.0), 0.3)
					t.tween_callback(func(): cible.noeud.visible = false)
		"capture":
			await _elan(acteur, cible)
			if rng.randf() * 100.0 < r.touche:
				cible.enfui = true
				var etat := Creature.nouvelle(cible.animal)
				etat.niveau = cible.niveau
				Partie.capturer(etat)
				_bulle(cible, "Apprivoisé !", C_OR)
				_ecrire("[color=#%s]%s apprivoise %s (%d %%). Il rejoint la réserve.[/color]" % [C_OR.to_html(false), acteur.nom, cible.nom, int(round(r.touche))])
				Journal.info("Capture : %s niv. %d." % [cible.animal, cible.niveau])
				var t := create_tween()
				t.tween_property(cible.noeud, "scale", Vector3(0.1, 0.1, 0.1), 0.4)
				t.tween_callback(func(): cible.noeud.visible = false)
			else:
				_bulle(cible, "Se dérobe", C_GRIS)
				_ecrire("%s tente d'apprivoiser %s (%d %%) : la bête se dérobe." % [acteur.nom, cible.nom, int(round(r.touche))])
		"soin":
			cible.pv = mini(cible.pv_max, cible.pv + r.min)
			_bulle(cible, "+%d" % r.min, C_BUFF)
			_ecrire("%s · [color=#%s]%s[/color] → %s : [color=#%s]+%d PV[/color]." % [
				acteur.nom, coul, comp.nom, cible.nom, C_BUFF.to_html(false), r.min])
		"passer":
			acteur.jauge = JAUGE_TOUR * float(comp.get("garde_jauge", 0.5))
			_bulle(acteur, "Passe", C_GRIS)
			_ecrire("%s passe son tour (garde %d %% de sa jauge)." % [acteur.nom, int(round(float(comp.get("garde_jauge", 0.5)) * 100))])
		"effet":
			var textes: PackedStringArray = []
			for e in comp.effets:
				cible.ajouter_effet(e, cible == acteur)
				var positif: bool = e.valeur > 0.0
				textes.append(Combattant.texte_effet(e))
				_bulle(cible, _tag_effet(e), C_BUFF if positif else C_DEBUFF, 0.6 + textes.size() * 0.35)
			_ecrire("%s · [color=#%s]%s[/color] → %s : %s." % [acteur.nom, coul, comp.nom, cible.nom, ", ".join(textes)])
	_maj_interface()
	await get_tree().create_timer(0.45).timeout


# --- Triche (appelé par la console) ---

func triche_gagner() -> String:
	for c in combattants:
		if c.camp == "ennemis":
			c.pv = 0
			if c.noeud:
				c.noeud.visible = false
	_maj_interface()
	_verifier_fin()
	return "Victoire forcée."


func triche_perdre() -> String:
	for c in combattants:
		if c.camp == "heros":
			c.pv = 0
	_maj_interface()
	_verifier_fin()
	return "Défaite forcée."


func triche_tuer(nom: String) -> String:
	var touches := 0
	for c in combattants:
		if c.camp == "ennemis" and c.vivant() and (nom == "" or nom == "tous" or c.nom.to_lower().begins_with(nom.to_lower())):
			c.pv = 0
			if c.noeud:
				c.noeud.visible = false
			touches += 1
			if nom == "":
				break
	_maj_interface()
	_verifier_fin()
	return "%d ennemi(s) vaincu(s)." % touches


func triche_soigner() -> String:
	for c in combattants:
		if c.camp == "heros":
			c.pv = c.pv_max
			c.effets = c.effets.filter(func(e): return e.valeur > 0.0)
	_maj_interface()
	return "Équipe soignée."


# --- Menus ---

func _menu_competences(c) -> void:
	_vider_menu()
	_titre_menu.text = "%s — que faire ?" % c.nom
	for id in c.competences:
		if id in ACTIONS_COMMUNES:
			continue
		var comp: Dictionary = COMPETENCES[id]
		var b := _bouton_competence(comp, func(): _menu_cibles(c, id))
		b.focus_entered.connect(func():
			_anneau_cible.visible = false
			_montrer_fiche(_fiche_competence(c, comp) + "\n\n" + _fiche_combattant(c)))
	# Actions de base, avec raccourcis (D / X manette : Se défendre · P / Y manette : Passer).
	for id in ACTIONS_COMMUNES:
		if not COMPETENCES.has(id):
			continue
		var comp: Dictionary = COMPETENCES[id]
		var touche: String = (Controles.touche("se_defendre" if id == "defendre" else "passer") + (" / X" if id == "defendre" else " / Y"))
		var b := _bouton("%s   [%s]" % [comp.nom, touche], C_GRIS.lightened(0.25), func(): _menu_cibles(c, id))
		b.focus_entered.connect(func():
			_anneau_cible.visible = false
			_montrer_fiche(_fiche_competence(c, comp) + "\n\n" + _fiche_combattant(c)))
	_c_au_menu = c
	var ins := _bouton("Inspecter les combattants", C_GRIS, func(): _menu_inspecter(c))
	ins.focus_entered.connect(func():
		_anneau_cible.visible = false
		_montrer_fiche("[b]Inspecter[/b]\nVoir toutes les stats de chaque combattant, effets compris."))
	_focus_premier()


func _menu_cibles(c, id: String) -> void:
	var comp: Dictionary = COMPETENCES[id]
	if comp.cible == "soi":
		soumettre_action(_action(c, id, c))
		return
	_vider_menu()
	_titre_menu.text = "%s — sur qui ?" % comp.nom
	var camp := "heros" if comp.cible == "allie" else "ennemis"
	for cible in _cibles_valides(c, comp, camp):
		var r := Regles.prevoir(c, cible, comp)
		var texte: String = cible.nom
		var col := C_TEXTE
		match comp.type:
			"degats":
				if r.nourrit:
					texte += "\nl'élément le soigne : +%d PV" % r.min
					col = C_BUFF
				else:
					texte += "\n%d–%d dégâts · touche %d %% · critique %d %%" % [r.min, r.max, int(r.touche), int(r.crit)]
					if r.get("parade", 0.0) > 0.0:
						texte += " · parade %d %%" % int(r.parade)
					if r.mult > 1.0:
						texte += " · efficace"
					elif r.mult < 1.0:
						texte += " · résiste"
					if r.mult > 1.0:
						col = Color(1.0, 0.70, 0.40)
					elif r.mult < 1.0:
						col = C_GRIS
			"soin":
				texte += "\nsoin +%d PV · actuellement %d / %d" % [r.min, cible.pv, cible.pv_max]
			"capture":
				texte += "\nréussite %d %%" % int(round(r.touche))
				col = C_BUFF if r.touche >= 50.0 else C_TEXTE
		var b := _bouton(texte, col, func(): soumettre_action(_action(c, id, cible)))
		b.focus_entered.connect(func():
			_placer_anneau(_anneau_cible, cible)
			_montrer_fiche(Regles.detail(c, cible, comp, r) + "\n\n" + _fiche_combattant(cible)))
	_retour = func(): _menu_competences(c)
	var retour := _bouton("← Retour", C_GRIS, func(): _menu_competences(c))
	retour.focus_entered.connect(func(): _anneau_cible.visible = false)
	_focus_premier()


func _menu_inspecter(c) -> void:
	_vider_menu()
	_titre_menu.text = "Inspecter"
	for x in combattants:
		if not x.vivant():
			continue
		var b := _bouton(x.nom, C_ALLIE if x.camp == "heros" else C_ENNEMI, func(): pass)
		b.focus_entered.connect(func():
			_placer_anneau(_anneau_cible, x)
			_montrer_fiche(_fiche_combattant(x)))
	_retour = func(): _menu_competences(c)
	var retour := _bouton("← Retour", C_GRIS, func(): _menu_competences(c))
	retour.focus_entered.connect(func(): _anneau_cible.visible = false)
	_focus_premier()


func _bouton(texte: String, couleur: Color, action: Callable) -> Button:
	var b := Button.new()
	b.text = texte
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_color_override("font_color", couleur)
	b.add_theme_color_override("font_focus_color", couleur.lightened(0.25))
	b.add_theme_color_override("font_hover_color", couleur.lightened(0.25))
	b.pressed.connect(action)
	# La souris donne aussi le focus : la fiche suit le survol comme au clavier.
	b.mouse_entered.connect(func(): b.grab_focus())
	_menu.add_child(b)
	return b


## Bouton de compétence : pastille et liseré à la couleur de son élément.
func _bouton_competence(comp: Dictionary, action: Callable) -> Button:
	var coul := _couleur_comp(comp)
	var texte: String = comp.nom
	if comp.get("element", "neutre") != "neutre":
		texte = "%s   ·  %s" % [comp.nom, Elements.nom(comp.element)]
	var b := _bouton("●  " + texte, coul.lightened(0.35), action)
	for etat in ["normal", "hover", "focus", "pressed"]:
		var s := (b.get_theme_stylebox(etat) as StyleBoxFlat).duplicate() as StyleBoxFlat
		s.border_width_left = 5
		s.border_color = coul if etat != "normal" else coul.darkened(0.25)
		if etat == "focus" or etat == "hover":
			s.bg_color = coul.darkened(0.55)
			s.bg_color.a = 0.95
		else:
			s.bg_color = coul.darkened(0.78)
			s.bg_color.a = 0.95
		b.add_theme_stylebox_override(etat, s)
	return b


func _couleur_comp(comp: Dictionary) -> Color:
	var e: String = comp.get("element", "neutre")
	return Elements.couleur(e) if e != "neutre" else Color(0.78, 0.76, 0.72)


func _focus_premier() -> void:
	if _menu.get_child_count() > 0:
		(_menu.get_child(0) as Button).grab_focus.call_deferred()


## Retour au menu précédent (Échap, B, clic droit). Vide = pas de retour possible.
var _retour := Callable()


## Combattant dont le menu d'actions est ouvert (pour les raccourcis), sinon null.
var _c_au_menu = null


func _unhandled_input(event: InputEvent) -> void:
	if _c_au_menu != null and event.is_pressed() and not event.is_echo():
		var raccourci := ""
		if InputMap.has_action("se_defendre") and event.is_action_pressed("se_defendre"):
			raccourci = "defendre"
		elif InputMap.has_action("passer") and event.is_action_pressed("passer"):
			raccourci = "passer"
		if raccourci != "":
			get_viewport().set_input_as_handled()
			var c = _c_au_menu
			soumettre_action(_action(c, raccourci, c))
			return
	var annuler: bool = event.is_action_pressed("ui_cancel") or (
		event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)
	if annuler and _retour.is_valid():
		get_viewport().set_input_as_handled()
		_retour.call()


func _vider_menu() -> void:
	_retour = Callable()
	_c_au_menu = null
	_titre_menu.text = ""
	for enfant in _menu.get_children():
		_menu.remove_child(enfant)
		enfant.queue_free()


# --- Fiches (stats complètes) ---

func _montrer_fiche(texte: String) -> void:
	_fiche_panneau.visible = true
	_fiche.text = texte


func _fiche_competence(c, comp: Dictionary) -> String:
	var coul := _couleur_comp(comp).to_html(false)
	var t := "[color=#%s][b]● %s[/b][/color]   " % [coul, comp.nom]
	var morceaux: PackedStringArray = []
	match comp.type:
		"degats":
			morceaux.append("Dégâts %s" % ("magiques (MAG / RÉS)" if comp.nature == "magique" else "physiques (ATQ / DÉF)"))
			morceaux.append("Puissance %.1f" % comp.puissance)
		"soin":
			morceaux.append("Soin, puissance %.1f" % comp.puissance)
		"effet":
			morceaux.append("Effet")
	if comp.get("element", "neutre") != "neutre":
		morceaux.append("Élément %s" % Elements.nom(comp.element))
	if comp.has("portee"):
		morceaux.append("Corps à corps (rangée avant)" if comp.portee == "melee" else "Distance (toute rangée)")
	t += "\n" + " · ".join(morceaux)
	t += "\n[color=#%s]%s[/color]" % [C_GRIS.to_html(false), comp.desc]
	if comp.type == "effet":
		for e in comp.effets:
			t += "\n• " + Combattant.texte_effet(e)
	return t


func _fiche_combattant(c) -> String:
	var titre_col := (C_ALLIE if c.camp == "heros" else C_ENNEMI).to_html(false)
	var elems := ", ".join(c.elements.map(func(e): return "[color=#%s]%s[/color]" % [Elements.couleur(e).to_html(false), Elements.nom(e)]))
	var t := "[color=#%s][b]%s[/b][/color]  %s · %s · rangée %s\n" % [
		titre_col, c.nom, c.role.capitalize(), elems, "avant" if c.rangee == "avant" else "arrière"]
	if c.creature:
		t += "Créature de %s · niveau %d" % [c.maitre.capitalize(), c.niveau]
		if not c.bonus_elements.is_empty():
			var bonus: PackedStringArray = []
			for e in c.bonus_elements:
				bonus.append("%s %+d %%" % [Elements.nom(e), int(round(c.bonus_elements[e] * 100))])
			t += " · puissance " + ", ".join(bonus)
		t += "\n"
	t += "[table=4]"
	t += "[cell][color=#%s]Stat   [/color][/cell][cell][color=#%s]Base   [/color][/cell][cell][color=#%s]Effets   [/color][/cell][cell][color=#%s]Final[/color][/cell]" % [
		C_GRIS.to_html(false), C_GRIS.to_html(false), C_GRIS.to_html(false), C_GRIS.to_html(false)]
	for s in Combattant.ORDRE_STATS:
		var nom: String = Combattant.NOMS_STATS[s]
		var b: float = c.base(s)
		var m: float = c.modificateur(s)
		var f: float = c.stat(s)
		var plate: bool = s in Combattant.STATS_PLATES
		var suffixe := " %" if plate else ""
		var mod_txt := "—"
		var col := C_TEXTE.to_html(false)
		if m != 0.0:
			mod_txt = ("%+d pts" % int(m)) if plate else ("%+d %%" % int(round(m * 100.0)))
			col = (C_BUFF if m > 0.0 else C_DEBUFF).to_html(false)
		var base_txt := "%d/%d" % [c.pv, c.pv_max] if s == "pv_max" else "%d%s" % [int(b), suffixe]
		var fin_txt := "%d/%d" % [c.pv, c.pv_max] if s == "pv_max" else "%d%s" % [int(round(f)), suffixe]
		t += "[cell]%s[/cell][cell]%s[/cell][cell][color=#%s]%s[/color][/cell][cell][color=#%s][b]%s[/b][/color][/cell]" % [
			nom, base_txt, col, mod_txt, col, fin_txt]
	t += "[/table]"
	var em: String = c.etat_moral()
	var col_m := (C_TEXTE if em == "normal" else C_DEBUFF).to_html(false)
	t += "\n[color=#%s]Moral %d / 100 · %s[/color]" % [col_m, int(round(c.moral)), _texte_moral(em)]
	t += "[color=#%s]  (Ébranlé sous %d : ATQ et MAG −%d %%, PRÉ −%d pts · Panique sous %d : %d %% de chances de perdre son tour · VOL %d réduit chaque perte de %d %%)[/color]" % [
		C_GRIS.to_html(false), Combattant.MORAL_EBRANLE, int(Combattant.MALUS_EBRANLE * 100), int(Combattant.MALUS_EBRANLE * 100),
		Combattant.MORAL_PANIQUE, Combattant.CHANCE_PANIQUE, int(c.stat("volonte")), int(round(100.0 - 10000.0 / (100.0 + c.stat("volonte"))))]
	if c.effets.is_empty():
		t += "\n[color=#%s]Aucun effet actif.[/color]" % C_GRIS.to_html(false)
	else:
		for e in c.effets:
			var col := (C_BUFF if e.valeur > 0.0 else C_DEBUFF).to_html(false)
			t += "\n[color=#%s]• %s[/color]" % [col, Combattant.texte_effet(e)]
	return t


# --- Visuels 3D ---

func _materiau(couleur: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_TOON
	mat.set_shader_parameter("couleur", couleur)
	var contour := ShaderMaterial.new()
	contour.shader = SHADER_CONTOUR
	mat.next_pass = contour
	return mat


func _creer_decor() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.14, 0.19)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.48, 0.58)
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_light_color = Color(0.22, 0.19, 0.25)
	env.fog_density = 0.02
	var monde := WorldEnvironment.new()
	monde.environment = env
	add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-55.0, 25.0, 0.0)
	soleil.light_color = Color(1.0, 0.93, 0.82)
	soleil.shadow_enabled = true
	add_child(soleil)
	var sol := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = 9.0
	disque.bottom_radius = 9.0
	disque.height = 0.2
	disque.material = _materiau(Color(0.40, 0.37, 0.31))
	sol.mesh = disque
	sol.position.y = -0.1
	add_child(sol)
	var cam := Camera3D.new()
	cam.position = Vector3(1.0, 9.0, 15.0)
	cam.fov = 42.0
	add_child(cam)
	cam.look_at(Vector3(1.0, 0.3, 0.0))
	cam.make_current()
	_anneau_actif = _creer_anneau(C_OR)
	_anneau_cible = _creer_anneau(C_ENNEMI)


func _creer_anneau(couleur: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var tore := TorusMesh.new()
	tore.inner_radius = 0.55
	tore.outer_radius = 0.72
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = couleur
	tore.material = mat
	m.mesh = tore
	m.visible = false
	add_child(m)
	var t := create_tween().set_loops()
	t.tween_property(m, "scale", Vector3(1.1, 1.0, 1.1), 0.5)
	t.tween_property(m, "scale", Vector3.ONE, 0.5)
	return m


func _placer_anneau(anneau: MeshInstance3D, c) -> void:
	if c == null or c.noeud == null:
		anneau.visible = false
		return
	anneau.visible = true
	anneau.position = c.noeud.position + Vector3(0.0, 0.04, 0.0)
	(anneau.mesh.material as StandardMaterial3D).albedo_color = C_OR if anneau == _anneau_actif else (
		C_ALLIE if c.camp == "heros" else C_ENNEMI)


func _creer_equipes() -> void:
	Elements.charger()
	COMPETENCES = Donnees.table("competences", "competences")
	var equipe: Array = Partie.equipe_active()
	var groupe := Donnees.entree("groupes", "groupes", Partie.combat_groupe)
	if groupe.is_empty():
		groupe = Donnees.entree("groupes", "groupes", "patrouille_imperiale")
	# Chaque héros est suivi de sa créature du Pacte, dans la même rangée.
	var camp_heros: Array = []
	for d in _fiches(equipe):
		camp_heros.append(d)
		if Partie.a_une_creature(d.id):
			var fc := Creature.fiche_combat(Partie.creature(d.id), d.id, d.get("rangee", "avant"))
			fc.competences = fc.competences.filter(func(c): return COMPETENCES.has(c))
			camp_heros.append(fc)
	# Bêtes sauvages : les héros (pas les créatures) peuvent tenter de les apprivoiser.
	if groupe.get("sauvage", false) and COMPETENCES.has("apprivoiser"):
		for d in camp_heros:
			if not d.get("creature", false):
				d.competences.append("apprivoiser")
	_placer_camp(camp_heros, "heros", 1.0)
	# Équilibrage façon JDR : budget de menace selon le nombre de héros (voir rencontres.gd).
	# Une paire héros + créature = un personnage de JDR ; un héros seul compte pour une demi-paire.
	var nb_heros := camp_heros.size() / 2.0
	var ennemis := _composer_ennemis(groupe, nb_heros)
	# Deux ennemis du même nom : on les distingue par une lettre (Sanglier A, Sanglier B).
	var compte := {}
	for d in ennemis:
		compte[d.nom] = int(compte.get(d.nom, 0)) + 1
	var vus := {}
	for d in ennemis:
		if compte[d.nom] > 1:
			vus[d.nom] = int(vus.get(d.nom, 0)) + 1
			d.nom = "%s %s" % [d.nom, "ABCDEFGH"[vus[d.nom] - 1]]
	_placer_camp(ennemis, "ennemis", -1.0)


## Niveau de l'équipe : moyenne des niveaux des créatures du Pacte (1 sans créature).
func _niveau_equipe() -> int:
	var niveaux: Array = []
	for id in Partie.equipe_active():
		if Partie.a_une_creature(id):
			niveaux.append(int(Partie.creature(id).get("niveau", 1)))
	if niveaux.is_empty():
		return 1
	return maxi(1, int(round(niveaux.reduce(func(a, x): return a + x, 0) / float(niveaux.size()))))


func _niveau_entree(e) -> int:
	if e is Dictionary and e.has("animal"):
		return int(e.get("niveau", 1))
	var id = e.id if e is Dictionary else e
	return int(Donnees.entree("combattants", "combattants", str(id)).get("niveau", 1))


## Ennemis du groupe pour nb_heros héros : on remplit le budget de menace, en affaiblissant
## ou en renforçant (élite) certains ennemis. Le détail va dans le journal du jeu.
func _composer_ennemis(groupe: Dictionary, nb_heros: float) -> Array:
	var niv_eq := _niveau_equipe()
	var entrees: Array = groupe.get("ennemis", []).map(func(e): return {"entree": e, "niveau": _niveau_entree(e)})
	var compo := Rencontres.composer(entrees, str(groupe.get("menace", "moderee")), nb_heros, niv_eq, int(groupe.get("max", 0)))
	var par_rang := maxi(1, int(Rencontres.regles().get("niveaux_par_rang", 3)))
	var liste: Array = []
	for ch in compo.ennemis:
		var e = ch.entree
		var aj: int = ch.ajustement
		var fiches: Array
		if e is Dictionary and e.has("animal"):
			# Bête : l'ajustement change vraiment son niveau.
			var e2: Dictionary = e.duplicate()
			e2.niveau = maxi(1, int(ch.niveau) + aj * par_rang)
			fiches = _fiches([e2])
		else:
			fiches = _fiches([e])
			for d in fiches:
				var f := Rencontres.facteurs(aj)
				for st in f:
					if d.has(st):
						d[st] = maxi(1, int(round(float(d[st]) * float(f[st]))))
		for d in fiches:
			if aj != 0:
				d.role = "%s · %s" % [d.get("role", ""), Rencontres.nom_ajustement(aj)]
			d.ajustement = aj
			liste.append(d)
	Journal.info("Rencontre « %s » : %.1f paires héros + créature, niveau %d, menace %s, budget %d, dépensé %d → %s" % [
		groupe.get("nom", "?"), nb_heros, niv_eq, groupe.get("menace", "moderee"), compo.budget, compo.depense,
		", ".join(liste.map(func(d): return "%s%s" % [d.nom, (" (%s)" % Rencontres.nom_ajustement(d.ajustement)) if d.ajustement != 0 else ""]))])
	return liste


## Données des combattants à partir de leurs identifiants ; une compétence inconnue est ignorée.
func _fiches(ids: Array) -> Array:
	var liste: Array = []
	for id in ids:
		if id is Dictionary and id.has("id"):
			id = id.id  # {id} : combattant ordinaire
		if id is Dictionary:
			# Bête sauvage : {animal, niveau} → stats de créature de ce niveau.
			var bete := Creature.nouvelle(id.get("animal", ""))
			if bete.is_empty() or Creature.animal(id.get("animal", "")).is_empty():
				continue
			bete.niveau = int(id.get("niveau", 1))
			var fb := Creature.fiche_combat(bete, "", Creature.animal(bete.animal).get("rangee", "avant"))
			fb.id = "sauvage_%d" % liste.size()
			fb.nom = Creature.animal(bete.animal).get("nom", bete.animal)
			fb.role = "bête sauvage"
			fb.sauvage = true
			fb.animal = bete.animal
			fb.creature = false
			fb.erase("maitre")
			fb.competences = fb.competences.filter(func(c): return COMPETENCES.has(c))
			Partie.voir_animal(bete.animal)
			liste.append(fb)
			continue
		var d := Donnees.entree("combattants", "combattants", id).duplicate(true)
		if d.is_empty():
			push_warning("Combattant inconnu : " + str(id))
			continue
		d.id = id
		# Stats changées par la triche (console) ou la progression.
		var modifs: Dictionary = Partie.modifs_combattants.get(id, {})
		for s in modifs:
			d[s] = modifs[s]
		var comps: Array = d.get("competences", [])
		d.competences = comps.filter(func(c): return COMPETENCES.has(c))
		if d.competences.is_empty():
			d.competences = ["attaque"] if COMPETENCES.has("attaque") else []
		liste.append(d)
	return liste


func _placer_camp(liste: Array, camp: String, cote: float) -> void:
	var par_rangee := {"avant": [], "arriere": []}
	for d in liste:
		var c = Combattant.creer(d)
		c.camp = camp
		if not par_rangee.has(c.rangee):
			c.rangee = "avant"
		c.couleur = Elements.couleur(c.element_principal())
		par_rangee[c.rangee].append(c)
		combattants.append(c)
	for rangee in par_rangee:
		var groupe: Array = par_rangee[rangee]
		var x := cote * (2.0 if rangee == "avant" else 4.0)
		for i in groupe.size():
			var z := (i - (groupe.size() - 1) / 2.0) * 2.4
			_creer_visuel(groupe[i], Vector3(x, 0.0, z))


func _creer_visuel(c, pos: Vector3) -> void:
	var n := Node3D.new()
	n.position = pos
	var corps := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.30 if c.creature else 0.35
	capsule.height = 1.0 if c.creature else (1.6 if c.camp == "heros" else 1.4)
	capsule.material = _materiau(c.couleur)
	corps.mesh = capsule
	corps.position.y = capsule.height / 2.0
	n.add_child(corps)
	var e := Label3D.new()
	e.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	e.position.y = 1.55 if c.creature else 2.15
	e.font_size = 36
	e.outline_size = 12
	e.pixel_size = 0.006
	e.modulate = C_TEXTE
	n.add_child(e)
	add_child(n)
	c.noeud = n
	c.etiquette = e


func _elan(acteur, cible) -> void:
	if acteur.noeud == null or cible.noeud == null:
		return
	var depart: Vector3 = acteur.noeud.position
	var vers: Vector3 = depart.lerp(cible.noeud.position, 0.3)
	var t := create_tween()
	t.tween_property(acteur.noeud, "position", vers, 0.15)
	t.tween_property(acteur.noeud, "position", depart, 0.15)
	await t.finished


func _secouer(c) -> void:
	if c.noeud == null:
		return
	var p: Vector3 = c.noeud.position
	var t := create_tween()
	for i in 3:
		t.tween_property(c.noeud, "position", p + Vector3(0.0, 0.0, 0.12 * (1 if i % 2 == 0 else -1)), 0.04)
	t.tween_property(c.noeud, "position", p, 0.04)


func _bulle(c, texte: String, couleur: Color, hauteur := 0.0) -> void:
	if c.noeud == null:
		return
	var b := Label3D.new()
	b.text = texte
	b.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	b.font_size = 64
	b.outline_size = 18
	b.pixel_size = 0.007
	b.modulate = couleur
	b.no_depth_test = true
	b.position = c.noeud.position + Vector3(0.0, 2.6 + hauteur, 0.0)
	add_child(b)
	var t := create_tween()
	t.set_parallel()
	t.tween_property(b, "position:y", b.position.y + 0.8, 0.9)
	t.tween_property(b, "modulate:a", 0.0, 0.5).set_delay(0.5)
	t.chain().tween_callback(b.queue_free)


## Étiquette courte d'un effet pour le dessus de la tête : « ▲ATQ 3 ».
func _tag_effet(e: Dictionary) -> String:
	var fleche := "▲" if e.valeur > 0.0 else "▼"
	var nom: String = Combattant.NOMS_STATS.get(e.stat, e.stat)
	if e.stat == "provoque":
		return "◆Provoc %d" % e.tours
	if e.get("jusqu_au_tour", false):
		return "%s%s" % [fleche, nom]
	return "%s%s %d" % [fleche, nom, e.tours]


# --- Interface ---

func _theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 16
	var panneau := StyleBoxFlat.new()
	panneau.bg_color = C_FOND
	panneau.border_color = C_BRONZE
	panneau.set_border_width_all(2)
	panneau.set_corner_radius_all(6)
	panneau.set_content_margin_all(10)
	panneau.shadow_color = Color(0, 0, 0, 0.45)
	panneau.shadow_size = 6
	th.set_stylebox("panel", "PanelContainer", panneau)
	var bouton := StyleBoxFlat.new()
	bouton.bg_color = C_FOND_CLAIR
	bouton.border_color = Color(0.30, 0.25, 0.20)
	bouton.set_border_width_all(1)
	bouton.set_corner_radius_all(4)
	bouton.content_margin_left = 12
	bouton.content_margin_right = 12
	bouton.content_margin_top = 6
	bouton.content_margin_bottom = 6
	th.set_stylebox("normal", "Button", bouton)
	var actif := bouton.duplicate() as StyleBoxFlat
	actif.bg_color = Color(0.30, 0.22, 0.13, 0.95)
	actif.border_color = C_OR
	actif.set_border_width_all(2)
	th.set_stylebox("focus", "Button", actif)
	th.set_stylebox("hover", "Button", actif)
	th.set_stylebox("pressed", "Button", actif)
	th.set_color("font_color", "Button", C_TEXTE)
	th.set_color("font_color", "Label", C_TEXTE)
	th.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.8))
	th.set_constant("outline_size", "Label", 4)
	th.set_color("default_color", "RichTextLabel", C_TEXTE)
	th.set_font_size("normal_font_size", "RichTextLabel", 15)
	th.set_font_size("bold_font_size", "RichTextLabel", 15)
	var fond_barre := StyleBoxFlat.new()
	fond_barre.bg_color = Color(0.05, 0.04, 0.06)
	fond_barre.set_corner_radius_all(3)
	th.set_stylebox("background", "ProgressBar", fond_barre)
	return th


func _creer_interface() -> void:
	var calque := CanvasLayer.new()
	add_child(calque)
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.theme = _theme()
	calque.add_child(racine)

	# Ordre des tours, en haut.
	var haut := PanelContainer.new()
	haut.anchor_right = 1.0
	haut.offset_left = 16.0
	haut.offset_right = -16.0
	haut.offset_top = 10.0
	haut.offset_bottom = 54.0
	haut.clip_contents = true
	racine.add_child(haut)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 8)
	haut.add_child(ligne)
	var titre := Label.new()
	titre.text = "8 PROCHAINS TOURS"
	titre.add_theme_color_override("font_color", C_OR)
	ligne.add_child(titre)
	_ordre_box = HBoxContainer.new()
	_ordre_box.add_theme_constant_override("separation", 6)
	ligne.add_child(_ordre_box)

	# Journal, sous l'ordre.
	_journal = RichTextLabel.new()
	_journal.bbcode_enabled = true
	_journal.fit_content = true
	_journal.scroll_active = false
	_journal.anchor_left = 0.27
	_journal.anchor_right = 0.73
	_journal.offset_top = 62.0
	_journal.offset_bottom = 150.0
	_journal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_journal.add_theme_constant_override("outline_size", 5)
	_journal.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	racine.add_child(_journal)

	# Ennemis, en haut à gauche.
	var colonne_ennemis := VBoxContainer.new()
	colonne_ennemis.offset_left = 16.0
	colonne_ennemis.offset_top = 64.0
	colonne_ennemis.offset_right = 266.0
	colonne_ennemis.add_theme_constant_override("separation", 6)
	racine.add_child(colonne_ennemis)

	# Héros, en bas à gauche.
	var rangee_heros := HBoxContainer.new()
	rangee_heros.anchor_top = 1.0
	rangee_heros.anchor_bottom = 1.0
	rangee_heros.offset_left = 16.0
	rangee_heros.offset_top = -132.0
	rangee_heros.offset_bottom = -16.0
	rangee_heros.offset_right = 916.0
	rangee_heros.add_theme_constant_override("separation", 8)
	racine.add_child(rangee_heros)

	var colonnes := {}  # id héros -> colonne (sa carte, puis celle de sa créature)
	for c in combattants:
		if c.camp == "heros":
			var cle: String = c.maitre if c.creature else c.id
			if not colonnes.has(cle):
				var v := VBoxContainer.new()
				v.add_theme_constant_override("separation", 4)
				rangee_heros.add_child(v)
				colonnes[cle] = v
			colonnes[cle].add_child(_creer_carte(c, 216.0, c.creature))
			if c.creature:
				rangee_heros.offset_top = -206.0
		else:
			colonne_ennemis.add_child(_creer_carte(c, 250.0))

	# Fiche détaillée, à droite.
	_fiche_panneau = PanelContainer.new()
	_fiche_panneau.anchor_left = 1.0
	_fiche_panneau.anchor_right = 1.0
	_fiche_panneau.offset_left = -384.0
	_fiche_panneau.offset_right = -16.0
	_fiche_panneau.offset_top = 64.0
	_fiche_panneau.offset_bottom = 424.0
	_fiche_panneau.visible = false
	racine.add_child(_fiche_panneau)
	_fiche = RichTextLabel.new()
	_fiche.bbcode_enabled = true
	_fiche.scroll_active = true
	_fiche.mouse_filter = Control.MOUSE_FILTER_PASS
	_fiche_panneau.add_child(_fiche)

	# Menu de commandes, en bas à droite.
	var menu := PanelContainer.new()
	menu.anchor_left = 1.0
	menu.anchor_right = 1.0
	menu.anchor_top = 1.0
	menu.anchor_bottom = 1.0
	menu.offset_left = -344.0
	menu.offset_right = -16.0
	menu.offset_top = -284.0
	menu.offset_bottom = -16.0
	racine.add_child(menu)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 6)
	menu.add_child(colonne)
	_titre_menu = Label.new()
	_titre_menu.add_theme_color_override("font_color", C_OR)
	_titre_menu.add_theme_font_size_override("font_size", 18)
	colonne.add_child(_titre_menu)
	# La liste défile si elle est trop longue (le focus la fait suivre).
	var defil := ScrollContainer.new()
	defil.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defil.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defil.follow_focus = true
	colonne.add_child(defil)
	_menu = VBoxContainer.new()
	_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu.add_theme_constant_override("separation", 4)
	defil.add_child(_menu)
	var aide := Label.new()
	aide.text = "Entrée / A : valider  ·  Échap / B / clic droit : retour  ·  %s / X : se défendre  ·  %s / Y : passer" % [
		Controles.touche("se_defendre"), Controles.touche("passer")]
	aide.add_theme_font_size_override("font_size", 11)
	aide.add_theme_color_override("font_color", C_GRIS)
	colonne.add_child(aide)

	_banniere = Label.new()
	_banniere.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banniere.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banniere.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banniere.add_theme_font_size_override("font_size", 84)
	_banniere.add_theme_constant_override("outline_size", 16)
	_banniere.visible = false
	racine.add_child(_banniere)


## Carte d'un combattant : nom, élément, rangée, barre de PV, effets actifs.
func _creer_carte(c, largeur: float, compacte := false) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size.x = largeur
	var style := StyleBoxFlat.new()
	style.bg_color = C_FOND
	style.border_color = C_BRONZE
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	p.add_child(col)

	var entete := HBoxContainer.new()
	col.add_child(entete)
	var nom := Label.new()
	nom.text = c.nom
	nom.add_theme_font_size_override("font_size", 17)
	nom.add_theme_color_override("font_color", C_ALLIE.lightened(0.3) if c.camp == "heros" else C_ENNEMI.lightened(0.2))
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nom.clip_text = true
	entete.add_child(nom)
	var pastille := Label.new()
	pastille.text = "● %s" % Elements.nom(c.element_principal())
	pastille.add_theme_font_size_override("font_size", 13)
	pastille.add_theme_color_override("font_color", c.couleur.lightened(0.25))
	entete.add_child(pastille)

	if compacte:
		style.set_content_margin_all(5)
		nom.add_theme_font_size_override("font_size", 14)
		nom.text = "%s  niv. %d" % [c.nom, c.niveau]
	else:
		var info := Label.new()
		info.text = "%s · %s" % [c.role.capitalize(), "avant" if c.rangee == "avant" else "arrière"]
		info.add_theme_font_size_override("font_size", 12)
		info.add_theme_color_override("font_color", C_GRIS)
		col.add_child(info)

	var barre := ProgressBar.new()
	barre.show_percentage = false
	barre.custom_minimum_size.y = 12
	barre.max_value = c.pv_max
	var remplissage := StyleBoxFlat.new()
	remplissage.set_corner_radius_all(3)
	barre.add_theme_stylebox_override("fill", remplissage)
	col.add_child(barre)
	var pv := Label.new()
	pv.add_theme_font_size_override("font_size", 13)
	col.add_child(pv)

	var effets := RichTextLabel.new()
	effets.bbcode_enabled = true
	effets.fit_content = true
	effets.scroll_active = false
	effets.custom_minimum_size.y = 14 if compacte else 18
	if compacte:
		barre.custom_minimum_size.y = 8
		pv.add_theme_font_size_override("font_size", 11)
	effets.add_theme_font_size_override("normal_font_size", 12)
	col.add_child(effets)

	_cartes[c] = {"panneau": p, "style": style, "barre": barre, "remplissage": remplissage, "pv": pv, "effets": effets}
	return p


func _maj_interface() -> void:
	for c in combattants:
		# Étiquette 3D : nom, PV, effets.
		if c.etiquette:
			var tags: PackedStringArray = []
			for e in c.effets:
				tags.append(_tag_effet(e))
			if c.etat_moral() != "normal":
				tags.append(_texte_moral(c.etat_moral()).to_upper())
			c.etiquette.text = c.nom + ("\n" + "  ".join(tags) if not tags.is_empty() else "")
			c.etiquette.visible = c.vivant()
		var carte: Dictionary = _cartes.get(c, {})
		if carte.is_empty():
			continue
		var ratio := float(c.pv) / float(c.pv_max)
		var barre: ProgressBar = carte.barre
		create_tween().tween_property(barre, "value", float(c.pv), 0.25)
		(carte.remplissage as StyleBoxFlat).bg_color = Color(0.35, 0.80, 0.42) if ratio > 0.5 else (
			Color(0.92, 0.72, 0.25) if ratio > 0.25 else Color(0.90, 0.30, 0.25))
		(carte.pv as Label).text = "PV %d / %d · Moral %d" % [c.pv, c.pv_max, int(round(c.moral))]
		var morceaux: PackedStringArray = []
		var etat_m: String = c.etat_moral()
		if etat_m != "normal" and c.vivant():
			morceaux.append("[color=#%s][b]%s[/b][/color]" % [C_DEBUFF.to_html(false), _texte_moral(etat_m)])
		for e in c.effets:
			var coul := (C_BUFF if e.valeur > 0.0 else C_DEBUFF).to_html(false)
			morceaux.append("[color=#%s]%s[/color]" % [coul, Combattant.texte_effet(e)])
		(carte.effets as RichTextLabel).text = "  ".join(morceaux) if not morceaux.is_empty() else "[color=#%s]—[/color]" % C_GRIS.to_html(false)
		var style: StyleBoxFlat = carte.style
		style.border_color = C_OR if c == _actif and not _fini else C_BRONZE
		style.set_border_width_all(3 if c == _actif else 2)
		(carte.panneau as Control).modulate = Color(1, 1, 1, 1.0 if c.vivant() else 0.4)


func _texte_moral(etat: String) -> String:
	return {"normal": "serein", "ebranle": "Ébranlé", "panique": "Panique"}.get(etat, etat)


func _maj_ordre(actif) -> void:
	for enfant in _ordre_box.get_children():
		enfant.queue_free()
	var liste: Array = [actif]
	liste.append_array(_prevision_tours(7))
	for i in liste.size():
		var c = liste[i]
		var est_actif := i == 0
		var puce := PanelContainer.new()
		var s := StyleBoxFlat.new()
		var cote: Color = C_ALLIE if c.camp == "heros" else C_ENNEMI
		s.bg_color = cote.darkened(0.6) if not est_actif else cote.darkened(0.3)
		s.border_color = C_OR if est_actif else cote.darkened(0.2)
		s.set_border_width_all(2 if est_actif else 1)
		s.set_corner_radius_all(4)
		s.content_margin_left = 8
		s.content_margin_right = 8
		s.content_margin_top = 1
		s.content_margin_bottom = 1
		puce.add_theme_stylebox_override("panel", s)
		var l := Label.new()
		l.text = c.nom if i > 0 else "▶ " + c.nom
		l.add_theme_font_size_override("font_size", 15 if est_actif else 13)
		puce.add_child(l)
		puce.tooltip_text = "VIT %d" % int(c.stat("vitesse"))
		_ordre_box.add_child(puce)


func _ecrire(texte: String) -> void:
	_lignes_journal.append(texte)
	if _lignes_journal.size() > 4:
		_lignes_journal = _lignes_journal.slice(_lignes_journal.size() - 4)
	if _journal:
		_journal.text = "[center]" + "\n".join(_lignes_journal) + "[/center]"
