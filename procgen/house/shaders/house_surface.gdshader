shader_type spatial;
// Surface de maison mouillable par la météo : reprend un matériau PBR (albédo, ORM, normale)
// en projection triplanaire monde, comme les matériaux de env/materials, puis applique
// weather_apply_wall (murs, toits) ou weather_apply_ground (sols, perrons).
// Paramètres remplis par HouseMaterials.weathered() à partir d'un BaseMaterial3D.
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://weather/shaders/weather_surface.gdshaderinc"

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_scale = 1.0;
uniform float roughness_mult = 1.0;
// Échelle de la projection (répétitions par mètre) et netteté du mélange des trois axes.
uniform float uv_scale = 0.4;
uniform float sharpness = 4.0;
// 0 : mur / toit, 1 : sol.
uniform int wet_mode = 0;
uniform float porosity = 0.6;
uniform float puddle_bias = 0.0;
// 0..1 : part de la météo appliquée (1 dehors ; sous un trou de toit, plus faible).
uniform float exposure = 1.0;

varying vec3 w_pos;
varying vec3 w_nrm;
varying vec3 tri_w;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 w = pow(abs(w_nrm), vec3(sharpness));
	tri_w = w / max(w.x + w.y + w.z, 1e-4);
}

vec4 tri(sampler2D s, vec3 p) {
	return texture(s, p.xy) * tri_w.z + texture(s, p.xz) * tri_w.y + texture(s, p.zy * vec2(-1.0, 1.0)) * tri_w.x;
}

void fragment() {
	vec3 p = w_pos * uv_scale * vec3(1.0, -1.0, 1.0);
	vec3 albedo = tri(albedo_tex, p).rgb * albedo_color.rgb;
	vec3 orm = tri(orm_tex, p).rgb;
	float rough = orm.g * roughness_mult;
	vec3 nrm = tri(normal_tex, p).rgb;
	vec3 a0 = albedo;
	float r0 = rough;
	vec3 n0 = nrm;
	if (wet_mode == 1) {
		weather_apply_ground(albedo, rough, nrm, w_pos, w_nrm, porosity, puddle_bias, 1.0 - orm.r, TIME);
	} else {
		weather_apply_wall(albedo, rough, nrm, w_pos, w_nrm, porosity, TIME);
	}
	ALBEDO = mix(a0, albedo, exposure);
	ROUGHNESS = mix(r0, rough, exposure);
	NORMAL_MAP = mix(n0, nrm, exposure);
	NORMAL_MAP_DEPTH = normal_scale;
	METALLIC = 0.0;
}
