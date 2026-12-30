class_name Glass
extends PanelContainer
## Flat inset panels and tile backgrounds. Content margins remain independent of the paint.

var build := 1.0:
	set(v):
		build = v
		queue_redraw()
var idle_opacity := 1.0:
	set(v):
		idle_opacity = v
		queue_redraw()
var glow := 0.0:
	set(v):
		glow = v
		queue_redraw()
var accent := UI.ACCENT
var opacity := 0.8

static func make(pad: int = 18, body: float = 0.8, _cut: float = 16.0) -> Glass:
	var g := Glass.new()
	var box := StyleBoxEmpty.new()
	box.set_content_margin_all(pad)
	g.add_theme_stylebox_override("panel", box)
	g.opacity = body
	return g

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	var a := lerpf(idle_opacity, 1.0, glow)
	draw_rect(box, Color(Color("#11191f").lerp(accent, glow * 0.09), opacity * a * build))
	UI.outline(self, box, Color(UI.LINE.lerp(accent, glow), lerpf(0.17, 0.94, glow) * a), UI.hair if glow < 0.9 else 2.0)

func assemble(delay: float = 0.0) -> void:
	if Motion.still():
		build = 1.0
		return
	build = 0.0
	Motion.tween(self, "build").tween_property(self, "build", 1.0, 0.25).set_delay(delay)
