extends RefCounted
## Ciel de cristal des étages (Charte › 3D) : un plafond-ciel en dégradé avec de fines facettes
## hexagonales, plus visibles vers l'horizon. Il pâlit quand l'Empire pompe le cœur de la tour,
## ou quand le gardien de l'escalier a été Absorbé.

const Partie := preload("res://scripts/systeme/partie.gd")
const Empire := preload("res://scripts/systeme/empire.gd")

const CODE := """
shader_type sky;
uniform vec3 haut : source_color = vec3(0.4, 0.55, 0.74);
uniform vec3 horizon : source_color = vec3(0.78, 0.8, 0.8);
// Sous l'horizon : la roche autour de la tour enterrée, sombre (un gris clair y faisait un « vide blanc »
// au bord du monde, vu de haut).
uniform vec3 sol_haut : source_color = vec3(0.24, 0.23, 0.22);
uniform vec3 sol_bas : source_color = vec3(0.10, 0.10, 0.10);
uniform vec3 cristal : source_color = vec3(0.62, 0.89, 0.88);
uniform float facettes = 0.1;
uniform float pale = 0.0;

float bord_hex(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec2 a = mod(p, s) - s * 0.5;
	vec2 b = mod(p - s * 0.5, s) - s * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	g = abs(g);
	float d = max(dot(g, normalize(s)), g.x);
	return smoothstep(0.475, 0.5, d);
}

void sky() {
	vec3 d = EYEDIR;
	vec3 c;
	if (d.y >= 0.0) {
		c = mix(horizon, haut, pow(clamp(d.y, 0.0, 1.0), 0.6));
		vec2 p = d.xz / (d.y + 0.35) * 1.7;
		// Les facettes s'effacent près de l'horizon : écrasées par la perspective, leurs arêtes
		// y faisaient des traits clairs qui convergeaient dans le ciel.
		float force = facettes * smoothstep(0.08, 0.35, d.y) * (1.0 - pale * 0.7);
		c += cristal * bord_hex(p) * force;
		if (LIGHT0_ENABLED) {
			c += LIGHT0_COLOR * pow(max(dot(d, LIGHT0_DIRECTION), 0.0), 48.0) * 0.35;
		}
	} else {
		c = mix(sol_haut, sol_bas, clamp(-d.y * 3.0, 0.0, 1.0));
	}
	float gris = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(c, vec3(gris) * 0.9 + 0.12, pale);
	COLOR = c;
}
"""

static var _shader: Shader = null


## Matériau du ciel d'un étage (couleurs de etages.json › ambiance).
static func materiau(amb: Dictionary, id_etage: String) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("haut", Color(str(amb.get("ciel_haut", "#668cbd"))))
	m.set_shader_parameter("horizon", Color(str(amb.get("ciel_horizon", "#c7cccc"))))
	m.set_shader_parameter("facettes", float(amb.get("facettes", 0.1)))
	m.set_shader_parameter("pale", paleur(id_etage))
	return m


## 0 = ciel vivant, jusqu'à 0,8 = ciel presque gris.
static func paleur(id_etage: String) -> float:
	var p := 0.0
	match str(Partie.drapeaux.get("dilemme_orage", "")):
		"":
			p += 0.35  # les pompes boivent encore le cœur
		"partager":
			p += 0.12
		"surcharger":
			p += 0.25  # la tour a perdu un peu de son cœur
	if id_etage != "" and Empire.sort_dessous(id_etage) == "absorbe":
		p += 0.4
	return clampf(p, 0.0, 0.8)


## Met à jour la pâleur du ciel de la scène (après un choix qui la change).
static func actualiser(scene: Node, id_etage: String) -> void:
	for w in scene.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (w as WorldEnvironment).environment
		if env and env.sky and env.sky.sky_material is ShaderMaterial:
			(env.sky.sky_material as ShaderMaterial).set_shader_parameter("pale", paleur(id_etage))
