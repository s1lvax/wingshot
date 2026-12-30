class_name LobbyRoom
extends Control
## Before a match with other people: who is in at the left; what is played, the vote for the map and the bar that runs up
## to the next match at the right. It starts by itself. Everybody votes; the host, or whoever came first to a server, sets
## the mode and may cut the wait short.

signal loadout

const LEFT := 480.0
const SOON := 5.0 # the last seconds: they are heard
const PLACES := 16

var chosen: PagePlay # the match the host has picked on the play page
var state: Dictionary = {} # as read() leaves it
var modes: Dictionary = {}
var maps: Dictionary = {}
var start_btn := Tile.new("Start now", true)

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
	for b: Array in [[_class, func() -> void: loadout.emit(), 1.0], [start_btn, start, 1.0]]:
		var t: Tile = b[0]
		t.custom_minimum_size.y = 72
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.size_flags_stretch_ratio = b[2]
		t.add_theme_font_size_override("font_size", 34 if t != _class else 26)
		t.pressed.connect(b[1])
		row.add_child(t)
	NetManager.peer_list_changed.connect(refresh)
	MatchManager.state_changed.connect(refresh)
	MatchManager.lobby_changed.connect(func(_s: Dictionary) -> void: refresh())
	refresh()
	UI.only_when_shown(self)

func open() -> void:
	if chosen != null:
		if host():
			MatchManager.enter_lobby(chosen.mode, chosen.map_id) # (one that is open keeps its people and votes)
		chosen.mode = MatchManager.lobby_state["mode"]
		chosen.map_id = MatchManager.lobby_state["map_id"]
	refresh()
	Motion.enter(_roster, 0.03, Vector2(-26, 0))
	var i := 0
	for t: Control in modes.values() + maps.values():
		Motion.enter(t, 0.04 + 0.02 * i, Vector2(0, 18))
		i += 1
	Motion.enter(_bar, 0.16, Vector2(0, 18))
	(maps.values()[0] as Control).grab_focus.call_deferred()

static func host() -> bool:
	return not NetManager.is_connected_client

## Whether this player says what is played and when.
func leads() -> bool:
	return _me().get("host", host())

# ---------- what stands ----------

## A lobby as the match code tells it, made even: {status, mode, map_id, countdown, votes: map -> count, mine: the map
## `me` voted for, players: [{id, name, level, operator, host, me}]}.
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
			"host": bool(p.get("host", p.get("is_host", id == "p1"))), "me": id == me})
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

## While there is no lobby (the host has none, or has not told of it yet): who is there.
func _alone() -> Dictionary:
	var s := {"mode": chosen.mode if chosen != null else "ffa", "map_id": chosen.map_id if chosen != null else "ribeira", "players": []}
	var people := PageMulti.people() if NetManager.is_hosting or NetManager.is_connected_client else []
	if people.is_empty():
		people = [[GameConfig.player_name, true]]
	for i in people.size():
		var me: bool = people[i][1]
		s["players"].append({"id": MatchManager.local_id if me else "other%d" % i, "name": people[i][0], "level": int(UIData.level()["level"]) if me else 0,
			"operator": UIPrefs.operators["attack"] if me else "", "host": me and host()})
	return s

func refresh() -> void:
	if not is_inside_tree():
		return
	state = read(MatchManager.lobby_state if MatchManager.lobby_state["status"] != "idle" else _alone(), MatchManager.local_id)
	var late := is_counting() and float(state["countdown"]) <= MatchManager.LOBBY_FAST_SEC
	for m: String in modes:
		var t: ModeChip = modes[m]
		t.chosen = m == state["mode"]
		t.fixed = not leads() or late
	var allowed: Array = MatchManager.maps_for_mode(str(state["mode"]))
	var next := ahead(state)
	for m: String in maps:
		var t: MapVote = maps[m]
		t.visible = m in allowed
		t.votes = int(state["votes"].get(m, 0))
		t.leads = m == next
		t.chosen = m == state["mine"]
		if t.leads:
			_bar.next = t.title
	start_btn.visible = leads()
	start_btn.disabled = late
	_class.text = "LOADOUT  /  %s" % str(UIData.class_now()["name"]).to_upper()
	_roster.state = state

func _me() -> Dictionary:
	for p: Dictionary in state["players"]:
		if p["me"]:
			return p
	return {}

func is_counting() -> bool:
	return float(state.get("countdown", 0.0)) > 0.0

# ---------- what can be done ----------

func set_match(mode: String) -> void:
	if (modes[mode] as ModeChip).fixed:
		return
	if chosen != null:
		chosen.mode = mode
	NetManager.send_lobby_config(mode, state["map_id"])

func vote(map_id: String) -> void:
	NetManager.send_lobby_vote(map_id)

func start() -> void:
	if leads():
		NetManager.send_lobby_start()

## The seconds run in the match code, on a guest's machine too.
func _process(delta: float) -> void:
	var left := float(MatchManager.lobby_state["countdown"])
	_bar.follow(left, delta)
	if ceili(left) != _said and left > 0.0 and left <= SOON:
		AudioManager.play_2d("ui_countdown", -8.0)
	_said = ceili(left)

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
		var end := w - 22.0
		var role := UIMap.operator_callsign(str(p["operator"]))
		UI.draw_text(self, "cond", Vector2(0, mid + 5), role, 14, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, end)
		end -= UI.text_w("cond", role, 14) + 12
		if p["host"]:
			UI.draw_text(self, "cond", Vector2(0, mid + 5), "HOST", 14, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, end)
			end -= UI.text_w("cond", "HOST", 14) + 12
		UIData.draw_fit(self, "head", Vector2(x, mid + 8), str(p["name"]).to_upper(), 23, UI.ACCENT if p["me"] else UI.TEXT, end - x)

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

# ------------------------------------------------------------------ how long to the next match, and where it is
class LaunchBar extends Control:
	const SIZE := 46
	var next := "": # the map that would be played now
		set(v):
			next = v
			queue_redraw()
	var _left := 0.0
	var _full := 0.0 # 0 to 1
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = 84
		var g := Glass.make(0, 0.80, 16.0)
		g.show_behind_parent = true
		add_child(g)
		UI.full(g)
	func follow(left: float, delta: float) -> void:
		_left = left
		var want := clampf(1.0 - left / MatchManager.LOBBY_AUTO_SEC, 0.0, 1.0) if left > 0.0 else 0.0
		_full = lerpf(_full, want, 1.0 - exp(-10.0 * delta)) # (it runs up, and does not jump, when the wait is cut short)
		queue_redraw()
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var soon := _left > 0.0 and _left <= SOON
		draw_rect(Rect2(2, 2, (w - 4) * _full, h - 4), Color(UI.ACCENT, 0.16))
		draw_rect(Rect2(2, h - 7, w - 4, 5), Color(1, 1, 1, 0.10))
		draw_rect(Rect2(2, h - 7, (w - 4) * _full, 5), UI.ACCENT)
		UI.draw_text(self, "stencil", Vector2(24, h * 0.5 + 15), "STARTING" if soon else "INTERMISSION", SIZE, UI.ACCENT if soon else UI.TEXT)
		var x := 24.0 + UI.text_w("stencil", "INTERMISSION", SIZE) + 34.0
		UI.draw_text(self, "head", Vector2(x, h * 0.5 + 11), "NEXT:", 24, UI.MUTED)
		UI.draw_text(self, "head", Vector2(x + UI.text_w("head", "NEXT: ", 24), h * 0.5 + 11), next, 24, UI.TEXT)
		if _left > 0.0:
			UI.draw_num(self, "digit", Vector2(0, h * 0.5 + 23), str(ceili(_left)), 72, UI.ACCENT if soon else UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 26)
