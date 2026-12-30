class_name AccountModal
extends Control
## The account, over whatever page is open: sign in or make one; or, once in, how it stands and the way out. Where it is
## `required` it stays until somebody is signed in, with "Quit game" as the only other way out.

signal closed

const WIDE := 520.0
const NAME_RULE := "^[A-Za-z0-9_-]{3,18}$" # as the server's
const SECRET_LEAST := 6
const PATIENCE := 12.0 # seconds without an answer until it says so
const WHY := "Sign in or create a free account to play and sync your career."

var required := false: # nobody plays without one
	set(v):
		required = v
		if is_node_ready():
			_refresh()
var is_open := false # `visible` lasts a little longer, while it fades
var making := false # a new account, not an old one
var user := LineEdit.new()
var secret := LineEdit.new()
var banner := Banner.new()

var _under := BackBufferCopy.new()
var _over := BackBufferCopy.new()
var _panel := Glass.make(24, 0.88, 16.0)
var _form := UI.vbox(10)
var _held := UI.vbox(12)
var _tab_in := Tile.SubTab.new("Sign in")
var _tab_new := Tile.SubTab.new("Register")
var _go := Tile.new("Sign in", true)
var _title := UI.label("ACCOUNT REQUIRED", "h2")
var _offline := Tile.new("Play offline")
var _quit := Tile.new("Quit game")
var _hints := UI.key_hints(["TAB", "Next", "ESC", "Close"])
var _hints_held := UI.key_hints(["TAB", "Next", "ENTER", "Submit"]) # while it cannot be closed
var _card := Card.new()
var _sync := Tile.new("Sync now", true)
var _waiting := 0.0 # seconds left for an answer, 0 = none is expected

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var back := UI.backdrop()
	for c: BackBufferCopy in [_under, _over]: # the glass has to see the page as the backdrop leaves it
		c.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	for c: Node in [_under, back, _over]:
		add_child(c)
	UI.full(back)
	gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and not _panel.get_global_rect().has_point(get_global_mouse_position()):
			close())
	var mid := CenterContainer.new()
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mid)
	UI.full(mid)
	var col := UI.vbox(16)
	mid.add_child(col)
	_panel.custom_minimum_size.x = WIDE
	col.add_child(_panel)
	for h: HBoxContainer in [_hints, _hints_held]:
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_child(h)
	var inside := UI.vbox(8)
	_panel.add_child(inside)
	for c: Control in [_title, banner, _form, _held]:
		inside.add_child(c)
	var tabs := UI.hbox(8)
	_form.add_child(tabs)
	for t: Array in [[_tab_in, false], [_tab_new, true]]:
		var tab: Tile.SubTab = t[0]
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = 44
		tab.pressed.connect(_turn.bind(t[1]))
		tabs.add_child(tab)
	_form.add_child(_field(user, "Username", "3–18 characters", 18))
	_form.add_child(_field(secret, "Password", "6+ characters", 64))
	secret.secret = true
	user.text_submitted.connect(func(_t: String) -> void: secret.grab_focus())
	secret.text_submitted.connect(func(_t: String) -> void: submit())
	_go.custom_minimum_size.y = 66
	_go.add_theme_font_size_override("font_size", 32)
	_go.pressed.connect(submit)
	_form.add_child(_go)
	_offline.pressed.connect(close)
	_quit.pressed.connect(func() -> void: get_tree().quit(0))
	for t: Tile in [_offline, _quit]:
		t.custom_minimum_size.y = 52
		_form.add_child(t)
	_held.add_child(_card)
	_sync.custom_minimum_size.y = 66
	_sync.add_theme_font_size_override("font_size", 32)
	_sync.pressed.connect(sync_now)
	_held.add_child(_sync)
	var out := Tile.new("Log out")
	out.custom_minimum_size.y = 52
	out.pressed.connect(log_out)
	_held.add_child(out)
	var a := UIData.account()
	if a != null:
		a.connect("auth_changed", _on_auth)
		a.connect("sync_finished", _on_answer)
	_turn(false)
	_refresh()
	UI.only_when_shown(self)

## A line to write on: its name small over it, what it takes while it is empty.
func _field(edit: LineEdit, title: String, hint: String, most: int) -> Glass:
	var g := Glass.make(0, 0.74, 8.0)
	g.idle_opacity = 0.4
	g.custom_minimum_size.y = 72
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	edit.placeholder_text = hint
	edit.max_length = most
	edit.context_menu_enabled = false
	edit.caret_blink = true
	edit.keep_editing_on_text_submit = true # after a wrong password the next one is typed at once
	edit.add_theme_font_override("font", UI.font("bold"))
	edit.add_theme_font_size_override("font_size", 23)
	var pad := StyleBoxEmpty.new()
	pad.content_margin_left = 20
	pad.content_margin_right = 20
	pad.content_margin_top = 24
	for st: String in ["normal", "focus", "read_only"]:
		edit.add_theme_stylebox_override(st, pad)
	edit.focus_entered.connect(func() -> void:
		Motion.to(g, "glow", 1.0, 0.12)
		_write.call_deferred(edit))
	edit.focus_exited.connect(func() -> void: Motion.to(g, "glow", 0.0, 0.12))
	edit.gui_input.connect(func(e: InputEvent) -> void:
		if e.is_action_pressed("ui_cancel"):
			edit.accept_event()
			close())
	g.add_child(edit)
	var cap := UI.label(title, "cap")
	cap.add_theme_font_size_override("font_size", UI.fs(13))
	var over := MarginContainer.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_theme_constant_override("margin_left", 20)
	over.add_theme_constant_override("margin_top", 10)
	cap.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	over.add_child(cap)
	g.add_child(over)
	return g

## Whoever gets to a line wants to write, by the keyboard too. Only if it is still there: edit() takes the focus back, and
## two lines would go on taking it from each other for ever.
func _write(edit: LineEdit) -> void:
	if edit.has_focus():
		edit.edit()

# ---------- in and out ----------

## It has to be answered: signed out where an account is required.
func holds() -> bool:
	return required and not UIData.signed_in()

func open() -> void:
	is_open = true
	banner.say("")
	_expect(0.0) # it may have been closed before an answer came
	_refresh()
	Motion.enter(self, 0.0, Vector2.ZERO)
	Motion.enter(_panel, 0.0, Vector2(0, 22))
	AudioManager.play_2d("ui_open", -10.0)
	_focus_first.call_deferred()

func close() -> void:
	if not is_open or holds():
		return
	is_open = false
	secret.clear()
	_waiting = 0.0
	AudioManager.play_2d("ui_close", -10.0)
	Motion.leave(self)
	closed.emit()

func _focus_first() -> void:
	if UIData.signed_in():
		_sync.grab_focus()
	else:
		user.grab_focus()

func _turn(new: bool) -> void:
	making = new
	_tab_in.chosen = not new
	_tab_new.chosen = new
	_go.text = "CREATE ACCOUNT" if new else "SIGN IN"
	banner.say("")

func _refresh() -> void:
	var inside := UIData.signed_in()
	_form.visible = not inside
	_held.visible = inside
	var held := holds()
	_title.visible = held
	banner.idle = WHY if held else ""
	_offline.visible = not required
	_quit.visible = held
	_hints.visible = not held
	_hints_held.visible = held
	_card.queue_redraw()

func _process(delta: float) -> void:
	if _waiting > 0.0:
		_waiting -= delta
		if _waiting <= 0.0:
			_answered("No answer from the server", false)

func _shortcut_input(event: InputEvent) -> void: # before any _unhandled_ one: Q, E, F and 1 to 5 belong to the pages under it
	if not visible or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if event.is_action_pressed("ui_cancel"):
		close()
	get_viewport().set_input_as_handled()

# ---------- asking ----------

## What is wrong with a name and a password before anybody is asked; "" = nothing.
static func fault(p_name: String, p_secret: String) -> String:
	if RegEx.create_from_string(NAME_RULE).search(p_name) == null:
		return "Username: 3–18 letters, digits, _ or -"
	if p_secret.length() < SECRET_LEAST:
		return "Password: 6 characters or more"
	return ""

func submit() -> void:
	if _waiting > 0.0:
		return
	var who := user.text.strip_edges()
	var why := fault(who, secret.text)
	if why == "" and UIData.account() == null:
		why = "No account server"
	if why != "":
		_go.refuse()
		_answered(why, false)
		(user if why.begins_with("Username") else secret).grab_focus()
		return
	_ask("Creating account" if making else "Signing in")
	UIData.account().call("register" if making else "login", who, secret.text)

func sync_now() -> void:
	if _waiting <= 0.0 and UIData.signed_in():
		_ask("Syncing")
		UIData.account().call("load_cloud")

func log_out() -> void:
	if UIData.signed_in():
		UIData.account().call("logout")
	_refresh()
	_focus_first.call_deferred()

func _ask(what: String) -> void:
	_expect(PATIENCE)
	banner.say(what, 0)

func _expect(seconds: float) -> void:
	_waiting = seconds
	_go.disabled = seconds > 0.0
	_sync.disabled = seconds > 0.0

func _answered(what: String, good: bool) -> void:
	_expect(0.0)
	banner.say(what, 1 if good else -1)
	AudioManager.play_2d("ui_ready" if good else "ui_back", -8.0)
	_card.queue_redraw()

func _on_auth(inside: bool, _who: String) -> void:
	var refused := _waiting > 0.0 and not inside # it was asked for, and is not in
	if inside:
		secret.clear()
	_refresh()
	if required and inside:
		close() # on to the menu
	elif is_open:
		_answered("Not signed in" if refused else ("Signed in" if inside else "Logged out"), not refused)
		_focus_first.call_deferred()

func _on_answer(good: bool, what: String) -> void:
	if is_open:
		_answered(what if what != "" else ("Synced" if good else "Not synced"), good)

# ------------------------------------------------------------------ one line that says how it went
class Banner extends Control:
	var words := ""
	var mood := 0 # -1 = no, 0 = wait, 1 = yes
	var idle := "": # what stands there while there is nothing to say; "" = the window's name
		set(v):
			idle = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = 40 # its place is kept, so nothing moves when it speaks
	func _ready() -> void:
		UI.only_when_shown(self)
	func say(p_words: String, p_mood: int = 0) -> void:
		words = p_words.to_upper()
		mood = p_mood
		queue_redraw()
		if words != "" and is_inside_tree() and not Motion.still():
			modulate.a = 0.0
			Motion.to(self, "modulate:a", 1.0, 0.14)
	func color() -> Color:
		return [UI.DANGER, UI.TEXT, UIData.GOOD][mood + 1]
	func _process(_delta: float) -> void:
		if words != "" and mood == 0:
			queue_redraw()
	func _draw() -> void:
		var h := size.y
		if words == "" and idle != "":
			UIData.draw_fit(self, "body", Vector2(2, h * 0.5 + 2), idle, 17, UI.MUTED, size.x - 4)
			return
		if words == "":
			UI.draw_text(self, "head", Vector2(2, h * 0.5 + 10), "ACCOUNT", 28, UI.TEXT)
			return
		var ink := color()
		UI.draw_fade(self, Rect2(0, 0, size.x, h), Color(ink, 0.24), false)
		draw_rect(Rect2(0, 0, 4, h), ink)
		var c := Vector2(26, h * 0.5)
		if mood == 0:
			var at := 0.0 if Motion.still() else Time.get_ticks_msec() * 0.006
			draw_arc(c, 8.0, at, at + 4.4, 20, ink, 2.0, true)
		elif mood > 0:
			Icons.draw(self, "check", c - Vector2(8, 0), 16, ink)
		else:
			UI.draw_text(self, "num", Vector2(c.x - 10, c.y + 9), "!", 24, ink, HORIZONTAL_ALIGNMENT_CENTER, 20)
		UIData.draw_fit(self, "cond", Vector2(48, h * 0.5 + 6), words, 17, UI.TEXT, size.x - 60)

# ------------------------------------------------------------------ whose account it is
class Card extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = 116
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _draw() -> void:
		var l := UIData.level()
		var w := size.x
		Badges.draw_tier(self, l["tier"], Vector2(54, 56), 44)
		UIData.draw_fit(self, "head", Vector2(116, 40), UIData.player_name().to_upper(), 36, UI.TEXT, w - 116)
		UI.draw_text(self, "cond", Vector2(117, 64), "LVL %d" % int(l["level"]), 16, Badges.TIERS[l["tier"]][2])
		var s := UIData.sync_state()
		var sw := UI.text_w("cond", s[0], 16)
		UI.draw_text(self, "cond", Vector2(0, 64), s[0], 16, s[1], HORIZONTAL_ALIGNMENT_RIGHT, w)
		draw_circle(Vector2(w - sw - 12, 58), 4.0, s[1])
		draw_rect(Rect2(117, 78, w - 117, 6), Color(1, 1, 1, 0.13))
		draw_rect(Rect2(117, 78, (w - 117) * UIData.level_share(l), 6), UI.ACCENT)
		UI.draw_text(self, "num", Vector2(117, 104), "%d / %d XP" % [int(l["into"]), int(l["need"])], 16, UI.MUTED)
