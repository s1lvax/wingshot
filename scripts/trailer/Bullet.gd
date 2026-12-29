extends Node3D
## One rifle bullet, close: copper with the marks of the barrel on it, the shock wave on its nose, the air it leaves
## behind. Points along -Z. The shot moves it; turn() spins it.

const COPPER := "
shader_type spatial;
varying vec3 o;
void vertex() { o = VERTEX; }
void fragment() {
	float g = fract(atan(o.y, o.x) / TAU * 6.0 + o.z * 14.0);
	float cut = (smoothstep(0.30, 0.34, g) - smoothstep(0.60, 0.64, g)) * smoothstep(-0.004, -0.002, o.z) * (1.0 - smoothstep(0.026, 0.028, o.z));
	float ring = smoothstep(0.0006, 0.0, abs(o.z - 0.017));
	ALBEDO = mix(vec3(0.80, 0.42, 0.22), vec3(0.36, 0.17, 0.08), max(cut * 0.8, ring));
	METALLIC = 1.0;
	ROUGHNESS = mix(0.24, 0.42, cut);
}
"
const AIR := "
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float bend = 0.03;
varying float along;
void vertex() { along = UV.y; }
void fragment() {
	// what is behind is pushed aside, most where the shell of air is seen edge on
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float a = edge * (1.0 - along) * smoothstep(0.0, 0.06, along);
	vec3 c = texture(screen, SCREEN_UV + NORMAL.xy * bend * a).rgb;
	ALBEDO = c * (1.0 + 0.45 * a);
	ALPHA = clamp(a * 6.0, 0.0, 1.0);
}
"
const WAKE := "
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D noise : repeat_enable;
uniform float run;
void fragment() {
	float core = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float n = texture(noise, vec2(UV.x * 1.0 + UV.y * 1.5, UV.y * 5.0 - run)).r * 0.7 + texture(noise, vec2(UV.x * 2.0 - UV.y * 2.5, UV.y * 13.0 - run * 1.7)).r * 0.5;
	ALBEDO = vec3(1.0, 0.95, 0.86);
	ALPHA = core * smoothstep(0.42, 0.95, n) * (1.0 - UV.y) * smoothstep(0.0, 0.03, UV.y) * 0.55;
}
"

var _round: MeshInstance3D
var _wake: ShaderMaterial

func _init() -> void:
	# half the outline, nose first: [distance from the nose, radius] in metres
	_round = _lathe([[0.0, 0.0002], [0.002, 0.0008], [0.006, 0.0018], [0.011, 0.0028], [0.016, 0.0036], [0.021, 0.0041], [0.025, 0.0043], [0.042, 0.0043], [0.0425, 0.0041],
		[0.0465, 0.0036], [0.0475, 0.0033], [0.0476, 0.0]], 40, -0.024)
	_round.material_override = _mat(COPPER)
	add_child(_round)
	var shell := _lathe([[0.0, 0.0004], [0.01, 0.006], [0.04, 0.02], [0.1, 0.046], [0.22, 0.094], [0.4, 0.16]], 48, -0.027)
	shell.material_override = _mat(AIR)
	add_child(shell)
	var tail := _lathe([[0.0, 0.0036], [0.05, 0.0052], [0.2, 0.0085], [0.6, 0.014], [1.4, 0.022], [2.6, 0.03]], 20, 0.022)
	_wake = _mat(WAKE)
	var noise := NoiseTexture2D.new()
	noise.width = 256
	noise.height = 256
	noise.seamless = true
	var f := FastNoiseLite.new()
	f.frequency = 0.02
	noise.noise = f
	_wake.set_shader_parameter(&"noise", noise)
	tail.material_override = _wake
	add_child(tail)

## Where it is in its spin (in turns) and how far it has gone (metres): the wake slides past with the distance.
func turn(turns: float, gone: float) -> void:
	_round.rotation.z = turns * TAU
	_wake.set_shader_parameter(&"run", gone * 1.9)

func _mat(code: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = code
	var m := ShaderMaterial.new()
	m.shader = s
	return m

func _lathe(outline: Array, sides: int, from: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var n := outline.size()
	var far: float = outline[n - 1][0]
	for r in n:
		for j in sides + 1:
			var a := TAU * j / sides
			st.set_uv(Vector2(float(j) / sides, outline[r][0] / far))
			st.add_vertex(Vector3(cos(a) * outline[r][1], sin(a) * outline[r][1], from + float(outline[r][0])))
	for r in n - 1:
		for j in sides:
			var a := r * (sides + 1) + j
			for i: int in [a, a + sides + 1, a + 1, a + 1, a + sides + 1, a + sides + 2]:
				st.add_index(i)
	st.generate_normals()
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m
