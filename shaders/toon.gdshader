// Shader toon commun : couleurs franches, ombres en deux tons au bord doux, liseré de lumière.
// Appliqué à tous les modèles pour que des packs différents aient l'air du même jeu (P-37).
shader_type spatial;

#include "res://shaders/toon_lumiere.gdshaderinc"

uniform vec4 couleur : source_color = vec4(1.0);
uniform sampler2D texture_couleur : source_color, hint_default_white;
// Relief (carte de normales, facultative). Suit echelle_uv comme la couleur. Ne compte que dans la variante
// « avec relief » (Silhouettes.avec_relief) : les maillages sans tangentes n'en ont pas besoin.
uniform sampler2D texture_normale : hint_normal;
uniform float force_normale : hint_range(0.0, 2.0) = 1.0;
// Répétition de la texture (écorce de la racine maîtresse : autour × le long). 1 = telle quelle.
uniform vec2 echelle_uv = vec2(1.0, 1.0);
// Couleurs plus franches : les textures des packs gratuits sont souvent ternes (0 = telles quelles).
uniform float vivacite : hint_range(0.0, 1.0) = 0.18;
// Désaturation (0 = couleurs d'origine, 1 = gris) : le bois qui grise, la cendre.
uniform float gris : hint_range(0.0, 1.0) = 0.0;
// Découpe : les pixels de la texture plus transparents que ce seuil disparaissent (feuillages).
uniform float coupe_alpha : hint_range(0.0, 1.0) = 0.0;

// Estompage (décor entre la caméra et le héros) : une trame perce le maillage autour du héros,
// réglée par objet avec set_instance_shader_parameter("estompe", 0..1).
instance uniform float estompe : hint_range(0.0, 1.0) = 0.0;
// Fenêtre percée autour du héros (03/12) : son centre (fraction de l'écran) et son rayon (fraction de la hauteur),
// donnés chaque image par la caméra (camera_suivi.gd › _estomper) d'après la place du héros à l'écran.
instance uniform vec2 trou_centre = vec2(0.5, 0.5);
instance uniform float trou_rayon : hint_range(0.0, 1.0) = 0.26;

#ifdef GRAIN
// Grain de matière (variante « avec grain », Modeles.avec_grain, P-154 lot 4) : la luminance d'une texture CC0
// (assets/textures/decor, moyenne 0,5) module la couleur du modèle, comme le grain du sol (sol.gdshader).
// Projection sur les trois axes du monde, en mètres. Les faces tournées vers le ciel (normale.y > seuil_toit)
// prennent « grain_toit », les autres « grain_mur ».
uniform sampler2D grain_mur : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D grain_toit : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float force_grain : hint_range(0.0, 1.0) = 0.45;
// Côté d'une répétition de la texture, en mètres : murs et toits à part, chacun selon sa matière (fines 2 m,
// moyennes 3 m : bible de style 5b, donnees/echelle.json › textures).
uniform float taille_grain = 2.0;
uniform float taille_grain_toit = 2.0;
uniform float seuil_toit : hint_range(0.0, 1.0) = 0.45;
varying vec3 pos_grain;
varying vec3 norm_grain;

void vertex() {
	pos_grain = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	norm_grain = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float lum_grain(sampler2D t, vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	return texture(t, p.zy).r * w.x + texture(t, p.xz).r * w.y + texture(t, p.xy).r * w.z;
}
#endif

const float TRAME[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void fragment() {
	if (estompe > 0.0) {
		// Seule une fenêtre ronde autour du héros est percée (là où il est à l'écran, pas au centre : la caméra
		// vise au-dessus de sa tête), avec un bord progressif : pas de grande forme claire aux bords nets.
		vec2 ecart = (FRAGCOORD.xy - VIEWPORT_SIZE * trou_centre) / VIEWPORT_SIZE.y;
		float fenetre = 1.0 - smoothstep(trou_rayon * 0.45, trou_rayon, length(ecart));
		ivec2 q = ivec2(FRAGCOORD.xy) % 4;
		if ((TRAME[q.y * 4 + q.x] + 0.5) / 16.0 < estompe * fenetre) {
			discard;
		}
	}
	vec2 uv = UV * echelle_uv;
	vec4 tex = texture(texture_couleur, uv);
	if (coupe_alpha > 0.0 && tex.a * couleur.a < coupe_alpha) {
		discard;
	}
	vec3 c = couleur.rgb * tex.rgb * COLOR.rgb;
#ifdef GRAIN
	vec3 n_g = normalize(norm_grain);
	float g = n_g.y > seuil_toit ? lum_grain(grain_toit, pos_grain / taille_grain_toit, n_g) : lum_grain(grain_mur, pos_grain / taille_grain, n_g);
	c *= mix(1.0, g * 2.0, force_grain);
#endif
	float l =dot(c, vec3(0.299, 0.587, 0.114));
	// Vivacité « douce » : elle relève les couleurs ternes, presque pas celles déjà vives
	// (sinon une texture rouge vif devient un aplat rouge pur sans détail).
	float mx = max(c.r, max(c.g, c.b));
	float sat = (mx - min(c.r, min(c.g, c.b))) / max(mx, 0.0001);
	c = max(mix(vec3(l), c, 1.0 + vivacite * (1.0 - sat)), vec3(0.0));
	ALBEDO = mix(c, vec3(l) * vec3(0.98, 0.98, 0.96), gris);
#ifdef RELIEF
	NORMAL_MAP = texture(texture_normale, uv).rgb;
	NORMAL_MAP_DEPTH = force_normale;
#endif
	// Matière mate : pas de reflet du ciel qui griserait les couleurs en vue rasante.
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
