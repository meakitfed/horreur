shader_type spatial;
// Terre et roche des galeries (UndergroundField) : projection triplanaire en coordonnées monde
// (aucun UV sur le maillage), parois de terre brune avec strates horizontales et cailloux plus
// clairs, sol plus sombre et tassé. Texture facultative (sol de l'asset Old Mine) : sans elle,
// tout vient du bruit procédural.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool has_tex = false;
// Répétitions par mètre.
uniform float scale = 0.45;
uniform vec3 wall_tint : source_color = vec3(0.44, 0.34, 0.25);
uniform vec3 clay_tint : source_color = vec3(0.58, 0.47, 0.35);
uniform vec3 floor_tint : source_color = vec3(0.42, 0.37, 0.31);
// Ramène la texture (sol très sombre, ~0,012 en linéaire) à un détail autour de 1.
uniform float tex_boost = 60.0;
uniform float normal_strength = 1.0;

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.13) * 0.28 + vnoise(p * 4.41) * 0.17;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec2 ux = wpos.zy * scale;
	vec2 uy = wpos.xz * scale;
	vec2 uz = wpos.xy * scale;
	// Strates : bandes horizontales ondulées, plus ou moins argileuses.
	float warp = fbm(wpos * 0.35) * 1.6;
	float strata = smoothstep(0.35, 0.75, sin(wpos.y * 4.2 + warp * 3.0) * 0.5 + 0.5);
	float grain = fbm(wpos * 3.5);
	float pebbles = smoothstep(0.78, 0.86, vnoise(wpos * 9.0));
	float floorish = smoothstep(0.55, 0.85, n.y);
	vec3 col = mix(wall_tint, clay_tint, strata * 0.6) * (0.75 + 0.5 * grain);
	col = mix(col, vec3(0.62, 0.58, 0.52), pebbles * 0.5 * (1.0 - floorish));
	col = mix(col, floor_tint * (0.8 + 0.4 * grain), floorish);
	float rough = 0.92;
	float ao = 1.0;
	vec3 nw = n;
	if (has_tex) {
		vec3 t = texture(albedo_tex, ux).rgb * w.x + texture(albedo_tex, uy).rgb * w.y + texture(albedo_tex, uz).rgb * w.z;
		col *= t * tex_boost;
		vec3 orm = texture(orm_tex, ux).rgb * w.x + texture(orm_tex, uy).rgb * w.y + texture(orm_tex, uz).rgb * w.z;
		ao = orm.r;
		rough = orm.g;
		// Normales triplanaires (« whiteout ») en monde.
		vec3 tx = texture(normal_tex, ux).rgb * 2.0 - 1.0;
		vec3 ty = texture(normal_tex, uy).rgb * 2.0 - 1.0;
		vec3 tz = texture(normal_tex, uz).rgb * 2.0 - 1.0;
		tx.xy *= normal_strength;
		ty.xy *= normal_strength;
		tz.xy *= normal_strength;
		vec3 nx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
		vec3 ny = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
		vec3 nz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
		nw = normalize(nx.zyx * w.x + ny.xzy * w.y + nz.xyz * w.z);
	}
	// Sol humide : plus sombre et moins rugueux par plaques.
	float wet = floorish * smoothstep(0.55, 0.7, fbm(wpos * 0.6));
	col *= 1.0 - 0.25 * wet;
	ALBEDO = col;
	ROUGHNESS = mix(rough, 0.45, wet);
	AO = ao;
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
