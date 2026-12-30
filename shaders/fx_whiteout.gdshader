shader_type canvas_item;
// Flash grenade: white first, then the last thing you saw burned in and fading.
uniform sampler2D burn : filter_linear;
uniform float white = 0.0;
uniform float after = 0.0;
void fragment() {
	vec3 seen = texture(burn, UV).rgb;
	float l = dot(seen, vec3(0.3, 0.6, 0.1));
	// the after-image keeps its edges and cools as it goes; how much it hides is `white` and `after` alone
	vec3 ghost = mix(vec3(smoothstep(0.02, 0.85, l)), seen, 0.25) * mix(vec3(0.86, 0.95, 1.08), vec3(1.0), after) * 1.2 + 0.28;
	COLOR = vec4(mix(ghost, vec3(1.0), white), max(white, after * 0.85));
}
