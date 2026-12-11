// Bois des ouvertures (battants, chambranles, châssis, volets) : texture PBR du catalogue en
// UV objet (en mètres, la texture suit un battant qui tourne), peinture écaillée par-dessus,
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
// Part de peinture écaillée (0 intacte .. 1 presque partie).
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
	float chip_t = clamp(chip + bottom * swell * 0.4, 0.0, 0.98);
	float painted = paint_amount * smoothstep(chip_t - 0.02, chip_t + 0.03, n);
	// Lèvre sombre au bord des écailles.
	float lip = paint_amount * (smoothstep(chip_t - 0.06, chip_t, n) - smoothstep(chip_t + 0.005, chip_t + 0.05, n));
	vec3 paint = paint_color * (0.88 + 0.22 * n2);
	vec3 col = mix(wood, paint, painted);
	col *= 1.0 - lip * 0.45;
	float g = grime * (0.35 + 0.65 * bottom) * (0.55 + 0.45 * n2);
	col *= 1.0 - g * 0.45;
	col = mix(col, col * vec3(0.5, 0.45, 0.38), bottom * swell * (0.6 + 0.4 * n1));
	ALBEDO = col;
	AO = orm.r;
	ROUGHNESS = mix(orm.g, 0.5 + 0.25 * n2, painted);
	METALLIC = 0.0;
	NORMAL_MAP = mix(nm, vec3(0.5, 0.5, 1.0), painted * 0.75);
}
