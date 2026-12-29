class_name Slab
extends Control
## The amber slab with three claw cuts (assets/ui/slab.gdshader). There is one under the thing in focus, and it
## travels there; a primary button carries its own.

const GROW := 26.0 # as in the shader

var flash := 0.0:
	set(v):
		flash = v
		set_instance_shader_parameter(&"flash", v)

func _init(claws: float = 1.0) -> void:
	material = UI.surface("slab")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_instance_shader_parameter(&"claws", claws)
	set_instance_shader_parameter(&"tint", UI.raw(UI.ACCENT))

func _draw() -> void:
	draw_rect(Rect2(Vector2(-GROW, -GROW), size + Vector2(GROW, GROW) * 2.0), Color.WHITE)

## Slides under another control, wherever that is on the screen.
func go(target: Control, at_once: bool = false) -> void:
	var r: Rect2 = get_parent_control().get_global_transform().affine_inverse() * target.get_global_rect()
	if at_once or Motion.still():
		position = r.position
		size = r.size
		return
	Motion.to(self, "position", r.position, 0.13)
	Motion.to(self, "size", r.size, 0.13)
	land()

func land() -> void:
	if Motion.still():
		return
	flash = 1.0
	Motion.tween(self, "flash").tween_property(self, "flash", 0.0, 0.32)
