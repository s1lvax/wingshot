shader_type spatial;
// The supply case in the paint of its tier. There is one model, painted for the field: whatever is green on it takes
// the tier's colour, and what is light green the tier's trim.

uniform sampler2D albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D lamps : source_color, hint_default_black, filter_linear_mipmap;
uniform vec4 panel : source_color = vec4(0.2, 0.3, 0.2, 1.0);
uniform vec4 trim : source_color = vec4(0.5, 0.6, 0.4, 1.0);
uniform vec4 glow : source_color = vec4(1.0);
uniform float power = 0.0; // of the light strips, from 0

void fragment() {
	vec3 c = texture(albedo, UV).rgb;
	float light = dot(c, vec3(0.2126, 0.7152, 0.0722));
	float green = smoothstep(0.03, 0.16, (c.g - max(c.r, c.b)) / max(c.g, 0.002));
	vec3 paint = mix(panel.rgb * light / 0.10, trim.rgb * light / 0.38, smoothstep(0.16, 0.30, light));
	ALBEDO = mix(c, paint, green);
	NORMAL_MAP = texture(bumps, UV).rgb;
	METALLIC = 0.45;
	ROUGHNESS = 0.46;
	EMISSION = glow.rgb * dot(texture(lamps, UV).rgb, vec3(0.4)) * (0.8 + power * 7.0);
}
