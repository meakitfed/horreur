// Yeux des monstres procéduraux : sclère veinée, iris fibreux, pupille ronde ou fendue (dilatée
// dans le noir, contractée par la lampe), cornée humide. Ils reflètent la lampe (tapetum), ils ne
// brillent pas : le reflet suit l'exposition lissée (PMEyeGlow), revient surtout par la pupille,
// et reste borné sous le seuil HDR du bloom (phase 1 : plus de flash plein écran).
// Canal du maillage : COLOR.rgb = direction locale sur le globe × 0,5 + 0,5 (z = regard, x = haut).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://monsters/procedural/body/pm_noise.gdshaderinc"

uniform vec3 albedo_color : source_color = vec3(0.1, 0.05, 0.03);  // iris
uniform vec3 eye_color : source_color = vec3(1.0, 0.6, 0.2);       // reflet
uniform float idle_energy = 0.08;     // lueur propre, dans le noir
uniform float reflect_energy = 0.0;   // reflet courant (lissé côté CPU)
uniform float sharpness = 3.0;        // netteté du reflet selon l'alignement
uniform float emission_cap = 0.95;    // plafond absolu de l'énergie
uniform float eye_roughness = 0.38;
uniform float eye_specular = 0.45;
// Aspect (PMEyeTuning, phase 5).
uniform vec3 sclera_color = vec3(0.55, 0.5, 0.4);
uniform float sclera_veins = 0.5;
uniform float iris_radius = 0.62;
uniform float iris_ring = 0.6;
uniform float iris_fibers = 0.5;
uniform vec2 pupil_size = vec2(0.2, 0.2);  // demi-axes contractés (latéral, vertical)
uniform float pupil_dilate = 2.4;          // facteur maximal dans le noir
uniform float pupil_dilate_height = 1.0;   // 1 = ronde (dilatée partout), 0 = fente (en largeur)
uniform float pupil_open = 1.0;            // 0 = contractée, 1 = dilatée (PMEyeGlow)
uniform float glow_pupil = 1.0;
uniform float glow_iris = 0.35;
uniform float glow_sclera = 0.05;
uniform float cornea_clearcoat = 0.6;
uniform float cornea_roughness = 0.3;
uniform float specular_aa = 1.5;
uniform float seed_offset = 0.0;

varying vec3 eye_dir;

void vertex() {
	eye_dir = COLOR.rgb * 2.0 - 1.0;
}

void fragment() {
	vec3 d = normalize(eye_dir + vec3(0.0, 0.0, 1e-4));
	vec2 c = vec2(d.y, d.x);                 // (latéral, vertical) vus de face
	float front = smoothstep(0.0, 0.3, d.z); // l'iris n'existe que sur l'avant du globe
	float r = length(c);
	float aa = max(fwidth(r), 1e-3);
	float iris = (1.0 - smoothstep(iris_radius - aa, iris_radius + aa, r)) * front;
	float scale = mix(1.0, pupil_dilate, clamp(pupil_open, 0.0, 1.0));
	vec2 axes = pupil_size * vec2(scale, mix(1.0, scale, pupil_dilate_height));
	axes = min(axes, vec2(iris_radius * 0.92));
	float e = length(c / axes);
	float ea = max(fwidth(e), 1e-3);
	float pupil = (1.0 - smoothstep(1.0 - ea, 1.0 + ea, e)) * front;

	// Iris : fibres radiales, anneau sombre au bord.
	vec2 dir2 = r > 1e-4 ? c / r : vec2(1.0, 0.0);
	float fib = pm_fbm(vec3(dir2 * 9.0, r * 6.0 + seed_offset), 3);
	vec3 iris_col = albedo_color * mix(1.0 - iris_fibers, 1.0 + iris_fibers, fib);
	iris_col *= 1.0 - iris_ring * smoothstep(iris_radius * 0.7, iris_radius, r);
	// Sclère : veinules rouges vers l'arrière du globe.
	float vein = 1.0 - abs(pm_fbm(d * 7.0 + vec3(seed_offset), 4) * 2.0 - 1.0);
	float vm = smoothstep(0.85, 0.97, vein) * sclera_veins * (1.0 - front * 0.6);
	vec3 sclera = mix(sclera_color, vec3(0.35, 0.03, 0.02), vm);
	vec3 col = mix(sclera, iris_col, iris);
	col = mix(col, vec3(0.005), pupil);

	// Alignement normale / vue : reflet fort quand on regarde l'œil de face (lampe près des yeux).
	float align = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), sharpness);
	float energy = min(idle_energy + reflect_energy * align, emission_cap);
	float share = mix(mix(glow_sclera, glow_iris, iris), glow_pupil, pupil);
	ALBEDO = col;
	float geo_rough = clamp(length(fwidth(NORMAL)) * specular_aa, 0.0, 1.0);
	ROUGHNESS = max(eye_roughness, geo_rough);
	SPECULAR = eye_specular;
	CLEARCOAT = cornea_clearcoat;
	CLEARCOAT_ROUGHNESS = max(cornea_roughness, geo_rough);
	EMISSION = eye_color * energy * share;
}
