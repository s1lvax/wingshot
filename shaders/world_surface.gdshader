shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Every built surface of a map: one layer of material, and what twenty years did to it.
// Geometry carries (see scripts/world/arch/ArchMesher.gd):
//   UV       metres across the surface (texture laid in world space, so boxes join without a seam)
//   COLOR    rgb = paint or pigment (linear), a = wear: how much of the layer has come away (0..1)
//   UV2      x = height above the ground the surface stands on, y = distance below the ledge over it
//   CUSTOM0  x = damp (moss, stains), y = seed (shifts the masks per building), z = lift (0..1 dry indoors)

uniform sampler2D albedo_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_a : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D albedo_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_b : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_b : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D masks : filter_linear_mipmap, repeat_enable;

uniform float tile_a = 2.6;      // metres one copy of the picture covers
uniform float tile_b = 3.0;
uniform float has_under = 0.0;   // 1: layer b shows where a has come away
uniform int tint_mode = 1;       // 0 natural (colour only pulls), 1 paint, 2 glazed tile (colour is the pigment), 3 the same on a pale blue ground
uniform float macro = 0.6;       // slow drift of tone over tens of metres
uniform float anti_tile = 0.0;   // blend in a shifted copy in blotches
uniform float dirt = 0.8;        // how much dirt it takes at the foot of walls and under ledges
uniform float crack = 0.0;       // cracks when it lies on the ground
uniform float wear_size = 2.4;   // size of the lost pieces, metres
uniform float wear_grain = 1.0;  // how much longer than wide they are
uniform float wear_tiles = 0.0;  // whole tiles fall: tiles across one picture
uniform float metal = 0.0;
uniform float normal_scale = 1.0;
uniform float glaze = 0.0;       // glazed tile: smooth, with a clear coat
uniform float water_level = -100.0;
uniform vec3 paint_mul : source_color = vec3(1.0);  // for meshes without vertex colour (stand-in props)

#include "res://shaders/atmo/wet.gdshaderinc"

varying vec3 wpos;
varying vec3 wnrm;
varying vec4 facts;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	facts = CUSTOM0;
}

void fragment() {
	float up = smoothstep(0.55, 0.9, wnrm.y);
	float wall = 1.0 - smoothstep(0.2, 0.6, abs(wnrm.y));
	float rise = UV2.x;
	float below = UV2.y;
	float damp = facts.x;
	float seed = facts.y;
	float dry = facts.z;
	// where we are on the surface, in metres, the same on both sides of a corner
	vec2 q = mix(vec2(wpos.x + wpos.z, wpos.y), wpos.xz, step(0.5, abs(wnrm.y))) + vec2(seed * 37.0, seed * 91.0);

	vec4 big = texture(masks, q / 23.0);
	vec4 mid = texture(masks, q / 6.1 + big.rb * 0.15);
	vec4 fine = texture(masks, q / 1.37);

	// --- the top layer
	vec2 ua = UV / tile_a;
	vec3 alb = texture(albedo_a, ua).rgb;
	vec3 nrm = texture(normal_a, ua).rgb;
	vec3 orm = texture(orm_a, ua).rgb;
	if (anti_tile > 0.5) {
		vec2 ub = ua * 0.83 + vec2(0.37, 0.61);
		float k = smoothstep(0.38, 0.62, mid.b);
		alb = mix(alb, texture(albedo_a, ub).rgb, k);
	}
	vec3 paint = COLOR.rgb * paint_mul;
	// one value per tile, for surfaces made of tiles
	vec4 c1 = vec4(0.5);
	vec4 c2 = vec4(0.5);
	if (wear_tiles > 0.5) {
		vec2 cell = (floor(ua * wear_tiles) + 0.5) / wear_tiles * tile_a;
		c1 = textureLod(masks, (cell + vec2(seed * 37.0, seed * 91.0)) / 9.3, 0.0);
		c2 = textureLod(masks, (cell + vec2(seed * 11.0)) / 0.71, 0.0);
	}
	if (tint_mode >= 2) {
		// glazed tile: the picture is blue on white; the pigment takes the place of the blue.
		// Sun has bleached it unevenly, no two tiles were fired alike, and the white has yellowed.
		float pig = clamp((alb.b - alb.r) * 3.2, 0.0, 1.0);
		float lum = dot(alb, vec3(0.3, 0.5, 0.2));
		float bleach = clamp(0.05 + 0.45 * big.b + 0.3 * (c2.r - 0.5), 0.0, 0.7);
		vec3 ink = mix(paint * (0.55 + lum * 1.6), vec3(lum * 1.1), bleach * 0.45);
		alb = mix(alb, ink, min(pig * 1.25, 1.0) * (1.0 - 0.3 * bleach));
		if (tint_mode == 3) {
			// a wall-run lane: the ground of the tile is glazed in the pale of the same blue
			alb = mix(alb, paint * (1.2 + lum * 1.6) + vec3(0.02, 0.05, 0.12), 0.45);
		}
		alb *= mix(vec3(1.0), vec3(0.95, 0.9, 0.78), 0.35 + 0.5 * mid.r) * (0.9 + 0.2 * c2.g);
	} else {
		alb *= paint;
	}
	float rough = orm.g;
	float met = max(orm.b, metal * (1.0 - orm.g * 0.5));
	float ao = orm.r;
	float coat = glaze;

	// --- where it has come away, the layer underneath
	float wear = COLOR.a;
	float lost = 0.0;
	if (has_under > 0.5 && wear > 0.004) {
		float field;
		if (wear_tiles > 0.5) {
			// whole tiles: one value per tile, more of them gone low down and in clusters
			field = c1.r * 0.6 + c2.g * 0.3 + big.r * 0.1;
		} else {
			vec2 qw = q / wear_size;
			qw.x *= mix(1.0, wear_grain, step(1.0, wear_grain));
			qw.y *= mix(1.0 / max(wear_grain, 0.05), 1.0, step(1.0, wear_grain));
			vec4 w1 = texture(masks, qw * 0.21);
			field = w1.r * 0.55 + mid.b * 0.3 + fine.g * 0.15;
		}
		// plaster goes first at the foot of the wall and under the eaves
		float bias = (wear_tiles > 0.5 ? 0.6 : 1.0) * 0.16 * (1.0 - smoothstep(0.0, 1.6, rise)) + 0.10 * (1.0 - smoothstep(0.0, 1.2, below)) * step(0.0, below);
		float level = 1.0 - wear * 0.78 - bias * step(0.01, wear);
		float edge = wear_tiles > 0.5 ? 0.004 : 0.018;
		lost = smoothstep(level - edge, level + edge, field);
		// the lip of what is left throws a thin shadow on what shows
		float lip = smoothstep(level - 0.012, level + edge, field) - smoothstep(level + edge, level + edge + 0.05, field);
		vec2 ubw = UV / tile_b;
		vec3 alb_b = texture(albedo_b, ubw).rgb;
		vec3 nrm_b = texture(normal_b, ubw).rgb;
		vec3 orm_b_ = texture(orm_b, ubw).rgb;
		alb_b *= (1.0 - 0.45 * lip * (1.0 - step(0.5, wear_tiles))) * (wear_tiles > 0.5 ? 0.68 : 1.0);
		// the layer left standing is stained near the loss
		alb *= 1.0 - 0.18 * smoothstep(level - 0.14, level, field) * (1.0 - lost);
		alb = mix(alb, alb_b, lost);
		nrm = mix(nrm, nrm_b, lost);
		rough = mix(rough, orm_b_.g, lost);
		met = mix(met, orm_b_.b, lost);
		ao = mix(ao, orm_b_.r * (1.0 - 0.3 * lip), lost);
		coat *= 1.0 - lost;
	}

	// --- slow drifts of tone, so no two walls match
	float drift = (big.r - 0.5) * 0.42 + (mid.r - 0.5) * 0.2;
	alb *= 1.0 + macro * drift;
	alb = mix(alb, alb * vec3(1.05, 1.0, 0.92), macro * (big.b - 0.5) * 1.2);

	vec2 nxy = (nrm.xy * 2.0 - 1.0) * normal_scale;

	// --- cracks in the ground
	// the web is bent by the slow masks so it never repeats in step with the paving, and it comes in patches
	float crack_on = up * crack * smoothstep(0.56, 0.74, big.r * 0.55 + mid.b * 0.3 + big.g * 0.15 + damp * 0.1);
	vec4 ck = texture(masks, q / 9.7 + (big.rb - 0.5) * 0.55 + (mid.rg - 0.5) * 0.08 + 0.17);
	float crack_line = crack_on * (1.0 - smoothstep(0.004, 0.018, ck.a));
	alb *= 1.0 - 0.6 * crack_line;
	ao *= 1.0 - 0.5 * crack_line;

	// --- dirt: rising from the ground, dripping from ledges and sills, washed down the wall in streaks
	float streak = texture(masks, vec2(q.x * 0.55, q.y * 0.045)).b;
	float streak2 = fine.r;
	float rising = wall * (1.0 - smoothstep(0.0, 0.5 + mid.r * 1.5, rise));
	float drip = wall * step(0.0, below) * (1.0 - smoothstep(0.0, 0.3 + streak * 2.6, below));
	float wash = wall * smoothstep(0.52, 0.8, streak * 0.6 + streak2 * 0.4) * (0.35 + 0.65 * damp) * (1.0 - dry);
	float grime = dirt * clamp(rising * 0.62 + drip * 0.7 * (0.35 + streak) + wash * 0.4, 0.0, 1.0) * (1.0 - 0.6 * dry);
	alb = mix(alb, alb * vec3(0.34, 0.31, 0.25) + vec3(0.012, 0.012, 0.008), grime * 0.85);
	rough = mix(rough, 0.92, grime * 0.7);
	coat *= 1.0 - grime;

	// --- floors and paving: twenty years of dust and leaf mould lying in drifts
	float soil = up * dirt * smoothstep(0.38, 0.78, big.b * 0.45 + mid.r * 0.4 + fine.g * 0.15);
	alb = mix(alb, alb * vec3(0.5, 0.44, 0.34), soil * 0.7);
	rough = mix(rough, 0.95, soil * 0.6);
	coat *= 1.0 - soil;

	// --- indoors no rain washes the walls, but the roof leaks: brown runs down from the ceiling, mould in blotches
	float leak = dry * wall * smoothstep(0.5, 0.78, streak * 0.6 + big.b * 0.4) * (0.5 + 0.5 * mid.r);
	float mould = dry * smoothstep(0.6, 0.82, mid.b * 0.55 + fine.r * 0.3 + damp * 0.25);
	alb = mix(alb, alb * vec3(0.6, 0.5, 0.36), leak * 0.6 * dirt);
	alb *= 1.0 - 0.4 * mould * dirt * (0.5 + fine.g);
	rough = mix(rough, 0.95, max(leak, mould) * 0.5);

	// --- moss and damp: in the joints first, at the foot of walls, under ledges, along the cracks
	float joint = 1.0 - smoothstep(0.55, 0.9, ao);
	float press = damp * (0.28 + 0.72 * max(max(rising, drip), up * 0.5)) * (1.0 - dry)
		+ crack_on * (1.0 - smoothstep(0.006, 0.035, ck.a)) * (0.12 + 0.3 * damp) * (0.4 + 1.2 * fine.b)
		+ up * joint * damp * 0.35 * (1.0 - dry);
	float grow = press * (0.55 + 0.9 * mid.b) + (fine.g - 0.5) * 0.22 * step(0.02, press);
	float moss = smoothstep(0.5, 0.66, grow);
	alb *= 1.0 - 0.28 * smoothstep(0.28, 0.55, grow) * (1.0 - moss);
	if (moss > 0.003) {
		vec3 alb_m = texture(moss_tex, q / 1.7).rgb * vec3(0.8, 0.86, 0.62);
		alb = mix(alb, alb_m, moss * 0.92);
		nxy *= 1.0 - 0.6 * moss;
		rough = mix(rough, 0.96, moss);
		met *= 1.0 - moss;
		coat *= 1.0 - moss;
	}

	// --- the river's tide line
	float wet = (1.0 - smoothstep(water_level + 0.05, water_level + 0.55 + mid.r * 0.3, wpos.y)) * (1.0 - dry);
	alb *= 1.0 - 0.5 * wet;
	rough = mix(rough, 0.2, wet * 0.8);

	// --- rain water standing in the hollows of anything flat and out of doors (shaders/atmo/wet.gdshaderinc)
	rough = mix(rough, 0.16, coat * 0.8);
	vec3 alb_wet = alb;
	float rough_wet = rough;
	float puddle;
	wet_surface(wpos, wnrm, alb_wet, rough_wet, puddle);
	float open_air = (1.0 - dry) * (1.0 - moss);
	puddle *= open_air;
	alb = mix(alb, alb_wet, open_air);
	rough = mix(rough, rough_wet, open_air);
	met *= 1.0 - puddle;

	ALBEDO = alb;
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	METALLIC = clamp(met, 0.0, 1.0);
	AO = clamp(ao, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.35;
	NORMAL_MAP = vec3(nxy * 0.5 + 0.5, nrm.z);
	NORMAL_MAP_DEPTH = 1.0 - puddle;
	if (coat > 0.01) {
		CLEARCOAT = coat * 0.6;
		CLEARCOAT_ROUGHNESS = 0.12;
	}
}
