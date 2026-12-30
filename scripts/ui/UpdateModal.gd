class_name UpdateModal
extends Control
## Non-dismissible gate shown whenever a newer WINGSHOT version is live. Players must restart so the launcher updates
## the game automatically before starting another match.

const WIDE := 520.0

var is_open := false

var _under := BackBufferCopy.new()
var _over := BackBufferCopy.new()
var _panel := Glass.make(24, 0.88, 16.0)
var _title := UI.label("UPDATE REQUIRED", "h2", UI.ACCENT)
var _versions := UI.label("", "h1", UI.TEXT)
var _body := UI.label("", "body", UI.MUTED)
var _go := Tile.new("UPDATE & RESTART", true)
var _quit := Tile.new("QUIT GAME")

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var back := UI.backdrop()
	for c: BackBufferCopy in [_under, _over]:
		c.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	for c: Node in [_under, back, _over]:
		add_child(c)
	UI.full(back)
	var mid := CenterContainer.new()
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mid)
	UI.full(mid)
	_panel.custom_minimum_size.x = WIDE
	mid.add_child(_panel)
	var inside := UI.vbox(12)
	_panel.add_child(inside)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size.x = WIDE - 48.0
	_go.custom_minimum_size.y = 66
	_go.add_theme_font_size_override("font_size", 32)
	_go.pressed.connect(func() -> void: Boot.update_and_restart())
	_quit.custom_minimum_size.y = 52
	_quit.pressed.connect(func() -> void: get_tree().quit(0))
	for c: Control in [_title, _versions, _body, _go, _quit]:
		inside.add_child(c)
	UI.only_when_shown(self)

func _input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()

func holds() -> bool:
	return Boot.update_required()

func open_for(latest: String = "") -> void:
	var target := latest if latest != "" else Boot.latest_version
	_versions.text = "%s  ->  %s" % [Boot.version(), target]
	if Boot.has_starter():
		_body.text = "A new version of WINGSHOT is live. Restart now so the launcher installs it automatically."
		_go.text = "UPDATE & RESTART"
		_quit.visible = true
	else:
		_body.text = "A new version of WINGSHOT is live. Close the game and reopen via the WINGSHOT launcher to install the update."
		_go.text = "QUIT TO UPDATE"
		_quit.visible = false
	is_open = true
	visible = true
	Motion.enter(self, 0.0, Vector2.ZERO)
	_go.grab_focus.call_deferred()

func hide_modal() -> void:
	is_open = false
	visible = false
