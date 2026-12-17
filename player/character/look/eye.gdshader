shader_type spatial;
// Globe oculaire : blanc, iris, pupille et paupières placés par direction (repère de la tête, +Z avant).

uniform vec3 gaze = vec3(0.0, 0.0, 1.0);
// Élévation (radians) du bord de la paupière du haut et de celle du bas.
uniform vec2 lids = vec2(0.24, -0.42);
uniform vec3 skin_color : source_color = vec3(0.5, 0.36, 0.26);
uniform vec3 white_color : source_color = vec3(0.62, 0.59, 0.55);
uniform vec3 iris_color : source_color = vec3(0.3, 0.2, 0.13);
uniform float iris_angle = 0.28;
uniform float pupil_angle = 0.13;
uniform float lash_width = 0.05;

varying vec3 dir;

void vertex() {
	dir = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(dir);
	float a = acos(clamp(dot(d, normalize(gaze)), -1.0, 1.0));
	float soft = max(fwidth(a), 0.01);
	vec3 col = mix(white_color, iris_color * 0.35, 1.0 - smoothstep(iris_angle - soft, iris_angle + soft, a));
	col = mix(col, iris_color, 1.0 - smoothstep(iris_angle - 0.05 - soft, iris_angle - 0.05 + soft, a));
	col = mix(col, vec3(0.005), 1.0 - smoothstep(pupil_angle - soft, pupil_angle + soft, a));
	float up = atan(d.y, d.z);
	float edge = clamp(fwidth(up), 0.01, 0.2);
	// Ombre de la paupière sur l'œil, puis cils, puis peau.
	col *= mix(0.55, 1.0, smoothstep(0.0, 0.16, lids.x - up));
	float lash = smoothstep(lids.x - lash_width - edge, lids.x - lash_width + edge, up);
	float lid = max(smoothstep(lids.x - edge, lids.x + edge, up), 1.0 - smoothstep(lids.y - edge, lids.y + edge, up));
	col = mix(col, vec3(0.02, 0.014, 0.01), lash);
	ALBEDO = mix(col, skin_color, lid);
	ROUGHNESS = mix(0.25, 0.85, max(lid, lash));
	SPECULAR = mix(0.5, 0.3, lid);
}
