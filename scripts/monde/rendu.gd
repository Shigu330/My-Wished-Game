extends RefCounted
## Réglages d'image communs à l'exploration et aux combats (P-37, passe « dessin animé moderne ») :
## couleurs franches, lumière du jour chaude, ombres claires et froides, brume qui adoucit
## le lointain sans délaver le sol. Un seul endroit pour ces réglages, pour que la carte et
## l'arène aient la même image. Les valeurs propres à chaque étage restent dans etages.json › ambiance.

## Part de la brume basse gardée : le voile au ras du sol délavait toute l'herbe à 20 m.
const PART_BRUME_BASSE := 0.3


static func regler(env: Environment, amb: Dictionary) -> void:
	# Tons : courbe filmique (les faces au soleil restent claires sans brûler), puis un peu plus
	# de saturation et de contraste, comme les RPG en cel-shading récents.
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08
	# Lumière ambiante venue de la voûte : elle éclaire les ombres sans les aplatir.
	env.ambient_light_energy = 0.5
	# Éclat doux sur ce qui brille (cristaux, sève, flammes).
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.05
	# Occlusion : un contact au sol sous les objets, discret (pas de « saleté » dans les aplats).
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 1.1
	env.ssao_light_affect = 0.0
	# Brume : le lointain prend la teinte de la voûte (perspective aérienne), le premier plan reste net.
	env.fog_enabled = true
	env.fog_light_color = Color(str(amb.get("brume", "#b3bdcc")))
	env.fog_light_energy = 0.9
	# Moins dense : vu de haut, la brume voilait tout le lointain d'un blanc laiteux.
	env.fog_density = float(amb.get("brume_densite", 0.0035)) * 0.6
	env.fog_aerial_perspective = 0.75
	env.fog_sky_affect = 0.2
	env.fog_height = 0.6
	env.fog_height_density = float(amb.get("brume_basse", 0.04)) * PART_BRUME_BASSE


## Soleil de l'étage (la lumière de la voûte) : un peu plus fort et plus chaud,
## pour que les faces éclairées « claquent » face aux ombres froides.
static func regler_soleil(soleil: DirectionalLight3D, amb: Dictionary) -> void:
	soleil.light_color = Color(str(amb.get("soleil", "#fff5e0"))).lerp(Color(1.0, 0.93, 0.80), 0.25)
	soleil.light_energy = float(amb.get("soleil_energie", 1.25)) * 1.05
	soleil.shadow_enabled = true
	soleil.shadow_blur = 1.5


# --- Style d'un étage (planche de style, jalon J0 ; bible de style, sections 2 à 4) ---
# Réglages dans etages.json › <étage> › style. Sans style, rien ne change. Tout passe par ce fichier.

const SHADER_GRAIN := """
shader_type canvas_item;
render_mode unshaded;
uniform float force = 0.03;
float bruit(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	// Grain fixe commun à toute l'image : le lisse d'un modèle et le grain d'une texture se rejoignent.
	float n = bruit(floor(FRAGCOORD.xy)) - 0.5;
	COLOR = vec4(vec3(step(0.0, n)), abs(n) * 2.0 * force);
}
"""


## Le style de l'étage, {} s'il n'en a pas.
static func style_etage(id_etage: String) -> Dictionary:
	if id_etage == "":
		return {}
	return load("res://scripts/monde/etages.gd").etage(id_etage).get("style", {})


## Lumière générale basse et teintée, brume teintée, couleurs ramenées dans la palette, grain commun.
static func regler_style(parent: Node, env: Environment, soleil: DirectionalLight3D, st: Dictionary) -> void:
	if st.is_empty():
		return
	soleil.light_color = Color(str(st.get("lumiere", "#ffffff")))
	soleil.light_energy = float(st.get("lumiere_energie", 1.0))
	env.ambient_light_color = Color(str(st.get("ambiante", "#808080")))
	env.ambient_light_energy = float(st.get("ambiante_energie", 0.5))
	env.ambient_light_sky_contribution = float(st.get("ciel_dans_ambiante", 0.7))
	env.tonemap_exposure = float(st.get("exposition", 1.0))
	env.adjustment_saturation = float(st.get("saturation", 1.0))
	env.adjustment_contrast = float(st.get("contraste", 1.0))
	env.fog_light_color = Color(str(st.get("brume", "#808080")))
	env.fog_light_energy = float(st.get("brume_energie", 0.9))
	env.fog_density = float(st.get("brume_densite", env.fog_density))
	env.fog_sky_affect = float(st.get("brume_ciel", env.fog_sky_affect))
	# Étalonnage : chaque canal passe par une courbe qui tire les noirs vers l'ombre de la palette et les
	# blancs vers sa lumière haute ; « etalonnage » dose ce mélange (0 = image inchangée).
	var k := float(st.get("etalonnage", 0.0))
	if k > 0.0:
		var g := Gradient.new()
		var ombre := Color(str(st.get("ombre", "#000000")))
		var haute := Color(str(st.get("lumiere_haute", "#ffffff")))
		var milieu := Color(str(st.get("milieu", "#808080")))
		g.set_color(0, Color(0, 0, 0).lerp(ombre, k))
		g.set_color(1, Color(1, 1, 1).lerp(haute, k))
		g.add_point(0.5, Color(0.5, 0.5, 0.5).lerp(milieu, k))
		var lut := GradientTexture1D.new()
		lut.gradient = g
		lut.width = 256
		env.adjustment_color_correction = lut
	var force_grain := float(st.get("grain", 0.0))
	if force_grain > 0.0 and parent.get_node_or_null("GrainStyle") == null:
		var couche := CanvasLayer.new()
		couche.name = "GrainStyle"
		couche.layer = -1
		var rect := ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sh := Shader.new()
		sh.code = SHADER_GRAIN
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("force", force_grain)
		rect.material = mat
		couche.add_child(rect)
		parent.add_child(couche)


## Îlots chauds (bible, section 4.3) : les lumières chaudes déjà là (feux, lanternes) plus fortes et teintées
## de l'accent de l'étage ; une lueur posée aux modèles listés dans style › lueurs (torches, foyers, maisons
## pour les fenêtres) qui n'en ont pas. Chaque nœud n'est traité qu'une fois.
static func styliser_lumieres(n: Node, st: Dictionary) -> void:
	if st.is_empty():
		return
	var accent := Color(str(st.get("accent", "#f2b35e")))
	var fois := float(st.get("lumieres_chaudes", 1.0))
	var portee := float(st.get("portee_chaudes", 1.0))
	for l in n.find_children("*", "OmniLight3D", true, false):
		var o := l as OmniLight3D
		if o.has_meta("style") or o.has_meta("puits"):
			continue
		o.set_meta("style", true)
		if o.light_color.r > o.light_color.b + 0.25:
			o.light_energy *= fois
			o.omni_range *= portee
			o.light_color = o.light_color.lerp(accent, 0.4)
	var lueurs: Dictionary = st.get("lueurs", {})
	if lueurs.is_empty():
		return
	for x in n.find_children("*", "Node3D", true, false):
		if not x.has_meta("modele") or x.has_meta("lueur_style"):
			continue
		var d: Dictionary = lueurs.get(str(x.get_meta("modele")), {})
		if d.is_empty():
			continue
		x.set_meta("lueur_style", true)
		var deja := false
		for c in x.get_parent().get_children() + x.get_children():
			if c is OmniLight3D:
				deja = true
		if deja:
			continue
		var l := OmniLight3D.new()
		l.set_meta("style", true)
		l.light_color = Color(str(d.get("couleur", st.get("accent", "#f2b35e"))))
		l.light_energy = float(d.get("energie", 1.5))
		l.omni_range = float(d.get("portee", 6.0))
		l.shadow_enabled = false
		var h = d.get("place", [0.0, 1.5, 0.0])
		l.position = Vector3(float(h[0]), float(h[1]), float(h[2])) / maxf(0.001, (x as Node3D).scale.y)
		x.add_child(l)


## La tache de lumière sous un puits (bible, section 4.1) : plus forte et teintée de la lumière de l'étage.
static func styliser_puits(tache: OmniLight3D, st: Dictionary) -> void:
	tache.set_meta("puits", true)
	if st.is_empty():
		return
	tache.light_energy *= float(st.get("puits_force", 1.0))
	tache.omni_range *= float(st.get("puits_portee", 1.0))
	if st.has("puits_couleur"):
		tache.light_color = tache.light_color.lerp(Color(str(st.puits_couleur)), 0.6)
