class_name Outro
extends ColorRect
## How a round goes out, and how a killcam comes and goes. The picture drains to grey in your own eyes, the result opens
## across it, the bars close, the final killcam plays between them, they part on the scoreboard, and the next round
## starts out of the dark. This node is the picture itself, under the HUD; `frame` (the bars) goes on top of everything.
## It follows the match's own clock (MatchManager.outro and playback), so joining in the middle lands in the right place.

var hud: Hud
var board: Scoreboard
var frame := KillFrame.new()

var _mat := ShaderMaterial.new()
var _grey := 0.0
var _dark := 0.0
var _tear := 0.0
var _cam_in := -1.0 # seconds until your own killcam starts; under 0 = none is coming
var _shutting := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat.shader = load("res://assets/ui/picture.gdshader")
	material = _mat
	visible = false

func _cancel_killcam() -> void:
	_cam_in = -1.0
	if not MatchManager.playback["active"] and MatchManager.outro["step"] == "":
		_shutting = false
		frame.dismiss()
		if hud != null:
			hud.away = false

func _ready() -> void:
	UI.full(self)
	MatchManager.outro_step.connect(_on_step)
	MatchManager.killcam_in.connect(func(seconds: float, kill: Dictionary) -> void:
		if seconds > 0.0 and MatchManager.phase != "round_end" and MatchManager.phase != "match_end":
			_shutting = false
			frame.frame(kill, false)
			_cam_in = seconds
			set_process(true)
		else:
			_cancel_killcam())
	MatchManager.playback_started.connect(_on_playback)
	MatchManager.playback_ended.connect(func(kind: String) -> void:
		if kind == "killcam":
			_shutting = false
			_tear = 0.5
			frame.part(0.0)
			if hud != null:
				hud.away = MatchManager.phase == "round_end"
		elif MatchManager.outro["step"] == "" and frame.bars > 0.001:
			_shutting = false
			frame.dismiss()
			if hud != null:
				hud.away = false)
	MatchManager.local_player_respawn_requested.connect(_cancel_killcam)
	MatchManager.killcam_cancelled.connect(_cancel_killcam)
	MatchManager.spawned.connect(func(id: String) -> void:
		if id == MatchManager.local_id:
			_cancel_killcam())
	set_process(false)

func _on_playback(kind: String, _id: String) -> void:
	var pb: Dictionary = MatchManager.playback
	_cam_in = -1.0
	_shutting = false
	_tear = 1.0
	frame.frame(pb, kind == "final", pb["duration"], pb["hit_t"])
	frame.part(1.0)
	if hud != null:
		hud.away = true
	set_process(true)

func _on_step(step: String, _seconds: float, info: Dictionary) -> void:
	set_process(true)
	match step:
		"blast":
			_cam_in = -1.0 # your death was the end of it: the final killcam stands in for your own
			if not MatchManager.playback["active"]:
				_shutting = false
				frame.dismiss()
		"fade":
			_cam_in = -1.0
			if not MatchManager.playback["active"]:
				_shutting = false
				frame.dismiss()
			hud.away = true
			board.close()
		"result":
			_tear = 0.6
			hud.quiet()
			board.result(info)
		"replay":
			board.close()
			if not MatchManager.playback["active"]: # joined since: no recording of it here, so only who and whom
				_shutting = false
				frame.frame(info, true)
				frame.part(1.0)
		"board":
			if frame.bars > 0.0:
				frame.part(0.0)
			_shutting = false
			board.board(info)
		"":
			_cam_in = -1.0
			_shutting = false
			if frame.bars > 0.001:
				frame.dismiss()
			_dark = 1.0
			board.next_round()
			hud.covered = false
			hud.away = false

func _process(delta: float) -> void:
	var o: Dictionary = MatchManager.outro
	var step: String = o["step"]
	var left: float = float(o["seconds"]) - float(o["t"])
	var quick := delta * 4.0
	match step:
		"fade":
			_grey = maxf(_grey, smoothstep(0.0, 1.0, float(o["t"]) / float(o["seconds"])))
		"result":
			_grey = 1.0
			_dark = move_toward(_dark, 0.30, quick)
			if left < KillFrame.SHUT and o["info"].get("replay", false) and not _shutting:
				_shut(o["info"], true)
		"replay":
			_grey = 0.0 if MatchManager.playback["active"] else 1.0
			_dark = 0.0
			if left < KillFrame.SHUT and not _shutting:
				_shutting = true
				frame.shut()
		"board":
			_grey = 1.0
			_dark = 1.0 if left < 0.12 else move_toward(_dark, 0.66, quick)
			if left < 0.12:
				board.leave()
		_:
			_grey = move_toward(_grey, 0.0, quick)
			_dark = move_toward(_dark, 0.0, quick)
	_tear = maxf(0.0, _tear - delta * 3.5)
	var pb: Dictionary = MatchManager.playback
	if pb["active"]:
		if frame.lands(pb["t"]):
			_tear = 0.4
		frame.follow(pb["t"], delta)
		if pb["kind"] == "killcam" and pb["duration"] - pb["t"] < KillFrame.SHUT * maxf(0.2, float(pb["speed"])) and not _shutting:
			_shutting = true
			frame.shut()
	elif frame.visible:
		frame.follow(0.0, delta)
	if _cam_in >= 0.0:
		_cam_in -= delta
		if _cam_in < KillFrame.SHUT and not _shutting:
			_shutting = true
			frame.shut()
		if _cam_in < 0.0: # it should have started by now
			_cam_in = -1.0
			_shutting = false
			if not pb["active"]:
				frame.dismiss()
	if step == "" and not pb["active"] and _cam_in < 0.0 and frame.bars > 0.001 and not Motion.running(frame, "bars"):
		_shutting = false
		frame.dismiss()
		if hud != null:
			hud.away = false
	visible = _grey + _dark + _tear > 0.0
	for k: Array in [[&"grey", _grey], [&"dark", _dark], [&"tear", 0.0 if Motion.still() else _tear]]:
		_mat.set_shader_parameter(k[0], k[1])
	_mat.set_shader_parameter(&"ui_scale", UI.scale)
	if step == "" and not visible and not pb["active"] and _cam_in < 0.0 and frame.bars <= 0.0:
		set_process(false)

func _shut(info: Dictionary, is_final: bool) -> void:
	_shutting = true
	frame.frame(info, is_final)
	frame.shut()

## Nothing of it is left on the screen (a match starts, or the menu opens).
func clear() -> void:
	_grey = 0.0
	_dark = 0.0
	_tear = 0.0
	_cam_in = -1.0
	_shutting = false
	Motion.stop(frame, "bars")
	frame.bars = 0.0
	visible = false
