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
	_edit.add_theme_font_override("font", UI.font("body"))
	_edit.add_theme_font_size_override("font_size", 14)
	_edit.add_theme_color_override("font_color", UI.TEXT)
	_edit.add_theme_color_override("font_placeholder_color", Color(UI.MUTED, 0.65))
	for st: String in ["normal", "focus", "read_only"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.07 if st == "focus" else 0.04)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		_edit.add_theme_stylebox_override(st, sb)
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
	if not compact and not typing and not _lines.is_empty():
		var age := _now - _last_at
		if age <= FADE_SEC + 1.0:
			queue_redraw()

func _draw() -> void:
	var alpha := 1.0 if (compact or typing) else clampf(1.0 - maxf(0.0, (_now - _last_at) - FADE_SEC), 0.0, 1.0)
	if alpha <= 0.01:
		return
	if not compact and not typing and not _lines.is_empty():
		draw_rect(Rect2(0, maxf(0.0, size.y - 40.0 - _lines.size() * 22.0), size.x, _lines.size() * 22.0 + 12.0), Color(0.018, 0.021, 0.026, 0.48 * alpha))
	var y := size.y - 42.0
	for i in range(_lines.size() - 1, -1, -1):
		var m: Dictionary = _lines[i]
		var is_team := str(m.get("scope", "all")) == "team"
		var tag := "[TEAM] " if is_team else "[ALL] "
		var tcol: Color = UI.team_color(str(m.get("team", ""))) if is_team else UI.MUTED
		var who := str(m.get("name", "")) + ": "
		var body := str(m.get("text", ""))
		var x := 10.0
		UI.draw_text(self, "cond", Vector2(x, y), tag, 13, Color(tcol, alpha))
		x += UI.text_w("cond", tag, 13)
		UI.draw_text(self, "bold", Vector2(x, y), who, 14, Color(UI.TEXT if str(m.get("id", "")) != MatchManager.local_id else UI.ACCENT, alpha))
		x += UI.text_w("bold", who, 14)
		UIData.draw_fit(self, "body", Vector2(x, y), body, 14, Color(UI.TEXT, 0.92 * alpha), maxf(40.0, size.x - x - 10.0))
		y -= 21.0
		if y < 18.0:
			break
