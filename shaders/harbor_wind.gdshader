shader_type spatial;
render_mode cull_disabled, depth_draw_never, world_vertex_coords, unshaded;
global uniform vec3 ws_wind;
uniform sampler2D mist : filter_linear_mipmap, repeat_enable;
varying vec2 drift;

void vertex() {
	drift = INSTANCE_CUSTOM.xy;
	float phase = TIME * 0.72 + drift.y * 85.0;
	if (drift.x < 0.5) {
		VERTEX += ws_wind * 1.8 * sin(phase);
		VERTEX.y += abs(sin(phase * 2.0)) * (0.12 + 0.05 * sin(phase + UV.x * 3.0));
	}
}

void fragment() {
	vec2 uv = UV - 0.5;
	if (drift.x > 0.5) {
		float haze = texture(mist, UV * vec2(0.84, 0.52) + drift.y - TIME * ws_wind.xz * 0.024).r;
		ALBEDO = vec3(0.63, 0.69, 0.74);
		ALPHA = smoothstep(0.0, 0.5, 0.5 - length(uv)) * haze * 0.32;
	} else {
		ALBEDO = vec3(0.38, 0.34, 0.27) * (0.36 + drift.y);
		ALPHA = 0.77;
	}
}
