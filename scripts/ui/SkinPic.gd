class_name SkinPic
extends Control
## A weapon from the side in any of its skins. The three mastery finishes have pictures of their own; a pack skin is the
## carbon picture under skin.gdshader. With `close` it is a piece of the weapon that fills the box: a sample.

const PATTERNS := ["hazard", "ivory", "cobalt", "", "obsidian", "crimson", "", "solar", "",
	"void", "", "reactive", "damascus", "prismatic"] # the last four active entries are Mythic; empty slots keep shader IDs fixed
static var _paint: ShaderMaterial

var weapon := "":
	set(v):
		weapon = v
		_dress()
var skin := "carbon":
	set(v):
		skin = v
		_dress()
var lit := 1.0:
	set(v):
		if v != lit:
			lit = v
			queue_redraw()
var close := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _dress() -> void:
	queue_redraw()
	if skin in WeaponDB.FINISHES or not UIData.skins().has(skin):
		material = null
		return
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = load("res://scripts/ui/skin.gdshader")
		GameConfig.settings_changed.connect(_hold_still)
		_hold_still()
	material = _paint
	var s: Dictionary = UIData.skins()[skin]
	if not MatchManager.dedicated:
		set_instance_shader_parameter(&"base", UI.raw(s["base_color"]))
		set_instance_shader_parameter(&"accent", UI.raw(s["accent_color"]))
		set_instance_shader_parameter(&"pattern", float(PATTERNS.find(skin) + 1))

static func _hold_still() -> void:
	_paint.set_shader_parameter(&"motion_scale", 1.0)

func _draw() -> void:
	var pic := UIData.pic(weapon, skin)
	var col := Color(lit, lit, lit)
	if pic == null:
		if weapon == "butterfly":
			Glyphs.draw(self, "butterfly", size * 0.5, minf(size.y * 0.6, size.x * 0.13), Color(UI.TEXT * minf(lit, 1.0), 0.8))
	elif close:
		var ps := pic.get_size()
		var tall := ps.y * 0.62 # the part over the grip, where there is the most metal
		var wide := tall * size.x / size.y
		draw_texture_rect_region(pic, Rect2(Vector2.ZERO, size), Rect2(ps.x * 0.40 - wide * 0.5, ps.y * 0.10, wide, tall), col)
	else:
		PageLoadout.draw_fit(self, pic, Rect2(Vector2.ZERO, size), col)
