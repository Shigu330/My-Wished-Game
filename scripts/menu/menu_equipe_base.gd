extends CanvasLayer
## Menu Équipe, couche 1 : constantes, variables et petits outils d'affichage communs (SUIVI P-47).
## Le menu est découpé en couches qui s'étendent l'une l'autre, comme l'arène :
## menu_equipe_base → menu_equipe_codex → menu_equipe_objets → menu_equipe_voies → menu_equipe_stats
## → menu_equipe_fiche → menu_equipe (ouverture, onglets, navigation). Une couche n'appelle que ce qui est
## défini dans sa couche ou au-dessous ; les rares appels vers le haut passent par un « talon » vide, ici,
## redéfini dans la couche du dessus. Ce fichier ne se charge pas seul : la scène et les tests chargent menu_equipe.gd.
## Menu Équipe (maquette « Fiche de personnage » de la Charte du Reliquaire).
## À gauche les héros, chacun suivi de sa créature ; au centre le portrait (élément, rangée,
## alignement, expérience) ; à droite l'onglet choisi :
## - Statistiques : les 12 stats avec leur origine (base, équipement, bonus, total) et le détail
##   de la stat choisie ;
## - Compétences ; Créature (évolution, parts d'éléments) ; Pacte (choix et alignement).
## L'onglet Équipement arrivera avec les Voies.

signal ferme

const FicheCompetence := preload("res://scripts/systeme/fiche_competence.gd")
const EffetsSpeciaux := preload("res://scripts/systeme/effets_speciaux.gd")
const Alignement := preload("res://scripts/systeme/alignement.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Charte := preload("res://scripts/systeme/charte.gd")
const Icones := preload("res://scripts/interface/icones.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const Combattant := preload("res://scripts/combat/combattant.gd")
const Creature := preload("res://scripts/creatures/creature.gd")
const Controles := preload("res://scripts/systeme/controles.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const Voies := preload("res://scripts/systeme/voies.gd")
const Portrait3D := preload("res://scripts/interface/portrait_3d.gd")
const Infobulle := preload("res://scripts/interface/infobulle.gd")
const Qualite := preload("res://scripts/systeme/qualite.gd")
const AutoEquiper := preload("res://scripts/systeme/auto_equiper.gd")
const Alterations := preload("res://scripts/interface/alterations.gd")
const Sons := preload("res://scripts/systeme/sons.gd")

const ONGLETS := ["Statistiques", "Compétences", "Évolution", "Voies", "Équipement", "Pacte", "Réserve", "Sac", "Journal", "Codex"]
## Une même fiche pour les héros et les créatures : mêmes deux premiers onglets, puis ce qui leur est propre.
## L'onglet Apparence est retiré (P-222, décision de jonathan du 05/12) : les modèles des héros ne montrent pas ces
## choix. Les choix déjà faits restent dans la sauvegarde (Partie.apparence_heros) ; le nom se change toujours (Renommer).
const FICHE_HEROS := ["Statistiques", "Compétences", "Voies", "Équipement", "Pacte"]
const FICHE_CREATURE := ["Statistiques", "Compétences", "Évolution", "Équipement"]
## Onglets communs au groupe : ils prennent toute la largeur.
const GROUPE := ["Réserve", "Sac", "Journal", "Codex"]

## Ce que veut dire chaque stat, pour la ligne de détail.
const SENS := {
	"pv_max": "Points de vie. À 0, le personnage est hors de combat.",
	"attaque": "Force des attaques physiques, comparée à la DÉF de la cible.",
	"defense": "Réduit les dégâts physiques : ×30 / (30 + DÉF).",
	"magie": "Force des sorts et des soins, comparée à la RÉS de la cible.",
	"resistance": "Réduit les dégâts magiques : ×30 / (30 + RÉS).",
	"vitesse": "Remplit la jauge de tour : chaque instant, jauge + VIT, on joue à 1 000.",
	"precision": "Chance de toucher = Précision − Esquive de la cible (5 à 100 %).",
	"esquive": "Retirée à la Précision de l'attaquant.",
	"parade": "Garde : chance de diviser par deux les dégâts d'un coup, quel qu'il soit (40 % au plus).",
	"critique": "Chance de coup critique.",
	"degats_crit": "Dégâts en plus sur un critique.",
	"volonte": "Protège le Moral : perte réelle = perte × 100 / (100 + VOL).",
}

var _c := {}           # cles (id héros ou "creature_<id>") -> combattant
var _ordre: Array = [] # [{cle, nom, niveau, creature, id_heros}]
var _sel := ""
var _echange := ""     # compétence du répertoire qui attend l'active qu'elle remplace (créature, P-79)
var _onglet := 0
var _stat_sel := "pv_max"
## Ouverture depuis le menu pause : onglet de départ (nom dans ONGLETS) et sélection d'une créature.
var onglet_depart := ""
var creature_d_abord := false
## Si renseigné : la fiche ouverte au départ (id d'un héros, ou « creature_<id> »).
var selection_depart := ""
var _titre: Label

var _liste: VBoxContainer
var _onglets: HBoxContainer
var _portrait: VBoxContainer
var _contenu: VBoxContainer
var _detail: RichTextLabel
var _panneau_liste: Control
var _panneau_portrait: Control
var _aide: Label

## Titre de la barre selon l'onglet : on sait toujours où l'on est.
const TITRES := {"Statistiques": "Équipe", "Compétences": "Équipe", "Évolution": "Équipe", "Voies": "Équipe", "Équipement": "Équipe",
	"Pacte": "Équipe", "Réserve": "Réserve", "Sac": "Sac", "Journal": "Journal", "Codex": "Codex"}

const Personnages := preload("res://scripts/monde/personnages.gd")


## Familles de stats (comme les fiches des grands RPG) : une couleur et une icône par stat.
const FAMILLES_STATS := [
	["VITALITÉ", "#f29a8f", ["pv_max"]],
	["ATTAQUE", "#e2b85a", ["attaque", "magie", "precision", "critique", "degats_crit"]],
	["DÉFENSE", "#9fe3e0", ["defense", "resistance", "esquive", "parade"]],
	["RYTHME ET ESPRIT", "#b89cf5", ["vitesse", "volonte"]],
]

## Largeur des colonnes chiffrées (stat, jauge, base, équip., bonus, total, amél.) : ratios d'étirement.
const COLONNES_STATS := [1.7, 1.5, 0.8, 0.8, 0.8, 1.0, 0.9]

var _emplacement_choisi := ""

## La proposition d'auto-équiper en attente de validation (vide : pas d'aperçu).
var _auto_apercu := {}

## Catégories du sac (sous-onglets), comme les sacs des grands RPG.
const SOUS_SAC := ["Tout", "Combat", "Équipement", "Matériaux", "Quête"]

var _sac_sous := "Tout"

## L'objet sur lequel garder le curseur après une action.
var _sac_garder := ""

## Le menu d'actions ouvert (PopupMenu) et ses actions, dans l'ordre de ses lignes.
var _menu_sac: PopupMenu = null

var _actions_menu: Array = []

## Sous-onglets du journal : chacun range une sorte de notes. Rien n'indique où aller :
## le journal garde ce que le héros a vu, entendu et accepté.
const SOUS_JOURNAL := ["Quêtes", "Chasses", "Empire", "Rumeurs", "Gravures", "Dialogues"]

var _journal_sous := "Quêtes"

const ROLES_CODEX := {"degats": "dégâts", "tank": "rempart", "soin": "soutien", "soutien": "soutien", "controle": "contrôle"}

## Codex : bestiaire façon Pokédex (grille, puis une fiche par animal), adversaires, éléments, règles.
## À la dure : un animal jamais vu reste « ??? » ; ses stats, compétences et éveils se lisent une fois apprivoisé.
var _codex_fiche := ""

var _codex_vue := "Résumé"

var _codex_filtre := "tous"

const VUES_CODEX := ["Résumé", "Stats", "Éveils", "Compétences"]

const REGLES_CODEX := [
	["Toucher", "Chance de toucher = PRÉ de l'attaquant − ESQ de la cible (+ bonus de la compétence), entre 5 % et 100 %. Le pourcentage affiché est le vrai : aucun dé caché."],
	["Dégâts", "Puissance × ATQ (ou MAG) × 2 × 30 / (30 + DÉF (ou RÉS)) × élément, puis ±5 % de hasard. Plus la défense monte, moins chaque point compte."],
	["Critique", "Chance = CRIT de l'attaquant. Un critique multiplie les dégâts par 1 + DÉG. CRIT / 100 et fait perdre 5 de moral à la cible."],
	["Garde", "Contre tout coup qui touche : chance = GARDE de la cible (40 % au plus) de diviser les dégâts par deux."],
	["Réactions", "Un coup d'élément laisse sa trace 2 tours (icône à la couleur de l'élément : Mouillé pour l'Eau, Imprégné sinon). Le second élément d'une paire déclenche la réaction et efface la trace. Vent + Feu, Brasier : 50 % des dégâts du coup à chaque autre ennemi de la rangée. Vent + Eau, Orage : un éclair de Foudre (puissance 0,9). Eau + Feu, Vapeur : Précision −15 pour tous, 2 tours. Eau + Flore, Floraison : l'ennemi perd son prochain tour ; sur un allié soigné, +6 % des PV par tour pendant 3 tours. Foudre + Eau, Électrocution : Foudre (puissance 0,7) sur tous les mouillés, alliés compris. Feu + Flore, Incendie : brûlure de 3 % des PV, +2 % à chaque tour, 4 tours. Une créature de forme Alliée déclenche seule la réaction de ses deux éléments, une fois tous les 3 de ses tours."],
	["Statuts", "Sommeil : ne joue pas, un coup le réveille. Paralysie : 50 % de chances de perdre chaque tour. Confusion : 40 % de chances qu'une attaque frappe n'importe qui, alliés compris. Silence : ni sort (magique), ni soin, ni chant ou effet ; restent les coups physiques et les actions de base. Aveuglé : Précision −30 %. Le Remède retire tous les statuts."],
	["Alignement", "Jauge de −100 (Chaos) à +100 (Bon), Neutre entre −39 et +39. Chaos : chaque compétence de face Chaos donne de l'Emprise (1 × 100 / (100 + VOL)) ; à 25, 50 et 75, une Marque au choix parmi deux (bonus fort et défaut) ; à 100, Possédé (ATQ et MAG +20 %, 10 % de chances par tour d'agir seul). Un Rite de purification (un caché par étage) retire 25 d'Emprise. Bon : un Serment à +40, +70 et +100, bonus tant que sa règle est tenue, perdu 3 combats s'il est rompu. Neutre : pertes de Moral −10 %, une face Bon ou Chaos par combat, toutes les stats +5 % entre −20 et +20. Marchands : Bon −10 % et Offrandes, Neutre revente 40 %, Chaos Marché noir au poste de l'Empire."],
	["Niveau des ennemis", "Au-dessus de chaque ennemi, dans le monde comme en combat : son nom et son niveau, toujours affichés. Les niveaux sont ceux du combat qui suivrait avec l'équipe d'aujourd'hui (une bête affaiblie ou élite change vraiment de niveau). Couleur et marque selon l'écart avec le niveau de l'équipe (moyenne de vos créatures) : ▲▲ rouge, bien plus fort (+6 niveaux ou plus) ; ▲ orange, plus fort (+3 à +5) ; blanc, égal (−2 à +2) ; ▼ gris-bleu, plus faible (−3 ou moins). Un rang vaut 3 niveaux."],
	["Butin", "Après une victoire, chaque ennemi a une vraie chance de laisser une pièce d'équipement : 12 % pour un ennemi normal (Commune 70 %, Soignée 25 %, Rare 5 %), 100 % pour l'élite d'un groupe sévère (Soignée 55 %, Rare 35 %, Épique 10 %), une Épique garantie pour un gardien. Persévérance : chaque combat sans pièce ajoute +2 points à la chance d'un ennemi normal, jusqu'à ce qu'une pièce tombe. Le niveau des pièces suit l'étage. Soignée : stats ×1,1 et 1 affixe ; Rare : ×1,2 et 2 affixes ; Épique : ×1,3 et 3 affixes, tirés entre 50 et 100 % du plafond."],
	["Familles d'armes", "Épée : PRÉ +5. Hache (2 mains) : Perforation 15 %, PRÉ −5. Masse : Garde de la cible −30 % contre ses coups. Lance (2 mains) : ses coups au corps à corps atteignent la rangée arrière, à ×0,75. Dague : CRIT +8. Arc (2 mains) : atteint la rangée arrière sans malus. Bâton (2 mains) : soins +10 %. Focus (main gauche) : dégâts de son élément +10 %. Instrument : bonus lancés +1 tour. Armures : Légère DÉF ×0,7, RÉS ×1,1, ESQ +2 ; Lourde DÉF ×1,4, RÉS ×0,8, VIT −5 % par pièce. Hors de sa Voie, une pièce perd 15 % de ses stats ; le passif Maniement l'annule."],
	["Objets et recettes", "Utiliser un objet en combat prend le tour. Baume 30 % des PV, Grand baume 50 %, Élixir 100 % et Moral +20, Remède retire les effets négatifs, Bandage panse une Blessure grave, Sel de courage Moral +30 et sort de la Panique, Tonique une stat +20 % pendant 3 tours, Phénix de cendre ranime à 25 % des PV, Bombe d'élément : 12 × niveau d'objet de dégâts fixes sur une rangée, sans DÉF ni RÉS, avec la Boussole. Essence d'élément (butin : 2 % par ennemi, 15 % pour l'élite, sûre sur un gardien) : +5 points d'évolution à une créature. Recettes à la forge : Baume et Sceau simple pour tous, les autres par parchemin ; un Alchimiste double le résultat."],
	["Repousse", "Une créature ou un ennemi Flore regagne 5 % de ses PV max au début de chacun de ses tours. Les gardiens ont leur propre repousse, affichée à chaque tour."],
	["Jauge de tour", "Chaque instant, la jauge de chacun monte de sa VIT ; à 1000, il joue. Au départ, la jauge vaut VIT × 10. Passer garde la moitié de la jauge."],
	["Moral", "Il baisse quand un allié tombe (−15, −30 de plus pour la créature de son héros), sur un critique, et si son camp est moins nombreux. Sous 50 : ébranlé (−10 % aux stats). Sous 25 : panique, 30 % de chance de perdre son tour ; une bête sauvage tente de fuir."],
	["Fortune", "Chaque héros a 1 point de Fortune par combat, partagé avec sa créature. Il relance un jet raté, un critique subi, un apprivoisement manqué ou une panique. Le nouveau jet compte, même s'il est pire. Refuser garde le point."],
	["Apprivoiser", "Chance = 10 % + 50 % × la part de PV perdus, +10 % si la bête est ébranlée, +30 % si elle panique, + le sceau, entre 5 % et 95 %. Sceaux de Pacte : à mains nues −10, Sceau simple +0, Sceau tressé +15, Sceau royal +30, Sceau d'élément +25 sur une créature de cet élément. Le sceau est consommé, réussite ou non."],
	["Améliorations", "Chaque niveau gagné donne 3 points d'amélioration à dépenser dans l'onglet Statistiques. La n-ième amélioration d'une même stat coûte n points, moitié prix (arrondi au-dessus) si une de vos Voies au rang Initié ou plus compte cette stat. On peut tout rendre hors combat."],
	["Repos", "Les PV perdus restent d'un combat à l'autre. Un feu de camp, le sanctuaire ou un remède les rend. Après une défaite, tout le groupe se relève reposé."],
]


## Le code complet du menu, toutes couches réunies (pour les tests qui vérifient une ligne du menu, quelle que
## soit la couche où elle est rangée depuis le découpage P-47).
const COUCHES := ["menu_equipe_base", "menu_equipe_codex", "menu_equipe_objets", "menu_equipe_voies", "menu_equipe_stats",
	"menu_equipe_fiche", "menu_equipe"]


static func source_complete() -> String:
	var t := ""
	for c in COUCHES:
		t += FileAccess.get_file_as_string("res://scripts/menu/%s.gd" % c) + char(10)
	return t


# --- Talons : fonctions des couches du dessus appelées d'ici (corps vide, redéfinies plus haut) ---


## Talon : redéfini dans menu_equipe.gd.
func _choisir(cle: String) -> void:
	pass


## Talon : redéfini dans menu_equipe.gd.
func _entree() -> Dictionary:
	return {}


## Talon : redéfini dans menu_equipe_fiche.gd.
func _maj_portrait() -> void:
	pass


## Talon : redéfini dans menu_equipe_fiche.gd.
func _editeur_nom(actuel: String, origine: String, valider: Callable, annuler: Callable) -> Control:
	return null


## Talon : redéfini dans menu_equipe_fiche.gd.
func _renommer(e: Dictionary, n: String) -> String:
	return ""


## Talon : redéfini dans menu_equipe.gd.
func _rouvrir_sur(cle: String) -> void:
	pass


## Talon : redéfini dans menu_equipe.gd.
func _echanger(i_reserve: int, id_heros: String) -> void:
	pass


## Talon : redéfini dans menu_equipe.gd.
func _rouvrir(onglet: String) -> void:
	pass


## Talon : redéfini dans menu_equipe.gd.
func _maj_contenu() -> void:
	pass


## Talon : redéfini dans menu_equipe_voies.gd.
func _genre_competence(comp: Dictionary) -> String:
	return ""


## Talon : redéfini dans menu_equipe.gd.
func _recalculer(id: String) -> void:
	pass


## Talon : redéfini dans menu_equipe.gd.
func _rafraichir(id: String, garder := "") -> void:
	pass


## PV actuels hors combat : héros et créatures liées dans Partie.pv_manquants, créatures portées dans leur fiche.
func _pv(e: Dictionary, pv_max: int) -> int:
	if e.has("portee"):
		return clampi(pv_max - int(_c[e.cle].etat.get("pv_manquants", 0)), 0, pv_max)
	return Partie.pv_actuels(e.cle, pv_max)


## XP actuelle et XP du niveau suivant, héros ou créature.
func _xp(e: Dictionary) -> Vector2i:
	if e.creature:
		var etat: Dictionary = _c[e.cle].etat
		return Vector2i(int(etat.xp), Creature.xp_pour_niveau_suivant(int(etat.niveau)))
	var ve := Voies.etat(str(e.id_heros))
	return Vector2i(int(ve.get("xp", 0)), Voies.xp_pour_niveau_suivant(int(ve.get("niveau", 1))))


func _couleur_pv(ratio: float) -> Color:
	return Color("7fcf8a") if ratio > 0.5 else (Color("e0b45a") if ratio > 0.25 else Color("e06a5a"))


func _barre(ratio: float, couleur: Color, hauteur: int) -> Control:
	var g := Control.new()
	g.custom_minimum_size.y = hauteur
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.draw.connect(func():
		g.draw_rect(Rect2(Vector2.ZERO, g.size), Color("0b1117"))
		g.draw_rect(Rect2(Vector2.ZERO, Vector2(g.size.x * clampf(ratio, 0.0, 1.0), g.size.y)), couleur))
	return g


## Une jauge titrée du portrait : « PV       77 / 202 » puis la barre.
func _jauge(titre: String, droite: String, ratio: float, couleur: Color) -> void:
	var l := HBoxContainer.new()
	_portrait.add_child(l)
	var la := _label(titre, 12, Charte.couleur("brume"), "chiffres")
	la.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_child(la)
	l.add_child(_label(droite, 14, Charte.couleur("ivoire"), "chiffres"))
	_portrait.add_child(_barre(ratio, couleur, 6))


func _label(texte: String, taille: int, couleur: Color, police := "texte") -> Label:
	return Charte.libelle(texte, taille, couleur, police)


## Cadrage (02/12) : un bloc qui défile en hauteur, pour qu'une colonne longue (liste des héros, portrait)
## ne donne pas au menu une hauteur minimale plus grande que la fenêtre.
func _defilement_vertical(contenu: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	s.follow_focus = true
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(contenu)
	return s


## Hauteur du bas de page : environ un cinquième de la zone visible (entre 96 et 220), pour qu'il reste
## toujours entièrement à l'écran ; au-delà, son texte défile (et l'infobulle de la ligne le montre en entier).
func _ajuster_detail() -> void:
	if _detail == null or not is_inside_tree():
		return
	var h := get_viewport().get_visible_rect().size.y
	_detail.custom_minimum_size.y = clampf(h * 0.2, 96.0, 220.0)


## Effets de la rangée, en clair (mêmes règles que regles.gd et arene_regles.gd).
## « creature » : le même effet, dit pour la créature (elle a sa propre rangée depuis le 02/12).
static func texte_formation(rangee: String, creature := false) -> String:
	if creature:
		if rangee == "arriere":
			return "Arrière : les coups au corps à corps ne l'atteignent pas tant qu'un allié debout tient la rangée avant (sauf allonge : lance, arc, qui frappent à 100 % ou moins selon l'arme)."
		return "Avant : elle protège la rangée arrière des coups au corps à corps, mais tous les coups l'atteignent."
	if rangee == "arriere":
		return "Arrière : les coups au corps à corps ne t'atteignent pas tant qu'un allié debout tient la rangée avant (sauf allonge : lance, arc, qui frappent à 100 % ou moins selon l'arme). Ta créature a sa propre rangée (sur sa fiche)."
	return "Avant : tu protèges la rangée arrière des coups au corps à corps, mais tous les coups t'atteignent. Ta créature a sa propre rangée (sur sa fiche)."


## État sauvegardé d'une créature de la fiche (liée ou portée), {} pour un héros.
func _etat_creature(e: Dictionary) -> Dictionary:
	if e.has("reserve"):
		return Partie.reserve[int(e.reserve)]
	if not e.creature:
		return {}
	if e.has("portee"):
		return Partie.portees[int(e.portee)]
	return Partie.creature(str(e.id_heros))


func _nom_actuel(e: Dictionary) -> String:
	var etat := _etat_creature(e)
	if e.creature or e.has("reserve"):
		return str(etat.get("nom_donne", ""))
	return str(Partie.etat_heros(str(e.cle)).get("nom", ""))


func _nom_de_base(e: Dictionary) -> String:
	if e.creature or e.has("reserve"):
		return Creature.nom_espece(_etat_creature(e))
	return Partie.nom_origine(str(e.cle))


func _bouton_lien(texte: String, cle: String) -> Button:
	var bt := Button.new()
	bt.text = texte + "  →"
	bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
	bt.add_theme_font_size_override("font_size", 14)
	bt.add_theme_color_override("font_color", Charte.couleur("cristal"))
	bt.pressed.connect(func(): _aller_a(cle))
	return bt


## Choisit un personnage en gardant l'onglet, et met le focus sur sa carte.
func _aller_a(cle: String) -> void:
	_choisir(cle)
	for b in _liste.get_children():
		if b is Button and b.get_meta("cle", "") == cle:
			b.grab_focus.call_deferred()


func _txt(s: String, v: float, signe := false) -> String:
	var plate: bool = s in Combattant.STATS_PLATES
	var t := ("%+d" % int(round(v))) if signe else ("%d" % int(round(v)))
	return t + (" %" if plate else "")


## Première lettre en majuscule, le reste tel quel (capitalize() met une majuscule à chaque mot).
static func _maj1(t: String) -> String:
	return t.left(1).to_upper() + t.substr(1) if t != "" else t


## Une ligne cliquable (style des lignes de stats) : texte à gauche, valeur à droite.
func _bouton_ligne(texte: String, droite: String, couleur: Color, action: Callable, survol: Callable, icone: Texture2D = null,
		texte_bb := "", filet := Color(0, 0, 0, 0)) -> Button:
	var bt := Button.new()
	Infobulle.sur_bouton(bt, texte_bb, filet)
	# Partout ailleurs, l'infobulle reprend le détail de la ligne (demande de jonathan du 02/12).
	if texte_bb == "":
		Infobulle.dynamique(bt, func(): return _detail.text)
	bt.focus_mode = Control.FOCUS_ALL
	bt.custom_minimum_size.y = 32
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.border_width_bottom = 1
	normal.border_color = Color("1f2a35")
	var on := normal.duplicate() as StyleBoxFlat
	on.bg_color = Color(Charte.couleur("cristal"), 0.10)
	on.border_width_left = 3
	on.border_color = Charte.couleur("cristal")
	bt.add_theme_stylebox_override("normal", normal)
	for etat in ["focus", "hover", "pressed"]:
		bt.add_theme_stylebox_override(etat, on)
	bt.focus_entered.connect(survol)
	bt.focus_entered.connect(func(): Sons.jouer("ui_deplacer", 0.0))
	bt.mouse_entered.connect(func(): bt.grab_focus())
	bt.pressed.connect(func(): Sons.jouer("ui_valider", 0.0))
	bt.pressed.connect(action)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -8
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bt.add_child(h)
	if icone:
		var ic := TextureRect.new()
		ic.texture = icone
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		if icone.get_width() > 32:
			# Icône peinte (objet) : réduite à la hauteur de la ligne.
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = Vector2(28, 28)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(ic)
	var g := _label(texte, 16, couleur)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.clip_text = true
	h.add_child(g)
	var dr := _label(droite, 14, Charte.couleur("brume"), "chiffres")
	dr.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(dr)
	return bt


func _titre_section(t: String) -> void:
	_contenu.add_child(_espace(6))
	_contenu.add_child(_label(t, 12, Charte.couleur("brume"), "chiffres"))


func _heros_sel() -> String:
	var e := _entree()
	if e.is_empty() or e.creature:
		return ""
	return str(e.id_heros)


## Catégorie d'un objet : Combat (utilisable en combat), Équipement (pièce), Quête, ou Matériaux (le reste).
static func categorie_sac(id: String) -> String:
	var o := Donnees.entree("objets", "objets", id)
	if o.get("quete", false):
		return "Quête"
	if o.has("equipement"):
		return "Équipement"
	if o.get("combat", false):
		return "Combat"
	return "Matériaux"


func _sans_bb(t: String) -> String:
	var r := RegEx.new()
	r.compile("\\[[^\\]]*\\]")
	return r.sub(t, "", true)


func _texte_long(t: String, taille := 14, couleur := Color.WHITE) -> void:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.add_theme_font_size_override("normal_font_size", taille)
	l.add_theme_color_override("default_color", couleur if couleur != Color.WHITE else Charte.couleur("ivoire"))
	l.text = t
	_contenu.add_child(l)


## Un multiplicateur d'élément lisible (SUIVI P-96) : « ×2 », « ×1,5 », « ×0,5 », ou « le soigne » quand le coup
## le soigne au lieu de le blesser (multiplicateur négatif). Virgule décimale, jamais « ×-1,0 ».
static func texte_mult(m: float) -> String:
	if m < 0.0:
		return "le soigne"
	var t := ("%.2f" % m).rstrip("0").rstrip(".")
	return "×" + t.replace(".", ",")


## Faiblesses et résistances en court, séparées : « Craint Feu ×2 · Résiste Eau ×0,5 · Flore le soigne ».
static func faiblesses_courtes(els: Array) -> String:
	var a := affinites(els)
	var t: PackedStringArray = []
	if not a.craint.is_empty():
		t.append("Craint " + ", ".join(a.craint))
	if not a.resiste.is_empty():
		t.append("Résiste " + ", ".join(a.resiste))
	return " · ".join(t)


## Ce qu'un adversaire craint (dégâts reçus × plus de 1) et ce à quoi il résiste (moins de 1, ou soigné).
static func affinites(els: Array) -> Dictionary:
	var craint: PackedStringArray = []
	var resiste: PackedStringArray = []
	for att in ["feu", "vent", "foudre", "eau", "flore", "terre", "faune"]:
		var m := Elements.multiplicateur(att, els)
		if m > 1.0:
			craint.append("%s %s" % [Elements.nom(att), texte_mult(m)])
		elif m < 1.0:
			resiste.append("%s %s" % [Elements.nom(att), texte_mult(m)])
	return {"craint": craint, "resiste": resiste}


func _espace_l(l: int) -> Control:
	var e := Control.new()
	e.custom_minimum_size = Vector2(l, 0)
	return e


func _espace(h: int) -> Control:
	var e := Control.new()
	e.custom_minimum_size = Vector2(0, h)
	return e
