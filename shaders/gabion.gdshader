shader_type spatial;
// Wire baskets of desert sand: a sun-bleached liner pressed out between welded wires. UV2.x marks the open top.
uniform sampler2D liner : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 sand = texture(grain, world.xz / 2.3).rgb;
	if (UV2.x > 0.5) {
		ALBEDO = sand * 0.92;
		ROUGHNESS = 0.95;
	} else {
		vec2 cell = UV * 12.0;
		vec2 soft = fwidth(cell);
		vec2 off = 0.5 - abs(fract(cell) - 0.5);  // distance to the nearest wire
		vec2 wire = (1.0 - smoothstep(vec2(0.045), vec2(0.045) + soft, off)) * min(vec2(1.0), 0.09 / soft);
		float steel = max(wire.x, wire.y);
		float press = min(off.x, off.y);           // the cloth is darker where the wire holds it back
		vec3 stain = texture(grain, vec2(world.x + world.z, world.y) * vec2(0.62, 0.19)).rgb;  // sand washed down through the weave
		vec3 cloth = texture(liner, UV * 1.6).rgb * pow(COLOR.rgb, vec3(2.2)) * mix(0.66, 1.0, smoothstep(0.0, 0.3, press));
		cloth *= 0.45 + stain * 1.5;
		float splash = smoothstep(0.62, 1.0, UV.y + 0.3 * stain.r);  // UV runs down the side
		ALBEDO = mix(mix(cloth, sand * 0.62, splash * 0.7), vec3(0.17, 0.13, 0.10) * (0.6 + stain.r), steel * 0.62);
		ROUGHNESS = mix(0.94, 0.55, steel);
		METALLIC = steel * 0.5;
	}
}
