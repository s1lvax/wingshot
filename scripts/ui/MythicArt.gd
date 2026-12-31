class_name MythicArt
extends Control
## A trail, a kill effect or a banner as a picture, or the edge of a Mythic card: assets/ui/mythic.gdshader on one quad.
## It moves by itself, unless the player wants less of that.

const KINDS := {"trail": 1, "kill": 2, "banner": 3, "edge": 4}
const GROW := 30.0 # what an edge reaches beyond the card it is laid over, as in the shader

var kind := ""
var id := ""
var at := 0.5: # where along it a banner has its emblem, 0 to 1
	set(v):
		at = v
		_tell()
var zoom := 1.0: # how large what is in it is drawn
	set(v):
		zoom = v
		_tell()
var lit := 1.0:
	set(v):
		if v != lit:
			lit = v
			queue_redraw()

func _init(p_kind: String = "", p_id: String = "") -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	material = UI.surface("mythic")
	show_art(p_kind, p_id)

func show_art(p_kind: String, p_id: String = "") -> void:
	kind = p_kind
	id = p_id
	visible = kind == "edge" or (KINDS.has(kind) and not MythicCatalog.about(kind, id).is_empty())
	_tell()

func _tell() -> void:
	if not visible or MatchManager.dedicated:
		return
	var it := MythicCatalog.about(kind, id)
	set_instance_shader_parameter(&"what", Vector4(KINDS[kind], it.get("style", 1), at, zoom))
	set_instance_shader_parameter(&"ink", UI.raw(it.get("color", UI.TEXT)))
	set_instance_shader_parameter(&"hot", UI.raw(it.get("hot", UI.TEXT)))

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(lit, lit, lit))
