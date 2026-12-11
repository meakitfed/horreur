shader_type spatial;
// Rideau de pluie lointaine : cylindre centré sur la caméra, vu de l'intérieur, couvert de
// traînées verticales qui défilent (penchées par le vent). Fondu contre le décor (profondeur)
// pour ne pas couper le relief net, et noyé dans le brouillard au loin.
render_mode blend_mix, depth_draw_never, cull_front, unshaded, shadows_disabled;

global uniform float weather_rain;
global uniform float weather_lightning;
global uniform vec2 weather_wind_dir;
global uniform float weather_wind_strength;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float opacity : hint_range(0.0, 1.0) = 0.5;
uniform float radius = 30.0;
uniform float half_height = 30.0;
uniform float fall_speed = 9.0;
uniform vec3 tint : source_color = vec3(0.32, 0.36, 0.42);
// Graine du rideau (deux rideaux ne doivent pas se ressembler).
uniform float seed = 0.0;

varying vec3 w_pos;

float chash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Une couche de traînées : colonnes de largeur `col` (m), traînées de longueur `len` (m).
float streaks(vec2 p, float col, float len, float speed, float s, float t) {
	float c = floor(p.x / col);
	float h = chash(vec2(c, s));
	float x = fract(p.x / col) - 0.5;
	float y = (p.y + t * speed * (0.85 + 0.3 * h)) / len + h * 13.0;
	float seg = fract(y);
	float on = step(0.55, chash(vec2(c, floor(y) + s)));
	return on * smoothstep(0.18, 0.0, abs(x)) * smoothstep(0.0, 0.3, seg) * smoothstep(1.0, 0.6, seg);
}

void fragment() {
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 rel = w_pos - center;
	float ang = atan(rel.z, rel.x);
	// Pente due au vent : décalage horizontal selon la hauteur (composante tangente au cylindre).
	vec2 tang = vec2(-sin(ang), cos(ang));
	float slant = dot(weather_wind_dir, tang) * weather_wind_strength / max(fall_speed, 0.1);
	vec2 p = vec2(ang * radius + rel.y * slant, w_pos.y);
	float v = streaks(p, 0.11, 1.6, fall_speed, seed, TIME) * 0.6
			+ streaks(p + vec2(3.7, 0.0), 0.07, 1.1, fall_speed * 1.1, seed + 5.0, TIME) * 0.4
			+ 0.18;

	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float scene_dist = -view.z / view.w;
	float soft = clamp((scene_dist + VERTEX.z) / 6.0, 0.0, 1.0);
	// Fondu en haut et en bas du cylindre.
	float hy = rel.y / half_height;
	float band = smoothstep(-1.0, -0.6, hy) * (1.0 - smoothstep(0.2, 1.0, hy));
	ALBEDO = tint * (1.0 + weather_lightning * 6.0);
	ALPHA = clamp(v * opacity * weather_rain * soft * band, 0.0, 1.0);
}
