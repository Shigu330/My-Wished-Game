// Sol de l'étage : un seul matériau continu, en coordonnées du monde, sans jointure entre zones.
// Chaque zone donne sa couleur ; près d'un bord, les couleurs se fondent sur « fondu » mètres.
// Les textures CC0 (Poly Haven) n'apportent que le grain (leur luminance), pour rester dans la
// palette de la charte, plus de grandes taches de couleur pour casser l'uniformité.
shader_type spatial;

uniform sampler2D herbe : filter_linear_mipmap, repeat_enable;
uniform sampler2D feuilles : filter_linear_mipmap, repeat_enable;
uniform vec4 couleur_defaut : source_color = vec4(0.30, 0.40, 0.25, 1.0);
// Zones : centre (x, z) et demi-côté, couleur (a = part de tapis de feuilles, 0..1).
uniform int nb_zones = 0;
uniform vec4 zones_rect[16];
uniform vec4 zones_couleur[16];
uniform float fondu = 10.0;
uniform float echelle_grain = 2.4;
uniform float force_grain = 0.32;
uniform vec4 teinte_ombre : source_color = vec4(0.42, 0.40, 0.58, 1.0);
uniform float seuil_ombre : hint_range(0.0, 1.0) = 0.5;
uniform float douceur : hint_range(0.0, 0.2) = 0.02;

varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float poids(vec2 p, vec4 r) {
	vec2 d = abs(p - r.xy) - vec2(r.z);
	float dehors = length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
	return 1.0 - smoothstep(-fondu * 0.5, fondu * 0.5, dehors);
}

void fragment() {
	vec2 p = monde.xz;
	vec3 couleur = vec3(0.0);
	float tapis = 0.0;
	float total = 0.0;
	for (int i = 0; i < nb_zones; i++) {
		float w = poids(p, zones_rect[i]);
		couleur += zones_couleur[i].rgb * w;
		tapis += zones_couleur[i].a * w;
		total += w;
	}
	if (total > 0.001) {
		couleur /= total;
		tapis /= total;
	}
	couleur = mix(couleur_defaut.rgb, couleur, clamp(total, 0.0, 1.0));
	// Grain fin (luminance de la texture, centrée sur 1) et grandes taches plus claires ou foncées.
	vec3 h = texture(herbe, p / echelle_grain).rgb;
	vec3 f = texture(feuilles, p / (echelle_grain * 0.8)).rgb;
	float tache = texture(herbe, p / 41.0 + vec2(0.37, 0.11)).g;
	float l_h = dot(h, vec3(0.299, 0.587, 0.114)) / 0.378;
	float l_f = dot(f, vec3(0.299, 0.587, 0.114)) / 0.219;
	float zone_feuilles = smoothstep(0.42, 0.58, texture(feuilles, p / 53.0).r * 1.6) * tapis;
	vec3 sol = couleur * mix(1.0, l_h, force_grain);
	vec3 humus = couleur * vec3(0.92, 0.82, 0.66) * mix(1.0, l_f, force_grain * 1.2);
	sol = mix(sol, humus, zone_feuilles);
	sol *= mix(0.9, 1.1, smoothstep(0.2, 0.6, tache));
	ALBEDO = sol;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float eclaire = smoothstep(seuil_ombre - douceur, seuil_ombre + douceur, ndl * ATTENUATION);
	DIFFUSE_LIGHT += mix(teinte_ombre.rgb, vec3(1.0), eclaire) * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION);
}
