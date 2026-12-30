class_name UIShots
extends Node
## Tools that need the running game: godot --path . -- --ui-shots <dir> --ui-only <step>
##   cost, buykeys, asleep   checks that run headless and print COST lines
##   pics, faces             a picture of every map, and of every operator's face, for the cards of the menu
##   tour...                 a picture of every screen (UITour, which builds on the helpers here)

var ui: GameUI
var out_dir := ""
var only := ""
var _main: Node
var _n := 0

func _ready() -> void:
	_main = ui.get_parent()
	ui.menu.account.required = false # nobody is there to sign in
	ui.menu.account.close()
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func _snap(shot: String) -> void:
	await RenderingServer.frame_post_draw
	_n += 1
	get_viewport().get_texture().get_image().save_png("%s/%02d_%s.png" % [out_dir, _n, shot])

func _player() -> Node3D:
	return _main.get("player")

func _me() -> Dictionary:
	return MatchManager.combatants[MatchManager.local_id]

## Other players of a side ("mine" / "theirs" in Search and Destroy, anyone in free for all).
func _bots(side: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in MatchManager.combatants:
		if id == MatchManager.local_id:
			continue
		var same: bool = MatchManager.combatants[id]["team"] == _me()["team"] and MatchManager.mode == "snd"
		if side == "any" or (side == "mine") == same:
			out.append(id)
	return out

func _look(pos: Vector3, yaw: float, pitch: float = 0.0) -> void:
	MatchManager.place(MatchManager.local_id, pos)
	var p := _player()
	p.set("yaw", yaw)
	p.set("pitch", pitch)
	_me()["yaw"] = yaw
	_me()["pitch"] = pitch

func _kill(killer: String, victim: String, weapon: String, zone: String = "body", tags: Array = []) -> void:
	var style := {}
	for t: String in tags:
		style[t.to_lower()] = true
	style["headshot"] = zone == "head"
	MatchManager.call("_apply_damage", killer, victim, 500, weapon, style, MatchManager.get_view_pos(killer), zone)

func _run() -> void:
	await _wait(1.6)
	match only:
		"pics": await _map_pics()
		"faces": await _faces()
		"cost": await _cost()
		"buykeys": await _buykeys()
		"asleep": await _asleep()
		_: push_error("no such step: " + only)
	get_tree().quit(0)

class Restorer extends Node:
	var nodes: Array = []
	func _process(_delta: float) -> void:
		for n: Node in nodes:
			n.set_process(not (n is CanvasItem) or n.is_visible_in_tree())
		nodes.clear()

## What the interface's scripts cost a frame, in a ten-player bot match with a bot on the player's keys. Runs headless:
##   godot --headless --audio-driver Dummy --path . -- --ui-shots x --ui-only cost
## Every _process of the interface is called from here with a clock round it, the HUD state handler too, and
## UI.ink_begin/ink_end time each part's _draw.
func _cost() -> void:
	seed(7)
	Engine.max_fps = 120
	_main.call("_on_deploy", "snd", "ribeira")
	_main.call("_start_autoplay")
	for part: String in ["top", "radar", "feed", "vitals", "weapon", "thruster", "center", "markers"]:
		(ui.hud.get(part) as Node).name = part
	UI.draw_cost.clear()
	await _wait(1.0)
	MatchManager.phase_timer = 0.05
	await _wait(1.0)
	var player := _player()
	var spent := {} # name -> microseconds this frame
	if player.is_connected("hud_updated", ui.update_player_hud):
		player.disconnect("hud_updated", ui.update_player_hud)
	player.connect("hud_updated", func(s: Dictionary) -> void:
		var t := Time.get_ticks_usec()
		ui.update_player_hud(s)
		spent["state: update_player_hud"] = int(spent.get("state: update_player_hud", 0)) + Time.get_ticks_usec() - t)
	for c: Dictionary in MatchManager.get_signal_connection_list("state_changed"):
		var to: Callable = c["callable"]
		if to.get_object() is Node and ui.is_ancestor_of(to.get_object()):
			MatchManager.disconnect("state_changed", to)
			MatchManager.connect("state_changed", func() -> void:
				var t := Time.get_ticks_usec()
				to.call()
				var k := "state: state_changed " + str(to.get_object().get_script().get_global_name())
				spent[k] = int(spent.get(k, 0)) + Time.get_ticks_usec() - t)
	var nodes: Array = ui.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n != self and n.has_method("_process"))
	var back := Restorer.new() # gives the nodes their _process back once the engine has gone past them
	back.process_priority = 1000
	add_child(back)
	var sum := {}
	var totals: Array[float] = []
	var kinds := {}
	UI.draw_timed = true
	UI.draw_cost.clear()
	var frames := 0
	var secs := 25.0
	var t_end := Time.get_ticks_msec() + int(secs * 1000.0)
	var last := Time.get_ticks_usec()
	while Time.get_ticks_msec() < t_end and MatchManager.phase != "match_end":
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var delta := (now - last) / 1000000.0
		last = now
		# what was drawn and handled since the last pass belongs to that frame
		var total := 0.0
		for part: String in UI.draw_cost:
			spent["draw: " + part] = UI.draw_cost[part]
		UI.draw_cost.clear()
		for n: Node in nodes:
			if not is_instance_valid(n) or not n.is_processing():
				continue
			var t := Time.get_ticks_usec()
			n.call("_process", delta)
			var name_of := "process: " + (str(n.get_script().get_global_name()) if n.get_script().get_global_name() != &"" else str(n.name))
			spent[name_of] = int(spent.get(name_of, 0)) + Time.get_ticks_usec() - t
			if n.is_processing():
				n.set_process(false)
				back.nodes.append(n)
		for k: String in spent:
			sum[k] = float(sum.get(k, 0.0)) + float(spent[k])
			kinds[k] = int(kinds.get(k, 0)) + 1
			total += float(spent[k])
		spent.clear()
		totals.append(total)
		frames += 1
	UI.draw_timed = false
	totals.sort()
	var keys: Array = sum.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return sum[a] > sum[b])
	print("COST frames=%d players=%d phase=%s round=%d" % [frames, MatchManager.combatants.size(), MatchManager.phase, MatchManager.round_number])
	var mean := 0.0
	for v: float in totals:
		mean += v
	print("COST total ms a frame: mean %.3f, median %.3f, 95%% %.3f, 99%% %.3f" % [mean / frames / 1000.0, totals[frames / 2] / 1000.0, totals[int(frames * 0.95)] / 1000.0, totals[int(frames * 0.99)] / 1000.0])
	for k: String in keys:
		print("COST %-34s %7.1f us a frame, runs in %d%% of frames, %.1f us a run" % [k, sum[k] / frames, 100 * int(kinds[k]) / frames, sum[k] / float(kinds[k])])

## The number keys while the buy menu is open: 1 to 4 buy rifles, 6 to 8 do nothing, none of them readies a throwable.
func _buykeys() -> void:
	_main.call("_on_deploy", "snd", "ribeira")
	await _wait(1.0)
	_main.call("_set_buy_open", true)
	await _wait(0.3)
	var player := _player()
	for n in [4, 6, 7, 8, 5]:
		var me := _me()
		me["money"] = 9000
		var had := [me["weapon"], me["mollies"], me["flashes"], me["smokes"]]
		var ev := InputEventKey.new()
		ev.keycode = KEY_0 + n
		ev.physical_keycode = KEY_0 + n
		ev.pressed = true
		Input.parse_input_event(ev)
		await _wait(0.4)
		var has := [me["weapon"], me["mollies"], me["flashes"], me["smokes"]]
		var good: bool = has == (["peregrine", had[1], had[2], had[3]] if n == 4 else had) and player.get("_throw") == "" and me.get("nade", "") == "" and player.get("input_locked")
		print("COST %s  key %d  before %s  after %s  in hand '%s'  keys to the player %s" % ["ok  " if good else "FAIL", n, had, has, me.get("nade", ""), "off" if player.get("input_locked") else "ON"])
		ev = ev.duplicate()
		ev.pressed = false
		Input.parse_input_event(ev)
	var tile: Button = ui.buy.cards["smoke"]
	var before: int = _me()["smokes"]
	tile.pressed.emit()
	await _wait(0.4)
	print("COST %s  click on smoke  %d -> %d" % ["ok  " if _me()["smokes"] == before + 1 else "FAIL", before, _me()["smokes"]])

## The class of a node; a class inside another script is found in the one that made it.
func _class_of(n: Node) -> String:
	var own: Script = n.get_script()
	var at := n
	while own.get_global_name() == &"" and at != null:
		if at.get_script() != null:
			for k: String in at.get_script().get_script_constant_map():
				if is_same(at.get_script().get_script_constant_map()[k], own):
					return k
		at = at.get_parent()
	return str(own.get_global_name()) if own.get_global_name() != &"" else str(n.name)

## Which parts of the interface still work behind each full-screen panel. Runs headless, like the cost step.
func _asleep() -> void:
	var say := func(where: String, awake: Array) -> void:
		var stages: Array = [ui.menu.loadout.stage._vp, ui.menu.view._vp, ui.scoreboard._podium.view._vp]
		var now: Array = ui.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n != self and n.is_processing() and n.can_process() and n.has_method("_process")).map(_class_of)
		now.append_array(stages.filter(func(s: SubViewport) -> bool: return s.render_target_update_mode != SubViewport.UPDATE_DISABLED).map(func(_s: SubViewport) -> String: return "3D stage drawn"))
		now.append_array(["3D world off"] if get_viewport().disable_3d else [])
		now.sort()
		awake.sort()
		print("COST %s  %-18s %s" % ["ok  " if now == awake else "FAIL", where, now])
	while ui.menu.view.stage != null and not ui.menu.view.stage.is_loaded():
		await get_tree().process_frame
	await _wait(0.5)
	say.call("menu, home", ["Avatar", "Foot", "MainMenu", "OperatorTag", "PostStage", "3D stage drawn", "3D world off"])
	ui.menu.open_view("operators")
	await _wait(0.8)
	say.call("menu, operators", ["Avatar", "Foot", "MainMenu", "PageOperators", "PostStage", "Voice", "3D stage drawn", "3D world off"])
	for id: String in ["play", "loadout", "career", "multiplayer", "settings", "credits"]:
		ui.menu.open_view(id)
		await _wait(1.0)
		say.call("menu, " + id, ["Foot", "MainMenu", "3D world off"] + {"play": ["MapView"], "loadout": ["Notes", "PageLoadout", "Stage3D", "3D stage drawn"], "multiplayer": ["Sweep"]}.get(id, []))
	ui.menu.open_home()
	ui._begin_deploy("snd", "ribeira")
	await _wait(0.45)
	say.call("loading", ["LoadingScreen", "3D world off"])
	while ui.loading.visible:
		await get_tree().process_frame
	say.call("in play", ["Hud"])
	MatchManager.phase = "match_end"
	ui._on_match_ended("attack", [])
	while not ui.scoreboard._podium.view.stage.is_loaded():
		await get_tree().process_frame
	await _wait(1.2)
	say.call("match end", ["Avatar", "Avatar", "Avatar", "Avatar", "Avatar", "LineupStage", "Scoreboard", "Tags", "3D stage drawn", "3D world off"])
	MatchManager.phase = "live"
	ui.show_hud()
	say.call("next match", ["Hud"])
	ui.quit_to_menu_requested.emit()
	while ui.menu.view.stage != null and not ui.menu.view.stage.is_loaded():
		await get_tree().process_frame
	await _wait(0.3)
	say.call("back in the menu", ["Avatar", "Foot", "MainMenu", "OperatorTag", "PostStage", "3D stage drawn", "3D world off"])

## Draw calls of everything flat on the screen, averaged over 20 frames.
func _canvas_calls() -> int:
	var sum := 0
	for i in 20:
		await RenderingServer.frame_post_draw
		sum += RenderingServer.viewport_get_render_info(get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	return int(round(sum / 20.0))

## Every operator's face in the command post, square, for assets/icons/op-<id>.jpg.
func _faces() -> void:
	var post := ui.menu._post()
	while not post.is_loaded():
		await get_tree().process_frame
	var lens := CameraAttributesPractical.new()
	lens.dof_blur_far_enabled = true
	lens.dof_blur_far_distance = 1.5
	lens.dof_blur_far_transition = 0.8
	for side: String in UI.OPERATORS:
		for id: String in UI.OPERATORS[side]:
			post.set_process(true)
			post.show_operator(id, side)
			await _wait(2.4)
			post.set_process(false) # it would bring its own shot back
			post._sign.visible = false
			var head := post.head()
			post.camera.attributes = lens
			post.camera.fov = 26.0
			post.camera.look_at_from_position(head + Vector3(-0.34, 0.03, 1.15), head + Vector3(0, 0.0, 0))
			await _wait(0.3)
			await RenderingServer.frame_post_draw
			var img := ui.menu.view._vp.get_texture().get_image()
			var w := img.get_height()
			img = img.get_region(Rect2i((img.get_width() - w) / 2, 0, w, w))
			img.resize(512, 512, Image.INTERPOLATE_LANCZOS)
			img.save_png("%s/op-%s.png" % [out_dir, id])
	print("UI_SHOTS_DONE:", out_dir)

## Where each map's picture is taken from: [eye, what it looks at, field of view]. They go to the output folder; the ones to keep are
## graded by hand and put into assets/ui/maps.
const PIC_FROM := {
	"aftermath": [Vector3(6.88, 2.4, 9.33), Vector3(-2.17, 2.7, -0.6), 66.0],
	"ribeira": [Vector3(-37.4, 2.6, 40.0), Vector3(-37.0, 3.0, -4.0), 62.0],
	"freight": [Vector3(-9.3, 7.15, 1.05), Vector3(20, 3.6, -20), 56.0],
	"sandgate": [Vector3(-12.2, 1.55, -23.4), Vector3(2.2, 9.4, -66), 54.0],
}
func _map_pics() -> void:
	ui.root.visible = false
	var mb: Node = _main.get("map_builder")
	var eye := Camera3D.new()
	eye.far = 420.0
	add_child(eye)
	eye.current = true
	for m: Dictionary in UI.MAPS:
		if mb.get("map_id") != m["id"]:
			mb.call("build_map", m["id"])
		eye.look_at_from_position(PIC_FROM[m["id"]][0], PIC_FROM[m["id"]][1])
		eye.fov = PIC_FROM[m["id"]][2]
		await _wait(1.0)
		await _snap(m["id"])
	print("UI_SHOTS_DONE:", out_dir)

