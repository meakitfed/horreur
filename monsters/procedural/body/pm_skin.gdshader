// Peau procédurale des monstres procéduraux : bruit 3D sur la position de repos (UV.xy, UV2.x),
// masque chair / tissu / kératine dans UV2.y. Aucune texture : rien à générer par monstre.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 base_color : source_color = vec3(0.7, 0.68, 0.64);
uniform vec3 dark_color : source_color = vec3(0.3, 0.28, 0.27);
uniform int skin_type = 0;          // PMGeneTable.SkinKind
uniform float veins = 0.0;
uniform float spots = 0.0;
uniform float wetness = 0.2;
uniform float translucency = 0.0;
uniform float blood = 0.0;
uniform float inner_glow = 0.0;     // combo Lanterne
uniform vec3 glow_color : source_color = vec3(1.0, 0.4, 0.2);
uniform float pattern_scale = 1.0;
uniform float seed_offset = 0.0;
// Anti-flash (réglages PMLightTuning, posés par PMMaterials).
uniform float roughness_min = 0.3;  // rugosité plancher
uniform float specular_aa = 1.5;    // AA spéculaire géométrique (variation de la normale à l'écran)
uniform float rim = 0.0;            // liseré seulement si la matière le demande
uniform float emission_cap = 0.35;  // plafond de l'émission (cendre, Lanterne), par canal
uniform float pulse_hz = 0.2;       // pulsation lente de cette émission
uniform float pulse_depth = 0.35;

varying vec3 rest_pos;
varying float mask;

float hash3(vec3 pin) {
	vec3 p = fract(pin * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

float fbm(vec3 pin) {
	vec3 p = pin;
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	rest_pos = vec3(UV.x, UV.y, UV2.x) * pattern_scale + vec3(seed_offset);
	mask = UV2.y;
}

void fragment() {
	vec3 p = rest_pos;
	float flesh = smoothstep(0.75, 0.95, mask);
	float keratin = 1.0 - smoothstep(0.1, 0.3, mask);
	float n = fbm(p * 6.0);
	// Couleurs de sommet pensées en sRGB : passage en linéaire.
	vec3 vc = pow(COLOR.rgb, vec3(2.2));
	vec3 col = vc * mix(0.8, 1.15, n);
	float rough = 0.6;
	vec3 emit = vec3(0.0);

	if (skin_type == 1) { // chair à vif : stries musculaires
		float stri = sin((p.y + n * 0.3) * 160.0) * 0.5 + 0.5;
		col = mix(col, col * vec3(1.25, 0.7, 0.7), stri * 0.4 * flesh);
		rough = 0.35;
	} else if (skin_type == 2) { // écorce : sillons verticaux
		float grain = abs(sin((p.x + p.z) * 40.0 + fbm(p * 3.0) * 8.0));
		col *= mix(0.45, 1.1, smoothstep(0.0, 0.5, grain));
		rough = 0.95;
	} else if (skin_type == 3) { // moisissure : plaques duveteuses
		float m = smoothstep(0.45, 0.7, fbm(p * 4.0 + 7.0));
		col = mix(col, vec3(0.62, 0.68, 0.48), m * flesh);
		rough = mix(0.7, 1.0, m);
	} else if (skin_type == 4) { // plastique : lisse, brillant, coutures
		col = vc;
		rough = 0.22;
		float seam = 1.0 - smoothstep(0.0, 0.012, abs(fract(p.y * 3.0) - 0.5));
		col *= 1.0 - seam * 0.5 * flesh;
	} else if (skin_type == 5) { // cire : coulures lisses
		float drip = smoothstep(0.55, 0.8, fbm(vec3(p.x * 9.0, p.y * 1.5, p.z * 9.0)));
		col = mix(col, col * 1.15, drip);
		rough = 0.4;
	} else if (skin_type == 6) { // cendre : craquelures incandescentes
		float cr = 1.0 - smoothstep(0.0, 0.05, abs(fbm(p * 5.0) - 0.5));
		emit += vec3(1.0, 0.35, 0.08) * cr * 0.8 * flesh;
		rough = 1.0;
	} else if (skin_type == 7) { // noyé : marbrures bleues, gonflé, luisant
		float mb = fbm(p * 3.0 + 3.0);
		col = mix(col, vec3(0.35, 0.4, 0.55), smoothstep(0.4, 0.7, mb) * 0.6);
		rough = 0.25;
	} else {
		rough = 0.58;
	}

	// Veines sombres (bruit « ridgé »).
	float v = 1.0 - abs(fbm(p * 3.5 + 11.0) * 2.0 - 1.0);
	float vein_mask = smoothstep(0.86, 0.97, v) * veins * flesh;
	col = mix(col, dark_color * vec3(0.6, 0.55, 0.9), vein_mask * 0.8);
	// Taches.
	float sp = smoothstep(0.62, 0.68, vnoise(p * 9.0 + 5.0));
	col = mix(col, dark_color, sp * spots * 0.7 * flesh);
	// Sang : coulures plus fréquentes en bas et sous les orifices.
	float streak = smoothstep(0.55, 0.85, fbm(vec3(p.x * 14.0, p.y * 2.0, p.z * 14.0)));
	float bl = streak * blood * flesh;
	col = mix(col, vec3(0.28, 0.01, 0.01), bl * 0.85);

	// Kératine (dents, griffes, cornes) : couleur brute, sèche.
	col = mix(col, vc * mix(0.85, 1.1, n), keratin);
	rough = mix(rough, 0.45, keratin);
	float wet = clamp(wetness + bl * 0.6, 0.0, 1.0) * (1.0 - keratin);
	ALBEDO = col * mix(1.0, 0.85, wet);
	// Rugosité plancher + AA spéculaire : les petits reflets ne scintillent plus d'une image à l'autre.
	vec3 dn = fwidth(NORMAL);
	float geo_rough = clamp(length(dn) * specular_aa, 0.0, 1.0);
	ROUGHNESS = max(max(mix(rough, 0.12, wet), roughness_min), geo_rough);
	SPECULAR = mix(0.4, 0.7, wet);
	RIM = rim;
	RIM_TINT = 0.4;
	BACKLIGHT = base_color * vec3(1.0, 0.45, 0.4) * translucency * flesh;
	SSS_STRENGTH = 0.15 + translucency * 0.6;
	vec3 glow = emit + glow_color * inner_glow * flesh * (0.25 + 0.75 * smoothstep(0.5, 0.9, v)) * 0.6;
	// Émission bornée sous le seuil du bloom et pulsée lentement (pas de clignotement).
	float pulse = 1.0 - pulse_depth * (0.5 + 0.5 * sin(TIME * 6.2831853 * pulse_hz + seed_offset));
	EMISSION = min(glow, vec3(emission_cap)) * pulse;
}
