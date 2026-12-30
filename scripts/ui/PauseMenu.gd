class_name PauseMenu
extends Control
## The game stands behind it out of focus: a short list like the main menu's, and where you are in the match. Settings
## open in place of both; Esc goes back one step.

signal resume
signal leave
signal change_sniper

const EDGE := 64.0

var _front := Control.new()
var _title := UI.label("Paused", "title")
var _update_note := UI.label("", "cap", UI.ACCENT)
var _slab := Slab.new()
var _items: Dictionary = {}
var _card := MatchCard.new()
var _settings := SettingsPanel.new()
var _hints: HBoxContainer
var _sure := "" # leaving and quitting ask once: the one that was pressed

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(UI.full(UI.backdrop()))
	add_child(_title)
	_title.position = Vector2(EDGE, 34)
	add_child(_update_note)
	_update_note.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_update_note.offset_left = -EDGE - 520
	_update_note.offset_right = -EDGE
	_update_note.offset_top = 48
	_update_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_update_note.visible = false
	add_child(_front)
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(_front)
	_front.add_child(_slab)
	var list := UI.vbox(2)
	_front.add_child(list)
	list.position = Vector2(EDGE, 190)
	for n: Array in [["resume", "Resume", func() -> void: resume.emit()], ["update", "Update & Restart", func() -> void: Boot.update_and_restart()], ["settings", "Settings", _open_settings], ["sniper", "Change Loadout", func() -> void: change_sniper.emit()], ["respawn", "Respawn", _respawn], ["leave", "Leave", _twice.bind("leave")], ["quit", "Quit", _twice.bind("quit")]]:
		var b := NavItem.new(n[1], n[0] != "quit")
		b.pressed.connect(n[2])
		b.focus_entered.connect(func() -> void: _slab.go(b))
		list.add_child(b)
		_items[n[0]] = b
	for id: String in ["leave", "quit"]:
		(_items[id] as NavItem).focus_exited.connect(_ask.bind(""))
	_front.add_child(_card)
	_card.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_card.offset_left = -EDGE - 800
	_card.offset_right = -EDGE
	_card.offset_top = 64
	_card.offset_bottom = -74
	add_child(_settings)
	UI.full(_settings)
	_settings.offset_left = EDGE
	_settings.offset_right = -EDGE
	_settings.offset_top = 170
	_settings.offset_bottom = -74
	_hints = UI.key_hints(["ESC", "Back"])
	add_child(_hints)
	_hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_hints.offset_left = EDGE
	_hints.offset_top = -50
	visible = false

func open() -> void:
	_ask("")
	var has_upd := Boot.update_required()
	(_items["update"] as NavItem).visible = has_upd
	_update_note.visible = has_upd
	if has_upd:
		_update_note.text = "UPDATE %s READY · RESTART AFTER MATCH" % Boot.latest_version
	(_items["sniper"] as NavItem).visible = UI.ffa_loadout() and MatchManager.phase in ["buy", "live"]
	(_items["respawn"] as NavItem).visible = UI.freeplay()
	Motion.enter(self, 0.0, Vector2.ZERO)
	_show_front("resume")

func _show_front(focus: String) -> void:
	_settings.visible = false
	_title.text = "PAUSED"
	Motion.enter(_title, 0.0, Vector2(-26, 0))
	Motion.enter(_front, 0.0, Vector2.ZERO)
	var i := 0
	for b: NavItem in _items.values():
		if b.visible:
			Motion.enter(b, 0.02 + 0.02 * i, Vector2(-34, 0))
			i += 1
	Motion.enter(_card, 0.05, Vector2(30, 0))
	_card.play_in()
	await get_tree().process_frame # the list has its places after a layout pass
	if is_visible_in_tree() and _front.visible:
		_slab.go(_items[focus], true)
		(_items[focus] as NavItem).grab_focus()
		_slab.land()

func _open_settings() -> void:
	Motion.leave(_front, Vector2(-46, 0))
	_title.text = "SETTINGS"
	Motion.enter(_title, 0.0, Vector2(-26, 0))
	Motion.enter(_settings, 0.04, Vector2(0, 16))
	_settings.play_in()
	_settings.first_focus().grab_focus.call_deferred()

## Esc in the settings goes back to the list; on the list the match hears it and goes on.
func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and _settings.visible and event.is_action_pressed("pause"):
		AudioManager.play_2d("ui_back", -10.0)
		_show_front("settings")
		get_viewport().set_input_as_handled()

func _respawn() -> void:
	MatchManager.freeplay_reset(MatchManager.local_id, "spawn")
	resume.emit()

func _twice(id: String) -> void:
	if _sure != id:
		_ask(id)
	elif id == "leave":
		leave.emit()
	else:
		get_tree().quit()

func _ask(id: String) -> void:
	_sure = id
	for k: String in ["leave", "quit"]:
		(_items[k] as NavItem).value = "PRESS AGAIN" if k == id else ""

# ------------------------------------------------------------------ where you are in the match
class MatchCard extends Control:
	var _t := 1.0:
		set(v):
			_t = v
			queue_redraw()
	var _acc := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var g := Glass.make(0, 0.78, 22.0)
		g.show_behind_parent = true
		add_child(g)
		UI.full(g)
	func _ready() -> void:
		UI.only_when_shown(self)
	func play_in() -> void:
		(get_child(0) as Glass).assemble()
		_t = 1.0
		if not Motion.still():
			_t = 0.0
			Motion.tween(self, "t").tween_property(self, "_t", 1.0, 0.4)
	## With other people in it the match goes on behind the menu.
	func _process(delta: float) -> void:
		_acc += delta
		if _acc > 0.2:
			_acc = 0.0
			queue_redraw()
	func _draw() -> void:
		if not MatchManager.combatants.has(MatchManager.local_id):
			return
		var me: Dictionary = MatchManager.combatants[MatchManager.local_id]
		var map := UIMap.of(MatchManager.map_id)
		var w := size.x
		UI.draw_text(self, "stencil", Vector2(26, 78), Motion.scramble(map.title.to_upper(), _t * 1.6), 72, UI.TEXT)
		var pos: Vector3 = me["pos"]
		var mode := UI.mode_name(MatchManager.mode).to_upper()
		UI.draw_text(self, "cond", Vector2(28, 108), mode, 17, UI.MUTED)
		UI.draw_text(self, "cond", Vector2(46 + UI.text_w("cond", mode, 17), 108), map.callout_at(pos).to_upper(), 17, UI.TEXT)
		if not UI.freeplay():
			UI.draw_num(self, "num", Vector2(0, 66), UI.clock(MatchManager.bomb_timer if MatchManager.phase == "bomb_planted" else MatchManager.phase_timer), 50, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 28)
		if MatchManager.mode == "snd":
			UI.draw_text(self, "cond", Vector2(0, 108), "ROUND %d" % MatchManager.round_number, 17, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, w - 28)
		draw_rect(Rect2(1, 130, w - 2, UI.hair), UI.LINE)
		# the plan, with you on it
		var col := 230.0
		var box := Rect2(26, 152, w - col - 60, size.y - 178)
		var ps := map.plan.get_size()
		var k := minf(box.size.x / ps.x, box.size.y / ps.y)
		var r := Rect2(box.get_center() - ps * k * 0.5, ps * k)
		var shown := clampf(_t * 1.4 - 0.2, 0.0, 1.0)
		draw_texture_rect_region(map.plan, Rect2(r.position, Vector2(r.size.x, r.size.y * shown)), Rect2(0, 0, ps.x, ps.y * shown), Color(1.0, 0.98, 0.93, 0.75))
		if shown < 1.0:
			draw_rect(Rect2(r.position.x, r.position.y + r.size.y * shown, r.size.x, 2), Color(UI.ACCENT, 0.9))
		if MatchManager.mode == "snd":
			for s: Dictionary in map.sites:
				var c := r.position + map.to_plan(s["center"]) * k
				draw_rect(Rect2(c - Vector2(14, 14), Vector2(28, 28)), Color(UI.INK, 0.85 * _t))
				UI.draw_ticks(self, Rect2(c - Vector2(14, 14), Vector2(28, 28)), Color(UI.TEXT, _t), 7.0, 1.5)
				UI.draw_text(self, "head", Vector2(c.x - 14, c.y + 9), str(s["id"]), 24, Color(UI.TEXT, _t), HORIZONTAL_ALIGNMENT_CENTER, 28)
		var at := r.position + map.to_plan(pos) * k
		var fwd := Vector2(-sin(float(me["yaw"])), -cos(float(me["yaw"])))
		var side := fwd.orthogonal()
		draw_circle(at, 17.0, Color(UI.ACCENT, 0.18 * _t))
		draw_colored_polygon(PackedVector2Array([at + fwd * 12.0, at - fwd * 8.0 + side * 8.0, at - fwd * 3.0, at - fwd * 8.0 - side * 8.0]), Color(UI.ACCENT, _t))
		# your numbers
		var x := w - col
		draw_rect(Rect2(x, 131, UI.hair, size.y - 160), UI.LINE)
		var rows: Array = []
		if MatchManager.mode == "snd":
			rows = [["STRIKERS", str(MatchManager.score_attack), UI.ATK], ["SENTINELS", str(MatchManager.score_defense), UI.DEF]]
		elif not UI.freeplay():
			var place := 1
			for row: Dictionary in MatchManager.get_ranked_scoreboard():
				if row["id"] == MatchManager.local_id:
					break
				place += 1
			rows = [["PLACE", str(place), UI.TEXT]]
		rows.append_array([["KILLS", str(int(me["kills"])), UI.TEXT], ["DEATHS", str(int(me["deaths"])), UI.TEXT]])
		var y := 131.0
		var step := minf((size.y - 160.0) / 4.0, 128.0)
		for i in rows.size():
			UI.draw_text(self, "cond", Vector2(x + 24, y + 32), rows[i][0], 15, rows[i][2] if i < 2 and MatchManager.mode == "snd" else UI.MUTED)
			UI.draw_num(self, "digit", Vector2(x + 22, y + 104), rows[i][1], 82, rows[i][2])
			y += step
			if i < rows.size() - 1:
				draw_rect(Rect2(x, y, col - 1, UI.hair), UI.LINE)
