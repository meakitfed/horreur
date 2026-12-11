shader_type spatial;
// Sol du monde : 6 couches PBR mélangées par deux textures de répartition (splat).
// splat_biome : R forêt, G champ/bâti, B marais.  splat_road : R terre, G gravier, B pavé, A cour de lot.
render_mode diffuse_burley, specular_schlick_ggx;

// Météo (sol mouillé, flaques, ondulations) : paramètres globaux publiés par weather/.
#include "res://weather/shaders/weather_surface.gdshaderinc"

uniform sampler2D splat_biome : filter_linear, repeat_disable;
uniform sampler2D splat_road : filter_linear, repeat_disable;
uniform vec4 map_rect = vec4(-192.0, -192.0, 384.0, 384.0);
uniform float water_level = 0.0;

uniform sampler2D albedo_0 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_0 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_0 : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_0 = 3.0;
uniform sampler2D albedo_1 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_1 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_1 : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_1 = 2.0;
uniform sampler2D albedo_2 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_2 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_2 : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_2 = 2.35;
uniform sampler2D albedo_3 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_3 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_3 : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_3 = 2.25;
uniform sampler2D albedo_4 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_4 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_4 : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_4 = 2.0;
uniform sampler2D albedo_5 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_5 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_5 : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_5 = 2.2;

varying vec3 world_pos;
varying vec3 world_normal;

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

// Ajoute une couche pondérée ; le poids est accentué par l'occlusion (relief) de la couche.
void layer(sampler2D a, sampler2D n, sampler2D m, vec2 uv, vec2 dx, vec2 dy, float w,
		inout vec3 alb, inout vec3 nrm, inout vec3 orm, inout float tot) {
	if (w < 0.004) {
		return;
	}
	vec3 o = textureGrad(m, uv, dx, dy).rgb;
	float wh = w * w * (0.35 + o.r);
	alb += textureGrad(a, uv, dx, dy).rgb * wh;
	nrm += textureGrad(n, uv, dx, dy).rgb * wh;
	orm += o * wh;
	tot += wh;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Même convention que le triplanar de Godot pour la face Y : u = x, v = -z.
	TANGENT = normalize(vec3(1.0, 0.0, 0.0) - NORMAL * NORMAL.x);
	BINORMAL = normalize(vec3(0.0, 0.0, -1.0) + NORMAL * NORMAL.z);
}

void fragment() {
	vec2 suv = (world_pos.xz - map_rect.xy) / map_rect.zw;
	vec3 b = texture(splat_biome, suv).rgb;
	vec4 r = texture(splat_road, suv);
	float macro = vnoise(world_pos.xz * 0.07) * 0.6 + vnoise(world_pos.xz * 0.23) * 0.4;

	float road = clamp(r.r + r.g + r.b, 0.0, 1.0);
	b /= max(b.r + b.g + b.b, 0.0001);
	float yard = r.a * smoothstep(0.3, 0.7, macro) * (1.0 - road) * 0.8;
	b *= (1.0 - road) * (1.0 - yard);

	vec2 base = vec2(world_pos.x, -world_pos.z);
	vec2 dx = dFdx(base);
	vec2 dy = dFdy(base);
	vec3 alb = vec3(0.0);
	vec3 nrm = vec3(0.0);
	vec3 orm = vec3(0.0);
	float tot = 0.0;
	layer(albedo_0, normal_0, arm_0, base / tile_0, dx / tile_0, dy / tile_0, b.r, alb, nrm, orm, tot);
	layer(albedo_1, normal_1, arm_1, base / tile_1, dx / tile_1, dy / tile_1, b.g, alb, nrm, orm, tot);
	layer(albedo_2, normal_2, arm_2, base / tile_2, dx / tile_2, dy / tile_2, b.b, alb, nrm, orm, tot);
	layer(albedo_3, normal_3, arm_3, base / tile_3, dx / tile_3, dy / tile_3, r.r, alb, nrm, orm, tot);
	layer(albedo_4, normal_4, arm_4, base / tile_4, dx / tile_4, dy / tile_4, r.g + yard, alb, nrm, orm, tot);
	layer(albedo_5, normal_5, arm_5, base / tile_5, dx / tile_5, dy / tile_5, r.b, alb, nrm, orm, tot);
	tot = max(tot, 0.0001);
	alb /= tot;
	nrm /= tot;
	orm /= tot;

	// Sol détrempé près de l'eau et dans les marais : plus sombre, plus brillant.
	float wet = 1.0 - smoothstep(water_level + 0.05, water_level + 0.7, world_pos.y);
	wet = max(wet, b.b * 0.6);
	vec3 albedo = alb * mix(0.82, 1.12, macro) * mix(1.0, 0.55, wet);
	float rough = mix(orm.g, 0.22, wet);
	// Météo : la terre et les ornières boivent et retiennent l'eau, le pavé beaucoup moins.
	float porosity = mix(0.85, 0.4, r.b);
	float puddle_bias = r.r * 0.2 + r.g * 0.1 + yard * 0.08 + b.b * 0.1 - r.b * 0.05;
	weather_apply_ground(albedo, rough, nrm, world_pos, normalize(world_normal), porosity, puddle_bias,
			1.0 - orm.r, TIME);
	ALBEDO = albedo;
	NORMAL_MAP = nrm;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.2;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = 0.4;
}
