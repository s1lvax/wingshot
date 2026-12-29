shader_type spatial;
// Rain that stands on old paving: still, dark, its edge drying in from the rim.
uniform sampler2D tiles : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D masks : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tile = 1.6;                         // metres one copy of the paving covers
uniform float broken = 1.5;                       // how much the edge wanders
uniform vec4 pool = vec4(0.0, 0.0, 1.0, 1.0);     // middle x, z and half sizes
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wpos.xz;
	float n = texture(masks, p / 4.3).b * 0.6 + texture(masks, p / 1.3).r * 0.4;
	float deep = 1.0 - length((p - pool.xy) / pool.zw) + (n - 0.5) * broken;
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (deep < dither * 0.10) {
		discard;
	}
	float water = smoothstep(0.06, 0.16, deep);
	ALBEDO = texture(tiles, p / tile).rgb * tint * mix(0.62, 0.30, water);
	ROUGHNESS = mix(0.42, 0.035, water);
	SPECULAR = 0.5;
}
