// Sol de l'étage : un seul matériau continu, en coordonnées du monde, sans jointure entre zones.
// Chaque zone donne sa couleur ; près d'un bord, les couleurs se fondent sur « fondu » mètres.
// Textures CC0 (Poly Haven) en COULEUR (03/12, demande de jonathan : « le sol est un aplat ») : la couleur de la
// zone reste la moyenne (palette de la charte), la texture apporte ses propres nuances (brins, mottes, terre)
// rapportées à sa couleur moyenne, à « force_couleur ». Deux échelles mêlées et de grandes taches cassent la
// répétition ; la carte de relief (normale) donne du volume sous la lumière.
shader_type spatial;

#include "res://shaders/toon_lumiere.gdshaderinc"

uniform sampler2D herbe : filter_linear_mipmap, repeat_enable;
uniform sampler2D feuilles : filter_linear_mipmap, repeat_enable;
uniform vec4 couleur_defaut : source_color = vec4(0.30, 0.40, 0.25, 1.0);
// Zones : centre (x, z) et demi-côté, couleur (a = part de tapis de feuilles, 0..1).
uniform int nb_zones = 0;
uniform vec4 zones_rect[16];
uniform vec4 zones_couleur[16];
uniform float fondu = 10.0;
uniform float echelle_grain = 2.0;
// Chemins de terre : matière moyenne, 3 m par répétition (bible de style 5b, donnees/echelle.json).
uniform float echelle_chemin = 3.0;
uniform float force_grain = 0.32;
// Force des nuances de couleur de la texture (0 = ancien grain en luminance seulement).
uniform float force_couleur = 0.85;
// Contraste des nuances (1 = celles de la texture) et force des marbrures moyennes (~9 m), ce qui se voit
// de la caméra du jeu : le grain fin des brins se fond dans les mipmaps dès quelques mètres.
uniform float contraste = 2.3;
uniform float force_marbrure = 0.4;
uniform sampler2D herbe_normale : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D feuilles_normale : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D terre_normale : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float force_relief = 0.7;
uniform bool avec_normales = false;
// Relief (relief.gd) : la couleur des sommets donne la roche (r), l'humidité (g) et le chemin (b).
uniform bool relief = false;
uniform vec4 chemin_couleur : source_color = vec4(0.55, 0.47, 0.33, 1.0);
uniform vec4 roche_couleur : source_color = vec4(0.47, 0.44, 0.38, 1.0);
uniform vec4 humide_couleur : source_color = vec4(0.25, 0.30, 0.18, 1.0);
uniform sampler2D terre : filter_linear_mipmap, repeat_enable;
// Sol plat de l'étage : carrés laissés au sol d'un relief (centre x, z et demi-côté).
uniform int nb_trous = 0;
uniform vec4 trous[16];

varying vec3 monde;
varying vec4 peinture;
varying vec3 normale_monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	peinture = relief ? COLOR : vec4(0.0);
}

// Nuances de la texture : sa couleur rapportée à sa couleur moyenne (dernier niveau de mipmap), à deux
// échelles tournées l'une par rapport à l'autre pour ne pas voir le carreau se répéter.
vec3 nuances(sampler2D t, vec2 uv) {
	vec3 moyenne = max(textureLod(t, vec2(0.5), 12.0).rgb, vec3(0.02));
	vec2 uv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv * 0.37 + vec2(0.31, 0.17);
	vec3 a = texture(t, uv).rgb / moyenne;
	vec3 b = texture(t, uv2).rgb / moyenne;
	float m = smoothstep(0.3, 0.7, texture(t, uv * 0.045 + vec2(0.5, 0.2)).g / moyenne.g * 0.5);
	vec3 n = mix(a, b, m * 0.6);
	return pow(max(n, vec3(0.0)), vec3(contraste));
}

// Bord des chemins peints (relief) : bruit de valeur procédural, indépendant des textures de l'étage.
float hache(vec2 q) {
	return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453);
}

float bruit_valeur(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hache(i), hache(i + vec2(1.0, 0.0)), f.x), mix(hache(i + vec2(0.0, 1.0)), hache(i + vec2(1.0, 1.0)), f.x), f.y);
}

float poids(vec2 p, vec4 r) {
	vec2 d = abs(p - r.xy) - vec2(r.z);
	float dehors = length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
	return 1.0 - smoothstep(-fondu * 0.5, fondu * 0.5, dehors);
}

void fragment() {
	vec2 p = monde.xz;
	for (int i = 0; i < nb_trous; i++) {
		vec2 d = abs(p - trous[i].xy);
		if (max(d.x, d.y) < trous[i].z) {
			discard;
		}
	}
	vec3 couleur = vec3(0.0);
	float tapis = 0.0;
	float total = 0.0;
	for (int i = 0; i < nb_zones; i++) {
		float w = poids(p, zones_rect[i]);
		couleur += zones_couleur[i].rgb * w;
		tapis += zones_couleur[i].a * w;
		total += w;
	}
	if (total > 0.001) {
		couleur /= total;
		tapis /= total;
	}
	couleur = mix(couleur_defaut.rgb, couleur, clamp(total, 0.0, 1.0));
	// Nuances de couleur de la texture (et ancien grain en luminance si force_couleur = 0).
	vec3 h = texture(herbe, p / echelle_grain).rgb;
	vec3 f = texture(feuilles, p / (echelle_grain * 0.8)).rgb;
	float tache = texture(herbe, p / 41.0 + vec2(0.37, 0.11)).g;
	float l_h = dot(h, vec3(0.299, 0.587, 0.114)) / 0.378;
	float l_f = dot(f, vec3(0.299, 0.587, 0.114)) / 0.219;
	vec3 n_h = mix(vec3(mix(1.0, l_h, force_grain)), nuances(herbe, p / echelle_grain), force_couleur);
	vec3 n_f = mix(vec3(mix(1.0, l_f, force_grain * 1.2)), nuances(feuilles, p / (echelle_grain * 0.8)), force_couleur);
	float zone_feuilles = smoothstep(0.42, 0.58, texture(feuilles, p / 53.0).r * 1.6) * tapis;
	// Marbrures moyennes : la même texture, très agrandie, en clair/sombre et un peu de teinte.
	vec3 marb = texture(herbe, p / 9.3 + vec2(0.13, 0.71)).rgb / max(textureLod(herbe, vec2(0.5), 12.0).rgb, vec3(0.02));
	n_h *= mix(vec3(1.0), pow(marb, vec3(1.4)), force_marbrure * 2.0);
	vec3 sol = couleur * n_h;
	vec3 humus = couleur * vec3(0.92, 0.82, 0.66) * n_f;
	sol = mix(sol, humus, zone_feuilles);
	// Grandes taches (dizaines de mètres) : un peu plus clair et jaune, ou plus sombre et frais.
	float grande = smoothstep(0.2, 0.6, tache);
	sol *= mix(vec3(0.84, 0.88, 0.9), vec3(1.12, 1.1, 0.96), grande);
	vec3 relief_normale = vec3(0.5, 0.5, 1.0);
	if (avec_normales) {
		relief_normale = mix(texture(herbe_normale, p / echelle_grain).rgb, texture(feuilles_normale, p / (echelle_grain * 0.8)).rgb, zone_feuilles);
	}
	if (relief) {
		// Bords irréguliers : un peu de grain décale chaque transition.
		float frange = (texture(herbe, p / 3.1).g - 0.5) * 0.5;
		float humide = smoothstep(0.15, 0.85, peinture.g + frange * 0.6);
		sol = mix(sol, humide_couleur.rgb * mix(1.0, l_f, force_grain * 1.2), humide * 0.4);
		float roche = smoothstep(0.3, 0.7, peinture.r + frange);
		vec3 pierre = roche_couleur.rgb * mix(1.0, l_h * 1.1, force_grain * 1.6);
		sol = mix(sol, pierre, roche);
		// Bord du chemin : la peinture suit la grille du relief (bords droits, marches en biais). Trois bruits
		// le font onduler (~5 m, 1,6 m et 0,6 m), puis une trame fine mêle terre et herbe sur la transition,
		// comme le bord fondu des chemins posés (chemin.gdshader).
		float onde = (bruit_valeur(p / 5.0) - 0.5) * 0.8 + (bruit_valeur(p / 1.6 + 17.0) - 0.5) * 0.4 + (bruit_valeur(p / 0.6 + 41.0) - 0.5) * 0.2;
		float chemin = smoothstep(0.28, 0.72, peinture.b + onde * smoothstep(0.0, 0.3, peinture.b) * smoothstep(1.0, 0.7, peinture.b));
		float trame = hache(floor(p * 9.0)) - 0.5;
		chemin = clamp(chemin + trame * 0.9 * chemin * (1.0 - chemin) * 4.0, 0.0, 1.0);
		float l_t = dot(texture(terre, p / echelle_chemin).rgb, vec3(0.299, 0.587, 0.114)) / 0.362;
		vec3 n_t = mix(vec3(mix(1.0, l_t, 0.4)), nuances(terre, p / echelle_chemin), force_couleur);
		sol = mix(sol, chemin_couleur.rgb * n_t, chemin);
		if (avec_normales) {
			relief_normale = mix(relief_normale, texture(terre_normale, p / echelle_chemin).rgb, chemin);
		}
	}
	ALBEDO = sol;
	if (avec_normales) {
		// Projection plane (x, z) : la carte (OpenGL, vert = +v) penche la normale du monde le long de x et z.
		// Pas de tangentes sur le maillage du sol : on calcule la normale nous-mêmes.
		vec2 d = (relief_normale.xy * 2.0 - 1.0) * force_relief;
		vec3 n = normalize(normale_monde + vec3(d.x, 0.0, d.y));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}
}
