shader_type spatial;
// Forme spectrale (SUIVI P-82) : silhouette lumineuse et transparente, plus vive sur les bords,
// qui ondule doucement. Sert aux scènes à écouter tant qu'on ne les a pas vues.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec4 couleur : source_color = vec4(0.62, 0.89, 0.88, 1.0);
uniform float force = 0.6;

void fragment() {
	float bord = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float onde = 0.8 + 0.2 * sin(TIME * 2.2 + VERTEX.y * 5.0);
	ALBEDO = couleur.rgb * (0.18 + bord * 1.5) * onde * force;
}
