extends Node3D
## Arène de combat au tour par tour (prototype de l'étape 3).
## 4 héros contre un groupe d'ennemis. Ordre des tours selon la vitesse, formation
## avant / arrière, éléments d'après la « Boussole des éléments ».
## Toutes les stats, les effets et les prévisions de dégâts sont affichés.

const FicheCompetence := preload("res://scripts/systeme/fiche_competence.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const Combattant := preload("res://scripts/combat/combattant.gd")
const Regles := preload("res://scripts/combat/regles.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Empire := preload("res://scripts/systeme/empire.gd")
const Outils := preload("res://scripts/systeme/outils.gd")
const Creature := preload("res://scripts/creatures/creature.gd")
const Rencontres := preload("res://scripts/combat/rencontres.gd")
const IA := preload("res://scripts/combat/ia.gd")
const Controles := preload("res://scripts/systeme/controles.gd")
const Options := preload("res://scripts/systeme/options.gd")
const Voies := preload("res://scripts/systeme/voies.gd")
const SHADER_TOON := preload("res://shaders/toon.gdshader")
const SHADER_CONTOUR := preload("res://shaders/contour.gdshader")

## Compétences, héros et ennemis : lus dans donnees/*.json (voir docs/MODDING.md).
var COMPETENCES := {}

# Palette de l'interface : celle de la Charte du Reliquaire (donnees/charte.json).
const Charte := preload("res://scripts/systeme/charte.gd")
const Icones := preload("res://scripts/interface/icones.gd")
const Alterations := preload("res://scripts/interface/alterations.gd")
const Alignement := preload("res://scripts/systeme/alignement.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const Etages := preload("res://scripts/monde/etages.gd")
const Personnages := preload("res://scripts/monde/personnages.gd")
const Modeles := preload("res://scripts/monde/modeles.gd")
const Sons := preload("res://scripts/systeme/sons.gd")
const EvolutionVisuel := preload("res://scripts/combat/evolution_visuel.gd")
const Artisanat := preload("res://scripts/systeme/artisanat.gd")
const C_FOND := Color("161f29eb")       # pierre
const C_FOND_CLAIR := Color("1d2834f2") # pierre claire
const C_BRONZE := Color("8a7444")       # or éteint (filets au repos)
const C_OR := Color("c9a961")
const C_OR_PALE := Color("e6d3a0")
const C_TEXTE := Color("ece6d6")        # ivoire
const C_GRIS := Color("93a0ab")         # brume
const C_ALLIE := Color("9fe3e0")        # cristal
const C_ENNEMI := Color("d9505e")       # sang impérial
const C_MORAL := Color("e2b85a")
const EffetsSorts := preload("res://scripts/combat/effets_sorts.gd")
const C_BUFF := Color("9ee6b0")
const C_DEBUFF := Color("f29a8f")
const C_FUSION := Color("54d8f2")      # cristal vif : jauge et fusion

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
var _liste_ennemis: VBoxContainer
## Hauteur du bandeau de l'équipe, en bas de l'écran.
const HAUTEUR_BANDEAU := 132.0
## Fortune (Règles du Pacte) : points de relance restants par héros pour ce combat (sa créature y puise aussi).
var fortune := {}
signal _fortune_choisie(oui: bool)


func _ready() -> void:
	add_to_group("arene")
	if not Partie.simulation:
		_auto = bool(Options.valeur("combat_auto", false))
		Engine.time_scale = float(_vitesse())
	tree_exiting.connect(func(): if not Partie.simulation: Engine.time_scale = 1.0)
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
	Sons.ambiance("")
	# Musique : celle du groupe (groupes.json › musique, ex. combat final), celle du gardien
	# (« gardien_<id> »), sinon le thème commun des gardiens ou du combat.
	var g_mus := str(Donnees.entree("groupes", "groupes", Partie.combat_groupe).get("musique", ""))
	var gardiens_ici := combattants.filter(func(x): return not x.gardien.is_empty())
	if not gardiens_ici.is_empty():
		Sons.musique_parmi([g_mus, "gardien_" + str(gardiens_ici[0].id), "gardien"])
	else:
		Sons.musique_parmi([g_mus, "combat"])
	_ecrire("[color=#%s]Des ennemis surgissent ![/color]" % C_ENNEMI.to_html(false))
	_echo = Donnees.entree("groupes", "groupes", Partie.combat_groupe).get("echo", {})
	if not _echo.is_empty():
		_ecrire("[color=#%s]Condition de l'Écho : vaincre %s. Sinon, il se dissipe sans rien laisser.[/color]" % [C_OR.to_html(false), str(_echo.get("condition", {}).get("texte", ""))])
	if Donnees.entree("groupes", "groupes", Partie.combat_groupe).get("fosse_sans_fond", false):
		_ecrire("[color=#%s]Fosse sans fond : manche %d. Les blessures restent d'une manche à l'autre.[/color]" % [C_OR.to_html(false), int(Partie.drapeaux.get("fosse_sf_manche", 0)) + 1])
	await _attendre(0.8)
	if _victoire_immediate():
		return
	# Jauge de départ = VIT × 10 : les plus rapides ouvrent.
	for c in combattants:
		c.jauge = c.stat("vitesse") * 10.0 + float(c.get_meta("jauge_panoplie", 0.0)) + float(c.speciaux.get("jauge_depart", 0.0))
		_pouvoir_legendaire(c)
		# Veille (passif du Guérisseur) : régénération pour tout le combat.
		if float(c.speciaux.get("regen_permanent", 0.0)) > 0.0:
			c.ajouter_effet({"id": "veille", "stat": "regen", "valeur": float(c.speciaux.regen_permanent), "tours": 999}, false)
		# Alignement : Serment « Jamais en arrière », Équilibre, Serment « Cœur ferme ».
		if float(c.speciaux.get("defense_avant", 0.0)) > 0.0 and c.rangee == "avant":
			c.ajouter_effet({"id": "serment_avant", "stat": "defense", "valeur": float(c.speciaux.defense_avant), "tours": 999}, false)
		# Affixe « Pertes de Moral réduites » : s'ajoute aux autres réductions.
		if float(c.speciaux.get("moral_affixe", 0.0)) > 0.0:
			c.reduction_moral = minf(0.9, c.reduction_moral + float(c.speciaux.moral_affixe))
		if float(c.speciaux.get("equilibre_moral", 0.0)) > 0.0:
			c.reduction_moral = maxf(c.reduction_moral, float(c.speciaux.equilibre_moral))
		var cf := float(c.speciaux.get("moral_voisins", 0.0))
		if cf > 0.0:
			for x in combattants:
				if x.camp == c.camp and x.rangee == c.rangee:
					x.reduction_moral = maxf(x.reduction_moral, cf)
		# Présence (passif du Héraut) : toute l'équipe perd moins de Moral.
		var pr := float(c.speciaux.get("presence", 0.0))
		if pr > 0.0:
			for x in combattants:
				if x.camp == c.camp:
					x.reduction_moral = maxf(x.reduction_moral, pr)
	if Partie.combat_surprise:
		# Infiltration réussie : tout le groupe agit avant l'ennemi.
		Partie.combat_surprise = false
		for c in combattants:
			if c.camp == "heros":
				c.jauge = JAUGE_TOUR - 1.0 - (100.0 - c.stat("vitesse"))
			else:
				c.jauge = 0.0
		_ecrire("[color=#%s]Attaque surprise ! Le groupe frappe le premier.[/color]" % C_OR.to_html(false))
	for c in combattants:
		if c.camp == "heros" and not c.creature:
			# Contrainte du Pacte « Fortune éteinte » : aucun point de Fortune.
			fortune[str(c.id)] = 0 if Partie.contrainte("fortune_eteinte") else 1
		elif c.camp == "ennemis" and not c.sauvage and not Partie.simulation:
			var vus: Array = Partie.drapeaux.get("codex_ennemis", [])
			var base := str(c.id).get_slice("#", 0)
			if Donnees.entree("combattants", "combattants", base).size() > 0 and not base in vus:
				vus.append(base)
				Partie.drapeaux["codex_ennemis"] = vus
	while not _fini:
		var c = _prochain()
		if c == null:
			break
		c.debut_tour()
		_effets_debut(c)
		if not c.vivant():
			_verifier_fusions()
			_maj_interface()
			_verifier_fin()
			continue
		_gagner_fusion(c, 1.0, "par_tour")
		_actif = c
		_maj_ordre(c)
		_maj_interface()
		_placer_anneau(_anneau_actif, c)
		if not c.gardien.is_empty():
			_embraser(c)
			await _repousse(c)
		else:
			_repousse_flore(c)
		var perd_tour: bool = await _sonne(c)
		if not perd_tour:
			perd_tour = await _statut_bloque(c)
		if perd_tour:
			pass
		elif await _moral_debut_tour(c):
			_serment_rangee(c)
			if c.camp == "heros" and not c.allie and not await _possession(c):
				await _tour_joueur(c)
			else:
				await _tour_ennemi(c)
		c.fin_tour()
		_verifier_fusions()
		await _verifier_phases()
		_maj_interface()
		_verifier_fin()
		await _attendre(0.35)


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
	if await _proposer_fortune(c, "%s panique et va perdre son tour (%d %%)." % [c.nom, int(Combattant.CHANCE_PANIQUE)]):
		if rng.randf() * 100.0 >= Combattant.CHANCE_PANIQUE:
			_ecrire("%s se reprend." % c.nom)
			return true
		_ecrire("La relance ne suffit pas.")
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
	await _attendre(0.6)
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
	if Partie.simulation and _fusion_possible(c):
		_fusionner(c)
	# Combat automatique : le héros et sa créature jouent seuls (meilleure action prévue).
	if _auto and not Partie.simulation and Partie.controleur(proprio) == "local":
		_suivre_progres_auto()
	if _auto and not Partie.simulation and Partie.controleur(proprio) == "local":
		await _attendre(0.3)
		await _executer_action(_action_auto(c))
		return
	_cat_menu = ""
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
	if id_comp.begins_with("objet_"):
		return _soumettre_objet(c, id_comp, ic)
	var face_equilibre: bool = c.competences.any(func(x): return id_comp in _faces_equilibre(c, str(x)))
	if not (id_comp in c.competences or id_comp in ACTIONS_COMMUNES or face_equilibre) or not COMPETENCES.has(id_comp):
		return false
	var sceau := str(action.get("sceau", ""))
	if sceau != "" and int(Partie.inventaire.get(sceau, 0)) <= 0:
		return false
	if _silence_bloque(c, id_comp):
		return false
	var comp: Dictionary = COMPETENCES[id_comp]
	if ic < 0 or ic >= combattants.size():
		return false
	var cible = combattants[ic]
	if comp.cible == "soi":
		if cible != c:
			return false
	else:
		var camp: String = c.camp if comp.cible in ["allie", "allie_ko"] else ("ennemis" if c.camp == "heros" else "heros")
		if not cible in _cibles_valides(c, comp, camp):
			return false
	var validee := {"acteur": ia, "competence": id_comp, "cible": ic}
	if sceau != "":
		validee["sceau"] = sceau
	_action_validee.emit(validee)
	return true


## Objet du sac : un héros seulement (pas une créature), sur un allié debout, s'il en reste.
var _gardiens_appeles: Array = []


## Gardiens Libérés qu'on peut encore appeler dans ce combat (seulement contre un boss).
func gardiens_appelables() -> Array:
	if not Donnees.entree("groupes", "groupes", Partie.combat_groupe).get("boss", false):
		return []
	var l: Array = []
	for g in Partie.SORTS_GARDIENS:
		if str(Partie.drapeaux.get(g, "")) == "libere" and not g in _gardiens_appeles \
				and not Donnees.entree("gardiens", "gardiens", g).is_empty():
			l.append(g)
	return l


func _appel_gardien(acteur, gid: String) -> void:
	var fiche := Donnees.entree("gardiens", "gardiens", gid)
	var a: Dictionary = fiche.get("appel", {})
	_gardiens_appeles.append(gid)
	var coul := Elements.couleur(str(fiche.get("element", "neutre")))
	Sons.jouer("effet")
	_ecrire("[color=#%s]%s appelle %s ![/color] %s" % [coul.to_html(false), acteur.nom, fiche.get("nom", gid), a.get("texte", "")])
	_bulle(acteur, fiche.get("nom", gid), coul, 1.2)
	var allies := combattants.filter(func(x): return x.camp == acteur.camp and x.vivant())
	var ennemis := combattants.filter(func(x): return x.camp != acteur.camp and x.vivant())
	match str(a.get("effet", "")):
		"soin":
			for x in allies:
				var g := int(round(x.pv_max * float(a.get("valeur", 0.0))))
				x.pv = mini(x.pv_max, x.pv + g)
				_bulle(x, "+%d" % g, C_BUFF)
		"degats":
			for x in ennemis:
				var boss: bool = not x.gardien.is_empty() or Donnees.entree("groupes", "groupes", Partie.combat_groupe).get("boss", false) and x == ennemis[0]
				var d := maxi(1, int(round(x.pv_max * float(a.get("valeur", 0.0)) * (0.5 if boss else 1.0))))
				if Partie.dieu and x.camp == "heros":
					d = 0
				x.pv = maxi(0, x.pv - d)
				_bulle(x, str(d), coul, 0.0, str(fiche.get("element", "neutre")))
				_secouer(x)
				if a.has("jauge"):
					x.jauge = maxf(0.0, x.jauge + float(a.jauge))
				if x.vivant():
					for e in a.get("effets_cible", []):
						x.ajouter_effet(e, false)
				else:
					Sons.jouer("ko")
					_moral_chute(x)
					_ecrire("[color=#%s]%s est vaincu.[/color]" % [C_GRIS.to_html(false), x.nom])
					if x.noeud:
						x.noeud.visible = false
		"elan":
			for x in allies:
				x.jauge = x.jauge + float(a.get("valeur", 0.0))
	if str(a.get("effet", "")) != "degats":
		for x in allies:
			for e in a.get("effets", []):
				x.ajouter_effet(e, x == acteur)
	_maj_interface()
	await _attendre(0.8)


func _soumettre_objet(c, id_comp: String, ic: int) -> bool:
	var id_objet := id_comp.trim_prefix("objet_")
	var objet := Donnees.entree("objets", "objets", id_objet)
	if c.creature or not objet.get("combat", false) or _reste_besace(c, id_objet) <= 0:
		return false
	if ic < 0 or ic >= combattants.size():
		return false
	var cible = combattants[ic]
	if not cible in _cibles_objet(c, objet):
		return false
	_action_validee.emit({"acteur": combattants.find(c), "competence": id_comp, "cible": ic})
	return true


## Cibles permises d'un objet : un allié debout (défaut), un allié à terre (Phénix), un ennemi (Bombe).
func _cibles_objet(c, objet: Dictionary) -> Array:
	match str(objet.get("cible", "allie")):
		"allie_ko":
			return combattants.filter(func(x): return x.camp == c.camp and x.pv <= 0 and not x.enfui and not x.invocation)
		"ennemi":
			return combattants.filter(func(x): return x.camp != c.camp and x.vivant())
	return combattants.filter(func(x): return x.camp == c.camp and x.vivant())


func _utiliser_objet(acteur, id_objet: String, cible) -> void:
	Sons.jouer_parmi(["objet"], 0.0)
	var objet := Donnees.entree("objets", "objets", id_objet)
	var effet: Dictionary = objet.get("effet", {})
	Partie.ajouter_objet(id_objet, -1)
	var cle_b := "%s|%s" % [acteur.id, id_objet]
	_besace_utilises[cle_b] = int(_besace_utilises.get(cle_b, 0)) + 1
	if acteur.camp == "heros":
		_echo_objets += 1
	var textes: PackedStringArray = []
	if effet.has("soin_pct"):
		var soin := _soin_recu(cible, cible.pv_max * float(effet.soin_pct) / 100.0 * (1.0 + float(acteur.speciaux.get("objets_mult", 0.0))))
		cible.pv = mini(cible.pv_max, cible.pv + soin)
		_bulle(cible, "+%d" % soin, C_BUFF)
		textes.append("+%d PV" % soin)
	if effet.has("moral"):
		cible.gagner_moral(float(effet.moral))
		_bulle(cible, "Moral +%d" % int(effet.moral), C_MORAL, 0.6)
		textes.append("Moral +%d" % int(effet.moral))
	if effet.get("bandage", false):
		var bl: Array = cible.blessures()
		if bl.is_empty():
			textes.append("aucune blessure grave à panser")
		else:
			var dern: String = str(bl[-1])
			cible.effets = cible.effets.filter(func(e): return str(e.get("blessure", "")) != dern)
			_bulle(cible, "Pansé", C_BUFF, 0.95)
			textes.append("%s pansée" % Donnees.entree("blessures", "blessures", dern).get("nom", dern))
	if effet.get("purge", false):
		cible.effets = cible.effets.filter(func(e): return not Combattant.negatif(e) or e.has("blessure"))
		_bulle(cible, "Purgé", C_BUFF, 0.95)
		textes.append("effets négatifs retirés")
	# Sel de courage : sort de la Panique (Moral remonté au seuil d'Ébranlé au moins).
	if effet.get("calme", false) and cible.etat_moral() == "panique":
		cible.moral = maxf(cible.moral, 25.0)
		textes.append("sort de la Panique")
	# Toniques : bonus de stat pendant quelques tours.
	for e in effet.get("effets", []):
		cible.ajouter_effet(e, cible == acteur)
		_bulle(cible, _tag_effet(e), C_BUFF, 1.1)
		textes.append(Combattant.texte_effet(e))
	# Phénix de cendre : ranime un allié à terre.
	if effet.has("ranime_pct"):
		cible.pv = maxi(1, int(round(cible.pv_max * float(effet.ranime_pct) / 100.0)))
		cible.effets = cible.effets.filter(func(e): return e.has("blessure"))
		cible.moral = maxf(cible.moral, 50.0)
		cible.jauge = 0.0
		if cible.noeud:
			cible.noeud.visible = true
			cible.noeud.scale = Vector3.ONE
			_animer(cible, "Idle", false)
		_bulle(cible, "Ranimé", C_BUFF, 0.95)
		textes.append("ranimé à %d PV" % cible.pv)
	# Bombe d'élément : dégâts fixes sur la rangée de la cible, sans DÉF ni RÉS, multiplicateur de la Boussole.
	if effet.has("bombe"):
		var bo: Dictionary = effet.bombe
		var el := str(bo.get("element", "neutre"))
		Sons.jouer("impact")
		for x in combattants.filter(func(y): return y.camp == cible.camp and y.vivant() and y.rangee == cible.rangee):
			var m := Elements.multiplicateur(el, x.elements)
			var d := int(round(float(bo.get("degats", 0)) * absf(m) * (1.0 + float(acteur.speciaux.get("objets_mult", 0.0)))))
			if m < 0.0:
				var g := _soin_recu(x, float(d) * Regles.PART_NOURRIT)
				x.pv = mini(x.pv_max, x.pv + g)
				_bulle(x, "+%d" % g, C_BUFF)
				textes.append("%s nourri +%d" % [x.nom, g])
				continue
			x.pv = maxi(0, x.pv - d)
			_bulle(x, str(d), C_DEBUFF)
			_secouer(x)
			textes.append("%s −%d (×%s)" % [x.nom, d, _virgule(m)])
			if not x.vivant():
				Sons.jouer("ko")
				_moral_chute(x)
				if x.noeud:
					x.noeud.visible = false
	_ecrire("%s utilise [b]%s[/b] sur %s : [color=#%s]%s[/color]. (reste %d)" % [acteur.nom, objet.get("nom", id_objet), cible.nom,
		C_BUFF.to_html(false), ", ".join(textes), int(Partie.inventaire.get(id_objet, 0))])
	_maj_interface()
	await _attendre(0.45)


## Combien de cet objet le héros peut encore sortir de sa besace ce combat (sac, emplacement, 5 par combat).
func _reste_besace(c, id_objet: String) -> int:
	if not id_objet in Voies.besace(str(c.id)):
		return 0
	var par := int(Voies.besace_regles().get("par_emplacement", 5))
	return mini(int(Partie.inventaire.get(id_objet, 0)), par - int(_besace_utilises.get("%s|%s" % [c.id, id_objet], 0)))


## Objets de la besace du héros utilisables maintenant : [[id, quantité, fiche], …].
func _objets_combat(c) -> Array:
	var liste: Array = []
	# Contrainte du Pacte « Sans repli » : aucun objet en combat.
	if Partie.contrainte("sans_repli"):
		return liste
	var table := Donnees.table("objets", "objets")
	for id in Voies.besace(str(c.id)):
		var o: Dictionary = table.get(id, {})
		var n := _reste_besace(c, str(id))
		if o.get("combat", false) and n > 0:
			liste.append([id, n, o])
	return liste


func _menu_objets(c) -> void:
	_vider_menu()
	_titre_menu.text = "%s — quel objet ?" % c.nom
	for entree in _objets_combat(c):
		var id: String = entree[0]
		var o: Dictionary = entree[2]
		var b := _bouton(o.get("nom", id), C_TEXTE, func(): _menu_cibles_objet(c, id), "×%d" % entree[1], "", Icones.objet(id))
		b.focus_entered.connect(func(): _montrer_fiche("[b]%s[/b]\n%s\n\nPrend le tour du héros." % [o.get("nom", id), o.get("desc", "")]))
	_retour = func(): _menu_competences(c)
	_bouton("← Retour", C_GRIS, func(): _menu_competences(c))
	_focus_premier()


func _menu_relais(c) -> void:
	_vider_menu()
	_titre_menu.text = "%s — qui prend le relais ?" % c.nom
	for i in Partie.portees.size():
		var p: Dictionary = Partie.portees[i]
		var ii: int = i
		var f := Creature.fiche_combat(p, str(c.maitre), Creature.animal(p.animal).get("rangee", "avant"))
		var pvm := int(f.get("pv_max", 1))
		var pv := pvm - int(p.get("pv_manquants", 0))
		var el := str(Creature.elements(p)[0])
		var b := _bouton(Creature.nom(p), Elements.couleur(el) if el != "neutre" else C_TEXTE, func():
			_action_validee.emit({"acteur": combattants.find(c), "competence": "relais_%d" % ii, "cible": combattants.find(c)}),
			"niv %d · %d / %d PV" % [int(p.niveau), pv, pvm], el if el != "neutre" else "")
		b.focus_entered.connect(func(): _montrer_fiche("[b]%s[/b] · niveau %d\n%s" % [Creature.nom(p), int(p.niveau), Creature.description_evolution(p)]))
	_retour = func(): _menu_competences(c)
	_bouton("← Retour", C_GRIS, func(): _menu_competences(c))
	_focus_premier()


## La créature du héros retourne avec les portées ; la portée choisie entre à sa place, sur sa case.
func _relais(sortante, i: int) -> void:
	if i < 0 or i >= Partie.portees.size():
		return
	var maitre := str(sortante.maitre)
	var entrante: Dictionary = Partie.portees[i]
	var ancienne := Partie.creature(maitre)
	# Les blessures suivent chaque créature.
	ancienne["pv_manquants"] = maxi(0, sortante.pv_max - maxi(1, sortante.pv))
	Partie.portees[i] = ancienne
	Partie.etat_heros(maitre).creature = entrante
	var f := Creature.fiche_combat(entrante, maitre, sortante.rangee)
	f.competences = f.competences.filter(func(x): return COMPETENCES.has(x))
	var nouv = Combattant.creer(f)
	nouv.camp = sortante.camp
	nouv.rangee = sortante.rangee
	nouv.pv = maxi(1, nouv.pv_max - int(entrante.get("pv_manquants", 0)))
	entrante.erase("pv_manquants")
	nouv.couleur = Elements.couleur(nouv.element_principal())
	nouv.jauge = 0.0
	var pos: Vector3 = sortante.noeud.position if sortante.noeud else Vector3.ZERO
	if sortante.noeud:
		sortante.noeud.queue_free()
	combattants[combattants.find(sortante)] = nouv
	_creer_visuel(nouv, pos)
	# Sa ligne dans le panneau d'équipe prend la place de l'ancienne, et sa miniature rejoint la barre d'ordre.
	var ancienne_carte: Dictionary = _cartes.get(sortante, {})
	if not ancienne_carte.is_empty():
		var vieux: Control = ancienne_carte.panneau
		var parent := vieux.get_parent()
		var rang := vieux.get_index()
		var ligne := _creer_membre(nouv)
		parent.add_child(ligne)
		parent.move_child(ligne, rang)
		vieux.queue_free()
		_cartes.erase(sortante)
	_miniatures.erase(sortante)
	_generer_miniatures([nouv])
	_ecrire("[color=#%s]%s revient avec les portées. %s prend le relais.[/color]" % [C_ALLIE.to_html(false), sortante.nom, nouv.nom])
	_bulle(nouv, "Relais", C_ALLIE, 1.0)
	Sons.jouer("effet")
	_maj_interface()
	await _attendre(0.6)


func _menu_cibles_objet(c, id: String) -> void:
	_vider_menu()
	var o := Donnees.entree("objets", "objets", id)
	_titre_menu.text = "%s — sur qui ?" % o.get("nom", id)
	for cible in _cibles_objet(c, o):
		var b := _bouton(cible.nom, C_TEXTE, func(): soumettre_action(_action(c, "objet_" + id, cible)), "%d / %d PV" % [cible.pv, cible.pv_max])
		b.focus_entered.connect(func():
			_placer_anneau(_anneau_cible, cible)
			_maj_cible(cible)
			_montrer_fiche(_fiche_combattant(cible)))
	_retour = func(): _menu_objets(c)
	var retour := _bouton("← Retour", C_GRIS, func(): _menu_objets(c))
	retour.focus_entered.connect(func(): _anneau_cible.visible = false)
	_focus_premier()


func _action(acteur, id_comp: String, cible) -> Dictionary:
	return {"acteur": combattants.find(acteur), "competence": id_comp, "cible": combattants.find(cible)}


func _executer_action(action: Dictionary) -> void:
	historique.append(action)
	var acteur = combattants[action.acteur]
	if String(action.competence).begins_with("objet_"):
		await _utiliser_objet(acteur, String(action.competence).trim_prefix("objet_"), combattants[action.cible])
		return
	if String(action.competence).begins_with("relais_"):
		await _relais(acteur, int(String(action.competence).trim_prefix("relais_")))
		return
	if String(action.competence).begins_with("appel_"):
		await _appel_gardien(acteur, String(action.competence).trim_prefix("appel_"))
		return
	if str(action.get("sceau", "")) != "":
		acteur.set_meta("sceau", str(action.sceau))
	elif acteur.has_meta("sceau"):
		acteur.remove_meta("sceau")
	var comp: Dictionary = COMPETENCES.get(action.competence, {})
	if comp.get("zone", false):
		# Compétence de zone : touche tout le camp visé (la cible choisie d'abord).
		var cible0 = combattants[action.cible]
		var toutes := combattants.filter(func(x): return x.camp == cible0.camp and x.vivant())
		# Zone d'une rangée (Muraille, Tourbillon) : seulement la rangée visée, s'il y a quelqu'un.
		if comp.has("zone_rangee"):
			var rang := toutes.filter(func(x): return x.rangee == str(comp.zone_rangee))
			if not rang.is_empty():
				toutes = rang
		toutes.erase(cible0)
		toutes.push_front(cible0)
		for x in toutes:
			if x.vivant():
				await _executer(acteur, action.competence, x)
		_lourde(acteur, comp)
		return
	var cible = combattants[action.cible]
	await _executer(acteur, action.competence, cible)
	# Double frappe (passif de la Lame) : l'attaque de base frappe parfois deux fois.
	var df := float(acteur.speciaux.get("double_frappe", 0.0))
	if df > 0.0 and action.competence == "attaque" and cible.vivant() and acteur.vivant() and rng.randf() < df:
		_bulle(acteur, "Double frappe", C_OR, 1.0)
		await _executer(acteur, "attaque", cible)
	# Écho (passif de l'Évocateur) : un sort à cible unique se relance parfois, à 50 % de puissance.
	var echo := float(acteur.speciaux.get("echo", 0.0))
	if echo > 0.0 and comp.get("type", "") == "degats" and comp.get("nature", "") == "magique" and cible.vivant() and acteur.vivant() \
			and rng.randf() < echo:
		_bulle(acteur, "Écho", Elements.couleur(acteur.element_principal()), 1.0)
		await _executer(acteur, action.competence, cible, 0.5)
	_lourde(acteur, comp)


## Compétence lourde : le prochain tour du lanceur arrive plus tard (jauge −300, moitié avec Fil de cristal).
func _lourde(acteur, comp: Dictionary) -> void:
	if comp.get("lourde", false) and acteur.vivant():
		acteur.jauge -= 300.0 * (1.0 - clampf(float(acteur.speciaux.get("lourde_reduite", 0.0)), 0.0, 1.0))


func _tour_ennemi(c) -> void:
	await _attendre(0.5)
	# Un héros possédé ou confus joue au hasard (il ne se contrôle plus).
	if c.camp == "heros" and not c.allie:
		await _tour_aleatoire(c)
		return
	if not c.gardien.is_empty() and await _charge_gardien(c):
		return
	var options := _options_ia(c)
	var choix := IA.choisir(c, options, rng)
	if choix.is_empty():
		await _tour_aleatoire(c)
		return
	await _executer_action(_action(c, str(choix.id), choix.cible))


## Toutes les actions possibles d'un combattant joué par l'ordinateur : [{id, comp, cible, zone}].
func _options_ia(c) -> Array:
	var options: Array = []
	for id in c.competences:
		if not COMPETENCES.has(id) or _silence_bloque(c, id) or id in ["passer", "apprivoiser"]:
			continue
		var comp: Dictionary = _comp_de(c, str(id))
		if comp.get("type", "") == "capture":
			continue
		var camp: String = c.camp if comp.cible in ["allie", "allie_ko"] else ("ennemis" if c.camp == "heros" else "heros")
		var cibles := [c] if comp.cible == "soi" else _cibles_valides(c, comp, camp)
		for x in cibles:
			var zone: Array = []
			if comp.get("zone", false):
				zone = combattants.filter(func(y): return y != x and y.camp == x.camp and y.vivant())
				if comp.has("zone_rangee"):
					zone = zone.filter(func(y): return y.rangee == str(comp.zone_rangee))
			options.append({"id": str(id), "comp": comp, "cible": x, "zone": zone})
	return options


## Ancien comportement : compétence et cible au hasard (possession, confusion, secours).
func _tour_aleatoire(c) -> void:
	var possibles: Array = c.competences.filter(func(x): return not _silence_bloque(c, x))
	if possibles.is_empty():
		possibles = ["attaque"] if COMPETENCES.has("attaque") else c.competences
	var id: String = possibles[rng.randi_range(0, possibles.size() - 1)]
	var comp: Dictionary = COMPETENCES[id]
	var camp: String = c.camp if comp.cible in ["allie", "allie_ko"] else ("ennemis" if c.camp == "heros" else "heros")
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


# --- Coups chargés des gardiens (donnees/ia.json › charge) ---
# Le gardien passe un tour à charger son coup le plus fort, annoncé avec ses chiffres.
# Au tour suivant, il frappe toute l'équipe (puissance × mult), sauf si des dégâts
# de l'élément affiché ont brisé la charge entre-temps : il est alors sonné.

## Gère la charge au tour du gardien. Renvoie true si le tour est pris par la charge.
func _charge_gardien(c) -> bool:
	var reg := IA.reglage_charge(c)
	if reg.is_empty():
		return false
	if c.has_meta("charge"):
		await _dechainer(c)
		return true
	var n := int(c.get_meta("tours_sans_charge", 0)) + 1
	c.set_meta("tours_sans_charge", n)
	var seuil := int(reg.get("premier", 3)) if not c.has_meta("deja_charge") else int(reg.get("tous_les", 4))
	if n < seuil:
		return false
	var id := _coup_le_plus_fort(c)
	if id == "":
		return false
	var part := float(reg.get("part_solo", reg.get("part", 0.1))) if _nb_heros() <= 1 else float(reg.get("part", 0.1))
	var ch := {"id": id, "mult": float(reg.get("mult", 1.6)), "element": str(reg.get("element", "")),
		"seuil": maxi(1, int(round(c.pv_max * part))), "cumul": 0}
	c.set_meta("charge", ch)
	# Visible partout où s'affichent les effets : icône à la couleur de l'élément, chiffre = dégâts qui manquent pour la briser.
	c.ajouter_effet({"id": "charge", "stat": "charge", "valeur": 0.0, "tours": 3, "cumul": 0, "seuil": int(ch.seuil), "element": str(ch.element),
		"nom_element": Elements.nom(str(ch.element)) if str(ch.element) != "" else ""}, false)
	c.set_meta("deja_charge", true)
	c.set_meta("tours_sans_charge", 0)
	var comp: Dictionary = _comp_de(c, id)
	var el := str(ch.element)
	_ecrire("[color=#%s][b]%s charge %s[/b] (puissance ×%s, toute l'équipe, à son prochain tour).[/color]" % [C_ENNEMI.to_html(false), c.nom, comp.get("nom", id), str(ch.mult).replace(".", ",")])
	if el != "":
		_ecrire("[color=#%s]Pour briser la charge : %d dégâts %s avant son tour.[/color]" % [Elements.couleur(el).to_html(false), int(ch.seuil), Elements.nom(el)])
	_bulle(c, "Charge !", C_ENNEMI, 1.2)
	_secouer(c)
	_maj_interface()
	await _attendre(1.2)
	return true


func _coup_le_plus_fort(c) -> String:
	var meilleur := ""
	var p_max := -1.0
	for id in c.competences:
		var comp: Dictionary = COMPETENCES.get(id, {})
		if comp.get("type", "") != "degats" or _silence_bloque(c, id):
			continue
		var p := float(comp.get("puissance", 0.0))
		if p > p_max:
			p_max = p
			meilleur = str(id)
	return meilleur


func _dechainer(c) -> void:
	var ch: Dictionary = c.get_meta("charge")
	c.remove_meta("charge")
	c.effets = c.effets.filter(func(e): return str(e.get("id", "")) != "charge")
	var comp: Dictionary = _comp_de(c, str(ch.id))
	_ecrire("[color=#%s][b]%s déchaîne %s ![/b][/color]" % [C_ENNEMI.to_html(false), c.nom, comp.get("nom", ch.id)])
	_secouer(c)
	historique.append({"acteur": combattants.find(c), "competence": str(ch.id), "cible": -1, "charge": true})
	var camp := "ennemis" if c.camp == "heros" else "heros"
	for x in combattants.filter(func(y): return y.camp == camp and y.vivant()):
		if x.vivant() and c.vivant():
			await _executer(c, str(ch.id), x, float(ch.mult), "chargé")


## Dégâts reçus pendant une charge : ceux de l'élément affiché la brisent.
func _suivre_charge(cible, comp: Dictionary, montant: int) -> void:
	if not cible.has_meta("charge") or montant <= 0:
		return
	var ch: Dictionary = cible.get_meta("charge")
	if str(ch.element) == "" or str(comp.get("element", "")) != str(ch.element):
		return
	ch.cumul = int(ch.cumul) + montant
	for e in cible.effets:
		if str(e.get("id", "")) == "charge":
			e.cumul = mini(int(ch.cumul), int(ch.seuil))
	if int(ch.cumul) >= int(ch.seuil):
		cible.remove_meta("charge")
		cible.effets = cible.effets.filter(func(e): return str(e.get("id", "")) != "charge")
		cible.ajouter_effet({"id": "charge_brisee", "stat": "sonne", "valeur": -1.0, "tours": 1}, false)
		_echo_charges += 1
		_bulle(cible, "Charge brisée !", C_OR, 1.4)
		if not Partie.simulation:
			Partie.Plateforme.debloquer_succes("charge_brisee")
		_ecrire("[color=#%s][b]La charge de %s est brisée ![/b] Sonné, il perd son prochain tour.[/color]" % [C_OR.to_html(false), cible.nom])
		Sons.jouer("critique")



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
	for id in _fusions.keys():
		_fin_fusion(str(id))
	_pacte_de_sang()
	if victoire:
		_garder_pv()
	var fin_echo := _resultat_echo(victoire)
	var fin_fosse := _resultat_fosse(victoire)
	var fin_defis := _defis_maitrise(victoire)
	if Partie.simulation:
		return
	Sons.musique("victoire" if victoire else "defaite")
	_vider_menu()
	_anneau_actif.visible = false
	if victoire and combattants.any(func(x): return not x.gardien.is_empty()):
		Partie.Plateforme.debloquer_succes("gardienne_vaincue")
	if victoire and combattants.any(func(x): return str(x.id).get_slice("#", 0) == "champion_fosse"):
		Partie.Plateforme.debloquer_succes("champion_fosse")
	if victoire and combattants.any(func(x): return str(x.id).get_slice("#", 0) == "coeur_des_racines"):
		Partie.drapeaux["titre_racines"] = true
		Partie.Plateforme.debloquer_succes("coeur_des_racines")
	_banniere.text = "Victoire" if victoire else "Défaite"
	_banniere.add_theme_color_override("font_color", C_OR if victoire else C_ENNEMI)
	_banniere.visible = true
	_banniere.modulate.a = 0.0
	create_tween().tween_property(_banniere, "modulate:a", 1.0, 0.4)
	_ecrire("Le groupe l'emporte." if victoire else "Le groupe se replie au dernier refuge.")
	for t in [fin_echo, fin_fosse] + fin_defis:
		if t != "":
			_ecrire(t)
	await _attendre(1.5)
	if victoire:
		await _experience()
	else:
		await _attendre(1.0)
	await _alignement_fin()
	if Partie.exigeant and not await _exigeant_fin(victoire):
		Partie.rompre_pacte(get_tree())
		return
	Partie.terminer_combat(get_tree(), victoire)


## Victoire immédiate (Metaphor, DQ) : contre des ennemis ordinaires tous à 3 rangs ou plus sous
## l'équipe, le combat se règle d'un coup. L'XP reste réduite par l'écart : un gain de temps, rien de plus.
## Jamais contre un gardien, un groupe « boss », ni des bêtes sauvages (qu'on voudrait peut-être apprivoiser).
func _victoire_immediate() -> bool:
	if Partie.simulation:
		return false
	var groupe := Donnees.entree("groupes", "groupes", Partie.combat_groupe)
	if groupe.get("boss", false) or groupe.get("sauvage", false) or groupe.get("trophee", false):
		return false
	var ennemis := combattants.filter(func(x): return x.camp == "ennemis")
	if ennemis.is_empty() or ennemis.any(func(x): return not x.gardien.is_empty() or x.sauvage):
		return false
	var par_rang := maxi(1, int(Rencontres.regles().get("niveaux_par_rang", 3)))
	var rangs := int(Rencontres.regles().get("victoire_immediate_rangs", 3))
	var niv_eq := _niveau_equipe()
	if ennemis.any(func(x): return int(x.niveau) > niv_eq - rangs * par_rang):
		return false
	for x in ennemis:
		x.pv = 0
		if x.noeud:
			x.noeud.visible = false
	_ecrire("[color=#%s]Bien plus faibles que vous, les ennemis n'osent pas se battre : victoire immédiate.[/color]" % C_OR.to_html(false))
	Journal.info("Victoire immédiate : %s (équipe niveau %d)." % [groupe.get("nom", "?"), niv_eq])
	_maj_interface()
	_fin_combat(true)
	return true


## Écho d'un gardien : la condition est-elle tenue ? Oui : Relique d'Écho (une seule fois) et succès.
## Renvoie la ligne à écrire au journal ("" hors Écho).
func _resultat_echo(victoire: bool) -> String:
	if _echo.is_empty() or not victoire:
		return ""
	var cond: Dictionary = _echo.get("condition", {})
	var ok := echo_tenu(cond)
	var g := str(_echo.get("gardien", ""))
	if not ok:
		Journal.info("Écho %s : condition rompue (%s)." % [g, cond.get("type", "")])
		return "[color=#%s]Condition rompue : l'Écho se dissipe sans rien laisser. Il reviendra.[/color]" % C_GRIS.to_html(false)
	var deja := str(Partie.drapeaux.get("echo_" + g, "")) == "apaise"
	Partie.drapeaux["echo_" + g] = "apaise"
	var rel := str(_echo.get("relique", ""))
	Journal.info("Écho %s apaisé (%s)." % [g, cond.get("type", "")])
	var n := 0
	for k in Donnees.table("groupes", "groupes"):
		var e: Dictionary = Donnees.entree("groupes", "groupes", str(k)).get("echo", {})
		if not e.is_empty() and str(Partie.drapeaux.get("echo_" + str(e.get("gardien", "")), "")) == "apaise":
			n += 1
	if n >= 7 and not Partie.simulation:
		Partie.Plateforme.debloquer_succes("echos_apaises")
	if deja or rel == "" or Partie.simulation:
		return "[color=#%s]Condition tenue. L'Écho s'apaise.[/color]" % C_OR.to_html(false)
	Partie.ajouter_objet(rel, 1)
	return "[color=#%s]Condition tenue. L'Écho s'apaise et laisse une Relique d'Écho : %s.[/color]" % [C_OR.to_html(false), Donnees.entree("objets", "objets", rel).get("nom", rel)]


## Condition d'un Écho (groupes.json › echo › condition) d'après ce que le combat a compté.
func echo_tenu(cond: Dictionary) -> bool:
	match str(cond.get("type", "")):
		"sans_objet":
			return _echo_objets == 0
		"sans_soin":
			return _echo_soins == 0
		"sans_ko":
			return not _echo_ko
		"tours_max":
			# Tours joués par l'Écho lui-même (pas ceux de l'équipe : le compte ne dépend pas de sa taille).
			return _echo_tours <= int(cond.get("valeur", 99))
		"briser_charge":
			return _echo_charges >= int(cond.get("valeur", 1))
	return true


## Défis de Maîtrise : suivi par combattant (coups, soins, dégâts reçus, chutes, charges brisées).
func _suivi_de(c) -> Dictionary:
	var id := str(c.id)
	if not _suivi.has(id):
		_suivi[id] = {"coup_pct": 0.0, "soins": 0, "recu": 0, "tombe": false, "charges": 0, "coup_final": false}
	return _suivi[id]


func _suivre_coup(acteur, cible, montant: int, charge_brisee: bool) -> void:
	var a := _suivi_de(acteur)
	if not cible.gardien.is_empty():
		a.coup_pct = maxf(float(a.coup_pct), 100.0 * montant / maxf(1.0, float(cible.pv_max)))
		if not cible.vivant():
			a.coup_final = true
	if charge_brisee:
		a.charges += 1
	if cible.camp == "heros":
		var b := _suivi_de(cible)
		b.recu += montant
		if not cible.vivant():
			b.tombe = true


## Une condition de défi (defis.json) tenue par ce combattant ? Jugée à la victoire contre un gardien.
func defi_tenu(c, cond: Dictionary) -> bool:
	var s := _suivi_de(c)
	var allies := combattants.filter(func(x): return x.camp == "heros" and not x.invocation)
	match str(cond.get("type", "")):
		"coup":
			return float(s.coup_pct) >= float(cond.get("valeur", 100))
		"coup_final":
			return bool(s.coup_final)
		"soins":
			var pv_eq := 0
			for x in allies:
				pv_eq += int(x.pv_max)
			return 100.0 * int(s.soins) / maxf(1.0, pv_eq) >= float(cond.get("valeur", 100))
		"encaisse":
			var total := 0
			for x in allies:
				total += int(_suivi_de(x).recu)
			return total > 0 and not s.tombe and c.vivant() and 100.0 * int(s.recu) / total >= float(cond.get("valeur", 100))
		"debout":
			return not s.tombe and c.vivant()
		"equipe_debout":
			return not _echo_ko and allies.all(func(x): return x.vivant())
		"sans_objet":
			return _echo_objets == 0
		"charge":
			return int(s.charges) >= int(cond.get("valeur", 1))
		"tours_max":
			return _echo_tours <= int(cond.get("valeur", 99))
	return false


## Juge les défis de Maîtrise des héros à la victoire contre un gardien. Récompense : un titre (Voies.etat › titres).
## Renvoie les lignes à écrire au journal de combat.
func _defis_maitrise(victoire: bool) -> Array:
	var lignes: Array = []
	if not victoire or not combattants.any(func(x): return x.camp == "ennemis" and not x.gardien.is_empty()):
		return lignes
	var defis := Donnees.table("defis", "defis")
	for c in combattants:
		if c.camp != "heros" or c.creature or c.invocation or str(c.voie) == "":
			continue
		for k in defis:
			var d: Dictionary = defis[k]
			if str(d.get("voie", "")) != str(c.voie):
				continue
			var conds: Array = d.get("conditions", [])
			if conds.is_empty() or not conds.all(func(cond): return defi_tenu(c, cond)):
				continue
			if Partie.simulation:
				lignes.append(str(k))
				continue
			var e := Voies.etat(str(c.id))
			var titres: Array = e.get("titres", [])
			if str(k) in titres:
				continue
			titres.append(str(k))
			e["titres"] = titres
			Journal.info("Défi de Maîtrise : %s gagne le titre « %s »." % [c.nom, d.get("titre", k)])
			lignes.append("[color=#%s]Défi de Maîtrise tenu : %s gagne le titre « %s ».[/color]" % [C_OR.to_html(false), c.nom, d.get("titre", k)])
	return lignes


## Fosse sans fond : une victoire passe à la manche suivante (record gardé), une défaite remet à zéro.
func _resultat_fosse(victoire: bool) -> String:
	if not Donnees.entree("groupes", "groupes", Partie.combat_groupe).get("fosse_sans_fond", false):
		return ""
	if not victoire:
		Partie.drapeaux["fosse_sf_manche"] = 0
		return ""
	var m := int(Partie.drapeaux.get("fosse_sf_manche", 0)) + 1
	Partie.drapeaux["fosse_sf_manche"] = m
	var record := maxi(m, int(Partie.drapeaux.get("fosse_sf_record", 0)))
	Partie.drapeaux["fosse_sf_record"] = record
	if m >= int(Rencontres.regles().get("fosse_sans_fond", {}).get("succes", 10)) and not Partie.simulation:
		Partie.Plateforme.debloquer_succes("fosse_sans_fond")
	return "[color=#%s]Manche %d gagnée (record : %d). La suivante t'attend, sans repos.[/color]" % [C_OR.to_html(false), m, record]


## Contrainte du Pacte « Pacte de sang » : une bête apprivoisée à terre en fin de combat est perdue.
## La créature du Pacte de chaque héros n'est jamais perdue : elle reprend sa place si elle était dans les portées.
func _pacte_de_sang() -> void:
	if not Partie.contrainte("pacte_de_sang") or Partie.simulation:
		return
	for c in combattants:
		if not c.creature or c.camp != "heros" or c.allie or c.vivant() or c.enfui:
			continue
		var etat := Partie.creature(str(c.maitre))
		if not bool(etat.get("apprivoisee", false)):
			continue
		var remplacante := {}
		for i in Partie.portees.size():
			if not bool(Partie.portees[i].get("apprivoisee", false)):
				remplacante = Partie.portees[i]
				Partie.portees.remove_at(i)
				break
		Partie.etat_heros(str(c.maitre)).creature = remplacante
		_ecrire("[color=#%s][b]Pacte de sang :[/b] %s est perdu.[/color]" % [C_ENNEMI.to_html(false), c.nom])


## Mode Exigeant : un héros à terre meurt pour de bon, sauf si un point de Destin le retient.
## Une défaite coûte un point de Destin ; sans Destin, le Pacte est rompu (renvoie false).
func _exigeant_fin(victoire: bool) -> bool:
	var lignes: PackedStringArray = []
	var gardien := combattants.any(func(x): return not x.gardien.is_empty())
	if victoire and gardien and Partie.destin < Partie.DESTIN_MAX:
		Partie.destin += 1
		lignes.append(Icones.bb("destin", 18, C_OR) + "[color=#%s]Un gardien de moins : +1 point de Destin (%d).[/color]" % [C_OR.to_html(false), Partie.destin])
	if victoire:
		for c in combattants:
			if c.camp != "heros" or c.creature or c.allie or c.invocation or c.vivant():
				continue
			if Partie.destin > 0:
				Partie.destin -= 1
				Partie.pv_manquants[c.id] = c.pv_max - 1
				lignes.append(Icones.bb("destin", 18, C_OR) + "[color=#%s]Le Destin retient %s au bord du gouffre (Destin restant : %d).[/color]" % [C_OR.to_html(false), c.nom, Partie.destin])
			else:
				Partie.mourir(str(c.id))
				lignes.append(Icones.bb("mort", 18, C_ENNEMI) + "[color=#%s][b]%s est mort.[/b] Il n'y a plus de Destin pour le retenir.[/color]" % [C_ENNEMI.to_html(false), c.nom])
		if Partie.equipe.is_empty():
			victoire = false
		else:
			if not lignes.is_empty():
				await _annonce_exigeant(lignes)
			return true
	if Partie.destin > 0 and not Partie.equipe.is_empty():
		Partie.destin -= 1
		lignes.append(Icones.bb("destin", 18, C_OR) + "[color=#%s]Le Destin vous ramène au refuge (Destin restant : %d).[/color]" % [C_OR.to_html(false), Partie.destin])
		await _annonce_exigeant(lignes)
		return true
	lignes.append(Icones.bb("mort", 18, C_ENNEMI) + "[color=#%s][b]Le Pacte est rompu.[/b] Sans Destin, personne ne revient de cette défaite.[/color]" % C_ENNEMI.to_html(false))
	_banniere.text = "Le Pacte est rompu"
	_banniere.add_theme_color_override("font_color", C_ENNEMI)
	await _annonce_exigeant(lignes)
	await _attendre(2.0)
	return false


func _annonce_exigeant(lignes: PackedStringArray) -> void:
	for l in lignes:
		_ecrire(l)
	await _attendre(1.2 + 0.6 * lignes.size())


## Après une victoire, le groupe garde ses blessures. Un héros à terre se relève à 1 PV.
func _garder_pv() -> void:
	for c in combattants:
		if c.camp == "heros" and not c.invocation and not c.allie:
			var manque: int = c.pv_max - maxi(1, c.pv)
			if manque > 0:
				Partie.pv_manquants[c.id] = manque
			else:
				Partie.pv_manquants.erase(c.id)


# --- Gardiens (boss) : phases, repousse, renforts ---
# Tout est décrit dans combattants.json › <gardien> › gardien :
#   phases : [{nom, seuil (part des PV où la phase commence), repousse (part des PV max
#            regagnée au début de son tour), repousse_renforts (tant qu'un renfort vit),
#            competences, renforts: [ids], texte}]
#   solo : {repousse_facteur, renforts_max} pour un héros seul.

## Nombre de héros (sans les créatures) : le gardien s'adapte au solo.
func _nb_heros() -> int:
	return combattants.filter(func(x): return x.camp == "heros" and not x.creature).size()


func _phase_de(c) -> Dictionary:
	var phases: Array = c.gardien.get("phases", [])
	return phases[c.phase] if c.phase < phases.size() else {}


## Embrasement (choix de jonathan du 30/11, SUIVI P-35) : un combat de gardien ne dure jamais sans fin.
## Passé un certain temps de combat, la repousse du gardien s'arrête, et à chacun de ses tours suivants il gagne
## « bonus_par_tour » d'Attaque et de Magie, cumulés. Le combat finit toujours, et il devient plus dur,
## jamais plus facile. Le temps se compte en tours d'un combattant de Vitesse 10 (« apres_tours ») : un
## gardien rapide joue plus souvent, il lui faut donc plus de tours (Haute-Aile, Vitesse 20 : deux fois plus).
## Réglable par gardien : combattants.json › <gardien> › gardien › embrasement.
const EMBRASEMENT := {"apres_tours": 90, "bonus_par_tour": 0.10}
const VITESSE_REFERENCE := 10.0


func _reglage_embrasement(c) -> Dictionary:
	var r := EMBRASEMENT.duplicate()
	r.merge(c.gardien.get("embrasement", {}), true)
	return r


## Tours que le gardien a commencés dans ce combat.
func _tours_gardien(c) -> int:
	return int(c.get_meta("tours_gardien", 0))


## Nombre de ses propres tours après lequel le gardien s'embrase (selon sa Vitesse de base).
func seuil_embrasement(c) -> int:
	var vit := maxf(1.0, float(c.vitesse))
	return int(ceil(float(_reglage_embrasement(c).apres_tours) * vit / VITESSE_REFERENCE))


func embrase(c) -> bool:
	return not c.gardien.is_empty() and _tours_gardien(c) > seuil_embrasement(c)


## Au début du tour du gardien : compte ses tours, puis l'embrase une fois le seuil passé.
func _embraser(c) -> void:
	if not c.vivant():
		return
	var n := _tours_gardien(c) + 1
	c.set_meta("tours_gardien", n)
	var r := _reglage_embrasement(c)
	var seuil := seuil_embrasement(c)
	var k := n - seuil
	if k <= 0:
		return
	var bonus := float(r.bonus_par_tour) * k
	for st in ["attaque", "magie"]:
		c.ajouter_effet({"id": "embrasement_" + st, "nom": "Embrasé", "stat": st, "valeur": bonus, "tours": 999}, true)
	_bulle(c, "Embrasé +%d %%" % int(round(bonus * 100.0)), C_DEBUFF)
	if k == 1:
		_ecrire("[color=#%s]%s s'embrase : le combat dure depuis %d de ses tours. Plus de repousse, et +%d %% d'Attaque et de Magie à chacun de ses tours.[/color]" % [
			Elements.couleur("feu").to_html(false), c.nom, seuil, int(round(float(r.bonus_par_tour) * 100.0))])
	else:
		_ecrire("%s · Embrasé : Attaque et Magie +%d %%." % [c.nom, int(round(bonus * 100.0))])
	_maj_interface()


## Repousse au début du tour du gardien, en clair : « Repousse +31 PV (5 %) ».
func _repousse(c) -> void:
	if not c.vivant() or embrase(c):
		return
	var ph := _phase_de(c)
	var part := float(ph.get("repousse", 0.0))
	var renforts_vivants := combattants.any(func(x): return x.invocation and x.vivant() and x.camp == c.camp)
	if renforts_vivants and ph.has("repousse_renforts"):
		part = float(ph.repousse_renforts)
	if _nb_heros() <= 1:
		part *= float(c.gardien.get("solo", {}).get("repousse_facteur", 1.0))
	if part <= 0.0 or c.pv >= c.pv_max:
		return
	var gain := mini(c.pv_max - c.pv, int(round(c.pv_max * part)))
	c.pv += gain
	_bulle(c, "+%d" % gain, C_BUFF)
	_ecrire("%s · [color=#%s]Repousse[/color] : +%d PV (%s %% de ses PV max%s)." % [c.nom, Elements.couleur("flore").to_html(false),
		gain, _virgule(part * 100.0), ", nourrie par ses racines" if renforts_vivants and ph.has("repousse_renforts") else ""])
	_maj_interface()
	await _attendre(0.5)


# --- Alignement en combat (donnees/alignement.json) ---

## Un héros joueur (pas une créature, un allié invité ni une invocation) dont l'état d'alignement compte.
func _heros_aligne(c) -> bool:
	return c.camp == "heros" and not c.creature and not c.allie and not c.invocation and not Partie.simulation \
		and not Donnees.entree("combattants", "combattants", str(c.id)).is_empty()


## Rompt un Serment tenu (son bonus disparaît pour quelques combats), et le dit.
func _rompre_serment(c, id_serment: String) -> void:
	if not _heros_aligne(c) or not id_serment in Alignement.serments_tenus(str(c.id)):
		return
	var rompus: Array = c.get_meta("serments_rompus", [])
	if id_serment in rompus:
		return
	rompus.append(id_serment)
	c.set_meta("serments_rompus", rompus)
	Alignement.rompre(str(c.id), id_serment)
	var fs := Alignement.serment(id_serment)
	_bulle(c, "Serment rompu", C_DEBUFF, 1.0)
	_ecrire("[color=#%s]%s rompt son Serment « %s » (%s) : bonus perdu pendant %d combats.[/color]" % [C_DEBUFF.to_html(false), c.nom,
		fs.get("nom", id_serment), fs.get("regle", ""), Alignement.rompu(str(c.id), id_serment)])


## « Jamais en arrière » : commencer son tour en rangée arrière rompt le Serment.
func _serment_rangee(c) -> void:
	if c.rangee == "arriere":
		_rompre_serment(c, "jamais_en_arriere")
		c.effets = c.effets.filter(func(e): return str(e.get("id", "")) != "serment_avant")


## Possédé (Emprise 100) : une vraie chance, affichée, d'agir seul ce tour.
func _possession(c) -> bool:
	var chance := float(c.speciaux.get("possede", 0.0))
	if chance <= 0.0 or rng.randf() * 100.0 >= chance:
		return false
	_bulle(c, "Possédé", C_DEBUFF, 0.8)
	_ecrire("[color=#%s]%s est possédé (%d %%) et agit seul ce tour.[/color]" % [C_DEBUFF.to_html(false), c.nom, int(chance)])
	return true


## Ce qu'une action change à l'alignement : Emprise (face Chaos), Serment « Pas de coup bas », Équilibre.
func _alignement_action(acteur, id: String, comp: Dictionary, cible) -> void:
	if not _heros_aligne(acteur):
		return
	var hid := str(acteur.id)
	var face := Alignement.face_de(id)
	# Équilibre : la face Bon ou Chaos d'une compétence, une fois par combat.
	if face in ["bon", "chaos"] and not id in acteur.competences and float(acteur.speciaux.get("equilibre_faces", 0.0)) > 0.0:
		acteur.set_meta("equilibre_pris", int(acteur.get_meta("equilibre_pris", 0)) + 1)
		_ecrire("[color=#%s]%s use de l'Équilibre : face %s.[/color]" % [C_OR.to_html(false), acteur.nom, "Bon" if face == "bon" else "Chaos"])
	var gain := 0.0
	if face == "chaos":
		gain += Alignement.gain_competence(acteur.stat("volonte"))
	gain += float(comp.get("emprise", 0.0))
	if gain > 0.0:
		var g := Alignement.ajouter_emprise(hid, gain)
		if g > 0.0:
			_ecrire("[color=#%s]%s : Emprise +%s (%d / 100).[/color]" % [Color("a66bd6").to_html(false), acteur.nom,
				str(snappedf(g, 0.1)).replace(".", ","), int(Alignement.emprise(hid))])
	if comp.get("type", "") == "degats" and cible != null and cible.camp != acteur.camp and cible.etat_moral() == "panique":
		_rompre_serment(acteur, "pas_de_coup_bas")


## Faces Bon et Chaos qu'un héros neutre peut encore jouer ce combat (Équilibre).
func _faces_equilibre(c, id: String) -> Array:
	if float(c.speciaux.get("equilibre_faces", 0.0)) <= int(c.get_meta("equilibre_pris", 0)):
		return []
	var f: Dictionary = COMPETENCES.get(id, {}).get("faces", {})
	var l: Array = []
	for al in ["bon", "chaos"]:
		if f.has(al) and COMPETENCES.has(str(f[al])) and str(f[al]) != id:
			l.append(str(f[al]))
	return l


## Fin du combat : « Nul ne tombe seul », pénitences qui avancent, Marques et Serments à choisir.
func _alignement_fin() -> void:
	var heros := combattants.filter(func(x): return _heros_aligne(x))
	var tombe := heros.any(func(x): return not x.vivant())
	for c in heros:
		if tombe:
			_rompre_serment(c, "nul_ne_tombe_seul")
	for c in heros:
		Alignement.fin_combat(str(c.id), c.get_meta("serments_rompus", []))
	for c in heros:
		var hid := str(c.id)
		while Alignement.marques_dues(hid) > 0:
			var props := Alignement.tirer_marques(hid, rng)
			if props.is_empty():
				break
			var opts: Array = []
			for m in props:
				var fm := Alignement.marque(str(m))
				opts.append({"texte": str(fm.get("nom", m)), "detail": str(fm.get("texte", ""))})
			var i: int = await BoiteChoix.demander(self, "%s · Marque de l'Emprise" % c.nom,
				"L'Emprise de %s atteint %d. Le Chaos laisse une Marque : un bonus fort et un défaut, pour toujours (sauf rite)." % [c.nom, int(Alignement.emprise(hid))], opts)
			Alignement.prendre_marque(hid, str(props[maxi(0, i)]))
		while Alignement.serments_dus(hid) > 0 and not Alignement.serments_libres(hid).is_empty():
			var libres := Alignement.serments_libres(hid)
			var opts: Array = []
			for sm in libres:
				var fs := Alignement.serment(str(sm))
				opts.append({"texte": str(fs.get("nom", sm)), "detail": "%s · Règle : %s" % [fs.get("bonus", ""), fs.get("regle", "")]})
			var i: int = await BoiteChoix.demander(self, "%s · Serment" % c.nom,
				"L'alignement de %s atteint %+d. Il peut prêter un Serment : un bonus tant qu'il tient sa règle. Rompu, le bonus se perd pendant %d combats." % [c.nom,
				Partie.jauge_alignement(hid), int(Alignement.regles("serments").get("rupture_combats", 3))], opts)
			Alignement.preter_serment(hid, str(libres[maxi(0, i)]))


## Repousse de la Flore (Boussole des éléments) : +5 % des PV max au début de chaque tour.
func _repousse_flore(c) -> void:
	if not c.vivant() or c.pv >= c.pv_max or not ("flore" in c.elements):
		return
	var part := float(Donnees.valeur("elements", "repousse_flore", {}).get("part", 0.05))
	var gain := mini(c.pv_max - c.pv, maxi(1, int(round(c.pv_max * part))))
	c.pv += gain
	_bulle(c, "+%d" % gain, C_BUFF)
	_ecrire("%s · [color=#%s]Repousse[/color] : +%d PV (%d %% de ses PV max, Flore)." % [c.nom, Elements.couleur("flore").to_html(false), gain, int(round(part * 100.0))])
	_maj_interface()


## Passe à la phase suivante quand les PV du gardien descendent sous son seuil.
func _verifier_phases() -> void:
	for c in combattants.duplicate():
		if c.gardien.is_empty() or not c.vivant():
			continue
		var phases: Array = c.gardien.get("phases", [])
		while c.phase + 1 < phases.size() and float(c.pv) / float(c.pv_max) <= float(phases[c.phase + 1].get("seuil", 0.0)):
			c.phase += 1
			var ph: Dictionary = phases[c.phase]
			var comps: Array = ph.get("competences", [])
			comps = comps.filter(func(x): return COMPETENCES.has(x))
			if not comps.is_empty():
				c.competences = comps
			_banniere.text = str(ph.get("nom", "Phase %d" % (c.phase + 1)))
			_banniere.add_theme_color_override("font_color", C_OR_PALE)
			_banniere.visible = true
			_banniere.modulate.a = 1.0
			_ecrire("[color=#%s][b]%s — %s[/b][/color] %s" % [C_OR.to_html(false), c.nom, ph.get("nom", ""), ph.get("texte", "")])
			_secouer(c)
			var renforts: Array = ph.get("renforts", [])
			if _nb_heros() <= 1:
				renforts = renforts.slice(0, int(c.gardien.get("solo", {}).get("renforts_max", renforts.size())))
			if not renforts.is_empty():
				_invoquer(c, renforts)
			_maj_interface()
			await _attendre(1.4)
			var t := create_tween()
			t.tween_property(_banniere, "modulate:a", 0.0, 0.4)
			t.tween_callback(func(): _banniere.visible = false)


## Fait entrer des renforts dans le camp d'un combattant, en rangée avant.
func _invoquer(source, ids: Array) -> void:
	var fiches := _fiches(ids)
	var lettres := "ABCDEFGH"
	var n := 0
	for d in fiches:
		var c = Combattant.creer(d)
		c.camp = source.camp
		c.invocation = true
		c.rangee = "avant"
		c.couleur = Elements.couleur(c.element_principal())
		if fiches.size() > 1:
			c.nom = "%s %s" % [c.nom, lettres[n]]
		var cote := -1.0 if source.camp == "ennemis" else 1.0
		var z := (3.6 + 1.2 * (n / 2)) * (1.0 if n % 2 == 0 else -1.0)
		var pos := Vector3(cote * 1.6, 0.0, z)
		combattants.append(c)
		_creer_visuel(c, pos)
		c.noeud.scale = Vector3(1.0, 0.05, 1.0)
		create_tween().tween_property(c.noeud, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_BACK)
		c.jauge = 0.0
		if _liste_ennemis and c.camp == "ennemis":
			_liste_ennemis.add_child(_creer_ligne_ennemi(c))
		_ecrire("%s surgit du sol." % c.nom)
		n += 1


# --- Expérience et apprentissage (après une victoire) ---

signal _choix_fin(valeur: String)


## Matériaux d'artisanat : Poussière de cristal (1 par ennemi vaincu), Cristal pur (élite ou gardien),
## et 8 % de chances de Noyau d'élément sur chaque ennemi d'un élément (Voies et arsenal, Gravure).
## Relique d'un gardien vaincu : donnée une fois, quel que soit son sort.
func _reliques_gardiens() -> String:
	if Partie.simulation:
		return ""
	var table: Dictionary = Donnees.valeur("butin", "reliques", {})
	var noms: PackedStringArray = []
	for c in combattants:
		if c.camp != "ennemis" or c.gardien.is_empty() or not table.has(str(c.id)):
			continue
		var id_r := str(table[str(c.id)])
		var drap := "relique_" + id_r
		if Partie.drapeaux.get(drap, false):
			continue
		Partie.drapeaux[drap] = true
		Partie.ajouter_objet(id_r, 1)
		var o := Donnees.entree("objets", "objets", id_r)
		noms.append("[b]%s[/b] : %s" % [o.get("nom", id_r), o.get("propriete", "")])
	if noms.is_empty():
		return ""
	return Icones.bb("eclats", 16, Charte.couleur("cristal")) + "[color=#%s]Relique · %s[/color]" % [Charte.couleur("cristal").to_html(false), " · ".join(noms)]


## Butin d'équipement (vrais %, Persévérance) : une ligne du récapitulatif.
func _butin_equipement(elite: bool) -> String:
	if Partie.simulation:
		return ""
	var Butin := load("res://scripts/systeme/butin.gd")
	var ennemis: Array = []
	var elite_compte := false
	for c in combattants:
		if c.camp != "ennemis" or c.enfui or c.invocation:
			continue
		var est_elite: bool = elite and not elite_compte and c.gardien.is_empty()
		if est_elite:
			elite_compte = true
		ennemis.append({"gardien": not c.gardien.is_empty(), "elite": est_elite})
	if ennemis.is_empty():
		return ""
	# Doigts agiles (Rôdeur) : chance de butin d'objet +25 % (le meilleur de l'équipe).
	var bonus := 0.0
	for x in combattants:
		if x.camp == "heros":
			bonus = maxf(bonus, float(x.speciaux.get("chance_objet", 0.0)))
	var r: Dictionary = Butin.tirer(ennemis, _numero_etage(), rng, bonus)
	var jets: PackedStringArray = []
	for j in r.jets:
		jets.append("%d %%" % int(j[1]))
	var t := Icones.bb("butin", 16, C_OR_PALE)
	if r.objets.is_empty():
		t += "[color=#%s]Aucune pièce (chances : %s) · Persévérance +%d : prochaine chance par ennemi %d %%[/color]" % [C_GRIS.to_html(false),
			", ".join(jets), r.perseverance_apres - r.perseverance_avant, int(Butin.chance("ennemi"))]
	else:
		var noms: PackedStringArray = []
		for id in r.objets:
			var o := Donnees.entree("objets", "objets", str(id))
			noms.append("[b]%s[/b] (%s)" % [o.get("nom", id), Butin.nom_rarete(str(o.get("equipement", {}).get("rarete", "commun")))])
		t += "[color=#%s]%s[/color] [color=#%s]· chances : %s%s[/color]" % [C_OR.to_html(false), ", ".join(noms), C_GRIS.to_html(false), ", ".join(jets),
			(" (dont Persévérance +%d)" % r.perseverance_avant) if r.perseverance_avant > 0 else ""]
	return t


func _butin_artisanat(elite: bool, gardien: bool) -> PackedStringArray:
	var lignes: PackedStringArray = []
	if Partie.simulation:
		return lignes
	var gains := {}
	var chance := float(Artisanat.regles("gravure").get("chance_noyau", 8))
	for c in combattants:
		if c.camp != "ennemis" or c.enfui:
			continue
		gains["poussiere_cristal"] = int(gains.get("poussiere_cristal", 0)) + 1
		var el: String = c.element_principal()
		if el != "neutre" and rng.randf() * 100.0 < chance:
			var n := Artisanat.noyau(el)
			gains[n] = int(gains.get(n, 0)) + 1
	# Essences d'élément : butin rare, sûr sur un gardien.
	var ess: Dictionary = Donnees.valeur("butin", "essences", {})
	var elite_vu := false
	for c in combattants:
		if c.camp != "ennemis" or c.enfui or c.invocation:
			continue
		var el_e: String = c.element_principal()
		if el_e == "neutre" or Donnees.entree("objets", "objets", "essence_" + el_e).is_empty():
			continue
		var ch_e := float(ess.get("ennemi", 2))
		if not c.gardien.is_empty():
			ch_e = float(ess.get("gardien", 100))
		elif elite and not elite_vu:
			elite_vu = true
			ch_e = float(ess.get("elite", 15))
		if rng.randf() * 100.0 < ch_e:
			gains["essence_" + el_e] = int(gains.get("essence_" + el_e, 0)) + 1
	if elite or gardien:
		gains["cristal_pur"] = 2 if gardien else 1
	var textes: PackedStringArray = []
	for id in gains:
		Partie.ajouter_objet(id, int(gains[id]))
		textes.append("%s ×%d" % [Donnees.entree("objets", "objets", id).get("nom", id), int(gains[id])])
	if not textes.is_empty():
		lignes.append(", ".join(textes))
	return lignes


func _experience() -> void:
	var groupe := Donnees.entree("groupes", "groupes", Partie.combat_groupe)
	var xp := int(round(int(groupe.get("xp", 40)) * Partie.multiplicateur_xp))
	# Éclats : 3 × niveau par ennemi vaincu (pas pour une bête apprivoisée, qui a rejoint l'équipe).
	var eclats := 0
	for c in combattants:
		if c.camp == "ennemis" and not c.enfui:
			eclats += 3 * int(c.niveau)
	Partie.ajouter_argent(eclats)
	# Récapitulatif condensé : une ligne pour le butin, une par héros, une par créature.
	var gris := C_GRIS.to_html(false)
	var or_h := C_OR.to_html(false)
	var gardien := combattants.any(func(x): return not x.gardien.is_empty())
	var elite := str(groupe.get("menace", "")) in ["severe", "extreme"]
	var tete := Icones.bb("xp", 16, C_OR_PALE) + "[b]+%d XP[/b]   " % xp + Icones.bb("eclats", 16, Charte.couleur("cristal")) + "[color=#%s]+%d Éclats[/color] [color=#%s](%d)[/color]" % [or_h, eclats, gris, Partie.argent]
	var mats := _butin_artisanat(elite, gardien)
	if not mats.is_empty():
		tete += "   " + Icones.bb("butin", 16, C_OR) + "[color=#%s]%s[/color]" % [gris, mats[0]]
	var lignes: PackedStringArray = [tete]
	# Jetons de la Fosse (groupes.json › jetons) : la monnaie du comptoir de la Fosse.
	var jetons := int(groupe.get("jetons", 0))
	if jetons > 0:
		Partie.ajouter_objet("jeton_fosse", jetons)
		lignes.append(Icones.bb("butin", 16, C_OR) + "[color=#%s]+%d Jetons de la Fosse[/color] [color=#%s](%d)[/color]" % [or_h, jetons, gris, int(Partie.inventaire.get("jeton_fosse", 0))])
	var ligne_relique := _reliques_gardiens()
	if ligne_relique != "":
		lignes.append(ligne_relique)
	var ligne_butin := _butin_equipement(elite)
	if ligne_butin != "":
		lignes.append(ligne_butin)
	var pts := Voies.points_maitrise(_numero_etage(), elite, gardien)
	# Niveau moyen des ennemis (sans les renforts invoqués) : sert à réduire l'XP d'un groupe en avance.
	var niv_ennemis := 0.0
	var nb_ennemis := 0
	for x in combattants:
		if x.camp == "ennemis" and not x.invocation:
			niv_ennemis += float(x.niveau)
			nb_ennemis += 1
	niv_ennemis = niv_ennemis / maxf(1.0, float(nb_ennemis))
	for c in combattants:
		if c.creature or c.allie or c.camp != "heros" or Donnees.entree("combattants", "combattants", c.id).is_empty():
			continue
		var e := Voies.etat(c.id)
		var niv_avant := int(e.niveau)
		var cumul := {}
		var nb_niv := 0
		var f_xp := Rencontres.facteur_xp(niv_avant, niv_ennemis)
		var xp_h := int(round(xp * f_xp))
		for niv in Voies.gagner_xp(c.id, xp_h):
			if nb_niv == 0:
				Sons.jouer("niveau", 0.0)
			nb_niv += 1
			for st in niv.gains:
				cumul[st] = int(cumul.get(st, 0)) + int(niv.gains[st])
		var el: String = c.element_principal()
		var t := Icones.bb(el, 16, Elements.couleur(el)) + "[b]%s[/b] " % c.nom
		if nb_niv > 0:
			t += Icones.bb("niveau", 16, C_OR) + "[color=#%s][b]niv %d → %d[/b][/color]" % [or_h, niv_avant, int(e.niveau)]
		else:
			t += "niv %d" % int(e.niveau)
		t += " [color=#%s]· XP %d/%d[/color]" % [gris, int(e.xp), Voies.xp_pour_niveau_suivant(int(e.niveau))]
		if f_xp < 1.0:
			t += " [color=#%s](+%d XP, −%d %% : en avance sur ces ennemis)[/color]" % [gris, xp_h, int(round((1.0 - f_xp) * 100.0))]
		for m in Voies.gagner_maitrise(c.id, pts):
			var v := Voies.voie(m.voie)
			var suiv := Voies.rang_suivant(c.id, m.voie)
			t += "  " + Icones.bb("maitrise", 16, Charte.couleur("cristal")) + "[color=#%s]%s +%s (%d%s)[/color]" % [gris, v.get("nom", m.voie),
				str(snappedf(m.apres - m.avant, 0.01)).replace(".", ","), int(m.apres), "/%d" % int(suiv.maitrise) if not suiv.is_empty() else ""]
			if m.rang_monte:
				var ouv := Voies.ouvert(c.id, m.voie)
				var noms: PackedStringArray = []
				for a in ouv.actives:
					noms.append(str(COMPETENCES.get(Voies.face(a, c.id), {}).get("nom", a)))
				t += "\n    " + Icones.bb("rang", 16, C_OR) + "[color=#%s][b]%s %s ![/b] %s[/color]" % [or_h, v.get("nom", m.voie), Voies.nom_rang(Voies.rang(c.id, m.voie)), ", ".join(noms)]
		if nb_niv > 0:
			var g: PackedStringArray = []
			for st in Combattant.ORDRE_STATS:
				if cumul.has(st):
					g.append("%s %+d" % [Combattant.NOMS_STATS.get(st, st), cumul[st]])
			t += "\n    [color=#%s]%s · +%d points d'amélioration[/color]" % [gris, ", ".join(g), nb_niv * int(Voies.regles_amelio().get("par_niveau", 3))]
		lignes.append(t)
	var a_apprendre: Array = []  # [id_heros, …] une entrée par compétence à choisir
	for c in combattants:
		if not c.creature:
			continue
		var etat := Partie.creature(c.maitre)
		var avant := Creature.nom(etat)
		var niv_avant := int(etat.niveau)
		var extra: PackedStringArray = []
		var f_xp_c := Rencontres.facteur_xp(niv_avant, niv_ennemis)
		var xp_c := int(round(xp * f_xp_c))
		for ev in Creature.gagner_xp(etat, xp_c):
			match ev.type:
				"eveil", "forme":
					extra.append(Icones.bb("evolution", 16, C_OR) + "[color=#%s][b]devient %s ![/b][/color]" % [or_h, ev.nom])
					Partie.Plateforme.debloquer_succes("premiere_evolution")
					if ev.type == "forme":
						Partie.Plateforme.debloquer_succes("troisieme_forme")
				"apprendre":
					a_apprendre.append(c.maitre)
		var t := Icones.bb("faune", 16, Elements.couleur("faune")) + "[b]%s[/b] " % avant
		if int(etat.niveau) > niv_avant:
			t += Icones.bb("niveau", 16, C_OR) + "[color=#%s][b]niv %d → %d[/b][/color]" % [or_h, niv_avant, int(etat.niveau)]
		else:
			t += "niv %d" % int(etat.niveau)
		t += " [color=#%s]· XP %d/%d[/color]" % [gris, int(etat.xp), Creature.xp_pour_niveau_suivant(int(etat.niveau))]
		if f_xp_c < 1.0:
			t += " [color=#%s](+%d XP, −%d %%)[/color]" % [gris, xp_c, int(round((1.0 - f_xp_c) * 100.0))]
		for x in extra:
			t += "  " + x
		var n_app := a_apprendre.count(c.maitre)
		if n_app > 0:
			t += "  " + Icones.bb("apprendre", 16, Charte.couleur("cristal")) + "[color=#%s]%d compétence%s à choisir[/color]" % [Charte.couleur("cristal").to_html(false), n_app, "s" if n_app > 1 else ""]
		lignes.append(t)
	if lignes.size() == 1 and eclats == 0:
		return  # rien à montrer
	# La bannière « Victoire » s'efface pour laisser lire le récapitulatif.
	create_tween().tween_property(_banniere, "modulate:a", 0.0, 0.4)
	_montrer_fiche("\n".join(lignes))
	# Le récapitulatif reste lisible jusqu'à « Continuer » ; les choix de compétences viennent après.
	_vider_menu()
	_titre_menu.text = "Fin du combat"
	_bouton("Continuer", C_TEXTE, func(): _choix_fin.emit(""))
	_focus_premier()
	await _choix_fin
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
		var b := _bouton_competence(comp, func(): _choix_fin.emit(id), "", id)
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
	if comp.get("cible", "") == "allie_ko":
		# Relever : un allié à terre (pas une créature fondue dans une fusion, pas un renfort).
		return combattants.filter(func(c): return c.camp == acteur.camp and c.pv <= 0 and not c.enfui and not c.invocation)
	var cibles := combattants.filter(func(c): return c.camp == camp_cible and c.vivant())
	if comp.type == "capture":
		return cibles.filter(func(c): return c.sauvage)
	if comp.get("exclut_soi", false):
		cibles.erase(acteur)
	if camp_cible != acteur.camp:
		var provocateurs := cibles.filter(func(c): return c.provoque())
		if not provocateurs.is_empty() and acteur.camp == "ennemis":
			return provocateurs
		if comp.get("portee", "") == "melee":
			var avant := cibles.filter(func(c): return c.rangee == "avant")
			for c in cibles:
				c.couvert = c.rangee == "arriere" and not avant.is_empty()
			# Allonge (lance, arc) : le coup atteint aussi la rangée arrière.
			if not avant.is_empty() and float(acteur.speciaux.get("allonge", 0.0)) <= 0.0:
				return avant
	return cibles


## Compétence telle que l'acteur la lance : une arme gravée donne son élément aux attaques physiques neutres.
func _comp_de(acteur, id: String) -> Dictionary:
	var comp: Dictionary = COMPETENCES[id]
	# Évocateur : « heros » = l'élément du lanceur (le sort et ses marques).
	if str(comp.get("element", "")) == "heros":
		var el: String = acteur.element_principal()
		comp = comp.duplicate(true)
		comp.element = el
		for e in comp.get("effets", []) + comp.get("effets_cible", []):
			if str(e.get("element", "")) == "heros":
				e.element = el
				e.nom_element = Elements.nom(el)
	# Lame vive (Lame-sort) : l'attaque de base prend l'élément du héros.
	if id == "attaque" and float(acteur.speciaux.get("attaque_elementaire", 0.0)) > 0.0 and acteur.element_principal() != "neutre":
		comp = comp.duplicate()
		comp.element = acteur.element_principal()
	if acteur.element_arme != "" and comp.get("type", "") == "degats" and comp.get("nature", "physique") == "physique" \
			and str(comp.get("element", "neutre")) == "neutre":
		comp = comp.duplicate()
		comp.element = acteur.element_arme
	return comp


## Forme légendaire : effets de son pouvoir posés au début du combat (lui, l'équipe, sa rangée, la rangée avant).
func _pouvoir_legendaire(c) -> void:
	var pw: Dictionary = c.pouvoir
	if pw.is_empty():
		return
	var allies := combattants.filter(func(x): return x.camp == c.camp and x.vivant())
	var groupes := {"effets_soi": [c], "effets_equipe": allies, "effets_rangee": allies.filter(func(x): return x.rangee == c.rangee),
		"effets_avant": allies.filter(func(x): return x.rangee == "avant")}
	for cle in groupes:
		var k := 0
		for e in pw.get(cle, []):
			for x in groupes[cle]:
				x.ajouter_effet({"id": "legendaire_%s_%s_%d" % [c.id, cle, k], "stat": str(e[0]), "valeur": float(e[1]), "tours": 999}, false)
			k += 1
	if float(pw.get("bouclier_equipe_pct", 0.0)) > 0.0:
		for x in allies:
			x.ajouter_effet({"id": "bouclier", "stat": "bouclier", "valeur": round(x.pv_max * float(pw.bouclier_equipe_pct) / 100.0), "tours": 999}, false)
	_ecrire("[color=#%s]%s : %s[/color]" % [C_OR.to_html(false), c.nom, str(pw.get("texte", ""))])


## Panoplies à 4 pièces : leurs effets durent tout le combat.
func _effets_panoplies(c) -> void:
	var pe := Artisanat.effets_combat(Voies.etat(str(c.id)).get("equipement", {}))
	for e in pe.effets:
		c.ajouter_effet(e, false)
	if str(pe.element) != "":
		c.elements = [pe.element]
	if float(pe.bouclier_pct) > 0.0:
		c.ajouter_effet({"id": "bouclier", "stat": "bouclier", "valeur": round(c.pv_max * float(pe.bouclier_pct) / 100.0), "tours": 999}, false)
	if float(pe.jauge) > 0.0:
		c.set_meta("jauge_panoplie", float(pe.jauge))
	for k in pe.speciaux:
		c.speciaux[k] = float(c.speciaux.get(k, 0.0)) + float(pe.speciaux[k])


func _executer(acteur, id: String, cible, puissance_mult := 1.0, suffixe := "écho") -> void:
	var comp: Dictionary = _comp_de(acteur, id)
	_alignement_action(acteur, id, comp, cible)
	if comp.get("type", "") == "capture":
		comp = comp.duplicate()
		comp.sceau = str(acteur.get_meta("sceau", ""))
		if comp.sceau != "" and not Partie.simulation:
			Partie.ajouter_objet(comp.sceau, -1)
	# Confusion : une vraie chance (affichée) de frapper n'importe qui, alliés compris.
	if comp.type == "degats" and acteur.modificateur("confusion") > 0.0:
		var chance := float(_regles_statuts().get("confusion_chance", 40))
		if rng.randf() * 100.0 < chance:
			var autres := combattants.filter(func(x): return x != acteur and x.vivant() and not x.enfui)
			if not autres.is_empty():
				cible = autres[rng.randi_range(0, autres.size() - 1)]
				_bulle(acteur, "Confus", C_DEBUFF, 0.8)
				_ecrire("[color=#%s]%s est confus (%d %%) et frappe %s.[/color]" % [C_DEBUFF.to_html(false), acteur.nom, int(chance), cible.nom])
	if puissance_mult != 1.0:
		comp = comp.duplicate()
		comp.puissance = float(comp.get("puissance", 0.0)) * puissance_mult
		comp.nom = "%s (%s)" % [comp.nom, suffixe]
	var coul := _couleur_comp(comp).to_html(false)
	# Protéger (Rempart, face Bon) : le protecteur prend le coup à la place de l'allié.
	if comp.type == "degats" and acteur.camp != cible.camp:
		var p = _protecteur(cible)
		if p != null:
			_ecrire("[color=#%s]%s s'interpose devant %s.[/color]" % [C_ALLIE.to_html(false), p.nom, cible.nom])
			_bulle(p, "Protège", C_ALLIE, 0.9)
			cible = p
	var r := Regles.prevoir(acteur, cible, comp)
	match comp.type:
		"degats":
			await _elan(acteur, cible)
			await EffetsSorts.lancer(self, acteur, cible, comp)
			var res := Regles.resoudre(r, rng)
			if not res.touche and not r.nourrit:
				if await _proposer_fortune(acteur, "%s rate %s avec %s." % [acteur.nom, cible.nom, comp.nom]):
					res = Regles.resoudre(r, rng)
			elif res.critique and acteur.camp != cible.camp:
				if await _proposer_fortune(cible, "%s va subir un coup critique de %s (%d dégâts)." % [cible.nom, acteur.nom, res.montant]):
					res = Regles.resoudre(r, rng)
			if not res.touche:
				Sons.jouer("rate")
				_bulle(cible, "Raté", C_GRIS)
				_ecrire("%s · [color=#%s]%s[/color] → %s : raté." % [acteur.nom, coul, comp.nom, cible.nom])
			elif Partie.dieu and cible.camp == "heros" and not r.nourrit:
				_bulle(cible, "0", C_GRIS)
				_ecrire("%s · [color=#%s]%s[/color] → %s : aucun dégât (mode dieu)." % [acteur.nom, coul, comp.nom, cible.nom])
			elif r.nourrit:
				Sons.jouer("soin")
				cible.pv = mini(cible.pv_max, cible.pv + res.montant)
				_bulle(cible, "+%d" % res.montant, C_BUFF)
				# Nourri : sa prochaine action est renforcée.
				cible.ajouter_effet({"id": "nourri", "stat": "nourri", "valeur": float(Donnees.valeur("elements", "nourri_elan", {}).get("bonus", 0.15)), "tours": 1}, false)
				_ecrire("%s · [color=#%s]%s[/color] → %s : [color=#%s]l'élément le nourrit, +%d PV[/color]." % [
					acteur.nom, coul, comp.nom, cible.nom, C_BUFF.to_html(false), res.montant])
			elif cible.modificateur("invulnerable") > 0.0:
				_bulle(cible, "Intouchable", C_ALLIE, 1.0)
				_ecrire("%s · [color=#%s]%s[/color] → %s : aucun dégât (Citadelle)." % [acteur.nom, coul, comp.nom, cible.nom])
			else:
				# Citadelle (fusion) : un allié fusionné prend une part du coup à la place de la cible.
				res.montant = _encaisser(cible, int(res.montant))
				# Bouclier (Soin béni) : absorbe d'abord.
				var absorbe := _absorber(cible, int(res.montant))
				res.montant = int(res.montant) - absorbe
				if absorbe > 0:
					_bulle(cible, "Bouclier −%d" % absorbe, C_ALLIE, 1.2)
				cible.pv = maxi(0, cible.pv - res.montant)
				# Tenir bon (passif du Rempart) : une fois par combat, il reste à 1 PV.
				if cible.pv <= 0 and cible.modificateur("egide") > 0.0:
					cible.pv = 1
					_bulle(cible, "Égide", C_OR, 1.3)
				elif cible.pv <= 0 and _serment_tenu(cible):
					cible.pv = 1
					_bulle(cible, "Serment tenu", C_OR, 1.3)
					_ecrire("[color=#%s]Le serment tient %s debout, à 1 PV.[/color]" % [C_OR.to_html(false), cible.nom])
				elif cible.pv <= 0 and float(cible.speciaux.get("renaissance", 0.0)) > 0.0 and not cible.has_meta("renaissance_prise"):
					# Forme légendaire (Tanngrisnir, Bennu) : une fois par combat, revient avec une part de ses PV.
					cible.set_meta("renaissance_prise", true)
					cible.pv = maxi(1, int(round(cible.pv_max * float(cible.speciaux.renaissance))))
					_bulle(cible, "Renaît", C_OR, 1.3)
					_ecrire("[color=#%s]%s renaît avec %d PV ![/color]" % [C_OR.to_html(false), cible.nom, cible.pv])
				elif cible.pv <= 0 and float(cible.speciaux.get("tenir_bon", 0.0)) > 0.0 and not cible.has_meta("tenir_bon_pris"):
					cible.pv = 1
					cible.set_meta("tenir_bon_pris", true)
					_bulle(cible, "Tient bon", C_OR, 1.3)
					_ecrire("[color=#%s]%s tient bon, à 1 PV ![/color]" % [C_OR.to_html(false), cible.nom])
				# Bjarki (ours) : la première fois sous 50 % de ses PV, il entre en furie.
				if cible.vivant() and float(cible.speciaux.get("furie", 0.0)) > 0.0 and not cible.has_meta("furie_prise") and cible.pv < cible.pv_max * 0.5:
					cible.set_meta("furie_prise", true)
					cible.ajouter_effet({"id": "furie", "stat": "attaque", "valeur": 0.3, "tours": 3}, false)
					cible.ajouter_effet({"id": "furie_egide", "stat": "egide", "valeur": 1, "tours": 2}, false)
					_bulle(cible, "Furie", C_DEBUFF, 1.3)
					_ecrire("[color=#%s]%s entre en furie : ATQ +30 %%, et il ne peut plus tomber pendant 2 tours ![/color]" % [C_OR.to_html(false), cible.nom])
				_apres_coup(acteur, cible, comp, int(res.montant))
				_gagner_fusion(acteur, float(res.montant) / maxf(1.0, cible.pv_max), "inflige")
				_gagner_fusion(cible, float(res.montant) / maxf(1.0, cible.pv_max), "subi")
				var texte := str(res.montant)
				var col := C_TEXTE
				if r.mult > 1.0:
					col = Color(1.0, 0.62, 0.30)
				elif r.mult < 1.0:
					col = C_GRIS
				if res.critique:
					Sons.jouer("critique")
				elif comp.get("nature", "physique") == "magique":
					Sons.jouer_parmi(["el_" + str(comp.get("element", "neutre")), "coup_magique"])
				else:
					Sons.jouer_parmi(["arme_" + _famille_arme(acteur), "el_" + str(comp.get("element", "neutre")) if acteur.creature else "", "coup"])
				if res.critique:
					texte = "%d !" % res.montant
					col = C_OR
					_bulle(cible, "CRITIQUE", C_OR, 0.9)
				_bulle(cible, texte, col, 0.0, str(comp.get("element", "neutre")))
				_secouer(cible)
				EffetsSorts.impact(self, cible, comp, res.critique)
				_ressenti_coup(res.critique)
				if res.critique:
					cible.perdre_moral(5.0)
				var note := ""
				if r.mult > 1.0:
					note = " · efficace ×%.1f" % r.mult
				elif r.mult < 1.0:
					note = " · résisté ×%.1f" % r.mult
				if res.critique:
					note += " · critique"
				if res.get("pare", false):
					note += " · gardé ×0,5"
					Sons.jouer("parade")
					_bulle(cible, "Garde", C_OR, 0.7)
				_ecrire("%s · [color=#%s]%s[/color] → %s : [b]%d[/b] dégâts%s." % [acteur.nom, coul, comp.nom, cible.nom, res.montant, note])
				for e in comp.get("effets_soi", []):
					acteur.ajouter_effet(e, true)
				if res.critique and cible.vivant() and acteur.camp != cible.camp \
						and float(res.montant) > cible.pv_max * float(Donnees.valeur("blessures", "seuil_pct", 25)) / 100.0:
					await _blessure_grave(cible)
				if not cible.vivant():
					Sons.jouer("ko")
					_moral_chute(cible)
					_ecrire("[color=#%s]%s est vaincu.[/color]" % [C_GRIS.to_html(false), cible.nom])
					var faim := float(acteur.speciaux.get("faim", 0.0))
					if faim > 0.0 and acteur.camp != cible.camp and acteur.vivant():
						var gf := int(round(acteur.pv_max * faim))
						acteur.pv = mini(acteur.pv_max, acteur.pv + gf)
						_bulle(acteur, "Faim +%d" % gf, C_DEBUFF, 1.2)
					var souffle := float(acteur.speciaux.get("second_souffle", 0.0))
					if souffle > 0.0 and acteur.camp != cible.camp:
						acteur.jauge += souffle
						_bulle(acteur, "Second souffle", C_BUFF, 1.2)
					var t := create_tween()
					if _animer(cible, "Death", false):
						# La bête s'effondre, puis s'efface.
						t.tween_interval(1.4)
						t.tween_property(cible.noeud, "scale", Vector3(0.6, 0.6, 0.6), 0.25)
					else:
						t.tween_property(cible.noeud, "scale", Vector3(1.0, 0.05, 1.0), 0.3)
					t.tween_callback(func(): cible.noeud.visible = false)
		"capture":
			await _elan(acteur, cible)
			var reussi: bool = rng.randf() * 100.0 < r.touche
			if not reussi and await _proposer_fortune(acteur, "%s n'arrive pas à apprivoiser %s (%d %%)." % [acteur.nom, cible.nom, int(round(r.touche))]):
				reussi = rng.randf() * 100.0 < r.touche
			Sons.jouer("capture" if reussi else "rate")
			if reussi:
				cible.enfui = true
				var etat := Creature.nouvelle(cible.animal)
				etat.niveau = cible.niveau
				etat.eveil = cible.eveil
				etat.traits = cible.traits.duplicate()
				if cible.variante != "":
					etat.variante = cible.variante
				var ou := Partie.capturer(etat)
				# Légendaire unique : elle est liée pour toute la partie, et reprend sa pierre.
				if Creature.est_unique(etat):
					Partie.drapeaux["legendaire_" + str(cible.animal)] = "liee"
					var obj_ep := str(Creature.animal(cible.animal).get("epreuve", {}).get("objet", ""))
					if obj_ep != "" and not Partie.simulation:
						Partie.ajouter_objet(obj_ep, -int(Partie.inventaire.get(obj_ep, 0)))
				_bulle(cible, "Apprivoisé !", C_OR)
				_ecrire("[color=#%s]%s apprivoise %s (%d %%). %s[/color]" % [C_OR.to_html(false), acteur.nom, cible.nom, int(round(r.touche)),
					"Il rejoint les créatures portées." if ou == "portees" else "Les créatures portées sont au complet : il part dans la réserve."])
				Journal.info("Capture : %s niv. %d." % [cible.animal, cible.niveau])
				var t := create_tween()
				t.tween_property(cible.noeud, "scale", Vector3(0.1, 0.1, 0.1), 0.4)
				t.tween_callback(func(): cible.noeud.visible = false)
			else:
				_bulle(cible, "Se dérobe", C_GRIS)
				_ecrire("%s tente d'apprivoiser %s (%d %%) : la bête se dérobe." % [acteur.nom, cible.nom, int(round(r.touche))])
		"soin":
			Sons.jouer("soin")
			EffetsSorts.soutien(self, acteur, cible, comp)
			if acteur.camp == "heros":
				_echo_soins += 1
			var soigne := _soin_recu(cible, float(r.min))
			_suivi_de(acteur).soins += mini(soigne, cible.pv_max - cible.pv)
			_gagner_fusion(acteur, float(mini(soigne, cible.pv_max - cible.pv)) / maxf(1.0, cible.pv_max), "soin")
			cible.pv = mini(cible.pv_max, cible.pv + soigne)
			_bulle(cible, "+%d" % soigne, C_BUFF)
			_floraison_alliee(acteur, cible, comp)
			# Sève-Mère : chaque soin fait repousser la cible.
			var srp := float(acteur.speciaux.get("soin_repousse", 0.0))
			if srp > 0.0:
				cible.ajouter_effet({"id": "seve_mere", "stat": "regen", "valeur": srp, "tours": 2}, false)
			if comp.get("purge_soin", false):
				cible.effets = cible.effets.filter(func(e): return not Combattant.negatif(e) or e.has("blessure"))
			if comp.has("moral_soin"):
				cible.gagner_moral(float(comp.moral_soin))
			if comp.has("jauge_lanceur"):
				acteur.jauge += float(comp.jauge_lanceur)
			if comp.get("soin_creature", false):
				var crs = _creature_de(acteur)
				if crs and crs.vivant():
					var gs := _soin_recu(crs, float(r.min))
					crs.pv = mini(crs.pv_max, crs.pv + gs)
					_bulle(crs, "+%d" % gs, C_BUFF)
			var sm := float(acteur.speciaux.get("soin_moral", 0.0))
			if sm > 0.0:
				cible.gagner_moral(sm)
			for e in comp.get("effets_soin", []):
				cible.ajouter_effet(e, cible == acteur)
				_bulle(cible, _tag_effet(e), C_BUFF, 1.1)
			if comp.has("bouclier_pct"):
				var pts := int(round(cible.pv_max * float(comp.bouclier_pct) / 100.0))
				cible.ajouter_effet({"id": "bouclier", "stat": "bouclier", "valeur": float(pts), "tours": 2}, cible == acteur)
				_bulle(cible, "Bouclier %d" % pts, C_ALLIE, 0.9)
			_ecrire("%s · [color=#%s]%s[/color] → %s : [color=#%s]+%d PV[/color]." % [
				acteur.nom, coul, comp.nom, cible.nom, C_BUFF.to_html(false), r.min])
		"relever":
			Sons.jouer("soin")
			EffetsSorts.soutien(self, acteur, cible, comp)
			cible.pv = maxi(1, int(round(cible.pv_max * float(comp.get("pv_pct", 30)) / 100.0)))
			cible.effets = cible.effets.filter(func(e): return e.has("blessure"))
			cible.moral = maxf(cible.moral, 50.0)
			cible.jauge = 0.0
			for e in comp.get("effets", []):
				cible.ajouter_effet(e, false)
			if comp.has("bouclier_pct"):
				cible.ajouter_effet({"id": "bouclier", "stat": "bouclier", "valeur": round(cible.pv_max * float(comp.bouclier_pct) / 100.0), "tours": 2}, false)
			if cible.noeud:
				cible.noeud.visible = true
				cible.noeud.scale = Vector3.ONE
				_animer(cible, "Idle", false)
			_bulle(cible, "Relevé", C_BUFF, 1.2)
			_ecrire("%s · [color=#%s]%s[/color] → %s : [color=#%s]se relève avec %d PV.[/color]" % [acteur.nom, coul, comp.nom, cible.nom, C_BUFF.to_html(false), cible.pv])
		"passer":
			_rompre_serment(acteur, "coeur_ferme")
			acteur.jauge = JAUGE_TOUR * float(comp.get("garde_jauge", 0.5))
			_bulle(acteur, "Passe", C_GRIS)
			_ecrire("%s passe son tour (garde %d %% de sa jauge)." % [acteur.nom, int(round(float(comp.get("garde_jauge", 0.5)) * 100))])
		"effet":
			Sons.jouer("effet")
			EffetsSorts.soutien(self, acteur, cible, comp)
			var textes: PackedStringArray = []
			if comp.has("absorption"):
				# Rune d'absorption : l'équipe boit l'élément de cette cible.
				var el_abs: String = cible.element_principal()
				for x in combattants:
					if x.camp == acteur.camp and x.vivant():
						x.ajouter_effet({"id": "absorbe", "stat": "absorbe", "valeur": 1.0, "tours": int(comp.absorption), "element": el_abs, "nom_element": Elements.nom(el_abs)}, x == acteur)
				textes.append("l'équipe absorbe l'élément %s" % Elements.nom(el_abs))
			if comp.get("inversion", false):
				var allies := combattants.filter(func(x): return x.camp == acteur.camp and x.vivant() and x != acteur)
				if not allies.is_empty():
					allies.sort_custom(func(a, b): return a.jauge < b.jauge)
					var lent = allies[0]
					var j: float = lent.jauge
					lent.jauge = cible.jauge
					cible.jauge = j
					textes.append("jauge échangée avec %s" % lent.nom)
			if comp.has("ordre_creature"):
				var cro = _creature_de(acteur)
				if cro and cro.vivant():
					cro.jauge = JAUGE_TOUR
					cro.ajouter_effet({"id": "ordre_atq", "stat": "attaque", "valeur": float(comp.ordre_creature), "tours": 1}, false)
					cro.ajouter_effet({"id": "ordre_mag", "stat": "magie", "valeur": float(comp.ordre_creature), "tours": 1}, false)
					textes.append("%s joue tout de suite" % cro.nom)
			if comp.get("avec_creature", false):
				var crw = _creature_de(acteur)
				if crw and crw.vivant():
					for e in comp.effets:
						crw.ajouter_effet(e, false)
			if comp.get("remplit_fusion", false) and _creature_de(acteur) != null:
				_jauge_fusion[str(acteur.id)] = float(_cfg_fusion().get("max", 100))
				textes.append("jauge de fusion pleine")
			if comp.has("amplifie"):
				# Ultime refrain : les bonus en cours valent double (ils gardent leur durée).
				var n_amp := 0
				for e in cible.effets:
					if not Combattant.negatif(e) and int(e.get("tours", 0)) < 99 and not e.get("amplifie", false) \
							and not e.stat in ["fusion", "provoque", "protege", "invulnerable", "immunite", "trace"]:
						e.valeur = float(e.valeur) * float(comp.amplifie)
						e.amplifie = true
						n_amp += 1
				textes.append("%d bonus doublé(s)" % n_amp)
			for e0 in comp.effets:
				var e: Dictionary = e0
				var bp := int(acteur.speciaux.get("buffs_plus", 0))
				if bp > 0 and cible.camp == acteur.camp and not Combattant.negatif(e) and not e.get("jusqu_au_tour", false):
					e = e.duplicate()
					e.tours = int(e.tours) + bp
				if e.stat in ["protege", "lien"]:
					e = e.duplicate()
					e.par = acteur.id
				cible.ajouter_effet(e, cible == acteur)
				var positif: bool = not Combattant.negatif(e)
				textes.append(Combattant.texte_effet(e))
				_bulle(cible, _tag_effet(e), C_BUFF if positif else C_DEBUFF, 0.6 + textes.size() * 0.35)
			if comp.has("moral"):
				var m := float(comp.moral)
				if m >= 0.0:
					cible.gagner_moral(m)
				else:
					cible.perdre_moral(-m)
				textes.append("Moral %+d" % int(m))
				_bulle(cible, "Moral %+d" % int(m), C_MORAL if m > 0 else C_DEBUFF, 0.6 + textes.size() * 0.35)
			if comp.has("jauge"):
				cible.jauge = maxf(0.0, cible.jauge + float(comp.jauge))
				textes.append("jauge %+d" % int(comp.jauge))
			if comp.get("purge", false):
				var n_avant: int = cible.effets.size()
				cible.effets = cible.effets.filter(func(x): return not Combattant.negatif(x) or x.has("blessure"))
				textes.append("%d effet(s) négatif(s) retiré(s)" % (n_avant - cible.effets.size()))
				_bulle(cible, "Purifié", C_BUFF, 0.9)
			_ecrire("%s · [color=#%s]%s[/color] → %s : %s." % [acteur.nom, coul, comp.nom, cible.nom, ", ".join(textes)])
	_maj_interface()
	await _attendre(0.45)


## Héros dont la Fortune couvre ce combattant (lui-même, ou le maître d'une créature) ; "" pour l'ennemi.
func _proprio_fortune(c) -> String:
	if c.camp != "heros":
		return ""
	return str(c.maitre) if c.creature else str(c.id)


## Fortune : propose au joueur de relancer un jet qui tourne mal pour ce combattant.
## Renvoie true si le point est dépensé (le jet doit être relancé). Refuser garde le point.
func _proposer_fortune(c, texte: String) -> bool:
	var h := _proprio_fortune(c)
	if h == "" or int(fortune.get(h, 0)) <= 0 or _fini:
		return false
	if Partie.simulation:
		fortune[h] = int(fortune[h]) - 1
		return true
	if Partie.controleur(h) != "local":
		return false
	# Combat automatique : jamais de jet de Fortune, ce choix reste au joueur (le point est gardé).
	if _auto:
		return false
	var menu_avant = _c_au_menu
	_vider_menu()
	_titre_menu.text = "Fortune de %s (%d)" % [h.capitalize(), int(fortune[h])]
	_ecrire("[color=#%s]%s[/color]" % [C_OR.to_html(false), texte])
	var oui := _bouton("Relancer le jet (Fortune)", C_OR, func(): _fortune_choisie.emit(true), "1 / combat")
	oui.focus_entered.connect(func(): _montrer_fiche("[b]Fortune[/b]\n%s\nChaque héros a 1 point de Fortune par combat : il relance un jet qui le concerne, lui ou sa créature (toucher, critique subi, apprivoisement, panique). Le nouveau jet compte, même s'il est pire." % texte))
	_bouton("Garder le résultat", C_GRIS, func(): _fortune_choisie.emit(false))
	_retour = func(): _fortune_choisie.emit(false)
	_focus_premier()
	var choix: bool = await _fortune_choisie
	_vider_menu()
	_c_au_menu = menu_avant
	if choix:
		fortune[h] = int(fortune[h]) - 1
		Sons.jouer("fortune")
		_bulle(c, "Fortune", C_OR, 1.2)
		_ecrire("[color=#%s]%s use de sa Fortune : on relance.[/color]" % [C_OR.to_html(false), h.capitalize()])
	return choix


## Qui protège ce combattant (effet « protege » posé par un allié encore debout), sinon null.
func _protecteur(cible):
	for e in cible.effets:
		if e.stat == "protege":
			for x in combattants:
				if x.id == e.get("par", "") and x != cible and x.vivant() and x.camp == cible.camp:
					return x
	return null


## Le bouclier absorbe une partie des dégâts. Renvoie ce qui a été absorbé.
func _absorber(cible, montant: int) -> int:
	for e in cible.effets:
		if e.stat == "bouclier" and e.valeur > 0.0:
			var a := mini(montant, int(e.valeur))
			e.valeur -= a
			if e.valeur <= 0.0:
				cible.effets.erase(e)
			return a
	return 0


## Après un coup qui porte : Épines (renvoi), Drain, recul de jauge.
func _apres_coup(acteur, cible, comp: Dictionary, montant: int) -> void:
	if montant <= 0:
		return
	var charges_avant := _echo_charges
	_suivre_charge(cible, comp, montant)
	if cible.camp == "heros" and not cible.invocation and not cible.vivant():
		_echo_ko = true
	_suivre_coup(acteur, cible, montant, _echo_charges > charges_avant)
	var renvoi: float = cible.modificateur("renvoi")
	if renvoi > 0.0 and comp.get("portee", "") == "melee" and acteur.vivant():
		var r := int(round(montant * renvoi))
		if r > 0:
			acteur.pv = maxi(1, acteur.pv - r)  # les épines blessent, elles ne tuent pas
			_bulle(acteur, "Épines −%d" % r, C_DEBUFF, 0.9)
			_ecrire("Les épines de %s renvoient %d dégâts à %s." % [cible.nom, r, acteur.nom])
	if comp.has("drain"):
		var soin := int(round(montant * float(comp.drain) * (1.0 + float(acteur.speciaux.get("drain_bonus", 0.0)))))
		# drain_vers : « allie » = l'allié le plus blessé, « equipe » = partagé entre tous les alliés debout.
		var vers := str(comp.get("drain_vers", ""))
		var receveurs: Array = [acteur]
		var debout := combattants.filter(func(x): return x.camp == acteur.camp and x.vivant())
		if vers == "allie" and not debout.is_empty():
			debout.sort_custom(func(a1, b1): return float(a1.pv) / a1.pv_max < float(b1.pv) / b1.pv_max)
			receveurs = [debout[0]]
		elif vers == "equipe" and not debout.is_empty():
			receveurs = debout
		var part := int(round(float(soin) / receveurs.size()))
		for rx in receveurs:
			var gx := _soin_recu(rx, part) if rx != acteur else part
			rx.pv = mini(rx.pv_max, rx.pv + gx)
			_bulle(rx, "+%d" % gx, C_BUFF, 0.9)
		_ecrire("%s draine %d PV%s." % [acteur.nom, soin, "" if receveurs == [acteur] else " pour %s" % ", ".join(receveurs.map(func(x): return x.nom))])
	# Fusion Soif : une part des dégâts revient en PV. Fusion Communion : soigne toute l'équipe.
	var vv: float = acteur.modificateur("vol_vie")
	if vv > 0.0 and acteur.vivant():
		var g := int(round(montant * vv))
		acteur.pv = mini(acteur.pv_max, acteur.pv + g)
		_bulle(acteur, "+%d" % g, C_BUFF, 0.9)
		_ecrire("%s boit %d PV (Soif)." % [acteur.nom, g])
	var cm: float = acteur.modificateur("communion")
	if cm > 0.0:
		var g2 := int(round(montant * cm))
		for x in combattants:
			if x.camp == acteur.camp and x.vivant() and x.pv < x.pv_max:
				var gx := _soin_recu(x, g2)
				x.pv = mini(x.pv_max, x.pv + gx)
				_bulle(x, "+%d" % gx, C_BUFF, 1.0)
		_ecrire("Communion : %d PV pour chaque allié." % g2)
	# Riposte (Briseur) : rend un coup de mêlée.
	var rip: float = cible.modificateur("riposte")
	if rip > 0.0 and comp.get("portee", "") == "melee" and cible.vivant() and acteur.vivant() and acteur.camp != cible.camp:
		var rr := Regles.prevoir(cible, acteur, {"type": "degats", "nature": "physique", "element": "neutre", "puissance": rip, "portee": "distance"})
		var dr := int(rr.min)
		acteur.pv = maxi(0, acteur.pv - dr)
		_bulle(acteur, "Riposte −%d" % dr, C_DEBUFF, 1.0)
		_ecrire("%s riposte : %d dégâts à %s." % [cible.nom, dr, acteur.nom])
		if not acteur.vivant():
			_moral_chute(acteur)
			if acteur.noeud:
				acteur.noeud.visible = false
	# Dérober (Rôdeur) : un objet ou des Éclats passent dans le sac.
	if comp.get("vol", false) and acteur.camp == "heros" and not Partie.simulation:
		var butins := ["baume", "baume", "remede", "grand_baume", "poussiere_cristal"]
		if rng.randf() < 0.35:
			var ec := 10 + int(cible.niveau) * 3
			Partie.ajouter_argent(ec)
			_bulle(acteur, "+%d Éclats" % ec, C_OR, 1.1)
			_ecrire("%s dérobe %d Éclats à %s." % [acteur.nom, ec, cible.nom])
		else:
			var ob: String = butins[rng.randi() % butins.size()]
			Partie.ajouter_objet(ob, 1)
			_bulle(acteur, "Dérobé", C_OR, 1.1)
			_ecrire("%s dérobe %s à %s." % [acteur.nom, Donnees.entree("objets", "objets", ob).get("nom", ob), cible.nom])
	# Taillade vaillante : un coup qui porte redonne du cœur à toute l'équipe.
	if comp.has("moral_allies"):
		for x in combattants:
			if x.camp == acteur.camp and x.vivant():
				x.gagner_moral(float(comp.moral_allies))
		_ecrire("L'équipe de %s reprend courage (Moral +%d)." % [acteur.nom, int(comp.moral_allies)])
	# Dissipation (Sort, face Bon) : retire le bonus le plus récent de la cible.
	if comp.get("dissipe", 0) and cible.vivant():
		for i in range(cible.effets.size() - 1, -1, -1):
			var e: Dictionary = cible.effets[i]
			if not Combattant.negatif(e) and int(e.get("tours", 0)) < 99 and not e.has("blessure") and e.stat != "fusion":
				cible.effets.remove_at(i)
				_bulle(cible, "Dissipé", C_DEBUFF, 1.0)
				_ecrire("%s perd %s." % [cible.nom, Combattant.texte_effet(e)])
				break
	if comp.has("jauge") and cible.vivant():
		cible.jauge = maxf(0.0, cible.jauge + float(comp.jauge))
		_ecrire("La jauge de %s recule de %d." % [cible.nom, -int(comp.jauge)])
	# Un coup réveille la cible endormie.
	_reveiller(cible)
	# Réactions entre éléments : la trace laissée par un élément, puis le second qui la fait réagir.
	_impregner(acteur, cible, comp, montant)
	# Effets posés par le coup (brûlure, lenteur…) : seulement s'il a porté.
	if cible.vivant():
		for e in comp.get("effets_cible", []):
			cible.ajouter_effet(e, false)
			_bulle(cible, _tag_effet(e), C_DEBUFF if float(e.valeur) < 0.0 or e.stat == "brulure" else C_BUFF, 1.1)
			_ecrire("%s : %s." % [cible.nom, Combattant.texte_effet(e)])


# --- Réactions entre éléments (donnees/elements.json › reactions) ---

func _regles_reactions() -> Dictionary:
	return Donnees.valeur("elements", "reactions", {})


func _reaction_de(a: String, b: String) -> Dictionary:
	var l := [a, b]
	l.sort()
	var r = _regles_reactions().get("+".join(l), {})
	return r if r is Dictionary else {}


## L'élément dont la cible garde la trace (« » si aucune).
func _trace_de(c) -> String:
	for e in c.effets:
		if e.stat == "trace":
			return str(e.get("element", ""))
	return ""


func _effacer_trace(c) -> void:
	c.effets = c.effets.filter(func(e): return e.stat != "trace")


## Un coup d'élément porte : soit il réagit avec la trace d'un autre élément, soit il laisse la sienne.
## Une créature de forme Alliée déclenche seule la réaction de ses deux éléments.
func _impregner(acteur, cible, comp: Dictionary, montant: int) -> void:
	var el := str(comp.get("element", "neutre"))
	if el in ["", "neutre", "heros", "faune"] or not cible.vivant() or acteur.camp == cible.camp:
		return
	var reac := {}
	var trace := _trace_de(cible)
	if trace != "" and trace != el:
		reac = _reaction_de(el, trace)
	if reac.is_empty() and acteur.creature and acteur.elements.size() >= 2 and el in acteur.elements \
			and int(acteur.get_meta("reaction_recharge", 0)) <= 0:
		var autre: String = str(acteur.elements[1] if acteur.elements[0] == el else acteur.elements[0])
		if Creature.type_paire(el, autre) == "alliee":
			reac = _reaction_de(el, autre)
			if not reac.is_empty():
				acteur.set_meta("reaction_recharge", int(_regles_reactions().get("recharge_alliee", 3)))
	if reac.is_empty():
		if el in ["feu", "vent", "foudre", "eau", "flore", "terre"]:
			cible.ajouter_effet({"id": "trace", "stat": "trace", "valeur": 0.0, "tours": int(_regles_reactions().get("duree_trace", 2)),
				"element": el, "nom_element": Elements.nom(el)}, false)
		return
	_effacer_trace(cible)
	_declencher_reaction(reac, acteur, cible, montant)


func _declencher_reaction(reac: Dictionary, acteur, cible, montant: int) -> void:
	var nom := str(reac.get("nom", "Réaction"))
	var coul := Color(1.0, 0.85, 0.45)
	_bulle(cible, nom + " !", coul, 1.5)
	Sons.jouer("critique")
	match str(reac.get("id", "")):
		"brasier":
			var part := int(round(montant * float(reac.get("propagation", 0.5))))
			var touches: PackedStringArray = []
			for x in combattants:
				if x != cible and x.camp == cible.camp and x.vivant() and x.rangee == cible.rangee:
					_blesser_reaction(x, maxi(1, part), coul)
					touches.append(x.nom)
			_ecrire("[color=#%s]Brasier : le feu se propage à la rangée%s.[/color]" % [coul.to_html(false), (" (%s, %d chacun)" % [", ".join(touches), part]) if not touches.is_empty() else ", personne d'autre n'y est"])
		"orage":
			var d := _degats_reaction(acteur, cible, "foudre", float(reac.get("eclair", 0.9)))
			_blesser_reaction(cible, d, coul)
			_ecrire("[color=#%s]Orage : un éclair tombe sur %s, %d dégâts.[/color]" % [coul.to_html(false), cible.nom, d])
		"vapeur":
			for x in combattants:
				if x.vivant():
					x.ajouter_effet({"id": "vapeur", "stat": "precision", "valeur": float(reac.get("precision", -15)), "tours": int(reac.get("tours", 2))}, x == _actif)
			_ecrire("[color=#%s]Vapeur : un brouillard couvre le terrain, Précision %d pour tous pendant %d tours.[/color]" % [coul.to_html(false), int(reac.get("precision", -15)), int(reac.get("tours", 2))])
		"floraison":
			cible.ajouter_effet({"id": "lianes", "stat": "sonne", "valeur": -1.0, "tours": 1}, false)
			_ecrire("[color=#%s]Floraison : des lianes immobilisent %s, qui perd son prochain tour.[/color]" % [coul.to_html(false), cible.nom])
		"electrocution":
			var noms: PackedStringArray = []
			var cibles := [cible]
			for x in combattants:
				if x != cible and x.vivant() and _trace_de(x) == "eau":
					cibles.append(x)
			for x in cibles:
				var d2 := _degats_reaction(acteur, x, "foudre", float(reac.get("puissance", 0.7)))
				if x != cible:
					_effacer_trace(x)
				_blesser_reaction(x, d2, coul)
				noms.append("%s %d" % [x.nom, d2])
			_ecrire("[color=#%s]Électrocution : la décharge court dans l'eau (%s).[/color]" % [coul.to_html(false), ", ".join(noms)])
		"incendie":
			cible.ajouter_effet({"id": "incendie", "stat": "brulure", "valeur": float(reac.get("brulure", 0.03)), "tours": int(reac.get("tours", 4)),
				"croissance": float(reac.get("croissance", 0.02))}, false)
			_ecrire("[color=#%s]Incendie : %s brûle, et le feu grossit à chaque tour.[/color]" % [coul.to_html(false), cible.nom])
	Journal.info("Réaction %s sur %s." % [nom, cible.nom])


## Dégâts d'une réaction : magiques, de l'élément, comparés à la RÉS de la cible (au moins 1, 0 si l'élément la nourrit).
func _degats_reaction(acteur, cible, element: String, puissance: float) -> int:
	var r := Regles.prevoir(acteur, cible, {"type": "degats", "nature": "magique", "element": element, "puissance": puissance, "portee": "distance"})
	if r.nourrit:
		return 0
	return maxi(1, int(r.min))


func _blesser_reaction(x, d: int, coul: Color) -> void:
	if d <= 0 or not x.vivant():
		return
	if Partie.dieu and x.camp == "heros":
		return
	_reveiller(x)
	d = _encaisser(x, d)
	x.pv = maxi(0, x.pv - d)
	_bulle(x, "−%d" % d, coul, 1.0)
	_secouer(x)
	if not x.vivant():
		Sons.jouer("ko")
		_moral_chute(x)
		_ecrire("[color=#%s]%s est vaincu.[/color]" % [C_GRIS.to_html(false), x.nom])
		if x.noeud:
			x.noeud.visible = false


## Floraison sur un allié : un soin d'Eau ou de Flore sur un allié qui porte la trace de l'autre élément.
func _floraison_alliee(acteur, cible, comp: Dictionary) -> void:
	var el := str(comp.get("element", "neutre"))
	var trace := _trace_de(cible)
	if trace == "" or trace == el:
		return
	var reac := _reaction_de(el, trace)
	if str(reac.get("id", "")) != "floraison":
		return
	_effacer_trace(cible)
	cible.ajouter_effet({"id": "floraison", "stat": "regen", "valeur": float(reac.get("regen", 0.06)), "tours": int(reac.get("tours", 3))}, cible == acteur)
	_bulle(cible, "Floraison !", C_BUFF, 1.4)
	_ecrire("[color=#%s]Floraison : %s se couvre de fleurs, %d %% des PV par tour pendant %d tours.[/color]" % [C_BUFF.to_html(false), cible.nom, int(round(float(reac.get("regen", 0.06)) * 100.0)), int(reac.get("tours", 3))])


## Brûlure, poison et régénération : au début du tour du porteur.
## Soin reçu, après les Côtes fêlées et autres « soins reçus » (au moins 1).
func _soin_recu(c, montant: float) -> int:
	return maxi(1, int(round(montant * maxf(0.0, 1.0 + c.modificateur("soins_recus") + float(c.speciaux.get("soins_recus", 0.0))))))


## Serment tenu (Porte-Serment) : une fois par combat, un allié qui devrait tomber reste à 1 PV.
func _serment_tenu(cible) -> bool:
	for x in combattants:
		if x.camp == cible.camp and x.vivant() and float(x.speciaux.get("serment_tenu", 0.0)) > 0.0 and not x.has_meta("serment_pris"):
			x.set_meta("serment_pris", true)
			return true
	return false


## Blessure grave (Règles du Pacte) : tirée dans donnees/blessures.json, chacune avec la même chance.
## La Fortune d'un héros peut relancer le tirage (le nouveau compte, même pire).
func _blessure_grave(cible) -> void:
	var table := Donnees.table("blessures", "blessures")
	if table.is_empty():
		return
	var ids: Array = table.keys()
	var id: String = str(ids[rng.randi() % ids.size()])
	var pct := 100.0 / ids.size()
	if await _proposer_fortune(cible, "%s subit une Blessure grave : %s (%.1f %%)." % [cible.nom, table[id].get("nom", id), pct]):
		id = str(ids[rng.randi() % ids.size()])
	var b: Dictionary = table[id]
	var k := 0
	for e in b.get("effets", []):
		var eff: Dictionary = (e as Dictionary).duplicate()
		eff["id"] = "blessure_%s_%d" % [id, k]
		eff["blessure"] = id
		cible.ajouter_effet(eff, cible == _actif)
		k += 1
	cible.perdre_moral(10.0)
	Sons.jouer("critique")
	_bulle(cible, b.get("nom", id), C_DEBUFF, 1.6)
	_ecrire("[color=#%s]Blessure grave : %s subit %s (%s, %.1f %%).[/color]" % [C_DEBUFF.to_html(false), cible.nom, str(b.get("nom", id)).to_lower(), b.get("desc", ""), pct])
	_maj_interface()
	await _attendre(0.4)


# --- Statuts (Règles du Pacte) : sommeil, paralysie, confusion, silence, aveuglé ---

func _regles_statuts() -> Dictionary:
	return Donnees.valeur("blessures", "statuts", {})


## Sommeil (perd ses tours jusqu'au réveil) ou paralysie (vraie chance de perdre le tour).
func _statut_bloque(c) -> bool:
	if c.modificateur("sommeil") > 0.0:
		_bulle(c, "Endormi", C_DEBUFF, 0.8)
		_ecrire("%s dort et ne joue pas (un coup le réveille)." % c.nom)
		_maj_interface()
		await _attendre(0.6)
		return true
	if c.modificateur("paralysie") > 0.0:
		var chance := float(_regles_statuts().get("paralysie_chance", 50))
		if rng.randf() * 100.0 < chance:
			_bulle(c, "Paralysé", C_DEBUFF, 0.8)
			_ecrire("%s est paralysé et perd son tour (%d %%)." % [c.nom, int(chance)])
			_maj_interface()
			await _attendre(0.6)
			return true
	return false


func _reveiller(c) -> void:
	if c.modificateur("sommeil") > 0.0 and c.vivant():
		c.effets = c.effets.filter(func(e): return e.stat != "sommeil")
		_bulle(c, "Réveillé", C_TEXTE, 1.2)


## Silence : ni sort (magique), ni soin, ni chant ou effet élémentaire. Restent les coups physiques et les actions de base.
func _silence_bloque(c, id: String) -> bool:
	if c.modificateur("silence") <= 0.0 or id in ACTIONS_COMMUNES or id == "attaque":
		return false
	var comp: Dictionary = COMPETENCES.get(id, {})
	if comp.is_empty():
		return false
	if comp.get("type", "") == "degats":
		return comp.get("nature", "physique") == "magique"
	return comp.get("type", "") in ["soin", "effet", "relever"]


## Sonné : le combattant perd ce tour, puis se reprend.
func _sonne(c) -> bool:
	if c.modificateur("sonne") >= 0.0:
		return false
	c.effets = c.effets.filter(func(e): return e.stat != "sonne")
	_bulle(c, "Sonné", C_DEBUFF, 0.8)
	_ecrire("%s est sonné et perd son tour." % c.nom)
	_maj_interface()
	await _attendre(0.6)
	return true


func _effets_debut(c) -> void:
	if int(c.get_meta("reaction_recharge", 0)) > 0:
		c.set_meta("reaction_recharge", int(c.get_meta("reaction_recharge", 0)) - 1)
	for e in c.effets.duplicate():
		if not c.vivant():
			return
		if e.stat == "brulure":
			var d := maxi(1, int(round(c.pv_max * float(e.valeur))))
			if e.has("croissance"):
				e.valeur = float(e.valeur) + float(e.croissance)  # Incendie : le feu grossit
			c.pv = maxi(0, c.pv - d)
			_bulle(c, "−%d" % d, C_DEBUFF, 0.8)
			_ecrire("%s souffre (%s) : %d dégâts." % [c.nom, "saignement" if e.get("saignement", false) else ("poison" if e.id == "poison" else "brûlure"), d])
			if not c.vivant():
				Sons.jouer("ko")
				_moral_chute(c)
				_ecrire("[color=#%s]%s est vaincu.[/color]" % [C_GRIS.to_html(false), c.nom])
				if c.noeud:
					c.noeud.visible = false
		elif e.stat == "banniere":
			c.gagner_moral(float(e.valeur))
		elif e.stat == "regen":
			var g := maxi(1, _soin_recu(c, c.pv_max * float(e.valeur)))
			c.pv = mini(c.pv_max, c.pv + g)
			_bulle(c, "+%d" % g, C_BUFF, 0.8)


# --- Fusion héros + créature (donnees/fusion.json) ---
# La jauge se remplit quand le héros ou sa créature frappe, est frappé ou soigne. Pleine, le héros
# fusionne au début de son tour (sans perdre le tour) : la créature se fond en lui pendant 3 actions.
# Le couple de rôles (Voie principale du héros + rôle de la créature) choisit la fusion.

var _jauge_fusion := {}  # id du héros -> points (0 à max)
var _fusions := {}  # id du héros -> {creature, cle, nom}


func _cfg_fusion() -> Dictionary:
	return Donnees.table("fusion", "jauge")


func _role_norme(r: String) -> String:
	r = r.to_lower().replace("é", "e").replace("â", "a").trim_prefix("creature · ").trim_prefix("créature · ")
	if r.begins_with("deg"):
		return "degats"
	if r.begins_with("soi") or r.begins_with("gue"):
		return "soin"
	if r.begins_with("tan"):
		return "tank"
	if r.begins_with("sou"):
		return "soutien"
	return "degats"


func _role_fusion(c) -> String:
	if c.creature:
		return _role_norme(str(Creature.animal(c.animal).get("role", c.role)))
	return _role_norme(str(Voies.voie(c.voie).get("role", c.role)) if c.voie != "" else str(c.role))


func _heros_de(id_heros: String):
	for x in combattants:
		if str(x.id) == id_heros and not x.creature and x.camp == "heros":
			return x
	return null


func _creature_de(h):
	for x in combattants:
		if x.creature and str(x.maitre) == str(h.id) and x.camp == h.camp and not x.allie:
			return x
	return null


## Héros dont la jauge de fusion compte ce combattant (lui, ou le maître d'une créature) ; "" sinon.
func _proprio_fusion(c) -> String:
	if c == null or c.camp != "heros" or c.allie or c.invocation:
		return ""
	return str(c.maitre) if c.creature else str(c.id)


func _cle_fusion(h, cr) -> String:
	return "%s+%s" % [_role_fusion(h), _role_fusion(cr)]


## Gain de jauge : part (0 à 1) × points de la règle (inflige, subi, soin, par_tour). Rôles différents : +15 %.
func _gagner_fusion(c, part: float, regle: String) -> void:
	var id := _proprio_fusion(c)
	if id == "" or _fusions.has(id) or part <= 0.0:
		return
	var h = _heros_de(id)
	if h == null or not h.vivant():
		return
	var cr = _creature_de(h)
	if cr == null:
		return
	var cfg := _cfg_fusion()
	var mx := float(cfg.get("max", 100))
	var mult := 1.0 + float(h.speciaux.get("jauge_fusion", 0.0))
	# Charme du lien (porté par la créature) : la jauge de fusion monte plus vite.
	if not Partie.creature(str(h.id)).is_empty():
		mult += Creature.bonus_charme(Partie.creature(str(h.id)), "jauge_fusion")
	if _role_fusion(h) != _role_fusion(cr):
		mult += float(Donnees.valeur("fusion", "roles_differents", 0.15))
	var avant := float(_jauge_fusion.get(id, 0.0))
	var apres := minf(mx, avant + part * float(cfg.get(regle, 0.0)) * mult)
	_jauge_fusion[id] = apres
	if avant < mx and apres >= mx:
		_bulle(h, "Fusion prête", C_FUSION, 1.3)
		_ecrire("[color=#%s]La jauge de fusion de %s et %s est pleine.[/color]" % [C_FUSION.to_html(false), h.nom, cr.nom])


func _fusion_possible(c) -> bool:
	if c.creature or c.camp != "heros" or c.allie or c.invocation or _fusions.has(str(c.id)):
		return false
	var cr = _creature_de(c)
	return cr != null and cr.vivant() and float(_jauge_fusion.get(str(c.id), 0.0)) >= float(_cfg_fusion().get("max", 100))


## Ce que donnerait la fusion de ce héros, pour la fiche : {cle, nom, desc, meme}.
func _apercu_fusion(h) -> Dictionary:
	var cr = _creature_de(h)
	if cr == null:
		return {}
	var cle := _cle_fusion(h, cr)
	var f: Dictionary = Donnees.table("fusion", "fusions").get(cle, {})
	return {"cle": cle, "nom": f.get("nom", cle), "desc": f.get("desc", ""), "meme": _role_fusion(h) == _role_fusion(cr), "creature": cr.nom}


func _fusionner(h) -> void:
	var cr = _creature_de(h)
	if cr == null:
		return
	if not Partie.simulation:
		Partie.Plateforme.debloquer_succes("premiere_fusion")
	var cle := _cle_fusion(h, cr)
	var f: Dictionary = Donnees.table("fusion", "fusions").get(cle, {})
	if f.is_empty():
		return
	Sons.jouer_parmi(["fusion", "effet"], 0.0)
	var k := 1.0 + (float(Donnees.valeur("fusion", "meme_role", 0.2)) if _role_fusion(h) == _role_fusion(cr) else 0.0)
	var duree := int(Donnees.valeur("fusion", "duree", 3))
	var nom := str(f.get("nom", cle))
	_jauge_fusion[str(h.id)] = 0.0
	_fusions[str(h.id)] = {"creature": cr, "cle": cle, "nom": nom}
	var echelle := func(e: Dictionary) -> float:
		return float(e.valeur) if e.stat in ["provoque", "invulnerable"] else float(e.valeur) * k
	# Le héros : effets de la fusion pendant ses « duree » actions (celle-ci comprise).
	h.ajouter_effet({"id": "fusion", "stat": "fusion", "valeur": 1.0, "tours": duree, "nom": nom}, false)
	for e0 in f.get("effets", []):
		var e: Dictionary = e0
		h.ajouter_effet({"id": "fusion_" + str(e.stat), "stat": e.stat, "valeur": echelle.call(e), "tours": int(e.get("tours", duree))}, false)
	# Toute l'équipe.
	var allies := combattants.filter(func(x): return x.camp == h.camp and x.vivant() and x != cr)
	for x in allies:
		for e0 in f.get("allies", []):
			var e: Dictionary = e0
			x.ajouter_effet({"id": "fusion_al_" + str(e.stat), "stat": e.stat, "valeur": echelle.call(e), "tours": int(e.get("tours", duree))}, x == h)
		if f.has("bouclier_allies_pct"):
			var pts: float = round(x.pv_max * float(f.bouclier_allies_pct) * k / 100.0)
			x.ajouter_effet({"id": "bouclier", "stat": "bouclier", "valeur": pts, "tours": duree}, x == h)
			_bulle(x, "Bouclier %d" % int(pts), C_ALLIE, 1.0)
		if f.has("moral_allies"):
			x.gagner_moral(float(f.moral_allies) * k)
		if f.get("purge_allies", false):
			x.effets = x.effets.filter(func(e): return not Combattant.negatif(e) or e.has("blessure"))
		if f.get("doubler_buffs", false):
			for e in x.effets:
				if not Combattant.negatif(e) and int(e.get("tours", 0)) < 99 and not str(e.get("id", "")).begins_with("fusion"):
					e.tours = int(e.tours) * 2
		if f.has("jauge_allies") and x != h:
			x.jauge += float(f.jauge_allies) * k
	# La créature se fond dans le héros : elle quitte le terrain le temps de la fusion.
	cr.enfui = true
	Sons.jouer("fortune")
	_bulle(h, "Fusion : %s" % nom, C_FUSION, 1.6)
	_ecrire("[color=#%s][b]%s et %s fusionnent : %s ![/b][/color] %s%s" % [C_FUSION.to_html(false), h.nom, cr.nom, nom, f.get("desc", ""),
		" (même rôle : +%d %%)" % int(round((k - 1.0) * 100)) if k > 1.0 else ""])
	if cr.noeud and h.noeud:
		var t := create_tween()
		t.tween_property(cr.noeud, "position", h.noeud.position + Vector3(0, 0.6, 0), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(cr.noeud, "scale", Vector3(0.15, 0.15, 0.15), 0.45)
		t.tween_callback(func(): cr.noeud.visible = false)
		cr.set_meta("pos_avant_fusion", cr.noeud.position)
		if not Partie.simulation:
			EvolutionVisuel.fusion(h.noeud, cr.elements if cr.element_principal() != "neutre" else h.elements, _alignement_de(cr))
	_maj_interface()


## Fin d'une fusion (durée écoulée, héros vaincu, fin du combat) : la créature revient à sa place.
func _fin_fusion(id_heros: String) -> void:
	var fu: Dictionary = _fusions.get(id_heros, {})
	if fu.is_empty():
		return
	_fusions.erase(id_heros)
	var cr = fu.creature
	cr.enfui = false
	cr.jauge = 0.0
	var h = _heros_de(id_heros)
	if h:
		h.effets = h.effets.filter(func(e): return not str(e.get("id", "")).begins_with("fusion_") and e.stat != "fusion")
		if h.noeud and not Partie.simulation:
			EvolutionVisuel.fin_fusion(h.noeud)
	if cr.noeud:
		cr.noeud.visible = true
		var t := create_tween()
		t.tween_property(cr.noeud, "position", cr.get_meta("pos_avant_fusion", cr.noeud.position), 0.4)
		t.parallel().tween_property(cr.noeud, "scale", Vector3.ONE, 0.4)
	if not _fini:
		_ecrire("[color=#%s]La fusion %s se défait : %s reprend sa place.[/color]" % [C_FUSION.to_html(false), fu.nom, cr.nom])


## Après chaque tour : une fusion finie (plus d'effet « fusion ») ou dont le héros est tombé se défait.
func _verifier_fusions() -> void:
	for id in _fusions.keys():
		var h = _heros_de(str(id))
		if h == null or not h.vivant() or h.modificateur("fusion") <= 0.0:
			_fin_fusion(str(id))


## Citadelle : un allié fusionné encaisse une part des dégâts visant un autre allié. Renvoie ce qui reste à la cible.
func _encaisser(cible, montant: int) -> int:
	# Lien vital (Sentinelle) : le lanceur prend une part des dégâts de l'allié lié.
	for e in cible.effets:
		if e.stat == "lien":
			for x in combattants:
				if str(x.id) == str(e.get("par", "")) and x != cible and x.vivant():
					var pris_l := int(round(montant * clampf(float(e.valeur), 0.0, 1.0)))
					x.pv = maxi(1, x.pv - pris_l)
					_bulle(x, "Lien −%d" % pris_l, C_ALLIE, 1.1)
					_ecrire("%s prend %d dégâts à la place de %s (Lien vital)." % [x.nom, pris_l, cible.nom])
					return montant - pris_l
	for x in combattants:
		if x == cible or x.camp != cible.camp or not x.vivant():
			continue
		var part: float = x.modificateur("encaisse")
		# Couverture (passif du Rempart) : seulement pour un allié sous 30 % de ses PV.
		if part <= 0.0 and float(cible.pv) < cible.pv_max * 0.3:
			part = float(x.speciaux.get("couverture", 0.0))
		if part > 0.0:
			var pris := int(round(montant * clampf(part, 0.0, 1.0)))
			if pris > 0:
				x.pv = maxi(1, x.pv - pris)
				_bulle(x, "Citadelle −%d" % pris, C_FUSION, 1.1)
				_ecrire("%s encaisse %d dégâts à la place de %s." % [x.nom, pris, cible.nom])
				return montant - pris
	return montant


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
	Partie.reposer()
	_maj_interface()
	return "Équipe soignée."


# --- Menus ---

## Catégories du menu de combat, dans l'ordre (comme les commandes d'un FF : on choisit le genre, puis l'action).
const CATEGORIES := ["Attaques", "Sorts", "Soins", "Soutien", "Entraves", "Défense"]
const SENS_CATEGORIES := {
	"Attaques": "Coups physiques : ATQ contre la DÉF de la cible. La mêlée ne vise que la rangée avant tant qu'elle tient.",
	"Sorts": "Sorts : MAG contre la RÉS de la cible. Portée à distance.",
	"Soins": "Soins et relevés : rendent des PV (MAG), relèvent un allié à terre.",
	"Soutien": "Bonus pour soi ou les alliés : stats, jauge, moral, boucliers.",
	"Entraves": "Malus et statuts sur l'ennemi : stats, jauge, sommeil, paralysie, confusion, silence, aveuglement.",
	"Défense": "Se protéger : se défendre, lever sa Garde, provoquer, passer son tour.",
}
## Catégorie ouverte dans le menu (« » : la liste des catégories).
var _cat_menu := ""


## Genre d'une action, pour ranger le menu.
func _categorie(comp: Dictionary, id: String) -> String:
	if id in ACTIONS_COMMUNES:
		return "Défense"
	match str(comp.get("type", "")):
		"degats":
			return "Sorts" if comp.get("nature", "physique") == "magique" else "Attaques"
		"soin", "relever":
			return "Soins"
		"capture":
			return ""
		"effet":
			if comp.get("cible", "") == "ennemi":
				return "Entraves"
			for e in comp.get("effets", []):
				if str(e.get("stat", "")) in ["parade", "provoque", "protege", "defense", "resistance", "esquive", "bouclier", "renvoi", "egide"] \
						and comp.get("cible", "") == "soi":
					return "Défense"
			return "Soutien"
	return "Soutien"


func _menu_competences(c) -> void:
	_vider_menu()
	var par_cat := {}
	var apprivoiser: Array = []
	for id in c.competences + ACTIONS_COMMUNES:
		if not COMPETENCES.has(id) or (id in ACTIONS_COMMUNES and id in par_cat.get("Défense", [])):
			continue
		var cat := _categorie(_comp_de(c, id), id)
		if cat == "":
			apprivoiser.append(id)
			continue
		if not par_cat.has(cat):
			par_cat[cat] = []
		if not id in par_cat[cat]:
			par_cat[cat].append(id)
	if _cat_menu != "" and par_cat.has(_cat_menu):
		_menu_categorie(c, _cat_menu, par_cat[_cat_menu])
		return
	_cat_menu = ""
	_titre_menu.text = "%s — que faire ?" % c.nom
	for cat in CATEGORIES:
		if not par_cat.has(cat):
			continue
		var liste: Array = par_cat[cat]
		var nom_cat: String = cat
		var bloques := liste.filter(func(x): return _silence_bloque(c, x)).size()
		var droite := "%d" % liste.size() + (" · %d muette%s" % [bloques, "s" if bloques > 1 else ""] if bloques > 0 else "")
		var b := _bouton(cat, C_TEXTE, func():
			_cat_menu = nom_cat
			_menu_competences(c), droite)
		b.focus_entered.connect(func():
			_anneau_cible.visible = false
			_apercu_panneau.visible = false
			_maj_cible(null)
			var noms: PackedStringArray = []
			for x in liste:
				noms.append(str(_comp_de(c, x).get("nom", x)))
			_montrer_fiche("[b]%s[/b]\n%s\n\n%s\n\n%s" % [nom_cat, SENS_CATEGORIES.get(nom_cat, ""), " · ".join(noms), _fiche_combattant(c)]))
	for id in apprivoiser:
		var comp_a: Dictionary = _comp_de(c, id)
		var ida: String = id
		var ba := _bouton_competence(comp_a, func(): _menu_cibles(c, ida), "", ida)
		ba.focus_entered.connect(func():
			_anneau_cible.visible = false
			_apercu_competence(c, comp_a)
			_maj_cible(null)
			_montrer_fiche(_fiche_competence(c, comp_a) + "\n\n" + _fiche_combattant(c)))
	_c_au_menu = c
	# Fusion : jauge pleine, la créature debout. Ne prend pas le tour.
	if _fusion_possible(c):
		var ap := _apercu_fusion(c)
		var bf := _bouton("Fusion · %s" % ap.nom, C_FUSION, func():
			_fusionner(c)
			_menu_competences(c), "ne prend pas le tour")
		bf.focus_entered.connect(func():
			_anneau_cible.visible = false
			_apercu_panneau.visible = false
			_montrer_fiche("[b][color=#%s]Fusion · %s[/color][/b]\n%s et %s ne font plus qu'un pendant %d actions du héros (celle-ci comprise). La créature quitte le terrain le temps de la fusion.\n%s\n%s" % [
				C_FUSION.to_html(false), ap.nom, c.nom, ap.creature, int(Donnees.valeur("fusion", "duree", 3)), ap.desc,
				"Même rôle que la créature : fusion +%d %%." % int(round(float(Donnees.valeur("fusion", "meme_role", 0.2)) * 100)) if ap.meme else "Rôles différents : la jauge s'est remplie 15 % plus vite."]))
	# Combat de boss : un gardien Libéré répond à l'appel, une fois par combat.
	if not c.creature:
		for g in gardiens_appelables():
			var gid: String = g
			var fiche := Donnees.entree("gardiens", "gardiens", gid)
			var bg := _bouton("Appeler %s" % fiche.get("nom", gid), Elements.couleur(str(fiche.get("element", "neutre"))),
				func(): _action_validee.emit({"acteur": combattants.find(c), "competence": "appel_" + gid, "cible": combattants.find(c)}),
				"gardien", str(fiche.get("element", "")))
			bg.focus_entered.connect(func():
				_anneau_cible.visible = false
				_apercu_panneau.visible = false
				_montrer_fiche("[b]Appeler %s[/b] · gardien Libéré, une fois par combat de boss. Prend le tour.\n%s" % [fiche.get("nom", gid), fiche.get("appel", {}).get("texte", "")]))
	# Relais : la créature d'un héros laisse sa place à une créature portée (prend le tour).
	if c.creature and c.camp == "heros" and not c.allie and not Partie.portees.is_empty() and not Partie.simulation:
		var rb := _bouton("Relais", C_TEXTE, func(): _menu_relais(c), "%d portée%s" % [Partie.portees.size(), "s" if Partie.portees.size() > 1 else ""])
		rb.focus_entered.connect(func():
			_anneau_cible.visible = false
			_apercu_panneau.visible = false
			_montrer_fiche("[b]Relais[/b]\nUne créature portée prend la place de %s, qui retourne avec les portées. Prend le tour." % c.nom))
	if not c.creature and not _objets_combat(c).is_empty():
		var sac := _bouton("Objets", C_TEXTE, func(): _menu_objets(c))
		sac.focus_entered.connect(func():
			_anneau_cible.visible = false
			_apercu_panneau.visible = false
			_montrer_fiche("[b]Objets[/b]\nUtiliser un objet du sac sur un allié. Prend le tour."))
	var ins := _bouton("Inspecter les combattants", C_GRIS, func(): _menu_inspecter(c))
	ins.focus_entered.connect(func():
		_anneau_cible.visible = false
		_apercu_panneau.visible = false
		_montrer_fiche("[b]Inspecter[/b]\nVoir toutes les stats de chaque combattant, effets compris."))
	_focus_premier()


## Les actions d'une catégorie, chacune avec sa prévision complète au survol.
func _menu_categorie(c, cat: String, liste: Array) -> void:
	_titre_menu.text = "%s — %s" % [c.nom, cat.to_lower()]
	for id in liste:
		var comp: Dictionary = _comp_de(c, id)
		var idc: String = id
		var touche := ""
		if id in ACTIONS_COMMUNES:
			touche = Controles.touche("se_defendre" if id == "defendre" else "passer")
		var b := _bouton_competence(comp, func(): _menu_cibles(c, idc), touche, idc)
		if _silence_bloque(c, id):
			b.disabled = true
			b.tooltip_text = "Silence : pas de sort, de soin ni de chant."
		b.focus_entered.connect(func():
			_anneau_cible.visible = false
			_apercu_competence(c, comp)
			_maj_cible(c if comp.get("cible", "") == "soi" else null)
			_montrer_fiche(_fiche_competence(c, comp) + "\n\n" + _fiche_combattant(c)))
		# Équilibre (héros neutre) : une fois par combat, la face Bon ou Chaos de cette compétence.
		for fid in _faces_equilibre(c, id):
			var fcomp: Dictionary = _comp_de(c, fid)
			var fidc: String = fid
			var bf := _bouton_competence(fcomp, func(): _menu_cibles(c, fidc), "⇄ " + ("Bon" if Alignement.face_de(fid) == "bon" else "Chaos"), fidc)
			bf.focus_entered.connect(func():
				_apercu_competence(c, fcomp)
				_montrer_fiche(_fiche_competence(c, fcomp) + "\n\n[color=#%s]Équilibre : utilisable une fois par combat.[/color]" % C_OR.to_html(false)))
	_c_au_menu = c
	_retour = func():
		_cat_menu = ""
		_menu_competences(c)
	_bouton("← Retour", C_GRIS, func():
		_cat_menu = ""
		_menu_competences(c))
	_focus_premier()


func _menu_cibles(c, id: String) -> void:
	var comp: Dictionary = _comp_de(c, id)
	if comp.cible == "soi":
		soumettre_action(_action(c, id, c))
		return
	_vider_menu()
	_titre_menu.text = "%s — sur qui ?" % comp.nom
	var camp := "heros" if comp.cible in ["allie", "allie_ko"] else "ennemis"
	for cible in _cibles_valides(c, comp, camp):
		var r := Regles.prevoir(c, cible, comp)
		var resume := ""
		var col := C_TEXTE
		match comp.type:
			"degats":
				if r.nourrit:
					resume = "+%d PV" % r.min
					col = C_BUFF
				else:
					resume = "%d–%d · %d %%" % [r.min, r.max, int(r.touche)]
					if r.mult > 1.0:
						col = Elements.couleur(comp.element).lightened(0.3)
					elif r.mult < 1.0:
						col = C_GRIS
			"soin":
				resume = "+%d PV" % r.min
				col = C_BUFF
			"relever":
				resume = "ranimer · %d %% PV" % int(comp.get("pv_pct", 30))
				col = C_BUFF
			"capture":
				# Un bouton par sceau possédé (et à mains nues), chacun avec sa vraie chance.
				for sc in _sceaux_possedes():
					var comp_s := comp.duplicate()
					comp_s.sceau = sc
					var rs := Regles.prevoir(c, cible, comp_s)
					var nom_s := "à mains nues" if sc == "" else "%s ×%d" % [Donnees.entree("objets", "objets", sc).get("nom", sc), int(Partie.inventaire.get(sc, 0))]
					var sc_c: String = sc
					var bs := _bouton("%s · %s" % [cible.nom, nom_s], C_BUFF if rs.touche >= 50.0 else C_TEXTE, func():
						var act := _action(c, id, cible)
						if sc_c != "":
							act["sceau"] = sc_c
						soumettre_action(act), "%d %%" % int(round(rs.touche)))
					var cible_s = cible
					bs.focus_entered.connect(func():
						_placer_anneau(_anneau_cible, cible_s)
						_maj_cible(cible_s)
						_apercu_cible(c, cible_s, comp_s, rs)
						_montrer_fiche(Regles.detail(c, cible_s, comp_s, rs) + "\n\n" + _fiche_combattant(cible_s)))
				continue
		var b := _bouton(cible.nom, col, func(): soumettre_action(_action(c, id, cible)), resume)
		b.focus_entered.connect(func():
			_placer_anneau(_anneau_cible, cible)
			_maj_cible(cible)
			_apercu_cible(c, cible, comp, r)
			_montrer_fiche(Regles.detail(c, cible, comp, r) + "\n\n" + _fiche_combattant(cible)))
	_retour = func(): _menu_competences(c)
	var retour := _bouton("← Retour", C_GRIS, func(): _menu_competences(c))
	retour.focus_entered.connect(func(): _anneau_cible.visible = false)
	_focus_premier()


## Sceaux de Pacte dans le sac (et "" pour à mains nues).
func _sceaux_possedes() -> Array:
	var l: Array = [""]
	var table := Donnees.table("objets", "objets")
	for id in Partie.inventaire:
		if table.get(id, {}).has("sceau") and int(Partie.inventaire[id]) > 0:
			l.append(str(id))
	return l


func _menu_inspecter(c) -> void:
	_vider_menu()
	_titre_menu.text = "Inspecter"
	for x in combattants:
		if not x.vivant():
			continue
		var b := _bouton(x.nom, C_ALLIE if x.camp == "heros" else C_ENNEMI, func(): pass)
		b.focus_entered.connect(func():
			_placer_anneau(_anneau_cible, x)
			_maj_cible(x)
			_montrer_fiche(_fiche_combattant(x), true))
	_retour = func(): _menu_competences(c)
	var retour := _bouton("← Retour", C_GRIS, func(): _menu_competences(c))
	retour.focus_entered.connect(func(): _anneau_cible.visible = false)
	_focus_premier()


## Ligne de la liste d'actions : symbole (facultatif), texte coloré, valeur à droite (coût, raccourci…).
func _bouton(texte: String, couleur: Color, action: Callable, droite := "", element := "", peinte: Texture2D = null) -> Button:
	var b := Button.new()
	b.custom_minimum_size.y = 30
	b.focus_mode = Control.FOCUS_ALL
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 10
	h.offset_right = -10
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	if peinte:
		# Icône peinte de la compétence (assets/ui/competences), dans un filet de la couleur de l'élément.
		var cadre := PanelContainer.new()
		cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cadre.add_theme_stylebox_override("panel", Charte.cadre(Color(couleur, 0.8), Charte.couleur("nuit"), 1, 0))
		var ip := TextureRect.new()
		ip.texture = peinte
		ip.custom_minimum_size = Vector2(22, 22)
		ip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ip.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cadre.add_child(ip)
		h.add_child(cadre)
	elif element != "":
		var ic := TextureRect.new()
		ic.texture = Icones.element(element, 18, couleur)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(ic)
	var l := _label(texte, 16, couleur)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	h.add_child(l)
	if droite != "":
		var d := _label(droite, 14, C_GRIS, "chiffres")
		d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(d)
	# Le texte du bouton reste lisible (tests, lecteurs d'écran), mais invisible : les labels le dessinent.
	b.text = texte
	b.clip_text = true
	for etat in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(etat, Color(0, 0, 0, 0))
	b.pressed.connect(func(): Sons.jouer("ui_valider", 0.0))
	b.pressed.connect(action)
	b.focus_entered.connect(func(): Sons.jouer("ui_deplacer", 0.0))
	# La souris donne aussi le focus : la prévision suit le survol comme au clavier.
	b.mouse_entered.connect(func(): b.grab_focus())
	b.focus_entered.connect(func(): l.add_theme_color_override("font_color", couleur.lightened(0.2)))
	b.focus_exited.connect(func(): l.add_theme_color_override("font_color", couleur))
	_menu.add_child(b)
	return b


## Ligne de compétence : symbole et nom à la couleur de son élément, liseré de la même couleur au focus.
func _bouton_competence(comp: Dictionary, action: Callable, droite := "", id := "") -> Button:
	var coul := _couleur_comp(comp)
	var e: String = comp.get("element", "neutre")
	var b := _bouton(comp.nom, coul.lightened(0.1) if e != "neutre" else C_TEXTE, action, droite, e, Icones.competence(id) if id != "" else null)
	var on := StyleBoxFlat.new()
	on.bg_color = Color(coul, 0.22)
	on.border_width_left = 3
	on.border_color = coul
	for etat in ["focus", "hover", "pressed"]:
		b.add_theme_stylebox_override(etat, on)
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


## Vitesse ×2 et combat automatique (gardés dans les options).
var _auto := false
## Besace : objets déjà utilisés ce combat, par héros et par objet (« héros|objet » → nombre).
var _besace_utilises := {}


## Vitesse du combat : ×1, ×2 ou ×4 (option « combat_vitesse » ; l'ancienne « combat_x2 » vaut ×2).
func _vitesse() -> int:
	# « combat_x2 » reste maître (case du menu Options) : décochée, ×1 ; cochée, ×2 ou ×4.
	if not bool(Options.valeur("combat_x2", false)):
		return 1
	return 4 if int(Options.valeur("combat_vitesse", 2)) == 4 else 2


func _basculer_vitesse() -> void:
	var v: int = {1: 2, 2: 4, 4: 1}.get(_vitesse(), 1)
	Options.changer("combat_vitesse", v)
	Options.changer("combat_x2", v >= 2)
	Engine.time_scale = float(v)
	_ecrire("[color=#%s]Vitesse du combat : ×%d.[/color]" % [C_GRIS.to_html(false), v])
	_maj_aide()


## Combat automatique sans issue (l'ennemi regagne tout ce qu'on lui prend, on se soigne en boucle) :
## après AUTO_TOURS_SANS_PROGRES tours sans que les PV ennemis descendent sous leur plus bas,
## l'automatique rend la main au joueur. Confort seulement : rien ne change dans le combat.
const AUTO_TOURS_SANS_PROGRES := 12
var _auto_pv_min := INF
var _auto_sans_progres := 0


func _suivre_progres_auto() -> void:
	var pv := 0.0
	for x in combattants:
		if x.camp != "heros" and x.vivant():
			pv += float(x.pv)
	if pv < _auto_pv_min - 0.5:
		_auto_pv_min = pv
		_auto_sans_progres = 0
		return
	_auto_sans_progres += 1
	if _auto_sans_progres >= AUTO_TOURS_SANS_PROGRES:
		_auto = false
		_auto_sans_progres = 0
		_auto_pv_min = INF
		_ecrire("[color=#%s]Combat automatique arrêté : l'ennemi n'a rien perdu depuis %d tours. À toi de jouer.[/color]" % [C_GRIS.to_html(false), AUTO_TOURS_SANS_PROGRES])
		_maj_aide()


func _basculer_auto() -> void:
	_auto = not _auto
	_auto_sans_progres = 0
	_auto_pv_min = INF
	Options.changer("combat_auto", _auto)
	_ecrire("[color=#%s]Combat automatique : %s.[/color]" % [C_GRIS.to_html(false), "oui" if _auto else "non"])
	_maj_aide()
	# Si un héros attend une décision, il joue tout de suite.
	if _auto and _c_au_menu != null:
		var c = _c_au_menu
		soumettre_action(_action_auto(c))


## La meilleure action prévue : soigner un allié sous 50 % s'il le peut, sinon les dégâts moyens les plus hauts
## (chance de toucher comprise), sinon un effet. Mêmes règles que le joueur : rien n'est triché.
func _action_auto(c) -> Dictionary:
	var meilleur := {}
	var score_max := -1.0
	for id in c.competences:
		if not COMPETENCES.has(id) or _silence_bloque(c, id) or id == "passer":
			continue
		var comp: Dictionary = _comp_de(c, str(id))
		if comp.get("type", "") in ["capture", "relever"]:
			continue
		var camp: String = c.camp if comp.cible in ["allie", "allie_ko"] else ("ennemis" if c.camp == "heros" else "heros")
		var cibles := [c] if comp.cible == "soi" else _cibles_valides(c, comp, camp)
		for x in cibles:
			var score := 0.0
			match str(comp.type):
				"degats":
					var r := Regles.prevoir(c, x, comp)
					if r.nourrit:
						continue
					score = float(r.get("moyenne", r.min)) * float(r.touche) / 100.0 * (float(cibles.size()) if comp.get("zone", false) else 1.0)
				"soin":
					if float(x.pv) < x.pv_max * 0.5:
						score = float(Regles.prevoir(c, x, comp).min) * 2.0
				"effet":
					score = 1.0
				_:
					score = 0.5 if id == "defendre" else 0.0
			if score > score_max:
				score_max = score
				meilleur = _action(c, str(id), x)
	if meilleur.is_empty():
		meilleur = _action(c, "defendre" if "defendre" in c.competences else "passer", c)
	return meilleur


func _unhandled_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and not _fini:
		if InputMap.has_action("vitesse_combat") and event.is_action_pressed("vitesse_combat"):
			get_viewport().set_input_as_handled()
			_basculer_vitesse()
			return
		if InputMap.has_action("combat_auto") and event.is_action_pressed("combat_auto"):
			get_viewport().set_input_as_handled()
			_basculer_auto()
			return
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
	if InputMap.has_action("carte") and event.is_action_pressed("carte") and not _fini:
		get_viewport().set_input_as_handled()
		_details = not _details
		_fiche_panneau.visible = _details
		return
	var annuler: bool = event.is_action_pressed("ui_cancel") or (
		event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)
	if annuler and _retour.is_valid():
		get_viewport().set_input_as_handled()
		Sons.jouer("ui_retour", 0.0)
		_retour.call()


func _vider_menu() -> void:
	if _apercu_panneau:
		_apercu_panneau.visible = false
	_retour = Callable()
	_c_au_menu = null
	_titre_menu.text = ""
	for enfant in _menu.get_children():
		_menu.remove_child(enfant)
		enfant.queue_free()


# --- Fiches (stats complètes) ---

## Texte du calcul complet. Pendant un tour, il ne s'affiche que si le joueur l'ouvre (touche « carte ») ;
## « forcer » l'affiche toujours (inspection, fin de combat).
func _montrer_fiche(texte: String, forcer := false) -> void:
	_fiche.text = texte
	_fiche_panneau.visible = _details or forcer or _fini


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
	if not c.traits.is_empty() or c.variante != "":
		t += "[color=#%s]%s[/color]\n" % [C_OR.to_html(false), Creature.description_traits({"traits": c.traits, "variante": c.variante})]
	if _proprio_fortune(c) != "":
		t += "Fortune : %d relance%s pour ce combat (partagée avec %s)\n" % [int(fortune.get(_proprio_fortune(c), 0)),
			"" if int(fortune.get(_proprio_fortune(c), 0)) <= 1 else "s", "sa créature" if not c.creature else _proprio_fortune(c).capitalize()]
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
			var col := Alterations.couleur(e).to_html(false)
			t += "\n%s[color=#%s]%s[/color]" % [Alterations.bb(e, 16), col, Combattant.texte_effet(e)]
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
	# L'arène reprend l'étage où le combat commence : sa voûte de cristal, sa brume, sa lumière
	# et la couleur du sol du tronçon (au lieu d'un fond violet uni).
	var id_etage := Etages.etage_de_scene(Partie.combat_retour_zone)
	var amb: Dictionary = Etages.etage(id_etage).get("ambiance", {}) if id_etage != "" else {}
	var couleur_sol := Color(0.40, 0.37, 0.31)
	if id_etage != "":
		var tr := Etages.troncon_a(id_etage, Partie.combat_retour_position)
		if tr.is_empty() and not Etages.troncons(id_etage).is_empty():
			tr = Etages.troncons(id_etage)[0]
		if not tr.is_empty():
			couleur_sol = tr.sol
	var env := Environment.new()
	if id_etage != "":
		var sky := Sky.new()
		sky.sky_material = load("res://scripts/monde/ciel.gd").materiau(amb, id_etage)
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 0.7
		env.ambient_light_energy = 0.6
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.16, 0.14, 0.19)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.5, 0.48, 0.58)
		env.ambient_light_energy = 0.7
	# Même image qu'en exploration (P-37) ; la brume reste un peu plus dense pour fondre le bord du sol.
	var Rendu = load("res://scripts/monde/rendu.gd")
	Rendu.regler(env, amb)
	if id_etage == "":
		env.ambient_light_energy = 0.7
	env.fog_light_color = Color(str(amb.get("brume", "#3a3542")))
	env.fog_density = maxf(float(amb.get("brume_densite", 0.006)) * 1.6, 0.008)
	env.fog_height_density = 0.0
	env.fog_sky_affect = 0.3
	Options.regler_environnement(env)
	var monde := WorldEnvironment.new()
	monde.environment = env
	add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-55.0, 25.0, 0.0)
	Rendu.regler_soleil(soleil, amb)
	add_child(soleil)
	# Le sol de la zone tout autour, puis l'aire du combat, un peu plus claire et tassée.
	var autour := MeshInstance3D.new()
	var grand := PlaneMesh.new()
	grand.size = Vector2(90.0, 90.0)
	grand.material = _materiau_sans_contour(couleur_sol.darkened(0.12))
	autour.mesh = grand
	autour.position.y = -0.12
	add_child(autour)
	var sol := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = 9.0
	disque.bottom_radius = 9.3
	disque.height = 0.2
	disque.radial_segments = 48
	disque.material = _materiau(couleur_sol.lerp(Color(0.55, 0.48, 0.38), 0.45))
	sol.mesh = disque
	sol.position.y = -0.1
	add_child(sol)
	# Cercle de rochers et de cristaux : en attente du tri du catalogue de décors gratuits
	# (voir _bordure_arene, à brancher ou remplacer ensuite).
	if Partie.drapeaux.get("arene_bordure_essai", false):
		_bordure_arene(couleur_sol, id_etage)
	var cam := Camera3D.new()
	cam.position = Vector3(1.0, 9.0, 15.0)
	cam.fov = 42.0
	add_child(cam)
	cam.look_at(Vector3(1.0, 0.3, 0.0))
	cam.make_current()
	_camera = cam
	_anneau_actif = _creer_anneau(C_OR)
	_anneau_cible = _creer_anneau(C_ENNEMI)


func _materiau_sans_contour(couleur: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_TOON
	mat.set_shader_parameter("couleur", couleur)
	return mat


## Un cercle de rochers et d'éclats de cristal autour de l'aire : le combat a lieu « quelque part »
## dans l'étage. Toujours la même disposition pour un même étage (graine fixe).
func _bordure_arene(couleur_sol: Color, id_etage: String) -> void:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash(id_etage + "arene")
	var roche := _materiau(couleur_sol.lerp(Color(0.52, 0.50, 0.48), 0.7))
	var cristal := StandardMaterial3D.new()
	cristal.albedo_color = Color(0.62, 0.89, 0.88, 0.85)
	cristal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cristal.emission_enabled = true
	cristal.emission = Color(0.62, 0.89, 0.88)
	cristal.emission_energy_multiplier = 0.6
	var n := 26
	for i in n:
		var a := TAU * i / n + hasard.randf_range(-0.08, 0.08)
		var r := hasard.randf_range(12.5, 19.0)
		var pos := Vector3(cos(a) * r, 0.0, sin(a) * r)
		# Devant la caméra (côté +Z), seulement des pierres basses : rien ne cache le combat.
		var devant := pos.z > 6.0
		var m := MeshInstance3D.new()
		if not devant and hasard.randf() < 0.25:
			var pr := PrismMesh.new()
			var h := hasard.randf_range(1.4, 3.2)
			pr.size = Vector3(0.6, h, 0.6)
			pr.material = cristal
			m.mesh = pr
			m.position = pos + Vector3(0.0, h * 0.45, 0.0)
			m.rotation = Vector3(hasard.randf_range(-0.25, 0.25), hasard.randf() * TAU, hasard.randf_range(-0.25, 0.25))
		else:
			var s := SphereMesh.new()
			var t := hasard.randf_range(0.5, 0.9) if devant else hasard.randf_range(0.7, 1.8)
			s.radius = t
			s.height = t * hasard.randf_range(1.0, 1.5)
			s.radial_segments = 8
			s.rings = 4
			s.material = roche
			m.mesh = s
			m.position = pos + Vector3(0.0, t * 0.25, 0.0)
			m.rotation.y = hasard.randf() * TAU
			m.scale = Vector3(1.0, hasard.randf_range(0.6, 0.9), hasard.randf_range(0.8, 1.2))
		add_child(m)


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
	# Équilibrage façon JDR : budget de menace selon le nombre de héros (voir rencontres.gd).
	# Une paire héros + créature = un personnage de JDR ; un héros seul compte pour une demi-paire.
	# Les alliés invités ne comptent pas : ils sont la récompense des choix d'avant.
	var nb_heros := camp_heros.size() / 2.0
	for d in _fiches(Partie.allies_du_combat(groupe)):
		d.allie = true
		camp_heros.append(d)
	_placer_camp(camp_heros, "heros", 1.0)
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
	_generer_miniatures()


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
	if e is Dictionary and e.has("niveau"):
		return int(e.niveau)
	var id = e.id if e is Dictionary else e
	return int(Donnees.entree("combattants", "combattants", str(id)).get("niveau", 1))


## Ennemis du groupe pour nb_heros héros : on remplit le budget de menace, en affaiblissant
## ou en renforçant (élite) certains ennemis. Le détail va dans le journal du jeu.
func _composer_ennemis(groupe: Dictionary, nb_heros: float) -> Array:
	var niv_eq := _niveau_equipe()
	var entrees: Array = groupe.get("ennemis", []).map(func(e): return {"entree": e, "niveau": _niveau_entree(e)})
	var par_rang := maxi(1, int(Rencontres.regles().get("niveaux_par_rang", 3)))
	# Fosse sans fond : à chaque manche, des combattants plus hauts et une menace qui monte.
	var menace := str(groupe.get("menace", "moderee"))
	var manche := int(Partie.drapeaux.get("fosse_sf_manche", 0)) + 1
	if groupe.get("fosse_sans_fond", false):
		menace = "severe" if manche <= 3 else "extreme"
		entrees = entrees.map(func(x): return {"entree": x.entree, "niveau": maxi(int(x.niveau), niv_eq) + (manche - 1)})
	var compo := Rencontres.composer(entrees, menace, nb_heros, niv_eq, int(groupe.get("max", 0)))
	# Tour réveillée (après la fin) : les ennemis ordinaires reviennent deux rangs au-dessus de l'équipe.
	var reveil: bool = Rencontres.reveil_actif() and not groupe.get("boss", false)
	var rangs_reveil := int(Rencontres.regles().get("reveil", {}).get("rangs", 2))
	var liste: Array = []
	for ch in compo.ennemis:
		var e = ch.entree
		var aj: int = ch.ajustement
		# Faune de la carte : son niveau est affiché au-dessus d'elle, on le respecte.
		if groupe.get("niveau_fixe", false):
			aj = 0
		var fiches: Array
		if reveil:
			# Réveil : niveau de l'équipe (au moins), plus deux rangs ; le budget ne l'affaiblit plus.
			var niv_r := maxi(int(ch.niveau), niv_eq) + rangs_reveil * par_rang
			aj = 0
			if e is Dictionary and e.has("animal"):
				var er: Dictionary = e.duplicate()
				er.niveau = niv_r
				fiches = _fiches([er])
			else:
				fiches = _fiches([{"id": e.id if e is Dictionary else e, "niveau": niv_r}])
			for d in fiches:
				d.role = "%s · réveillé" % d.get("role", "")
		elif groupe.has("echo") or groupe.get("fosse_sans_fond", false):
			# Écho d'un gardien, Fosse sans fond : jamais sous le niveau de l'équipe (un rang au-dessus pour l'Écho).
			var niv_min := niv_eq + (par_rang if groupe.has("echo") else 0)
			var id_e = e.id if e is Dictionary else e
			fiches = _fiches([{"id": id_e, "niveau": maxi(int(ch.niveau), niv_min)}])
			for d in fiches:
				var f := Rencontres.facteurs(aj)
				for st in f:
					if d.has(st):
						d[st] = maxi(1, int(round(float(d[st]) * float(f[st]))))
				if groupe.get("fosse_sans_fond", false) and manche > 1:
					var mf := 1.0 + float(Rencontres.regles().get("fosse_sans_fond", {}).get("par_manche", 0.05)) * (manche - 1)
					for st in ["pv_max", "attaque", "magie", "defense", "resistance"]:
						d[st] = maxi(1, int(round(float(d[st]) * mf)))
		elif e is Dictionary and e.has("animal"):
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
	# Gardiens absorbés : l'Empire, aux abois, devient brutal (donnees/empire.json › brutal).
	if Empire.rendre_brutal(groupe, liste):
		Journal.info("Empire brutal (%d gardien(s) absorbé(s)) : %s." % [Empire.niveau_brutal(), groupe.get("nom", "?")])
	# Contrainte du Pacte « Cendre » : tous les ennemis, gardiens compris, en version élite.
	if Partie.contrainte("cendre"):
		var el: Dictionary = Donnees.valeur("contraintes", "elite", {})
		for d in liste:
			for st in el:
				if d.has(st):
					d[st] = maxi(1, int(round(float(d[st]) * float(el[st]))))
	# Bête de chasse (donnees/chasses.json) : le chef du groupe est un mini-boss, plus coriace, qui porte le nom de la chasse.
	if groupe.get("trophee", false) and not liste.is_empty():
		var chef: Dictionary = liste[0]
		var bonus: Dictionary = Donnees.valeur("chasses", "bonus_trophee", {})
		for st in bonus:
			if chef.has(st):
				chef[st] = maxi(1, int(round(float(chef[st]) * float(bonus[st]))))
		chef.nom = str(groupe.get("nom", chef.nom))
		chef.role = "bête de chasse"
		Journal.info("Rencontre « %s » : %.1f paires héros + créature, niveau %d, menace %s, budget %d, dépensé %d → %s" % [
		groupe.get("nom", "?"), nb_heros, niv_eq, groupe.get("menace", "moderee"), compo.budget, compo.depense,
		", ".join(liste.map(func(d): return "%s%s" % [d.nom, (" (%s)" % Rencontres.nom_ajustement(d.ajustement)) if d.ajustement != 0 else ""]))])
	return liste


## Numéro de l'étage où se joue le combat (1 hors des étages : hameau, route, Montée…).
func _numero_etage() -> int:
	var sc := str(Partie.combat_retour_zone)
	var id := Etages.etage_de_scene(sc)
	if id == "":
		id = str(Etages.troncon_de_scene(sc).get("etage", ""))
	return maxi(1, int(id.get_slice("_", 1))) if id != "" else 1


## Données des combattants à partir de leurs identifiants ; une compétence inconnue est ignorée.
func _fiches(ids: Array) -> Array:
	var liste: Array = []
	for id in ids:
		var niv_impose := 0
		if id is Dictionary and id.has("id"):
			niv_impose = int(id.get("niveau", 0))  # {id, niveau} : combattant monté à ce niveau
			id = id.id  # {id} : combattant ordinaire
		if id is Dictionary:
			# Bête sauvage : {animal, niveau} → stats de créature de ce niveau.
			var bete := Creature.nouvelle(id.get("animal", ""))
			if bete.is_empty() or Creature.animal(id.get("animal", "")).is_empty():
				continue
			bete.niveau = int(id.get("niveau", 1))
			bete.eveil = str(id.get("eveil", ""))  # « flore » : un individu déjà éveillé
			Creature.tirer_traits(bete, rng)
			var fb := Creature.fiche_combat(bete, "", Creature.animal(bete.animal).get("rangee", "avant"))
			fb.id = "sauvage_%d" % liste.size()
			fb.nom = Creature.nom(bete) if bete.eveil != "" else Creature.animal(bete.animal).get("nom", bete.animal)
			fb.eveil = bete.eveil
			fb.role = "bête sauvage"
			var noms_traits: Array = bete.get("traits", []).map(func(t): return str(Creature.trait_(str(t)).get("nom", t)))
			if bete.get("variante", "") != "":
				noms_traits.append(str(Donnees.entree("traits", "variantes", str(bete.variante)).get("nom", "")))
			if not noms_traits.is_empty():
				fb.role += " · " + ", ".join(noms_traits)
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
		if d.get("camp", "") == "heros":
			# Héros : niveau, Voies, passifs et équipement (voies.gd), triche comprise.
			d = Voies.fiche(str(id))
		else:
			d.id = id
			# Niveau imposé par le groupe : il grandit comme un héros (voies.json › croissance).
			var niv0 := int(d.get("niveau", 1))
			if niv_impose > niv0:
				var cr: Dictionary = Voies.regles().get("croissance", {})
				for s in cr:
					if d.has(s):
						d[s] = int(round(float(d[s]) + float(cr[s]) * (niv_impose - niv0)))
				d.niveau = niv_impose
			# Stats changées par la triche (console).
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
		if camp == "heros":
			# Les blessures restent d'un combat à l'autre (repos au sanctuaire ou au feu de camp).
			c.pv = maxi(1, Partie.pv_actuels(c.id, c.pv_max))
			if not c.creature and not c.allie:
				_effets_panoplies(c)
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
	# Humains : modèle VRoid (donnees/apparences.json), tourné vers le camp d'en face. Sinon capsule.
	var perso: Node3D = null
	if not c.creature and not c.sauvage:
		var ap := Personnages.apparence_combattant(c.id)
		if ap != "":
			perso = Personnages.creer(ap, false, str(c.id) if c.camp == "heros" and Partie.equipe.has(c.id) else "")
			if perso and c.camp == "heros" and not Partie.simulation:
				EvolutionVisuel.marque_chaos(perso, str(c.id))
	# Bêtes et monstres : modèle animé du catalogue (donnees/modeles.json), par « modele » ou par l'animal.
	var nom_modele: String = c.modele if c.modele != "" else c.animal
	var haut_nom := float(c.gardien.get("hauteur_nom", 1.55 if c.creature else 2.15))
	var est_bete := false
	if perso == null and nom_modele != "":
		var reglages_bete := _reglages_stade(c, nom_modele)
		if c.variante != "":
			reglages_bete.merge(Creature.reglages_variante(c.variante, reglages_bete.get("teinte", Modeles.entree(nom_modele).get("teinte", [1.0, 1.0, 1.0]))), true)
		var bete := Modeles.instancier(nom_modele, hash(c.id), reglages_bete)
		if bete:
			bete.name = "Bete"
			if c.stade >= 2:
				_aura_stade(bete, c)
			elif c.creature and c.maitre != "" and not Partie.simulation:
				# La Marque du Chaos se voit aussi sur la créature du héros (son aura de Forme la montre déjà).
				EvolutionVisuel.marque_chaos(bete, str(c.maitre))
			if bool(Modeles.entree(nom_modele).get("vole", false)):
				bete.position.y = 0.8
			bete.rotation.y = atan2(-signf(pos.x), 0.0)
			n.add_child(bete)
			n.set_meta("bete", bete)
			if bete.has_meta("animations"):
				(bete.get_meta("animations") as AnimationPlayer).seek(randf() * 1.5)
			if not c.gardien.has("hauteur_nom"):
				haut_nom = (bete.get_meta("taille") as Vector3).y + bete.position.y + 0.45
			perso = bete
			est_bete = true
	if est_bete:
		pass
	elif perso == null and c.silhouette != "":
		perso = _silhouette(c)
		if perso:
			perso.rotation.y = atan2(-signf(pos.x), 0.0)
			n.add_child(perso)
	elif perso:
		perso.rotation.y = atan2(-signf(pos.x), 0.0)  # regarde vers le centre de l'arène
		n.add_child(perso)
		var anims := Personnages.animations_de(perso)
		if anims and anims.has_animation("Idle"):
			anims.play("Idle")
			anims.seek(randf() * 2.0)
	if perso == null:
		var corps := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.30 if c.creature else 0.35
		capsule.height = 1.0 if c.creature else (1.6 if c.camp == "heros" else 1.4)
		capsule.material = _materiau(c.couleur)
		corps.mesh = capsule
		corps.position.y = capsule.height / 2.0
		n.add_child(corps)
	if perso:
		n.set_meta("modele", perso)
	var e := Label3D.new()
	e.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	e.position.y = haut_nom
	e.font_size = 36
	e.outline_size = 12
	e.pixel_size = 0.006
	e.modulate = C_TEXTE
	n.add_child(e)
	add_child(n)
	c.noeud = n
	c.etiquette = e


## Joue une animation (Idle, Attack, Hit, Death…) sur une bête du catalogue, puis revient au repos.
func _animer(c, role: String, retour := true) -> bool:
	if c.noeud == null or not c.noeud.has_meta("bete"):
		return false
	var bete: Node3D = c.noeud.get_meta("bete")
	if not Modeles.jouer(bete, role):
		return false
	if retour:
		# Tween porté par la bête : s'il est libéré (fin de combat), le rappel disparaît avec lui.
		var tw := bete.create_tween()
		tw.tween_interval(0.9)
		tw.tween_callback(func():
			if c.vivant():
				Modeles.jouer(bete, "Idle"))
	return true


## Silhouettes faites de formes simples, en attendant de vrais modèles.
func _silhouette(c) -> Node3D:
	var Silhouettes = load("res://scripts/monde/silhouettes.gd")
	var n: Node3D = Silhouettes.creer(c.silhouette)
	if n and not c.gardien.is_empty():
		n.scale = Vector3.ONE * float(c.gardien.get("echelle_arene", 0.7))
	return n


## Famille de l'arme d'un héros (épée, hache…), "" pour une créature ou un ennemi.
func _famille_arme(c) -> String:
	if c.camp != "heros" or c.creature or not Partie.equipe.has(c.id):
		return ""
	var arme := str(Voies.etat(c.id).get("equipement", {}).get("arme", ""))
	if arme == "":
		return "poings"
	return str(Voies.objet(arme).get("equipement", {}).get("famille", ""))


func _elan(acteur, cible) -> void:
	if acteur.noeud == null or cible.noeud == null:
		return
	if acteur.animal != "" and randf() < 0.5:
		Sons.jouer_parmi(["cri_" + acteur.animal, "cri"], 0.1, "Creatures")
	if bool(Options.valeur("animations_reduites")):
		_animer(acteur, "Attack")
		return
	var depart: Vector3 = acteur.noeud.position
	var vers: Vector3 = depart.lerp(cible.noeud.position, 0.3)
	_animer(acteur, "Attack")
	var t := create_tween()
	t.tween_property(acteur.noeud, "position", vers, 0.15)
	t.tween_property(acteur.noeud, "position", depart, 0.15)
	await t.finished


## Ressenti d'un coup : un très court arrêt sur image (plus long sur un critique),
## et sur un critique une petite secousse de la caméra (coupée par « tremblements réduits »).
var _camera: Camera3D
var _arret_en_cours := false


func _ressenti_coup(critique: bool) -> void:
	if not _arret_en_cours and not Partie.simulation and not bool(Options.valeur("animations_reduites")):
		_arret_en_cours = true
		Engine.time_scale = 0.05
		await _attendre(0.11 if critique else 0.05, true, false, true)
		# On reprend à la vitesse choisie (×2 ou ×4 compris).
		Engine.time_scale = float(_vitesse())
		_arret_en_cours = false
	if critique and _camera and not bool(Options.valeur("tremblements_reduits")):
		var base := _camera.position
		var t := create_tween()
		for i in 4:
			var a := 0.16 * (1.0 - i / 4.0)
			t.tween_property(_camera, "position", base + Vector3(a * (1 if i % 2 == 0 else -1), a * 0.5, 0.0), 0.035)
		t.tween_property(_camera, "position", base, 0.05)


func _exit_tree() -> void:
	# Le simulateur d'équilibrage tourne en accéléré : on ne lui remet pas la vitesse normale.
	if not Partie.simulation:
		Engine.time_scale = 1.0


func _secouer(c) -> void:
	if c.noeud == null:
		return
	var p: Vector3 = c.noeud.position
	_animer(c, "Hit")
	if bool(Options.valeur("tremblements_reduits")):
		return
	var t := create_tween()
	for i in 3:
		t.tween_property(c.noeud, "position", p + Vector3(0.0, 0.0, 0.12 * (1 if i % 2 == 0 else -1)), 0.04)
	t.tween_property(c.noeud, "position", p, 0.04)


func _bulle(c, texte: String, couleur: Color, hauteur := 0.0, element := "") -> void:
	if c.noeud == null:
		return
	var symbole: Sprite3D = null
	if element != "" and element != "neutre" and bool(Options.valeur("symboles_elements")):
		# Réglage « symboles d'élément sur les chiffres » : la couleur ne suffit pas à tout le monde.
		var tex := Icones.symbole(element, 64, Elements.couleur(element))
		if tex:
			symbole = Sprite3D.new()
			symbole.texture = tex
			symbole.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			symbole.no_depth_test = true
			symbole.pixel_size = 0.006
			symbole.position = Vector3(-(texte.length() * 0.2 + 0.3), 0.15, 0.0)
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
	if symbole:
		b.add_child(symbole)
	var t := create_tween()
	t.set_parallel()
	t.tween_property(b, "position:y", b.position.y + 0.8, 0.9)
	t.tween_property(b, "modulate:a", 0.0, 0.5).set_delay(0.5)
	if symbole:
		t.tween_property(symbole, "modulate:a", 0.0, 0.5).set_delay(0.5)
	t.chain().tween_callback(b.queue_free)


## Texte court d'un effet pour les bulles qui s'envolent quand il est posé : « ▲ATQ 3 ».
## Apparence d'une créature évoluée : plus grande, et son pelage prend la couleur de son élément.
func _reglages_stade(c, nom_modele: String) -> Dictionary:
	if c.stade < 2:
		return {}
	var e := Modeles.entree(nom_modele)
	var el: String = c.element_principal()
	var r := {"hauteur": float(e.get("hauteur", 1.0)) * (1.15 if c.stade == 2 else 1.35)}
	if el != "neutre":
		var base: Array = e.get("teinte", [1.0, 1.0, 1.0])
		var k := 0.35 if c.stade == 2 else 0.55
		var ce := Elements.couleur(el)
		var t := Color(lerpf(float(base[0]), ce.r * 1.4, k), lerpf(float(base[1]), ce.g * 1.4, k), lerpf(float(base[2]), ce.b * 1.4, k))
		# Le Chaos assombrit le pelage, le Bon l'éclaircit.
		match _alignement_de(c):
			"chaos":
				t = t.darkened(0.3)
			"bon":
				t = t.lightened(0.12)
		r["teinte"] = [t.r, t.g, t.b]
		r["gris"] = 0.0
	return r


## Ornements de l'élément et aura de l'alignement du maître (scripts/combat/evolution_visuel.gd).
func _aura_stade(bete: Node3D, c) -> void:
	EvolutionVisuel.appliquer(bete, c.stade, c.elements, _alignement_de(c), not c.pouvoir.is_empty())


## Alignement qui colore une créature évoluée : celui de son maître ; une bête sans maître reste neutre.
func _alignement_de(c) -> String:
	if c.maitre != "" and not Partie.simulation:
		return Partie.alignement(str(c.maitre))
	return "neutre"


func _tag_effet(e: Dictionary) -> String:
	if e.stat == "charge":
		if str(e.get("nom_element", "")) == "":
			return "⚠Charge"
		return "⚠Charge %d/%d %s" % [int(e.get("cumul", 0)), int(e.get("seuil", 0)), str(e.nom_element)]
	if int(e.get("tours", 0)) >= 99:
		# Effet de panoplie : tout le combat, sans compteur.
		var nom_p: String = {"regen": "Régén", "renvoi": "Épines"}.get(e.stat, Combattant.NOMS_STATS.get(e.stat, e.stat))
		return "◆%s" % nom_p
	var fleche := "▼" if Combattant.negatif(e) else "▲"
	var nom: String = Combattant.NOMS_STATS.get(e.stat, e.stat)
	if e.stat == "provoque":
		return "◆Provoc %d" % e.tours
	if e.stat == "sonne":
		return "▼Sonné"
	if e.stat == "brulure":
		return "▼%s %d" % ["Saignement" if e.get("saignement", false) else ("Poison" if e.get("id", "") == "poison" else "Brûlure"), e.tours]
	if e.stat == "regen":
		return "▲Régén %d" % e.tours
	if e.stat == "marque":
		return "▼Marque %s %d" % [str(e.get("nom_element", "")), e.tours]
	if e.stat == "trace":
		return "◆%s %d" % ["Mouillé" if str(e.get("element", "")) == "eau" else str(e.get("nom_element", "")), e.tours]
	if e.stat in ["sommeil", "paralysie", "confusion", "silence", "aveugle"]:
		return "▼%s %d" % [Combattant.NOMS_STATS.get(e.stat, e.stat), e.tours]
	if e.stat == "fusion":
		return "◆%s %d" % [str(e.get("nom", "Fusion")), e.tours]
	if e.stat == "invulnerable":
		return "▲Intouchable %d" % e.tours
	if e.get("jusqu_au_tour", false):
		return "%s%s" % [fleche, nom]
	return "%s%s %d" % [fleche, nom, e.tours]


# --- Interface (maquette « Écran de combat » de la Charte du Reliquaire) ---
#
# En haut : le lieu et le tour à gauche, les 8 prochains tours au centre, la fiche de la cible
# à droite (multiplicateurs par élément), puis les autres ennemis.
# En bas : la liste d'actions à gauche (couleur de l'élément) avec la prévision au-dessus,
# le journal au centre, l'équipe à droite. La touche « carte » (Tab) ouvre le calcul complet.

var _zone_info: Label
var _apercu_panneau: PanelContainer
var _apercu_style: StyleBoxFlat
var _apercu_titre: Label
var _apercu_icone: TextureRect
var _apercu_lignes: GridContainer
var _apercu_desc: RichTextLabel
var _cible_panneau: PanelContainer
var _cible_style: StyleBoxFlat
var _cible_nom: Label
var _cible_niv: Label
var _cible_pastilles: HFlowContainer
var _cible_pv: Label
var _cible_barre: ProgressBar
var _cible_barre_style: StyleBoxFlat
var _cible_res: HFlowContainer
var _cible_alterations: HFlowContainer
var _cible_actuelle = null
var _aide: Label
var _details := false
var _nb_tours := 0
## Échos des gardiens (groupes.json › echo) : de quoi juger la condition à la fin du combat.
var _echo := {}
var _echo_objets := 0
var _echo_soins := 0
var _echo_ko := false
var _echo_charges := 0
var _echo_tours := 0
## Défis de Maîtrise (donnees/defis.json) : ce que chaque combattant a fait, par id.
var _suivi := {}


func _theme() -> Theme:
	var th := Charte.theme()
	th.default_font = Charte.police("texte")
	th.default_font_size = 16
	th.set_stylebox("panel", "PanelContainer", Charte.cadre(C_OR, C_FOND, 1, 12))
	var vide := StyleBoxEmpty.new()
	var ligne := StyleBoxFlat.new()
	ligne.bg_color = Color(C_ALLIE, 0.0)
	ligne.content_margin_left = 10
	ligne.content_margin_right = 10
	ligne.content_margin_top = 5
	ligne.content_margin_bottom = 5
	th.set_stylebox("normal", "Button", ligne)
	var on := ligne.duplicate() as StyleBoxFlat
	on.bg_color = Color(C_ALLIE, 0.16)
	on.border_width_left = 3
	on.border_color = C_ALLIE
	th.set_stylebox("focus", "Button", on)
	th.set_stylebox("hover", "Button", on)
	th.set_stylebox("pressed", "Button", on)
	th.set_stylebox("disabled", "Button", vide)
	th.set_color("font_color", "Button", C_GRIS)
	th.set_color("font_focus_color", "Button", C_TEXTE)
	th.set_color("font_hover_color", "Button", C_TEXTE)
	th.set_color("font_color", "Label", C_TEXTE)
	th.set_constant("outline_size", "Label", 0)
	th.set_color("default_color", "RichTextLabel", C_TEXTE)
	th.set_font("normal_font", "RichTextLabel", Charte.police("texte"))
	th.set_font("bold_font", "RichTextLabel", Charte.police("chiffres"))
	th.set_font_size("normal_font_size", "RichTextLabel", 15)
	th.set_font_size("bold_font_size", "RichTextLabel", 15)
	var fond_barre := StyleBoxFlat.new()
	fond_barre.bg_color = Color("0b1015")
	fond_barre.border_color = Color("2b3744")
	fond_barre.set_border_width_all(1)
	fond_barre.set_corner_radius_all(4)
	th.set_stylebox("background", "ProgressBar", fond_barre)
	return th


func _label(texte: String, taille: int, couleur: Color, police := "texte") -> Label:
	var l := Label.new()
	l.text = texte
	l.add_theme_font_override("font", Charte.police(police))
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Petit titre en capitales espacées (« ORDRE », « JOURNAL »).
func _etiquette(texte: String) -> Label:
	var l := _label(texte.to_upper(), 12, C_GRIS, "chiffres")
	l.add_theme_constant_override("outline_size", 0)
	return l


func _barre(hauteur: float, couleur: Color) -> Array:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size.y = hauteur
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r := StyleBoxFlat.new()
	r.bg_color = couleur
	r.set_corner_radius_all(4)
	b.add_theme_stylebox_override("fill", r)
	return [b, r]


func _couleur_pv(ratio: float) -> Color:
	return Color("e4f0ea") if ratio > 0.5 else (Color("eeb55b") if ratio > 0.25 else Color("d9555c"))


## Pastille : symbole d'élément (ou rien) et texte, sur fond sombre de sa couleur.
func _pastille(texte: String, couleur: Color, element := "") -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = couleur.darkened(0.78)
	s.border_color = Color(couleur, 0.45)
	s.set_border_width_all(1)
	s.set_corner_radius_all(4)
	s.content_margin_left = 6
	s.content_margin_right = 7
	s.content_margin_top = 1
	s.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	p.add_child(h)
	if element != "":
		var ic := TextureRect.new()
		ic.texture = Icones.element(element, 14, couleur)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		h.add_child(ic)
	h.add_child(_label(texte, 13, couleur, "chiffres"))
	return p


func _creer_interface() -> void:
	var calque := CanvasLayer.new()
	add_child(calque)
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.theme = _theme()
	calque.add_child(racine)

	# Lieu et tour, en haut à gauche.
	var zone := PanelContainer.new()
	zone.position = Vector2(16, 16)
	zone.add_theme_stylebox_override("panel", Charte.cadre(C_OR, C_FOND, 1, 10))
	racine.add_child(zone)
	var zc := VBoxContainer.new()
	zc.add_theme_constant_override("separation", 0)
	zone.add_child(zc)
	var lieu := Etages.nom_lieu(Partie.combat_retour_zone, Partie.combat_retour_position, Partie.NOMS_ZONES)
	zc.add_child(_label(lieu if lieu != "?" else "Arène", 20, C_TEXTE, "titre"))
	_zone_info = _label("", 13, C_GRIS)
	zc.add_child(_zone_info)

	# Ordre des tours, en haut au centre.
	var haut := PanelContainer.new()
	haut.add_theme_stylebox_override("panel", Charte.cadre(C_OR, C_FOND, 1, 8))
	haut.set_anchors_preset(Control.PRESET_CENTER_TOP)
	haut.grow_horizontal = Control.GROW_DIRECTION_BOTH
	haut.offset_top = 14.0
	racine.add_child(haut)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 8)
	ligne.alignment = BoxContainer.ALIGNMENT_CENTER
	haut.add_child(ligne)
	var titre := _etiquette("Ordre")
	_ordre_titre = titre
	titre.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ligne.add_child(titre)
	_ordre_box = HBoxContainer.new()
	_ordre_box.add_theme_constant_override("separation", 6)
	_ordre_box.alignment = BoxContainer.ALIGNMENT_CENTER
	ligne.add_child(_ordre_box)

	# Fiche de la cible, en haut à droite, puis les autres ennemis.
	var colonne_droite := VBoxContainer.new()
	colonne_droite.anchor_left = 1.0
	colonne_droite.anchor_right = 1.0
	colonne_droite.offset_left = -336.0
	colonne_droite.offset_right = -16.0
	colonne_droite.offset_top = 86.0
	# S'arrête au-dessus du bandeau de l'équipe : plus rien ne se recouvre.
	colonne_droite.anchor_bottom = 1.0
	colonne_droite.offset_bottom = -(HAUTEUR_BANDEAU + 28.0)
	colonne_droite.add_theme_constant_override("separation", 6)
	colonne_droite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.add_child(colonne_droite)
	_creer_fiche_cible(colonne_droite)
	var ennemis := PanelContainer.new()
	ennemis.add_theme_stylebox_override("panel", Charte.cadre(Color(C_ENNEMI, 0.55), C_FOND, 1, 8))
	ennemis.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	colonne_droite.add_child(ennemis)
	var defil_ennemis := ScrollContainer.new()
	defil_ennemis.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defil_ennemis.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	defil_ennemis.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ennemis.add_child(defil_ennemis)
	var liste_ennemis := VBoxContainer.new()
	liste_ennemis.add_theme_constant_override("separation", 4)
	liste_ennemis.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defil_ennemis.add_child(liste_ennemis)
	# La liste prend sa taille, sans dépasser la place laissée sous la fiche de la cible.
	liste_ennemis.resized.connect(func():
		var place := colonne_droite.size.y - _cible_panneau.size.y - 30.0
		defil_ennemis.custom_minimum_size.y = clampf(liste_ennemis.size.y, 0.0, maxf(place, 60.0)))
	_liste_ennemis = liste_ennemis

	# Équipe : un bandeau en bas, une colonne par héros (sa créature dessous), à droite du menu d'actions.
	var equipe := PanelContainer.new()
	equipe.add_theme_stylebox_override("panel", Charte.cadre(C_OR, C_FOND, 1, 8))
	equipe.anchor_right = 1.0
	equipe.anchor_top = 1.0
	equipe.anchor_bottom = 1.0
	equipe.offset_left = 372.0
	equipe.offset_right = -16.0
	equipe.offset_top = -(HAUTEUR_BANDEAU + 16.0)
	equipe.offset_bottom = -16.0
	racine.add_child(equipe)
	var colonnes := HBoxContainer.new()
	colonnes.add_theme_constant_override("separation", 8)
	equipe.add_child(colonnes)
	var places := {}
	for c in combattants:
		if c.camp == "heros" and not c.creature:
			var col := VBoxContainer.new()
			col.add_theme_constant_override("separation", 4)
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			colonnes.add_child(col)
			col.add_child(_creer_membre(c))
			places[c] = true
			var cr = _creature_de(c)
			if cr != null:
				col.add_child(_creer_membre(cr))
				places[cr] = true
	for c in combattants:
		if c.camp == "heros" and not places.has(c):
			var col := VBoxContainer.new()
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			colonnes.add_child(col)
			col.add_child(_creer_membre(c))
		elif c.camp != "heros":
			liste_ennemis.add_child(_creer_ligne_ennemi(c))

	# Journal : les deux dernières actions, en bandeau sous l'ordre des tours.
	var jp := PanelContainer.new()
	var js := Charte.cadre(Color(0, 0, 0, 0), Color(C_FOND, 0.78), 0, 6)
	js.content_margin_left = 14
	js.content_margin_right = 14
	jp.add_theme_stylebox_override("panel", js)
	jp.anchor_left = 0.5
	jp.anchor_right = 0.5
	jp.offset_left = -300.0
	jp.offset_right = 300.0
	jp.offset_top = 76.0
	jp.offset_bottom = 132.0
	jp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.add_child(jp)
	_journal = RichTextLabel.new()
	_journal.bbcode_enabled = true
	_journal.scroll_active = false
	_journal.fit_content = true
	_journal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_journal.add_theme_color_override("default_color", C_GRIS)
	_journal.add_theme_font_size_override("normal_font_size", 14)
	_journal.add_theme_font_size_override("bold_font_size", 14)
	jp.add_child(_journal)

	# Liste d'actions, en bas à gauche.
	var menu := PanelContainer.new()
	menu.add_theme_stylebox_override("panel", Charte.cadre(C_ALLIE, C_FOND, 1, 10))
	menu.anchor_top = 1.0
	menu.anchor_bottom = 1.0
	menu.offset_left = 16.0
	menu.offset_right = 356.0
	menu.offset_top = -296.0
	menu.offset_bottom = -16.0
	racine.add_child(menu)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 6)
	menu.add_child(colonne)
	_titre_menu = _label("", 16, C_OR_PALE, "titre_sc")
	_titre_menu.clip_text = true
	colonne.add_child(_titre_menu)
	var defil := ScrollContainer.new()
	defil.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defil.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defil.follow_focus = true
	colonne.add_child(defil)
	_menu = VBoxContainer.new()
	_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu.add_theme_constant_override("separation", 2)
	defil.add_child(_menu)
	_aide = _label("", 11, C_GRIS)
	_aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	colonne.add_child(_aide)
	_maj_aide()

	# Prévision, au-dessus de la liste.
	_apercu_panneau = PanelContainer.new()
	_apercu_style = Charte.cadre(C_ALLIE, C_FOND, 1, 10)
	_apercu_panneau.add_theme_stylebox_override("panel", _apercu_style)
	_apercu_panneau.anchor_top = 1.0
	_apercu_panneau.anchor_bottom = 1.0
	_apercu_panneau.offset_left = 16.0
	_apercu_panneau.offset_right = 356.0
	_apercu_panneau.offset_bottom = -306.0
	_apercu_panneau.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_apercu_panneau.visible = false
	racine.add_child(_apercu_panneau)
	var ac := VBoxContainer.new()
	ac.add_theme_constant_override("separation", 4)
	_apercu_panneau.add_child(ac)
	var at := HBoxContainer.new()
	at.add_theme_constant_override("separation", 6)
	ac.add_child(at)
	_apercu_icone = TextureRect.new()
	_apercu_icone.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	at.add_child(_apercu_icone)
	_apercu_titre = _label("", 18, C_TEXTE, "titre")
	_apercu_titre.clip_text = true
	_apercu_titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	at.add_child(_apercu_titre)
	_apercu_lignes = GridContainer.new()
	_apercu_lignes.columns = 3
	_apercu_lignes.add_theme_constant_override("h_separation", 12)
	_apercu_lignes.add_theme_constant_override("v_separation", 1)
	ac.add_child(_apercu_lignes)
	_apercu_desc = RichTextLabel.new()
	_apercu_desc.bbcode_enabled = true
	_apercu_desc.fit_content = true
	_apercu_desc.scroll_active = false
	_apercu_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apercu_desc.add_theme_color_override("default_color", C_GRIS)
	_apercu_desc.add_theme_font_size_override("normal_font_size", 13)
	ac.add_child(_apercu_desc)

	# Calcul complet (touche « carte »), et fiches de fin de combat.
	_fiche_panneau = PanelContainer.new()
	_fiche_panneau.add_theme_stylebox_override("panel", Charte.cadre(C_OR, Color(C_FOND, 0.97), 1, 14))
	_fiche_panneau.anchor_left = 0.5
	_fiche_panneau.anchor_right = 0.5
	_fiche_panneau.offset_left = -270.0
	_fiche_panneau.offset_right = 270.0
	_fiche_panneau.offset_top = 92.0
	_fiche_panneau.offset_bottom = 484.0
	_fiche_panneau.visible = false
	racine.add_child(_fiche_panneau)
	_fiche = RichTextLabel.new()
	_fiche.bbcode_enabled = true
	_fiche.scroll_active = true
	_fiche.mouse_filter = Control.MOUSE_FILTER_PASS
	_fiche_panneau.add_child(_fiche)

	_banniere = Label.new()
	_banniere.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banniere.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banniere.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banniere.add_theme_font_override("font", Charte.police("titre"))
	_banniere.add_theme_font_size_override("font_size", 84)
	_banniere.add_theme_color_override("font_outline_color", Color("0d1218"))
	_banniere.add_theme_constant_override("outline_size", 16)
	_banniere.visible = false
	racine.add_child(_banniere)


func _maj_aide() -> void:
	if _aide:
		_aide.text = "Entrée : valider · Échap / clic droit : retour · %s : se défendre · %s : passer · %s : calcul complet · %s : vitesse ×%d · %s : auto %s" % [
			Controles.touche("se_defendre"), Controles.touche("passer"), Controles.touche("carte"),
			Controles.touche("vitesse_combat"), _vitesse(), Controles.touche("combat_auto"), "oui" if _auto else "non"]


func _creer_fiche_cible(parent: Control) -> void:
	_cible_panneau = PanelContainer.new()
	_cible_style = Charte.cadre(C_ENNEMI, C_FOND, 1, 12)
	_cible_panneau.add_theme_stylebox_override("panel", _cible_style)
	_cible_panneau.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_cible_panneau)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	_cible_panneau.add_child(v)
	var t := HBoxContainer.new()
	v.add_child(t)
	_cible_nom = _label("", 19, C_TEXTE, "titre")
	_cible_nom.clip_text = true
	_cible_nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_child(_cible_nom)
	_cible_niv = _label("", 14, C_GRIS, "chiffres")
	t.add_child(_cible_niv)
	_cible_pastilles = HFlowContainer.new()
	_cible_pastilles.add_theme_constant_override("h_separation", 5)
	_cible_pastilles.add_theme_constant_override("v_separation", 4)
	v.add_child(_cible_pastilles)
	var l := HBoxContainer.new()
	v.add_child(l)
	var lpv := _etiquette("PV")
	lpv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_child(lpv)
	_cible_pv = _label("", 14, C_TEXTE, "chiffres")
	l.add_child(_cible_pv)
	var b := _barre(9, Color("e4f0ea"))
	_cible_barre = b[0]
	_cible_barre_style = b[1]
	v.add_child(_cible_barre)
	_cible_alterations = HFlowContainer.new()
	_cible_alterations.add_theme_constant_override("h_separation", 3)
	_cible_alterations.add_theme_constant_override("v_separation", 3)
	v.add_child(_cible_alterations)
	_cible_res = HFlowContainer.new()
	_cible_res.add_theme_constant_override("h_separation", 5)
	_cible_res.add_theme_constant_override("v_separation", 4)
	v.add_child(_cible_res)


## Montre un combattant dans la fiche de cible : élément, moral, PV et ce que chaque élément lui fait.
func _maj_cible(c) -> void:
	if c == null or not c.vivant():
		c = null
		for x in combattants:
			if x.camp == "ennemis" and x.vivant():
				c = x
				break
	_cible_actuelle = c
	for x in combattants:
		if x.etiquette:
			x.etiquette.visible = x.vivant() and (x == _actif or x == c)
	_cible_panneau.visible = c != null
	if c == null:
		return
	var ennemi: bool = c.camp == "ennemis"
	_cible_style.border_color = C_ENNEMI if ennemi else C_ALLIE
	_cible_nom.text = c.nom
	_cible_niv.text = "Niv %d" % c.niveau
	for x in _cible_pastilles.get_children():
		x.queue_free()
	for e in c.elements:
		_cible_pastilles.add_child(_pastille(Elements.nom(e), Elements.couleur(e).lightened(0.15), e))
	var em: String = c.etat_moral()
	_cible_pastilles.add_child(_pastille("%s · Moral %d" % [_texte_moral(em).capitalize(), int(round(c.moral))],
		C_MORAL if em == "normal" else C_DEBUFF))
	_cible_pv.text = "%d / %d" % [c.pv, c.pv_max]
	_cible_barre.max_value = c.pv_max
	_cible_barre.value = c.pv
	_cible_barre_style.bg_color = _couleur_pv(float(c.pv) / float(c.pv_max))
	_maj_alterations(_cible_alterations, c, 28)
	for x in _cible_res.get_children():
		x.queue_free()
	var rien := true
	for e in Elements.NOMS:
		if e == "neutre":
			continue
		var m := Elements.multiplicateur(e, c.elements)
		if is_equal_approx(m, 1.0):
			continue
		rien = false
		var txt := "soigne" if m < 0.0 else ("×%s" % _virgule(m))
		_cible_res.add_child(_pastille(txt, Elements.couleur(e).lightened(0.15), e))
	if rien:
		_cible_res.add_child(_label("Aucun élément ne lui fait plus ou moins de dégâts.", 12, C_GRIS))


func _virgule(x: float) -> String:
	var t := ("%.2f" % x).rstrip("0").rstrip(".")
	return t.replace(".", ",")


func _creer_ligne_ennemi(c) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	v.add_child(h)
	var ic := TextureRect.new()
	ic.texture = Icones.element(c.element_principal(), 14, Elements.couleur(c.element_principal()))
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	h.add_child(ic)
	var nom := _label(c.nom, 14, C_TEXTE)
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nom.clip_text = true
	h.add_child(nom)
	# Altérations : une icône par effet, le chiffre dessus, tout le détail au survol.
	var effets := HBoxContainer.new()
	effets.add_theme_constant_override("separation", 2)
	effets.alignment = BoxContainer.ALIGNMENT_END
	h.add_child(effets)
	var pv := _label("", 13, C_GRIS, "chiffres")
	h.add_child(pv)
	var b := _barre(5, Color("e4f0ea"))
	b[0].max_value = c.pv_max
	v.add_child(b[0])
	var style := StyleBoxFlat.new()
	_cartes[c] = {"panneau": v, "style": style, "barre": b[0], "remplissage": b[1], "pv": pv, "effets": effets, "ennemi": true}
	return v


## Carte compacte d'un membre de l'équipe (bandeau du bas) : nom, élément, PV, Moral, fusion, effets.
func _creer_membre(c) -> Control:
	var p := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(C_ALLIE, 0.0)
	style.content_margin_left = 8
	style.content_margin_right = 6
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", style)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	p.add_child(v)
	var el: String = c.element_principal()
	var haut := HBoxContainer.new()
	haut.add_theme_constant_override("separation", 5)
	v.add_child(haut)
	var ic := TextureRect.new()
	ic.texture = Icones.element(el, 12 if c.creature else 14, Elements.couleur(el))
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	haut.add_child(ic)
	var nom := _label(c.nom, 13 if c.creature else 15, C_TEXTE if not c.creature else C_GRIS)
	nom.clip_text = true
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nom.tooltip_text = "%s · %s" % ["Créature niv %d" % c.niveau if c.creature else ("Rangée avant" if c.rangee == "avant" else "Rangée arrière"), Elements.nom(el)]
	haut.add_child(nom)
	var pv := _label("", 13 if not c.creature else 12, C_TEXTE, "chiffres")
	haut.add_child(pv)
	var b := _barre(5 if not c.creature else 3, Color("e4f0ea"))
	b[0].max_value = c.pv_max
	v.add_child(b[0])
	# Moral (et fusion) : une ligne fine sous les PV.
	var bas := HBoxContainer.new()
	bas.add_theme_constant_override("separation", 6)
	v.add_child(bas)
	var mo := _label("", 11, C_MORAL, "chiffres")
	mo.custom_minimum_size.x = 62
	bas.add_child(mo)
	var bm := _barre(3, C_MORAL)
	bm[0].max_value = 100
	bm[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bm[0].size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bas.add_child(bm[0])
	var bf: Array = []
	var fo: Label = null
	if not c.creature and c.camp == "heros" and not c.allie and not c.invocation and _creature_de(c) != null:
		var fl := HBoxContainer.new()
		fl.add_theme_constant_override("separation", 6)
		v.add_child(fl)
		fo = _label("", 11, C_FUSION, "chiffres")
		fo.custom_minimum_size.x = 62
		fl.add_child(fo)
		bf = _barre(3, C_FUSION)
		bf[0].max_value = float(_cfg_fusion().get("max", 100))
		bf[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bf[0].size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fl.add_child(bf[0])
	# Altérations : une icône par effet, le chiffre dessus, tout le détail au survol (sur la ligne du nom).
	var effets := HBoxContainer.new()
	effets.add_theme_constant_override("separation", 3)
	haut.add_child(effets)
	haut.move_child(effets, haut.get_child_count() - 2)
	_cartes[c] = {"panneau": p, "style": style, "barre": b[0], "remplissage": b[1], "pv": pv, "effets": effets,
		"moral": bm[0], "moral_txt": mo}
	if fo:
		_cartes[c].fusion = bf[0]
		_cartes[c].fusion_txt = fo
	return p


## Refait les icônes d'altérations d'une carte, seulement si quelque chose a changé.
func _maj_alterations(boite: Container, c, taille: int) -> void:
	var moral: String = c.etat_moral() if c.vivant() else "normal"
	var sig := Alterations.signature(c.effets, moral)
	if str(boite.get_meta("signature", "#")) == sig:
		return
	boite.set_meta("signature", sig)
	for x in boite.get_children():
		x.queue_free()
	for g in Alterations.groupes(c.effets, moral):
		boite.add_child(Alterations.case(g, taille))
	boite.visible = boite.get_child_count() > 0 or boite is HBoxContainer


## Les mêmes icônes au-dessus du nom flottant (combattant actif et cible), avec leur chiffre :
## la rangée 2D est dessinée dans un petit SubViewport affiché par un Sprite3D tourné vers la caméra.
func _maj_alterations_3d(c) -> void:
	if c.noeud == null or c.etiquette == null:
		return
	var moral: String = c.etat_moral() if c.vivant() else "normal"
	var sig := Alterations.signature(c.effets, moral)
	var sp: Sprite3D = c.etiquette.get_node_or_null("Alterations")
	if sp != null and str(sp.get_meta("signature", "#")) == sig:
		return
	if sp == null:
		var vp := SubViewport.new()
		vp.name = "Vue"
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.gui_disable_input = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		sp = Sprite3D.new()
		sp.name = "Alterations"
		sp.add_child(vp)
		sp.texture = vp.get_texture()
		sp.pixel_size = 0.0075
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.no_depth_test = true
		sp.render_priority = 2
		sp.offset = Vector2(0, 0)
		sp.position.y = 0.36
		c.etiquette.add_child(sp)
	sp.set_meta("signature", sig)
	var vue: SubViewport = sp.get_node("Vue")
	for x in vue.get_children():
		x.free()
	var gs := Alterations.groupes(c.effets, moral)
	sp.visible = not gs.is_empty()
	if gs.is_empty():
		return
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	for g in gs:
		h.add_child(Alterations.case(g, 40))
	vue.add_child(h)
	vue.size = Vector2i(gs.size() * 44 + 8, 52)
	h.position = Vector2(4, 6)
	vue.render_target_update_mode = SubViewport.UPDATE_ONCE


func _maj_interface() -> void:
	for c in combattants:
		# Étiquette 3D : nom, PV, effets.
		if c.etiquette:
			c.etiquette.text = c.nom
			_maj_alterations_3d(c)
			# Seulement le combattant qui agit et la cible visée : à huit, les noms se chevauchaient.
			c.etiquette.visible = c.vivant() and (c == _actif or c == _cible_actuelle)
		var carte: Dictionary = _cartes.get(c, {})
		if carte.is_empty():
			continue
		var ratio := float(c.pv) / float(c.pv_max)
		var barre: ProgressBar = carte.barre
		create_tween().tween_property(barre, "value", float(c.pv), 0.25)
		(carte.remplissage as StyleBoxFlat).bg_color = _couleur_pv(ratio)
		(carte.pv as Label).text = "%d / %d" % [c.pv, c.pv_max]
		if carte.has("moral"):
			(carte.moral as ProgressBar).value = c.moral
			(carte.moral_txt as Label).text = ("Moral %d" if not carte.get("ennemi", false) and (carte.moral_txt as Label).custom_minimum_size.x > 40 else "%d") % int(round(c.moral))
		if carte.has("fusion"):
			var fu: float = float(_jauge_fusion.get(str(c.id), 0.0))
			var en_fusion := _fusions.has(str(c.id))
			(carte.fusion as ProgressBar).value = (carte.fusion as ProgressBar).max_value if en_fusion else fu
			(carte.fusion_txt as Label).text = str(_fusions[str(c.id)].nom) if en_fusion else ("Fusion prête" if fu >= (carte.fusion as ProgressBar).max_value else "Fusion %d %%" % int(fu))
		_maj_alterations(carte.effets, c, 20 if carte.get("ennemi", false) else (18 if c.creature else 22))
		var style: StyleBoxFlat = carte.style
		var actif: bool = c == _actif and not _fini
		style.bg_color = Color(C_ALLIE, 0.12 if actif else 0.0)
		style.border_width_left = 3 if actif else 0
		style.border_color = C_ALLIE
		(carte.panneau as Control).modulate = Color(1, 1, 1, 1.0 if c.vivant() else 0.4)
	if _zone_info:
		var groupe: String = Donnees.entree("groupes", "groupes", Partie.combat_groupe).get("nom", "Rencontre")
		_zone_info.text = "%s · tour %d" % [groupe, maxi(_nb_tours, 1)]
	if _cible_panneau:
		_maj_cible(_cible_actuelle)


func _texte_moral(etat: String) -> String:
	return {"normal": "serein", "ebranle": "Ébranlé", "panique": "Panique"}.get(etat, etat)


## Initiales d'un jeton d'ordre : « K », « Ro » pour une créature, « É·A » pour l'éclaireur A.
var _miniatures := {}
var _rond: Shader


func _shader_rond() -> Shader:
	if _rond == null:
		_rond = Shader.new()
		_rond.code = "shader_type canvas_item;\nvoid fragment() { vec4 c = texture(TEXTURE, UV); float d = distance(UV, vec2(0.5)); c.a *= 1.0 - smoothstep(0.47, 0.5, d); COLOR = c; }"
	return _rond


## Une miniature par combattant, prise sur son propre modèle 3D (le visage d'un humain, la bête de trois quarts).
func _generer_miniatures(liste: Array = []) -> void:
	if Partie.simulation or DisplayServer.get_name() == "headless":
		return
	var vues: Array = []
	for c in (combattants if liste.is_empty() else liste):
		if c.noeud == null or not c.noeud.has_meta("modele"):
			continue
		var source: Node3D = c.noeud.get_meta("modele")
		var vp := SubViewport.new()
		vp.size = Vector2i(96, 96)
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var monde := Node3D.new()
		vp.add_child(monde)
		var copie := source.duplicate() as Node3D
		copie.position = Vector3.ZERO  # garde son orientation : il regarde le centre de l'arène
		var orn := copie.get_node_or_null("Evolution")
		if orn:
			copie.remove_child(orn)
			orn.free()
		for x in copie.find_children("*", "", true, false):
			if x is CPUParticles3D or x is Light3D or x is Label3D or (x is MeshInstance3D and x.mesh is TorusMesh):
				x.get_parent().remove_child(x)
				x.free()
		monde.add_child(copie)
		var anims := Personnages.animations_de(copie) if not c.noeud.has_meta("bete") else null
		if anims and anims.has_animation("Idle"):
			anims.play("Idle")
			anims.seek(0.4, true)
		var l1 := DirectionalLight3D.new()
		l1.rotation_degrees = Vector3(-30.0, 25.0, 0.0)
		monde.add_child(l1)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.75, 0.72, 0.8)
		env.environment.background_mode = Environment.BG_CLEAR_COLOR
		monde.add_child(env)
		var cam := Camera3D.new()
		monde.add_child(cam)
		var b := Modeles.englobant(copie)
		var haut := b.size.y
		# Il regarde vers le centre de l'arène : la caméra se place devant lui.
		var devant := Vector3(-signf(c.noeud.position.x), 0.0, 0.0)
		if devant == Vector3.ZERO:
			devant = Vector3.FORWARD
		var cote := devant.cross(Vector3.UP)
		if c.noeud.has_meta("bete"):
			# La tête de la bête est devant, en haut : on la prend de trois quarts.
			var long := maxf(b.size.x, b.size.z)
			var centre := b.get_center() + Vector3(0.0, b.size.y * 0.15, 0.0) + devant * long * 0.25
			var r := maxf(b.size.length() * 0.42, 0.25)
			cam.position = centre + devant * r * 0.85 + cote * r * 0.55 + Vector3.UP * r * 0.25
			cam.look_at(centre)
		else:
			# Le visage : le haut du modèle.
			var tete := Vector3(b.get_center().x, b.position.y + haut * 0.85, b.get_center().z)
			cam.position = tete + devant * maxf(haut * 0.36, 0.4)
			cam.look_at(tete)
			cam.fov = 40.0
		vues.append([c, vp])
	if vues.is_empty():
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for v in vues:
		var img: Image = v[1].get_texture().get_image()
		_miniatures[v[0]] = ImageTexture.create_from_image(img)
		v[1].queue_free()
	if _actif and liste.is_empty():
		_nb_tours -= 1
		if _actif.camp == "ennemis" and not _actif.gardien.is_empty():
			_echo_tours -= 1
		_maj_ordre(_actif)


func _initiales(c) -> String:
	var nom: String = c.nom
	var suffixe := ""
	if nom.length() > 2 and nom[nom.length() - 2] == " " and nom[nom.length() - 1] == nom[nom.length() - 1].to_upper():
		suffixe = nom[nom.length() - 1]
		nom = nom.left(nom.length() - 2)
	var t := nom.left(2) if c.creature else nom.left(1)
	return t + suffixe


## Ordre des tours au survol d'une compétence qui change le prochain tour du lanceur
## (compétence lourde, « jauge_lanceur ») : la barre montre l'ordre qu'on aurait APRÈS l'action.
var _ordre_titre: Label
var _ordre_apercu := false


func _apercu_ordre(c, comp: Dictionary) -> void:
	var delta := float(comp.get("jauge_lanceur", 0.0))
	if comp.get("lourde", false):
		delta -= 300.0 * (1.0 - clampf(float(c.speciaux.get("lourde_reduite", 0.0)), 0.0, 1.0))
	if is_zero_approx(delta) or c != _actif:
		_fin_apercu_ordre()
		return
	var garde: float = c.jauge
	c.jauge = delta
	_dessiner_ordre(_actif)
	c.jauge = garde
	_ordre_apercu = true
	if _ordre_titre:
		_ordre_titre.text = "SI %s" % str(comp.get("nom", "")).to_upper()
		_ordre_titre.add_theme_color_override("font_color", C_OR)


func _fin_apercu_ordre() -> void:
	if not _ordre_apercu:
		return
	_ordre_apercu = false
	if _ordre_titre:
		_ordre_titre.text = "ORDRE"
		_ordre_titre.remove_theme_color_override("font_color")
	if _actif:
		_dessiner_ordre(_actif)


func _process(_delta: float) -> void:
	# Le survol a quitté les compétences : la barre reprend l'ordre réel.
	if _ordre_apercu and _apercu_panneau and not _apercu_panneau.visible:
		_fin_apercu_ordre()


func _maj_ordre(actif) -> void:
	_nb_tours += 1
	if actif != null and actif.camp == "ennemis" and not actif.gardien.is_empty():
		_echo_tours += 1
	_ordre_apercu = false
	if _ordre_titre:
		_ordre_titre.text = "ORDRE"
		_ordre_titre.remove_theme_color_override("font_color")
	_dessiner_ordre(actif)


func _dessiner_ordre(actif) -> void:
	for enfant in _ordre_box.get_children():
		enfant.queue_free()
	var liste: Array = [actif]
	var vision := 7
	for x in combattants:
		if x.camp == "heros" and x.vivant():
			vision = maxi(vision, int(x.speciaux.get("vision", 0)) - 1)
	liste.append_array(_prevision_tours(vision))
	for i in liste.size():
		var c = liste[i]
		var est_actif := i == 0
		var cote: Color = C_ALLIE if c.camp == "heros" else C_ENNEMI
		var d := 46.0 if est_actif else 34.0
		var jeton := PanelContainer.new()
		jeton.custom_minimum_size = Vector2(d, d)
		jeton.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var s := StyleBoxFlat.new()
		s.bg_color = Color("1f2a36")
		s.border_color = cote
		s.set_border_width_all(3 if est_actif else 2)
		s.set_corner_radius_all(int(d / 2.0))
		s.anti_aliasing = true
		if est_actif:
			s.shadow_color = Color(cote, 0.55)
			s.shadow_size = 8
		jeton.add_theme_stylebox_override("panel", s)
		var mini: Texture2D = _miniatures.get(c, null)
		if mini:
			# Miniature du combattant, découpée en rond dans le jeton.
			var tr := TextureRect.new()
			tr.texture = mini
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.custom_minimum_size = Vector2(d - 6.0, d - 6.0)
			var m := ShaderMaterial.new()
			m.shader = _shader_rond()
			tr.material = m
			jeton.add_child(tr)
		else:
			var l := _label(_initiales(c), 17 if est_actif else 13, C_TEXTE, "chiffres")
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			jeton.add_child(l)
		jeton.tooltip_text = "%s · VIT %d" % [c.nom, int(c.stat("vitesse"))]
		_ordre_box.add_child(jeton)


func _ecrire(texte: String) -> void:
	_lignes_journal.append(texte)
	if _lignes_journal.size() > 5:
		_lignes_journal = _lignes_journal.slice(_lignes_journal.size() - 5)
	if _journal:
		# Le bandeau montre les deux dernières lignes, la plus récente en clair.
		var fin := _lignes_journal.slice(maxi(0, _lignes_journal.size() - 2))
		if fin.size() == 2:
			fin[0] = "[color=#%s]%s[/color]" % [Color(C_GRIS, 0.7).to_html(true), fin[0]]
		_journal.text = "[center]%s[/center]" % "\n".join(fin)


# --- Prévision (au-dessus de la liste d'actions) ---

func _apercu_ligne(cle: String, valeur: String, couleur: Color, pourquoi := "") -> void:
	_apercu_lignes.add_child(_label(cle, 13, C_GRIS))
	var v := _label(valeur, 16, couleur, "chiffres")
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_apercu_lignes.add_child(v)
	_apercu_lignes.add_child(_label(pourquoi, 12, C_GRIS, "chiffres"))


func _apercu_debut(comp: Dictionary, titre: String) -> void:
	_apercu_panneau.visible = true
	var e: String = comp.get("element", "neutre")
	var coul := _couleur_comp(comp)
	_apercu_style.border_color = coul
	_apercu_icone.texture = Icones.element(e, 18, coul)
	_apercu_titre.text = titre
	_apercu_titre.add_theme_color_override("font_color", coul.lightened(0.15) if e != "neutre" else C_TEXTE)
	for x in _apercu_lignes.get_children():
		_apercu_lignes.remove_child(x)
		x.queue_free()
	_apercu_desc.text = ""


## Compétence choisie, pas encore de cible : nature, puissance, portée et description.
func _apercu_competence(c, comp: Dictionary) -> void:
	_apercu_ordre(c, comp)
	_apercu_debut(comp, comp.nom)
	match comp.type:
		"degats":
			var magique: bool = comp.get("nature", "physique") == "magique"
			_apercu_ligne("Nature", "Magique" if magique else "Physique", C_TEXTE, "MAG contre RÉS" if magique else "ATQ contre DÉF")
			_apercu_ligne("Puissance", "×%s" % _virgule(float(comp.puissance)), C_TEXTE,
				"%s %d" % ["MAG" if magique else "ATQ", int(c.stat("magie" if magique else "attaque"))] if c else "")
		"soin":
			_apercu_ligne("Soin", "×%s" % _virgule(float(comp.puissance)), C_TEXTE, "MAG %d" % int(c.stat("magie")) if c else "")
		"capture":
			_apercu_ligne("Apprivoiser", "Bête sauvage", C_TEXTE, "plus elle est blessée, mieux c'est")
	# Toutes les règles chiffrées de la compétence (portée, effets, bonus…), rien à deviner.
	_apercu_desc.text = "\n".join(FicheCompetence.regles(comp)) + "\n" + str(comp.get("desc", ""))


## Compétence et cible : toucher, dégâts, critique, parade, avec d'où vient chaque chiffre.
func _apercu_cible(c, cible, comp: Dictionary, r: Dictionary) -> void:
	_apercu_debut(comp, "%s → %s" % [comp.nom, cible.nom])
	var coul := _couleur_comp(comp).lightened(0.15)
	match comp.type:
		"degats":
			if r.nourrit:
				_apercu_ligne("Effet", "+%d PV" % r.min, C_BUFF, "%s le nourrit" % Elements.nom(comp.element))
			else:
				_apercu_ligne("Toucher", "%d %%" % int(r.touche), C_TEXTE, "PRÉ %d − ESQ %d" % [int(c.stat("precision")), int(cible.stat("esquive"))])
				var pourquoi := "élément neutre"
				if comp.get("element", "neutre") != "neutre":
					pourquoi = "×%s %s" % [_virgule(r.mult), Elements.nom(comp.element)]
				_apercu_ligne("Dégâts", "%d–%d" % [r.min, r.max], coul, pourquoi)
				_apercu_ligne("Critique", "%d %%" % int(r.crit), C_TEXTE,
					"→ %d–%d" % [int(r.min * r.mult_crit), int(r.max * r.mult_crit)])
				if r.get("parade", 0.0) > 0.0:
					_apercu_ligne("Garde", "%d %%" % int(r.parade), C_DEBUFF, "dégâts divisés par deux" + (" (−%d %% par la masse)" % int(round(float(c.speciaux.garde_adverse) * 100.0)) if float(c.speciaux.get("garde_adverse", 0.0)) > 0.0 else ""))
				if float(r.get("allonge", 1.0)) < 1.0:
					_apercu_ligne("Allonge", "×%s" % _virgule(r.allonge), C_DEBUFF, "rangée arrière, la rangée avant est debout")
		"soin":
			_apercu_ligne("Soin", "+%d PV" % r.min, C_BUFF, "%d / %d PV" % [cible.pv, cible.pv_max])
		"capture":
			_apercu_ligne("Réussite", "%d %%" % int(round(r.touche)), C_BUFF if r.touche >= 50.0 else C_TEXTE,
				"PV perdus %d %%" % int(round(r.get("part_pv", 0.0) * 100.0)))
			_apercu_ligne("Sceau", "%+d" % int(r.get("bonus_sceau", 0)), C_TEXTE,
				"à mains nues" if str(r.get("sceau", "")) == "" else str(Donnees.entree("objets", "objets", str(r.sceau)).get("nom", "")))
			if str(r.get("refus", "")) != "":
				_apercu_ligne("Refus", "0 %", C_DEBUFF, str(r.refus))
		"effet":
			for e in comp.get("effets", []):
				_apercu_ligne("Effet", Combattant.texte_effet(e), C_BUFF if float(e.get("valeur", 0.0)) >= 0.0 else C_DEBUFF)
	_apercu_desc.text = "%s : calcul complet" % Controles.touche("carte")


## Attente du combat. Si l'arène a quitté l'arbre (retour au monde, menu, outil), la coroutine
## s'arrête ici pour de bon : elle attend un retour qui ne vient pas et meurt avec l'arène.
## Mêmes paramètres que SceneTree.create_timer (ignore_time_scale sert pendant le ralenti des coups).
func _attendre(secondes: float, toujours := true, physique := false, sans_echelle := false) -> void:
	if not is_inside_tree():
		await tree_entered
		return
	await get_tree().create_timer(secondes, toujours, physique, sans_echelle).timeout
	if not is_inside_tree():
		await tree_entered
