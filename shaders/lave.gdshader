// Lave des coulées (Fournaises, P-154 lot 4) : textures ambientCG (CC0, assets/textures/lave).
// Deux couches de la même lave glissent lentement en sens contraires (façon eau.gdshader) ;
// la carte « lueur » (Emission d'origine) dit où la lave brille, et la lueur respire doucement.
shader_type spatial;
render_mode cull_back, specular_disabled;

uniform sampler2D couleur_lave : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D lueur_lave : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 teinte : source_color = vec4(1.0, 0.38, 0.08, 1.0);
// Côté d'une répétition de la texture, en mètres.
uniform float taille = 4.0;
uniform float vitesse = 0.04;
uniform float energie = 2.2;

varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = monde.xz / taille;
	float t = TIME * vitesse;
	vec2 a = p + vec2(t, t * 0.6);
	vec2 b = p * 0.73 + vec2(-t * 0.8, t * 0.35) + vec2(0.37, 0.11);
	vec3 c = mix(texture(couleur_lave, a).rgb, texture(couleur_lave, b).rgb, 0.5);
	float l = max(texture(lueur_lave, a).r, texture(lueur_lave, b).r);
	float souffle = 0.85 + 0.15 * sin(TIME * 0.9 + p.x * 3.0 + p.y * 2.0);
	ALBEDO = c * 0.6;
	ROUGHNESS = 0.9;
	EMISSION = teinte.rgb * (0.25 + l * 1.4) * energie * souffle;
}
