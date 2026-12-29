class_name Backstage
extends TextureRect
## A 3D set behind a full-screen menu (scripts/menu3d), in a world of its own, at the window's real size and drawn only
## while it is on screen. A new one loads in threads and fades in once it is lit.

var stage: MenuStage
var resting := false: # holds its last picture: nothing in it moves or is drawn
	set(v):
		resting = v
		_fit()
var _vp := SubViewport.new()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	modulate.a = 0.0

func _ready() -> void:
	_vp.own_world_3d = true
	_vp.use_debanding = true
	add_child(_vp)
	texture = _vp.get_texture()
	UI.full(self)
	resized.connect(_fit)
	visibility_changed.connect(_fit)
	_fit()

func _fit() -> void:
	_vp.size = Vector2i((size * UI.scale).max(Vector2(16, 16)))
	var on := is_visible_in_tree() and stage != null and not (resting and stage.is_loaded())
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_vp.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED

## Puts a set there; null takes it away.
func put(s: MenuStage) -> void:
	if stage != null:
		stage.queue_free()
	stage = s
	Motion.stop(self, "modulate:a")
	modulate.a = 0.0
	_fit()
	if s == null:
		return
	var main := get_tree().root # as smooth and as sharp as the game itself
	_vp.msaa_3d = main.msaa_3d
	_vp.screen_space_aa = main.screen_space_aa
	_vp.scaling_3d_mode = main.scaling_3d_mode
	_vp.scaling_3d_scale = main.scaling_3d_scale
	_vp.positional_shadow_atlas_size = 2048 if GameConfig.graphics_quality == "low" else 4096
	s.still = Motion.still()
	_vp.add_child(s)
	await s.ready_to_show
	if stage == s:
		Motion.to(self, "modulate:a", 1.0, 0.5)
		_fit()

## A place of the set, in this control's own units.
func spot(world: Vector3) -> Vector2:
	return stage.camera.unproject_position(world) / UI.scale
