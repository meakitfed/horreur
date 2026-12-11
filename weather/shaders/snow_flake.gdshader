shader_type spatial;
// Flocon / grain de grésil : petit disque doux tourné vers la caméra, éclairé (visible dans
// le faisceau de la lampe), qui scintille légèrement en tournoyant.
render_mode blend_mix, depth_draw_never, cull_disabled, world_vertex_coords, shadows_disabled,
		specular_disabled, diffuse_lambert;

global uniform float weather_lightning;

uniform float flake_size = 0.018;
uniform float opacity : hint_range(0.0, 1.0) = 0.85;
uniform vec3 tint : source_color = vec3(0.92, 0.95, 1.0);
uniform float ambient_glow = 0.03;

varying float v_alpha;
varying float v_twinkle;

float fhash(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec2 corner = UV - 0.5;
	float dist = length(CAMERA_POSITION_WORLD - origin);
	// Au moins environ un pixel au loin.
	float size = flake_size * s * (1.0 + dist * 0.05);
	VERTEX = origin + (right * corner.x + up * corner.y) * size;
	NORMAL = normalize(CAMERA_POSITION_WORLD - origin);
	float h = fhash(float(INSTANCE_ID));
	v_alpha = smoothstep(0.2, 0.6, dist) * (1.0 - smoothstep(14.0, 20.0, dist));
	v_twinkle = 0.7 + 0.3 * sin(TIME * (2.0 + 3.0 * h) + h * 40.0);
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = tint;
	EMISSION = tint * (ambient_glow + weather_lightning * 0.5);
	ALPHA = opacity * v_alpha * v_twinkle * smoothstep(1.0, 0.2, r);
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.6 + 1.5 * pow(abs(dot(LIGHT, VIEW)), 4.0)) / PI;
}
