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
