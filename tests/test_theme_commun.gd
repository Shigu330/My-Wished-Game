## Thème d'interface commun (plan studio é15 ; audit du 03/12, I-2 et I-3 ; SUIVI P-205) :
##   - les couleurs de l'arène viennent de la charte (donnees/charte.json) et suivent le contraste élevé ;
##   - la taille de référence de l'interface (1280 × 720) est réglée à un seul endroit, une seule fois ;
##   - (I-1) les styles de texte communs à plusieurs écrans sont des variantes du thème commun.
## Lancer : godot --headless --path . -s tests/test_theme_commun.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, Options.sans_ecriture).
extends SceneTree

const Charte := preload("res://scripts/systeme/charte.gd")
const Options := preload("res://scripts/systeme/options.gd")

var ok := 0
var echecs: PackedStringArray = []


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


static func scripts(dossier: String) -> PackedStringArray:
	var l: PackedStringArray = []
	for f in DirAccess.get_files_at(dossier):
		if f.ends_with(".gd"):
			l.append(dossier.path_join(f))
	for d in DirAccess.get_directories_at(dossier):
		l.append_array(scripts(dossier.path_join(d)))
	return l


func arene_couleurs() -> Dictionary:
	var a = load("res://scripts/combat/arene.gd").new()
	var r := {"or": a.C_OR, "gris": a.C_GRIS, "fond": a.C_FOND, "texte": a.C_TEXTE, "allie": a.C_ALLIE, "ennemi": a.C_ENNEMI,
		"buff": a.C_BUFF, "debuff": a.C_DEBUFF, "fusion": a.C_FUSION, "moral": a.C_MORAL, "or_pale": a.C_OR_PALE}
	a.free()
	return r


func lumiere(c: Color) -> float:
	return c.get_luminance()


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	Options.sans_ecriture = true
	var contraste_avant = Options.valeur("contraste_eleve", false)

	# I-2 : plus aucune couleur écrite en dur pour l'arène.
	var base := FileAccess.get_file_as_string("res://scripts/combat/arene_base.gd")
	var en_dur := RegEx.create_from_string("const C_[A-Z_]+ := Color\\(").search_all(base)
	verifier("L'arène n'a plus de couleur d'interface écrite en dur", en_dur.is_empty(), "%d constantes" % en_dur.size())
	var charte: Dictionary = load("res://scripts/systeme/donnees.gd").valeur("charte", "couleurs", {})
	verifier("La charte donne les couleurs de l'arène (bonus, malus, fusion comprises)",
		["or", "or_pale", "ivoire", "brume", "cristal", "empire", "moral", "bonus", "malus", "fusion", "pierre", "pierre_claire"].all(func(k): return charte.has(k)))

	Options.changer("contraste_eleve", false)
	var normal := arene_couleurs()
	verifier("En mode normal, l'arène a les couleurs de la charte", normal.or == Charte.couleur("or") and normal.gris == Charte.couleur("brume")
		and normal.allie == Charte.couleur("cristal") and normal.ennemi == Charte.couleur("empire") and normal.buff == Charte.couleur("bonus")
		and normal.debuff == Charte.couleur("malus") and normal.fusion == Charte.couleur("fusion"), str(normal))
	verifier("Les couleurs de l'arène sont celles d'avant (rien ne change à l'écran en mode normal)",
		normal.or.to_html(false) == "c9a961" and normal.gris.to_html(false) == "93a0ab" and normal.texte.to_html(false) == "ece6d6"
		and normal.allie.to_html(false) == "9fe3e0" and normal.ennemi.to_html(false) == "d9505e" and normal.buff.to_html(false) == "9ee6b0"
		and normal.debuff.to_html(false) == "f29a8f" and normal.fusion.to_html(false) == "54d8f2" and normal.moral.to_html(false) == "e2b85a"
		and normal.fond.to_html(false).left(6) == "161f29")

	Options.changer("contraste_eleve", true)
	var fort := arene_couleurs()
	verifier("Contraste élevé en combat : textes secondaires plus clairs, fonds plus sombres",
		lumiere(fort.gris) > lumiere(normal.gris) + 0.1 and lumiere(fort.fond) < lumiere(normal.fond), "%s → %s, %s → %s" % [normal.gris, fort.gris, normal.fond, fort.fond])
	Options.changer("contraste_eleve", contraste_avant)

	# I-3 : la taille de référence vit à un seul endroit.
	var endroits: PackedStringArray = []
	for f in scripts("res://scripts"):
		if FileAccess.get_file_as_string(f).contains("content_scale_size"):
			endroits.append(f.get_file())
	verifier("La taille de référence de l'interface est réglée à un seul endroit (charte.gd)", endroits == PackedStringArray(["charte.gd"]), str(endroits))
	verifier("Elle vaut 1280 × 720", Charte.TAILLE_ECRAN == Vector2i(1280, 720))
	var outils := FileAccess.get_file_as_string("res://scripts/systeme/outils.gd")
	var i_once := outils.find("if instance != null and is_instance_valid(instance):")
	var i_regle := outils.find("regler_ecran(arbre.root)")
	verifier("Outils.installer la pose une seule fois, au lancement", i_once >= 0 and i_regle > i_once)
	var fenetre := Window.new()
	Charte.regler_ecran(fenetre)
	verifier("regler_ecran agrandit l'interface avec la fenêtre (étirement des contrôles, rapport élargi)",
		fenetre.content_scale_size == Vector2i(1280, 720) and fenetre.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		and fenetre.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND)
	fenetre.free()

	# I-1 (lot 2) : les styles de texte communs sont des variantes du thème, avec les valeurs de la charte.
	var th := Charte.theme()
	var attendu := {"TitreEcran": ["titre_sc", 28, "or"], "TitreFenetre": ["titre_sc", 26, "or"], "TitreSection": ["titre", 20, "or_pale"],
		"Note": ["texte", 15, "brume"], "Aide": ["texte", 14, "brume"]}
	var racine := Control.new()
	racine.theme = th
	root.add_child(racine)
	var faux: PackedStringArray = []
	var etiquettes := {}
	for nom in attendu:
		var l := Label.new()
		l.theme_type_variation = nom
		racine.add_child(l)
		etiquettes[nom] = l
	var lib := Charte.libelle("x", 17, Charte.couleur("cristal"), "chiffres")
	racine.add_child(lib)
	await process_frame  # l'arbre n'est prêt qu'après la première image : le thème se lit alors
	for nom in attendu:
		var l: Label = etiquettes[nom]
		var a: Array = attendu[nom]
		if th.get_type_variation_base(nom) != &"Label" or l.get_theme_font("font") != Charte.police(a[0]) \
				or l.get_theme_font_size("font_size") != a[1] or l.get_theme_color("font_color") != Charte.couleur(a[2]):
			faux.append(nom)
	verifier("Les 5 variantes de texte du thème commun donnent la police, la taille et la couleur de la charte", faux.is_empty(), str(faux))
	verifier("Charte.libelle pose la police, la taille et la couleur demandées",
		lib.get_theme_font("font") == Charte.police("chiffres") and lib.get_theme_font_size("font_size") == 17 and lib.get_theme_color("font_color") == Charte.couleur("cristal"))
	racine.free()
	# Plus aucun écran ne réécrit à la main un titre commun ni l'étiquette commune.
	var trio := RegEx.create_from_string("add_theme_font_override\\(\"font\", Charte\\.police\\(\"(titre_sc|titre)\"\\)\\)\\n\\t+[\\w.]+\\.add_theme_font_size_override\\(\"font_size\", (28|26|20)\\)\\n\\t+[\\w.]+\\.add_theme_color_override\\(\"font_color\", Charte\\.couleur\\(\"(or|or_pale)\"\\)\\)")
	var etiquette := "\tl.add_theme_font_override(\"font\", Charte.police(police))\n\tl.add_theme_font_size_override(\"font_size\", taille)\n\tl.add_theme_color_override(\"font_color\", couleur)"
	var recopies: PackedStringArray = []
	for f in scripts("res://scripts"):
		if f.get_file() == "charte.gd":
			continue
		var src := FileAccess.get_file_as_string(f)
		for m in trio.search_all(src):
			var cle := "%s/%s/%s" % [m.get_string(1), m.get_string(2), m.get_string(3)]
			if cle in ["titre_sc/28/or", "titre_sc/26/or", "titre/20/or_pale"]:
				recopies.append(f.get_file())
		if src.contains(etiquette):
			recopies.append(f.get_file() + " (étiquette)")
	verifier("Aucun écran ne réécrit un titre commun ou l'étiquette commune à la main", recopies.is_empty(), str(recopies))
	var notes := 0
	for f in ["res://scripts/menu/menu_pause.gd", "res://scripts/menu/ecran_retours.gd", "res://scripts/menu/menu_principal.gd", "res://scripts/systeme/boutique.gd", "res://scripts/systeme/forge.gd"]:
		var src := FileAccess.get_file_as_string(f)
		notes += src.count('theme_type_variation = &"Note"') + src.count('theme_type_variation = &"Aide"')
	verifier("Les notes et l'aide des touches (pause, avis, menu principal, boutique, forge) prennent leur variante", notes == 5, str(notes))

	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
