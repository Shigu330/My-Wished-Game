shader_type spatial;
// Surcouche des créatures évoluées : liseré lumineux (couleur de l'alignement ou de l'élément),
// et, pour le Chaos, des fissures rouges qui palpitent sur le corps.
render_mode blend_add, unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform vec4 couleur : source_color = vec4(1.0, 0.85, 0.4, 1.0);
uniform float puissance = 2.4;
uniform float force = 1.0;
uniform float pulsation = 1.6;
uniform float fissures = 0.0;
uniform vec4 couleur_fissures : source_color = vec4(1.0, 0.12, 0.22, 1.0);
uniform float frequence = 6.0;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), puissance);
	float p = 0.72 + 0.28 * sin(TIME * pulsation);
	vec3 c = couleur.rgb * f * force * p;
	if (fissures > 0.0) {
		vec3 q = lp * frequence;
		float n = abs(sin(q.x * 1.7 + sin(q.y * 1.3) * 1.6) * sin(q.z * 1.5 + sin(q.x * 1.1) * 1.4) * sin(q.y * 1.2 + q.z * 0.6));
		float fente = smoothstep(0.07, 0.0, n);
		float vie = 0.55 + 0.45 * sin(TIME * 3.0 + q.y * 0.8);
		c += couleur_fissures.rgb * fente * fissures * vie * 1.6;
	}
	ALBEDO = c;
}
