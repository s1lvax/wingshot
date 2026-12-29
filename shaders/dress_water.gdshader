shader_type spatial;
// The river over the lower quay: depth colour from the scene behind it, refraction, flow, foam where it meets
// stone and hulls, and a sky that mirrors in it. One big flat sheet, drawn once.
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D water_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 shallow_color : source_color = vec3(0.30, 0.34, 0.26);
uniform vec3 deep_color : source_color = vec3(0.07, 0.10, 0.09);
uniform vec3 foam_color : source_color = vec3(0.74, 0.74, 0.66);
uniform vec2 flow = vec2(0.045, 0.012);
uniform float clarity = 0.9;       // metres of water you can see through
uniform float foam_width = 0.22;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = v_world.xz;
	vec2 f = flow * TIME;
	vec3 n1 = texture(water_normal, uv * 0.11 + f * 1.0).xyz * 2.0 - 1.0;
	vec3 n2 = texture(water_normal, uv * 0.27 - f * 0.6 + vec2(0.3, 0.7)).xyz * 2.0 - 1.0;
	vec3 n3 = texture(water_normal, uv * 0.031 + f * 0.35).xyz * 2.0 - 1.0;
	float dist = length(VERTEX);
	float calm = 1.0 / (1.0 + dist * 0.03);   // ripples flatten with distance, or the far river glitters like foil
	vec3 n = normalize(vec3((n1.xy * 0.45 + n2.xy * 0.15 + n3.xy * 0.5) * calm, 1.0));

	float raw = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float scene_z = vp.z / vp.w;
	float thick = max(VERTEX.z - scene_z, 0.0);

	// look through the surface, bent a little; never sample something in front of the water
	vec2 ruv = SCREEN_UV + n.xy * 0.025 * clamp(thick, 0.0, 1.0);
	float raw2 = texture(depth_tex, ruv).r;
	vec4 vp2 = INV_PROJECTION_MATRIX * vec4(ruv * 2.0 - 1.0, raw2, 1.0);
	float thick2 = VERTEX.z - vp2.z / vp2.w;
	if (thick2 < 0.0) {
		ruv = SCREEN_UV;
	} else {
		thick = thick2;
	}
	vec3 behind = texture(screen_tex, ruv).rgb;
	float fog = 1.0 - exp(-thick / clarity);
	vec3 body = mix(shallow_color, deep_color, clamp(thick * 0.35, 0.0, 1.0));
	vec3 through = mix(behind * mix(vec3(1.0), shallow_color * 2.2, clamp(thick * 2.0, 0.0, 1.0)), body, fog);

	// foam: a broken line where the water touches something
	float fn = texture(water_normal, uv * 0.6 + f * 2.0).r * 0.6 + texture(water_normal, uv * 1.7 - f).g * 0.4;
	float edge = 1.0 - smoothstep(0.0, foam_width, thick);
	float foam = smoothstep(0.42, 0.62, fn + edge * 0.55) * edge;
	// slow drifting scum further out
	float drift = smoothstep(0.86, 0.95, texture(water_normal, uv * 0.045 + f * 0.5).r * 0.7 + fn * 0.3) * 0.18 * calm;
	foam = clamp(foam + drift, 0.0, 1.0);

	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	ALBEDO = mix(body * 0.25, foam_color, foam);
	EMISSION = through * (1.0 - foam) * (1.0 - fres * 0.85);
	ROUGHNESS = mix(mix(0.16, 0.34, 1.0 - calm), 0.6, foam);   // a slow hazy river: broad soft sheen, no sparkle
	METALLIC = 0.0;
	SPECULAR = 0.4;
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.3;
	ALPHA = smoothstep(0.0, 0.03, thick + foam);
}
