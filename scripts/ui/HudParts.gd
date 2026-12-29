class_name HudParts
extends RefCounted
## The pieces of the in-play HUD: the suit's own display. Panels are solid at the edge of the screen and gone towards
## the middle, under one bright line. Each part paints itself and repaints only when what it shows has changed.

const SHADE := Color(0.022, 0.025, 0.030, 0.88)
const EDGE := Color(0.95, 0.94, 0.90, 0.42)
const OFF := Color(0.95, 0.94, 0.90, 0.17)

static func local() -> Dictionary:
	return MatchManager.combatants.get(MatchManager.local_id, {})

## The closing safe area, or {} when there is none.
static func zone() -> Dictionary:
	var z: Dictionary = MatchManager.safe_zone
	return z if z.get("active", false) else {}

static func zone_clock() -> String:
	var z := zone()
	return UI.clock(float(z.get("closes_in", 0.0))) if not z.is_empty() else ""

## A heart in two knocks, 0 to 1.
static func knock(t: float) -> float:
	var p := fposmod(t, 1.0)
	return exp(-pow((p - 0.12) / 0.06, 2.0)) + 0.6 * exp(-pow((p - 0.34) / 0.07, 2.0))

# ------------------------------------------------------------------ score, clock, who is alive
class Top extends Control:
	const HALF := 66.0 # half the clock's plate at the top; it narrows downwards
	const TALL := 56.0
	var lost := false # the host has gone quiet
	var _key := []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func refresh() -> void:
		var bomb := MatchManager.phase == "bomb_planted"
		var t: float = MatchManager.bomb_timer if bomb else MatchManager.phase_timer
		var alive := 0
		for c: Dictionary in MatchManager.combatants.values():
			alive = alive * 2 + int(c["alive"])
		var k := [roundi(t * 10.0) if bomb and t < 10.0 else ceili(t), MatchManager.phase, MatchManager.score_attack, MatchManager.score_defense, MatchManager.round_number, alive, MatchManager.bomb_carrier_id, HudParts.local().get("kills", 0), ceili(HudParts.zone().get("closes_in", 0.0)), lost]
		if k != _key:
			_key = k
			queue_redraw()

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	func _paint() -> void:
		var cx := size.x * 0.5
		var bomb := MatchManager.phase == "bomb_planted"
		var t: float = MatchManager.bomb_timer if bomb else MatchManager.phase_timer
		var urgent := bomb or (MatchManager.phase in ["buy", "live"] and t <= 10.0 and MatchManager.mode == "snd") or (MatchManager.mode == "ffa" and MatchManager.phase == "buy" and t <= 5.0)
		if UI.solo():
			_solo(cx)
		elif not UI.freeplay():
			_teams(cx)
		# the clock's plate
		UI.fill(self, Rect2(cx - HALF + 16, 0, HALF * 2.0 - 32, TALL), HudParts.SHADE)
		Icons.put(self, "wedge", Rect2(cx - HALF, 0, 16, TALL), HudParts.SHADE)
		Icons.put(self, "wedge", Rect2(cx + HALF - 16, 0, 16, TALL), HudParts.SHADE, true)
		UI.fill(self, Rect2(cx - HALF, 0, HALF * 2.0, UI.hair), HudParts.EDGE)
		if UI.freeplay():
			UI.draw_text(self, "head", Vector2(cx - HALF, 38), "FREE PLAY", 24, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, HALF * 2.0)
			return
		var txt := ("%.1f" % maxf(0.0, t)) if bomb and t < 10.0 else UI.clock(t)
		var zone := HudParts.zone_clock()
		var target := MatchManager.is_ffa() and not UI.oitc() and MatchManager.phase != "buy" # no clock runs: the kills it takes, or the ash while it closes in
		if target:
			txt = zone if zone != "" else str(int(MatchManager.config["ffa_kills"]))
		var col := UI.DANGER if urgent or (target and zone != "") else UI.TEXT
		if bomb:
			Icons.draw(self, "bomb", Vector2(cx - HALF + 14, 24), 17, UI.DANGER)
			UI.draw_num(self, "num", Vector2(cx - HALF + 14, 38), txt, 40, col, HORIZONTAL_ALIGNMENT_CENTER, HALF * 2.0)
		else:
			UI.draw_num(self, "num", Vector2(cx - HALF, 38), txt, 40, col, HORIZONTAL_ALIGNMENT_CENTER, HALF * 2.0)
		var total := 1.0
		var sub := "ROUND %d" % MatchManager.round_number
		if UI.oitc():
			sub = "LAST ALIVE"
		elif target:
			sub = "ZONE" if zone != "" else "FIRST TO"
		else:
			match MatchManager.phase:
				"buy":
					if MatchManager.mode == "ffa":
						total = maxf(1.0, float(MatchManager.config.get("ffa_prep_time", 15.0)))
						sub = "STARTING"
					else:
						total = float(MatchManager.config["buy_time"])
						sub = "BUY"
				"live": total = float(MatchManager.config["round_time"])
				"bomb_planted":
					total = float(MatchManager.config["bomb_fuse"])
					sub = "BOMB " + MatchManager.bomb_site_name
		if lost:
			sub = "NO SIGNAL"
		UI.draw_text(self, "cond", Vector2(cx - HALF, 52), sub, 12, UI.DANGER if (bomb or zone != "" or lost) else UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER, HALF * 2.0)
		if MatchManager.mode == "snd" or (MatchManager.mode == "ffa" and MatchManager.phase == "buy"):
			var f := clampf(t / total, 0.0, 1.0) * (HALF - 16.0)
			UI.fill(self, Rect2(cx - HALF + 16, TALL, HALF * 2.0 - 32, 2), HudParts.OFF)
			UI.fill(self, Rect2(cx - f, TALL, f * 2.0, 2), col if urgent else UI.ACCENT)

	## One side's wing: the score by the clock, then a leaning bar for each player.
	func _teams(cx: float) -> void:
		var me := HudParts.local()
		var mine: String = me.get("team", "")
		for side: Array in [["attack", -1.0, MatchManager.score_attack], ["defense", 1.0, MatchManager.score_defense]]:
			var col := UI.team_color(side[0])
			var dir: float = side[1]
			var left := dir < 0.0
			var wing := 226.0
			var x := cx - HALF - wing if left else cx + HALF
			UI.draw_fade(self, Rect2(x, 0, wing, 44), HudParts.SHADE, left)
			UI.draw_fade(self, Rect2(x, 0, wing, 1), HudParts.EDGE, left)
			UI.draw_fade(self, Rect2(x, 42, wing, 3 if side[0] == mine else 1), col, left)
			UI.draw_text(self, "num", Vector2(cx + dir * 100.0 - 40, 37), str(side[2]), 40, col, HORIZONTAL_ALIGNMENT_CENTER, 80)
			var list: Array = MatchManager.combatants.values().filter(func(c: Dictionary) -> bool: return c["team"] == side[0])
			list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["alive"]) > int(b["alive"]))
			for i in list.size():
				var c: Dictionary = list[i]
				var px := cx + dir * (138.0 + i * 16.0) - 7.0
				var carrier: bool = c["id"] == MatchManager.bomb_carrier_id and MatchManager.bomb_state == "carried" and mine == "attack"
				Icons.put(self, "slant", Rect2(px, 10, 14, 23), (UI.ACCENT if carrier else col) if c["alive"] else HudParts.OFF, left)
				if c["id"] == MatchManager.local_id:
					UI.fill(self, Rect2(px + 2, 36, 10, 2), UI.TEXT)

	## Every player for themselves: you at the left, who leads at the right.
	func _solo(cx: float) -> void:
		var ranked := MatchManager.get_ranked_scoreboard()
		var lead: Dictionary = ranked[0] if not ranked.is_empty() else {"name": "-", "kills": 0, "id": ""}
		var place := 1
		for i in ranked.size():
			if ranked[i]["id"] == MatchManager.local_id:
				place = i + 1
		var right := ["LEADER  %s" % str(lead["name"]).to_upper(), str(int(lead["kills"]))]
		if UI.oitc():
			var left := 0
			for c: Dictionary in MatchManager.combatants.values():
				if int(c.get("lives", 1 if c["alive"] else 0)) > 0:
					left += 1
			right = ["ALIVE", str(left)]
		for w: Array in [[true, "YOU  #%d" % place, str(int(HudParts.local().get("kills", 0))), UI.ACCENT], [false, right[0], right[1], UI.TEXT]]:
			var x := cx - HALF - 226.0 if w[0] else cx + HALF
			UI.draw_fade(self, Rect2(x, 0, 226, 44), HudParts.SHADE, w[0])
			UI.draw_fade(self, Rect2(x, 0, 226, 1), HudParts.EDGE, w[0])
			var nx := cx - HALF - 14.0 - 80.0 if w[0] else cx + HALF + 14.0
			UI.draw_text(self, "num", Vector2(nx, 37), w[2], 40, w[3], HORIZONTAL_ALIGNMENT_RIGHT if w[0] else HORIZONTAL_ALIGNMENT_LEFT, 80)
			UI.draw_text(self, "cond", Vector2(cx - HALF - 226 if w[0] else cx + HALF + 74, 29), w[1], 12, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT if w[0] else HORIZONTAL_ALIGNMENT_LEFT, 226 - 74)

# ------------------------------------------------------------------ minimap: the plan as lines, turning under you
class Radar extends Control:
	const RANGE_M := 40.0
	var map: UIMap:
		set(v):
			map = v
			if v != null and v.plan != null:
				_glass.set_shader_parameter("plan", v.plan)
				_glass.set_shader_parameter("plan_m", v.plan.get_size() / UIMap.PX_PER_M)
	var origin := Vector3.ZERO
	var heading := 0.0
	var callout := ""
	var objective := ""
	var objective_a := 0.0:
		set(v):
			objective_a = v
			queue_redraw()
	var build := 1.0:
		set(v):
			build = v
			_plan.set_instance_shader_parameter(&"build", v)
	var _plan := ColorRect.new()
	var _glass: ShaderMaterial = UI.surface("radar")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plan.material = _glass
		_plan.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plan.show_behind_parent = true
		add_child(_plan)
		UI.full(_plan)

	func follow(p_origin: Vector3, p_heading: float) -> void:
		origin = p_origin
		heading = p_heading
		if map != null:
			_plan.set_instance_shader_parameter(&"at", map.to_plan(origin) / UIMap.PX_PER_M)
		_plan.set_instance_shader_parameter(&"turn", deg_to_rad(heading))
		queue_redraw()

	func _to_local(world: Vector3, c: Vector2, ppm: float) -> Vector2:
		return c + Vector2(world.x - origin.x, world.z - origin.z).rotated(-deg_to_rad(heading)) * ppm

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	static func _held(p: Vector2, box: Rect2) -> Vector2:
		return p.clamp(box.position, box.end)

	func _paint() -> void:
		var c := size * 0.5
		var ppm := (size.x * 0.5) / RANGE_M
		var inner := Rect2(Vector2.ZERO, size).grow(-18)
		# the bearings on the rim, your own under the map
		for i in 4:
			var d := Vector2.UP.rotated(deg_to_rad(i * 90.0 - heading))
			var at := c + d * (size.x * 0.5 - 17.0) / maxf(absf(d.x), absf(d.y))
			UI.fill(self, Rect2(at.x - 7, at.y - 8, 14, 16), HudParts.SHADE)
			UI.draw_text(self, "cond", at + Vector2(-10, 5), "NESW"[i], 13, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 20)
		UI.fill(self, Rect2(c.x - 1.5, 0, 3, 8), UI.ACCENT)
		if map != null and MatchManager.mode == "snd":
			for s: Dictionary in map.sites:
				var q := _held(_to_local(s["center"], c, ppm), inner)
				var planted: bool = MatchManager.bomb_state == "planted" and MatchManager.bomb_site_name == s["id"]
				var col := UI.DANGER if planted else UI.ACCENT
				Icons.draw(self, "diamond", q - Vector2(11, 0), 22, Color(HudParts.SHADE, 0.95))
				Icons.draw(self, "diamond_o", q - Vector2(11, 0), 22, col)
				UI.draw_text(self, "cond", q + Vector2(-9, 5), s["id"], 13, col, HORIZONTAL_ALIGNMENT_CENTER, 18)
		var me := HudParts.local()
		var my_team: String = me.get("team", "")
		var intel: bool = me.get("active_streak", "") in ["kite", "eyrie"]
		for cb: Dictionary in MatchManager.combatants.values():
			if cb["id"] == MatchManager.local_id or not cb["alive"] or not is_instance_valid(cb["node"]):
				continue
			var friend: bool = not UI.solo() and cb["team"] == my_team
			if not friend and not intel:
				continue
			var p := _to_local((cb["node"] as Node3D).global_position, c, ppm)
			if not friend and not inner.has_point(p):
				continue
			p = _held(p, inner)
			if friend:
				Icons.draw(self, "dot", p - Vector2(5, 0), 10, Color(HudParts.SHADE, 0.9))
				Icons.draw(self, "dot", p - Vector2(3.5, 0), 7, UI.team_color(my_team))
				if cb["id"] == MatchManager.bomb_carrier_id and MatchManager.bomb_state == "carried":
					Icons.draw(self, "ring", p - Vector2(7, 0), 14, UI.ACCENT)
			else:
				Icons.draw(self, "glow", p - Vector2(12, 0), 24, Color(UI.DANGER, 0.7))
				UI.fill(self, Rect2(p - Vector2(3.5, 3.5), Vector2(7, 7)), UI.DANGER)
		var z := HudParts.zone()
		if not z.is_empty():
			var zc: Vector3 = z.get("center", Vector3.ZERO)
			var zr := float(z.get("radius", 0.0))
			var zp := _to_local(zc, c, ppm)
			var dash := maxi(24, int(zr * ppm * 0.5))
			for i in range(0, dash, 2):
				var from := zp + Vector2.from_angle(TAU * i / dash) * zr * ppm
				var to := zp + Vector2.from_angle(TAU * (i + 1) / dash) * zr * ppm
				if inner.has_point(from) and inner.has_point(to):
					draw_line(from, to, Color(UI.TEXT, 0.9), 1.5)
			if Vector2(origin.x - zc.x, origin.z - zc.z).length() > zr:
				UI.outline(self, Rect2(Vector2.ZERO, size).grow(-1.5), UI.DANGER, 3.0)
		if MatchManager.bomb_state in ["planted", "dropped"]:
			var bp := _held(_to_local(MatchManager.bomb_position, c, ppm), inner)
			Icons.draw(self, "bomb", bp - Vector2(8, 0), 12, UI.DANGER if MatchManager.bomb_state == "planted" else UI.ACCENT)
		Icons.draw(self, "glow", c - Vector2(16, 0), 32, Color(UI.TEXT, 0.25))
		Icons.draw(self, "arrow", c - Vector2(7, 0), 14, UI.TEXT)
		# under it: where you stand, and once, what to do
		var y := size.y + 20.0
		UI.draw_fade(self, Rect2(0, y - 18, size.x, 24), Color(HudParts.SHADE, 0.72), false)
		if callout != "":
			UI.fill(self, Rect2(0, y - 12, 3, 13), UI.TEXT)
			UI.draw_text_sh(self, "cond", Vector2(10, y), callout, 15, UI.TEXT)
		UI.draw_text_sh(self, "cond", Vector2(size.x - 40, y), "%03d" % posmod(roundi(heading), 360), 15, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 40)
		if objective != "" and objective_a > 0.0:
			UI.draw_fade(self, Rect2(0, y + 6, size.x, 24), Color(HudParts.SHADE, 0.92 * objective_a), false)
			UI.fill(self, Rect2(0, y + 11, 3, 14), Color(UI.ACCENT, objective_a))
			UI.draw_text_sh(self, "cond", Vector2(10, y + 24), objective, 17, Color(UI.ACCENT_HI, objective_a))

# ------------------------------------------------------------------ health, armour, cash
class Vitals extends Control:
	const CELLS := 10
	var hp := 100
	var armor := 0
	var cash := 0
	var show_cash := true
	var bomb := false
	var kit := false
	var lives := -1 # one in the chamber: lives left, shown where the cash is
	var boot := 1.0: # 0 to 1 at spawn: the numbers run up
		set(v):
			boot = v
			queue_redraw()
	var _trail := 100.0
	var _gains: Array = [] # [{amount, age, bonus}]
	var _known := false
	var _pulse := 0.0
	var _bonus := 0
	var _bonus_t := 0.0
	var _heart := ColorRect.new()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_heart.material = UI.surface("pulse")
		_heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_heart)
		_heart.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_heart.offset_left = 122
		_heart.offset_right = 306
		_heart.offset_top = -82
		_heart.offset_bottom = -44

	## The trick part of the kill reward just paid (or about to be): shown beside the amount.
	func bonus(amount: int) -> void:
		if not _gains.is_empty() and float(_gains[0]["age"]) < 0.4 and int(_gains[0]["amount"]) > amount:
			_gains[0]["bonus"] = amount
		else:
			_bonus = amount
			_bonus_t = 0.4

	func set_state(p_hp: int, p_armor: int, p_cash: int, p_show_cash: bool, p_bomb: bool, p_kit: bool, p_lives: int = -1) -> void:
		if _known and p_hp == hp and p_armor == armor and p_cash == cash and p_show_cash == show_cash and p_bomb == bomb and p_kit == kit and p_lives == lives:
			return
		if p_cash != cash and _known and p_cash >= 0 and cash >= 0:
			var take := _bonus if (_bonus_t > 0.0 and p_cash - cash > _bonus) else 0
			_gains.push_front({"amount": p_cash - cash, "age": 0.0, "bonus": take})
			if take > 0:
				_bonus_t = 0.0
			if _gains.size() > 3:
				_gains.pop_back()
		if p_hp > hp:
			_trail = p_hp
		hp = p_hp; armor = p_armor; cash = p_cash; show_cash = p_show_cash; bomb = p_bomb; kit = p_kit; lives = p_lives
		_known = true
		_heart.set_instance_shader_parameter(&"level", clampf(hp / 100.0, 0.0, 1.0))
		_heart.set_instance_shader_parameter(&"ink", UI.raw(UI.DANGER if hp <= 30 else UI.TEXT))
		queue_redraw()

	func tick(delta: float) -> void:
		_bonus_t = maxf(0.0, _bonus_t - delta)
		if _gains.is_empty() and _trail <= hp and (hp > 30 or hp <= 0):
			return
		if _trail > hp:
			_trail = maxf(float(hp), _trail - delta * 60.0)
		for g: Dictionary in _gains:
			g["age"] += delta
		_gains = _gains.filter(func(g: Dictionary) -> bool: return g["age"] < 2.4)
		_pulse += delta
		queue_redraw()

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	func _paint() -> void:
		var h := size.y
		var low := hp <= 30
		UI.draw_fade(self, Rect2(-72, h - 92, 640, 160), HudParts.SHADE, false)
		UI.draw_fade(self, Rect2(-72, h - 92, 560, 1), HudParts.EDGE, false)
		var col := UI.TEXT
		if low:
			col = UI.DANGER.lerp(UI.TEXT, clampf(HudParts.knock(_pulse * 1.6), 0.0, 1.0)) if hp > 0 else UI.DANGER
		UI.draw_num(self, "digit", Vector2(-2, h - 14), str(int(hp * boot)), 78, col)
		UI.draw_text(self, "cond", Vector2(312, h - 57), str(int(lerpf(168.0, 74.0, clampf(hp / 100.0, 0.0, 1.0)))) if hp > 0 else "0", 15, Color(col, 0.6))
		var bx := 122.0
		var cell := 18.4
		for i in CELLS:
			var r := Rect2(bx + i * cell, h - 34, cell - 3.4, 14)
			UI.fill(self, r, HudParts.OFF)
			var full := clampf((hp * boot - i * 10.0) / 10.0, 0.0, 1.0)
			var was := clampf((_trail * boot - i * 10.0) / 10.0, 0.0, 1.0)
			if was > full:
				UI.fill(self, Rect2(r.position, Vector2(r.size.x * was, 14)), Color(UI.TEXT, 0.4) if low else Color(UI.DANGER, 0.8))
			if full > 0.0:
				UI.fill(self, Rect2(r.position, Vector2(r.size.x * full, 14)), col)
		if armor > 0:
			UI.fill(self, Rect2(bx, h - 15, cell * CELLS - 3.4, 3), HudParts.OFF)
			UI.fill(self, Rect2(bx, h - 15, (cell * CELLS - 3.4) * armor / 100.0, 3), UI.TILE)
		# over the line: cash (or the lives left), then what you carry
		var y := h - 106.0
		var x := 0.0
		if lives >= 0:
			for i in 3:
				Icons.put(self, "slant", Rect2(i * 20.0, y - 22, 16, 26), UI.TEXT if i < lives else HudParts.OFF)
			x = 72.0
		elif show_cash:
			var money := UI.money(int(cash * boot)) if cash >= 0 else "∞"
			x = UI.text_w("num", money, 32) + 18.0
			UI.draw_fade(self, Rect2(-72, y - 28, x + 116, 42), HudParts.SHADE, false)
			UI.draw_text_sh(self, "num", Vector2(0, y), money, 32, UI.ACCENT)
			for i in _gains.size():
				var g: Dictionary = _gains[i]
				var a := clampf(2.4 - float(g["age"]), 0.0, 1.0) * clampf(float(g["age"]) * 10.0, 0.0, 1.0)
				var extra: int = g.get("bonus", 0)
				var amount: int = int(g["amount"]) - extra
				var gy := y - 36.0 - i * 26.0 - minf(float(g["age"]), 0.2) * 40.0 + 8.0
				var base := ("+" if amount > 0 else "-") + UI.money(absi(amount))
				UI.draw_fade(self, Rect2(-72, gy - 21, 200, 26), Color(HudParts.SHADE, HudParts.SHADE.a * a), false)
				UI.draw_text_sh(self, "num", Vector2(0, gy), base, 24, Color(UI.ACCENT if amount > 0 else UI.MUTED, a))
				if extra > 0:
					UI.draw_text_sh(self, "num", Vector2(UI.text_w("num", base, 24) + 9, gy), "+" + UI.money(extra), 24, Color(UI.TEXT, a))
		for b: String in ["BOMB", "KIT"]:
			if not (bomb if b == "BOMB" else kit):
				continue
			var wide := UI.text_w("cond", b, 14) + 40.0
			var ink := UI.ACCENT if b == "BOMB" else UI.TEXT
			UI.fill(self, Rect2(x, y - 21, wide, 24), HudParts.SHADE)
			UI.fill(self, Rect2(x, y - 21, 3, 24), ink)
			Icons.draw(self, "bomb" if b == "BOMB" else "defuse_kit", Vector2(x + 10, y - 9), 14, ink)
			UI.draw_text(self, "cond", Vector2(x + 33, y - 4), b, 14, ink)
			x += wide + 6

# ------------------------------------------------------------------ ammunition, weapons, throwables, streaks
class Weapon extends Control:
	const SEGMENTS := 8
	var s: Dictionary = {}
	var streak_score := 0
	var theirs := false # a team-mate's, seen through their eyes: their rounds, not your throwables and streaks
	var boot := 1.0:
		set(v):
			boot = v
			queue_redraw()
	var _key := []
	var _put_away: Array = [] # the guns that are not in the hand: [key, weapon id, rounds in it]
	var _clock := 0.0
	var _fresh: Dictionary = {} # streak id -> seconds since it became ready

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_state(state: Dictionary, p_streak_score: int, p_theirs: bool) -> void:
		s = state
		streak_score = p_streak_score
		theirs = p_theirs
		_put_away.clear()
		var me := HudParts.local()
		if not theirs and not me.is_empty():
			for slot: Array in [["secondary", "weapon_secondary"], ["primary", "weapon_primary"]]:
				var gun: String = me[slot[0] + "_weapon"]
				if gun != "" and (me["active_slot"] != slot[0] or UI.throwable(s) != ""):
					_put_away.append([slot[1], gun, int(MatchManager.rounds(me, slot[0])[0])])
		var k := [theirs, str(_put_away), s["weapon_id"], s["ammo_mag"], s["ammo_reserve"], s["reloading"], s.get("mollies", 0), s["flashes"], s["smokes"], s["ready_streak"], s["active_streak"], streak_score, MatchManager.mode, s.get("throwable", ""), s["charge"] > 0.0]
		if k != _key:
			var ready: String = s["ready_streak"]
			if not _key.is_empty() and ready != "" and _key[9] != ready:
				_fresh[ready] = 0.0
			_key = k
			queue_redraw()

	## Seconds since a streak came ready.
	func fresh() -> float:
		return _fresh.values().min() if not _fresh.is_empty() else 9.0

	## Repaints while something moves: a reload, a streak that has just come ready, an empty magazine.
	func tick(delta: float) -> void:
		_clock += delta
		for id: String in _fresh.keys():
			_fresh[id] += delta
			if _fresh[id] > 1.2:
				_fresh.erase(id)
		if not s.is_empty() and (s["reloading"] or not _fresh.is_empty() or (s["ammo_mag"] == 0 and s["weapon_id"] != "knife")):
			queue_redraw()

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	func _paint() -> void:
		if s.is_empty():
			return
		var w := size.x
		var h := size.y
		var knife: bool = s["weapon_id"] == "knife"
		var thr := UI.throwable(s) # the grenade in the hand, "" = none
		var counts := {"flash": int(s["flashes"]), "smoke": int(s["smokes"]), "molly": int(s.get("mollies", 0))}
		var keys := {"flash": "grenade_flash", "smoke": "grenade_smoke", "molly": UI.MOLLY_ACTION}
		var mag: int = s["ammo_mag"]
		var mag_max: int = maxi(1, s["ammo_max"])
		var low: bool = not knife and thr == "" and mag <= maxi(mini(1, mag_max - 1), mag_max / 3)
		var loading: bool = s["reloading"]
		var chamber := UI.oitc()
		UI.draw_fade(self, Rect2(w - 568, h - 92, 640, 160), HudParts.SHADE, true)
		UI.draw_fade(self, Rect2(w - 488, h - 92, 560, 1), HudParts.EDGE, true)
		# the number
		var col := UI.TEXT
		if low:
			col = UI.ACCENT if mag > 0 or loading else UI.DANGER.lerp(UI.TEXT, 0.35 + 0.35 * sin(_clock * 14.0))
		var tail := 86.0 # room for the reserve at the right
		if thr != "":
			UI.draw_text(self, "digit", Vector2(w - 200, h - 14), str(counts[thr]), 78, UI.DANGER if counts[thr] == 0 else UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 200)
		elif chamber:
			UI.draw_text(self, "digit", Vector2(w - 200, h - 14), str(mag + int(s["ammo_reserve"])), 78, UI.DANGER if mag + int(s["ammo_reserve"]) == 0 else UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 200)
		elif not knife:
			UI.draw_num(self, "digit", Vector2(w - tail - 160, h - 14), str(int(ceilf(mag * boot))), 78, col, HORIZONTAL_ALIGNMENT_RIGHT, 160)
			Icons.put(self, "slant", Rect2(w - tail + 6, h - 66, 9, 50), HudParts.OFF)
			var inf := MatchManager.mode == "ffa"
			UI.draw_num(self, "num", Vector2(w - tail + 24, h - 16), "INF" if inf else str(int(s["ammo_reserve"])), 30 if inf else 36, UI.MUTED)
			if low and not loading and int(s["ammo_reserve"]) > 0:
				UI.fill(self, Rect2(w - tail + 24, h - 68, 20, 20), UI.ACCENT)
				UI.draw_text(self, "cond", Vector2(w - tail + 24, h - 53), UI.action_key("reload"), 14, UI.ON_ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 20)
			# the rounds in it, the next one at the right
			var step := minf(15.0, 150.0 / mag_max)
			var span := step * mag_max
			var single: bool = s["reload_stage"] != "" or mag_max == 1 # rounds go in one at a time: the next one blinks
			var spend: int = mag - int(WeaponDB.get_spec(s["weapon_id"]).get("charged", {}).get("cells", 0)) if s["charge"] > 0.0 else mag
			for i in mag_max:
				var lit := i < int(ceilf(mag * boot))
				var sweep: bool = loading and (i == mag and fmod(_clock, 0.2) < 0.1 if single else i == int(_clock * 26.0) % mag_max)
				UI.fill(self, Rect2(w - tail - span + i * step, h - 8, step - 3.0, 5), UI.TEXT if sweep else ((UI.ACCENT if i >= spend else col) if lit else HudParts.OFF))
		# throwables: the key, the picture, how many
		if not UI.solo() and not theirs:
			var i := 0
			for id: String in UI.THROWABLES:
				var n: int = counts[id]
				var r := Rect2(w - 368 + i * 46.0, h - 68, 42, 52)
				var on := id == thr
				var ink := UI.ON_ACCENT if on else (UI.TEXT if n > 0 else Color(UI.TEXT, 0.25))
				UI.fill(self, r, UI.ACCENT if on else (Color(1, 1, 1, 0.07) if n > 0 else Color(1, 1, 1, 0.03)))
				if n > 0 and not on:
					UI.fill(self, Rect2(r.position.x, r.position.y, r.size.x, UI.hair), HudParts.EDGE)
				Icons.draw(self, id, Vector2(r.position.x + 8, r.position.y + 20), 26, ink)
				UI.draw_text(self, "cond", Vector2(r.position.x + 4, r.end.y - 5), UI.action_key(keys[id]), 14, ink)
				for k in 2:
					UI.fill(self, Rect2(r.end.x - 20 + k * 9.0, r.end.y - 13, 6, 6), ink if k < n else Color(ink, ink.a * 0.25))
				i += 1
		# over the line: the weapon in hand and its name, the other slot beside it
		var y := h - 118.0
		var name := str(thr if thr != "" else (s["weapon_name"] if str(s["weapon_name"]) != "" else ("Karambit" if knife else ""))).to_upper()
		UI.draw_fade(self, Rect2(w - 330, y - 18, 402, 44), HudParts.SHADE, true)
		UI.draw_text_sh(self, "head", Vector2(w - 300, y + 9), name, 26, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 300)
		var x := w - UI.text_w("head", name, 26) - 14.0
		var gun: String = s["weapon_id"]
		if thr == "" and Icons.on_sheet(gun):
			var tall := minf(34.0, 122.0 / Icons.width(gun, 1.0))
			x -= Icons.width(gun, tall)
			Icons.draw(self, gun, Vector2(x, y + 1), tall, Color(UI.TEXT, 0.92))
		for g: Array in _put_away: # smaller, with its key and the rounds left in it
			if not Icons.on_sheet(g[1]):
				continue
			var tall := minf(20.0, 66.0 / Icons.width(g[1], 1.0))
			var pw := Icons.width(g[1], tall)
			var left := str(g[2])
			var bw := pw + UI.text_w("cond", left, 14) + 36.0
			x -= bw + 12.0
			UI.fill(self, Rect2(x, y - 12, bw, 24), HudParts.SHADE)
			UI.draw_text(self, "cond", Vector2(x + 7, y + 5), UI.action_key(g[0]), 14, UI.MUTED)
			Icons.draw(self, g[1], Vector2(x + 21, y), tall, Color(UI.TEXT, 0.8))
			UI.draw_text(self, "cond", Vector2(x + 28 + pw, y + 5), left, 14, UI.TEXT if g[2] > 0 else UI.DANGER)
		_streaks(w, h - 146.0)

	## The streaks as a stack that charges: a picture at the edge, its segments filling towards it.
	func _streaks(w: float, y: float) -> void:
		if UI.oitc() or theirs:
			return
		for i in WeaponDB.STREAKS.size():
			var st: Dictionary = WeaponDB.STREAKS[i]
			var prev: int = WeaponDB.STREAKS[i - 1]["score"] if i > 0 else 0
			var ready: bool = s["ready_streak"] == st["id"]
			var active: bool = s["active_streak"] == st["id"]
			var top := y - 40.0 * (i + 1)
			var box := Rect2(w - 38, top, 38, 36)
			var fill := clampf(float(streak_score - prev) / float(int(st["score"]) - prev), 0.0, 1.0)
			var on := ready or active
			var fresh: float = _fresh.get(st["id"], 9.0)
			var pop := 0.0 if Motion.still() else pow(maxf(0.0, 1.0 - fresh / 0.24), 2.0) # it lands from twice its size
			box = box.grow(20.0 * pop)
			if on:
				Icons.put(self, "glow", box.grow(22), Color(UI.ACCENT, 0.45))
			UI.fill(self, box, UI.ACCENT if on else HudParts.SHADE)
			if not on:
				UI.fill(self, Rect2(box.position.x, box.end.y - box.size.y * fill, box.size.x, box.size.y * fill), Color(UI.ACCENT, 0.28))
				UI.fill(self, Rect2(box.position.x, box.position.y, box.size.x, UI.hair), HudParts.EDGE)
			Icons.draw(self, "streak-%s" % st["id"], Vector2(box.position.x + 4, box.get_center().y), 30 + 40.0 * pop, UI.ON_ACCENT if on else Color(UI.TEXT, 0.45 + 0.55 * fill))
			if fresh < 0.35: # it has just come ready: a white blink over it
				UI.fill(self, box, Color(1, 1, 1, 0.9 * (1.0 - fresh / 0.35)))
			if on:
				var word := "ACTIVE" if active else str(st["name"]).to_upper()
				var ww := UI.text_w("head", word, 22)
				var jolt := (randf() - 0.5) * 10.0 * (1.0 - fresh / 0.2) if fresh < 0.2 and not Motion.still() else 0.0
				var kx := box.position.x - 12.0
				if ready:
					kx -= 24.0
					UI.fill(self, Rect2(kx, top + 7, 22, 22), UI.ACCENT)
					UI.draw_text(self, "cond", Vector2(kx, top + 23.5), UI.action_key("streak_use"), 14, UI.ON_ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 22)
					kx -= 10.0
				UI.draw_text_sh(self, "head", Vector2(kx - ww + jolt, top + 26), word, 22, UI.ACCENT)
			elif fill > 0.0 or streak_score >= prev:
				for k in SEGMENTS:
					var at := float(k + 1) / SEGMENTS
					Icons.put(self, "slant", Rect2(box.position.x - 12.0 - (SEGMENTS - k) * 10.0, top + 13, 9, 12), UI.TEXT if fill >= at - 0.001 else Color(HudParts.SHADE, 0.55))

# ------------------------------------------------------------------ exo: two thrusts, two cells
class Thruster extends Control:
	var ratio := 1.0
	var recharging := false
	var unlimited := false
	var _drawn := -1.0
	var _flag := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_state(p_ratio: float, p_recharging: bool, p_unlimited: bool) -> void:
		ratio = p_ratio; recharging = p_recharging; unlimited = p_unlimited
		if absf(ratio - _drawn) > 0.004 or recharging != _flag:
			queue_redraw()

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	func _paint() -> void:
		_drawn = ratio
		_flag = recharging
		var cx := size.x * 0.5
		var idle := ratio >= 0.995 and not unlimited
		var wide := 104.0
		if not idle:
			UI.draw_strip(self, Rect2(cx - wide - 70, 0, (wide + 70) * 2.0, 22), 0.9)
		for i in 2:
			var fill := 1.0 if unlimited else clampf(ratio * 2.0 - i, 0.0, 1.0)
			var x := cx - wide - 3.0 if i == 0 else cx + 3.0
			var col := UI.ACCENT if unlimited else (UI.TEXT if fill >= 1.0 else UI.MUTED)
			UI.fill(self, Rect2(x - 1, 7, wide + 2, 8), Color(HudParts.SHADE, 0.6))
			UI.fill(self, Rect2(x, 8, wide, 6), HudParts.OFF)
			var len := wide * fill
			UI.fill(self, Rect2(x, 8, len, 6), Color(col, 0.55 if idle else 1.0))
			if fill > 0.0 and fill < 1.0:
				UI.fill(self, Rect2(x + len - 2, 5, 3, 12), UI.ACCENT)

# ------------------------------------------------------------------ crosshair, hit marker, where it came from, kill note
class Center extends Control:
	var ads := 0.0
	var scoped := false
	var off := false
	var _hit_t := 0.0
	var _hit_len := 0.2
	var _hit_col := Color.WHITE
	var _arcs: Array = [] # [{pos: Vector3, age}]
	var cam: Camera3D
	var _note := ""
	var _note_t := 0.0
	var _still := false
	var _kind := ""
	var _hit_head := false
	var _hit_wall := false
	var _hollow_t := 0.0
	var breath := -1.0 # air left 0..1 while scoped; under 0 = the match does not say
	var breath_out := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## Called once or twice for the same shot (the player's own signal and the match's): the marks add up.
	func hit(killed: bool, headshot: bool, wallbang: bool = false) -> void:
		var same := _hit_t > 0.0 and _hit_len - _hit_t < 0.06
		_hit_head = headshot or (same and _hit_head)
		_hit_wall = wallbang or (same and _hit_wall)
		_hit_len = 0.45 if (killed or _hit_head) else 0.22
		_hit_t = _hit_len
		_hit_col = UI.DANGER if (killed or _hit_head) else UI.TEXT

	func damage_from(world_pos: Vector3, hollow: bool = false) -> void:
		_arcs.append({"pos": world_pos, "age": 0.0, "hollow": hollow or _hollow_t > 0.0})
		if _arcs.size() > 5:
			_arcs.pop_front()

	## The hit that just landed (or is about to be reported) came through cover.
	func through_cover() -> void:
		if not _arcs.is_empty() and float(_arcs[-1]["age"]) < 0.15:
			_arcs[-1]["hollow"] = true
		else:
			_hollow_t = 0.15

	func set_breath(left: float, out: bool) -> void:
		if absf(left - breath) > 0.004 or out != breath_out:
			breath = left
			breath_out = out
			_still = false

	## A shot that is being held (0 to 1). The ring closes round the middle and turns amber when the strong one is ready.
	var _charge := 0.0
	var _ready_at := 1.0
	func set_charge(v: float, weapon_id: String) -> void:
		if v != _charge:
			_charge = v
			_still = false
			var held: Dictionary = WeaponDB.get_spec(weapon_id).get("charged", {})
			_ready_at = float(held["from"]) / float(held["full"]) if not held.is_empty() else 1.0

	const NOTE_SEC := 1.8
	const MEDAL_SEC := 2.85
	const TIER_SEC := 3.2
	var _medals: Array = [] # [id, seconds left], the rarest three, rarest first; each starts a beat after the one before
	var _tier := -1
	var _tier_t := 0.0
	func medal(id: String) -> void:
		_medals = _medals.filter(func(m: Array) -> bool: return m[0] != id)
		_medals.append([id, MEDAL_SEC])
		_medals.sort_custom(func(a: Array, b: Array) -> bool: return Badges.rank(a[0]) < Badges.rank(b[0]))
		_medals.resize(mini(_medals.size(), 3))
		for i in _medals.size():
			if float(_medals[i][1]) >= MEDAL_SEC: # not on screen yet: they slam in one-two-three
				_medals[i][1] = MEDAL_SEC + i * 0.14
	func milestone(i: int) -> void:
		_tier = i
		_tier_t = TIER_SEC

	func kill_note(points: String) -> void:
		_note = points
		_note_t = NOTE_SEC

	func tick(delta: float) -> void:
		var busy := _hit_t > 0.0 or not _arcs.is_empty() or _note_t > 0.0 or not _medals.is_empty() or _tier_t > 0.0
		_hollow_t = maxf(0.0, _hollow_t - delta)
		if not busy:
			if not _still:
				_still = true
				queue_redraw()
			return
		if _medals.is_empty() and _note_t <= 0.0: # one slot under the clock: the milestone comes after the medals
			_tier_t = maxf(0.0, _tier_t - delta)
		for m: Array in _medals:
			m[1] -= delta
		_medals = _medals.filter(func(m: Array) -> bool: return m[1] > 0.0)
		_hit_t = maxf(0.0, _hit_t - delta)
		_note_t = maxf(0.0, _note_t - delta)
		for a: Dictionary in _arcs:
			a["age"] += delta
		_arcs = _arcs.filter(func(a: Dictionary) -> bool: return a["age"] < 1.5)
		_still = false
		queue_redraw()

	func set_aim(p_ads: float, p_scoped: bool, p_hidden: bool) -> void:
		if absf(p_ads - ads) > 0.01 or p_scoped != scoped or p_hidden != off or UIPrefs.crosshair != _kind:
			ads = p_ads; scoped = p_scoped; off = p_hidden; _kind = UIPrefs.crosshair
			_still = false

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	func _paint() -> void:
		var c := size * 0.5
		# hip mark: small, still, off-white. Rifles have none (the caller passes off for them)
		if not off and not scoped and UIPrefs.crosshair != "off":
			var a := clampf(1.0 - ads * 1.6, 0.0, 1.0)
			if a > 0.0:
				var col := Color(0.95, 0.94, 0.9, a)
				var sh := Color(0, 0, 0, 0.7 * a)
				if UIPrefs.crosshair == "ticks":
					for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
						UI.line(self, c + d * 4.5, c + d * 10.5, sh, 2.5)
						UI.line(self, c + d * 5.0, c + d * 10.0, col, 1.0)
				else:
					Icons.draw(self, "dot", c - Vector2(2.4, 0), 4.8, sh)
					Icons.draw(self, "dot", c - Vector2(1.4, 0), 2.8, col)
		if _charge > 0.0 and not off:
			var full := _charge >= _ready_at
			var half := PI * (1.0 if full else _charge / _ready_at)
			draw_arc(c, 21.0, PI * 0.5 - half, PI * 0.5 + half, 48, Color(0, 0, 0, 0.45), 5.0, true)
			draw_arc(c, 21.0, PI * 0.5 - half, PI * 0.5 + half, 48, UI.ACCENT if full else Color(UI.TEXT, 0.85), 3.0 if full else 1.6, true)
		if _hit_t > 0.0:
			# four strokes strike in from outside, stand, and go; a kill strikes wider and heavier
			var big := _hit_len > 0.3
			var strike := 0.0 if Motion.still() else pow(1.0 - clampf((_hit_len - _hit_t) / 0.08, 0.0, 1.0), 2.0)
			var from := 5.5 + (9.0 if big else 5.0) * strike
			var to := from + (8.0 if big else 5.5)
			var col := Color(_hit_col, clampf(_hit_t / 0.12, 0.0, 1.0))
			var dark := Color(0, 0, 0, 0.75 * col.a)
			for coat: Array in [[dark, 4.8 if big else 4.0, 0.8], [col, 2.4 if big else 1.8, 0.0]]: # the dark edge first: it has to read on a white wall too
				for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
					UI.line(self, c + d * (from - coat[2]), c + d * (to + coat[2]), coat[0], coat[1])
				if _hit_wall: # through cover: a bar across the mark
					UI.line(self, c - Vector2(to + coat[2], 0), c + Vector2(to + coat[2], 0), coat[0], coat[1])
			if _hit_head:
				var tall := 17.0 * (1.0 + 0.6 * strike)
				var at := c + Vector2(-Icons.width("skull", tall) * 0.5, -to - 15.0)
				Icons.draw(self, "skull", at + Vector2(1.4, 1.6), tall, dark)
				Icons.draw(self, "skull", at, tall, col)
		# breath: a thin bar under the centre of the glass, only while it has something to say
		if scoped and breath >= 0.0 and (breath < 0.995 or breath_out):
			var bw := 120.0
			var by := c.y + size.y * 0.385
			draw_rect(Rect2(c.x - bw * 0.5 - 1, by - 1, bw + 2, 5), Color(0, 0, 0, 0.55))
			draw_rect(Rect2(c.x - bw * 0.5, by, bw * clampf(breath, 0.0, 1.0), 3), UI.DANGER if breath_out else UI.TEXT)
		if cam != null and is_instance_valid(cam):
			for arc: Dictionary in _arcs:
				var to: Vector3 = (arc["pos"] as Vector3) - cam.global_position
				var lp := cam.global_transform.basis.inverse() * to
				var ang := atan2(lp.x, -lp.z) - PI * 0.5 # 0 = straight ahead is up
				var a := clampf(1.5 - float(arc["age"]), 0.0, 1.0)
				var rad := minf(size.y * 0.24, 230.0)
				if arc.get("hollow", false):
					# through cover: the outline only
					var hc := Color(UI.DANGER, a * 0.9)
					draw_arc(c, rad - 3.5, ang - 0.26, ang + 0.26, 18, hc, 1.5, true)
					draw_arc(c, rad + 3.5, ang - 0.26, ang + 0.26, 18, hc, 1.5, true)
					for e: float in [ang - 0.26, ang + 0.26]:
						UI.line(self, c + Vector2.from_angle(e) * (rad - 3.5), c + Vector2.from_angle(e) * (rad + 3.5), hc, 1.5, true)
				else:
					draw_arc(c, rad, ang - 0.26, ang + 0.26, 18, Color(UI.DANGER, a * 0.9), 6.0, true)
					draw_arc(c, rad + 8, ang - 0.12, ang + 0.12, 10, Color(UI.DANGER, a * 0.6), 3.0, true)
		_paint_slot(c.x)

	const SLOT := 84.0 # from the top of the screen: under the score bar, over the announcements
	const LAND := 0.14 # seconds a badge takes to slam down

	## What a kill earned, in one slot at the top centre: the points and the rarest medals together, then the milestone.
	## Nothing of it comes near the middle of the screen.
	func _paint_slot(cx: float) -> void:
		if _note_t > 0.0 or not _medals.is_empty():
			var note_w := UI.text_w("num", _note, 42) + 26.0 if _note_t > 0.0 else 0.0
			var each := 118.0
			var left := _note_t
			var strip_age := NOTE_SEC - _note_t if _note_t > 0.0 else 0.0
			for m: Array in _medals:
				left = maxf(left, float(m[1]))
				strip_age = maxf(strip_age, MEDAL_SEC - float(m[1]))
			var w := note_w + _medals.size() * each
			var strip_a := clampf(left / 0.28, 0.0, 1.0)
			var line_k := clampf(strip_age / 0.18, 0.0, 1.0)
			var strip_rect := Rect2(cx - w * 0.5 - 92, SLOT, w + 184, 92)
			UI.draw_strip(self, strip_rect, strip_a)
			var half_line := (w * 0.5 + 48.0) * line_k
			UI.fill(self, Rect2(cx - half_line, SLOT, half_line * 2.0, UI.hair), Color(HudParts.EDGE, 0.55 * strip_a))
			UI.fill(self, Rect2(cx - half_line, SLOT + 91.0, half_line * 2.0, UI.hair), Color(HudParts.EDGE, 0.35 * strip_a))
			var x := cx - w * 0.5
			if note_w > 0.0:
				var ek := exit_k(_note_t)
				var a := ek * clampf((NOTE_SEC - _note_t) / (LAND * 0.55), 0.0, 1.0)
				var s := int(42.0 * fall(NOTE_SEC - _note_t) * lerpf(0.86, 1.0, ek)) # it lands like the medals beside it
				UI.draw_text(self, "num", Vector2(x - 60, SLOT + 42 + drop_y(NOTE_SEC - _note_t) - (1.0 - ek) * 10.0 + s * 0.36), _note, s, Color(UI.ACCENT, a), HORIZONTAL_ALIGNMENT_CENTER, note_w - 26.0 + 120.0)
				x += note_w
			for m: Array in _medals:
				var age: float = MEDAL_SEC - float(m[1])
				if age > 0.0:
					var ek := exit_k(float(m[1]))
					var fade_in := clampf(age / (LAND * 0.55), 0.0, 1.0)
					var a := ek * fade_in
					var tint := Badges.medal_color(m[0])
					var c := Vector2(x + each * 0.5, SLOT + 33.0 + drop_y(age) - (1.0 - ek) * 10.0)
					flare(self, c, age, a, tint)
					Badges.draw_medal(self, m[0], c, 30.0 * fall(age) * lerpf(0.86, 1.0, ek), a)
					glint(self, c, 28.0, age, a)
					var bar_k := clampf((age - LAND * 0.7) / 0.16, 0.0, 1.0)
					if bar_k > 0.0:
						var bw := 38.0 * (1.0 - pow(1.0 - bar_k, 2.0))
						UI.fill(self, Rect2(c.x - bw, SLOT + 66.0 - (1.0 - ek) * 10.0, bw * 2.0, 2.0), Color(tint, 0.9 * a))
					var label_k := clampf((age - LAND * 0.65) / 0.14, 0.0, 1.0)
					if label_k > 0.0:
						var slide_y := (1.0 - pow(label_k, 0.5)) * 8.0
						var label_a := ek * label_k
						UI.draw_text_sh(self, "cond", Vector2(x, SLOT + 82.0 + slide_y - (1.0 - ek) * 10.0), Badges.medal_name(m[0]).to_upper(), 15, Color(UI.TEXT, label_a), HORIZONTAL_ALIGNMENT_CENTER, each)
				x += each
		elif _tier_t > 0.0 and _tier >= 0:
			var age := TIER_SEC - _tier_t
			var ek := exit_k(_tier_t)
			var a := ek * clampf(age / (LAND * 0.55), 0.0, 1.0)
			var tint: Color = Badges.TIERS[_tier][2]
			var title := str(Badges.TIERS[_tier][1]).to_upper()
			var tw := UI.text_w("stencil", title, 46)
			var number := str(Badges.TIERS[_tier][0])
			var w := tw + 100.0 + 24.0 + UI.text_w("num", number, 48)
			var x := cx - w * 0.5
			var dy := drop_y(age) - (1.0 - ek) * 10.0
			UI.draw_strip(self, Rect2(x - 100, SLOT, w + 200, 92), ek)
			var line_k := clampf((age - LAND * 0.5) / 0.18, 0.0, 1.0)
			var half_bar := (w * 0.5 + 24.0) * (1.0 - pow(1.0 - line_k, 2.0))
			UI.fill(self, Rect2(cx - half_bar, SLOT + 84.0 - (1.0 - ek) * 10.0, half_bar * 2.0, 2.0), Color(tint, 0.9 * a))
			var tc := Vector2(x + 42.0, SLOT + 43.0 + dy)
			flare(self, tc, age, a, tint)
			Badges.draw_tier(self, _tier, tc, 37.0 * fall(age) * lerpf(0.86, 1.0, ek), a)
			glint(self, tc, 34.0, age, a)
			UI.draw_text(self, "stencil", Vector2(x + 100, SLOT + 60.0 + dy), Motion.scramble(title, clampf(age / 0.2, 0.0, 1.0)), 46, Color(UI.TEXT, a))
			UI.draw_text(self, "num", Vector2(x + 124 + tw, SLOT + 60.0 + dy), number, 48, Color(UI.ACCENT, a))

	## Black Ops kinetic slam: huge on entry, compresses at impact, rebounds above size, settles tight.
	static func fall(age: float) -> float:
		if age < LAND:
			var u := clampf(age / LAND, 0.0, 1.0)
			return lerpf(2.55, 0.86, u * u * u)
		if age < LAND + 0.10:
			var u := (age - LAND) / 0.10
			return lerpf(0.86, 1.12, 1.0 - pow(1.0 - u, 2.0))
		if age < LAND + 0.22:
			var u := (age - LAND - 0.10) / 0.12
			return lerpf(1.12, 1.0, 1.0 - pow(1.0 - u, 3.0))
		return 1.0

	## Vertical drop into the slot, slightly past zero on impact before settling.
	static func drop_y(age: float) -> float:
		if age < LAND:
			var u := clampf(age / LAND, 0.0, 1.0)
			return lerpf(-28.0, 3.0, u * u)
		if age < LAND + 0.12:
			var u := (age - LAND) / 0.12
			return lerpf(3.0, 0.0, 1.0 - pow(1.0 - u, 2.0))
		return 0.0

	## Smooth exit multiplier over the final 0.28 s.
	static func exit_k(left: float) -> float:
		return clampf(left / 0.28, 0.0, 1.0)

	## Diagonal metallic sheen sweep across the badge face after impact.
	static func glint(ci: CanvasItem, c: Vector2, radius: float, age: float, a: float) -> void:
		var gk := (age - (LAND + 0.18)) / 0.34
		if gk <= 0.0 or gk >= 1.0 or a <= 0.001:
			return
		var cx_off := lerpf(-radius * 1.1, radius * 1.1, gk)
		var hw := radius * 0.24
		var hh := radius * 0.85
		var slant := radius * 0.38
		var col := Color(1.0, 1.0, 1.0, 0.42 * sin(PI * gk) * a)
		ci.draw_colored_polygon(PackedVector2Array([
			c + Vector2(cx_off - hw + slant, -hh),
			c + Vector2(cx_off + hw + slant, -hh),
			c + Vector2(cx_off + hw - slant, hh),
			c + Vector2(cx_off - hw - slant, hh),
		]), col)

	## Impact starburst, expanding shockwave ring, and four diagonal sparks tinted to the medal rarity.
	static func flare(ci: CanvasItem, c: Vector2, age: float, a: float, tint: Color = UI.ACCENT) -> void:
		var dt := age - LAND
		if dt < 0.0 or a <= 0.001:
			return
		var hot := tint.lerp(Color.WHITE, 0.55)
		var k := dt / 0.28
		if k < 1.0:
			var r := lerpf(34.0, 78.0, k)
			Icons.put(ci, "glow", Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), Color(hot, 0.95 * (1.0 - k) * a))
		var rk := dt / 0.34
		if rk < 1.0:
			var ease_out := 1.0 - pow(1.0 - rk, 2.0)
			ci.draw_arc(c, lerpf(20.0, 62.0, ease_out), 0.0, TAU, 40, Color(tint, 0.92 * (1.0 - rk) * a), lerpf(3.4, 0.9, rk), true)
		var sk := dt / 0.26
		if sk < 1.0:
			var se := 1.0 - pow(1.0 - sk, 2.0)
			var r0 := lerpf(22.0, 40.0, se)
			var r1 := lerpf(30.0, 50.0, se)
			var scol := Color(hot, 0.95 * (1.0 - sk) * a)
			for i in 4:
				var ang := PI * 0.25 + float(i) * PI * 0.5
				var dir := Vector2(cos(ang), sin(ang))
				ci.draw_line(c + dir * r0, c + dir * r1, scol, lerpf(2.4, 0.8, sk), true)

# ------------------------------------------------------------------ a few words under the clock
## A round starts, the bomb is planted, a streak is up: lines run out from the middle, the words decode between them.
class Call extends Control:
	var _title := ""
	var _sub := ""
	var _icon := ""
	var _ink := UI.TEXT
	var _age := 0.0
	var _hold := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func say(title: String, sub: String = "", ink: Color = UI.TEXT, hold: float = 2.0, icon: String = "") -> void:
		_title = title
		_sub = sub
		_ink = ink
		_icon = icon
		_hold = hold
		_age = 0.0
		visible = true

	func tick(delta: float) -> void:
		_age += delta
		visible = _age < _hold + 0.4
		if _age < 0.4 or _age > _hold:
			queue_redraw()

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	func _paint() -> void:
		var cx := size.x * 0.5
		var come := 1.0 if Motion.still() else 1.0 - pow(1.0 - clampf(_age / 0.22, 0.0, 1.0), 3.0)
		var a := clampf((_hold + 0.3 - _age) / 0.3, 0.0, 1.0)
		var icon_w := Icons.width(_icon, 34) + 14.0 if _icon != "" else 0.0
		var tw := UI.text_w("stencil", _title, 50) + icon_w
		var half := (tw * 0.5 + 130.0) * come
		var tall := 88.0 if _sub != "" else 68.0
		UI.draw_strip(self, Rect2(cx - half, 0, half * 2.0, tall), a)
		for y: float in [0.0, tall - 1.0]:
			Icons.put(self, "strip", Rect2(cx - half, y, half * 2.0, 1), Color(_ink, 0.8 * a))
		var x := cx - tw * 0.5
		if _icon != "":
			Icons.draw(self, _icon, Vector2(x, 34), 34, Color(_ink, a * come))
		UI.draw_text(self, "stencil", Vector2(x + icon_w, 53), Motion.scramble(_title, clampf(_age / 0.2, 0.0, 1.0)), 50, Color(_ink, a))
		if _sub != "":
			UI.draw_text(self, "cond", Vector2(cx - 300, 76), _sub, 16, Color(UI.TEXT, 0.8 * a * come), HORIZONTAL_ALIGNMENT_CENTER, 600)

# ------------------------------------------------------------------ what the use key does here, and how far it is
class Prompt extends Control:
	const CELLS := 24
	var _key := ""
	var _word := ""
	var _share := -1.0 # under 0 = nothing is running
	var _left := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func set_state(key: String, word: String, share: float = -1.0, left: float = 0.0) -> void:
		if key == _key and word == _word and share == _share:
			return
		_key = key
		_word = word
		_share = share
		_left = left
		visible = word != ""
		queue_redraw()

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	func _paint() -> void:
		var cx := size.x * 0.5
		var cap := maxf(28.0, UI.text_w("cond", _key, 17) + 14.0) if _key != "" else 0.0
		var time := "%.1f" % _left if _share >= 0.0 else ""
		var w := cap + (12.0 if cap > 0.0 else 0.0) + UI.text_w("head", _word, 28) + (UI.num_w("num", time, 28) + 16.0 if time != "" else 0.0)
		UI.draw_strip(self, Rect2(cx - w * 0.5 - 90, 0, w + 180, 60 if _share >= 0.0 else 42), 1.0)
		var x := cx - w * 0.5
		if cap > 0.0:
			UI.fill(self, Rect2(x, 7, cap, 28), UI.ACCENT)
			UI.draw_text(self, "cond", Vector2(x, 27), _key, 17, UI.ON_ACCENT, HORIZONTAL_ALIGNMENT_CENTER, cap)
			x += cap + 12.0
		UI.draw_text(self, "head", Vector2(x, 31), _word, 28, UI.TEXT)
		if _share >= 0.0:
			UI.draw_num(self, "num", Vector2(cx + w * 0.5 - 100, 31), time, 28, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, 100)
			for i in CELLS:
				Icons.put(self, "slant", Rect2(cx - CELLS * 6.5 + i * 13.0, 42, 12, 12), UI.ACCENT if i < _share * CELLS else HudParts.OFF)

# ------------------------------------------------------------------ whose eyes these are
class Eyes extends Control:
	var _who := ""
	var _ink := UI.TEXT
	var _more := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_state(who: String, ink: Color, more: bool) -> void:
		if who == _who and ink == _ink and more == _more:
			return
		_who = who
		_ink = ink
		_more = more
		queue_redraw()

	func _draw() -> void:
		UI.ink_begin(self)
		var cx := size.x * 0.5
		var w := UI.text_w("stencil", _who, 48)
		UI.draw_strip(self, Rect2(cx - w * 0.5 - 130, 0, w + 260, 92), 1.0)
		UI.draw_text(self, "cond", Vector2(cx - 200, 21), "SPECTATING", 14, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 400)
		UI.draw_text(self, "stencil", Vector2(cx - 400, 62), _who, 48, _ink, HORIZONTAL_ALIGNMENT_CENTER, 800)
		if _more:
			var cap := UI.text_w("cond", "ANY KEY", 13) + 14.0
			var x := cx - (cap + 8.0 + UI.text_w("cond", "NEXT", 14)) * 0.5
			UI.fill(self, Rect2(x, 70, cap, 18), Color(1, 1, 1, 0.12))
			UI.draw_text(self, "cond", Vector2(x, 83.5), "ANY KEY", 13, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, cap)
			UI.draw_text(self, "cond", Vector2(x + cap + 8, 84), "NEXT", 14, UI.MUTED)
		UI.ink_end()

# ------------------------------------------------------------------ markers on the sites and the bomb
## One marker. It paints itself when its letter, its metres or its tip change; following the world only moves it.
class Mark extends Control:
	var _key := []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## `tip`: which way the arrow points while pinned to the edge, in steps of 5 degrees; -1 = none.
	func set_state(label: String, col: Color, metres: int, tip: int) -> void:
		var k := [label, col, metres, tip]
		if k != _key:
			_key = k
			queue_redraw()

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	func _paint() -> void:
		var label: String = _key[0]
		var col: Color = _key[1]
		if _key[3] >= 0:
			var dir := Vector2.from_angle(deg_to_rad(_key[3] * 5.0))
			var n := Vector2(-dir.y, dir.x)
			draw_colored_polygon(PackedVector2Array([dir * 20.0, dir * 11.0 + n * 6.0, dir * 11.0 - n * 6.0]), col)
		Icons.draw(self, "diamond", Vector2(-11, 0), 22, Color(0.04, 0.045, 0.05, 0.85))
		Icons.draw(self, "diamond_o", Vector2(-11, 0), 22, col)
		if label == "!":
			Icons.draw(self, "bomb", Vector2(-6.5, 0), 10, col)
		else:
			UI.draw_text(self, "cond", Vector2(-10, 5), label, 13, col, HORIZONTAL_ALIGNMENT_CENTER, 20)
		var far := "%dm" % int(_key[2])
		var mw := UI.text_w("cond", far, 13) + 8.0
		draw_rect(Rect2(-mw * 0.5, 14, mw, 17), UI.HUD_PLATE)
		UI.draw_text(self, "cond", Vector2(-30, 27.5), far, 13, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 60)

class Markers extends Control:
	const PAD := Vector2(60, 120)
	var cam: Camera3D
	var map: UIMap
	var faded := false
	var solid: Array[Rect2] = [] # the panels markers keep clear of, already grown by a marker's own size; Hud fills it
	var _marks: Array[Mark] = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## Slides a marker back towards the middle of the screen until it is off every panel.
	func clear_of_panels(p: Vector2) -> Vector2:
		var c := size * 0.5
		for r in solid:
			if r.has_point(p):
				var k := 0.0
				for axis in 2:
					if c[axis] < r.position[axis]:
						k = maxf(k, (r.position[axis] - c[axis]) / (p[axis] - c[axis]))
					elif c[axis] > r.end[axis]:
						k = maxf(k, (r.end[axis] - c[axis]) / (p[axis] - c[axis]))
				p = c + (p - c) * k
		return p

	## Puts marker number `i` over a place in the world. False when you stand on it.
	func _mark(i: int, world: Vector3, label: String, col: Color, hide_near: float) -> bool:
		var dist := cam.global_position.distance_to(world)
		if dist < hide_near:
			return false
		var behind := cam.is_position_behind(world)
		var sp := cam.unproject_position(world) * (size / get_viewport_rect().size)
		var tip := -1
		if behind or sp.x <= PAD.x or sp.x >= size.x - PAD.x or sp.y <= PAD.y or sp.y >= size.y - 150.0:
			var dir := sp - size * 0.5
			if behind:
				dir = -dir
				dir.y = absf(dir.y) + size.y # behind you: pin to the bottom edge
			dir = dir.normalized()
			var half := size * 0.5 - PAD
			sp = size * 0.5 + dir * minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
			tip = 0
		var at := clear_of_panels(sp)
		if at != sp or tip >= 0: # not on its place: the tip says which way it really is
			tip = posmod(roundi(rad_to_deg((sp - size * 0.5).angle()) / 5.0), 72)
		if i == _marks.size():
			_marks.append(Mark.new())
			add_child(_marks[i])
		var m := _marks[i]
		m.set_state(label, col, int(dist), tip)
		m.position = at
		m.modulate.a = 0.45 if faded else 1.0
		m.visible = true
		return true

	## Every frame, so the markers stay on their places however fast you turn.
	func track() -> void:
		var n := 0
		if cam != null and is_instance_valid(cam) and map != null and MatchManager.mode == "snd" and MatchManager.phase != "round_end":
			var bomb: String = MatchManager.bomb_state
			if bomb != "planted":
				for s: Dictionary in map.sites:
					n += int(_mark(n, (s["center"] as Vector3) + Vector3(0, 2.4, 0), s["id"], UI.ACCENT, 7.0))
			if bomb == "planted" or bomb == "dropped":
				n += int(_mark(n, MatchManager.bomb_position + Vector3(0, 0.9, 0), "!", UI.DANGER if bomb == "planted" else UI.ACCENT, 2.0))
		for i in range(n, _marks.size()):
			_marks[i].visible = false

# ------------------------------------------------------------------ kill feed
class Feed extends Control:
	const ROW_H := 29.0
	const LIFE := 7.0
	var rows: Array = [] # [{e: Dictionary, age}]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(420, 170)

	func push(e: Dictionary) -> void:
		rows.push_front({"e": e, "age": 0.0})
		if rows.size() > 5:
			rows.pop_back()
		queue_redraw()

	func clear() -> void:
		rows.clear()
		queue_redraw()

	func tick(delta: float) -> void:
		if rows.is_empty():
			return
		var moving := false
		for r: Dictionary in rows:
			var before: float = r["age"]
			r["age"] = before + delta
			if before < 0.25 or r["age"] > LIFE - 0.5:
				moving = true
		rows = rows.filter(func(r: Dictionary) -> bool: return r["age"] < LIFE)
		if moving:
			queue_redraw()

	static func weapon_icon(e: Dictionary) -> String:
		var id := str(e.get("weapon_id", ""))
		if id == "":
			for wid: String in WeaponDB.WEAPONS:
				if WeaponDB.WEAPONS[wid]["name"] == e.get("weapon", ""):
					id = wid
		return id if Icons.has(id) else "shrike"

	static func tag_icons(e: Dictionary) -> Array[String]:
		var out: Array[String] = []
		var tags: Array = e.get("tags", [])
		for pair: Array in [["WALLBANG", "wallbang"], ["WALLRUN", "wallrun"], ["MIDAIR", "airborne"], ["NOSCOPE", "noscope"], ["QUICKSCOPE", "quickscope"]]:
			if pair[0] in tags and not (pair[0] == "MIDAIR" and "WALLRUN" in tags):
				out.append(pair[1])
		if e.get("headshot", false):
			out.append("headshot")
		return out

	## A weapon is drawn as long as the others whatever its height; a mark is 14 high.
	static func _tall(icon: String, i: int) -> float:
		return minf(18.0, 62.0 / Icons.width(icon, 1.0)) if i == 0 else 14.0

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	func _paint() -> void:
		var me: String = HudParts.local().get("name", "")
		var y := 0.0
		for r: Dictionary in rows:
			var e: Dictionary = r["e"]
			var age: float = r["age"]
			var a := clampf(age * 6.0, 0.0, 1.0) * clampf((LIFE - age) * 2.0, 0.0, 1.0)
			var slide := (1.0 - clampf(age * 6.0, 0.0, 1.0)) * 18.0
			var killer := str(e["killer"])
			var victim := str(e["victim"])
			var icons: Array[String] = [weapon_icon(e)]
			icons.append_array(tag_icons(e))
			var kw := UI.text_w("bold", killer, 15)
			var vw := UI.text_w("bold", victim, 15)
			var iw := 0.0
			for i in icons.size():
				iw += Icons.width(icons[i], _tall(icons[i], i)) + 8
			var total := kw + 12 + iw + 4 + vw + 16
			var x := size.x - total + slide
			var mine := killer == me
			var dead := victim == me
			var body := Rect2(x - 10, y, size.x - x + 10, ROW_H - 4)
			var lead := Rect2(x - 58, y, 48, ROW_H - 4)
			var hot := UI.ACCENT if mine else UI.DANGER
			for coat: Array in [[HudParts.SHADE, (0.92 if (mine or dead) else 0.76) * a]] + ([[hot, 0.16 * a]] if (mine or dead) else []):
				UI.fill(self, body, Color(coat[0], coat[1]))
				UI.draw_fade(self, lead, Color(coat[0], coat[1]), true)
			if mine or dead:
				UI.fill(self, Rect2(size.x - 3, y, 3, ROW_H - 4), Color(hot, a))
			UI.draw_text(self, "bold", Vector2(x, y + 17.5), killer, 15, Color(UI.team_color(e.get("killer_team", "")), a))
			x += kw + 12
			for i in icons.size():
				var col := UI.TEXT if i == 0 else (UI.DANGER if icons[i] == "headshot" else UI.ACCENT)
				x += Icons.draw(self, icons[i], Vector2(x, y + 12.5), _tall(icons[i], i), Color(col, a)) + 8
			x += 4
			UI.draw_text(self, "bold", Vector2(x, y + 17.5), victim, 15, Color(UI.team_color(e.get("victim_team", "")), a))
			y += ROW_H

# ------------------------------------------------------------------ the bullet cam
## The picture draws in by a strip above and below, out from under the bars of the killcam, and beneath its title the metres
## the round still has to go run down.
class Letterbox extends Control:
	const TALL := 38.0
	var drawn := 0.0:
		set(v):
			drawn = v
			visible = v > 0.001
			queue_redraw()
	var metres := 0:
		set(v):
			if v != metres:
				metres = v
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func _draw() -> void:
		UI.ink_begin(self)
		var tall := TALL * drawn
		UI.fill(self, Rect2(0, KillFrame.TOP, size.x, tall), KillFrame.BAR)
		UI.fill(self, Rect2(0, size.y - KillFrame.FOOT - tall, size.x, tall), KillFrame.BAR)
		if metres > 0:
			UI.draw_num(self, "num", Vector2(90, KillFrame.TOP + tall - 12), "%d M" % metres, 24, Color(UI.ACCENT, drawn))
		UI.ink_end()
