// Contour noir façon dessin animé (à mettre en "next_pass" du matériau toon).
shader_type spatial;
render_mode unshaded, cull_front;

uniform vec4 couleur_contour : source_color = vec4(0.08, 0.07, 0.10, 1.0);
uniform float epaisseur : hint_range(0.0, 0.1) = 0.025;

void vertex() {
	VERTEX += NORMAL * epaisseur;
}

void fragment() {
	ALBEDO = couleur_contour.rgb;
}
