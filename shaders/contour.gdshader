// Contour noir façon dessin animé (à mettre en "next_pass" du matériau toon).
shader_type spatial;
render_mode unshaded, cull_front;

uniform vec4 couleur_contour : source_color = vec4(0.08, 0.07, 0.10, 1.0);
uniform float epaisseur : hint_range(0.0, 0.1) = 0.02;
// Le trait prend une version sombre de la couleur de la matière (comme un dessin animé moderne)
// plutôt qu'un noir pur : « couleur » et « texture_couleur » sont celles du matériau toon.
uniform vec4 couleur : source_color = vec4(1.0);
uniform sampler2D texture_couleur : source_color, hint_default_white;
uniform vec2 echelle_uv = vec2(1.0, 1.0);
uniform float part_matiere : hint_range(0.0, 1.0) = 0.0;
uniform float assombri : hint_range(0.0, 1.0) = 0.3;

void vertex() {
	// Épaisseur constante dans le monde, quelle que soit l'échelle du modèle.
	VERTEX += NORMAL * epaisseur / max(length(MODEL_MATRIX[0].xyz), 0.0001);
}

// Estompage (décor entre la caméra et le héros) : une trame perce le maillage autour du héros,
// réglée par objet avec set_instance_shader_parameter("estompe", 0..1).
instance uniform float estompe : hint_range(0.0, 1.0) = 0.0;
// Fenêtre percée autour du héros (03/12) : son centre (fraction de l'écran) et son rayon (fraction de la hauteur),
// donnés chaque image par la caméra (camera_suivi.gd › _estomper) d'après la place du héros à l'écran.
instance uniform vec2 trou_centre = vec2(0.5, 0.5);
instance uniform float trou_rayon : hint_range(0.0, 1.0) = 0.26;

const float TRAME[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void fragment() {
	if (estompe > 0.0) {
		// Seule une fenêtre ronde autour du héros est percée (là où il est à l'écran, pas au centre : la caméra
		// vise au-dessus de sa tête), avec un bord progressif : pas de grande forme claire aux bords nets.
		vec2 ecart = (FRAGCOORD.xy - VIEWPORT_SIZE * trou_centre) / VIEWPORT_SIZE.y;
		float fenetre = 1.0 - smoothstep(trou_rayon * 0.45, trou_rayon, length(ecart));
		ivec2 q = ivec2(FRAGCOORD.xy) % 4;
		if ((TRAME[q.y * 4 + q.x] + 0.5) / 16.0 < estompe * fenetre) {
			discard;
		}
	}
	vec3 matiere = couleur.rgb * texture(texture_couleur, UV * echelle_uv).rgb * assombri;
	ALBEDO = mix(couleur_contour.rgb, matiere, part_matiere);
}
