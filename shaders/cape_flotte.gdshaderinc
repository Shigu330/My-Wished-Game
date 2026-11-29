// Mouvement d'une cape (partagé par cape.gdshader et cape_contour.gdshader).
// UV.x : de gauche à droite de la cape ; UV.y : 0 au col, 1 à l'ourlet.
// L'arrière de la cape est vers -Z (le personnage regarde vers +Z).
// « elan » (0..1) : vitesse du porteur, réglée par le script de la cape ; la cape se soulève derrière lui.

instance uniform float elan : hint_range(0.0, 1.0) = 0.0;
uniform float ampleur_vent = 1.0;

vec3 cape_flotte(vec3 v, vec2 uv, float t) {
	float w = pow(clamp(uv.y, 0.0, 1.0), 1.5);
	float ondule = sin(t * 1.7 + uv.x * 3.2 + uv.y * 2.4) * 0.022 + sin(t * 2.9 + uv.x * 7.0) * 0.008;
	float lateral = sin(t * 1.3 + uv.y * 3.0) * 0.012;
	// Vent léger toujours présent, plus l'élan de la course qui rejette la cape en arrière et un peu vers le haut.
	v.z -= (ondule * ampleur_vent * (0.6 + 0.8 * elan) + elan * 0.42) * w;
	v.y += elan * 0.16 * w * w;
	v.x += lateral * ampleur_vent * w;
	return v;
}

// Collisions avec le corps : des capsules (segment a→b, rayon) suivant les os du porteur,
// données dans l'espace de la cape et mises à jour à chaque image par scripts/monde/cape.gd.
// Un point du tissu qui entre dans une capsule en ressort par l'arrière du corps (-Z),
// jamais par devant : la cape glisse sur le dos, les épaules, les bras et les jambes.
const int CAPES_MAX = 16;
uniform int nb_capsules = 0;
uniform vec3 capsule_a[16];
uniform vec3 capsule_b[16];
uniform float capsule_r[16];
// Épaisseur de l'étoffe : la face extérieure reste à cette distance au-dessus de la doublure.
uniform float epaisseur_tissu = 0.012;

// « dehors » = 1 pour la face extérieure, 0 pour la doublure (COLOR.r inversé).
vec3 cape_repousser(vec3 v, float dehors) {
	for (int passe = 0; passe < 2; passe++) {
		for (int i = 0; i < CAPES_MAX; i++) {
			if (i >= nb_capsules) {
				break;
			}
			vec3 a = capsule_a[i];
			vec3 ab = capsule_b[i] - a;
			float t = clamp(dot(v - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
			vec3 c = a + ab * t;
			vec3 d = v - c;
			float l = length(d);
			float r = capsule_r[i] + dehors * epaisseur_tissu;
			if (l < r) {
				// Sortie toujours vers l'arrière (perpendiculaire à l'os, côté -Z), de la distance
				// exacte qui ramène le point sur la capsule : s tel que |d + s·arrière| = r.
				// Ce décalage varie continûment d'un sommet à l'autre : l'étoffe reste lisse au lieu
				// de se froisser contre la capsule, et les bords passent derrière les bras.
				vec3 axe = normalize(ab + vec3(1e-6));
				vec3 arriere = normalize(vec3(0.0, 0.0, -1.0) - axe * dot(vec3(0.0, 0.0, -1.0), axe) + vec3(0.0, 1e-5, 0.0));
				float db = dot(d, arriere);
				float s = -db + sqrt(max(db * db - (l * l - r * r), 0.0));
				v += arriere * s;
			}
		}
	}
	return v;
}
