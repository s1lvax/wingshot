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
uniform float abyss = 0.0; // 1: the Prestige Vault, with Dark Matter for paint, its steel black and gold
uniform float motion_scale = 1.0;
varying vec3 at;
varying vec3 to_eye;
#include "res://shaders/mythic_paint.gdshaderinc"

void vertex() {
	at = VERTEX;
	to_eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX;
}

void fragment() {
	vec3 c = texture(albedo, UV).rgb;
	float light = dot(c, vec3(0.2126, 0.7152, 0.0722));
	float leaf = (c.g - max(c.r, c.b)) / max(c.g, 0.002);
	float green = smoothstep(0.03, 0.16, leaf);
	vec3 paint = mix(panel.rgb * light / 0.10, trim.rgb * light / 0.38, smoothstep(0.16, 0.30, light));
	ALBEDO = mix(c, paint, green);
	NORMAL_MAP = texture(bumps, UV).rgb;
	METALLIC = 0.45;
	ROUGHNESS = 0.46;
	float strips = dot(texture(lamps, UV).rgb, vec3(0.4));
	EMISSION = glow.rgb * strips * (0.8 + power * 7.0);
	if (abyss > 0.5) {
		float gilt = smoothstep(0.20, 0.46, light); // what was bright steel is gold and the rest of it black,
		float night = max(green, smoothstep(0.005, 0.04, leaf)); // what was green has the sky in it,
		float shade = smoothstep(0.02, 0.14, light);
		if (UV.x > 0.7475 && UV.x < 0.848 && UV.y > 0.672 && UV.y < 0.755) { // (the print on the lid is small in the picture: its edge is drawn anew)
			float soft = max(fwidth(light), 0.004);
			gilt = smoothstep(0.34 - soft, 0.34 + soft, light);
			night = 1.0 - gilt;
			shade = 1.0;
		}
		float lamp = smoothstep(0.003, 0.02, strips); // and the light strips are nothing but light
		night *= 1.0 - lamp;
		gilt *= (1.0 - night) * (1.0 - lamp);
		vec3 p = at * 8.0;
		float px = max(length(dFdx(p)), length(dFdy(p)));
		float hollow;
		vec3 sky = dark_matter(p, -normalize(to_eye), px, TIME * motion_scale + 40.0, vec3(0.0), 0.0, 1.0, hollow);
		vec3 steel = mix(vec3(0.016, 0.015, 0.022) * (0.4 + light * 9.0), vec3(1.0, 0.62, 0.22) * (0.45 + 0.75 * light), gilt);
		ALBEDO = mix(steel, paint * 0.6, night) * (1.0 - lamp);
		METALLIC = mix(mix(0.75, 1.0, gilt), 0.45, night);
		ROUGHNESS = mix(mix(0.36, 0.24, gilt), 0.20, night);
		EMISSION += sky * night * shade * (0.75 + 1.4 * power) + vec3(1.0, 0.52, 0.13) * gilt * (0.22 + 0.5 * power);
	}
}
