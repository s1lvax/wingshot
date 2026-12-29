extends Node
## Pictures of the sets behind the menus and what each costs, in a viewport like the one the interface puts them in:
##   SCENE=res://scenes/menu/StageShots.tscn tools/mapshots.sh <dir> [--level high] [--only home,bay]

var _dir := ""
var _only := ""
var _vp: SubViewport

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var level := "high"
	for i in args.size() - 1:
		match args[i]:
			"--map-shots": _dir = args[i + 1]
			"--level": level = args[i + 1]
			"--only": _only = args[i + 1]
	GameConfig.graphics_quality = level
	DirAccess.make_dir_recursive_absolute(_dir)
	_vp = SubViewport.new()
	_vp.size = Vector2i(1280, 720)
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.positional_shadow_atlas_size = 2048 if level == "low" else 4096
	_vp.msaa_3d = Viewport.MSAA_DISABLED if level == "low" else Viewport.MSAA_2X
	_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if level == "low" else Viewport.SCREEN_SPACE_AA_SMAA
	add_child(_vp)
	if _wants(["home", "bay", "shrike", "operator"]):
		var st := PostStage.new()
		st.still = true
		_vp.add_child(st)
		st.show_home("veto", "attack")
		await st.ready_to_show
		await _take("home", st)
		if _wants(["bay"]):
			st.show_weapon("harrier", "carbon")
			await _take("bay", st)
		if _wants(["shrike"]):
			st.show_weapon("shrike", "gilt")
			await _take("shrike", st)
		if _wants(["operator"]):
			st.show_operator("radar", "defense")
			await _take("operator", st)
		st.free()
	for won: bool in [true, false]:
		var pages := ["lineup", "lineup0"] if won else ["defeat"]
		if not _wants(pages):
			continue
		var st := LineupStage.new()
		st.still = true
		_vp.add_child(st)
		var list := []
		for s: Array in [["veto", "peregrine"], ["diesel", "harrier"], ["vertigo", "merlin"], ["nitro", "kestrel"], ["veto", "shrike"]]:
			list.append({"name": s[0], "skin": s[0], "side": "attack", "weapon_id": s[1], "finish": "carbon", "kills": 3})
		st.show_players(list, won)
		await st.ready_to_show
		await _take(pages[0], st)
		if won and _wants(["lineup0"]):      # a second and a half into the move
			st.still = false
			st.play_in()
			await _take("lineup0", st)
		st.free()
	get_tree().quit()

func _wants(names: Array) -> bool:
	return _only == "" or names.any(func(n: String) -> bool: return n in _only.split(","))

func _take(name_: String, st: MenuStage) -> void:
	if not _wants([name_]):
		return
	var t0 := Time.get_ticks_msec()
	while not st._complete() and Time.get_ticks_msec() - t0 < 15000:
		await get_tree().process_frame
	print("%s: there after %d ms%s" % [name_, Time.get_ticks_msec() - t0, "" if st._complete() else ", NOT complete"])
	await get_tree().create_timer(1.5).timeout      # air and shadows settle
	var rid := _vp.get_viewport_rid()
	var c := func(kind: int, what: int) -> int: return RenderingServer.viewport_get_render_info(rid, kind, what)
	print("%s: %d triangles in view, %d in shadows; %d draws in view, %d in shadows" % [name_,
		c.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		c.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		c.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		c.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)])
	_vp.get_texture().get_image().save_png("%s/%s.png" % [_dir, name_])
