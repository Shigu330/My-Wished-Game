// Cape en tissu : même rendu toon que les autres modèles, visible des deux côtés,
// avec un mouvement de vent et d'élan (voir cape_flotte.gdshaderinc).
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/toon_lumiere.gdshaderinc"

#include "res://shaders/cape_flotte.gdshaderinc"

uniform vec4 couleur : source_color = vec4(1.0);
uniform vec4 couleur_doublure : source_color = vec4(0.5, 0.2, 0.15, 1.0);
// Liseré brodé près de l'ourlet (0 = aucun).
uniform vec4 couleur_lisere : source_color = vec4(0.79, 0.66, 0.38, 1.0);
uniform float lisere = 0.0;

instance uniform float estompe : hint_range(0.0, 1.0) = 0.0;
// Fenêtre percée autour du héros (03/12) : son centre (fraction de l'écran) et son rayon (fraction de la hauteur),
// donnés chaque image par la caméra (camera_suivi.gd › _estomper) d'après la place du héros à l'écran.
instance uniform vec2 trou_centre = vec2(0.5, 0.5);
instance uniform float trou_rayon : hint_range(0.0, 1.0) = 0.26;
const float TRAME[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

varying float cote_interieur;

void vertex() {
	VERTEX = cape_repousser(cape_flotte(VERTEX, UV, TIME), 1.0 - COLOR.g);
	// COLOR.r = 1 sur la doublure (face contre le corps), 0 dehors.
	cote_interieur = COLOR.r;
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
	vec3 c = mix(couleur.rgb, couleur_doublure.rgb, step(0.5, cote_interieur));
	// Liseré : une bande près du bas, côté extérieur seulement.
	float bande = step(0.86, UV.y) * step(UV.y, 0.93) * lisere * (1.0 - step(0.5, cote_interieur));
	c = mix(c, couleur_lisere.rgb, bande);
	// Plis : un léger assombrissement au fond de chaque pli, pour lire le tissu même à l'ombre.
	c *= 0.9 + 0.1 * (0.5 + 0.5 * cos(UV.x * 6.2831 * 5.0));
	ALBEDO = c;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
