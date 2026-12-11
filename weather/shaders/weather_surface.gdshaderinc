// Météo pour les matériaux : paramètres globaux publiés par WeatherController
// (déclarés dans project.godot) et fonctions de surface mouillée.
//
// Utilisation dans un shader spatial :
//   #include "res://weather/shaders/weather_surface.gdshaderinc"
//   ... dans fragment(), après le calcul de albedo / roughness / normal_map (texture, 0..1) :
//   weather_apply_ground(albedo, roughness, normal_map, world_pos, world_normal, porosity,
//                        puddle_bias, cavity, TIME);   // sols
//   weather_apply_wall(albedo, roughness, normal_map, world_pos, world_normal, porosity, TIME);  // murs, toits
// Sans pluie ni humidité (nuit claire), ces fonctions ne changent rien et ne coûtent presque rien.

global uniform float weather_rain;
global uniform float weather_snow;
global uniform float weather_wetness;
global uniform float weather_puddles;
global uniform vec2 weather_wind_dir;
global uniform float weather_wind_strength;
global uniform float weather_lightning;

float weather_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float weather_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(weather_hash(i), weather_hash(i + vec2(1.0, 0.0)), u.x),
			mix(weather_hash(i + vec2(0.0, 1.0)), weather_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Masque de flaques (0..1) au point xz. flatness : normale.y du sol (les flaques ne tiennent
// que sur le plat) ; cavity : 0..1, creux du matériau (1 - AO) ; bias : tendance du sol à
// retenir l'eau (ornières, terre battue). Monte avec weather_puddles : les creux d'abord.
float weather_puddle_mask(vec2 xz, float flatness, float cavity, float bias) {
	if (weather_puddles <= 0.001) {
		return 0.0;
	}
	float n = weather_noise(xz * 0.16) * 0.6 + weather_noise(xz * 0.55 + 7.3) * 0.3
			+ weather_noise(xz * 2.1 + 3.1) * 0.1;
	float h = n * 0.8 + cavity * 0.2 + bias;
	float threshold = 1.02 - weather_puddles * 0.62;
	return smoothstep(threshold, threshold + 0.05, h) * smoothstep(0.9, 0.985, flatness);
}

// Une couche d'ondes de gouttes : gradient (x, z) de la hauteur d'eau.
vec2 weather_ripple_layer(vec2 p, float t) {
	vec2 cell = floor(p);
	vec2 grad = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = cell + vec2(float(i), float(j));
			float h = weather_hash(c);
			// Une goutte sur deux environ par cycle, plus avec la pluie forte.
			float cycle = floor(t + h * 5.0);
			if (weather_hash(c + cycle * 1.37) > 0.25 + 0.65 * weather_rain) {
				continue;
			}
			vec2 center = c + 0.5 + (vec2(weather_hash(c + 17.1 + cycle), weather_hash(c + 31.7 + cycle)) - 0.5) * 0.8;
			float phase = fract(t + h * 5.0);
			vec2 d = p - center;
			float r = length(d);
			float x = (r - phase * 1.1) * 9.0;
			float ring = sin(x * 3.14159) * exp(-x * x * 0.5);
			float fade = (1.0 - phase) * (1.0 - phase);
			grad += d / max(r, 1e-4) * ring * fade;
		}
	}
	return grad;
}

// Ondulations de la pluie à la surface des flaques (gradient xz, à ajouter à la normale).
vec2 weather_ripples(vec2 xz, float time) {
	if (weather_rain <= 0.001) {
		return vec2(0.0);
	}
	vec2 g = weather_ripple_layer(xz / 0.32, time * 1.6);
	g += weather_ripple_layer(xz / 0.27 + vec2(5.3, 1.7), time * 1.6 + 0.5);
	return g * weather_rain;
}

// Petites taches d'impact sur un sol mouillé non inondé (gouttes qui viennent de tomber).
float weather_drop_spots(vec2 xz, float time) {
	vec2 p = xz / 0.09;
	vec2 c = floor(p);
	float h = weather_hash(c);
	float life = fract(time * 0.7 + h * 9.0);
	float on = step(weather_hash(c + floor(time * 0.7 + h * 9.0)), weather_rain * 0.35);
	float d = length(fract(p) - 0.5);
	return on * smoothstep(0.35, 0.1, d) * (1.0 - life);
}

// Ruissellement sur une surface pentue ou verticale : filets d'eau qui descendent.
float weather_runoff(vec3 wpos, vec3 wnrm, float time) {
	float steep = 1.0 - abs(wnrm.y);
	if (steep < 0.2 || weather_rain <= 0.001) {
		return 0.0;
	}
	// Coordonnée horizontale le long de la surface.
	vec3 side = normalize(cross(wnrm, vec3(0.0, 1.0, 0.0)) + vec3(1e-4));
	float u = dot(wpos, side) * 9.0;
	float col = floor(u);
	float h = weather_hash(vec2(col, 3.0));
	float v = wpos.y * 1.5 + time * (0.6 + h) + h * 10.0;
	float filament = smoothstep(0.5, 0.0, abs(fract(u) - 0.5)) * step(0.6, h);
	float flow = smoothstep(0.0, 0.4, fract(v)) * smoothstep(1.0, 0.5, fract(v));
	return filament * flow * smoothstep(0.2, 0.6, steep) * weather_rain;
}

// Sol : assombrit et lisse selon l'humidité (plus si le matériau est poreux), forme les flaques
// (miroir lisse, normale à plat, ondulations de pluie), et le ruissellement sur les pentes.
void weather_apply_ground(inout vec3 albedo, inout float roughness, inout vec3 normal_map,
		vec3 wpos, vec3 wnrm, float porosity, float puddle_bias, float cavity, float time) {
	float wet = weather_wetness;
	if (wet + weather_puddles <= 0.001) {
		return;
	}
	albedo *= mix(1.0, mix(0.8, 0.45, porosity), wet);
	roughness = mix(roughness, min(roughness, mix(0.3, 0.45, porosity)), wet);
	// Taches de gouttes et filets d'eau : assombris, plus brillants.
	float spots = weather_drop_spots(wpos.xz, time) * wet;
	float run = weather_runoff(wpos, wnrm, time) * wet;
	float streak = max(spots, run);
	albedo *= 1.0 - 0.25 * streak;
	roughness = mix(roughness, 0.08, streak);

	float puddle = weather_puddle_mask(wpos.xz, wnrm.y, cavity, puddle_bias);
	if (puddle > 0.0) {
		// Eau stagnante : fond assombri, surface miroir (réflexions SSR), normale à plat + ondes.
		albedo = mix(albedo, albedo * 0.3 + vec3(0.004, 0.005, 0.006), puddle);
		roughness = mix(roughness, 0.02, puddle);
		vec2 g = weather_ripples(wpos.xz, time);
		vec3 flat_n = vec3(0.5 + g.x * 0.18, 0.5 - g.y * 0.18, 1.0);
		normal_map = mix(normal_map, flat_n, puddle * 0.92);
	}
}

// Murs, toits, troncs : assombris et lissés par l'humidité, filets d'eau sur le vertical.
void weather_apply_wall(inout vec3 albedo, inout float roughness, inout vec3 normal_map,
		vec3 wpos, vec3 wnrm, float porosity, float time) {
	float wet = weather_wetness;
	if (wet <= 0.001) {
		return;
	}
	albedo *= mix(1.0, mix(0.85, 0.55, porosity), wet);
	roughness = mix(roughness, min(roughness, 0.35), wet);
	float run = weather_runoff(wpos, wnrm, time) * wet;
	albedo *= 1.0 - 0.2 * run;
	roughness = mix(roughness, 0.06, run);
}
