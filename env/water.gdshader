shader_type spatial;
// Eau stagnante sombre : ondulation lente, reflets (SSR), opacité selon la profondeur.
render_mode blend_mix, depth_draw_always, cull_back, specular_schlick_ggx;

uniform vec3 shallow_color : source_color = vec3(0.09, 0.11, 0.11);
uniform vec3 deep_color : source_color = vec3(0.015, 0.025, 0.03);
uniform float depth_fade : hint_range(0.05, 4.0) = 0.9;
uniform float edge_fade : hint_range(0.01, 1.0) = 0.12;
uniform sampler2D normal_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_scale = 0.08;
uniform float normal_strength : hint_range(0.0, 1.0) = 0.25;
uniform vec2 drift_a = vec2(0.012, 0.006);
uniform vec2 drift_b = vec2(-0.008, 0.01);
uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 1 quand la caméra locale est dans une galerie (UndergroundRuntime) : le plan d'eau, qui
// couvre toute la carte, traverserait les galeries creusées sous le niveau de l'eau.
global uniform float underground_inside;
// Masque des souterrains (UndergroundWaterMask) : noir là où des galeries passent sous un terrain
// plus haut que l'eau ; vue par une bouche ou un puits, l'eau y traverserait les galeries.
// underground_mask_size = côté de la carte (0 : pas de masque).
global uniform sampler2D underground_water_mask;
global uniform float underground_mask_size;

void fragment() {
	if (underground_inside > 0.5) {
		discard;
	}
	if (underground_mask_size > 0.0) {
		ivec2 ts = textureSize(underground_water_mask, 0);
		vec2 uv = world_pos.xz / underground_mask_size + 0.5;
		ivec2 px = clamp(ivec2(uv * vec2(ts)), ivec2(0), ts - ivec2(1));
		if (texelFetch(underground_water_mask, px, 0).r < 0.5) {
			discard;
		}
	}
	vec2 uv = world_pos.xz * normal_scale;
	vec3 n1 = texture(normal_a, uv + TIME * drift_a).rgb;
	vec3 n2 = texture(normal_b, uv * 1.7 + TIME * drift_b).rgb;
	NORMAL_MAP = mix(n1, n2, 0.5);
	NORMAL_MAP_DEPTH = normal_strength;

	// Profondeur d'eau entre la surface et le sol derrière.
	float scene_depth = texture(depth_texture, SCREEN_UV).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, scene_depth, 1.0);
	vec4 view = INV_PROJECTION_MATRIX * ndc;
	view.xyz /= view.w;
	float water_depth = max(VERTEX.z - view.z, 0.0);

	float t = clamp(water_depth / depth_fade, 0.0, 1.0);
	ALBEDO = mix(shallow_color, deep_color, t);
	ALPHA = mix(0.55, 0.97, t) * smoothstep(0.0, edge_fade, water_depth);
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
