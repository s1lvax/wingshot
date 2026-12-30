shader_type spatial;
// The floor round a supply case with something Mythic in it: light that is caught by it, goes round and round, faster
// and closer, until the case breaks open.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/mythic.gdshaderinc"
uniform float power = 0.0; // how far the case has charged, 0 to 1
uniform float turned = 0.0; // how far the light has gone round, in radians
uniform float swallowed = 0.0; // 1: the case has it all

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float far = length(p);
	float close = mix(0.62, 0.36, power) * (1.0 - swallowed); // where it ends: at the case
	float b = atan(p.y, p.x) + turned + 3.2 * log(far + 0.03); // the arms wind in
	vec2 on = vec2(cos(b), sin(b));
	float gas = m_cloud(on * 2.4 + vec2(turned * 0.21, far * 5.0));
	float fine = m_cloud(on * 7.0 + vec2(far * 9.0, turned * 0.33));
	float arm = pow(0.5 + 0.5 * cos(b * 3.0 + (gas - 0.5) * 6.0), 2.0);
	float wide = mix(0.22, 0.42, power);
	float ring = smoothstep(close - 0.10, close + 0.02, far) * exp(-max(far - close, 0.0) / wide) * smoothstep(1.0, 0.80, far);
	vec3 hue = mix(vec3(1.0, 0.56, 0.20), vec3(1.0, 0.04, 0.16), smoothstep(0.0, 0.22, far - close));
	hue = mix(hue, vec3(0.30, 0.05, 1.0), smoothstep(0.12, 0.50, far - close));
	vec3 light = hue * (0.10 + 2.0 * arm * gas + 1.6 * pow(fine, 4.0) * (0.4 + arm)) * ring;
	light += vec3(1.0, 0.80, 0.66) * m_bell((far - close) / 0.022) * (0.35 + 0.9 * gas) * power; // its inner edge is white-hot
	light *= smoothstep(0.0, 0.25, power) * (0.5 + 1.1 * power) * (1.0 - swallowed);
	vec2 rim = min(SCREEN_UV, 1.0 - SCREEN_UV);
	light *= smoothstep(0.0, 0.16, rim.x) * smoothstep(0.0, 0.10, rim.y); // (gone before it comes to the edge of the picture)
	float a = sqrt(clamp(max(light.r, max(light.g, light.b)), 0.0001, 1.0)); // (what gives no light must not cover the page)
	ALBEDO = light / a;
	ALPHA = a;
}
