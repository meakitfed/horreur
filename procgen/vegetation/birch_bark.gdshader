shader_type spatial;
// Écorce de bouleau procédurale (arbres nus de DeadTreeMesh) : blanc cassé, lenticelles sombres
// étirées en travers, taches noires, pied crevassé et sombre. UV : u autour, v le long (mètres).
// Relief emprunté à la normale de l'écorce de pin, atténué.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

varying float v_height;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	v_height = VERTEX.y;
}

void fragment() {
	vec2 uv = vec2(UV.x * 3.0, UV.y);
	// Lenticelles : tirets horizontaux (étirés autour du tronc).
	float lent = vnoise(vec2(uv.x * 2.5, uv.y * 30.0));
	float dash = smoothstep(0.78, 0.86, lent);
	// Grandes taches noires (cicatrices de branches).
	float spot = smoothstep(0.72, 0.8, vnoise(uv * vec2(2.5, 3.0) + 17.0));
	// Pied : écorce noire crevassée sur le premier mètre.
	float foot = 1.0 - smoothstep(0.2, 1.4 + vnoise(uv * 4.0) * 0.6, v_height);
	vec3 white = vec3(0.74, 0.73, 0.68) * (0.85 + vnoise(uv * vec2(4.0, 12.0)) * 0.2);
	vec3 col = mix(white, vec3(0.08, 0.075, 0.07), clamp(dash * 0.85 + spot + foot * 0.9, 0.0, 1.0));
	ALBEDO = col;
	NORMAL_MAP = texture(normal_tex, vec2(UV.x * 2.0, UV.y * 0.6)).rgb;
	NORMAL_MAP_DEPTH = mix(0.25, 1.0, max(foot, spot));
	ROUGHNESS = mix(0.6, 0.95, max(foot, dash));
	SPECULAR = 0.35;
}
