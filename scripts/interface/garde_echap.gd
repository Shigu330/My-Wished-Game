extends Node
## Échap et infobulles (SUIVI P-132). Quand une infobulle est ouverte sous la souris, Godot la ferme sur Échap
## et garde la touche pour lui : l'écran derrière (boutique, forge, menu Équipe) ne la voit jamais et il faut
## appuyer deux fois. Ce garde, ajouté à l'écran, renvoie alors l'Échap une fois l'infobulle fermée : un seul
## appui suffit, comme sans infobulle.

var _infobulle_avant := false


static func ajouter(ecran: Node) -> void:
	var g := Node.new()
	g.set_script(load("res://scripts/interface/garde_echap.gd"))
	g.name = "GardeEchap"
	ecran.add_child(g)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Une infobulle (panneau marqué « infobulle » par Infobulle.panneau) est-elle ouverte dans cette fenêtre ?
static func infobulle_ouverte(vp: Viewport) -> bool:
	if vp == null:
		return false
	for w in vp.get_embedded_subwindows():
		if w.visible and w.find_children("*", "Control", true, false).any(func(c): return c.has_meta("infobulle")):
			return true
	return false


func _process(_d: float) -> void:
	var vp := get_viewport()
	var ouverte := infobulle_ouverte(vp)
	if _infobulle_avant and not ouverte and Input.is_action_just_pressed("ui_cancel"):
		var e := InputEventAction.new()
		e.action = "ui_cancel"
		e.pressed = true
		vp.push_input(e)
		var r := InputEventAction.new()
		r.action = "ui_cancel"
		r.pressed = false
		vp.push_input(r)
	_infobulle_avant = ouverte
