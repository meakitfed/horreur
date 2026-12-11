// Vitre ancienne : teinte verdâtre, saleté (bruit, plus forte sur les bords et en bas, coulures),
// fissures (texture de fissures en UV2 normalisées du carreau, décalée par variante).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform vec4 tint : source_color = vec4(0.30, 0.34, 0.32, 0.18);
uniform vec3 dirt_color : source_color = vec3(0.30, 0.28, 0.24);
uniform sampler2D dirt_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D crack_tex : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float dirt = 0.4;
uniform float crack = 0.0;
uniform vec2 crack_offset = vec2(0.0);
uniform float crack_scale = 1.0;

void fragment() {
	vec2 q = UV2;
	float d1 = texture(dirt_noise, UV * 0.8).r;
	float d2 = texture(dirt_noise, UV * 3.3 + vec2(0.21, 0.6)).r;
	float streak = texture(dirt_noise, vec2(UV.x * 9.0, UV.y * 0.6)).r;
	float edge = 1.0 - smoothstep(0.0, 0.16, min(min(q.x, 1.0 - q.x), min(q.y, 1.0 - q.y)));
	float grime = clamp(dirt * (0.55 * d1 + 0.25 * d2 + 0.55 * edge + 0.35 * (1.0 - q.y) * streak), 0.0, 1.0);
	float c = crack * texture(crack_tex, (q - 0.5) * crack_scale + 0.5 + crack_offset).r;
	ALBEDO = mix(tint.rgb, dirt_color, grime) + vec3(c * 0.45);
	ALPHA = clamp(tint.a + grime * 0.6 + c * 0.55, 0.0, 0.94);
	ROUGHNESS = mix(0.04, 0.85, grime);
	METALLIC = 0.0;
	SPECULAR = 0.65;
}
