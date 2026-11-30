// Éclairage toon commun (P-31), partagé par toon, sol, chemin et cape : la même lumière partout,
// pour que des modèles d'origines différentes aient l'air du même jeu.
// Ombre : teinte froide et claire (jamais noire), frontière ombre/lumière un peu fondue,
// ombres portées au bord doux, et un liseré de lumière sur les bords de profil côté éclairé.
uniform vec4 teinte_ombre : source_color = vec4(0.40, 0.43, 0.64, 1.0);
uniform float seuil_ombre : hint_range(0.0, 1.0) = 0.5;
uniform float douceur : hint_range(0.0, 0.2) = 0.05;
uniform float force_lisere : hint_range(0.0, 1.0) = 0.22;

void light() {
	float ndl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	// Forme et ombre portée ensemble (ATTENUATION en pleine ombre reste vers 0,5 avec le flou des ombres :
	// les seuiller séparément les effaçait du sol).
	float eclaire = smoothstep(seuil_ombre - douceur, seuil_ombre + douceur, ndl * ATTENUATION);
	// Lumières ponctuelles : rien hors de portée (ATTENUATION = 0). Sans ce facteur, la teinte d'ombre
	// recevait la lumière partout dans ses grappes : grande nappe colorée en blocs (P-26, boule rouge du feu).
	DIFFUSE_LIGHT += mix(teinte_ombre.rgb, vec3(1.0), eclaire) * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION);
	// Liseré : bords presque de profil, côté éclairé, jamais sur les sols (normale vers le haut).
	if (force_lisere > 0.0 && LIGHT_IS_DIRECTIONAL) {
		float profil = smoothstep(0.62, 0.82, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
		vec3 haut = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		float paroi = 1.0 - smoothstep(0.55, 0.85, dot(NORMAL, haut));
		DIFFUSE_LIGHT += profil * paroi * eclaire * force_lisere * LIGHT_COLOR / PI;
	}
}
