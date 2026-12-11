shader_type spatial;
// Sol mouillé sous un trou du toit : voile sombre et brillant, aux bords irréguliers et doux,
// posé sur le plancher. Suit la météo (weather_wetness, weather_rain, weather_puddles) : invisible
// par temps sec, flaque avec ondes de gouttes sous la pluie.
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://weather/shaders/weather_surface.gdshaderinc"

// 0..1 : part de la pluie qui arrive ici (zone mouillée WetZone.strength).
instance uniform float strength = 1.0;

varying vec3 w_pos;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 d = (UV - 0.5) * 2.0;
	float n = weather_noise(w_pos.xz * 2.3) * 0.6 + weather_noise(w_pos.xz * 7.1 + 3.7) * 0.4;
	float m = 1.0 - smoothstep(0.3, 0.95, length(d) + (n - 0.5) * 0.7);
	float wet = clamp(max(weather_wetness, weather_rain), 0.0, 1.0) * strength * m;
	float puddle = smoothstep(0.45, 0.85, m + (n - 0.5) * 0.4) * clamp(weather_puddles + weather_rain * 0.5, 0.0, 1.0) * strength;
	vec2 g = weather_ripples(w_pos.xz, TIME) * puddle;
	ALBEDO = vec3(0.025, 0.022, 0.018);
	ALPHA = clamp(wet * 0.5 + puddle * 0.3, 0.0, 0.85);
	ROUGHNESS = mix(0.3, 0.03, puddle);
	SPECULAR = 0.6;
	NORMAL_MAP = vec3(0.5 - g.x * 0.25, 0.5 - g.y * 0.25, 1.0);
}
