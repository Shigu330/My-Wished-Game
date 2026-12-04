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
// Chemins d'un relief, calculés à chaque point (SUIVI P-229) : avant, la peinture des sommets (grille de 0,5 m) donnait
// des marches aux coins, et le fondu des bouts coupait le chemin d'une bande d'herbe à chaque raccord entre deux
// tronçons. Bandes en coordonnées du tronçon : centre (x, z) et demi-côtés (x, z) ; Sol.chemins_relief les pose
// (un bout qui touche le bord du tronçon le dépasse). Leur union est adoucie : coins arrondis, jonctions en congé.
uniform int nb_bandes = 0;
uniform vec4 bandes[32];
// Demi-côté du tronçon : près de son bord, la terre prend la teinte commune de l'étage (« chemin_bord »), pour que
// deux tronçons voisins se raccordent sans changement de couleur.
uniform float demi_troncon = 0.0;
uniform vec4 chemin_bord : source_color = vec4(0.55, 0.47, 0.33, 1.0);
uniform float fondu_couleur_bord = 6.0;
// Sol plat de l'étage : rectangles laissés au sol d'un relief (centre x, z et demi-côtés x, z ; Sol.trous_reliefs).
uniform int nb_trous = 0;
uniform vec4 trous[16];

// Variation du sol à grande échelle (plan studio é18, T-1 ; etages.json › sol_varie, Sol.varier) : chez les
// références, le sol change tous les quelques mètres. Un bruit large fait passer l'herbe à des taches de terre et
// de feuilles mortes, ou à une herbe moussue plus sombre ; le sol fonce au pied de la paroi, autour du cœur de
// l'étage et sous le tapis de feuilles des bois. Éteint par défaut : les étages sans « sol_varie » ne changent pas.
uniform bool varie = false;
// Boue et feuilles mortes (brown_mud_leaves_01, en niveaux de gris, moyenne 0,5) : le grain des taches de terre.
uniform sampler2D boue : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float echelle_varie = 22.0;
// En linéaire (comme les couleurs des zones), passées par Sol.varier : même rendu sur tous les moteurs de rendu.
uniform vec4 terre_couleur = vec4(0.13, 0.08, 0.04, 1.0);
uniform vec4 mousse_couleur = vec4(0.04, 0.08, 0.025, 1.0);
// Part du sol (0..1) en taches de terre et en herbe moussue ; le tapis de feuilles d'une zone ajoute de la terre.
uniform float part_terre = 0.22;
uniform float part_mousse = 0.25;
uniform float terre_sous_bois = 0.25;
// Pied de la paroi : centre de l'étage (x, z), rayon de la paroi, largeur de la bande sombre et force (0..1).
uniform vec2 centre_etage = vec2(0.0);
uniform float rayon_paroi = 0.0;
uniform float largeur_pied = 14.0;
uniform float pied_paroi = 0.0;
// Pied du cœur de l'étage (racine maîtresse) : centre (x, z) et rayon, largeur et force.
uniform vec3 coeur = vec3(0.0);
uniform float largeur_coeur = 10.0;
uniform float pied_coeur = 0.0;
// Sous les bois : le sol fonce avec le tapis de feuilles de la zone (0..1).
uniform float sous_bois = 0.0;

varying vec3 monde;
varying vec4 peinture;
varying vec3 normale_monde;
varying vec2 local_xz;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_xz = VERTEX.xz;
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
// Hachage entier (mélange de Thomas Wang, domaine public) : avant, fract(sin(…)) perdait sa précision sur les
// cartes graphiques pour les grands nombres (un point à 100 m, la trame à 9 cases par mètre) ; des cases voisines
// prenaient la même valeur et le bruit se lisait en plaques à bords droits (é18 a, vu sur le PC dans la clairière).
uint melange(uint s) {
	s = (s ^ 61u) ^ (s >> 16u);
	s *= 9u;
	s = s ^ (s >> 4u);
	s *= 668265261u;
	s = s ^ (s >> 15u);
	return s;
}

float hache(vec2 q) {
	// Décalés de 65 536 avant le passage en entier non signé : la conversion d'un entier NÉGATIF en non signé n'est
	// pas la même sur toutes les cartes graphiques (essai sur le PC du 04/12 : à x < 0, la clairière et le Bois, le
	// bruit restait à 0 et tout le sol passait en terre sombre ; le rendu logiciel du cloud ne le montrait pas).
	ivec2 i = ivec2(floor(q)) + ivec2(65536);
	uint h = melange(uint(i.x) * 1597334677u ^ melange(uint(i.y) + 3812015801u));
	return float(h >> 8u) / 16777215.0;
}

float bruit_valeur(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hache(i), hache(i + vec2(1.0, 0.0)), f.x), mix(hache(i + vec2(0.0, 1.0)), hache(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Distance signée à une bande (négative dedans), coins arrondis de rayon r.
float distance_bande(vec2 q, vec4 b, float r) {
	vec2 d = abs(q - b.xy) - (b.zw - vec2(r));
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - r;
}

// Union adoucie de deux distances (congé de largeur k).
float union_douce(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

// Chemins sinueux (plan studio é20, V-4 ; etages.json › sol_varie › chemin) : les chemins droits se courbent en
// méandres doux (« sinueux » m d'écart au plus, une onde tous les « onde » m) et leur largeur varie
// (« largeur_varie », part du demi-côté court). Le décalage suit les coordonnées du MONDE : deux tronçons voisins
// courbent leur chemin de la même façon et se raccordent. Les sentiers courts (portes) ne bougent presque pas,
// pour rester collés à leur porte. 0 = chemins droits (étages sans ce réglage).
uniform float chemin_sinueux = 0.0;
uniform float chemin_onde = 26.0;
uniform float chemin_largeur_varie = 0.0;

// Décalage (m) du point p du monde pour les méandres : deux bruits doux, centrés, entre -1 et 1 environ.
vec2 meandre(vec2 p) {
	vec2 a = vec2(bruit_valeur(p / chemin_onde + vec2(3.1, 7.7)), bruit_valeur(p / chemin_onde + vec2(9.4, 1.3)));
	vec2 b = vec2(bruit_valeur(p / (chemin_onde * 0.43) + vec2(5.5, 2.2)), bruit_valeur(p / (chemin_onde * 0.43) + vec2(1.9, 6.6)));
	return ((a - 0.5) * 2.6 + (b - 0.5) * 0.9) * chemin_sinueux;
}

// Part de chemin (0..1) au point q du tronçon (p : le même point dans le monde) : 1 dedans, 0 dehors, en fondu sur
// le bord (même fondu que la peinture d'avant : 0,45 × le demi-côté court, entre 0,3 et 1,8 m ; le plus étroit des
// chemins proches, pour qu'un sentier qui touche une place ne se fonde pas à leur jonction).
float part_chemin(vec2 q, vec2 p) {
	float d = 1e3;
	float f = 1.8;
	vec2 dec = chemin_sinueux > 0.0 ? meandre(p) : vec2(0.0);
	float largeur = 1.0 + (bruit_valeur(p / 9.0 + vec2(4.4, 8.8)) - 0.5) * 2.0 * chemin_largeur_varie;
	for (int i = 0; i < nb_bandes; i++) {
		vec4 b = bandes[i];
		float court = min(b.z, b.w);
		float long_ = max(b.z, b.w);
		// Un sentier court (moins de 6 m de long) ne bouge pas ; un chemin long suit tout le méandre.
		vec2 qi = q + dec * smoothstep(3.0, 8.0, long_);
		// La largeur varie sur le côté court seulement.
		b.zw = b.z < b.w ? vec2(b.z * largeur, b.w) : vec2(b.z, b.w * largeur);
		float di = distance_bande(qi, b, min(court * 0.6, 1.2));
		if (di < 2.0) {
			f = min(f, clamp(court * 0.45, 0.3, 1.8));
		}
		// Deux longs chemins qui se croisent se raccordent en grande courbe (le coin est coupé, comme un vrai
		// sentier) ; un sentier court garde un petit congé, pour rester collé à sa porte.
		d = i == 0 ? di : union_douce(d, di, mix(2.0, 5.0, smoothstep(8.0, 12.0, long_)));
	}
	return clamp(-d / f + 0.5, 0.0, 1.0);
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
		if (d.x < trous[i].z && d.y < trous[i].w) {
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
	if (varie) {
		// Deux bruits larges (≈ echelle_varie et un tiers) pour la forme des taches, un grain fin pour leur bord.
		// Ramenés de 0,5 ± 0,16 à 0,5 ± 0,29 (écart type mesuré) : « part_terre » 0,06 couvre alors ≈ 7 % du sol, et
		// « part_mousse » 0,3 ≈ 25 %.
		// Les deux bruits sont tournés (≈ 33° et 79°) : leurs cases ne suivent pas les axes du monde.
		// Le point est aussi déformé par un bruit moyen (± 4 m) : les taches ont des contours souples, jamais carrés.
		vec2 pw = p + (vec2(bruit_valeur(p / 9.0 + vec2(5.2, 1.3)), bruit_valeur(p / 9.0 + vec2(8.7, 4.1))) - 0.5) * 8.0;
		vec2 r1 = mat2(vec2(0.839, 0.545), vec2(-0.545, 0.839)) * pw;
		vec2 r2 = mat2(vec2(0.191, 0.982), vec2(-0.982, 0.191)) * pw;
		float v = bruit_valeur(r1 / echelle_varie) * 0.65 + bruit_valeur(r2 / (echelle_varie * 0.37) + vec2(7.3, 2.9)) * 0.35;
		v = clamp((v - 0.5) * 1.8 + 0.5, 0.0, 1.0);
		float bord_t = (bruit_valeur(r2 / 1.3 + vec2(11.0, 5.0)) - 0.5) * 0.12;
		float seuil_terre = part_terre + tapis * terre_sous_bois;
		// « part_terre » et « terre_sous_bois » à 0 : aucune tache de terre (le bruit, ramené à 0..1, touche 0 par endroits).
		float t_terre = seuil_terre > 0.001 ? smoothstep(seuil_terre + 0.03, seuil_terre - 0.05, v + bord_t) : 0.0;
		float t_mousse = smoothstep(1.0 - part_mousse - 0.12, 1.0 - part_mousse + 0.08, v + bord_t);
		// Terre et feuilles : la couleur de terre et le grain de la boue aux feuilles mortes (moyenne 0,5).
		float g_b = texture(boue, p / echelle_grain).r * 2.0;
		vec3 terre_sol = terre_couleur.rgb * mix(1.0, g_b, 0.5);
		// Herbe moussue : la même herbe de la zone, un peu plus sombre et plus froide (jamais une couleur fixe : dans la
		// clairière, plus claire, une couleur fixe faisait de grandes taches très sombres, essai sur le PC du 04/12).
		vec3 mousse_sol = sol * vec3(0.84, 0.93, 0.8);
		sol = mix(sol, mousse_sol, t_mousse);
		sol = mix(sol, terre_sol, t_terre);
		// Le sol fonce et verdit au pied de la paroi et du cœur, et fonce sous les bois.
		float frange = (bruit_valeur(r1 / 4.0 + vec2(3.0, 9.0)) - 0.5) * 6.0;
		float pied = 0.0;
		if (rayon_paroi > 0.0) {
			pied = (1.0 - smoothstep(0.0, largeur_pied, rayon_paroi - length(p - centre_etage) + frange)) * pied_paroi;
		}
		if (coeur.z > 0.0) {
			pied = max(pied, (1.0 - smoothstep(0.0, largeur_coeur, length(p - coeur.xy) - coeur.z + frange)) * pied_coeur);
		}
		sol = mix(sol, mousse_couleur.rgb * n_h * 0.7, pied * 0.6);
		sol *= 1.0 - pied * 0.25 - tapis * sous_bois * 0.3;
	}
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
		// P-229 : la part de chemin est calculée à chaque point quand le relief donne ses bandes (sinon, la peinture).
		float b_ch = nb_bandes > 0 ? part_chemin(local_xz, p) : peinture.b;
		float onde = (bruit_valeur(p / 5.0) - 0.5) * 0.8 + (bruit_valeur(p / 1.6 + 17.0) - 0.5) * 0.4 + (bruit_valeur(p / 0.6 + 41.0) - 0.5) * 0.2;
		float chemin = smoothstep(0.28, 0.72, b_ch + onde * smoothstep(0.0, 0.3, b_ch) * smoothstep(1.0, 0.7, b_ch));
		// Mélange fin de terre et d'herbe sur la transition : un bruit doux (avant, des cases de 11 cm se voyaient en
		// petits carrés, P-229).
		float trame = bruit_valeur(p * 7.0 + vec2(23.0, 7.0)) - 0.5;
		chemin = clamp(chemin + trame * 0.9 * chemin * (1.0 - chemin) * 4.0, 0.0, 1.0);
		float l_t = dot(texture(terre, p / echelle_chemin).rgb, vec3(0.299, 0.587, 0.114)) / 0.362;
		vec3 n_t = mix(vec3(mix(1.0, l_t, 0.4)), nuances(terre, p / echelle_chemin), force_couleur);
		vec3 terre_ch = chemin_couleur.rgb;
		if (demi_troncon > 0.0) {
			float au_bord = demi_troncon - max(abs(local_xz.x), abs(local_xz.y));
			terre_ch = mix(chemin_bord.rgb, terre_ch, smoothstep(0.0, fondu_couleur_bord, au_bord));
		}
		sol = mix(sol, terre_ch * n_t, chemin);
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
