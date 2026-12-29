shader_type canvas_item;
// The 3D picture between two scenes: drained of colour, held darker, or torn for a moment like a bad signal.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float ui_scale = 1.0;
uniform float grey : hint_range(0.0, 1.0) = 0.0;
uniform float dark : hint_range(0.0, 1.0) = 0.0;
uniform float tear : hint_range(0.0, 1.0) = 0.0;

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float beat = floor(TIME * 30.0);
	float block = floor(FRAGCOORD.y / (54.0 * ui_scale));
	float slip = step(1.0 - tear * 0.5, hash(block * 12.9 + beat * 78.2));
	uv.x += slip * (hash(block + beat) - 0.5) * 0.10 * tear;
	uv.x += (hash(floor(FRAGCOORD.y / (9.0 * ui_scale)) * 3.7 + beat * 1.3) - 0.5) * 0.004 * tear;
	vec3 c = textureLod(screen, uv, 0.0).rgb;
	float light = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(c, light * vec3(0.88, 0.868, 0.845), grey);
	c *= 1.0 - grey * 0.5 * smoothstep(0.28, 0.85, length((UV - 0.5) * vec2(1.1, 1.0)));
	c += slip * tear * 0.06;
	c *= 1.0 - tear * 0.2 * step(0.5, fract(FRAGCOORD.y / (4.0 * ui_scale)));
	COLOR = vec4(mix(c, vec3(0.018, 0.020, 0.024), dark), 1.0);
}
