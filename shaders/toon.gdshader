// Shader toon commun : ombres en aplats nets.
// Appliqué à tous les modèles pour que des packs différents aient l'air du même jeu.
shader_type spatial;

uniform vec4 couleur : source_color = vec4(1.0);
uniform sampler2D texture_couleur : source_color, hint_default_white;
// Répétition de la texture (écorce de la racine maîtresse : autour × le long). 1 = telle quelle.
uniform vec2 echelle_uv = vec2(1.0, 1.0);
uniform vec4 teinte_ombre : source_color = vec4(0.42, 0.40, 0.58, 1.0);
uniform float seuil_ombre : hint_range(0.0, 1.0) = 0.5;
uniform float douceur : hint_range(0.0, 0.2) = 0.02;
// Désaturation (0 = couleurs d'origine, 1 = gris) : le bois qui grise, la cendre.
uniform float gris : hint_range(0.0, 1.0) = 0.0;
// Découpe : les pixels de la texture plus transparents que ce seuil disparaissent (feuillages).
uniform float coupe_alpha : hint_range(0.0, 1.0) = 0.0;

// Estompage (décor entre la caméra et le héros) : une trame perce le maillage autour du héros,
// réglée par objet avec set_instance_shader_parameter("estompe", 0..1).
instance uniform float estompe : hint_range(0.0, 1.0) = 0.0;

const float TRAME[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void fragment() {
	if (estompe > 0.0) {
		// Seule une fenêtre ronde autour du héros (au centre de l'écran, la caméra le vise)
		// est percée, avec un bord progressif : pas de grande forme claire aux bords nets.
		vec2 ecart = (FRAGCOORD.xy - VIEWPORT_SIZE * 0.5) / VIEWPORT_SIZE.y;
		float fenetre = 1.0 - smoothstep(0.09, 0.26, length(ecart));
		ivec2 q = ivec2(FRAGCOORD.xy) % 4;
		if ((TRAME[q.y * 4 + q.x] + 0.5) / 16.0 < estompe * fenetre) {
			discard;
		}
	}
	vec4 tex = texture(texture_couleur, UV * echelle_uv);
	if (coupe_alpha > 0.0 && tex.a * couleur.a < coupe_alpha) {
		discard;
	}
	vec3 c = couleur.rgb * tex.rgb * COLOR.rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	ALBEDO = mix(c, vec3(l) * vec3(0.98, 0.98, 0.96), gris);
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float eclaire = smoothstep(seuil_ombre - douceur, seuil_ombre + douceur, ndl * ATTENUATION);
	// Lumières ponctuelles : rien hors de portée (ATTENUATION = 0). Sans ce facteur, la teinte d'ombre
	// recevait la lumière partout dans ses grappes : grande nappe colorée en blocs (boule rouge du feu).
	DIFFUSE_LIGHT += mix(teinte_ombre.rgb, vec3(1.0), eclaire) * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION);
}
