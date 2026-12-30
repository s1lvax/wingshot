class_name PageCareer
extends Control
## Your record on one sheet, without scrolling: the rank and what comes next on the way up, the numbers to beat, the level
## of each weapon and what it opens, and every medal there is to win.

const LEFT := 420.0

var _board := Ladder.new()
var _records := Records.new()
var _arms := Arms.new()
var _medals := Medals.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_ALL
	add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_board.offset_right = LEFT
	var right := UI.vbox(12)
	add_child(right)
	UI.full(right)
	right.offset_left = LEFT + 20
	_medals.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for c: Sheet in [_records, _arms, _medals]:
		right.add_child(c)

func open() -> void:
	var i := 0
	for c: Sheet in [_board, _records, _arms, _medals]:
		Motion.enter(c, 0.03 + 0.04 * i, Vector2(-26, 0) if i == 0 else Vector2(0, 20))
		c.play_in(0.05 + 0.04 * i)
		i += 1
	grab_focus.call_deferred()

## A panel of the page: `t` runs from 0 to 1 when the page opens, and its numbers run with it.
class Sheet extends Control:
	var t := 1.0:
		set(v):
			t = v
			queue_redraw()
	var _glass := Glass.make(0, 0.80, 18.0)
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
		UIData.draw_fit(self, "stencil", Vector2(0, 236), Motion.scramble(str(l["title"]).to_upper(), t), 58, UI.TEXT, w, HORIZONTAL_ALIGNMENT_CENTER)
		var n := 32
		var cell := (w - 40.0) / n
		var on := UIData.level_share(l) * n * t
		for i in n:
			draw_rect(Rect2(20 + i * cell, 252, cell - 3.0, 12), UI.ACCENT if on >= i + 0.5 else Color(1, 1, 1, 0.12))
		UI.draw_text(self, "num", Vector2(20, 285), "%d / %d XP" % [int(int(l["into"]) * t), int(l["need"])], 17, UI.TEXT)
		UI.draw_text(self, "cond", Vector2(0, 285), "LEVEL %d" % mini(int(l["level"]) + 1, UIData.max_level()), 15, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
		_next(l, 300.0, w)
		var ranks := UIData.max_level() / 10 # ten levels to a name
		var step := (size.y - 456.0) / ranks
		for i in ranks:
			var y := 456.0 + i * step
			var here: bool = i == int(l["tier"])
			var a := 1.0 if i <= int(l["tier"]) else 0.42
			a *= clampf(t * 3.0 - i * 0.25, 0.0, 1.0)
			if here:
				UI.draw_fade(self, Rect2(1, y + 1, w - 2, step - 1), Color(UI.ACCENT, 0.20), false)
				draw_rect(Rect2(1, y + 1, 4, step - 1), UI.ACCENT)
			Badges.draw_tier(self, i, Vector2(44, y + step * 0.5), step * 0.38, a)
			UI.draw_text(self, "head", Vector2(80, y + step * 0.5 + 8), str(Badges.TIERS[i][1]).to_upper(), 23, Color(UI.TEXT, a))
			UI.draw_num(self, "num", Vector2(0, y + step * 0.5 + 7), str(i * 10 + 1), 20, Color(UI.TEXT if here else UI.MUTED, a), HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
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
		UI.draw_text(self, "head", Vector2(x, y + 31), "BUTTERFLY", 23, UI.TEXT)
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
		cw = size.x / small.size()
		for k in small.size():
			var x := cw * k + 22.0
			UI.draw_text(self, "cond", Vector2(x, 143), small[k][0], 14, UI.MUTED)
			UI.draw_text(self, "num", Vector2(x, 145), small[k][1], 23, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, cw - 40)

# ------------------------------------------------------------------ the weapons: their levels, and what each level opens
class Arms extends Sheet:
	func _init() -> void:
		super()
		custom_minimum_size.y = 252
	func _draw() -> void:
		var ids: Array = WeaponDB.WEAPONS.keys()
		var rows := ceili(ids.size() / 6.0)
		var cols := ceili(ids.size() / float(rows))
		var cw := size.x / cols
		var h := size.y / rows
		var best := UI.most_used()
		for i in ids.size():
			var id: String = ids[i]
			var x := cw * (i % cols)
			var y := h * (i / cols)
			if i >= cols:
				draw_rect(Rect2(x + 1, y, cw - 2, UI.hair), UI.LINE)
			var lit := 1.15 if id == best else 0.95
			PageLoadout.draw_fit(self, UIData.pic(id, UIData.skin(id)), Rect2(x + 14, y + 19, cw - 28, h - 92), Color(lit, lit, lit, t))
			if UIData.slot_of(id) != "melee":
				var level := UIData.weapon_level(id)
				UI.draw_text(self, "cond", Vector2(x + 16, y + 18), "LVL %d" % level, 13, UI.ACCENT if level > 0 else UI.MUTED)
			UIData.draw_fit(self, "head", Vector2(x + 16, y + h - 55), UIData.gun_name(id), 20, UI.TEXT, cw - 74)
			UI.draw_num(self, "num", Vector2(x, y + h - 55), str(int(UIData.kills(id) * t)), 21, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, cw - 16)
			UIData.draw_notches(self, Rect2(x + 16, y + h - 45, cw - 32, 5), id, t, 26.0)
			var steps := UI.mastery_steps(id)
			for k in steps.size(): # a mark for each finish that is yours
				if UIData.skin_open(id, steps[k][0]):
					Icons.put(self, "slant", Rect2(x + cw - 24 - 9.0 * (steps.size() - 1 - k), y + 7, 8, 14), (UI.FINISH_COLORS[steps[k][0]] as Color).lightened(0.12))

# ------------------------------------------------------------------ all of them, the ones you have in metal
class Medals extends Sheet:
	func _draw() -> void:
		var p := UI.profile()
		var medals: Dictionary = p.get("medals", {})
		var tiers: Dictionary = p.get("milestones", {})
		var ids: Array = Badges.MEDALS.keys()
		var cols := ceili(ids.size() / 2.0)
		var more := ceili(Badges.TIERS.size() / 2.0)
		var cw := (size.x - 28.0) / (cols + more)
		var rh := (size.y - 46.0) / 2.0
		var split := cw * cols
		UI.draw_text(self, "cond", Vector2(20, 28), "MEDALS", 15, UI.MUTED)
		UI.draw_text(self, "cond", Vector2(split + 34, 28), "IN ONE LIFE", 15, UI.MUTED)
		draw_rect(Rect2(split + 14, 14, UI.hair, size.y - 28), UI.LINE)
		for i in ids.size():
			_one(Vector2(cw * (i % cols), 40 + rh * (i / cols)), cw, rh, i, int(medals.get(ids[i], 0)), Badges.medal_name(ids[i]), func(c: Vector2, s: float, a: float) -> void: Badges.draw_medal(self, ids[i], c, s, a))
		for i in Badges.TIERS.size():
			_one(Vector2(split + 28 + cw * (i % more), 40 + rh * (i / more)), cw, rh, i + 4, int(tiers.get(Badges.TIERS[i][0], 0)), str(Badges.TIERS[i][1]), func(c: Vector2, s: float, a: float) -> void: Badges.draw_tier(self, i, c, s, a))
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
