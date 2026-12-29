shader_type particles;
// One process shader for every pooled particle. Nothing is emitted by the system itself: code hands over
// position, velocity, colour and CUSTOM = (angle, size, 0, 0); this ages, moves, grows and fades it.
uniform float gravity = 0.0;
uniform float damping = 1.0;
uniform float grow_from = 1.0;      // size multiplier at birth
uniform float grow_to = 1.0;        // and at death
uniform float fade_in = 0.0;        // fraction of life
uniform float fade_out = 0.5;       // fraction of life where the fade to nothing starts
uniform float life_rand = 0.35;
uniform float cool = 0.0;           // 1: colour falls toward dark red as it ages (fire)
uniform float spin = 0.0;           // radians per second
uniform bool upright = false;     // flames: stay upright, lean only a little
uniform int mode = 0;               // 0 billboard, 1 streak along velocity, 2 tumbling solid

void start() {
	if (RESTART_POSITION) {
		ACTIVE = false;             // the system's own emission: never wanted
	} else {
		USERDATA1 = COLOR;
		if (upright) {
			CUSTOM.x = (fract(CUSTOM.x * 3.7) - 0.5) * 0.5;
		}
		CUSTOM.z = 0.0;
	}
}

void process() {
	float seed = fract(CUSTOM.x * 73.1);
	CUSTOM.z += DELTA / (LIFETIME * (1.0 - life_rand * seed));
	float t = CUSTOM.z;
	if (t >= 1.0) {
		ACTIVE = false;
	}
	VELOCITY.y += gravity * DELTA;
	VELOCITY *= max(0.0, 1.0 - damping * DELTA);
	float s = CUSTOM.y * mix(grow_from, grow_to, pow(clamp(t, 0.0, 1.0), 0.6));
	float a = (fade_in > 0.0 ? smoothstep(0.0, fade_in, t) : 1.0) * (1.0 - smoothstep(fade_out, 1.0, t));
	vec3 c = USERDATA1.rgb * mix(vec3(1.0), mix(vec3(1.0), vec3(0.45, 0.12, 0.03), t), cool);
	COLOR = vec4(c, USERDATA1.a * a);
	if (mode == 1) {
		vec3 y = normalize(VELOCITY + vec3(0.0, 0.0001, 0.0));
		vec3 x = normalize(cross(y, vec3(0.31, 0.52, 0.79)));
		vec3 z = cross(x, y);
		float len = s * (2.0 + length(VELOCITY) * 0.45);
		TRANSFORM[0].xyz = x * s;
		TRANSFORM[1].xyz = y * len;
		TRANSFORM[2].xyz = z * s;
	} else if (mode == 2) {
		vec3 axis = normalize(vec3(seed - 0.5, fract(seed * 13.7) - 0.5, fract(seed * 5.3) - 0.5) + vec3(0.001));
		float ang = CUSTOM.x + t * LIFETIME * spin * (0.5 + seed);
		float cs = cos(ang);
		float sn = sin(ang);
		float k = 1.0 - cs;
		mat3 r = mat3(
			vec3(cs + axis.x * axis.x * k, axis.y * axis.x * k + axis.z * sn, axis.z * axis.x * k - axis.y * sn),
			vec3(axis.x * axis.y * k - axis.z * sn, cs + axis.y * axis.y * k, axis.z * axis.y * k + axis.x * sn),
			vec3(axis.x * axis.z * k + axis.y * sn, axis.y * axis.z * k - axis.x * sn, cs + axis.z * axis.z * k));
		TRANSFORM[0].xyz = r[0] * s;
		TRANSFORM[1].xyz = r[1] * s;
		TRANSFORM[2].xyz = r[2] * s;
	} else {
		CUSTOM.x += spin * DELTA * (seed - 0.5);
		TRANSFORM[0].xyz = vec3(s, 0.0, 0.0);
		TRANSFORM[1].xyz = vec3(0.0, s, 0.0);
		TRANSFORM[2].xyz = vec3(0.0, 0.0, s);
	}
}
