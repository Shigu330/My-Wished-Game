extends "res://scripts/monde/zone_base.gd"
## Poste impérial : un camp d'éclaireurs près d'une veine de cristal (formes provisoires).
## Garde à l'entrée (ou brèche dans la palissade pour se faufiler), le sergent Dabrel et son loup,
## le 2e Appelé prisonnier, la lettre, et le choix sur le sort de Dabrel.

const ROUTE := "res://scenes/zones/route.tscn"
const PACTE := "res://scenes/pacte/pacte.tscn"
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const Quetes := preload("res://scripts/systeme/quetes.gd")
const CENTRE := Vector3(0.0, 0.0, -4.0)
const CAGE := Vector3(9.0, 0.0, -9.0)
## La porte de la Montée, dans l'écorce de la racine maîtresse (au sud-ouest du camp).
## Tournée vers l'est-nord-est : la caméra (au sud du héros) la voit de biais, sans passer dans le tronc.
const PORTE := Vector3(-17.3, 0.0, 24.1)


func _init() -> void:
	couleur_sol = Color(0.40, 0.44, 0.30)
	vie = {"herbes": 380, "fleurs": 14, "papillons": 1, "betes": 2, "oiseaux": 2,
		"couleur_herbe": Color(0.42, 0.44, 0.34), "couleur_feuillage_2": Color(0.45, 0.45, 0.43),
		# Aux abords du Poste rôdent des loups gris, attirés par les restes du camp.
		"faune_sol": [["loup_gris", "predateur", 5, 7]],
		"faune_air": [["milan_noir", "predateur", 3, 5], ["chouette_effraie", "neutre", 3, 6]]}
	points_arrivee["depart"] = Vector3(-25.0, 1.0, 0.0)
	points_arrivee["depuis_route"] = Vector3(-25.0, 1.0, 0.0)
	points_arrivee["depuis_montee"] = PORTE + Vector3(4.0, 1.0, -4.0)
	# Au sud, la palissade de l'Empire coupe le chemin du hameau.
	bords_fermes = ["sud"]
	# Le sergent battu : la cage, la lettre et son sort apparaissent.
	rebatir_apres = ["poste_dabrel"]


func _construire_decor() -> void:
	var tronc_mat := _materiau(Color(0.36, 0.27, 0.20))
	var cendre_mat := _materiau(Color(0.47, 0.47, 0.45))
	var feuille_mat := _materiau(Color(0.30, 0.42, 0.26))
	var bois_mat := _materiau(Color(0.30, 0.22, 0.15))
	var toile_mat := _materiau(Color(0.62, 0.16, 0.20))
	var fer_mat := _materiau(Color(0.18, 0.18, 0.20))

	# Le chemin arrive de la route à l'ouest, contourne le camp jusqu'à l'entrée gardée au sud ;
	# une branche descend vers la porte de la Montée, dans la racine maîtresse.
	var chemin := Color(0.58, 0.48, 0.34)
	_ajouter_bande(Vector3(-24.0, 0.0, 0.0), Vector2(12.0, 4.0), chemin)
	_ajouter_bande(Vector3(-18.0, 0.0, 5.0), Vector2(4.0, 14.0), chemin)
	_ajouter_bande(Vector3(-9.0, 0.0, 10.0), Vector2(22.0, 4.0), chemin)
	_ajouter_bande(Vector3(0.0, 0.0, 7.5), Vector2(4.0, 5.0), chemin)
	_ajouter_bande(Vector3(-11.0, 0.0, 17.0), Vector2(4.0, 10.0), chemin)
	_ajouter_bande(Vector3(-13.0, 0.0, 22.5), Vector2(6.0, 3.0), chemin)
	_ajouter_bande(CENTRE, Vector2(18.0, 16.0), Color(0.46, 0.40, 0.30))
	_palissade_sud(bois_mat)
	_porte_montee()

	# Palissade : un anneau de pieux, ouvert au sud (entrée gardée) et à l'ouest (brèche discrète).
	# Avec le modèle du catalogue (P-173), des tronçons de palissade relient les pieux voisins ; chaque pieu garde
	# sa collision, et les pieux en cylindres ne restent qu'en repli sans modèle.
	var avec_palissade := Modeles.existe("palissade")
	var precedent := Vector3.INF
	for i in 41:
		var a := TAU * i / 40.0
		var p := CENTRE + Vector3(cos(a) * 12.0, 0.0, sin(a) * 9.5)
		var ouvert: bool = (absf(p.x - CENTRE.x) < 2.2 and p.z > CENTRE.z) or (absf(p.z - CENTRE.z) < 1.2 and p.x < CENTRE.x)
		if avec_palissade and not ouvert and precedent != Vector3.INF:
			_cloture("palissade", precedent, p, {"hauteur": 2.2})
		precedent = Vector3.INF if ouvert else p
	for i in 40:
		var a := TAU * i / 40.0
		var p := CENTRE + Vector3(cos(a) * 12.0, 0.0, sin(a) * 9.5)
		var vers_sud: bool = absf(p.x - CENTRE.x) < 2.2 and p.z > CENTRE.z
		var breche: bool = absf(p.z - CENTRE.z) < 1.2 and p.x < CENTRE.x
		if vers_sud or breche:
			continue
		var pieu := StaticBody3D.new()
		pieu.position = p
		if not avec_palissade:
			pieu.set_meta("repli", "palissade")
			var m := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.12
			c.bottom_radius = 0.2
			c.height = 2.6
			c.material = bois_mat
			m.mesh = c
			m.position.y = 1.3
			pieu.add_child(m)
		var col := CollisionShape3D.new()
		var f := CylinderShape3D.new()
		f.radius = 0.55
		f.height = 2.6
		col.shape = f
		col.position.y = 1.3
		pieu.add_child(col)
		add_child(pieu)
		_marquer_bati(p, Vector2(0.9, 0.9), Color(0.30, 0.22, 0.15), true)

	# Tentes rouges de l'Empire.
	for p in [CENTRE + Vector3(-6, 0, -4), CENTRE + Vector3(-5, 0, 3), CENTRE + Vector3(5, 0, 3)]:
		# Vraie tente, teinte du rouge de l'Empire.
		var vraie := _batiment("tente", p, atan2(-(p - CENTRE).x, -(p - CENTRE).z), Color(0.62, 0.16, 0.20), {"teinte": [0.85, 0.26, 0.26], "hauteur": 2.6})
		if vraie:
			vraie.set_meta("tente", true)
			continue
		# Tente de secours (modèle absent) : solide elle aussi, elle cache le héros aux rondes (SUIVI P-106).
		var corps_tente := StaticBody3D.new()
		corps_tente.set_meta("tente", true)
		corps_tente.position = p
		var tente := MeshInstance3D.new()
		var pr := PrismMesh.new()
		pr.size = Vector3(3.2, 2.2, 3.0)
		pr.material = toile_mat
		tente.mesh = pr
		tente.position.y = 1.1
		corps_tente.add_child(tente)
		var forme_tente := CollisionShape3D.new()
		var boite_tente := BoxShape3D.new()
		boite_tente.size = Vector3(2.9, 2.2, 2.7)
		forme_tente.shape = boite_tente
		forme_tente.position.y = 1.1
		corps_tente.add_child(forme_tente)
		add_child(corps_tente)
		_marquer_bati(p, Vector2(3.2, 3.0), Color(0.62, 0.16, 0.20))
	# Bannière : celle du catalogue (P-173), teinte du rouge de l'Empire ; le mât et le drapeau en boîtes en repli.
	if not _poser("banniere", CENTRE + Vector3(0.0, 0.0, -7.0), 0.0, {"hauteur": 4.0, "teinte": [0.85, 0.26, 0.26]}):
		_banniere_simple(fer_mat, toile_mat)

	# Caisses de cristal volé, et la veine de cristal au nord.
	var cristal := StandardMaterial3D.new()
	cristal.albedo_color = Color(0.62, 0.89, 0.88)
	cristal.emission_enabled = true
	cristal.emission = Color(0.62, 0.89, 0.88)
	cristal.emission_energy_multiplier = 1.4
	# Le feu du camp, les torches, les tonneaux et les rondins des éclaireurs.
	_poser("feu", CENTRE + Vector3(-1.5, 0.0, 1.0))
	for k in 3:
		var a := TAU * k / 3.0 + 0.4
		_poser("rondin", CENTRE + Vector3(-1.5, 0.0, 1.0) + Vector3(cos(a), 0.0, sin(a)) * 1.6, a + PI / 2.0)
	_poser("marmite", CENTRE + Vector3(-1.5, 0.0, 2.9), 0.0)
	for p in [CENTRE + Vector3(-2.3, 0, 8.6), CENTRE + Vector3(2.3, 0, 8.6), CENTRE + Vector3(-3.0, 0, -6.5), CENTRE + Vector3(3.0, 0, -6.5)]:
		_poser("torche", p)
	for k in 3:
		_poser("tonneau", CENTRE + Vector3(-8.5 + k * 0.9, 0.0, -1.0 + (k % 2) * 0.6), k)
	_poser("sac_a_dos", CENTRE + Vector3(-4.2, 0.0, 1.0), 0.7)
	# Les caisses de cristal : on peut y prendre un gros éclat (celui que veut Bastien),
	# sous le nez du sergent s'il est encore là.
	_nom_recoltable("poste_eclat", "eclat_brut", CENTRE + Vector3(5.0, 0.0, -3.6), 1.4)
	if not Quetes.ramasse("poste_eclat"):
		var ref := {}
		ref.lieu = _ajouter_lieu("Caisses de cristal", PackedStringArray(), CENTRE + Vector3(5.0, 0.0, -3.6), "E : prendre un éclat", func():
			await Quetes.ramasser(self, "poste_eclat", "eclat_brut", 1, "Les caisses débordent d'éclats bruts, arrachés au cœur de la tour. Tu en glisses un gros dans ton sac.")
			ref.lieu.queue_free(), 0.0)
	_poser("piege", CENTRE + Vector3(-13.5, 0.0, 1.8), 0.0)
	_poser("pelle", CENTRE + Vector3(-7.0, 0.0, -6.2), 0.3)
	for i in 5:
		if _poser("caisse", CENTRE + Vector3(4.0 + (i % 3) * 1.0, (i / 3) * 0.8, -5.0), (i % 2) * 0.3):
			continue
		var caisse := MeshInstance3D.new()
		var bc := BoxMesh.new()
		bc.size = Vector3(0.9, 0.7, 0.9)
		bc.material = bois_mat
		caisse.mesh = bc
		caisse.position = CENTRE + Vector3(4.0 + (i % 3) * 1.0, 0.35 + (i / 3) * 0.7, -5.0)
		add_child(caisse)
	for i in 7:
		var eclat := MeshInstance3D.new()
		var pe := PrismMesh.new()
		pe.size = Vector3(0.5, 1.0 + (i % 3) * 0.4, 0.5)
		pe.material = cristal
		eclat.mesh = pe
		eclat.position = Vector3(-9.0 + i * 3.0 + (2.0 if i >= 3 else 0.0), 0.6, -18.0 + (i % 2) * 0.8)
		eclat.rotation.z = (i % 3 - 1) * 0.3
		add_child(eclat)

	# Arbres gris autour : le camp aspire le cristal, le bois meurt.
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 2024
	for i in 30:
		var pos := Vector3(hasard.randf_range(-27.0, 27.0), 0.0, hasard.randf_range(-27.0, 27.0))
		if Vector2(pos.x - CENTRE.x, (pos.z - CENTRE.z) * 1.25).length() < 15.0 or sur_chemin(pos, 1.5) or pos.z > 26.0:
			continue
		_ajouter_arbre(pos, hasard.randf_range(0.9, 1.5), tronc_mat, cendre_mat if hasard.randf() < 0.75 else feuille_mat)

	var dabrel_battu: bool = "poste_dabrel" in Partie.ennemis_vaincus
	_ajouter_ennemi("poste_garde", CENTRE + Vector3(0.0, 0.0, 10.5), "garde_poste")
	_ajouter_ennemi("poste_dabrel", CENTRE + Vector3(0.0, 0.0, -4.0), "sergent_dabrel")
	if not dabrel_battu:
		_rondes()

	# Le 2e Appelé, en cage.
	_cage()
	var prisonnier := _prochain_appele()
	if not Partie.drapeaux.get("appele_delivre", false) and prisonnier != "":
		var nom_p := Partie.nom_heros(str(prisonnier))
		var titre_p := "%s, %s" % [nom_p, "prisonnière" if prisonnier in APPELEES else "prisonnier"]
		if not dabrel_battu:
			_ajouter_pnj(titre_p, PackedStringArray(_lignes_prisonnier(prisonnier) + [
				"C'est le sergent Dabrel qui a la clé. Il dort à côté de ses caisses de cristal.",
				"Les rondes ne regardent que devant elles. Par la brèche, à l'ouest, en passant dans leur dos, tu pourrais le prendre par surprise.",
			]), CAGE, Color(0.5, 0.6, 0.75), 0.0, Personnages.apparence_combattant(prisonnier))
		else:
			_ajouter_pnj(titre_p, PackedStringArray([
				"La clé du sergent tourne dans la serrure. La cage s'ouvre.",
			]), CAGE, Color(0.5, 0.6, 0.75), 0.0, Personnages.apparence_combattant(prisonnier),
				"E : ouvrir la cage", func(): _delivrer(prisonnier))

	# Une pierre des bâtisseurs, à demi enterrée au nord du camp, hors de la palissade.
	_gravure("poste", CENTRE + Vector3(-4.0, 0.0, -13.5), 0.2)
	if dabrel_battu:
		# Le coffre du sergent : sa solde, et un bouclier pris à l'Empire.
		_coffre("poste_dabrel", CENTRE + Vector3(-4.6, 0.0, -6.6), {"bouclier_cercle": 1, "eclats": 60}, 0.3)
		# La lettre, sur la table du sergent.
		var lettre_lue: bool = Partie.drapeaux.get("lettre_poste", false)
		_objet_a_lire("table", CENTRE + Vector3(-2.0, 0.0, -6.3))
		_ajouter_lieu("Table du sergent", PackedStringArray([
			"Une lettre scellée d'un aigle, adressée au sergent Dabrel.",
			"« Le cristal de cette tour suffira pour l'hiver. Ne traînez pas : la tour suivante est plus riche, et la Légate s'impatiente. »",
			"La tour suivante ? Il y aurait donc d'autres tours… et l'Empire vient d'ailleurs.",
		]), CENTRE + Vector3(-2.0, 0.0, -6.0), "E : lire la lettre" if not lettre_lue else "E : relire la lettre",
			func(): Partie.drapeaux["lettre_poste"] = true, 1.7)
		# Le Marché noir : un intendant de l'Empire qui vend sous le manteau, à qui penche vers le Chaos.
		# À côté de la tente rouge, pas dedans (vu en jeu par jonathan le 30/11, SUIVI P-61).
		_marche_noir(CENTRE + Vector3(8.2, 0.0, 2.2))
		if not Partie.drapeaux.has("sort_dabrel"):
			_ajouter_pnj("Sergent Dabrel", PackedStringArray([
				"Dabrel est à genoux, sans arme. Son loup gronde, attaché à un pieu.",
				"« Tuez-moi ou laissez-moi partir, mais décidez-vous. »",
			]), CENTRE + Vector3(1.5, 0.0, -6.6), Color(0.65, 0.18, 0.22), 0.0, "dabrel",
				"E : décider de son sort", _sort_dabrel)

	_ajouter_passage(Vector3(-28.5, 1.0, 0.0), Vector3(2.0, 2.0, 5.0), ROUTE, "depuis_poste", "Route marchande")
	# La porte de la Montée : enchaînée par l'Empire tant que le sergent tient le camp.
	var vers_porte := (PORTE - coeur_centre()).normalized()
	if dabrel_battu:
		_ajouter_passage(PORTE + vers_porte * 0.9 + Vector3(0.0, 1.0, 0.0), Vector3(2.5, 2.0, 2.5), Partie.ZONES.get("montee", ""), "depuis_poste", "La Montée")
	else:
		_ajouter_lieu("Porte de la racine", PackedStringArray([
			"Une porte taillée dans l'écorce de la racine maîtresse. Des chaînes impériales la ferment, avec un gros cadenas.",
			"Le sergent du camp doit avoir la clé.",
		]), PORTE + vers_porte * 1.6, "E : examiner", Callable(), 4.8)


## Appelées : le texte s'accorde au féminin.
const APPELEES := ["kael", "lys"]


## Ce que dit l'Appelé en cage, avec sa voix à lui ou à elle.
func _lignes_prisonnier(id: String) -> Array:
	match id:
		"aren":
			return ["Hé ! Par ici, et doucement : les rondes passent toutes les deux minutes, je les ai comptées.",
				"Les pierres m'ont appelé cette nuit. J'ai pris le chemin du Cercle par le bois, pour être prudent. Ils m'attendaient dans le bois."]
		"kael":
			return ["Enfin quelqu'un ! Sors-moi de là, j'ai une dette à régler avec ces aigles.",
				"Les pierres m'ont appelée cette nuit. Trois éclaireurs m'ont prise sur le chemin du Cercle. Il leur en a fallu trois, note bien."]
		"sena":
			return ["Tu viens de Souchebrune ? Approche, je ne mords pas. Eux non plus, d'ailleurs, ils se contentent de compter.",
				"Les pierres m'ont appelé cette nuit. Les éclaireurs m'ont pris pendant que je recopiais une inscription sur une borne. Ça valait presque le coup."]
		"lys":
			return ["Oh… tu es là. Tu n'as rien ? Pardon, c'est la première chose que je demande à tout le monde.",
				"Les pierres m'ont appelée cette nuit. Les éclaireurs m'ont prise sur le chemin du Cercle. Il y en a un qui boite : je lui ai dit comment bander sa cheville. Il n'a pas écouté."]
	return ["Hé ! Par ici ! Tu viens de Souchebrune, toi aussi ?",
		"Les pierres m'ont appelé cette nuit, mais les éclaireurs m'ont pris sur le chemin du Cercle."]


## Centre de la racine maîtresse, vu du Poste (même hors étage, pour tester la zone seule).
# --- Infiltration : deux rondes dans le camp ---

const Ronde := preload("res://scripts/monde/ronde.gd")

## Repéré par une ronde ou entré de force : plus de surprise possible jusqu'au prochain passage.
var _repere := false


func _rondes() -> void:
	var chemins := {
		# Le long de la palissade ouest, devant la brèche.
		"poste_ronde_1": [Vector3(-8.5, 0.0, -5.5), Vector3(-8.5, 0.0, 5.0)],
		# Autour du feu, entre les tentes et le sergent.
		"poste_ronde_2": [Vector3(-3.5, 0.0, -1.5), Vector3(3.5, 0.0, -1.5), Vector3(3.5, 0.0, 5.5), Vector3(-3.5, 0.0, 5.5)],
	}
	for id in chemins:
		if id in Partie.ennemis_vaincus:
			continue
		var r := Node3D.new()
		r.set_script(Ronde)
		r.zone = self
		r.id_rencontre = id
		r.groupe = "ronde_poste"
		r.apparence = Personnages.apparence_combattant("eclaireur_imperial")
		r.points = chemins[id].map(func(p): return CENTRE + p)
		add_child(r)
		carte.append({"type": "ennemi", "noeud": r, "texte": "Ronde impériale", "sauvage": false})


func heros_repere() -> void:
	_repere = true


## Le sergent, surpris si personne n'a vu le héros (rondes évitées, garde de l'entrée contournée).
func surprise_contre(id: String) -> bool:
	if id == "poste_garde":
		_repere = true
		return false
	return id == "poste_dabrel" and not _repere


func coeur_centre() -> Vector3:
	return coeur_local if coeur_local.x != INF else Vector3(-30.0, 0.0, 30.0)


## Repli sans modèle : le mât de fer et le drapeau rouge en boîtes.
func _banniere_simple(fer_mat: Material, toile_mat: Material) -> void:
	var repere := Node3D.new()
	repere.set_meta("repli", "banniere")
	add_child(repere)
	var mat_b := MeshInstance3D.new()
	var mb := BoxMesh.new()
	mb.size = Vector3(0.12, 4.0, 0.12)
	mb.material = fer_mat
	mat_b.mesh = mb
	mat_b.position = CENTRE + Vector3(0.0, 2.0, -7.0)
	add_child(mat_b)
	var drapeau := MeshInstance3D.new()
	var md := BoxMesh.new()
	md.size = Vector3(1.4, 1.0, 0.05)
	md.material = toile_mat
	drapeau.mesh = md
	drapeau.position = CENTRE + Vector3(0.75, 3.4, -7.0)
	add_child(drapeau)


## Palissade de pieux le long du bord sud : on ne passe pas au hameau par ici.
func _palissade_sud(bois_mat: Material) -> void:
	var x := coeur_centre().x + 15.5
	# Avec le modèle du catalogue (P-173) : des tronçons de palissade ; le mur invisible reste la collision.
	if _cloture("palissade", Vector3(x - 0.2, 0.0, 29.3), Vector3(30.0, 0.0, 29.3), {"hauteur": 2.8}) > 0:
		x = 30.0
	while x < 30.0:
		var pieu := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.1
		c.bottom_radius = 0.18
		c.height = 2.8 + 0.4 * sin(x * 3.1)
		c.material = bois_mat
		pieu.mesh = c
		pieu.position = Vector3(x, c.height / 2.0, 29.3)
		add_child(pieu)
		x += 0.45
	var mur := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(30.0 - (coeur_centre().x + 15.0), 4.0, 1.0)
	col.shape = b
	mur.position = Vector3((30.0 + coeur_centre().x + 15.0) / 2.0, 2.0, 29.3)
	mur.add_child(col)
	add_child(mur)
	_marquer_bati(mur.position, Vector2(b.size.x, 0.6), Color(0.30, 0.22, 0.15))


## La porte dans l'écorce, tournée vers le camp.
func _porte_montee() -> void:
	var vers := (PORTE - coeur_centre()).normalized()
	var cadre := MeshInstance3D.new()
	var bc := BoxMesh.new()
	bc.size = Vector3(3.6, 4.4, 0.6)
	bc.material = _materiau(Color(0.26, 0.19, 0.13))
	cadre.mesh = bc
	cadre.position = PORTE + Vector3(0.0, 2.2, 0.0)
	cadre.look_at_from_position(cadre.position, cadre.position + vers, Vector3.UP)
	add_child(cadre)
	var noir := MeshInstance3D.new()
	var bn := BoxMesh.new()
	bn.size = Vector3(2.6, 3.6, 0.3)
	bn.material = _materiau(Color(0.06, 0.05, 0.04), false)
	noir.mesh = bn
	noir.position = PORTE + vers * 0.25 + Vector3(0.0, 1.8, 0.0)
	noir.look_at_from_position(noir.position, noir.position + vers, Vector3.UP)
	add_child(noir)
	# é19 : la porte de racines Meshy (face vers +Z) tournée vers le camp, à la place du cadre et du vide noir.
	var angle := atan2(vers.x, vers.z)
	var porte := _modele_ajuste("porte_racine", self, PORTE, angle, Vector3(3.6, 4.4, 0.0))
	if porte:
		cadre.visible = false
		noir.visible = false
	if not "poste_dabrel" in Partie.ennemis_vaincus:
		# é19 : les chaînes et le cadenas Meshy, en croix devant la porte (repli : deux barres).
		var profondeur: float = 0.3
		if porte:
			profondeur = (porte.get_meta("taille") as Vector3).z * porte.scale.z / 2.0
		var chaines := _modele_ajuste("chaines_cadenas", self, PORTE + vers * (profondeur + 0.08) + Vector3(0.0, 0.5, 0.0),
			angle, Vector3(3.0, 3.0, 0.0))
		var fer := _materiau(Color(0.20, 0.20, 0.22))
		for k in (0 if chaines else 2):
			var chaine := MeshInstance3D.new()
			var bch := BoxMesh.new()
			bch.size = Vector3(3.4, 0.18, 0.18)
			bch.material = fer
			chaine.mesh = bch
			chaine.position = PORTE + vers * 0.5 + Vector3(0.0, 1.2 + k * 1.2, 0.0)
			chaine.look_at_from_position(chaine.position, chaine.position + vers, Vector3.UP)
			chaine.rotate_object_local(Vector3.FORWARD, 0.35 if k == 0 else -0.35)
			add_child(chaine)
	_marquer_bati(PORTE, Vector2(2.0, 2.0), Color(0.62, 0.89, 0.88), true)


## Premier Appelé de l'équipe de départ qui n'est pas encore dans l'équipe ("" s'il n'y en a plus).
func _prochain_appele() -> String:
	var eq := Partie.equipe_active()
	for id in Donnees.valeur("groupes", "equipe_depart", []):
		if not str(id) in eq:
			return str(id)
	return ""


func _cage() -> void:
	# La cage du catalogue (P-173), à la taille d'un homme debout ; les barreaux en cylindres en repli.
	if _poser("cage", CAGE, 0.0, {"hauteur": 2.4, "centrer": true}):
		return
	var repere := Node3D.new()
	repere.set_meta("repli", "cage")
	add_child(repere)
	var fer := _materiau(Color(0.2, 0.2, 0.22))
	for i in 8:
		var a := TAU * i / 8.0
		var barreau := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.05
		c.bottom_radius = 0.05
		c.height = 2.2
		c.material = fer
		barreau.mesh = c
		barreau.position = CAGE + Vector3(cos(a) * 1.1, 1.1, sin(a) * 1.1)
		add_child(barreau)


func _delivrer(id: String) -> void:
	Partie.drapeaux["appele_delivre"] = true
	var nom_p := Partie.nom_heros(str(id))
	var boite = get_tree().get_first_node_in_group("boite_dialogue")
	if Partie.mode_solo == "seul":
		boite.ouvrir(nom_p, PackedStringArray([
			"Merci. Sans toi, j'aurais fini dans leurs mines.",
			"Mais je sens que ma route est ailleurs : les pierres m'appellent plus haut. Nous nous reverrons dans la tour.",
			"Bonne chance avec la Mère-Racine.",
		]))
		Partie.sauver(chemin_scene(), heros.global_position)
		recharger()
		return
	boite.ouvrir(nom_p, PackedStringArray([
		"Merci ! Je m'appelle %s. Les pierres du Cercle m'ont %s, moi aussi." % [nom_p, "appelée" if id in APPELEES else "appelé"],
		"Mon pacte n'est pas scellé… Attends. Tu sens ? Au loin, une pierre du Cercle s'allume pour moi.",
	]))
	await boite.termine
	Partie.equipe = Partie.equipe_active().duplicate()
	Partie.equipe.append(id)
	Journal.info("%s rejoint l'équipe." % nom_p)
	Partie.retour_pacte = chemin_scene()
	Partie.sauver(chemin_scene(), heros.global_position)
	get_tree().change_scene_to_file.call_deferred(PACTE)


## Le dilemme du Poste : épargner, interroger ou livrer Dabrel à son loup.
func _sort_dabrel() -> void:
	var i := await BoiteChoix.demander(self, "Le sort du sergent Dabrel",
		"Dabrel est vaincu et désarmé. Ses éclaireurs ont fui. Son loup de cendre tire sur sa chaîne en grondant : il n'aime pas son maître.",
		[
			{"texte": "L'épargner", "detail": "On le laisse partir, sans arme. · Alignement : Bon +15"},
			{"texte": "L'interroger", "detail": "Prisonnier au hameau : il dit ce qu'il sait, et donne sa carte des coffres de l'Empire. · Alignement : 0"},
			{"texte": "Le livrer à son loup", "detail": "Le loup de cendre se retourne contre lui, puis te suit. Dressé à la guerre, il penche déjà vers le Feu. · Alignement : Chaos −15"},
		])
	var sorts := ["epargne", "interroge", "livre"]
	var deltas := [15, 0, -15]
	for id in Partie.equipe_active():
		Partie.choix_heros(str(id), "sort_dabrel", sorts[i], deltas[i])
	Partie.drapeaux["sort_dabrel"] = sorts[i]
	var boite = get_tree().get_first_node_in_group("boite_dialogue")
	match i:
		0:
			boite.ouvrir("Sergent Dabrel", PackedStringArray([
				"« …Vous êtes de drôles d'ennemis. Je n'oublierai pas. »",
				"Il s'enfonce dans le bois gris, sans se retourner.",
			]))
		1:
			Partie.ajouter_objet("carte_dabrel")
			boite.ouvrir("Sergent Dabrel", PackedStringArray([
				"« Le chemin de la Montée ? Il passe dans la racine maîtresse. Trois paliers, et la vieille bête tout en haut. »",
				"« Elle ne vous laissera pas passer. Elle ne laisse passer personne. » Ysolde l'emmènera au hameau.",
				"Dans sa sacoche, une carte pliée en huit : les caches de l'Empire, marquées d'un aigle, jusqu'aux Bassins.",
				"Reçu : Carte du sergent (les coffres non ouverts des deux premiers étages apparaissent sur ta carte).",
			]))
		2:
			var loup: Dictionary = load("res://scripts/creatures/creature.gd").nouvelle("loup_gris")
			if not loup.is_empty():
				loup.niveau = 5
				loup.surnom = "Loup de cendre"
				loup.points = {"feu": 10.0}
				Partie.capturer(loup)
			boite.ouvrir("Loup de cendre", PackedStringArray([
				"Le loup brise sa chaîne. Dabrel s'enfuit en hurlant dans le bois, le loup sur les talons…",
				"Un peu plus tard, la bête revient seule, et vient s'asseoir à tes pieds. Elle rejoint ta réserve.",
			]))
	await boite.termine
	Partie.sauver(chemin_scene(), heros.global_position)
	recharger()
