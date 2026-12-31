// Wet ground for any world material: puddles in the hollows that mirror the sky, damp darkening around them.
// Use from a spatial shader's fragment():
//     #include "res://shaders/atmo/wet.gdshaderinc"
//     wet_surface(world_pos, world_normal, ALBEDO, ROUGHNESS, puddle);   // then: NORMAL_MAP_DEPTH *= 1.0 - puddle;
// `ws_wetness` is a project-wide value (0 dry .. 1 soaked) set per map by Atmosphere.
global uniform float ws_wetness;

float _wet_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float _wet_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(_wet_hash(i), _wet_hash(i + vec2(1, 0)), f.x), mix(_wet_hash(i + vec2(0, 1)), _wet_hash(i + vec2(1, 1)), f.x), f.y);
}

// `height`: how far this spot stands over the plain of the floor, about -1 .. 1. Water fills the joints first and leaves the crowns dry.
void wet_surface_on(float height, vec3 wpos, vec3 wnormal, inout vec3 albedo, inout float roughness, out float puddle) {
	float flat_up = smoothstep(0.85, 0.98, wnormal.y);
	float n = _wet_noise(wpos.xz * 0.23) * 0.65 + _wet_noise(wpos.xz * 0.71 + 9.0) * 0.35 - height * 0.07;
	float level = mix(1.05, 0.36, ws_wetness);
	puddle = smoothstep(level, level + 0.07, n) * flat_up * step(0.01, ws_wetness);
	float damp = smoothstep(level - 0.25, level, n) * flat_up * ws_wetness;
	albedo *= mix(1.0, 0.55, max(damp, puddle));
	roughness = mix(mix(roughness, roughness * 0.55, damp), 0.04, puddle);
}

void wet_surface(vec3 wpos, vec3 wnormal, inout vec3 albedo, inout float roughness, out float puddle) {
	wet_surface_on(0.0, wpos, wnormal, albedo, roughness, puddle);
}
