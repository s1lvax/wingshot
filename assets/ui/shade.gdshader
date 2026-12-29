shader_type canvas_item;
// Over the menu's 3D picture: calm and dark where the words are, clear where the scene is, with the faint
// measuring lines of a display across it.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float ui_scale = 1.0;
uniform float soft : hint_range(0.0, 1.0) = 0.0; // 1 = the scene far out of focus (behind a page)
uniform float left_dark = 0.94;    // how dark the column at the left is
uniform float left_width = 0.52;   // how far it reaches, as a share of the width
uniform float all_dark = 0.0;      // the whole picture dimmed (pages with panels everywhere)
uniform vec2 look = vec2(0.0);
uniform float moving = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 full = 1.0 / max(fwidth(UV), vec2(1e-6));
	vec2 p = UV * full;
	float u = ui_scale;
	float a = left_dark * pow(1.0 - smoothstep(0.06, left_width, UV.x), 0.8);
	a = max(a, 0.72 * smoothstep(0.66, 1.05, UV.y));
	a = max(a, 0.55 * (1.0 - smoothstep(-0.02, 0.17, UV.y)));
	vec2 v = UV - 0.5;
	a = max(a, smoothstep(0.42, 0.92, length(v * vec2(1.05, 1.0))) * 0.75);
	a = max(a, all_dark);
	vec3 col = vec3(0.022, 0.025, 0.030);
	// measuring lines: strongest in the dark, almost nothing over the scene
	float cell = 56.0 * u;
	vec2 at = p + look * 5.0 * u;
	vec2 g = abs(fract(at / cell - 0.5) - 0.5) * cell;
	float hair = clamp(1.0 - min(g.x, g.y), 0.0, 1.0);
	float plus = max(step(g.x, 0.6) * step(g.y, 4.0 * u), step(g.y, 0.6) * step(g.x, 4.0 * u));
	float scan = exp(-pow((UV.y - fract(TIME * 0.05) * 1.3 + 0.15) * 22.0, 2.0)) * moving;
	float ink = (hair * (0.016 + scan * 0.05) + plus * 0.07) * (0.25 + 0.75 * a);
	col += vec3(1.0, 0.95, 0.86) * ink;
	col += (hash(p) - 0.5) * 0.008;
	a = clamp(a + ink * 0.6, 0.0, 1.0);
	if (soft > 0.001) {
		col = mix(textureLod(screen, SCREEN_UV, soft * 5.0).rgb, col, a);
		a = 1.0;
	}
	float m = COLOR.a;
	COLOR = vec4(col, a * m);
}
