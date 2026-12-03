// Contour de la cape : le contour commun, qui suit le même mouvement que le tissu.
shader_type spatial;
render_mode unshaded, cull_front;

#include "res://shaders/cape_flotte.gdshaderinc"

uniform vec4 couleur_contour : source_color = vec4(0.08, 0.07, 0.10, 1.0);
uniform float epaisseur : hint_range(0.0, 0.1) = 0.012;

instance uniform float estompe : hint_range(0.0, 1.0) = 0.0;
// Fenêtre percée autour du héros (03/12) : son centre (fraction de l'écran) et son rayon (fraction de la hauteur),
// donnés chaque image par la caméra (camera_suivi.gd › _estomper) d'après la place du héros à l'écran.
instance uniform vec2 trou_centre = vec2(0.5, 0.5);
instance uniform float trou_rayon : hint_range(0.0, 1.0) = 0.26;
const float TRAME[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void vertex() {
	VERTEX = cape_repousser(cape_flotte(VERTEX, UV, TIME), 1.0 - COLOR.g);
	VERTEX += NORMAL * epaisseur / max(length(MODEL_MATRIX[0].xyz), 0.0001);
}

void fragment() {
	if (estompe > 0.0) {
		vec2 ecart = (FRAGCOORD.xy - VIEWPORT_SIZE * trou_centre) / VIEWPORT_SIZE.y;
		float fenetre = 1.0 - smoothstep(trou_rayon * 0.45, trou_rayon, length(ecart));
		ivec2 q = ivec2(FRAGCOORD.xy) % 4;
		if ((TRAME[q.y * 4 + q.x] + 0.5) / 16.0 < estompe * fenetre) {
			discard;
		}
	}
	ALBEDO = couleur_contour.rgb;
}
