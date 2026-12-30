// Bois des ouvertures (battants, chambranles, châssis, volets) : texture PBR du catalogue en
// UV objet (en mètres, la texture suit un battant qui tourne), peinture passée et usée dans le fil du bois,
// crasse, et bas gonflé et noirci par l'humidité (hauteur dans le repère de l'objet).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 wood_tint : source_color = vec3(1.0);
// Une répétition de la texture tous les 1 / uv_scale mètres.
uniform float uv_scale = 1.0;
uniform vec3 paint_color : source_color = vec3(0.8, 0.79, 0.74);
// 0 : bois nu (ciré ou verni) ; 1 : peint.
uniform float paint_amount = 0.0;
// Usure de la peinture (0 intacte .. 1 passée, éraflée, bois visible dans le fil).
uniform float chip = 0.0;
uniform float grime = 0.3;
// Bas du battant : hauteur de la bande humide (m) et force du gonflement / noircissement.
uniform float swell_height = 0.3;
uniform float swell = 0.0;
uniform float noise_scale = 1.3;

varying vec3 obj_pos;

void vertex() {
	obj_pos = VERTEX;
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 wood = texture(albedo_tex, uv).rgb * wood_tint;
	vec3 orm = texture(orm_tex, uv).rgb;
	vec3 nm = texture(normal_tex, uv).rgb;
	vec2 wp = UV * noise_scale + obj_pos.xz * 0.37;
	float n1 = texture(wear_noise, wp).r;
	float n2 = texture(wear_noise, wp * 4.7 + vec2(0.31, 0.17)).r;
	float n = n1 * 0.72 + n2 * 0.28;
	float bottom = 1.0 - smoothstep(0.0, swell_height, obj_pos.y);
	// Jamais d'îlots de peinture : une couche passée qui s'use dans le veinage du bois, par zones douces.
	const vec3 LUMA = vec3(0.299, 0.587, 0.114);
	float wear = clamp(chip + bottom * swell * 0.3, 0.0, 1.0);
	float mean_grain = max(dot(textureLod(albedo_tex, uv, 9.0).rgb * wood_tint, LUMA), 0.001);
	float grain = clamp(dot(wood, LUMA) / mean_grain - 1.0, -0.6, 0.6);
	float zone = texture(wear_noise, vec2(wp.x * 0.31 + 0.13, wp.y * 0.23 + 0.4)).r * 0.6
			+ texture(wear_noise, vec2(wp.x * 1.9, wp.y * 0.37 + 0.2)).r * 0.4;
	float rub = smoothstep(0.95 - 0.45 * wear, 1.3 - 0.45 * wear, zone + 0.22 * n2 - 0.35 * grain + 0.12 * bottom);
	float painted = paint_amount * (1.0 - 0.18 * wear) * (1.0 - 0.8 * rub * min(1.0, wear * 1.4)) * (1.0 + 0.18 * wear * min(grain, 0.0));
	// Elle jaunit et s'assombrit avec l'âge ; le veinage se lit dessous.
	vec3 aged = paint_color * mix(vec3(0.86), vec3(0.46, 0.42, 0.35), wear * 0.8);
	vec3 paint = aged * (0.82 + 0.3 * n) * (1.0 + 0.45 * grain);
	vec3 col = mix(wood, paint, painted);
	float g = grime * (0.35 + 0.65 * bottom) * (0.55 + 0.45 * n2);
	col *= 1.0 - g * 0.45;
	col = mix(col, col * vec3(0.5, 0.45, 0.38), bottom * swell * (0.6 + 0.4 * n1));
	ALBEDO = col;
	AO = orm.r;
	ROUGHNESS = mix(orm.g, 0.5 + 0.25 * n2, painted);
	METALLIC = 0.0;
	NORMAL_MAP = mix(nm, vec3(0.5, 0.5, 1.0), painted * 0.45);
}
