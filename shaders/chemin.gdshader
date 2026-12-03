// Chemins de terre : texture CC0 en coordonnées du monde (continu d'une zone à l'autre) et bords
// irréguliers, mangés par l'herbe, le long des côtés. 03/12 : la couleur de la texture (ses nuances autour de
// « couleur »), sa carte de relief, et un bord fondu (tramé, « alpha hash ») au lieu d'une coupe nette.
shader_type spatial;

#include "res://shaders/toon_lumiere.gdshaderinc"

uniform sampler2D terre : filter_linear_mipmap, repeat_enable;
uniform vec4 couleur : source_color = vec4(0.56, 0.46, 0.33, 1.0);
uniform vec2 taille = vec2(4.0, 10.0);
// Côtés à effranger : x pour les bords gauche/droite, y pour haut/bas (1 = oui).
uniform vec2 effranger = vec2(1.0, 1.0);
uniform float bord = 0.7;
uniform float force_grain = 0.4;
uniform float clarte = 0.78;
uniform float force_couleur = 0.85;
uniform sampler2D terre_normale : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool avec_normales = false;
uniform float force_relief = 0.8;
// Largeur (m) du fondu entre l'herbe et la terre, au bord du chemin.
uniform float fondu_bord = 0.45;

varying vec3 monde;
varying vec3 normale_monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 m = vec2(min(UV.x, 1.0 - UV.x) * taille.x, min(UV.y, 1.0 - UV.y) * taille.y);
	float d = min(mix(1e3, m.x, effranger.x), mix(1e3, m.y, effranger.y));
	float bruit = texture(terre, monde.xz / 9.0).r;
	float limite = bord * (0.35 + bruit * 1.3);
	if (d < limite) {
		discard;
	}
	vec2 uv = monde.xz / 2.5;
	vec3 t = texture(terre, uv).rgb;
	float l = dot(t, vec3(0.299, 0.587, 0.114)) / 0.362;
	vec3 moyenne = max(textureLod(terre, vec2(0.5), 12.0).rgb, vec3(0.02));
	vec3 n_t = mix(vec3(mix(1.0, l, force_grain)), t / moyenne, force_couleur);
	ALBEDO = couleur.rgb * clarte * n_t;
	// Bord fondu : tramé de 0 à 1 sur « fondu_bord » mètres après la limite (reste dans la passe opaque).
	ALPHA = smoothstep(limite, limite + fondu_bord, d);
	ALPHA_HASH_SCALE = 1.0;
	if (avec_normales) {
		vec2 dn = (texture(terre_normale, uv).rg * 2.0 - 1.0) * force_relief;
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(normale_monde + vec3(dn.x, 0.0, dn.y)), 0.0)).xyz);
	}
}
