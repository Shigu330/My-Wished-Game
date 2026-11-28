// Shader toon commun : ombres en aplats nets.
// Appliqué à tous les modèles pour que des packs différents aient l'air du même jeu.
shader_type spatial;

uniform vec4 couleur : source_color = vec4(1.0);
uniform sampler2D texture_couleur : source_color, hint_default_white;
uniform vec4 teinte_ombre : source_color = vec4(0.42, 0.40, 0.58, 1.0);
uniform float seuil_ombre : hint_range(0.0, 1.0) = 0.5;
uniform float douceur : hint_range(0.0, 0.2) = 0.02;

void fragment() {
	ALBEDO = couleur.rgb * texture(texture_couleur, UV).rgb;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float eclaire = smoothstep(seuil_ombre - douceur, seuil_ombre + douceur, ndl * ATTENUATION);
	DIFFUSE_LIGHT += mix(teinte_ombre.rgb, vec3(1.0), eclaire) * LIGHT_COLOR / PI;
}
