// Paroi de l'étage (plan studio é18 b, T-3 ; SUIVI P-202) : la roche en projection du monde, à deux échelles
// mêlées (« taille », grande, pour le lointain ; « seconde », petite, pour le près) pour que la répétition ne se
// voie plus, des strates très étirées pour les grandes variations, et un dégradé du bas (sombre, moussu) vers le
// haut. Remplace le StandardMaterial3D de etage.gd › _materiau_paroi quand « roche_paroi » donne une « seconde » échelle.
shader_type spatial;
render_mode cull_back;

uniform sampler2D roche : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D roche_normale : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool avec_normale = false;
uniform float force_relief = 1.0;
// La texture est-elle en niveaux de gris (moyenne 0,5) ? Elle est alors doublée sous « teinte ».
uniform bool gris = false;
// En linéaire, passée par etage.gd (même rendu sur tous les moteurs de rendu).
uniform vec4 teinte = vec4(1.0);
uniform float taille = 6.0;
uniform float seconde = 1.5;
// Part de la petite échelle dans le mélange (0 = la grande seule).
uniform float part_seconde = 0.45;
uniform sampler2D strates : filter_linear_mipmap, repeat_enable;
uniform vec3 echelle_strates = vec3(0.012, 0.09, 0.012);
// Bas de la paroi : hauteur (m, au-dessus du sol de l'étage) jusqu'où la mousse monte, et sa couleur.
uniform float sol_y = 0.0;
uniform float hauteur_mousse = 7.0;
uniform vec4 mousse = vec4(0.03, 0.06, 0.02, 1.0);
uniform float force_mousse = 0.6;
// Le haut s'éclaircit un peu (la lumière vient de la voûte) : clarté en haut (multiplie), à « hauteur_claire » m.
uniform float hauteur_claire = 60.0;
uniform float clarte_haut = 1.12;
uniform float clarte_bas = 0.8;

varying vec3 monde;
varying vec3 normale_monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Projection sur trois plans, pondérée par la normale du monde.
vec3 triplan(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy).rgb * w.x + texture(t, p.xz).rgb * w.y + texture(t, p.xy).rgb * w.z;
}

void fragment() {
	vec3 w = pow(abs(normale_monde), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 grand = triplan(roche, monde / taille, w);
	// La petite échelle est tournée et décalée : ses carreaux ne tombent jamais sur ceux de la grande.
	vec3 q = vec3(monde.x * 0.8 - monde.z * 0.6, monde.y, monde.x * 0.6 + monde.z * 0.8) / seconde + vec3(0.37, 0.11, 0.73);
	vec3 petit = triplan(roche, q, w);
	vec3 r = mix(grand, grand * petit / max(vec3(0.02), textureLod(roche, vec2(0.5), 12.0).rgb), part_seconde);
	if (gris) {
		r *= 2.0;
	}
	vec3 c = teinte.rgb * r * triplan(strates, monde * echelle_strates, w);
	float h = monde.y - sol_y;
	// Bord de la mousse irrégulier : des taches de 25 m environ le décalent de ± 3 m, et la roche de ± 0,5 m.
	float bord = (dot(triplan(strates, monde * 0.04, w), vec3(0.333)) - 0.92) * 14.0 + (dot(grand, vec3(0.333)) - 0.5) * 2.0;
	float m = (1.0 - smoothstep(hauteur_mousse * 0.4, hauteur_mousse, h + bord)) * force_mousse;
	c = mix(c, mousse.rgb * dot(r, vec3(0.333)) * 1.6, m);
	c *= mix(clarte_bas, clarte_haut, smoothstep(0.0, hauteur_claire, h));
	ALBEDO = c;
	ROUGHNESS = 1.0;
	if (avec_normale) {
		vec3 n = triplan(roche_normale, monde / taille, w) * 2.0 - 1.0;
		vec3 nn = normalize(normale_monde + vec3(n.x, 0.0, n.y) * force_relief * 0.5);
		NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	}
}
