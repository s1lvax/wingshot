shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// A skin over a weapon's own maps (SkinCatalog.apply_skin). Only its steel is painted: cloth, rubber, dirt, creases and
// worn edges stay the original's. The pattern is worked out in the space of the part, so it needs no picture and no UVs,
// runs on from part to part and moves with each.

uniform sampler2D albedo_map : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_map : hint_default_white, filter_linear_mipmap_anisotropic; // green
uniform sampler2D metal_map : hint_default_white, filter_linear_mipmap_anisotropic; // blue
uniform sampler2D ao_map : hint_default_white, filter_linear_mipmap_anisotropic;    // red
uniform sampler2D glow_map : source_color, hint_default_black, filter_linear_mipmap_anisotropic;
uniform vec4 own = vec4(1.0); // the original's roughness, metallic, normal scale and glow

uniform vec3 base_color : source_color = vec3(0.2);
uniform vec3 accent_color : source_color = vec3(1.0, 0.6, 0.1);
uniform float metallic : hint_range(0.0, 1.0) = 0.5;
uniform float roughness : hint_range(0.0, 1.0) = 0.5;
uniform int pattern_id = 0;
uniform float emission_strength = 0.0;
uniform float unit = 0.16; // metres to one unit of the pattern
instance uniform vec3 part_at = vec3(0.0); // where the part sits in the weapon

const float GREY = 0.045; // how bright the Carbon steel is in the middle

varying vec3 at;
varying vec3 facing;

void vertex() {
	at = (VERTEX + part_at) / unit;
	facing = abs(NORMAL);
}

vec3 hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 e = vec2(1.0, 0.0);
	return mix(mix(mix(hash(i).x, hash(i + e.xyy).x, f.x), mix(hash(i + e.yxy).x, hash(i + e.xxy).x, f.x), f.y),
		mix(mix(hash(i + e.yyx).x, hash(i + e.xyx).x, f.x), mix(hash(i + e.yxx).x, hash(i + e.xxx).x, f.x), f.y), f.z);
}

// Shards: how far a place is from the edge of its own, and three random numbers of that one.
vec4 shard(vec3 p) {
	vec2 near = vec2(9.0);
	vec3 who = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		vec3 c = floor(p - 0.5) + vec3(float(i & 1), float(i >> 1 & 1), float(i >> 2));
		vec3 h = hash(c + 3.1);
		float d = length(c + 0.2 + 0.6 * h - p);
		if (d < near.x) {
			near = vec2(d, near.x);
			who = h;
		} else {
			near.y = min(near.y, d);
		}
	}
	return vec4(near.y - near.x, who);
}

// 1 where v is over the edge, never sharper than a pixel.
float over(float v, float edge) {
	float w = max(fwidth(v), 0.002);
	return smoothstep(edge - w, edge + w, v);
}

void fragment() {
	vec3 raw = texture(albedo_map, UV).rgb;
	float rough = texture(rough_map, UV).g * own.x;
	float metal = texture(metal_map, UV).b * own.y;
	float light = dot(raw, vec3(0.2126, 0.7152, 0.0722));
	float hi = max(raw.r, max(raw.g, raw.b));
	float strong = (hi - min(raw.r, min(raw.g, raw.b))) / max(hi, 0.004);
	float mark = smoothstep(0.55, 0.80, strong) * smoothstep(0.08, 0.20, hi); // amber marks take the accent
	float shade = clamp(sqrt(light / GREY), 0.3, 1.3);
	float turn = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);

	vec3 p = at;
	vec3 col = base_color;
	float glow = 0.0;     // how much of the accent shines
	float gloss = roughness;
	float chips = 0.0;    // how easily the paint comes off
	if (pattern_id == 1) { // hazard: broad slanted bars, badly chipped
		col = mix(base_color, accent_color, over(abs(fract((p.z + p.y) * 1.25) - 0.5) * 2.0, 0.5));
		chips = 0.10;
	} else if (pattern_id == 2) { // ivory: old bone, brown in its creases, with hair-thin veins
		float v = abs(noise(p * 3.0 + noise(p * 8.0) * 0.6) - 0.5);
		col = mix(base_color, accent_color, (1.0 - over(v, 0.012)) * 0.6 + smoothstep(0.45, 0.75, noise(p * 1.7 + 9.0)) * 0.16);
		col *= mix(accent_color * 1.3, vec3(1.0), smoothstep(0.45, 0.95, shade));
	} else if (pattern_id == 3) { // cobalt: thin lines along the barrel
		col = mix(base_color, accent_color, over(abs(fract(p.y * 3.6 + p.x * 3.6) - 0.5) * 2.0, 0.90) * 0.85);
	} else if (pattern_id == 4) { // relic: copper through the patina
		float c = smoothstep(0.50, 0.58, noise(p * 3.4) * 0.62 + noise(p * 12.0) * 0.38);
		col = mix(base_color * (0.75 + 0.5 * noise(p * 23.0)), accent_color, c);
		gloss += 0.16 - 0.30 * c;
	} else if (pattern_id == 5) { // obsidian: knapped glass, a light between its shards
		vec3 bend = vec3(noise(p * 1.7), noise(p * 1.7 + 7.0), noise(p * 1.7 + 13.0)); // (off the grid)
		vec4 s = shard(p * vec3(2.0, 2.4, 1.7) + bend * 2.4);
		glow = 1.0 - over(s.x, 0.025);
		col = mix(base_color * (0.45 + 1.5 * s.y), accent_color, max(glow, 0.45 * smoothstep(0.14, 0.0, s.x)));
		NORMAL = normalize(NORMAL + (s.yzw - 0.5) * 0.45);
		glow += 0.35 * smoothstep(0.16, 0.0, s.x);
	} else if (pattern_id == 6) { // crimson: long splinters
		vec4 s = shard(vec3(p.x * 1.6, p.y * 2.6 + p.z * 1.1, p.z * 0.95 - p.y * 0.5));
		col = mix(base_color * (0.55 + 0.9 * s.z), accent_color, step(0.72, s.y));
		col = mix(col * 0.25, col, over(s.x, 0.03));
	} else if (pattern_id == 7) { // azulejo: a painted tile, over and over, on whichever side it is seen from
		vec2 q = (facing.x > max(facing.y, facing.z) ? p.zy : (facing.y > facing.z ? p.zx : p.xy)) * 2.1;
		vec2 t = abs(fract(q) - 0.5) * 2.0; // 0 in the middle of the tile, 1 at its joints
		float far = length(1.0 - t);        // from its corner
		float petal = length((t - 0.36) * mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * vec2(1.0, 1.9));
		float ink = max(max(1.0 - over(abs(petal - 0.31), 0.045), 1.0 - over(abs(far - 0.62), 0.045)), 1.0 - over(abs(far - 0.36), 0.07));
		float wash = max(1.0 - over(petal, 0.31), 1.0 - over(far, 0.30));
		col = mix(base_color, mix(base_color, accent_color, 0.62), wash);
		col = mix(col, accent_color * 0.7, ink);
		col = mix(col, vec3(0.62, 0.36, 0.05), max(1.0 - over(length(t), 0.15), 1.0 - over(far, 0.14))); // ochre
		float joint = over(max(t.x, t.y), 0.955);
		col = mix(col * (0.90 + 0.14 * hash(vec3(floor(q), 5.0)).x), vec3(0.24, 0.22, 0.19), joint * 0.8);
		gloss += joint * 0.5;
	} else if (pattern_id == 8) { // solar: a sun behind the grip and its rays
		vec2 d = p.zy - vec2(0.35, -0.10);
		float r = length(d);
		float a = atan(d.y, d.x) * 3.5; // 22 rays, every other one short
		float ray = over(abs(fract(a) - 0.5) * 2.0, 0.55 + 0.07 * r + 0.20 * step(0.5, fract(a * 0.5 - 0.25)));
		glow = max(ray, 1.0 - over(r, 0.34));
		col = mix(base_color, base_color * vec3(0.50, 0.18, 0.08), smoothstep(0.4, 6.0, r));
		col = mix(col, mix(accent_color, base_color * 1.3, smoothstep(0.5, 5.0, r)), glow);
		glow *= exp(-r * 0.30);
	} else if (pattern_id == 9) { // aurora: slow curtains; their colours run as the weapon turns
		float w = noise(p * vec3(1.3, 0.5, 1.3)) * 1.5 + p.z * 0.42 + p.y * 0.12;
		float band = pow(0.5 + 0.5 * sin(w * 6.2832), 1.6) * (0.55 + 0.75 * noise(p * vec3(7.0, 0.7, 7.0)));
		vec3 hue = 0.5 + 0.5 * cos(6.2832 * (w * 0.37 + turn * 0.6 + vec3(0.50, 0.02, 0.78)));
		col = mix(mix(base_color * 0.4, vec3(0.10, 0.02, 0.17), 0.5 + 0.5 * sin(w * 4.0)), mix(accent_color, hue, 0.65), clamp(band, 0.0, 1.0));
		glow = band * band;
	}
	col = mix(col, accent_color, mark);

	float bare = smoothstep(0.16, 0.34, light) * (1.0 - mark); // steel shows on the edges the original has worn
	bare = max(bare, over(noise(p * 9.0) * 0.55 + noise(p * 31.0) * 0.45, 0.86 - chips - 0.10 * roughness));
	float cloth = 1.0 - smoothstep(0.12, 0.30, metal);
	float stay = max(cloth, bare * 0.9);

	ALBEDO = mix(col * shade, raw, stay);
	METALLIC = mix(metallic, metal, stay);
	ROUGHNESS = clamp(mix(gloss + (rough - 0.5) * 0.5, rough, stay), 0.06, 1.0);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = own.z;
	AO = texture(ao_map, UV).r;
	EMISSION = texture(glow_map, UV).rgb * own.w + accent_color * glow * (1.0 - stay) * emission_strength * 0.5;
}
