class_name ChatBox
extends Control
## All and Team text chat for both Lobby and Match. Auto-fades in matches when idle.

signal typing_changed(on: bool)

const FADE_SEC := 7.0
const MAX_SHOWN := 6

var compact := false
var typing := false
var scope := "all"

var _input_row := UI.hbox(8)
var _badge := UI.label("ALL", "cap", UI.MUTED)
var _edit := LineEdit.new()
var _lines: Array[Dictionary] = []
var _last_at := 0.0
var _now := 0.0
var _back := ColorRect.new()

func _init(p_compact: bool = false) -> void:
	compact = p_compact
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	_back.color = Color(0.018, 0.021, 0.026, 0.72)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.show_behind_parent = true # (the lines are painted by this control itself: over it, not under)
	add_child(_back)
	UI.full(_back)
	_back.visible = compact

	add_child(_input_row)
	_input_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_input_row.offset_left = 10
	_input_row.offset_right = -10
	_input_row.offset_top = -34
	_input_row.offset_bottom = -6
	_badge.custom_minimum_size.x = 46
	_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_input_row.add_child(_badge)
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.max_length = 140
	_edit.placeholder_text = "Enter message (Tab: team/all)"
	UI.dress_field(_edit, 15, 8)
	_edit.text_submitted.connect(_submit)
	_edit.gui_input.connect(_on_edit_input)
	_edit.focus_entered.connect(func() -> void:
		if not typing:
			_set_typing(true))
	_edit.focus_exited.connect(func() -> void:
		if typing:
			_set_typing(false))
	_input_row.add_child(_edit)
	_input_row.visible = compact
	_sync_badge()

	for m: Dictionary in MatchManager.chat_log:
		_lines.append(m)
	while _lines.size() > MAX_SHOWN:
		_lines.pop_front()
	MatchManager.chat_received.connect(_on_chat)
	UI.only_when_shown(self)

func _team_allowed() -> bool:
	return (MatchManager.active and not MatchManager.is_ffa() and MatchManager.mode != "freeplay") \
		or (MatchManager.lobby_state.get("status", "idle") in ["waiting", "countdown"] and str(MatchManager.lobby_state.get("mode", "")) == "snd")

func _sync_badge() -> void:
	if not _team_allowed():
		scope = "all"
	var my_team := str(MatchManager.combatants.get(MatchManager.local_id, {}).get("team", "attack"))
	_badge.text = "TEAM" if scope == "team" else "ALL"
	_badge.add_theme_color_override("font_color", UI.team_color(my_team) if scope == "team" else UI.MUTED)

func open_chat(p_scope: String = "all") -> void:
	scope = "team" if (p_scope == "team" and _team_allowed()) else "all"
	_sync_badge()
	_last_at = _now
	_set_typing(true)
	_edit.clear()
	_edit.grab_focus.call_deferred()

func close_chat() -> void:
	_edit.clear()
	if _edit.has_focus():
		_edit.release_focus()
	_set_typing(false)

func _set_typing(on: bool) -> void:
	if typing == on:
		return
	typing = on
	_input_row.visible = compact or typing
	_back.visible = compact or typing
	typing_changed.emit(on)
	queue_redraw()

func _on_edit_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var kc: int = (event as InputEventKey).keycode
	if kc == KEY_ESCAPE:
		close_chat()
		get_viewport().set_input_as_handled()
	elif kc == KEY_TAB:
		if _team_allowed():
			scope = "all" if scope == "team" else "team"
			_sync_badge()
		get_viewport().set_input_as_handled()

func _submit(text: String) -> void:
	var clean := MatchManager.sanitize_chat(text)
	if clean != "":
		MatchManager.send_chat(scope, clean)
	close_chat()

func _on_chat(sender_id: String, sender_name: String, team: String, p_scope: String, text: String) -> void:
	_lines.append({"id": sender_id, "name": sender_name, "team": team, "scope": p_scope, "text": text})
	while _lines.size() > MAX_SHOWN:
		_lines.pop_front()
	_last_at = _now
	queue_redraw()

func _process(delta: float) -> void:
	_now += delta
	if not compact and not typing and not _lines.is_empty() and _now - _last_at > FADE_SEC and _now - _last_at < FADE_SEC + 1.1:
		queue_redraw()

## The words of a message in rows: the first goes on after the name, the others start under the name.
static func rows_of(text: String, size_px: int, first: float, rest: float) -> Array[String]:
	var out: Array[String] = [""]
	for word: String in text.split(" ", false):
		var room := first if out.size() == 1 else rest
		var longer := word if out[-1] == "" else out[-1] + " " + word
		if UI.text_w("body", longer, size_px) <= room:
			out[-1] = longer
			continue
		if out[-1] != "" or out.size() == 1:
			out.append("")
		while UI.text_w("body", word, size_px) > rest and word.length() > 1: # one endless word
			var n := word.length() - 1
			while n > 1 and UI.text_w("body", word.left(n), size_px) > rest:
				n -= 1
			out[-1] = word.left(n)
			out.append("")
			word = word.substr(n)
		out[-1] = word
	return out

func _draw() -> void:
	var alpha := 1.0 if (compact or typing) else clampf(1.0 - maxf(0.0, (_now - _last_at) - FADE_SEC), 0.0, 1.0)
	if alpha <= 0.01 or _lines.is_empty():
		return
	const STEP := 21.0
	const TEXT_PX := 15
	const LEFT := 10.0
	var most := maxi(1, int((size.y - 46.0) / STEP))
	var used := 0
	var shown: Array[Dictionary] = [] # newest first, as many as there is room for
	for i in range(_lines.size() - 1, -1, -1):
		var m: Dictionary = _lines[i]
		var tag := "[TEAM] " if str(m.get("scope", "all")) == "team" else "[ALL] "
		var who := str(m.get("name", "")) + ": "
		var tag_w := UI.text_w("cond", tag, 13)
		var x := LEFT + tag_w + UI.text_w("bold", who, TEXT_PX)
		var rows := rows_of(str(m.get("text", "")), TEXT_PX, size.x - x - LEFT, size.x - LEFT * 2.0 - tag_w)
		if used + rows.size() > most and used > 0:
			break
		shown.append({"m": m, "tag": tag, "who": who, "tag_w": tag_w, "x": x, "rows": rows})
		used += rows.size()
	if not compact and not typing:
		draw_rect(Rect2(0, size.y - 40.0 - used * STEP - 4.0, size.x, used * STEP + 12.0), Color(0.018, 0.021, 0.026, 0.62 * alpha))
	var y := size.y - 42.0
	for e: Dictionary in shown:
		var m: Dictionary = e["m"]
		var rows: Array[String] = e["rows"]
		var top := y - (rows.size() - 1) * STEP
		var tint: Color = UI.team_color(str(m.get("team", ""))) if str(m.get("scope", "all")) == "team" else UI.MUTED
		UI.draw_text_sh(self, "cond", Vector2(LEFT, top), e["tag"], 13, Color(tint, alpha))
		UI.draw_text_sh(self, "bold", Vector2(LEFT + float(e["tag_w"]), top), e["who"], TEXT_PX, Color(UI.TEXT if str(m.get("id", "")) != MatchManager.local_id else UI.ACCENT, alpha))
		for i in rows.size():
			UI.draw_text_sh(self, "body", Vector2(e["x"] if i == 0 else LEFT + float(e["tag_w"]), top + i * STEP), rows[i], TEXT_PX, Color(UI.TEXT, 0.94 * alpha))
		y = top - STEP
