extends CanvasLayer
## Éditeur de données en jeu (F4).
## À gauche : les fichiers de donnees/ et leurs entrées (données de base + mods).
## À droite : l'entrée en JSON. « Appliquer » l'enregistre dans le mod
## user://mods/editeur_en_jeu, puis recharge les données : le changement vaut
## pour le prochain combat et reste après fermeture du jeu.

signal ferme

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Elements := preload("res://scripts/combat/elements.gd")

const DOSSIER_MOD := "user://mods/editeur_en_jeu"
const C_FOND := Color(0.06, 0.05, 0.08, 0.96)
const C_BRONZE := Color(0.56, 0.43, 0.25)
const C_OR := Color(0.93, 0.76, 0.42)
const C_GRIS := Color(0.62, 0.59, 0.66)

var _arbre: Tree
var _texte: TextEdit
var _titre: Label
var _info: Label
var _nouvel_id: LineEdit
## Sélection : {fichier, section, id} ; id vide = toute la section.
var _sel := {}


func _ready() -> void:
	layer = 101
	var fond := ColorRect.new()
	fond.color = Color(0, 0, 0, 0.55)
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 40.0
	p.offset_top = 30.0
	p.offset_right = -40.0
	p.offset_bottom = -30.0
	var s := StyleBoxFlat.new()
	s.bg_color = C_FOND
	s.border_color = C_BRONZE
	s.set_border_width_all(2)
	s.set_corner_radius_all(6)
	s.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", s)
	add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	p.add_child(col)

	var entete := Label.new()
	entete.text = "Éditeur de données  ·  les changements sont gardés dans le mod « editeur_en_jeu »  ·  Échap ou F4 pour fermer"
	entete.add_theme_color_override("font_color", C_OR)
	col.add_child(entete)

	var division := HSplitContainer.new()
	division.size_flags_vertical = Control.SIZE_EXPAND_FILL
	division.split_offset = 300
	col.add_child(division)
	_arbre = Tree.new()
	_arbre.hide_root = true
	_arbre.custom_minimum_size.x = 260
	_arbre.item_selected.connect(_sur_selection)
	division.add_child(_arbre)

	var droite := VBoxContainer.new()
	droite.add_theme_constant_override("separation", 6)
	division.add_child(droite)
	_titre = Label.new()
	_titre.add_theme_color_override("font_color", C_OR)
	droite.add_child(_titre)
	_texte = TextEdit.new()
	_texte.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_texte.add_theme_font_size_override("font_size", 14)
	droite.add_child(_texte)
	_info = Label.new()
	_info.add_theme_color_override("font_color", C_GRIS)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	droite.add_child(_info)

	var boutons := HBoxContainer.new()
	boutons.add_theme_constant_override("separation", 8)
	droite.add_child(boutons)
	_bouton(boutons, "Appliquer et garder", _appliquer)
	_bouton(boutons, "Annuler les changements non appliqués", _afficher_selection)
	_nouvel_id = LineEdit.new()
	_nouvel_id.placeholder_text = "nouvel_identifiant"
	_nouvel_id.custom_minimum_size.x = 180
	boutons.add_child(_nouvel_id)
	_bouton(boutons, "Dupliquer sous ce nom", _dupliquer)
	var espace := Control.new()
	espace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boutons.add_child(espace)
	_bouton(boutons, "Effacer toutes mes modifs", _tout_effacer)
	_bouton(boutons, "Fermer", func():
		visible = false
		ferme.emit())


func _bouton(parent: Control, texte: String, action: Callable) -> void:
	var b := Button.new()
	b.text = texte
	b.pressed.connect(action)
	parent.add_child(b)


func ouvrir() -> void:
	_remplir_arbre()


func _remplir_arbre() -> void:
	_arbre.clear()
	var racine := _arbre.create_item()
	Donnees.assurer()
	var fichiers := Donnees._tables.keys()
	fichiers.sort()
	for f in fichiers:
		var it_f := _arbre.create_item(racine)
		it_f.set_text(0, f + ".json")
		it_f.set_selectable(0, false)
		it_f.set_custom_color(0, C_OR)
		var contenu: Dictionary = Donnees._tables[f]
		for section in contenu:
			if str(section).begins_with("_"):
				continue
			var v = contenu[section]
			var avec_ids: bool = v is Dictionary and not v.is_empty() and v.values().all(func(x): return x is Dictionary)
			var it_s := _arbre.create_item(it_f)
			it_s.set_text(0, section)
			it_s.set_metadata(0, {"fichier": f, "section": section, "id": ""})
			if avec_ids:
				it_s.collapsed = section != "competences" and section != "combattants"
				var ids: Array = v.keys()
				ids.sort()
				for id in ids:
					var it := _arbre.create_item(it_s)
					var nom = v[id].get("nom", "")
					it.set_text(0, "%s%s" % [id, "  (%s)" % nom if nom != "" else ""])
					it.set_metadata(0, {"fichier": f, "section": section, "id": id})


func _sur_selection() -> void:
	var it := _arbre.get_selected()
	if it == null or it.get_metadata(0) == null:
		return
	_sel = it.get_metadata(0)
	_afficher_selection()


func _valeur_actuelle():
	var t: Dictionary = Donnees._tables.get(_sel.fichier, {})
	var v = t.get(_sel.section)
	if _sel.id != "" and v is Dictionary:
		v = v.get(_sel.id)
	return v


func _afficher_selection() -> void:
	if _sel.is_empty():
		return
	_titre.text = "%s.json  ›  %s%s" % [_sel.fichier, _sel.section, ("  ›  " + _sel.id) if _sel.id != "" else ""]
	_texte.text = JSON.stringify(_valeur_actuelle(), "\t")
	_info.text = "Modifie le JSON puis « Appliquer et garder ». Les listes sont remplacées en entier, les autres champs un par un."


func _appliquer() -> void:
	if _sel.is_empty():
		return
	var json := JSON.new()
	if json.parse(_texte.text) != OK:
		_info.text = "JSON invalide, ligne %d : %s" % [json.get_error_line(), json.get_error_message()]
		return
	_enregistrer(_sel.section, _sel.id, json.data)
	_info.text = "Appliqué. Valable au prochain combat, et gardé après fermeture du jeu."


func _dupliquer() -> void:
	var id := _nouvel_id.text.strip_edges().to_lower().replace(" ", "_")
	if _sel.is_empty() or _sel.id == "" or id == "":
		_info.text = "Choisis une entrée à gauche et écris un nouvel identifiant."
		return
	var json := JSON.new()
	if json.parse(_texte.text) != OK:
		_info.text = "JSON invalide : " + json.get_error_message()
		return
	_enregistrer(_sel.section, id, json.data)
	_remplir_arbre()
	_info.text = "« %s » créé. Pense à l'ajouter là où il sert (équipe, groupe, compétences d'un héros…)." % id


func _enregistrer(section: String, id: String, valeur) -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER_MOD.path_join("donnees"))
	var info_mod := DOSSIER_MOD.path_join("mod.json")
	if not FileAccess.file_exists(info_mod):
		var f := FileAccess.open(info_mod, FileAccess.WRITE)
		f.store_string(JSON.stringify({"nom": "Modifs de l'éditeur en jeu", "version": "1", "auteur": "joueur",
			"description": "Créé par l'éditeur de données (F4).", "priorite": 1000, "actif": true}, "\t"))
		f.close()
	var chemin := DOSSIER_MOD.path_join("donnees").path_join(_sel.fichier + ".json")
	var contenu := {}
	if FileAccess.file_exists(chemin):
		var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
		if lu is Dictionary:
			contenu = lu
	if id == "":
		contenu[section] = valeur
	else:
		if not contenu.get(section) is Dictionary:
			contenu[section] = {}
		contenu[section][id] = valeur
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string(JSON.stringify(contenu, "\t"))
	f.close()
	Journal.info("Éditeur : %s.json › %s › %s modifié." % [_sel.fichier, section, id])
	Donnees.recharger()
	Elements.charger()


func _tout_effacer() -> void:
	var d := DirAccess.open(DOSSIER_MOD.path_join("donnees"))
	if d:
		for f in d.get_files():
			d.remove(f)
	Journal.info("Éditeur : toutes les modifs effacées.")
	Donnees.recharger()
	Elements.charger()
	_remplir_arbre()
	_afficher_selection()
	_info.text = "Toutes tes modifs sont effacées : retour aux données de base (et des autres mods)."
