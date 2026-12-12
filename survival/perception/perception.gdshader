shader_type canvas_item;
// Perception troublée plein écran (PerceptionFX) : flou, ondulation, vision double, tunnel, teinte,
// assombrissement. Toutes les intensités 0..1 ; à 0 partout, le nœud est masqué (aucun coût).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur : hint_range(0.0, 1.0) = 0.0;
uniform float wobble : hint_range(0.0, 1.0) = 0.0;
uniform float double_vision : hint_range(0.0, 1.0) = 0.0;
uniform float tunnel : hint_range(0.0, 1.0) = 0.0;
uniform float tint : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint_color : source_color = vec3(1.0);
uniform float dark : hint_range(0.0, 1.0) = 0.0;

vec3 sample_at(vec2 uv, float lod) {
	return textureLod(screen_tex, clamp(uv, vec2(0.0), vec2(1.0)), lod).rgb;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	// Ondulation lente, comme ivre.
	vec2 wave = vec2(sin(uv.y * 9.0 + TIME * 1.9), cos(uv.x * 7.0 + TIME * 1.4));
	uv += wave * 0.012 * wobble;
	// Tunnel : bords plus flous et plus sombres.
	float d = distance(uv, vec2(0.5)) * 1.41421;
	float edge = smoothstep(0.85 - tunnel * 0.65, 1.05 - tunnel * 0.45, d) * tunnel;
	float lod = blur * 4.5 + edge * 3.0;
	vec3 col = sample_at(uv, lod);
	// Vision double : une deuxième image décalée qui dérive.
	vec2 shift = vec2(sin(TIME * 0.7), cos(TIME * 0.53) * 0.35) * 0.028 * double_vision;
	col = mix(col, sample_at(uv + shift, lod), 0.5 * double_vision);
	// Teinte : luminance colorée.
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, lum * tint_color * 1.4, tint * 0.65);
	col *= 1.0 - edge * 0.92;
	col *= 1.0 - dark * 0.85;
	COLOR = vec4(col, 1.0);
}
