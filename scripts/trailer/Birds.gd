extends MultiMeshInstance3D
## Pigeons for the film, made to be seen from a metre away: the game's own flocks are built for twenty.
## A bird is a function of time, so a shot can be run at any speed: add() them, then pose(t) every frame.

const SHADER := "
shader_type spatial;
render_mode cull_disabled;
varying vec3 w;
varying vec3 tint;
void vertex() {
	float k = INSTANCE_CUSTOM.x; // 0 sits, 1 flies
	float ph = INSTANCE_CUSTOM.y;
	float amp = INSTANCE_CUSTOM.z;
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	w = vec3(UV, UV2.x);
	tint = COLOR.rgb;
	if (UV2.x != 0.0) {
		// the arm swings, the hand lags behind it: tips up on the way down, folded in and hanging on the way up
		float up = max(cos(ph), 0.0) * amp;
		float a = amp * (0.22 + 0.92 * sin(ph));
		float b = -0.62 * amp * cos(ph) - 0.12;
		float d = max(abs(p.x) - 0.03, 0.0) * (1.0 - 0.3 * up);
		float arm = min(d, 0.12);
		float hand = max(d - 0.12, 0.0);
		float ang = d > 0.12 ? a + b : a;
		p.y += arm * sin(a) + hand * sin(a + b) + (p.z - 0.02) * 0.5 * cos(ph) * amp * UV.x;
		p.z -= 0.07 * up * UV.x;
		p.x = UV2.x * (0.03 + arm * cos(a) + hand * cos(a + b));
		n = vec3(-UV2.x * sin(ang), cos(ang), 0.0);
	}
	VERTEX = mix(CUSTOM0.xyz, p, k);
	NORMAL = normalize(mix(CUSTOM1.xyz, n, k) + vec3(0.0, 1e-4, 0.0));
}
void fragment() {
	vec3 c = tint;
	vec3 thin = vec3(0.0);
	if (w.z != 0.0) {
		float s = w.x;
		float t = w.y;
		c = mix(vec3(0.34, 0.36, 0.41), vec3(0.13, 0.13, 0.15), smoothstep(0.45, 0.95, s * 0.7 + t * 0.45));
		float bar = step(s, 0.5) * (smoothstep(0.62, 0.64, t) - smoothstep(0.72, 0.74, t) + smoothstep(0.86, 0.88, t) - smoothstep(0.96, 0.98, t));
		c = mix(c, vec3(0.05), clamp(bar, 0.0, 1.0));
		c *= 1.0 - 0.45 * smoothstep(0.35, 0.6, t) * smoothstep(0.80, 0.96, abs(fract(s * 15.0) * 2.0 - 1.0));
		thin = c * 1.6 * smoothstep(0.3, 0.9, t);
	}
	ALBEDO = c;
	ROUGHNESS = 0.7;
	SPECULAR = 0.25;
	BACKLIGHT = thin;
}
"

const LOOP := 10
const REACH := 10

# rings of the body from tail to beak: [z, y, half width, half height] flying, then the same standing
const FLY: Array = [[-0.115, 0.004, 0.012, 0.006], [-0.09, 0.002, 0.024, 0.016], [-0.05, -0.002, 0.036, 0.030], [-0.005, -0.004, 0.045, 0.041], [0.04, -0.002, 0.046, 0.043],
	[0.075, 0.004, 0.036, 0.034], [0.102, 0.011, 0.024, 0.023], [0.124, 0.016, 0.0195, 0.0195], [0.143, 0.018, 0.0175, 0.018], [0.157, 0.016, 0.009, 0.010], [0.182, 0.010, 0.0012, 0.0015]]
const SIT: Array = [[-0.112, 0.078, 0.014, 0.008], [-0.085, 0.088, 0.028, 0.024], [-0.045, 0.098, 0.041, 0.042], [0.0, 0.106, 0.050, 0.051], [0.036, 0.118, 0.048, 0.049],
	[0.056, 0.145, 0.036, 0.036], [0.064, 0.170, 0.024, 0.024], [0.070, 0.188, 0.0190, 0.0190], [0.085, 0.199, 0.0178, 0.0178], [0.099, 0.197, 0.009, 0.010], [0.119, 0.190, 0.0012, 0.0015]]

var _birds: Array[Dictionary] = []
var _fly := PackedVector3Array()
var _sit := PackedVector3Array()
var _col := PackedColorArray()
var _uv := PackedVector2Array()
var _side := PackedVector2Array()
var _idx := PackedInt32Array()

func _init() -> void:
	_body()
	_tail()
	for side: float in [-1.0, 1.0]:
		_wing(side)
		_leg(side)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _fly
	arrays[Mesh.ARRAY_NORMAL] = _normals(_fly)
	arrays[Mesh.ARRAY_COLOR] = _col
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _side
	arrays[Mesh.ARRAY_CUSTOM0] = _floats(_sit)
	arrays[Mesh.ARRAY_CUSTOM1] = _floats(_normals(_sit))
	arrays[Mesh.ARRAY_INDEX] = _idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
		(Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mesh.surface_set_material(0, mat)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	custom_aabb = AABB(Vector3(-200, -50, -200), Vector3(400, 200, 400))

## A bird that sits at `home` and leaves at second `go` for `way` (metres a second, once it is under way).
func sitting(home: Vector3, yaw: float, go: float, way: Vector3, size: float = 1.25) -> void:
	_birds.append({"home": home, "yaw": yaw, "go": go, "way": way, "size": size, "k": _birds.size()})

## A bird already on the wing, at `there` at second 0.
func flying(there: Vector3, way: Vector3, beat: float = 0.0, size: float = 1.25) -> void:
	_birds.append({"home": there, "go": -INF, "way": way, "size": size, "beat": beat, "k": _birds.size()})

func pose(t: float) -> void:
	if multimesh.instance_count != _birds.size():
		multimesh.instance_count = _birds.size()
	for b: Dictionary in _birds:
		var k: int = b["k"]
		var size := Vector3.ONE * float(b["size"])
		if t < float(b["go"]):
			# on its feet: a quick look round now and then
			var look := 0.5 * signf(sin(t * 1.7 + k * 2.3)) * smoothstep(0.9, 1.0, absf(sin(t * 1.7 + k * 2.3)))
			multimesh.set_instance_transform(k, Transform3D(Basis(Vector3.UP, float(b["yaw"]) + look).scaled(size), b["home"]))
			multimesh.set_instance_custom_data(k, Color(0, 0, 0))
			continue
		var p := _where(b, t)
		var v := (_where(b, t + 0.01) - _where(b, t - 0.01)) / 0.02
		var way: Vector3 = b["way"]
		var cruise: bool = float(b["go"]) == -INF
		var u := 9.0 if cruise else t - float(b["go"])
		# belly down, nose up while it climbs away, a lean that comes and goes
		var nose := Vector3(way.x, 0, way.z).normalized() + Vector3.UP * lerpf(0.16, 0.75, exp(-u * 1.8))
		var basis := Basis.looking_at(nose.normalized(), Vector3.UP, true) * Basis(Vector3.BACK, 0.22 * sin(t * 2.1 + k * 1.9))
		if not cruise:
			var from := Quaternion(Vector3.UP, float(b["yaw"]))
			basis = Basis(from.slerp(basis.get_rotation_quaternion(), smoothstep(0.0, 0.28, u)))
		var hz := lerpf(6.2, 8.6, exp(-u * 0.9)) + 0.25 * sin(k * 5.1)
		var beat := (float(b["beat"]) if cruise else PI * 0.5) + TAU * hz * (t if cruise else u)
		var amp := lerpf(0.8, 1.15, exp(-u * 1.2))
		p.y += 0.016 * -sin(beat) * amp
		var opened := smoothstep(0.0, 0.1, u)
		# standing, a bird turns round its feet; in the air, round its middle
		multimesh.set_instance_transform(k, Transform3D(basis.scaled(size), p + Vector3(0, 0.11 * size.y * opened, 0)))
		multimesh.set_instance_custom_data(k, Color(opened, fposmod(beat, TAU), amp))

func _where(b: Dictionary, t: float) -> Vector3:
	var k: int = b["k"]
	var way: Vector3 = b["way"]
	var drift := Vector3(sin(t * 1.3 + k), 0.6 * sin(t * 1.9 + k * 2.2), cos(t * 1.1 + k * 1.7)) * 0.12
	if float(b["go"]) == -INF:
		return b["home"] + way * t + drift
	var u := t - float(b["go"])
	var run := u - (1.0 - exp(-u * 3.0)) / 3.0
	var hop := 0.32 * (1.0 - exp(-u * 7.0))
	return b["home"] + way * run + Vector3(0, hop, 0) + drift * minf(1.0, u)

# ------------------------------------------------------------------------------------------------ the mesh

func _add(fly: Vector3, sit: Vector3, col: Color, uv := Vector2.ZERO, side := 0.0) -> int:
	_fly.append(fly)
	_sit.append(sit)
	_col.append(col)
	_uv.append(uv)
	_side.append(Vector2(side, 0))
	return _fly.size() - 1

func _body() -> void:
	var first := _fly.size()
	for r in FLY.size():
		for j in LOOP + 1:
			var a := TAU * j / LOOP
			var f: Array = FLY[r]
			var s: Array = SIT[r]
			var tilt: float = [0.15, 0.15, 0.2, 0.3, 0.65, 1.15, 1.35, 1.0, 0.1, -0.2, -0.3][r]
			var col := Color(0.30, 0.32, 0.37) if r < 5 else (Color(0.13, 0.20, 0.19).lerp(Color(0.2, 0.13, 0.22), 0.5 + 0.5 * cos(a * 2.0)) if r < 7 else Color(0.19, 0.21, 0.25))
			if r >= 9:
				col = Color(0.16, 0.14, 0.14)
			elif r < 2:
				col = Color(0.55, 0.56, 0.6)
			_add(Vector3(cos(a) * f[2], f[1] + sin(a) * f[3], f[0]),
				Vector3(cos(a) * s[2], s[1] + sin(a) * s[3] * cos(tilt), s[0] - sin(a) * s[3] * sin(tilt)), col)
	for r in FLY.size() - 1:
		for j in LOOP:
			var a := first + r * (LOOP + 1) + j
			_idx.append_array([a, a + 1, a + LOOP + 1, a + 1, a + LOOP + 2, a + LOOP + 1])

func _tail() -> void:
	var n := 7
	var first := _fly.size()
	for j in n:
		var u := lerpf(-1.0, 1.0, j / (n - 1.0))
		var grey := Color(0.3, 0.32, 0.37)
		_add(Vector3(u * 0.02, 0.004, -0.095), Vector3(u * 0.02, 0.084, -0.09), grey)
		_add(Vector3(u * 0.058, 0.002, -0.195 + 0.012 * u * u), Vector3(u * 0.025, 0.066, -0.18), grey)
		_add(Vector3(u * 0.066, 0.001, -0.222 + 0.016 * u * u), Vector3(u * 0.027, 0.060, -0.208), Color(0.06, 0.06, 0.07))
	for j in n - 1:
		for q in 2:
			var a := first + j * 3 + q
			_idx.append_array([a, a + 1, a + 3, a + 1, a + 4, a + 3])

func _wing(side: float) -> void:
	var first := _fly.size()
	for i in REACH + 1:
		var s := float(i) / REACH
		var x := 0.03 + 0.31 * s
		var lead := 0.055 + 0.045 * sin(minf(s / 0.38, 1.0) * PI * 0.5) - 0.17 * pow(maxf(s - 0.38, 0.0), 1.35)
		var trail := lerpf(-0.06, -0.078, sin(minf(s / 0.7, 1.0) * PI * 0.5)) + 0.075 * pow(maxf(s - 0.55, 0.0) / 0.45, 2.2)
		if i % 2 == 1 and s > 0.4:
			trail += 0.012 # the gaps between the long feathers
		for j in 3:
			var c := j / 2.0
			# folded: a drop along the flank, from the shoulder to past the rump
			var along := Vector3(0, 0.132, 0.05).lerp(Vector3(0, 0.082, -0.16), pow(s, 0.85))
			var wide := 0.062 * (1.0 - s * s) * (0.55 + 0.45 * minf(1.0, s * 5.0))
			var half := 0.049 * sqrt(maxf(0.0, 1.0 - pow((s - 0.25) / 0.95, 2.0))) + 0.003
			_add(Vector3(side * x, 0.012 + 0.012 * sin(c * PI), lerpf(lead, trail, c)),
				Vector3(side * half * (1.0 - 0.5 * c * c), along.y + wide * (c - 0.62), along.z - 0.02 * c), Color.WHITE, Vector2(s, c), side)
	for i in REACH:
		for j in 2:
			var a := first + i * 3 + j
			_idx.append_array([a, a + 1, a + 3, a + 1, a + 4, a + 3])

func _leg(side: float) -> void:
	var red := Color(0.42, 0.2, 0.18)
	var tuck := Vector3(side * 0.012, -0.035, -0.04)
	var foot := Vector3(side * 0.018, 0.0, 0.012)
	for toe: Vector3 in [Vector3(0, 0.002, 0.03), Vector3(side * 0.018, 0.002, 0.022), Vector3(-side * 0.012, 0.002, 0.024), Vector3(0, 0.002, -0.016)]:
		var a := _add(tuck, foot + Vector3(-0.003, 0.003, 0), red)
		_add(tuck, foot + Vector3(0.003, 0.003, 0), red)
		_add(tuck + Vector3(0, 0, -0.03), foot + toe, red)
		_idx.append_array([a, a + 1, a + 2])
	var h := _add(tuck, foot + Vector3(-0.0035, 0, 0), red)
	_add(tuck, foot + Vector3(0.0035, 0, 0), red)
	_add(tuck + Vector3(0, 0.01, 0), Vector3(side * 0.018, 0.075, 0.0), red)
	_idx.append_array([h, h + 1, h + 2])

func _normals(v: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(v.size())
	for i in range(0, _idx.size(), 3):
		var n := (v[_idx[i + 2]] - v[_idx[i]]).cross(v[_idx[i + 1]] - v[_idx[i]])
		for q in 3:
			out[_idx[i + q]] += n
	for i in out.size():
		out[i] = out[i].normalized() if out[i].length_squared() > 1e-18 else Vector3.UP
	return out

func _floats(v: PackedVector3Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for q in v:
		out.append_array([q.x, q.y, q.z])
	return out
