shader_type canvas_item;
// The game behind a menu: out of focus, half drained of colour and dark, with fine lines of a screen over it.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float ui_scale = 1.0;
uniform float moving = 1.0;
uniform float dark : hint_range(0.0, 1.0) = 0.56;

const vec2 RING[8] = { vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0), vec2(0.7, 0.7), vec2(-0.7, 0.7), vec2(0.7, -0.7), vec2(-0.7, -0.7) };

void fragment() {
	float lod = 2.5 + log2(max(ui_scale, 0.5));
	vec2 step_px = SCREEN_PIXEL_SIZE * 9.0 * ui_scale;
	vec3 c = textureLod(screen, SCREEN_UV, lod).rgb * 2.0;
	for (int i = 0; i < 8; i++) {
		c += textureLod(screen, SCREEN_UV + RING[i] * step_px, lod).rgb;
	}
	c /= 10.0;
	c = mix(c, vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))) * vec3(0.96, 0.98, 1.0), 0.45);
	float edge = smoothstep(0.35, 0.95, length((UV - 0.5) * vec2(1.25, 1.1)));
	c *= mix(1.0 - dark, (1.0 - dark) * 0.5, edge);
	c += vec3(0.010, 0.011, 0.013);
	c *= 0.94 + 0.06 * step(0.5, fract(FRAGCOORD.y / (4.0 * ui_scale)));
	COLOR = vec4(c, COLOR.a);
}
