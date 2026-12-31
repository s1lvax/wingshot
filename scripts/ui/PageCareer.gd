class_name PageCareer
extends Control
## Five views of one profile. Friend callbacks belong to the account that requested them.

signal inspect_weapon(id: String)
signal join_friend(address: String)

const LEFT := 360.0
const SECTIONS := ["Stats", "Arsenal", "Medals", "Prestige", "Friends"]
var _board := Ladder.new()
var _records := Records.new()
var _arms := UI.vbox(16)
var _medals := Medals.new()
var _rank := UI.vbox(24)
var _friends := UI.vbox(18)
var _tabs := {}
var _views := {}
var _section := "Stats"
var _weapons := {}
var _detail := UI.label("", "body")
var _weapon := "peregrine"
var _prestige := Tile.new("Prestige", true)
var _sure := 0
var _friend := LineEdit.new()
var _status := UI.label("", "body", UI.MUTED)
var _list := UI.vbox(8)
var _request := 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head := UI.hbox(30)
	add_child(head)
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_top = 34
	head.offset_bottom = 110
	head.add_child(UI.label("Career", "h1"))
	head.add_child(UI.spacer(0, true))
	for title: String in SECTIONS:
		var tab := Tile.SubTab.new(title)
		tab.size_flags_vertical = Control.SIZE_SHRINK_CENTER # its line stays under its word, however tall the row is
		head.add_child(tab)
		tab.pressed.connect(select.bind(title))
		_tabs[title] = tab
	add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_board.offset_right = LEFT
	_board.offset_top = 157
	_board.offset_bottom = -54
	_views = {"Stats": _records, "Arsenal": _arms, "Medals": _medals, "Prestige": _rank, "Friends": _friends}
	for view: Control in _views.values():
		add_child(view)
		UI.inset(view, LEFT + 82, 157, 0, 54)
		view.hide()
	var link := Tile.new("Arsenal")
	_records.add_child(link)
	link.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	link.offset_left = -158
	link.offset_top = -52
	link.pressed.connect(select.bind("Arsenal"))
	_build_arsenal()
	_rank.add_child(UI.spacer(56))
	_rank.add_child(UI.eyebrow("Level %d" % UIData.max_level()))
	_rank.add_child(UI.label("Prestige", "h1"))
	_rank.add_child(UI.label("Return to level 1 with a prestige star, an Apex Pack and a Prestige Vault.", "body"))
	_rank.add_child(UI.label("Your weapons and cosmetics stay unlocked.", "body", UI.MUTED))
	_rank.add_child(_prestige)
	_prestige.custom_minimum_size = Vector2(280, 62)
	_prestige.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_prestige.pressed.connect(_on_prestige)
	_build_friends()
	set_process(false)

func open() -> void:
	select(_section)

func select(title: String) -> void:
	_section = title
	_request += 1
	_sure = 0
	set_process(false)
	for key: String in _views:
		_tabs[key].chosen = key == title
		_views[key].visible = key == title
	_board.play_in(0)
	if _views[title] is Sheet:
		_views[title].play_in(0)
	match title:
		"Prestige": _refresh_rank()
		"Friends": _refresh_friends()
		"Arsenal": _inspect(_weapon)
	_tabs[title].grab_focus.call_deferred()

func _refresh_rank() -> void:
	_prestige.disabled = not UIData.can_prestige()
	_prestige.text = "LEVEL %d REQUIRED" % UIData.max_level() if _prestige.disabled else "PRESTIGE"

func _on_prestige() -> void:
	if not UIData.can_prestige():
		_sure = 0
		_refresh_rank()
		return
	if Time.get_ticks_msec() >= _sure:
		_sure = Time.get_ticks_msec() + 3000
		_prestige.text = "CONFIRM"
		set_process(true)
		return
	_sure = 0
	UIData.prestige_up()
	UIData.sound(["prestige", "clutch"], -4.0)
	select("Prestige")

func _process(_delta: float) -> void:
	if Time.get_ticks_msec() >= _sure:
		_sure = 0
		_refresh_rank()
		set_process(false)

func _build_arsenal() -> void:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_arms.add_child(grid)
	for id: String in WeaponDB.WEAPONS:
		var weapon := Mastery.new(id)
		grid.add_child(weapon)
		weapon.focus_entered.connect(_inspect.bind(id))
		weapon.pressed.connect(_inspect.bind(id))
		_weapons[id] = weapon
	var row := UI.hbox(18)
	_arms.add_child(row)
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_detail)
	var link := Tile.new("Loadout")
	link.pressed.connect(func() -> void: inspect_weapon.emit(_weapon))
	row.add_child(link)

func _inspect(id: String) -> void:
	_weapon = id
	for key: String in _weapons:
		_weapons[key].chosen = id == key
	var goals := [UI.weapon_name(id), PageLoadout.needs(id)]
	for step: Array in UI.mastery_steps(id):
		goals.append("%s   %d KILLS" % [str(step[0]).to_upper(), step[1]])
	_detail.text = "     /     ".join(goals)

class Mastery extends Tile:
	var id: String
	func _init(weapon: String) -> void:
		super()
		id = weapon
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size.y = 142
	func _draw() -> void:
		PageLoadout.draw_fit(self, UIData.pic(id, UIData.skin(id)), Rect2(14, 14, size.x - 28, 54))
		UI.draw_text(self, "head", Vector2(0, 100), UI.weapon_name(id), 22, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		UI.draw_text(self, "data", Vector2(0, 124), "%d KILLS" % UIData.kills(id), 14, UI.ACCENT if chosen else UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER, size.x)

func _build_friends() -> void:
	_friends.add_child(UI.eyebrow("Friends   /   EU"))
	var bar := UI.hbox(14)
	bar.custom_minimum_size.y = 52
	_friends.add_child(bar)
	_friend.max_length = 18
	_friend.placeholder_text = "Username"
	UI.dress_field(_friend, 18, 16)
	_friend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_friend.text_submitted.connect(func(_value: String) -> void: _add_friend())
	bar.add_child(_friend)
	var add := Tile.new("Add friend", true)
	add.pressed.connect(_add_friend)
	bar.add_child(add)
	var reload := Tile.new("Refresh")
	reload.pressed.connect(_refresh_friends)
	bar.add_child(reload)
	_friends.add_child(_status)
	var scroll := ScrollContainer.new()
	_friends.add_child(scroll)
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)

func _refresh_friends() -> void:
	_request += 1
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	if not UIData.signed_in() or not UIData.account().has_method("fetch_friends"):
		_status.text = "Sign in to see friends."
		return
	_status.text = "Checking EU rooms..."
	UIData.account().call("fetch_friends", _present.bind(_request, UIData.player_name()))

func _present(rows: Array, request: int, who: String) -> void:
	if request != _request or not UIData.signed_in() or UIData.player_name() != who:
		return
	_status.text = "No friends yet." if rows.is_empty() else "%d friends" % rows.size()
	for data: Dictionary in rows:
		var username := str(data.get("username", ""))
		var row := UI.hbox(16)
		_list.add_child(row)
		var user := UI.label(username, "h3")
		user.custom_minimum_size.x = 280
		user.clip_text = true
		row.add_child(user)
		var online := bool(data.get("online", false))
		var room := "%s   /   %s   /   %s" % [data.get("room_name", "EU"), data.get("mode", ""), data.get("map", "")]
		var presence := UI.label(room if online else "Offline", "body", UI.GAIN if online else UI.DIM)
		presence.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		presence.clip_text = true
		row.add_child(presence)
		if online and str(data.get("address", "")) != "":
			var join := Tile.new("Join", true)
			join.pressed.connect(join_friend.emit.bind("%s:%d" % [data["address"], data.get("port", NetManager.DEFAULT_PORT)]))
			row.add_child(join)
		var remove := Tile.new("Remove")
		remove.pressed.connect(_remove_friend.bind(username))
		row.add_child(remove)

func _add_friend() -> void:
	var username := _friend.text.strip_edges()
	if username == "" or not UIData.signed_in():
		return
	UIData.account().call("add_friend", username, _added.bind(_request))

func _added(success: bool, message: String, request: int) -> void:
	if request != _request:
		return
	if success:
		_friend.clear()
		_refresh_friends()
	else:
		_status.text = message

func _remove_friend(username: String) -> void:
	if UIData.signed_in():
		UIData.account().call("remove_friend", username, _removed.bind(_request))

func _removed(success: bool, request: int) -> void:
	if request != _request:
		return
	if success:
		_refresh_friends()
	else:
		_status.text = "Could not remove friend."

## A panel of the page: `t` runs from 0 to 1 when the page opens, and its numbers run with it.
class Sheet extends Control:
	var t := 1.0:
		set(v):
			t = v
			queue_redraw()
	var _glass := Glass.make(0, 0.18)
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_glass.show_behind_parent = true
		add_child(_glass)
		UI.full(_glass)
	func play_in(delay: float) -> void:
		_glass.assemble(delay)
		t = 1.0
		if not Motion.still():
			t = 0.0
			Motion.tween(self, "t").tween_property(self, "t", 1.0, 0.5).set_delay(delay).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)

# ------------------------------------------------------------------ the rank, what comes next, and the six names to climb through
class Ladder extends Sheet:
	var _banner := MythicArt.new() # behind the badge, whose place its emblem takes
	func _init() -> void:
		super()
		_banner.show_behind_parent = true
		add_child(_banner)
		_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		_banner.offset_left = 1
		_banner.offset_right = -1
		_banner.offset_top = 1
		_banner.offset_bottom = 195
		_banner.zoom = 1.18
	func play_in(delay: float) -> void:
		_banner.show_art("banner", UIData.mythic_on("banner"))
		super(delay)
	func _draw() -> void:
		var l := UIData.level()
		var w := size.x
		var tint: Color = Badges.TIERS[l["tier"]][2]
		var stars := int(l["prestige"])
		var c := Vector2(w * 0.5, 98)
		if _banner.visible: # dark behind the numbers at either side, and where it ends
			_banner.modulate.a = t
			UI.draw_fade(self, Rect2(1, 1, 130, 194), Color(UI.INK, 0.80), false)
			UI.draw_fade(self, Rect2(w - 131, 1, 130, 194), Color(UI.INK, 0.80), true)
			UI.draw_fade_up(self, Rect2(1, 96, w - 2, 99), Color(UI.INK, 0.92))
			draw_rect(Rect2(1, 195, w - 2, 1), Color(MythicCatalog.about("banner", _banner.id)["color"], 0.8 * t))
		else:
			Icons.put(self, "glow", Rect2(c - Vector2(170, 96), Vector2(340, 192)), Color(tint, 0.20))
		Badges.draw_tier(self, l["tier"], c, (68.0 if not _banner.visible else 52.0) * lerpf(1.25, 1.0, t), t)
		UI.draw_text(self, "cond", Vector2(20, 32), "LEVEL", 15, UI.MUTED)
		UI.draw_num(self, "digit", Vector2(19, 91), str(maxi(1, int(int(l["level"]) * t))), 62, UI.TEXT)
		UI.draw_text(self, "cond", Vector2(0, 32), "PRESTIGE", 15, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
		UI.draw_num(self, "digit", Vector2(0, 91), str(stars), 62, UI.ACCENT if stars > 0 else UI.DIM, HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
		Glyphs.draw(self, "star", Vector2(w - 38 - UI.num_w("digit", str(stars), 62), 69), 22, UI.ACCENT if stars > 0 else Color(UI.TEXT, 0.25))
		UIData.draw_fit(self, "stencil", Vector2(0, 252), Motion.scramble(str(l["title"]).to_upper(), t), 58, UI.TEXT, w, HORIZONTAL_ALIGNMENT_CENTER)
		var n := 32
		var cell := (w - 40.0) / n
		var on := UIData.level_share(l) * n * t
		for i in n:
			draw_rect(Rect2(20 + i * cell, 280, cell - 1.0, 6), UI.ACCENT if on >= i + 0.5 else Color(1, 1, 1, 0.12))
		UI.draw_text(self, "num", Vector2(20, 316), "%d / %d XP" % [int(int(l["into"]) * t), int(l["need"])], 17, UI.TEXT)
		UI.draw_text(self, "cond", Vector2(0, 316), "LEVEL %d" % mini(int(l["level"]) + 1, UIData.max_level()), 15, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
		_next(l, 362.0, w)
	## The two things on the way: the next pack, and the knife that folds.
	func _next(l: Dictionary, y: float, w: float) -> void:
		var x := 116.0
		var bw := w - x - 20.0
		draw_rect(Rect2(1, y, w - 2, UI.hair), UI.LINE)
		var pack := UIData.next_pack(l)
		if pack.is_empty():
			Glyphs.draw(self, "star", Vector2(60, y + 38), 40, UI.ACCENT)
			UI.draw_text(self, "head", Vector2(x, y + 46), "PRESTIGE", 24, UI.TEXT)
		else:
			Glyphs.draw_pack(self, pack["tier"], Rect2(18, y + 8, 84, 60), 1.05)
			UI.draw_text(self, "head", Vector2(x, y + 40), "%s PACK" % str(UIData.pack_tiers()[pack["tier"]]["name"]).to_upper().trim_suffix(" PACK"), 23, UI.TEXT)
			UI.draw_text(self, "num", Vector2(x, y + 40), "LVL %d" % pack["level"], 18, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, bw)
			draw_rect(Rect2(x, y + 51, bw, 5), Color(1, 1, 1, 0.13))
			draw_rect(Rect2(x, y + 51, bw * float(pack["share"]) * t, 5), UI.TEXT)
		y += 78.0
		draw_rect(Rect2(1, y, w - 2, UI.hair), UI.LINE)
		var open := UIData.butterfly_open()
		UIData.draw_knife(self, Rect2(16, y + 14, 88, 50), 1.1 if open else 0.6)
		UI.draw_text(self, "head", Vector2(x, y + 31), "BUTTERFLY KNIFE", 22, UI.TEXT)
		if open:
			Icons.draw(self, "check", Vector2(w - 40, y + 23), 18, UI.ACCENT)
			UI.draw_text(self, "cond", Vector2(x, y + 56), "UNLOCKED", 15, UI.ACCENT)
			return
		Icons.draw(self, "lock", Vector2(w - 36, y + 23), 16, Color(UI.TEXT, 0.7))
		UI.draw_text(self, "cond", Vector2(x, y + 54), UIData.butterfly_goal(), 15, UI.MUTED)
		var flying := UIData.flying_kills()
		UI.draw_num(self, "num", Vector2(x, y + 54), "%d / %d" % [flying, UIData.butterfly_kills()], 17, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, bw)
		draw_rect(Rect2(x, y + 61, bw, 4), Color(1, 1, 1, 0.13))
		draw_rect(Rect2(x, y + 61, bw * flying / UIData.butterfly_kills() * t, 4), UI.ACCENT)

# ------------------------------------------------------------------ four numbers to beat, and the rest small
class Records extends Sheet:
	func _init() -> void:
		super()
		custom_minimum_size.y = 160
	func _draw() -> void:
		var p := UI.profile()
		var kills := 0
		for k: Variant in (p.get("kills_by_weapon", {}) as Dictionary).values():
			kills += int(k)
		var longest := float(p.get("longest_shot_m", 0.0))
		var quick := float(p.get("fastest_quickscope_s", 0.0))
		var cw := size.x / 4.0
		var i := 0
		for r: Array in [["LONGEST SHOT", "%d" % int(longest * t), "M", longest > 0.0], ["FASTEST QUICKSCOPE", "%.2f" % (quick * (2.0 - t)), "S", quick > 0.0],
				["BEST CHAIN", str(int(p.get("best_chain", 0) * t)), "", int(p.get("best_chain", 0)) > 0], ["HEADSHOTS", str(int(round(100.0 * int(p.get("headshots", 0)) / maxi(kills, 1) * t))), "%", kills > 0]]:
			var x := cw * i + 22.0
			if i > 0:
				draw_rect(Rect2(cw * i, 14, UI.hair, 84), UI.LINE)
			UI.draw_text(self, "cond", Vector2(x, 28), r[0], 15, UI.MUTED)
			var say: String = r[1] if r[3] else "-"
			UI.draw_num(self, "digit", Vector2(x - 2, 95), say, 74, UI.TEXT if r[3] else UI.DIM)
			if r[3]:
				UI.draw_text(self, "head", Vector2(x + 6 + UI.num_w("digit", say, 74), 95), r[2], 28, UI.MUTED)
			i += 1
		draw_rect(Rect2(1, 112, size.x - 2, UI.hair), UI.LINE)
		var matches := 0
		for k: Variant in (p.get("matches", {}) as Dictionary).values():
			matches += int(k)
		var wins := 0
		for k: Variant in (p.get("wins", {}) as Dictionary).values():
			wins += int(k)
		var sec := int(p.get("time_played_s", 0))
		var small := [["KILLS", str(int(kills * t))], ["NO SCOPES", str(int(p.get("noscopes", 0)))], ["WALLBANGS", str(int(p.get("wallbangs", 0)))], ["MATCHES", str(matches)], ["WINS", str(wins)], ["TIME", "%dH %02dM" % [sec / 3600, (sec / 60) % 60]]]
		cw = size.x * 0.5
		for k in small.size():
			var x := cw * (k % 2) + 22
			var y := 202.0 + (k / 2) * 78
			UI.draw_text(self, "cond", Vector2(x, y), small[k][0], 16, UI.MUTED)
			UI.draw_text(self, "num", Vector2(x, y + 2), small[k][1], 29, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, cw - 60)
			draw_rect(Rect2(x, y + 22, cw - 60, UI.hair), UI.LINE)

class Medals extends Sheet:
	func _draw() -> void:
		var p := UI.profile()
		var medals: Dictionary = p.get("medals", {})
		var tiers: Dictionary = p.get("milestones", {})
		var ids: Array = Badges.MEDALS.keys()
		var cols := ceili(ids.size() / 2.0)
		var cw := size.x / cols
		const PAD := 14.0
		var rh := (size.y - 72.0 - PAD) / 3.0
		for i in ids.size():
			_one(Vector2(cw * (i % cols), PAD + rh * (i / cols)), cw, rh, i, int(medals.get(ids[i], 0)), Badges.medal_name(ids[i]), func(c: Vector2, s: float, a: float) -> void: Badges.draw_medal(self, ids[i], c, s, a))
		draw_rect(Rect2(0, PAD + rh * 2 + 12, size.x, UI.hair), UI.LINE)
		UI.draw_text(self, "cond", Vector2(20, PAD + rh * 2 + 42), "IN ONE LIFE", 15, UI.MUTED)
		for i in Badges.TIERS.size():
			_one(Vector2(cw * i, PAD + rh * 2 + 59), cw, rh, i + 4, int(tiers.get(Badges.TIERS[i][0], 0)), str(Badges.TIERS[i][1]), func(c: Vector2, s: float, a: float) -> void: Badges.draw_tier(self, i, c, s, a))
	func _one(at: Vector2, w: float, h: float, turn: int, n: int, title: String, paint: Callable) -> void:
		var k := clampf(t * 2.2 - turn * 0.06, 0.0, 1.0)
		var s := minf((h - 60.0) * 0.5, w * 0.40)
		var c := at + Vector2(w * 0.5, (h - 50.0) * 0.5)
		if n > 0:
			var r := Vector2.ONE * minf(s * 1.7, w * 0.5)
			Icons.put(self, "glow", Rect2(c - r, r * 2.0), Color(UI.TEXT, 0.09 * k))
		paint.call(c, s * lerpf(1.3, 1.0, k), (1.0 if n > 0 else 0.24) * k)
		UI.draw_text(self, "cond", Vector2(at.x - 20, c.y + s + 20), title.to_upper(), 13, Color(UI.TEXT if n > 0 else UI.DIM, k), HORIZONTAL_ALIGNMENT_CENTER, w + 40)
		if n > 0:
			UI.draw_num(self, "num", Vector2(at.x, c.y + s + 43), str(n), 23, Color(UI.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER, w)
