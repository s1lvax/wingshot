shader_type spatial;
// Marks left on surfaces, drawn in the shader so they need no textures. One flat quad per instance.
// INSTANCE_CUSTOM: x kind (0 masonry crater, 1 chipped tile, 2 wood, 3 metal, 4 glass, 5 scorch, 6 blood), y seed.
// COLOR: the colour of the material under the surface (fresh plaster, bare wood, bright steel).
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert, specular_disabled;
varying vec4 v_custom;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() { v_custom = INSTANCE_CUSTOM; }

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float seed = v_custom.y * 37.0;
	float ang = atan(p.y, p.x);
	float r = length(p);
	float wob = noise(vec2(ang * 2.2 + seed, seed)) * 0.5 + noise(vec2(ang * 6.0 - seed, seed * 2.0)) * 0.25;
	int kind = int(v_custom.x + 0.5);
	vec3 col = COLOR.rgb;
	float a = 0.0;
	float rough = 0.95;
	float metal = 0.0;
	float spec = 0.5;
	if (kind == 0 || kind == 1) {
		// dark hole, a ring of fresh broken material around it, dust haze outside
		float hole = 1.0 - smoothstep(0.10, 0.17, r);
		float chip_r = (kind == 0) ? 0.24 + wob * 0.26 : 0.22 + step(0.5, wob) * 0.30;
		float chip = 1.0 - smoothstep(chip_r - 0.05, chip_r, r);
		float haze = (1.0 - smoothstep(0.3, 1.0, r)) * 0.18;
		col = mix(col * (0.45 + 0.3 * noise(p * 9.0 + seed)) * (0.6 + 0.4 * smoothstep(0.1, chip_r, r)), vec3(0.02), hole);
		a = max(chip * 0.9, haze);
	} else if (kind == 2) {
		// wood: a hole with splinters torn along the grain (the quad's X axis)
		vec2 g = vec2(p.x * 0.45, p.y * 1.6);
		float tear = 1.0 - smoothstep(0.12, 0.30 + 0.25 * noise(vec2(p.y * 14.0 + seed, seed)), length(g));
		float hole = 1.0 - smoothstep(0.08, 0.14, r);
		col = mix(col * (0.45 + 0.2 * noise(vec2(p.x * 3.0, p.y * 30.0) + seed)), vec3(0.03, 0.02, 0.015), hole);
		a = max(tear, hole);
	} else if (kind == 3) {
		// metal: punched hole, bright bare ring, paint flaked off around
		float hole = 1.0 - smoothstep(0.09, 0.13, r);
		float ring = 1.0 - smoothstep(0.16, 0.22 + wob * 0.10, r);
		col = mix(vec3(0.42, 0.41, 0.40), vec3(0.01), hole);
		a = max(ring, hole);
		rough = mix(0.35, 0.9, hole);
		metal = 1.0 - hole;
	} else if (kind == 4) {
		// glass: white star of cracks
		float rays = pow(abs(sin(ang * 5.0 + seed)) , 90.0) + pow(abs(sin(ang * 8.0 - seed * 2.0)), 140.0);
		float hole = 1.0 - smoothstep(0.05, 0.09, r);
		a = max(hole, rays * (1.0 - smoothstep(0.2, 0.95, r)) * 0.5);
		col = mix(vec3(0.55, 0.6, 0.62), vec3(0.03), hole);
		rough = 0.3;
	} else if (kind == 5) {
		// scorch: soot, densest in the middle, streaked outward, flecked with grey ash
		float streak = noise(p / max(r, 0.001) * 4.0 + seed) * 0.7 + noise(p * 5.0 - seed) * 0.3;
		a = (1.0 - smoothstep(0.35, 1.0, r / (0.6 + 0.4 * streak))) * 0.92;
		float ash = smoothstep(0.62, 0.86, noise(p * 9.0 + seed * 2.0)) * smoothstep(0.15, 0.55, r);
		col = mix(vec3(0.010, 0.009, 0.008), vec3(0.085, 0.080, 0.074), ash);
		spec = 0.0;     // soot does not mirror the sky: it stays black from any angle
	} else {
		// blood: small, dark, a few drops; never a pool
		float blob = 1.0 - smoothstep(0.20 + wob * 0.25, 0.26 + wob * 0.25, r);
		float drops = step(0.80, noise(p * 7.0 + seed)) * (1.0 - smoothstep(0.4, 0.95, r));
		a = max(blob, drops) * 0.85;
		col = vec3(0.16, 0.012, 0.012);
		rough = 0.45;
	}
	ALBEDO = col;
	ALPHA = a * COLOR.a;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
}
