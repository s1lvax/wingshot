class_name Scoreboard
extends Control
## The scores. A dark band across the screen says what happened: it opens in the middle over the grey picture at the end
## of a round, then goes up and becomes the head of the scoreboard, with the players and the rounds under it. The same
## board is held open with Tab. A match ends with the line-up (Podium) under the band; the board is one press behind them,
## and at their feet stands what the match has paid (XpReport).

signal play_again
signal to_menu

const EDGE := 64.0
const WIDE := 1472.0 # no wider than this on a wide screen
const TOP := 226.0   # where the tables start

var history: Dictionary = {} # round number -> how it ended (MatchManager.outro.info)
var band := Band.new()
var _tables: Array[Table] = [Table.new(), Table.new()]
var _rounds := Rounds.new()
var _earned := Earned.new()
var _podium := Podium.new()
var _paid := XpReport.new()
var _veil := UI.backdrop()
var _actions: HBoxContainer
var _next: Label # with guests the next match starts by itself
var _again: Button
var _scores: Button
var _before := {} # the career when the match began
var _mode := ""
var _info: Dictionary = {}
var _acc := 0.0
var _key := ""

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c: Control in [_podium, _veil] + _tables + [_rounds, _earned, band]:
		add_child(c)
	for c: Control in [_podium, _veil, band]:
		UI.full(c)
	_podium.visible = false
	_veil.visible = false
	var old := Control.new() # the line-up's own rank panel: the report stands in its place
	old.visible = false
	_podium.add_child(old)
	_podium._rank.reparent(old)
	_podium.add_child(_paid)
	_paid.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_paid.offset_left = EDGE
	_paid.offset_right = EDGE + XpReport.WIDE
	_paid.offset_bottom = -124
	_paid.level_up.connect(_level_up)
	_actions = UI.hbox(12)
	_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_actions)
	_next = UI.label("", "h3", UI.ACCENT)
	_next.custom_minimum_size = Vector2(200, 58)
	_next.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_actions.add_child(_next)
	_again = UI.button("Play again", "primary")
	_again.custom_minimum_size = Vector2(280, 58)
	_again.pressed.connect(func() -> void: play_again.emit())
	_actions.add_child(_again)
	_scores = UI.button("Scores")
	_scores.custom_minimum_size = Vector2(220, 58)
	_scores.pressed.connect(func() -> void: _turn(_podium.view.resting))
	_actions.add_child(_scores)
	var menu := UI.button("Main menu")
	menu.custom_minimum_size = Vector2(220, 58)
	menu.pressed.connect(func() -> void: to_menu.emit())
	_actions.add_child(menu)
	resized.connect(_lay)
	MatchManager.outro_step.connect(func(step: String, _sec: float, info: Dictionary) -> void:
		if step != "" and MatchManager.mode == "snd":
			history[MatchManager.round_number] = info)
	MatchManager.match_started.connect(func(_m: String, _id: String) -> void:
		history.clear()
		_before = UIData.before_match())
	visible = false
	UI.only_when_shown(self)

# ---------- its uses ----------

## Held open with Tab.
func open_tab() -> void:
	if visible and _mode != "tab":
		return
	_mode = "tab"
	_info = {}
	_show()
	band.set_up(1.0)
	_enter(0.0, true)

## The end of a round: only the band, in the middle of the screen.
func result(info: Dictionary) -> void:
	_mode = "result"
	_info = info
	_show()
	for c: Control in _tables + [_rounds, _earned, _actions]:
		c.visible = false
	band.set_up(0.0)
	band.play_open()

## Then the whole board; the band goes up if it is still there.
func board(info: Dictionary) -> void:
	var from_middle := visible and _mode == "result"
	_mode = "end" if info.get("match_over", false) else "board"
	_info = info
	_show()
	band.rise(from_middle)
	if _mode == "board":
		_enter(0.10)
	else:
		_win()

## The last board of a match: the line-up stands under the band.
func _win() -> void:
	for c: Control in _tables + [_rounds, _earned, _veil]:
		c.visible = false
	Motion.enter(_podium, 0.0, Vector2.ZERO)
	var ranked := MatchManager.get_ranked_scoreboard()
	_podium.line_up(ranked, _won(), 0)
	_podium.view.stage.camera.h_offset = 0.0 if UI.solo() else -0.7 # a whole team stands beside the report, not behind it
	_paid.visible = false

## The match is over: now it can be left.
func open_end(winner: String) -> void:
	if not visible or _mode != "end":
		_mode = "end"
		_info = {"winner": winner, "winner_name": winner, "match_over": true, "reason": ""}
		_show()
		band.set_up(1.0)
		_win()
	_paid.play(UIData.match_report(_before))
	Motion.enter(_paid, 0.0, Vector2(-40, 0))
	Motion.enter(_actions, 0.12)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_again.visible = not NetManager.is_connected_client # only the host starts one
	(_again if _again.visible else _scores).grab_focus.call_deferred()

## From the line-up to the scores and back.
func _turn(to_line_up: bool) -> void:
	_scores.text = "SCORES" if to_line_up else "LINE-UP"
	_podium.aside(not to_line_up)
	if to_line_up:
		Motion.enter(_paid, 0.0, Vector2(0, 20))
		for c: Control in _tables + [_rounds, _earned, _veil]:
			Motion.leave(c)
	else:
		Motion.leave(_paid, Vector2(0, 20))
		Motion.enter(_veil, 0.0, Vector2.ZERO)
		_enter(0.06)

## The band says it: the new level in the place of the result, which comes back.
func _level_up(info: Dictionary) -> void:
	var said := [band.title, band.sub, band.icon, band.ink, band.edge]
	for v: Array in [["LEVEL %d" % int(info["level"]), str(info["title"]).to_upper(), "", UI.ACCENT, UI.ACCENT, int(info["tier"])], said + [-1]]:
		band.title = v[0]
		band.sub = v[1]
		band.icon = v[2]
		band.ink = v[3]
		band.edge = v[4]
		band.tier = v[5]
		band.say_again()
		if int(v[5]) >= 0:
			await get_tree().create_timer(2.6).timeout
			if _mode != "end" or band.tier < 0:
				return

func _unhandled_input(event: InputEvent) -> void:
	if visible and _mode == "end" and _actions.visible and event.is_action_pressed("scoreboard"):
		_turn(_podium.view.resting)
		get_viewport().set_input_as_handled()

func close_tab() -> void:
	if _mode == "tab":
		leave()

func leave() -> void:
	if visible and not _mode in ["leaving", "end"]:
		_mode = "leaving"
		Motion.leave(self, Vector2(0, -18))

## The way out of a round is over. The line-up of a match stays up until somebody leaves it.
func next_round() -> void:
	if _mode != "end":
		close()

func close() -> void:
	_mode = ""
	visible = false
	_podium.visible = false
	_podium.clear()
	band.tier = -1
	_scores.text = "SCORES"

func _show() -> void:
	Motion.stop(self, "modulate:a")
	Motion.stop(self, "offset_transform_position")
	offset_transform_position = Vector2.ZERO
	modulate.a = 1.0
	visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_actions.visible = false
	_lay()
	refresh()

## `at_once`: a glance at the scores, nothing is built up.
func _enter(delay: float, at_once: bool = false) -> void:
	for i in 2:
		if _tables[i].rows.is_empty():
			_tables[i].visible = false
			continue
		Motion.enter(_tables[i], delay, Vector2.ZERO if at_once else Vector2(-30 if i == 0 else 30, 0))
		_tables[i].play_in(delay, at_once)
	_rounds.visible = MatchManager.mode == "snd"
	if _rounds.visible:
		Motion.enter(_rounds, 0.0 if at_once else delay + 0.10)
	_earned.visible = Badges.count(MatchManager.local_id) > 0 and (_mode != "end" or _earned.position.y + _earned.size.y <= _actions.position.y) # (they stand in the line-up too)
	if _earned.visible:
		Motion.enter(_earned, 0.0 if at_once else delay + 0.14)

func _lay() -> void:
	var w := minf(size.x - EDGE * 2.0, WIDE)
	var x := (size.x - w) * 0.5
	var half := (w - 32.0) * 0.5
	for i in 2:
		_tables[i].position = Vector2(x + i * (half + 32.0), TOP)
		_tables[i].size = Vector2(half, _tables[i].tall())
	var y := TOP + maxf(_tables[0].tall(), _tables[1].tall()) + 28.0
	_rounds.position = Vector2(x, y)
	_rounds.size = Vector2(w, 60)
	if MatchManager.mode == "snd":
		y += 84.0
	_earned.position = Vector2(x, y)
	_earned.size = Vector2(w, 92)
	_actions.position = Vector2(x, size.y - 104.0)
	_actions.size = Vector2(w, 58)

# ---------- what it says ----------

func refresh() -> void:
	var me := HudParts.local()
	var mine: String = me.get("team", "attack")
	var ranked := MatchManager.get_ranked_scoreboard()
	for row: Dictionary in ranked:
		var c: Dictionary = MatchManager.combatants.get(row["id"], {})
		row["score"] = c.get("score", 0)
		row["lives"] = c.get("lives", 0)
		if not row.has("best_streak"):
			row["best_streak"] = c.get("best_streak", 0)
	_words(me, mine, ranked)
	if UI.solo():
		var n := maxi(8, ceili(ranked.size() * 0.5))
		for i in 2:
			_tables[i].fill(ranked.slice(i * n, (i + 1) * n), "", UI.TEXT, i * n + 1, "LIVES" if UI.oitc() else "SCORE", n)
	else:
		for i in 2:
			var team: String = ["attack", "defense"][i]
			var rows := ranked.filter(func(r: Dictionary) -> bool: return r["team"] == team)
			var show_loadout := team == mine or _mode == "end"
			_tables[i].fill(rows, UI.team_name(team), UI.team_color(team), 1, "CASH" if show_loadout else "", maxi(5, rows.size()), show_loadout)
	_rounds.history = history
	_rounds.queue_redraw()
	_earned.queue_redraw()
	_lay()

func _won() -> bool:
	var me := HudParts.local()
	var winner: String = _info.get("winner", "")
	return winner != "" and winner in [str(me.get("team", "")) if not UI.solo() else "", me.get("id", ""), me.get("name", "")]

func _words(me: Dictionary, mine: String, ranked: Array) -> void:
	var over: bool = _info.get("match_over", false)
	var winner: String = _info.get("winner", "")
	var won := _won()
	band.icon = ""
	band.edge = UI.LINE_HI
	band.ink = UI.TEXT
	if _mode == "tab":
		band.title = UI.mode_name(MatchManager.mode).to_upper() if MatchManager.mode != "snd" else "ROUND %d" % MatchManager.round_number
		band.sub = "%s   %s%s" % [UIMap.of(MatchManager.map_id).title.to_upper(), _clock(), _ping()]
	elif _mode == "board" and not over and MatchManager.round_number == UI.half_round():
		band.title = "HALF TIME"
		band.sub = "NEXT  %s" % ("DEFENCE" if mine == "attack" else "ATTACK")
	else:
		band.title = ("VICTORY" if won else "DEFEAT") if over else ("ROUND WON" if won else "ROUND LOST")
		band.ink = UI.ACCENT if won else UI.DANGER
		var why: Array = {"elimination": ["ELIMINATION" if not UI.solo() else "LAST ONE ALIVE", "skull"], "defuse": ["DEFUSED", "defuse_kit"], "explosion": ["BOMB", "bomb"],
			"time": ["TIME", ""], "kills": ["%d KILLS" % int(MatchManager.config["ffa_kills"]), "skull"]}.get(str(_info.get("reason", "")), ["", ""])
		band.sub = why[0]
		band.icon = why[1]
		band.edge = UI.team_color(winner) if winner in ["attack", "defense"] else band.ink
	if UI.solo():
		# you, against whoever leads
		var best: Dictionary = {}
		for r: Dictionary in ranked:
			if r["id"] != me.get("id", ""):
				best = r
				break
		band.left = {"name": "YOU", "value": int(me.get("kills", 0)), "color": UI.ACCENT, "mine": true}
		band.right = {"name": str(best.get("name", "")).to_upper(), "value": int(best.get("kills", 0)), "color": UI.TEXT}
	else:
		for s: Array in [["attack", "left", MatchManager.score_attack], ["defense", "right", MatchManager.score_defense]]:
			band.set(s[1], {"name": UI.team_name(s[0]), "value": s[2], "color": UI.team_color(s[0]), "mine": s[0] == mine, "up": _mode == "result" and s[0] == winner})
	band.queue_redraw()

func _clock() -> String:
	if MatchManager.is_ffa() and not UI.oitc():
		return "FIRST TO %d" % int(MatchManager.config["ffa_kills"])
	return "" if UI.freeplay() else UI.clock(MatchManager.bomb_timer if MatchManager.phase == "bomb_planted" else MatchManager.phase_timer)

## Joined: how long a word takes to the host and back.
func _ping() -> String:
	if not NetManager.is_connected_client or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return ""
	return "   PING %d" % int((multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))

func _process(delta: float) -> void:
	if _actions.visible:
		_next.visible = NetManager.is_connected_client or MatchManager.human_count() > 1
		_next.text = "NEXT MATCH  %d" % ceili(MatchManager.phase_timer)
	_acc += delta
	if _mode != "tab" or _acc < 0.25:
		return
	_acc = 0.0
	var k := str(MatchManager.round_number) + _clock()
	for c: Dictionary in MatchManager.combatants.values():
		k += "%d %d %d %s %d," % [c["kills"], c["deaths"], int(c["alive"]), c["primary_weapon"], c["money"]]
	if k != _key:
		_key = k
		refresh()

# ------------------------------------------------------------------ the band
class Band extends Control:
	var title := ""
	var sub := ""
	var icon := ""
	var ink := UI.TEXT
	var edge := UI.LINE_HI
	var left: Dictionary = {}  # {name, value, color, mine, up: the point has just been won}
	var right: Dictionary = {}
	var opened := 1.0: # 0 = nothing, then a line from the middle, 1 = the whole band
		set(v):
			opened = v
			queue_redraw()
	var up := 1.0: # 0 = large in the middle of the screen, 1 = the head of the board
		set(v):
			up = v
			queue_redraw()
	var said := 1.0: # how much of the words is there
		set(v):
			said = v
			queue_redraw()
	var turned := 1.0: # the new score has taken the place of the old one
		set(v):
			turned = v
			queue_redraw()
	var tier := -1 # a new level: its badge on both sides of the words
	var flash := 0.0:
		set(v):
			flash = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func set_up(v: float) -> void:
		for p: String in ["up", "opened", "said", "turned"]:
			Motion.stop(self, p)
		up = v
		opened = 1.0
		said = 1.0
		turned = 1.0

	func play_open() -> void:
		if Motion.still():
			return
		for p: Array in [["opened", 0.30, 0.0, Tween.TRANS_QUART], ["said", 0.20, 0.16, Tween.TRANS_LINEAR], ["turned", 0.24, 0.55, Tween.TRANS_QUART]]:
			set(p[0], 0.0)
			Motion.tween(self, p[0]).tween_property(self, p[0], 1.0, p[1]).set_delay(p[2]).set_trans(p[3]).set_ease(Tween.EASE_OUT)

	func say_again() -> void:
		said = 1.0
		flash = 0.0
		queue_redraw()
		if Motion.still():
			return
		said = 0.0
		Motion.tween(self, "said").tween_property(self, "said", 1.0, 0.2)
		if tier >= 0:
			flash = 1.0
			Motion.tween(self, "flash").tween_property(self, "flash", 0.0, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func rise(from_middle: bool) -> void:
		set_up(1.0)
		if Motion.still():
			return
		if from_middle:
			up = 0.0
			Motion.tween(self, "up").tween_property(self, "up", 1.0, 0.26).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		else:
			opened = 0.0
			said = 0.0
			Motion.tween(self, "opened").tween_property(self, "opened", 1.0, 0.24).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
			Motion.tween(self, "said").tween_property(self, "said", 1.0, 0.18).set_delay(0.08)

	## Text centred on x whose size follows the band. On the way it is scaled, at rest it is set at its own size.
	func _word(kind: String, at: Vector2, text: String, large: int, small: int, col: Color) -> void:
		var s := lerpf(large, small, up)
		var fixed := large if up < 1.0 else small
		draw_set_transform(at, 0.0, Vector2.ONE * (s / fixed))
		UI.draw_text(self, kind, Vector2(-600, 0), text, fixed, col, HORIZONTAL_ALIGNMENT_CENTER, 1200)
		draw_set_transform(Vector2.ZERO)

	func _draw() -> void:
		var tall := lerpf(272.0, 134.0, up)
		var mid := lerpf(size.y * 0.5 - 20.0, 48.0 + 67.0, up)
		var cx := size.x * 0.5
		var line := clampf(opened / 0.35, 0.0, 1.0)
		var h := tall * clampf((opened - 0.25) / 0.75, 0.0, 1.0)
		var r := Rect2(0, mid - h * 0.5, size.x, h)
		if h > 1.0:
			draw_rect(r, Color(0.020, 0.023, 0.028, 0.90))
			UI.draw_fade_up(self, Rect2(0, r.end.y - h * 0.5, size.x, h * 0.5), Color(edge, 0.10))
			var step := 56.0
			for i in int(size.x / step) + 1:
				draw_rect(Rect2(fmod(cx, step) + i * step, r.position.y, UI.hair, h), Color(1, 1, 1, 0.028))
			var bird := UI.icon("res://assets/ui/eagle.png")
			var bs := bird.get_size()
			var bw := tall * 2.1
			var cut := bs.y * h / (bw * bs.y / bs.x)
			draw_texture_rect_region(bird, Rect2(cx - bw * 0.5, r.position.y, bw, h), Rect2(0, (bs.y - cut) * 0.42, bs.x, cut), Color(1, 1, 1, 0.055))
		var reach := cx * line
		for y: float in [r.position.y, r.end.y]:
			draw_rect(Rect2(cx - reach, y - 1.0, reach * 2.0, 2.0), edge)
			Icons.put(self, "strip", Rect2(cx - reach, y - 1.5, reach * 2.0, 3.0), Color(1, 1, 1, 0.55 * (1.0 - clampf(opened * 1.2 - 0.6, 0.0, 1.0)) + 0.12))
		if said <= 0.0:
			return
		var a := said
		if flash > 0.0:
			draw_rect(r, Color(UI.ACCENT, 0.30 * flash))
			Icons.put(self, "glow", Rect2(cx - 700, mid - 220, 1400, 440), Color(UI.ACCENT, 0.7 * flash))
		if tier >= 0:
			var beside := UI.text_w("stencil", title, 74) * 0.5 + 84.0
			for side: float in [-1.0, 1.0]:
				Badges.draw_tier(self, tier, Vector2(cx + beside * side, mid - 4.0), 46.0 * (1.0 + 0.35 * flash), a)
		_word("stencil", Vector2(cx, mid + (lerpf(42.0, 12.0, up) if sub != "" else lerpf(56.0, 27.0, up))), Motion.scramble(title, said), 156, 74, Color(ink, a))
		var sy := mid + lerpf(98.0, 45.0, up)
		var sw := UI.text_w("cond", sub, 24) * lerpf(1.0, 0.68, up)
		_word("cond", Vector2(cx + (14.0 if icon != "" else 0.0), sy), sub, 24, 17, Color(UI.TEXT, 0.85 * a))
		if icon != "":
			Icons.draw(self, icon, Vector2(cx - sw * 0.5 - 20.0, sy - lerpf(9.0, 6.0, up)), lerpf(24.0, 17.0, up), Color(UI.TEXT, 0.85 * a))
		var off := minf(size.x * 0.5 - 130.0, lerpf(580.0, 560.0, up))
		for side: Array in [[left, -1.0], [right, 1.0]]:
			var d: Dictionary = side[0]
			if d.is_empty():
				continue
			var x := cx + off * float(side[1])
			var col: Color = d["color"]
			var y := mid + lerpf(56.0, 26.0, up)
			if d.get("up", false) and turned < 1.0:
				_word("digit", Vector2(x, y - 70.0 * turned), str(int(d["value"]) - 1), 196, 104, Color(col, a * (1.0 - turned)))
				if turned > 0.0:
					Icons.put(self, "glow", Rect2(x - 150, mid - 150, 300, 300), Color(col, 0.7 * (1.0 - turned)))
					_word("digit", Vector2(x, y + 70.0 * (1.0 - turned)), str(int(d["value"])), 196, 104, Color(col, a * turned))
			else:
				_word("digit", Vector2(x, y), str(int(d["value"])), 196, 104, Color(col, a))
			var ny := mid + lerpf(101.0, 50.0, up)
			_word("cond", Vector2(x, ny), d["name"], 20, 15, Color(col, a))
			if d.get("mine", false):
				var uw := UI.text_w("cond", d["name"], 20) * lerpf(1.0, 0.75, up)
				draw_rect(Rect2(x - uw * 0.5, ny + 7.0, uw, 2.0), Color(col, a))

# ------------------------------------------------------------------ one side, or half of a free for all
class Table extends Control:
	const HEAD := 40.0
	var rows: Array = []
	var title := ""
	var color := UI.TEXT
	var first := 1
	var last := "" # the title of the last column: CASH, SCORE, LIVES or none
	var places := 5
	var show_weapons := true
	var shown := 1.0:
		set(v):
			shown = v
			queue_redraw()
	var _glass := Glass.make(0, 0.84, 18.0)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_glass.show_behind_parent = true
		add_child(_glass)
		UI.full(_glass)

	func fill(p_rows: Array, p_title: String, p_color: Color, p_first: int, p_last: String, p_places: int, p_weapons: bool = true) -> void:
		rows = p_rows
		title = p_title
		color = p_color
		first = p_first
		last = p_last
		places = p_places
		show_weapons = p_weapons
		queue_redraw()

	func row_h() -> float:
		return minf(66.0, 460.0 / maxi(places, 1))

	func tall() -> float:
		return HEAD + row_h() * places + 10.0

	func play_in(delay: float, at_once: bool) -> void:
		for p: Array in [[_glass, "build"], [self, "shown"]]:
			Motion.stop(p[0], p[1])
			p[0].set(p[1], 1.0)
		if at_once or Motion.still():
			return
		_glass.assemble(delay)
		shown = 0.0
		Motion.tween(self, "shown").tween_property(self, "shown", 1.0, 0.34).set_delay(delay + 0.05)

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	func _paint() -> void:
		var w := size.x
		var rh := row_h()
		UI.fill(self, Rect2(0, 0, w, 2), color)
		UI.draw_text(self, "head", Vector2(22, 30), title, 24, color)
		# the columns, from the right
		var cash := w - 22.0
		var died := cash - (112.0 if last != "" else 0.0)
		var killed := died - 62.0
		var medals := killed - 62.0
		for h: Array in [[cash, last], [died, "D"], [killed, "K"], [medals, "MEDALS"]]:
			UI.draw_text(self, "cond", Vector2(h[0] - 100, 28), h[1], 13, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 100)
		var big := int(minf(28.0, rh * 0.46))
		for i in places:
			var y := HEAD + i * rh
			var k := clampf(shown * 2.4 - i * 1.4 / places, 0.0, 1.0)
			UI.fill(self, Rect2(1, y, w - 2, UI.hair), UI.LINE)
			if i >= rows.size() or k <= 0.0:
				continue
			var row: Dictionary = rows[i]
			var me: bool = row["id"] == MatchManager.local_id
			var here: bool = row["alive"]
			var a := k * (1.0 if here else 0.42)
			var x := (1.0 - k) * -24.0
			var base := y + rh * 0.5 + big * 0.36
			if me:
				UI.draw_fade(self, Rect2(1, y + 1, w - 2, rh - 1), Color(UI.ACCENT, 0.20 * k), false)
			UI.fill(self, Rect2(1, y + 1, 4, rh - 1), Color(UI.ACCENT if me else color, a))
			var tier := Badges.tier_of_kills(int(row.get("best_streak", 0)))
			if tier >= 0:
				Badges.draw_tier(self, tier, Vector2(x + 42, y + rh * 0.5), minf(23.0, rh * 0.42), a)
			else:
				UI.draw_text(self, "num", Vector2(x + 22, base), str(first + i), big - 6, Color(UI.DIM, a), HORIZONTAL_ALIGNMENT_CENTER, 40)
			var name := str(row["name"])
			var name_sz := int(minf(23.0, rh * 0.42))
			UI.draw_text(self, "bold", Vector2(x + 78, base), name, name_sz, Color(UI.ACCENT if me else UI.TEXT, a), HORIZONTAL_ALIGNMENT_LEFT, 236)
			var after_name := x + 84.0 + minf(UI.text_w("bold", name, name_sz), 236.0)
			if not here:
				Icons.draw(self, "skull", Vector2(after_name + 8.0, y + rh * 0.5), rh * 0.30, Color(UI.DANGER, 0.85 * k))
			if show_weapons:
				var gun := str(row.get("weapon_id", ""))
				if Icons.on_sheet(gun):
					var tall := minf(rh * 0.44, 104.0 / Icons.width(gun, 1.0))
					Icons.draw(self, gun, Vector2(medals - 72 - Icons.width(gun, tall), y + rh * 0.5), tall, Color(UI.TEXT, 0.72 * a))
			var n := Badges.count(str(row["id"]))
			var cells: Array = [[medals, str(n) if n > 0 else "", UI.MUTED], [killed, str(int(row["kills"])), UI.TEXT], [died, str(int(row["deaths"])), UI.MUTED]]
			match last:
				"CASH": cells.append([cash, UI.money(int(row["money"])), UI.ACCENT])
				"SCORE": cells.append([cash, str(int(row["score"])), UI.ACCENT])
			for c: Array in cells:
				UI.draw_num(self, "num", Vector2(float(c[0]) - 110.0, base), c[1], big, Color(c[2], a), HORIZONTAL_ALIGNMENT_RIGHT, 110)
			if last == "LIVES":
				for l in 3:
					Icons.put(self, "slant", Rect2(cash - 54 + l * 18.0, y + rh * 0.5 - 12, 14, 24), Color(UI.TEXT, a) if l < int(row["lives"]) else HudParts.OFF)

# ------------------------------------------------------------------ the rounds so far
class Rounds extends Control:
	var history: Dictionary = {}

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	func _paint() -> void:
		var total: int = int(MatchManager.config.get("rounds_to_win", MatchManager.ROUNDS_TO_WIN)) * 2 - 1
		var half := UI.half_round()
		var gap := 26.0
		var w := minf(76.0, (size.x - gap) / total)
		var x := (size.x - w * total - gap) * 0.5
		var swapped := MatchManager.round_number > half and total >= 5 # the first half was won in the other side's colours
		for i in total:
			var r := Rect2(x, 0, w - 6.0, 54)
			if history.has(i + 1):
				var side: String = history[i + 1]["winner"]
				if swapped and i < half:
					side = "defense" if side == "attack" else "attack"
				var col := UI.team_color(side)
				var new: bool = i + 1 == history.keys().max()
				UI.fill(self, r, Color(HudParts.SHADE, 0.8))
				UI.fill(self, r, Color(col, 0.32 if new else 0.14))
				# the winner's line: above for the attackers, below for the defenders
				UI.fill(self, Rect2(r.position.x, 0.0 if side == "attack" else 51.0, r.size.x, 3), col)
				var icon: String = {"explosion": "bomb", "defuse": "defuse_kit", "elimination": "skull"}.get(history[i + 1].get("reason", ""), "")
				if icon != "":
					Icons.draw(self, icon, Vector2(r.get_center().x - Icons.width(icon, 22) * 0.5, 27), 22, UI.TEXT if new else col)
				else:
					UI.draw_text(self, "cond", Vector2(x, 33), "TIME", 14, UI.TEXT if new else col, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			else:
				UI.fill(self, r, Color(HudParts.SHADE, 0.8))
				UI.outline(self, r, UI.LINE)
				UI.draw_text(self, "num", Vector2(x, 34), str(i + 1), 18, Color(UI.TEXT, 0.28), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			x += w
			if i == half - 1:
				UI.fill(self, Rect2(x + gap * 0.5 - 4.0, 6, 2, 42), UI.LINE_HI)
				x += gap

# ------------------------------------------------------------------ the medals you have earned this match
class Earned extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		UI.ink_begin(self)
		var got := Badges.top(MatchManager.local_id, 10)
		var each := 104.0
		var x := (size.x - each * got.size()) * 0.5
		UI.draw_strip(self, Rect2(x - 120, 0, each * got.size() + 240, 88), 0.8)
		for m: Array in got:
			Badges.draw_medal(self, m[0], Vector2(x + 38, 44), 33)
			UI.draw_text(self, "num", Vector2(x + 76, 56), str(m[1]), 28, UI.TEXT)
			x += each
		UI.ink_end()

# ------------------------------------------------------------------ what the match has paid
## Line by line, the sum, the way up the levels, and what they brought: packs, parts, a knife. Everything is a function of
## one clock, so it can be passed over at any moment.
class XpReport extends Control:
	signal level_up(info: Dictionary)
	const WIDE := 396.0
	const HEAD := 66.0
	const LINE := 29.0
	const LEVEL := 104.0
	const THINGS := 70.0
	const RUN := 1.3 # seconds the bar takes
	var report: Dictionary = {}
	var _t := 0.0
	var _level := 1 # as the bar shows it
	var _flash := 0.0
	var _heard := 0 # lines that have sounded

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var g := Glass.make(0, 0.86, 18.0)
		g.show_behind_parent = true
		add_child(g)
		UI.full(g)

	func _ready() -> void:
		UI.only_when_shown(self)

	func play(p_report: Dictionary) -> void:
		report = p_report
		offset_top = offset_bottom - tall()
		_t = 0.0
		_flash = 0.0
		_heard = 0
		_level = int(_at_xp()["level"])
		if Motion.still():
			_t = length()
		set_process(true)
		_step()

	func tall() -> float:
		return LEVEL + (HEAD + LINE * _lines().size() + 10.0 if not _lines().is_empty() else 0.0) + (THINGS if not _things().is_empty() else 0.0)

	func _lines() -> Array:
		return report.get("items", [])

	## What there is to show for it: [["pack", tier] or ["part", weapon, part] or ["knife"]].
	func _things() -> Array:
		var out: Array = []
		for tier: String in report.get("packs", []):
			out.append(["pack", tier])
		for u: String in report.get("unlocks", []):
			out.append(["part", u.get_slice(":", 0), u.get_slice(":", 1)] if ":" in u else ["knife"])
		return out

	func _bar_from() -> float:
		return 0.35 + 0.14 * _lines().size()

	func length() -> float:
		return _bar_from() + RUN + 0.12 * _things().size() + 0.3

	## The level at which the bar stands now.
	func _at_xp() -> Dictionary:
		var k := smoothstep(0.0, 1.0, clampf((_t - _bar_from()) / RUN, 0.0, 1.0))
		var till := int(report.get("xp", 0))
		return UIData.level({"xp": maxi(0, till - int(report.get("total", 0) * (1.0 - k))), "prestige": report.get("prestige", 0)})

	func _process(delta: float) -> void:
		if _t >= length() and _flash <= 0.0:
			return
		_t += delta
		_flash = maxf(0.0, _flash - delta * 1.6)
		_step()

	func _step() -> void:
		queue_redraw()
		var on := clampi(int((_t - 0.2) / 0.14), 0, _lines().size())
		if on > _heard and not Motion.still():
			UIData.sound(["xp_tick", "ui_hover"], -10.0)
		_heard = on
		var now := _at_xp()
		if int(now["level"]) > _level:
			_level = int(now["level"])
			_flash = 0.0 if Motion.still() else 1.0
			if _level >= int(UIData.level({"xp": report.get("xp", 0)})["level"]): # the last of them, if there are several
				UIData.sound(["level_up", "clutch"], -4.0)
				level_up.emit(now)

	func _draw() -> void:
		var w := size.x
		var y := 0.0
		if not _lines().is_empty():
			var paid := 0.0
			for i in _lines().size():
				var k := clampf((_t - 0.2 - 0.14 * i) / 0.2, 0.0, 1.0)
				paid += k * float(_lines()[i].get("xp", 0))
			UI.draw_text(self, "cond", Vector2(20, 41), "MATCH XP", 16, UI.MUTED)
			UI.draw_num(self, "digit", Vector2(0, 50), "+%d" % roundi(paid), 50, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
			y = HEAD
			for i in _lines().size():
				var k := clampf((_t - 0.2 - 0.14 * i) / 0.2, 0.0, 1.0)
				var item: Dictionary = _lines()[i]
				var n := int(item.get("count", 1))
				draw_rect(Rect2(1, y, w - 2, UI.hair), UI.LINE)
				var x := 20.0 - (1.0 - k) * 14.0
				UI.draw_text(self, "head", Vector2(x, y + 22), str(item.get("name", item.get("id", ""))).to_upper(), 19, Color(UI.TEXT, k))
				if n > 1:
					UI.draw_num(self, "num", Vector2(0, y + 22), "× %d" % n, 17, Color(UI.MUTED, k), HORIZONTAL_ALIGNMENT_RIGHT, w - 110)
				UI.draw_num(self, "num", Vector2(0, y + 22), str(int(item.get("xp", 0))), 20, Color(UI.TEXT, k), HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
				y += LINE
			y += 10.0
			draw_rect(Rect2(1, y, w - 2, UI.hair), UI.LINE_HI)
		_draw_level(y, w)
		y += LEVEL
		if not _things().is_empty():
			draw_rect(Rect2(1, y, w - 2, UI.hair), UI.LINE)
			_draw_things(y, w)

	func _draw_level(y: float, w: float) -> void:
		var l := _at_xp()
		if _flash > 0.0:
			Icons.put(self, "glow", Rect2(-90, y - 96, 300, 300), Color(UI.ACCENT, _flash))
			draw_rect(Rect2(1, y + 1, w - 2, LEVEL - 2), Color(UI.ACCENT, 0.25 * _flash))
		Badges.draw_tier(self, l["tier"], Vector2(54, y + 52), 37.0 * (1.0 + 0.25 * _flash))
		UIData.draw_fit(self, "head", Vector2(106, y + 40), "%s %d" % [str(l["title"]).to_upper(), int(l["level"])], 30, UI.TEXT, w - 126)
		var n := 30
		var cell := (w - 126.0) / n
		var on := UIData.level_share(l) * n
		for i in n:
			draw_rect(Rect2(106 + i * cell, y + 54, cell - 2.0, 11), UI.ACCENT if on >= i + 0.5 else Color(1, 1, 1, 0.13))
		UI.draw_num(self, "num", Vector2(106, y + 87), "%d / %d" % [int(l["into"]), int(l["need"])], 16, UI.MUTED)
		UI.draw_text(self, "cond", Vector2(0, y + 86), "LEVEL %d" % mini(int(l["level"]) + 1, UIData.max_level()), 15, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, w - 20)

	func _draw_things(y: float, w: float) -> void:
		var all := _things()
		var shown := all.slice(0, 3 if all.size() <= 3 else 2) # the last place is for how many more there are
		var cw := (w - 24.0) / maxi(shown.size() + int(all.size() > shown.size()), 2)
		for i in shown.size():
			var k := clampf((_t - _bar_from() - RUN - 0.12 * i) / 0.2, 0.0, 1.0)
			if k <= 0.0:
				continue
			var x := 12.0 + cw * i
			var box := Rect2(x, y + 12, 58, 46)
			var words := ["", ""]
			match all[i][0]:
				"pack":
					Glyphs.draw_pack(self, all[i][1], box, 1.1 * k)
					words = [str(UIData.pack_tiers()[all[i][1]]["name"]).to_upper().trim_suffix(" PACK"), "PACK"]
				"part":
					Glyphs.draw_part(self, all[i][2], box, 1.1 * k)
					words = [UIData.part_name(all[i][2]), UIData.gun_name(all[i][1])]
				"knife":
					UIData.draw_knife(self, box, 1.1 * k)
					words = ["BUTTERFLY", "KNIFE"]
			UIData.draw_fit(self, "head", Vector2(x + 64, y + 33), words[0], 19, Color(UI.ACCENT, k), cw - 68)
			UIData.draw_fit(self, "cond", Vector2(x + 64, y + 51), words[1], 14, Color(UI.MUTED, k), cw - 68)
		if all.size() > shown.size():
			UI.draw_num(self, "num", Vector2(12.0 + cw * shown.size(), y + 44), "+%d" % (all.size() - shown.size()), 26, Color(UI.ACCENT, clampf((_t - _bar_from() - RUN - 0.3) / 0.2, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, cw)
