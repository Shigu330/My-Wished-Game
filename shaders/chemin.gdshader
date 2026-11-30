// Chemins de terre : grain de la texture CC0 en coordonnées du monde (continu d'une zone à
// l'autre) et bords irréguliers, mangés par l'herbe, le long des côtés.
shader_type spatial;

uniform sampler2D terre : filter_linear_mipmap, repeat_enable;
uniform vec4 couleur : source_color = vec4(0.56, 0.46, 0.33, 1.0);
uniform vec2 taille = vec2(4.0, 10.0);
// Côtés à effranger : x pour les bords gauche/droite, y pour haut/bas (1 = oui).
uniform vec2 effranger = vec2(1.0, 1.0);
uniform float bord = 0.7;
uniform float force_grain = 0.4;
uniform float clarte = 0.78;
uniform vec4 teinte_ombre : source_color = vec4(0.42, 0.40, 0.58, 1.0);
uniform float seuil_ombre : hint_range(0.0, 1.0) = 0.5;
uniform float douceur : hint_range(0.0, 0.2) = 0.02;

varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 m = vec2(min(UV.x, 1.0 - UV.x) * taille.x, min(UV.y, 1.0 - UV.y) * taille.y);
	float d = min(mix(1e3, m.x, effranger.x), mix(1e3, m.y, effranger.y));
	float bruit = texture(terre, monde.xz / 9.0).r;
	if (d < bord * (0.35 + bruit * 1.3)) {
		discard;
	}
	vec3 t = texture(terre, monde.xz / 2.5).rgb;
	float l = dot(t, vec3(0.299, 0.587, 0.114)) / 0.362;
	ALBEDO = couleur.rgb * clarte * mix(1.0, l, force_grain);
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float eclaire = smoothstep(seuil_ombre - douceur, seuil_ombre + douceur, ndl * ATTENUATION);
	DIFFUSE_LIGHT += mix(teinte_ombre.rgb, vec3(1.0), eclaire) * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION);
}
