class_name Glass
extends PanelContainer
## A sheet of dark glass (assets/ui/glass.gdshader). Holds content with a margin, or lies behind a Tile.

const GROW := 26.0 # as in the shader

var build := 1.0:
	set(v):
		build = v
		set_instance_shader_parameter(&"build", v)
var idle_opacity := 1.0:
	set(v):
		idle_opacity = v
		self_modulate.a = lerpf(v, 1.0, glow)
var glow := 0.0:
	set(v):
		glow = v
		self_modulate.a = lerpf(idle_opacity, 1.0, v)
		set_instance_shader_parameter(&"glow", v)
var accent := UI.ACCENT:
	set(v):
		accent = v
		set_instance_shader_parameter(&"accent", UI.raw(v))

static func make(pad: int = 18, body: float = 0.8, cut: float = 16.0) -> Glass:
	var g := Glass.new()
	var box := StyleBoxEmpty.new()
	box.set_content_margin_all(pad)
	g.add_theme_stylebox_override("panel", box)
	g.set_instance_shader_parameter(&"body", body)
	g.set_instance_shader_parameter(&"cut", cut)
	return g

func _init() -> void:
	material = UI.surface("glass")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_instance_shader_parameter(&"seed", randf())
	set_instance_shader_parameter(&"accent", UI.raw(accent))

func _draw() -> void:
	draw_rect(Rect2(Vector2(-GROW, -GROW), size + Vector2(GROW, GROW) * 2.0), Color.WHITE)

func assemble(delay: float = 0.0) -> void:
	if Motion.still():
		build = 1.0
		return
	build = 0.0
	Motion.tween(self, "build").tween_property(self, "build", 1.0, 0.25).set_delay(delay)
