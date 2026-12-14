// Peau des monstres procéduraux (phase 5) : aucune branche par matière, des couches génériques
// pondérées par la matière (PMSkinPreset, materials/<id>.tres) : rampe d'albédo, relief fin
// procédural (bosses, cellules/pores, sillons, craquelures, plaques, coulures) appliqué à la normale,
// cavité (COLOR.a), humidité locale, diffusion sous la surface, kératine/tissu séparés par le masque.
// Canaux du maillage (docs/monstres/PLAN.md, phase 3) : UV.xy + UV2.x = position de repos,
// UV2.y = masque (0 kératine, 0,5 tissu, 1 chair), COLOR.rgb = teinte sRGB, COLOR.a = cavité (1 = neutre),
// CUSTOM0.x = humidité locale du corps soudé (bouche, mâchoire ; 0 si absente).
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx, sss_mode_skin;

#include "res://monsters/procedural/body/pm_noise.gdshaderinc"

// Gènes du monstre (PMMaterials).
uniform vec3 base_color : source_color = vec3(0.7, 0.68, 0.64);
uniform vec3 dark_color : source_color = vec3(0.3, 0.28, 0.27);
uniform float veins = 0.0;
uniform float spots = 0.0;
uniform float wetness = 0.2;
uniform float translucency = 0.0;
uniform float blood = 0.0;
uniform float inner_glow = 0.0;     // combo Lanterne
uniform vec3 glow_color : source_color = vec3(1.0, 0.4, 0.2);
uniform float pattern_scale = 1.0;
uniform float seed_offset = 0.0;
// Anti-flash (PMLightTuning, phase 1) : ne pas affaiblir.
uniform float roughness_min = 0.3;  // rugosité plancher
uniform float specular_aa = 1.5;    // AA spéculaire géométrique (variation de la normale à l'écran)
uniform float rim = 0.0;            // liseré seulement si la matière le demande
uniform float emission_cap = 0.35;  // plafond de toute l'émission, par canal
uniform float pulse_hz = 0.2;       // pulsation lente de cette émission
uniform float pulse_depth = 0.35;
// Matière (PMSkinPreset.SHADER_PARAMS, mêmes noms).
uniform float saturation = 0.85;
uniform float ramp_low = 0.7;
uniform float ramp_high = 1.1;
uniform float ramp_contrast = 1.0;
uniform float relief_tone = 0.4;
uniform float roughness = 0.6;
uniform float roughness_wet = 0.3;
uniform float specular = 0.4;
uniform float specular_wet = 0.6;
uniform float wet_base = 0.3;
uniform float wet_cavity = 0.6;
uniform float wet_blood = 0.6;
uniform float wet_crease = 0.2;
uniform float sss_strength = 0.15;
uniform float sss_translucency = 0.6;
uniform float transmission = 0.0;
uniform vec3 transmission_color = vec3(1.0, 0.45, 0.4);
uniform float cavity_strength = 0.7;
uniform vec3 cavity_color = vec3(0.3, 0.2, 0.2);
uniform float cavity_ao = 0.8;
uniform float cavity_light_affect = 0.25;
uniform float micro_cavity = 0.5;
uniform float relief_freq = 18.0;
uniform float relief_depth = 0.003;  // mètres, déjà multipliés par l'échelle du monstre
uniform float relief_bumps = 0.5;
uniform float relief_cells = 0.0;
uniform float relief_pores = 0.0;
uniform float cell_freq = 1.0;
uniform float cell_edge_width = 0.1;
uniform float pore_size = 0.15;
uniform float pore_darken = 0.2;
uniform float groove_strength = 0.0;
uniform float groove_freq = 40.0;
uniform vec3 groove_axis = vec3(0.0, 1.0, 0.0);
uniform float groove_warp = 0.0;
uniform float groove_warp_freq = 3.0;
uniform float groove_sharpness = 0.5;
uniform float groove_darken = 0.4;
uniform float crack_strength = 0.0;
uniform float crack_freq = 5.0;
uniform float crack_width = 0.05;
uniform float crack_darken = 0.5;
uniform vec3 crack_emission = vec3(0.0);
uniform float material_emission_cap = 0.0;
uniform float patch_strength = 0.0;
uniform vec3 patch_color = vec3(0.5);
uniform float patch_freq = 4.0;
uniform float patch_relief = 0.0;
uniform float patch_roughness = 0.8;
uniform float drip_strength = 0.0;
uniform float drip_freq = 9.0;
uniform float drip_lighten = 0.15;
uniform vec3 keratin_tint = vec3(1.0, 0.97, 0.9);
uniform float keratin_roughness = 0.45;
uniform float keratin_relief = 0.3;
uniform float cloth_roughness = 0.9;
// Texture de hauteur CC0 facultative (canal R), triplanaire sur la position de repos.
uniform bool use_detail_tex = false;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float detail_tex_scale = 4.0;
uniform float detail_tex_strength = 0.5;

varying vec3 rest_pos;
varying vec3 model_normal;
varying float wet_local;

void vertex() {
	rest_pos = vec3(UV.x, UV.y, UV2.x) * pattern_scale + vec3(seed_offset);
	model_normal = NORMAL;
	wet_local = clamp(CUSTOM0.x, 0.0, 1.0);
}

// Hauteur triplanaire de la texture (poids : normale du modèle, motif : position de repos).
float tex_height(vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= max(w.x + w.y + w.z, 1e-4);
	vec3 q = p * detail_tex_scale;
	return texture(detail_tex, q.zy).r * w.x + texture(detail_tex, q.xz).r * w.y + texture(detail_tex, q.xy).r * w.z;
}

// Plafonne une émission en gardant sa teinte (aucun canal au-dessus de cap).
vec3 cap_hue(vec3 c, float cap) {
	float m = max(max(c.r, c.g), c.b);
	return m > cap ? c * (cap / m) : c;
}

void fragment() {
	vec3 p = rest_pos;
	float mask = UV2.y;
	float flesh = smoothstep(0.75, 0.95, mask);
	float keratin = 1.0 - smoothstep(0.1, 0.3, mask);
	float cloth = clamp(1.0 - flesh - keratin, 0.0, 1.0);
	float occ = clamp(COLOR.a, 0.0, 1.0);
	float fw = length(fwidth(p));
	float n = pm_fbm(p * 6.0, 4);

	// --- Relief fin (h ~ -1..1 : négatif = creux) ---
	vec3 q = p * relief_freq;
	float bumps = pm_fbm(q, 4) - 0.47;
	float h = bumps * relief_bumps * pm_lod_fade(relief_freq * 4.0, fw);
	float pore = 0.0;
	if (relief_cells + relief_pores > 0.001) {
		vec2 c = pm_cells(q * cell_freq);
		float f = pm_lod_fade(relief_freq * cell_freq, fw);
		float edge = (1.0 - smoothstep(0.0, cell_edge_width, c.y - c.x)) * f;
		pore = (1.0 - smoothstep(0.0, pore_size, c.x)) * f;
		h -= edge * relief_cells + pore * relief_pores;
	}
	float groove = 0.0;
	if (groove_strength > 0.001) {
		vec3 axis = normalize(groove_axis + vec3(0.0, 1e-5, 0.0));
		float coord = dot(p, axis) * groove_freq + pm_fbm(p * groove_warp_freq, 3) * groove_warp;
		groove = 1.0 - smoothstep(0.0, mix(1.0, 0.05, groove_sharpness), abs(sin(coord)));
		groove *= pm_lod_fade(groove_freq * 0.3183, fw);
		h -= groove * groove_strength;
	}
	float crack = 0.0;
	if (crack_strength > 0.001) {
		float r = abs(pm_fbm(p * crack_freq, 4) - 0.47);
		crack = (1.0 - smoothstep(0.0, crack_width, r)) * pm_lod_fade(crack_freq * 4.0, fw);
		h -= crack * crack_strength;
	}
	float patch_m = 0.0;
	if (patch_strength > 0.001) {
		patch_m = smoothstep(0.45, 0.7, pm_fbm(p * patch_freq + 7.0, 4)) * patch_strength;
		h += patch_m * patch_relief * (pm_vnoise(q * 3.0) - 0.3) * pm_lod_fade(relief_freq * 3.0, fw);
	}
	float drip = 0.0;
	if (drip_strength > 0.001) {
		drip = smoothstep(0.55, 0.8, pm_fbm(vec3(p.x * drip_freq, p.y * drip_freq * 0.17, p.z * drip_freq), 4)) * drip_strength;
		h += drip * 0.6;
	}
	if (use_detail_tex) {
		h += (tex_height(p, model_normal) - 0.5) * 2.0 * detail_tex_strength;
	}
	// Kératine : fines stries le long de la corne / griffe ; tissu : presque lisse.
	float ker_h = (pm_vnoise(vec3(p.x * 40.0, p.y * 4.0, p.z * 40.0)) - 0.5) * keratin_relief;
	h = mix(h, ker_h, keratin);
	h *= 1.0 - cloth * 0.7;
	NORMAL = pm_bump_normal(NORMAL, VERTEX, h * relief_depth);

	// --- Albédo ---
	// max() : l’interpolation peut donner un infime négatif au bord des petites pièces (ongles),
	// et pow(négatif) = NaN, que le bloom étale en grosse tache blanche.
	vec3 vc = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)); // teinte de sommet pensée en sRGB
	vc = mix(vec3(dot(vc, vec3(0.2126, 0.7152, 0.0722))), vc, saturation);
	float t = clamp(0.5 + (n - 0.47) * ramp_contrast + h * relief_tone, 0.0, 1.0);
	vec3 col = vc * mix(ramp_low, ramp_high, t);
	col = mix(col, patch_color * mix(0.8, 1.1, n), patch_m * flesh);
	col *= 1.0 - groove * groove_darken;
	col *= 1.0 - crack * crack_darken;
	col *= 1.0 - pore * pore_darken;
	col *= 1.0 + drip * drip_lighten;
	// Veines sombres (bruit « ridgé »), taches, sang (gènes).
	float v = 1.0 - abs(pm_fbm(p * 3.5 + 11.0, 4) * 2.0 - 1.0);
	float vein_mask = smoothstep(0.86, 0.97, v) * veins * flesh;
	col = mix(col, dark_color * vec3(0.6, 0.55, 0.9), vein_mask * 0.8);
	float sp = smoothstep(0.62, 0.68, pm_vnoise(p * 9.0 + 5.0));
	col = mix(col, dark_color, sp * spots * 0.7 * flesh);
	float streak = smoothstep(0.55, 0.85, pm_fbm(vec3(p.x * 14.0, p.y * 2.0, p.z * 14.0), 4));
	float bl = streak * blood * flesh;
	col = mix(col, vec3(0.28, 0.01, 0.01), bl * 0.85);
	// Kératine (dents, griffes, cornes) et tissu : couleur brute, sèche.
	col = mix(col, vc * keratin_tint * mix(0.85, 1.1, n), keratin);
	col = mix(col, vc * mix(0.8, 1.05, n), cloth);
	// Cavité (couleur de sommet) + creux du relief fin : les creux sombres portent le contraste.
	float cav = clamp((1.0 - occ) * cavity_strength + max(-h, 0.0) * micro_cavity, 0.0, 1.0);
	col = mix(col, col * cavity_color, cav);

	// --- Humidité locale : bouche (CUSTOM0.x), cavités (orbites, plis), sang, creux fins ;
	// pas la kératine ni le tissu. Le gène « humidité » module, sans jamais assécher la bouche.
	float local_wet = max(wet_local, (1.0 - occ)) * wet_cavity;
	float wet = wetness * wet_base + local_wet * mix(0.5, 1.0, wetness) + bl * wet_blood + max(-h, 0.0) * wet_crease * wetness;
	wet = clamp(wet, 0.0, 1.0) * (1.0 - keratin) * (1.0 - cloth);
	// Albédo plafonné (aucune matière réelle ne renvoie plus de ~85 %) : une peau claire sous la
	// lampe de près ne sature plus en blanc.
	ALBEDO = min(col * mix(1.0, 0.85, wet), vec3(0.8));
	float rough = mix(roughness, roughness_wet, wet);
	rough = mix(rough, patch_roughness, patch_m * flesh);
	rough = mix(rough, keratin_roughness, keratin);
	rough = mix(rough, cloth_roughness, cloth);
	// Rugosité plancher + AA spéculaire sur la normale perturbée : pas de scintillement.
	float geo_rough = clamp(length(fwidth(NORMAL)) * specular_aa, 0.0, 1.0);
	ROUGHNESS = max(max(rough, roughness_min), geo_rough);
	SPECULAR = mix(specular, specular_wet, wet);
	RIM = rim;
	RIM_TINT = 0.4;
	AO = mix(1.0, occ, cavity_ao);
	AO_LIGHT_AFFECT = cavity_light_affect;
	// Chair : diffusion et transmission (la lampe derrière une membrane la fait rougeoyer, sans émission).
	BACKLIGHT = base_color * transmission_color * (transmission + translucency) * flesh;
	SSS_STRENGTH = (sss_strength + translucency * sss_translucency) * flesh;

	// --- Émission (cendre, Lanterne) : bornée sous le seuil du bloom et pulsée lentement ---
	vec3 glow = cap_hue(crack_emission * crack * flesh, material_emission_cap);
	glow += glow_color * inner_glow * flesh * (0.25 + 0.75 * smoothstep(0.5, 0.9, v)) * 0.6;
	float pulse = 1.0 - pulse_depth * (0.5 + 0.5 * sin(TIME * 6.2831853 * pulse_hz + seed_offset));
	EMISSION = cap_hue(glow, emission_cap) * pulse;
}
