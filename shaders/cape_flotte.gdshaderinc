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
