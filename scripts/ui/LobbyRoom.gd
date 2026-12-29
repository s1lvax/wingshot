class_name LobbyRoom
extends Control
## Before a match with other people: who is in and who is ready at the left; what is played, the vote for the map and the
## bar that counts the last five seconds down at the right. Everybody votes; the host, or whoever came first to a server,
## sets the mode and starts.

signal loadout
signal launch # the match code has no lobby yet: the menu deploys what was chosen

const LEFT := 480.0
const COUNT := 5.0
const PLACES := 16

var chosen: PagePlay # the match the host has picked on the play page
var state: Dictionary = {} # as read() leaves it
var modes: Dictionary = {}
var maps: Dictionary = {}
var ready_btn := Tile.new("Ready")
var start_btn := Tile.new("Start", true)

var _own := {"status": "idle", "votes": {}, "countdown": 0.0, "ready": false} # a lobby of this machine alone
var _roster := Roster.new()
var _bar := LaunchBar.new()
var _class := Tile.new("Loadout")
var _said := 0 # the last second that was heard

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_roster)
	_roster.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_roster.offset_right = LEFT
	var right := UI.vbox(12)
	add_child(right)
	UI.full(right)
	right.offset_left = LEFT + 20
	var row := UI.hbox(8)
	right.add_child(row)
	for m: String in PagePlay.MODES:
		var t := ModeChip.new(m)
		t.pressed.connect(set_match.bind(m))
		row.add_child(t)
		modes[m] = t
	row = UI.hbox(12)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(row)
	for m: Dictionary in UI.MAPS:
		var t := MapVote.new(m["id"], m["name"])
		t.pressed.connect(vote.bind(m["id"]))
		row.add_child(t)
		maps[m["id"]] = t
	right.add_child(_bar)
	row = UI.hbox(12)
	right.add_child(row)
	for b: Array in [[ready_btn, toggle_ready, 1.0], [_class, func() -> void: loadout.emit(), 1.0], [start_btn, start, 1.4]]:
		var t: Tile = b[0]
		t.custom_minimum_size.y = 72
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.size_flags_stretch_ratio = b[2]
		t.add_theme_font_size_override("font_size", 34 if t != _class else 26)
		t.pressed.connect(b[1])
		row.add_child(t)
	NetManager.peer_list_changed.connect(refresh)
	MatchManager.state_changed.connect(refresh)
	if MatchManager.has_signal("lobby_changed"):
		MatchManager.connect("lobby_changed", func(_s: Dictionary) -> void: refresh())
	refresh()
	UI.only_when_shown(self)

func open() -> void:
	_own = {"status": "idle", "votes": {}, "countdown": 0.0, "ready": false}
	_said = 0
	if _live() and chosen != null:
		if host():
			MatchManager.call("enter_lobby", chosen.mode, chosen.map_id) # (one that is open keeps its people and votes)
		chosen.mode = MatchManager.get("lobby_state")["mode"]
		chosen.map_id = MatchManager.get("lobby_state")["map_id"]
	refresh()
	Motion.enter(_roster, 0.03, Vector2(-26, 0))
	var i := 0
	for t: Control in modes.values() + maps.values():
		Motion.enter(t, 0.04 + 0.02 * i, Vector2(0, 18))
		i += 1
	Motion.enter(_bar, 0.16, Vector2(0, 18))
	ready_btn.grab_focus.call_deferred()

static func host() -> bool:
	return not NetManager.is_connected_client

## Whether this player says what is played and when.
func leads() -> bool:
	return _me().get("host", host())

## The match code keeps the lobby.
static func _live() -> bool:
	return MatchManager.get("lobby_state") is Dictionary and NetManager.has_method("send_lobby_ready")

# ---------- what stands ----------

## A lobby as the match code tells it, made even: {status, mode, map_id, countdown, votes: map -> count, mine: the map
## `me` voted for, players: [{id, name, level, operator, ready, host, me}]}.
static func read(s: Dictionary, me: String) -> Dictionary:
	var out := {"status": str(s.get("status", "idle")), "mode": str(s.get("mode", "ffa")), "map_id": str(s.get("map_id", "ribeira")), "countdown": float(s.get("countdown", 0.0)), "votes": {}, "mine": "", "players": []}
	var votes: Dictionary = s.get("votes", {})
	for k: Variant in votes:
		if votes[k] is String or votes[k] is StringName: # who -> map
			out["votes"][str(votes[k])] = int(out["votes"].get(str(votes[k]), 0)) + 1
			if str(k) == me:
				out["mine"] = str(votes[k])
		else: # map -> how many
			out["votes"][str(k)] = int(votes[k])
	var people: Variant = s.get("players", [])
	for k: Variant in people:
		var p: Dictionary = people[k] if people is Dictionary else k
		var id := str(p.get("id", k if people is Dictionary else ""))
		out["players"].append({"id": id, "name": str(p.get("name", p.get("callsign", "Player"))), "level": int(p.get("level", 0)), "operator": str(p.get("operator", p.get("skin", ""))),
			"ready": bool(p.get("ready", false)), "host": bool(p.get("host", p.get("is_host", id == "p1"))), "me": id == me})
		if id == me and p.has("vote") and out["mine"] == "":
			out["mine"] = str(p["vote"])
	return out

## The map that would be played now: the one with the most votes; in a draw the one that is set.
static func ahead(s: Dictionary) -> String:
	var best: String = s["map_id"]
	for m: String in s["votes"]:
		if s["votes"][m] > s["votes"].get(best, 0):
			best = m
	return best

func _alone() -> Dictionary:
	var s := {"status": _own["status"], "mode": chosen.mode if chosen != null else "ffa", "map_id": chosen.map_id if chosen != null else "ribeira",
		"countdown": _own["countdown"], "votes": _own["votes"], "players": []}
	var people := PageMulti.people() if NetManager.is_hosting or NetManager.is_connected_client else []
	if people.is_empty():
		people = [[GameConfig.player_name, true]]
	for i in people.size():
		var me: bool = people[i][1]
		s["players"].append({"id": MatchManager.local_id if me else "other%d" % i, "name": people[i][0], "level": int(UIData.level()["level"]) if me else 0,
			"operator": UIPrefs.operators["attack"] if me else "", "ready": _own["ready"] and me, "host": me and host()})
	return s

func refresh() -> void:
	if not is_inside_tree():
		return
	var kept: Variant = MatchManager.get("lobby_state") if _live() else null
	state = read(kept if kept is Dictionary and kept["status"] != "idle" else _alone(), MatchManager.local_id)
	var me := _me()
	var counting := is_counting()
	for m: String in modes:
		var t: ModeChip = modes[m]
		t.chosen = m == state["mode"]
		t.fixed = not leads() or counting
	var next := ahead(state)
	for m: String in maps:
		var t: MapVote = maps[m]
		t.votes = int(state["votes"].get(m, 0))
		t.leads = m == next
		t.chosen = m == state["mine"]
	ready_btn.chosen = me.get("ready", false)
	ready_btn.text = "READY" if not me.get("ready", false) else "NOT READY"
	start_btn.visible = leads()
	start_btn.text = "CANCEL" if counting else "START"
	start_btn.disabled = counting and not host() # (a server does not take it back)
	_class.text = "LOADOUT  /  %s" % str(UIData.class_now()["name"]).to_upper()
	_roster.state = state
	_bar.state = state
	if counting and _bar.left <= 0.0:
		_bar.left = float(state["countdown"])
	elif not counting:
		_bar.left = 0.0
		_said = 0

func _me() -> Dictionary:
	for p: Dictionary in state["players"]:
		if p["me"]:
			return p
	return {}

func is_counting() -> bool:
	return float(state.get("countdown", 0.0)) > 0.0

# ---------- what can be done ----------

func set_match(mode: String) -> void:
	if not leads() or is_counting():
		return
	if chosen != null:
		chosen.mode = mode
	if _live():
		NetManager.call("send_lobby_config", mode, state["map_id"])
	refresh()

func vote(map_id: String) -> void:
	if _live():
		NetManager.call("send_lobby_vote", map_id)
	else:
		_own["votes"] = {MatchManager.local_id: map_id}
		if chosen != null and host():
			chosen.map_id = map_id
	refresh()

func toggle_ready() -> void:
	var on: bool = not _me().get("ready", false)
	AudioManager.play_2d("ui_ready" if on else "ui_back", -8.0)
	if _live():
		NetManager.call("send_lobby_ready", on)
	else:
		_own["ready"] = on
	refresh()

func start() -> void:
	if not leads():
		return
	if not _live():
		_own["countdown"] = 0.0 if is_counting() else COUNT
	elif is_counting():
		MatchManager.call("cancel_lobby_countdown")
	else:
		NetManager.call("send_lobby_start")
	refresh()

## The seconds run here between two words from the host, so that the bar moves evenly.
func _process(delta: float) -> void:
	if not is_counting():
		return
	_bar.left = maxf(0.0, minf(_bar.left, float(state["countdown"]) + 0.25) - delta)
	if ceili(_bar.left) != _said and _bar.left > 0.0:
		_said = ceili(_bar.left)
		AudioManager.play_2d("ui_countdown", -8.0)
	if not _live():
		_own["countdown"] = _bar.left
		state["countdown"] = _bar.left
		if _bar.left <= 0.0:
			refresh()
			launch.emit()

# ------------------------------------------------------------------ who is in
class Roster extends Control:
	var state: Dictionary = {}:
		set(v):
			state = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var g := Glass.make(0, 0.80, 18.0)
		g.show_behind_parent = true
		add_child(g)
		UI.full(g)
	func _draw() -> void:
		var people: Array = state.get("players", [])
		var w := size.x
		UI.draw_text(self, "stencil", Vector2(22, 60), "LOBBY", 50, UI.TEXT)
		UI.draw_text(self, "num", Vector2(0, 56), "%d / %d" % [people.size(), PLACES], 32, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 22)
		var address := NetManager.get_local_lan_ip() if NetManager.is_hosting else (NetManager.last_address if NetManager.is_connected_client else "")
		if address != "":
			UI.draw_text(self, "cond", Vector2(23, 86), "ADDRESS", 14, UI.MUTED)
			UI.draw_text(self, "num", Vector2(0, 87), address, 20, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 22)
		var top := 102.0 if address != "" else 78.0
		var rh := clampf((size.y - top - 8.0) / maxi(people.size(), 1), 38.0, 54.0)
		for i in people.size():
			_one(people[i], top + i * rh, rh, w)
	func _one(p: Dictionary, y: float, h: float, w: float) -> void:
		var mid := y + h * 0.5
		draw_rect(Rect2(1, y, w - 2, UI.hair), UI.LINE)
		if p["me"]:
			UI.draw_fade(self, Rect2(1, y + 1, w - 2, h - 1), Color(UI.ACCENT, 0.16), false)
		draw_rect(Rect2(1, y + 1, 4, h - 1), UIData.GOOD if p["ready"] else Color(1, 1, 1, 0.14))
		var face := UI.icon("res://assets/icons/op-%s.jpg" % p["operator"]) if p["operator"] != "" else null
		var box := Rect2(18, y + 5, h - 9, h - 9)
		if face != null:
			PagePlay.draw_cover(self, face, box, Color.WHITE, Vector2(0.5, 0.12), 1.35)
		else:
			draw_rect(box, Color(1, 1, 1, 0.07))
			Glyphs.draw(self, "user", box.get_center(), box.size.y * 0.55, Color(UI.TEXT, 0.4))
		var x := box.end.x + 12
		if int(p["level"]) > 0:
			var tint: Color = Badges.TIERS[mini((int(p["level"]) - 1) / 10, Badges.TIERS.size() - 1)][2]
			var lv := Rect2(x, mid - 12, 36, 24)
			draw_rect(lv, Color(tint, 0.15))
			UI.draw_text(self, "num", Vector2(x, mid + 7), str(int(p["level"])), 18, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 36)
			x += 48
		var end := w - 58.0
		var role := str(p["operator"]).to_upper()
		UI.draw_text(self, "cond", Vector2(0, mid + 5), role, 14, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, end)
		end -= UI.text_w("cond", role, 14) + 12
		if p["host"]:
			UI.draw_text(self, "cond", Vector2(0, mid + 5), "HOST", 14, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, end)
			end -= UI.text_w("cond", "HOST", 14) + 12
		UIData.draw_fit(self, "head", Vector2(x, mid + 8), str(p["name"]).to_upper(), 23, UI.ACCENT if p["me"] else UI.TEXT, end - x)
		if p["ready"]:
			Icons.draw(self, "check", Vector2(w - 42, mid), 22, UIData.GOOD)
		else:
			Icons.draw(self, "diamond_o", Vector2(w - 38, mid), 14, Color(UI.TEXT, 0.35))

# ------------------------------------------------------------------ what is played: the host's to say
class ModeChip extends Tile:
	var id := ""
	var fixed := false: # shown, not to be changed
		set(v):
			fixed = v
			focus_mode = Control.FOCUS_NONE if v else Control.FOCUS_ALL
			mouse_default_cursor_shape = Control.CURSOR_ARROW if v else Control.CURSOR_POINTING_HAND
			mouse_filter = Control.MOUSE_FILTER_IGNORE if v else Control.MOUSE_FILTER_STOP
			queue_redraw()
	func _init(p_id: String) -> void:
		super()
		id = p_id
		custom_minimum_size.y = 64
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
	func _draw() -> void:
		var on := has_focus() or chosen
		UIData.draw_fit(self, "head", Vector2(18, size.y * 0.5 + 8), UI.mode_name(id).to_upper(), 23, UI.TEXT if on else Color(UI.TEXT, 0.35 if fixed else 0.7), size.x - (56 if chosen else 30))
		if chosen:
			draw_rect(Rect2(0, 0, 4, size.y), UI.ACCENT)

# ------------------------------------------------------------------ a map, and how many want it
class MapVote extends Tile:
	var id := ""
	var title := ""
	var votes := 0:
		set(v):
			if v > votes and is_inside_tree():
				hit()
			votes = v
			queue_redraw()
	var leads := false:
		set(v):
			leads = v
			queue_redraw()
	func _init(p_id: String, p_title: String) -> void:
		super()
		id = p_id
		title = p_title.to_upper()
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _draw() -> void:
		var on := has_focus()
		var w := size.x
		var h := size.y
		var lit := 1.0 if on or leads else 0.6
		PagePlay.draw_cover(self, UI.map_pic(id), Rect2(2, 2, w - 4, h - 4), Color(lit, lit, lit), Vector2(0.5, 0.45))
		UI.draw_fade_up(self, Rect2(2, h - 190, w - 4, 188), Color(0.02, 0.023, 0.028, 0.95))
		UIData.draw_fit(self, "stencil", Vector2(18, h - 58), title, 50, UI.TEXT, w - 110)
		UI.draw_num(self, "digit", Vector2(0, h - 56), str(votes), 72, UI.TEXT if votes > 0 else UI.DIM, HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
		UI.draw_text(self, "cond", Vector2(0, h - 34), "VOTE" if votes == 1 else "VOTES", 14, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
		var cell := minf(13.0, (w - 100.0) / PLACES)
		for i in votes:
			Icons.put(self, "slant", Rect2(18 + i * cell, h - 46, cell - 2.0, 16), UI.TEXT)
		if leads:
			draw_rect(Rect2(1, h - 5, w - 14, 4), UI.ACCENT)
		if chosen:
			draw_chosen(26)

# ------------------------------------------------------------------ how many are ready; then the last seconds
class LaunchBar extends Control:
	var state: Dictionary = {}:
		set(v):
			state = v
			queue_redraw()
	var left := 0.0:
		set(v):
			left = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = 84
		var g := Glass.make(0, 0.80, 16.0)
		g.show_behind_parent = true
		add_child(g)
		UI.full(g)
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var people: Array = state.get("players", [])
		var ready := people.filter(func(p: Dictionary) -> bool: return p["ready"]).size()
		if left > 0.0:
			var k := clampf(1.0 - left / COUNT, 0.0, 1.0)
			draw_rect(Rect2(2, 2, (w - 4) * k, h - 4), Color(UI.ACCENT, 0.22))
			draw_rect(Rect2(2, h - 8, (w - 4) * k, 6), UI.ACCENT)
			draw_rect(Rect2(2 + (w - 4) * k, 2, 2, h - 4), UI.ACCENT)
			UI.draw_text(self, "stencil", Vector2(24, h * 0.5 + 18), "LAUNCH", 50, UI.TEXT)
			UI.draw_num(self, "digit", Vector2(0, h * 0.5 + 24), str(ceili(left)), 72, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, w - 26)
			return
		var all := ready == people.size() and ready > 0
		UI.draw_text(self, "stencil", Vector2(24, h * 0.5 + 18), "READY", 50, UIData.GOOD if all else UI.TEXT)
		UI.draw_text(self, "num", Vector2(0, h * 0.5 + 14), "%d / %d" % [ready, people.size()], 40, UIData.GOOD if all else UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 26)
		var x := 190.0
		var cell := minf(26.0, (w - x - 150.0) / maxi(people.size(), 1))
		for i in people.size():
			Icons.put(self, "slant", Rect2(x + i * cell, h * 0.5 - 18, cell - 6.0, 36), UIData.GOOD if i < ready else Color(1, 1, 1, 0.13))
