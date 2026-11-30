// Cape en tissu : même rendu toon que les autres modèles, visible des deux côtés,
// avec un mouvement de vent et d'élan (voir cape_flotte.gdshaderinc).
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/cape_flotte.gdshaderinc"

uniform vec4 couleur : source_color = vec4(1.0);
uniform vec4 couleur_doublure : source_color = vec4(0.5, 0.2, 0.15, 1.0);
uniform vec4 teinte_ombre : source_color = vec4(0.42, 0.40, 0.58, 1.0);
uniform float seuil_ombre : hint_range(0.0, 1.0) = 0.5;
uniform float douceur : hint_range(0.0, 0.2) = 0.02;
// Liseré brodé près de l'ourlet (0 = aucun).
uniform vec4 couleur_lisere : source_color = vec4(0.79, 0.66, 0.38, 1.0);
uniform float lisere = 0.0;

instance uniform float estompe : hint_range(0.0, 1.0) = 0.0;
const float TRAME[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

varying float cote_interieur;

void vertex() {
	VERTEX = cape_repousser(cape_flotte(VERTEX, UV, TIME), 1.0 - COLOR.g);
	// COLOR.r = 1 sur la doublure (face contre le corps), 0 dehors.
	cote_interieur = COLOR.r;
}

void fragment() {
	if (estompe > 0.0) {
		vec2 ecart = (FRAGCOORD.xy - VIEWPORT_SIZE * 0.5) / VIEWPORT_SIZE.y;
		float fenetre = 1.0 - smoothstep(0.09, 0.26, length(ecart));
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

void light() {
	float ndl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float eclaire = smoothstep(seuil_ombre - douceur, seuil_ombre + douceur, ndl * ATTENUATION);
	DIFFUSE_LIGHT += mix(teinte_ombre.rgb, vec3(1.0), eclaire) * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION);
}
