shader_type spatial;
// Éclaboussure d'une goutte au sol : couronne qui s'ouvre puis retombe, avec quelques
// gouttelettes projetées. Quad tourné vers la caméra (axe vertical conservé).
render_mode blend_mix, depth_draw_never, cull_disabled, world_vertex_coords, shadows_disabled,
		specular_disabled, diffuse_lambert;

global uniform float weather_lightning;

uniform float opacity : hint_range(0.0, 1.0) = 0.5;
uniform float size = 0.16;
uniform vec3 tint : source_color = vec3(0.8, 0.85, 0.92);
uniform float ambient_glow = 0.02;

varying float v_age;
varying float v_seed;
varying float v_fade;

float shash(float n) {
	return fract(sin(n * 78.233) * 43758.5453);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	right = normalize(vec3(right.x, 0.0, right.z) + vec3(1e-5, 0.0, 0.0));
	vec2 corner = UV - 0.5;
	// Le bas du quad est posé au point d'impact.
	VERTEX = origin + right * corner.x * size * s + vec3(0.0, 1.0, 0.0) * (0.5 - UV.y) * size * s * 0.6;
	NORMAL = normalize(CAMERA_POSITION_WORLD - origin);
	v_age = INSTANCE_CUSTOM.y;
	v_seed = shash(float(INSTANCE_ID));
	float dist = length(CAMERA_POSITION_WORLD - origin);
	v_fade = 1.0 - smoothstep(10.0, 18.0, dist);
}

void fragment() {
	// x dans [-1, 1], y de 0 (sol) à 1 (haut).
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float a = v_age;
	// Couronne : un arc dont le rayon s'ouvre et la hauteur monte puis s'affaisse.
	float r = 0.25 + 0.7 * sqrt(a);
	float hgt = 0.7 * sin(min(a * 2.2, 1.0) * PI);
	float side = abs(p.x);
	float wall = smoothstep(0.12, 0.0, abs(side - r)) * step(p.y, hgt * (0.4 + 0.6 * side / r));
	float crown = wall * (1.0 - a);
	// Gouttelettes : quelques points sur des paraboles.
	float drops = 0.0;
	for (int i = 0; i < 4; i++) {
		float fi = float(i);
		float k = shash(v_seed * 7.0 + fi);
		float vx = (k - 0.5) * 2.2;
		float vy = 1.4 + shash(v_seed * 3.0 + fi * 1.7) * 1.2;
		vec2 dp = vec2(vx * a, vy * a - 2.6 * a * a);
		drops += smoothstep(0.09, 0.0, length(p - dp)) * step(0.0, dp.y);
	}
	ALBEDO = tint;
	EMISSION = tint * (ambient_glow + weather_lightning * 0.4);
	ALPHA = clamp(crown * 0.8 + drops * (1.0 - a), 0.0, 1.0) * opacity * v_fade;
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.4 + 2.0 * pow(abs(dot(LIGHT, VIEW)), 6.0)) / PI;
}
