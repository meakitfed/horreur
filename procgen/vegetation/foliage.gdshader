shader_type spatial;
// Feuillage en cartes (aiguilles, feuilles, herbes) : alpha découpé, normales « volume » portées
// par les sommets (+ carte de normales), translucidité, vent de la météo, variation par instance.
// Sommets : COLOR.r = souplesse (0 base, 1 bout de branche), COLOR.g = occlusion,
// COLOR.b = part de rameau sec (bas des couronnes). INSTANCE_CUSTOM : x teinte, y luminosité, z sécheresse.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

global uniform vec2 weather_wind_dir;
global uniform float weather_wind_strength;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 dry_tint : source_color = vec3(0.42, 0.33, 0.24);
uniform float alpha_cut = 0.45;
uniform float normal_depth = 0.6;
uniform float backlight = 0.35;
uniform float roughness = 0.85;
uniform float variation = 0.18; // amplitude de la variation de teinte par instance
uniform float sway = 0.004; // balancement de toute la plante (par m² de hauteur et par m/s)
uniform float flutter = 0.025; // frémissement des bouts de branches (m par m/s)
uniform float atlas_px = 1536.0;

varying vec3 v_tint;
varying float v_dead;

void vertex() {
	vec3 inst = MODEL_MATRIX[3].xyz;
	float phase = dot(inst.xz, vec2(0.37, 0.71));
	// Brise résiduelle même par temps calme : la forêt n'est jamais tout à fait figée.
	float wind = 0.8 + clamp(weather_wind_strength, 0.0, 25.0);
	vec2 wdir = normalize(weather_wind_dir + vec2(0.0001, 0.0));
	float gust = 0.65 + sin(TIME * 0.83 + phase) * 0.25 + sin(TIME * 2.1 + phase * 1.7) * 0.1;
	float h = max(VERTEX.y, 0.0);
	vec3 off = vec3(wdir.x, 0.0, wdir.y) * (h * h * sway * wind * gust);
	float flex = COLOR.r;
	float f = sin(TIME * 3.7 + phase * 3.1 + VERTEX.x * 1.3 + VERTEX.z * 1.1);
	off += vec3(wdir.x * 0.6 + f * 0.4, f * 0.5, wdir.y * 0.6 - f * 0.3) * flex * flutter * wind * gust * 0.25;
	// Décalage calculé dans le monde, ramené dans le repère du maillage (rotation + échelle uniforme).
	mat3 m = mat3(MODEL_MATRIX);
	VERTEX += transpose(m) * off / max(dot(m[0], m[0]), 0.0001);

	vec4 ic = INSTANCE_CUSTOM;
	v_tint = tint * (1.0 + ic.y * variation);
	v_tint *= mix(vec3(1.0), vec3(1.12, 1.0, 0.82), clamp(ic.x * 0.5 + 0.5, 0.0, 1.0) * variation * 3.0);
	v_dead = clamp(max(COLOR.b, ic.z), 0.0, 1.0);
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	// Les mipmaps moyennent l'alpha : on le renforce au loin pour que les cartes ne fondent pas.
	vec2 px = UV * atlas_px;
	float lod = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	ALPHA = c.a * (1.0 + lod * 0.3);
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	vec3 col = c.rgb * v_tint;
	float grey = dot(col, vec3(0.3, 0.55, 0.15));
	col = mix(col, dry_tint * (0.5 + grey * 1.4), v_dead);
	ALBEDO = col;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	// Même normale « volume » des deux côtés de la carte (pas de face sombre selon le sens).
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = roughness;
	SPECULAR = 0.25;
	AO = COLOR.g;
	AO_LIGHT_AFFECT = 0.6;
	BACKLIGHT = col * backlight;
}
