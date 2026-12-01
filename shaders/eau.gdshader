shader_type spatial;
// Eau des Bassins : couleur unie au style toon, rides qui bougent, liseré d'écume, reflet au bord du regard.
render_mode blend_mix, cull_back, depth_draw_opaque, specular_schlick_ggx;

uniform vec4 couleur : source_color = vec4(0.10, 0.30, 0.40, 0.92);
uniform vec4 couleur_fond : source_color = vec4(0.04, 0.13, 0.20, 1.0);
uniform vec4 ecume : source_color = vec4(0.80, 0.93, 0.96, 1.0);
uniform float vitesse = 1.0;
uniform float echelle = 1.0;
// Reflet du ciel : plus bas pour une eau sombre et vaseuse (l'étang), qui sinon pâlit vue de près.
uniform float brillance = 0.35;

varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = monde.xz * echelle;
	float t = TIME * vitesse;
	float r = sin(p.x * 1.3 + t * 0.9) * sin(p.y * 1.1 - t * 0.7) + 0.5 * sin((p.x + p.y) * 2.7 + t * 1.6);
	float r2 = sin(p.x * 0.35 - t * 0.3) * cos(p.y * 0.4 + t * 0.25);
	vec3 c = mix(couleur_fond.rgb, couleur.rgb, 0.65 + 0.35 * r2);
	c = mix(c, ecume.rgb, smoothstep(1.05, 1.45, r) * 0.30);
	vec3 n_monde = normalize(vec3(cos(p.x * 1.3 + t) * 0.07, 1.0, sin(p.y * 1.1 - t) * 0.07));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_monde, 0.0)).xyz);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = c + vec3(0.55, 0.70, 0.78) * fresnel * 0.12;
	ALPHA = couleur.a;
	ROUGHNESS = 0.4;
	SPECULAR = brillance;
	METALLIC = 0.0;
}
