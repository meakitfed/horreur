shader_type spatial;
// Goutte de pluie : traînée fine (flou de mouvement) orientée selon sa vitesse (particule
// align_y) et tournée vers la caméra autour de cet axe. Éclairée : elle scintille dans le
// faisceau de la lampe et au flash des éclairs, presque invisible ailleurs, comme en vrai.
render_mode blend_mix, depth_draw_never, cull_disabled, world_vertex_coords, shadows_disabled,
		specular_disabled, diffuse_lambert;

global uniform float weather_lightning;

uniform float drop_length = 0.45;
uniform float drop_width = 0.009;
uniform float opacity : hint_range(0.0, 1.0) = 0.32;
uniform vec3 tint : source_color = vec3(0.78, 0.83, 0.9);
// Lueur propre (lumière du ciel diffusée dans la goutte), en plus de l'éclairage.
uniform float ambient_glow = 0.015;
// Renforcement quand la lumière vient de derrière l'observateur ou en face (rétrodiffusion).
uniform float glint = 3.0;

varying float v_alpha;

float rhash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 axis_s = MODEL_MATRIX[1].xyz;
	float s = length(axis_s);
	vec3 axis = axis_s / max(s, 1e-5);
	vec3 to_cam = CAMERA_POSITION_WORLD - origin;
	float dist = length(to_cam);
	vec3 side = cross(axis, to_cam / max(dist, 1e-4));
	float sl = length(side);
	side = sl > 1e-4 ? side / sl : vec3(1.0, 0.0, 0.0);
	// Élargie au loin pour rester au moins d'environ un pixel (moins de scintillement).
	float w = drop_width * s * (1.0 + dist * 0.06);
	float h = rhash(float(INSTANCE_ID));
	float len = drop_length * s * (0.75 + 0.5 * h);
	vec2 corner = UV - 0.5;
	VERTEX = origin + side * corner.x * w + axis * corner.y * len;
	NORMAL = to_cam / max(dist, 1e-4);
	// Disparaît tout près (pas de grosse traînée devant l'objectif) et au loin.
	v_alpha = smoothstep(0.35, 1.2, dist) * (1.0 - smoothstep(16.0, 24.0, dist)) * (0.6 + 0.4 * h);
}

void fragment() {
	// Profil : plein au centre, effilé aux deux bouts.
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float along = sin(UV.y * PI);
	ALBEDO = tint;
	EMISSION = tint * (ambient_glow + weather_lightning * 0.4);
	ALPHA = opacity * v_alpha * across * across * along;
	ROUGHNESS = 1.0;
}

void light() {
	float facing = abs(dot(LIGHT, VIEW));
	float scatter = 0.25 + glint * pow(facing, 6.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * scatter / PI;
}
