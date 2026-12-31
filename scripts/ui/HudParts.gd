class_name HudParts
extends RefCounted
## Fixed-edge HUD. Each block repaints when the values it displays change.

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
	const HALF := 56.0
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
		UI.fill(self, Rect2(cx - HALF, 0, HALF * 2.0, TALL), HudParts.SHADE)
		if UI.freeplay():
			UI.draw_text(self, "head", Vector2(cx - HALF, 38), "TUTORIAL" if MatchManager.tutorial else "FREE PLAY", 24, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, HALF * 2.0)
			return
		var txt := ("%.1f" % maxf(0.0, t)) if bomb and t < 10.0 else UI.clock(t)
		var zone := HudParts.zone_clock()
		var target := MatchManager.is_ffa() and not UI.oitc() and MatchManager.phase != "buy" # no clock runs: the kills it takes, or the ash while it closes in
		if target:
			txt = zone if zone != "" else str(int(MatchManager.config["ffa_kills"]))
		var col := UI.DANGER if urgent or (target and zone != "") else UI.TEXT
		if bomb:
			Icons.draw(self, "bomb", Vector2(cx - HALF + 9, 23), 15, UI.DANGER)
			UI.draw_num(self, "num", Vector2(cx - HALF + 10, 36), txt, 36, col, HORIZONTAL_ALIGNMENT_CENTER, HALF * 2.0)
		else:
			UI.draw_num(self, "num", Vector2(cx - HALF, 36), txt, 36, col, HORIZONTAL_ALIGNMENT_CENTER, HALF * 2.0)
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
			var f := clampf(t / maxf(total, 1.0), 0.0, 1.0) * HALF
			UI.fill(self, Rect2(cx - HALF, TALL, HALF * 2.0, 2), HudParts.OFF)
			UI.fill(self, Rect2(cx - f, TALL, f * 2.0, 2), col if urgent else UI.ACCENT)

	func _teams(cx: float) -> void:
		var mine: String = HudParts.local().get("team", "")
		for team: String in ["attack", "defense"]:
			var attack := team == "attack"
			var score: int = MatchManager.score_attack if attack else MatchManager.score_defense
			var col := UI.team_color(team)
			var dir := -1.0 if attack else 1.0
			var x := cx + dir * (HALF + 30.0)
			UI.fill(self, Rect2(x - 27, 0, 54, 44), HudParts.SHADE)
			UI.draw_num(self, "num", Vector2(x - 27, 35), str(score), 34, col, HORIZONTAL_ALIGNMENT_CENTER, 54)
			if team == mine:
				UI.fill(self, Rect2(x - 27, 42, 54, 2), col)
			var index := 0
			for c: Dictionary in MatchManager.combatants.values():
				if c["team"] != team:
					continue
				var px := x + dir * (42.0 + index * 15.0)
				var carrier: bool = mine == "attack" and c["id"] == MatchManager.bomb_carrier_id and MatchManager.bomb_state == "carried"
				UI.fill(self, Rect2(px - 7, 11, 14, 22), HudParts.SHADE)
				UI.fill(self, Rect2(px - 5, 13, 10, 18), (UI.ACCENT if carrier else col) if c["alive"] else HudParts.OFF)
				if c["id"] == MatchManager.local_id:
					UI.fill(self, Rect2(px - 5, 35, 10, 2), UI.TEXT)
				index += 1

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
			var x := cx - HALF - 196 if w[0] else cx + HALF + 3
			UI.fill(self, Rect2(x, 0, 193, 44), HudParts.SHADE)
			UI.draw_num(self, "num", Vector2(x + (132 if w[0] else 0), 35), w[2], 34, w[3], HORIZONTAL_ALIGNMENT_CENTER, 61)
			UI.draw_text(self, "cond", Vector2(x + (10 if w[0] else 61), 27), w[1], 14, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT if w[0] else HORIZONTAL_ALIGNMENT_LEFT, 122)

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
		if not MatchManager.dedicated:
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
		var north := Vector2.UP.rotated(-deg_to_rad(heading))
		var at := c + north * (size.x * 0.5 - 10.0) / maxf(absf(north.x), absf(north.y))
		UI.fill(self, Rect2(at.x - 7, at.y - 8, 14, 16), HudParts.SHADE)
		UI.draw_text(self, "cond", at + Vector2(-10, 5), "N", 13, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 20)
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
		var intel: bool = me.get("active_streak", "") == "kite"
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
				Icons.draw(self, "dot", p - Vector2(6.5, 0), 13, Color(HudParts.SHADE, 0.95))
				Icons.draw(self, "dot", p - Vector2(5.0, 0), 10, UI.team_color(my_team))
				Icons.draw(self, "dot", p - Vector2(2.2, 0), 4.4, UI.TEXT)
				if cb["id"] == MatchManager.bomb_carrier_id and MatchManager.bomb_state == "carried":
					Icons.draw(self, "ring", p - Vector2(8, 0), 16, UI.ACCENT)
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
		UI.fill(self, Rect2(0, y - 18, size.x, 24), Color(HudParts.SHADE, 0.66)) # (even: the degrees at its end need it as much)
		if callout != "":
			UI.fill(self, Rect2(0, y - 12, 3, 13), UI.TEXT)
			UI.draw_text_sh(self, "cond", Vector2(10, y), callout, 15, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT, size.x - 54)
		UI.draw_text_sh(self, "cond", Vector2(size.x - 46, y), "%03d" % posmod(roundi(heading), 360), 15, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 40)
		if objective != "" and objective_a > 0.0:
			UI.draw_fade(self, Rect2(0, y + 6, size.x, 24), Color(HudParts.SHADE, 0.92 * objective_a), false)
			UI.fill(self, Rect2(0, y + 11, 3, 14), Color(UI.ACCENT, objective_a))
			UI.draw_text_sh(self, "cond", Vector2(10, y + 24), objective, 17, Color(UI.ACCENT_HI, objective_a))

# ------------------------------------------------------------------ health, armour, cash
class Vitals extends Control:
	var hp := 100
	var armor := 0
	var cash := 0
	var show_cash := true
	var bomb := false
	var kit := false
	var lives := -1 # one in the chamber: lives left, shown where the cash is
	var _trail := 100.0
	var _gains: Array = [] # [{amount, age, bonus}]
	var _known := false
	var _bonus := 0
	var _bonus_t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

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
		queue_redraw()

	func tick(delta: float) -> void:
		_bonus_t = maxf(0.0, _bonus_t - delta)
		if _gains.is_empty() and _trail <= hp:
			return
		if _trail > hp:
			_trail = maxf(float(hp), _trail - delta * 60.0)
		for g: Dictionary in _gains:
			g["age"] += delta
		_gains = _gains.filter(func(g: Dictionary) -> bool: return g["age"] < 2.4)
		queue_redraw()

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	func _paint() -> void:
		var h := size.y
		var col := UI.DANGER if hp <= 30 else UI.TEXT
		UI.draw_fade(self, Rect2(-28, h - 72, size.x + 46, 72), HudParts.SHADE, false)
		UI.draw_num(self, "digit", Vector2(0, h - 14), str(hp), 60, col)
		UI.draw_text(self, "cond", Vector2(108, h - 44), "HP", 14, col)
		if armor > 0:
			UI.draw_text_sh(self, "cond", Vector2(151, h - 44), "ARMOR  %d" % armor, 15, UI.TILE)
		var bar := size.x - 114.0
		UI.fill(self, Rect2(108, h - 33, bar, 7), HudParts.OFF)
		UI.fill(self, Rect2(108, h - 33, bar * clampf(_trail / 100.0, 0.0, 1.0), 7), UI.DANGER)
		UI.fill(self, Rect2(108, h - 33, bar * clampf(hp / 100.0, 0.0, 1.0), 7), col)
		if armor > 0:
			UI.fill(self, Rect2(108, h - 21, bar * clampf(armor / 100.0, 0.0, 1.0), 4), UI.TILE)
		var y := h - 82.0
		var x := 0.0
		if lives >= 0:
			for i in 3:
				UI.fill(self, Rect2(i * 20.0, y - 22, 16, 22), UI.TEXT if i < lives else HudParts.OFF)
			x = 72.0
		elif show_cash:
			var money := UI.money(cash) if cash >= 0 else "∞"
			x = UI.text_w("num", money, 27) + 18.0
			UI.draw_fade(self, Rect2(-28, y - 25, x + 68, 32), HudParts.SHADE, false)
			UI.draw_text_sh(self, "num", Vector2(0, y), money, 27, UI.ACCENT)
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
			var label := b
			if b == "BOMB":
				var dk := UI.action_key("drop_bomb")
				if dk != "":
					label = "BOMB [%s]" % dk
			var wide := UI.text_w("cond", label, 14) + 40.0
			var ink := UI.ACCENT if b == "BOMB" else UI.TEXT
			UI.fill(self, Rect2(x, y - 21, wide, 24), HudParts.SHADE)
			UI.fill(self, Rect2(x, y - 21, 3, 24), ink)
			Icons.draw(self, "bomb" if b == "BOMB" else "defuse_kit", Vector2(x + 10, y - 9), 14, ink)
			UI.draw_text(self, "cond", Vector2(x + 33, y - 4), label, 14, ink)
			x += wide + 6

# ------------------------------------------------------------------ ammunition, weapons, throwables, streaks
class Weapon extends Control:
	var s: Dictionary = {}
	var streak_score := 0
	var theirs := false # a team-mate's, seen through their eyes: their rounds, not your throwables and streaks
	var _key := []
	var _put_away: Array = [] # the guns that are not in the hand: [key, weapon id, rounds in it]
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
		var k := [theirs, str(_put_away), s["weapon_id"], s["ammo_mag"], s["ammo_reserve"], s["reloading"], s.get("mollies", 0), s["flashes"], s["smokes"], s["ready_streak"], s["active_streak"], streak_score, MatchManager.mode, s.get("throwable", ""), roundi(float(s["charge"]) * 100), s["ammo_max"]]
		if k != _key:
			_key = k
			queue_redraw()

	func _blade() -> bool:
		return WeaponDB.get_spec(s["weapon_id"]).get("slot", "") == "melee"

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	func _paint() -> void:
		if s.is_empty():
			return
		var w := size.x
		var h := size.y
		var gun: String = s["weapon_id"]
		var thr := UI.throwable(s)
		var active := gun if thr.is_empty() else thr
		var counts := {"flash": int(s["flashes"]), "smoke": int(s["smokes"]), "molly": int(s.get("mollies", 0))}
		var mag: int = s["ammo_mag"]
		var reserve: int = s["ammo_reserve"]
		var capacity := maxi(1, s["ammo_max"])
		var loading: bool = s["reloading"]
		var charge := clampf(float(s["charge"]), 0.0, 1.0)
		var ammo := thr == "" and not _blade()
		var low := ammo and mag <= floori(capacity / 3.0)
		var col := UI.DANGER if low and mag == 0 else (UI.ACCENT if low or loading else UI.TEXT)
		UI.draw_fade(self, Rect2(-16, h - 72, w + 44, 72), HudParts.SHADE, true)
		if Icons.on_sheet(active):
			var tall := minf(26.0, 120.0 / Icons.width(active, 1.0))
			Icons.draw(self, active, Vector2(158 - Icons.width(active, tall), h - 47), tall, UI.TEXT)
		UIData.draw_fit(self, "cond", Vector2(0, h - 13), UI.weapon_name(active), 17, UI.TEXT, 158, HORIZONTAL_ALIGNMENT_RIGHT)
		if ammo and not UI.oitc():
			UI.draw_num(self, "digit", Vector2(w - 188, h - 16), str(mag), 60, col, HORIZONTAL_ALIGNMENT_RIGHT, 116)
			UI.draw_text(self, "num", Vector2(w - 60, h - 16), "INF" if MatchManager.mode == "ffa" else str(reserve), 26, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 60)
			var hint := ""
			if loading:
				hint = "RELOAD"
			elif charge > 0.0:
				hint = "%d%%" % roundi(charge * 100)
			elif low and reserve > 0:
				hint = "[" + UI.action_key("reload") + "]"
			UI.draw_text(self, "cond", Vector2(w - 64, h - 45), hint, 13, UI.ACCENT_HI, HORIZONTAL_ALIGNMENT_RIGHT, 64)
			var fill := charge if charge > 0.0 else clampf(float(mag) / capacity, 0.0, 1.0)
			UI.fill(self, Rect2(w - 164, h - 6, 164, 4), HudParts.OFF)
			UI.fill(self, Rect2(w - 164, h - 6, 164 * fill, 4), UI.ACCENT if charge > 0.0 else col)
		elif ammo or thr != "":
			var n: int = mag + reserve if ammo else counts[thr]
			UI.draw_num(self, "digit", Vector2(w - 156, h - 12), str(n), 60, UI.TEXT if n > 0 else UI.DANGER, HORIZONTAL_ALIGNMENT_RIGHT, 156)
		elif not theirs:
			UI.draw_text(self, "cond", Vector2(w - 128, h - 26), "[%s]  MELEE" % UI.action_key("weapon_melee"), 18, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 128)
		if theirs:
			return
		var x := w
		var y := h - 92.0
		if not UI.solo():
			var keys := {"flash": "grenade_flash", "smoke": "grenade_smoke", "molly": UI.MOLLY_ACTION}
			for id: String in UI.THROWABLES:
				x -= 57.0
				var ink := UI.ACCENT if id == thr else (UI.TEXT if counts[id] > 0 else UI.DIM)
				UI.fill(self, Rect2(x, y - 14, 54, 28), HudParts.SHADE)
				UI.draw_text(self, "cond", Vector2(x + 5, y + 5), UI.action_key(keys[id]), 13, ink)
				Icons.draw(self, id, Vector2(x + 18, y), 18, ink)
				UI.draw_text(self, "cond", Vector2(x + 39, y + 5), str(counts[id]), 14, ink)
		for g: Array in _put_away:
			if not Icons.on_sheet(g[1]):
				continue
			x -= 90.0
			var tall := minf(17.0, 40.0 / Icons.width(g[1], 1.0))
			UI.fill(self, Rect2(x, y - 14, 87, 28), HudParts.SHADE)
			UI.draw_text(self, "cond", Vector2(x + 5, y + 5), UI.action_key(g[0]), 13, UI.MUTED)
			Icons.draw(self, g[1], Vector2(x + 20, y), tall, UI.TEXT)
			UI.draw_text(self, "cond", Vector2(x + 62, y + 5), str(g[2]), 14, UI.TEXT if g[2] > 0 else UI.DANGER)
		if not UI.oitc():
			_streaks(w, h - 130.0)

	func _streaks(w: float, y: float) -> void:
		var message := ""
		var x := w - WeaponDB.STREAKS.size() * 40.0
		var prev := 0
		for st: Dictionary in WeaponDB.STREAKS:
			var ready: bool = s["ready_streak"] == st["id"]
			var active: bool = s["active_streak"] == st["id"]
			var fill := clampf(float(streak_score - prev) / (int(st["score"]) - prev), 0.0, 1.0)
			prev = st["score"]
			if ready:
				message = "[%s]  %s" % [UI.action_key("streak_use"), str(st["name"]).to_upper()]
			elif active and message == "":
				message = str(st["name"]).to_upper() + "  ACTIVE"
			var on := ready or active
			UI.fill(self, Rect2(x + 3, y - 16, 37, 32), UI.ACCENT if on else HudParts.SHADE)
			Icons.draw(self, "streak-" + str(st["id"]), Vector2(x + 10, y), 22, UI.ON_ACCENT if on else UI.MUTED)
			UI.fill(self, Rect2(x + 3, y + 14, 37 * fill, 2), UI.ACCENT)
			x += 40
		if message != "":
			var right := w - WeaponDB.STREAKS.size() * 40.0 - 8.0
			UI.draw_text_sh(self, "cond", Vector2(0, y + 6), message, 16, UI.ACCENT_HI, HORIZONTAL_ALIGNMENT_RIGHT, right)

# ------------------------------------------------------------------ exo: two thrusts, two cells
## Burning is hot amber with a white tip, filling is white behind an amber edge, the last half a thrust is red, and a full
## tank goes quiet. A still picture tells them apart; the glow, the sweep and the flash only add to that.
class Thruster extends Control:
	const GAP := 8.0
	const DRY := 0.25 # of the tank: half a thrust, MoveSim.THRUST_TIME / 2 seconds of burn
	const REFILL := 50.0 / MoveSim.BOOST_REGEN_GROUND # seconds a cell takes on the ground, and the sweep with it
	var ratio := 1.0
	var recharging := false
	var unlimited := false
	var emp_left := 0.0
	var _shown := 1.0 # the fill on screen: it glides between two readings
	var _heat := 0.0 # 1 while it burns
	var _filled := [0.0, 0.0] # a cell that has just come full flashes
	var _sweep := 0.0
	var _key := []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_state(p_ratio: float, p_recharging: bool, p_unlimited: bool, p_emp_left: float = 0.0) -> void:
		ratio = clampf(p_ratio, 0.0, 1.0); recharging = p_recharging; unlimited = p_unlimited; emp_left = maxf(0.0, p_emp_left)

	func burning() -> bool:
		return ratio < 0.995 and not recharging and not unlimited and emp_left <= 0.0

	func filling() -> bool:
		return ratio < 0.995 and recharging and not unlimited and emp_left <= 0.0

	## Every frame; it repaints only while something in it moves.
	func tick(delta: float) -> void:
		var was := _shown
		_shown = lerpf(ratio, _shown, exp(-delta * 28.0)) if absf(ratio - _shown) > 0.002 else ratio
		for i in 2:
			var top_at := 0.5 * (i + 1) - 0.003
			_filled[i] = 1.0 if was < top_at and _shown >= top_at else move_toward(_filled[i], 0.0, delta * 3.5)
		_heat = move_toward(_heat, 1.0 if burning() else 0.0, delta * (14.0 if burning() else 5.0))
		_sweep = fmod(_sweep + delta / REFILL, 1.0) if filling() and not Motion.still() else 0.0
		var key := [snappedf(_shown, 0.002), snappedf(_heat, 0.05), _filled[0], _filled[1], snappedf(_sweep, 0.02), recharging, unlimited, ceili(emp_left)]
		if key != _key:
			_key = key
			queue_redraw()

	func _draw() -> void:
		UI.ink_begin(self)
		_paint()
		UI.ink_end()

	func _paint() -> void:
		var wide := (size.x - GAP) * 0.5
		var jammed := emp_left > 0.0
		var low := 0.0 if unlimited or jammed else 1.0 - smoothstep(DRY * 0.7, DRY * 1.3, _shown)
		var hot := 0.6 if unlimited else _heat
		var col := UI.ACCENT if unlimited else UI.TEXT.lerp(UI.ACCENT_HI, _heat).lerp(UI.DANGER, low * 0.9)
		if jammed:
			UI.draw_text_sh(self, "cond", Vector2(0, 0), "EMP  %ds" % ceili(emp_left), 15, UI.DANGER, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		for i in 2:
			var bar := Rect2(i * (wide + GAP), 9, wide, 6)
			var fill := 1.0 if unlimited else clampf(_shown * 2.0 - i, 0.0, 1.0)
			var lit := Rect2(bar.position, Vector2(wide * fill, 6))
			if hot > 0.0 and fill > 0.0 and not jammed:
				Icons.put(self, "glow", lit.grow_individual(12, 13, 12, 13), Color(col, 0.75 * hot))
			UI.fill(self, bar.grow(1.5), HudParts.SHADE)
			UI.fill(self, bar, Color(UI.DANGER, 0.5) if jammed else HudParts.OFF.lerp(Color(UI.DANGER, 0.42), low))
			if jammed:
				continue
			UI.fill(self, lit, Color(col, 0.72 if _shown >= 0.995 and not unlimited else 1.0))
			if fill > 0.0 and fill < 1.0:
				if filling():
					var tail := minf(30.0, lit.size.x)
					UI.draw_fade(self, Rect2(lit.end.x - tail, 9, tail, 6), Color(UI.ACCENT, 0.9), true)
					var head := (lit.size.x + 30.0) * _sweep
					var from := clampf(head - 30.0, 0.0, lit.size.x)
					if _sweep > 0.0 and head > from:
						UI.draw_fade(self, Rect2(bar.position.x + from, 9, minf(head, lit.size.x) - from, 6), Color(1, 1, 1, 0.8), true)
					UI.fill(self, Rect2(lit.end.x - 2, 7.5, 2, 9), UI.ACCENT_HI)
				elif _heat > 0.0:
					UI.fill(self, Rect2(lit.end.x - 3, 6.5, 3, 11), Color(1, 1, 1, _heat))
			if _filled[i] > 0.0:
				UI.fill(self, bar.grow(1.5), Color(1, 1, 1, 0.8 * _filled[i]))

# ------------------------------------------------------------------ crosshair, hit marker, what the kill paid and earned, where a hit came from
class Center extends Control:
	var ads := 0.0
	var scoped := false
	var off := false
	var _hit_t := 0.0
	var _hit_len := 0.2
	var _hit_col := Color.WHITE
	var _arcs: Array = [] # [{pos: Vector3, age}]
	var cam: Camera3D
	var _hit_pops: Array = [] # [points, age]: what the last three kills paid, the newest last
	var _still := false
	var _kind := ""
	var _hit_head := false
	var _hit_kill := false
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
		_hit_kill = killed or (same and _hit_kill)
		_hit_len = 0.45 if (_hit_kill or _hit_head) else 0.22
		_hit_t = _hit_len
		_hit_col = UI.DANGER if _hit_kill else (UI.ACCENT if _hit_head else UI.TEXT) # red is a kill, and only that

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

	const POP_SEC := 1.15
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
			if float(_medals[i][1]) >= MEDAL_SEC: # not on screen yet: they come in one-two-three
				_medals[i][1] = MEDAL_SEC + i * 0.14
	func milestone(i: int) -> void:
		_tier = i
		_tier_t = TIER_SEC

	func kill_note(points: String) -> void:
		_hit_pops.append([points, 0.0])
		if _hit_pops.size() > 3:
			_hit_pops.pop_front()

	func tick(delta: float) -> void:
		var busy := _hit_t > 0.0 or not _arcs.is_empty() or not _hit_pops.is_empty() or not _medals.is_empty() or _tier_t > 0.0
		_hollow_t = maxf(0.0, _hollow_t - delta)
		if not busy:
			if not _still:
				_still = true
				queue_redraw()
			return
		if _medals.is_empty(): # one slot under the clock: the milestone comes after the medals
			_tier_t = maxf(0.0, _tier_t - delta)
		for m: Array in _medals:
			m[1] -= delta
		_medals = _medals.filter(func(m: Array) -> bool: return m[1] > 0.0)
		_hit_t = maxf(0.0, _hit_t - delta)
		for p: Array in _hit_pops:
			p[1] += delta
		_hit_pops = _hit_pops.filter(func(p: Array) -> bool: return p[1] < POP_SEC)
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
		_paint_pops(size * 0.5)
		_paint_slot(size.x * 0.5) # (after the batch, in the order it is painted: a light that crosses a badge lies on it)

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

	## What a kill paid, right of the hit marker: it snaps in, drifts up and goes. The next one pushes it up a line.
	func _paint_pops(c: Vector2) -> void:
		var font := UI.font("num")
		var tall := UI.fs(26)
		var lift := 0.0
		for i in range(_hit_pops.size() - 1, -1, -1):
			var age: float = _hit_pops[i][1]
			var a := clampf((POP_SEC - age) / 0.45, 0.0, 1.0)
			var gone := 1.0 - age / POP_SEC
			draw_set_transform(c + Vector2(36.0, -2.0 - lift - 14.0 * (1.0 - gone * gone)), 0.0, Vector2.ONE * pop_scale(age))
			draw_string_outline(font, Vector2(0, tall * 0.35), _hit_pops[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, tall, 6, Color(0.05, 0.03, 0.01, 0.9 * a))
			draw_string(font, Vector2(0, tall * 0.35), _hit_pops[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, tall, Color(UI.ACCENT.lerp(UI.TEXT, 0.8 * clampf(1.0 - age / 0.2, 0.0, 1.0)), a)) # (white hot, then amber)
			lift += 26.0 * clampf(age / 0.09, 0.0, 1.0)
		draw_set_transform(Vector2.ZERO)

	static func pop_scale(age: float) -> float:
		return 1.0 + 0.55 * pow(1.0 - clampf(age / 0.09, 0.0, 1.0), 2.0)

	const SLOT := 84.0 # from the top of the screen: under the score bar, over the announcements
	const LAND := 0.10 # seconds a badge takes to come down; half as long again and it stands
	const EACH := 136.0 # a medal's share of the slot

	## What a kill earned, in one slot at the top centre: the rarest medals, then the milestone. Nothing of it comes near
	## the middle of the screen.
	func _paint_slot(cx: float) -> void:
		var x := cx - _medals.size() * EACH * 0.5
		for m: Array in _medals:
			var age: float = MEDAL_SEC - float(m[1])
			if age > 0.0:
				var a := exit_k(float(m[1]))
				var c := Vector2(x + EACH * 0.5, SLOT + 45.0 - (1.0 - a) * 10.0)
				var tint := Badges.medal_color(m[0])
				flare(self, c, 40.0, age, a, tint)
				Badges.draw_medal(self, m[0], c + Vector2(0, drop_y(age)), 40.0 * fall(age), a * clampf(age / 0.05, 0.0, 1.0))
				glint(self, "medal_" + str(m[0]), c, 40.0, age, a)
				var k := _underline(c, age, a, tint)
				UI.draw_strip(self, Rect2(x, c.y + 56.0, EACH, 23.0), 0.75 * a * k) # (the name has to be read on a bright sky too)
				UI.draw_text_sh(self, "cond", Vector2(x, c.y + 72.0 + 6.0 * (1.0 - k)), Badges.medal_name(m[0]).to_upper(), 16, Color(UI.TEXT, a * k), HORIZONTAL_ALIGNMENT_CENTER, EACH)
			x += EACH
		if _medals.is_empty() and _tier_t > 0.0 and _tier >= 0:
			var age := TIER_SEC - _tier_t
			var a := exit_k(_tier_t)
			var tint: Color = Badges.TIERS[_tier][2]
			var title := str(Badges.TIERS[_tier][1]).to_upper()
			var number := "30+" if _tier == Badges.TIERS.size() - 1 else str(Badges.TIERS[_tier][0])
			var tw := UI.text_w("stencil", title, 46)
			var w := 100.0 + tw + 22.0 + UI.text_w("num", number, 48)
			var c := Vector2(cx, SLOT + 45.0 - (1.0 - a) * 10.0)
			x = cx - w * 0.5
			Icons.put(self, "glow", Rect2(x - w * 0.25, c.y - 90.0, w * 1.5, 180.0), Color(UI.INK, 0.6 * a * clampf(age / 0.05, 0.0, 1.0)))
			var k := _underline(c, age, a, tint)
			c.x = x + 45.0
			flare(self, c, 40.0, age, a, tint)
			Badges.draw_tier(self, _tier, c + Vector2(0, drop_y(age)), 40.0 * fall(age), a * clampf(age / 0.05, 0.0, 1.0))
			glint(self, "tier_%d" % Badges.TIERS[_tier][0], c, 40.0, age, a)
			var y := c.y + 16.0 + 6.0 * (1.0 - k)
			UI.draw_text_sh(self, "stencil", Vector2(x + 100.0, y), title, 46, Color(UI.TEXT, a * k))
			UI.draw_text_sh(self, "num", Vector2(x + 122.0 + tw, y), number, 48, Color(UI.ACCENT, a * k))

	## The thin line that opens from the middle under a badge once it has landed. Returns how far open it is (0 to 1): the words come with it.
	func _underline(c: Vector2, age: float, a: float, tint: Color) -> float:
		var k := 1.0 - pow(1.0 - clampf((age - LAND) / 0.2, 0.0, 1.0), 3.0)
		UI.fill(self, Rect2(c.x - 48.0 * k, c.y + 50.0, 96.0 * k, 2.0), Color(tint, a))
		return k

	## How large a badge is as it comes down: ever faster, a hair too small where it lands, then its own size.
	static func fall(age: float) -> float:
		if age < LAND:
			return lerpf(1.85, 0.96, pow(clampf(age / LAND, 0.0, 1.0), 2.0))
		return lerpf(0.96, 1.0, smoothstep(0.0, 1.0, (age - LAND) / 0.05))

	## And how far above its place.
	static func drop_y(age: float) -> float:
		return lerpf(-10.0, 0.0, pow(clampf(age / LAND, 0.0, 1.0), 2.0))

	## What is left of it over its last quarter of a second.
	static func exit_k(left: float) -> float:
		return clampf(left / 0.25, 0.0, 1.0)

	## Behind a badge: a soft dark, so that it stands out from a bright sky; as it lands a breath of light and one thin ring.
	static func flare(ci: CanvasItem, c: Vector2, s: float, age: float, a: float, tint: Color) -> void:
		var r := Vector2(s, s) * 2.7
		Icons.put(ci, "glow", Rect2(c + Vector2(0, s * 0.35) - r, r * 2.0), Color(UI.INK, 0.8 * a * clampf(age / LAND, 0.0, 1.0)))
		var k := (age - LAND) / 0.28
		if k < 0.0 or k >= 1.0:
			return
		r = Vector2(s, s) * 2.0
		Icons.put(ci, "glow", Rect2(c - r, r * 2.0), Color(tint.lerp(Color.WHITE, 0.5), 0.6 * pow(1.0 - k, 2.0) * a))
		ci.draw_arc(c, s * lerpf(1.0, 1.9, 1.0 - pow(1.0 - k, 3.0)), 0.0, TAU, 64, Color(tint, (1.0 - k) * a), lerpf(2.0, 0.5, k), true)

	## A light crosses the badge once it stands: its own picture again, far brighter, in a slanted band, so that only the
	## badge shines and nothing beside it. (One without a picture stays dull.)
	static func glint(ci: CanvasItem, file: String, c: Vector2, s: float, age: float, a: float) -> void:
		var k := (age - 0.22) / 0.30
		var tex := UI.icon(Badges.DIR + file + ".png") if k > 0.0 and k < 1.0 else null
		if tex == null:
			return
		var on := Color(2.6, 2.6, 2.6, 0.85 * sin(PI * k) * a)
		var x := lerpf(-1.5, 1.5, k) # the picture goes from -1 to 1
		for side: float in [-0.26, 0.26]: # brightest in the middle of the band, nothing at its edges
			var at := PackedVector2Array()
			var uv := PackedVector2Array()
			for p: Vector2 in [Vector2(x + 0.35, -1), Vector2(x + 0.35 + side, -1), Vector2(x - 0.35 + side, 1), Vector2(x - 0.35, 1)]:
				at.append(c + p * s * 1.12)
				uv.append((p + Vector2.ONE) * 0.5)
			ci.draw_primitive(at, PackedColorArray([on, Color(on, 0.0), Color(on, 0.0), on]), uv, tex)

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
		var a := clampf((_hold + 0.3 - _age) / 0.3, 0.0, 1.0)
		var icon_w := Icons.width(_icon, 26) + 10.0 if _icon != "" else 0.0
		var tw := UI.text_w("head", _title, 36) + icon_w
		var wide := minf(size.x, maxf(tw, UI.text_w("cond", _sub, 14)) + 48.0)
		var tall := 68.0 if _sub != "" else 49.0
		var x := cx - wide * 0.5
		UI.fill(self, Rect2(x, 0, wide, tall), Color(HudParts.SHADE, 0.88 * a))
		UI.fill(self, Rect2(x, 0, 3, tall), Color(_ink, a))
		if _icon != "":
			Icons.draw(self, _icon, Vector2(cx - minf(tw, wide - 32) * 0.5, 24), 26, Color(_ink, a))
		UIData.draw_fit(self, "head", Vector2(x + icon_w + 16, 37), _title, 36, Color(_ink, a), wide - 32 - icon_w, HORIZONTAL_ALIGNMENT_CENTER)
		if _sub != "":
			UIData.draw_fit(self, "cond", Vector2(x + 16, 58), _sub, 14, Color(UI.MUTED, a), wide - 32, HORIZONTAL_ALIGNMENT_CENTER)

# ------------------------------------------------------------------ the seconds before a free for all
## In the middle, over the game drained of colour and out of focus.
class Countdown extends Control:
	const HALF_BAR := 170.0
	var _veil := ColorRect.new()
	var _second := 0
	var _beat := 0.0 # since the number changed

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false
		modulate.a = 0.0
		var glass: ShaderMaterial = UI.surface("backdrop").duplicate() # its own: the menus keep their darkness
		glass.set_shader_parameter("dark", 0.42)
		_veil.material = glass
		_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_veil.show_behind_parent = true
		add_child(_veil)
		UI.full(_veil)

	static func due() -> bool:
		return MatchManager.active and UI.ffa_loadout() and MatchManager.phase == "buy"

	## `clear`: nothing else has the screen (the loadout, the scores). It gives way to those at once, and to the match in a fifth of a second.
	func follow(clear: bool, delta: float) -> void:
		var on := due()
		modulate.a = move_toward(modulate.a, float(on), delta / 0.2) if clear else 0.0
		visible = modulate.a > 0.0
		if not on:
			return
		(_veil.material as ShaderMaterial).set_shader_parameter("ui_scale", UI.scale)
		var now := ceili(MatchManager.phase_timer)
		_beat = _beat + delta if now == _second else 0.0
		_second = now
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var hot := _second <= 5
		UI.draw_text_sh(self, "cond", Vector2(0, c.y - 88), "MATCH STARTING", 24, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		draw_set_transform(c, 0.0, Vector2.ONE * (1.0 + 0.12 * pow(1.0 - clampf(_beat / 0.28, 0.0, 1.0), 3.0)))
		for coat: Array in [[2.0, Color(0, 0, 0, 0.55)], [0.0, UI.ACCENT if hot else UI.TEXT]]:
			UI.draw_num(self, "digit", Vector2(-200, 44 + coat[0]), str(maxi(_second, 1)), 124, coat[1], HORIZONTAL_ALIGNMENT_CENTER, 400)
		draw_set_transform(Vector2.ZERO)
		var left := HALF_BAR * clampf(MatchManager.phase_timer / maxf(1.0, float(MatchManager.config["ffa_prep_time"])), 0.0, 1.0)
		draw_rect(Rect2(c.x - HALF_BAR, c.y + 72, HALF_BAR * 2.0, 3), HudParts.OFF)
		draw_rect(Rect2(c.x - left, c.y + 72, left * 2.0, 3), UI.ACCENT)
		UI.draw_text_sh(self, "cond", Vector2(0, c.y + 106), "FIRST TO %d KILLS  ·  %s FOR LOADOUT" % [int(MatchManager.config["ffa_kills"]), UI.action_key("buy_menu")], 17, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER, size.x)

# ------------------------------------------------------------------ what the use key does here, and how far it is
## A key and what it does; or, while the hands are busy, a plate with the job, the seconds left and how far it is.
class Prompt extends Control:
	const WIDE := 440.0
	const TALL := 62.0
	const CELLS := 28
	var _key := ""
	var _word := ""
	var _share := -1.0 # under 0 = nothing is running
	var _left := 0.0
	var _icon := ""
	var _chip := ""
	var _tight := false # the clock runs out before the job is done, or nearly

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func set_state(key: String, word: String, share: float = -1.0, left: float = 0.0, icon: String = "", chip: String = "", tight: bool = false) -> void:
		if key == _key and word == _word and share == _share and chip == _chip and tight == _tight:
			return
		_key = key
		_word = word
		_share = share
		_left = left
		_icon = icon
		_chip = chip
		_tight = tight
		visible = word != ""
		queue_redraw()

	func _draw() -> void:
		UI.ink_begin(self)
		if _share >= 0.0:
			_paint_job(size.x * 0.5)
		else:
			_paint_key(size.x * 0.5)
		UI.ink_end()

	func _paint_key(cx: float) -> void:
		var cap := maxf(28.0, UI.text_w("cond", _key, 17) + 14.0) if _key != "" else 0.0
		var w := cap + (12.0 if cap > 0.0 else 0.0) + UI.text_w("head", _word, 28)
		UI.draw_strip(self, Rect2(cx - w * 0.5 - 90, 0, w + 180, 42), 1.0)
		var x := cx - w * 0.5
		if cap > 0.0:
			UI.fill(self, Rect2(x, 7, cap, 28), UI.ACCENT)
			UI.draw_text(self, "cond", Vector2(x, 27), _key, 17, UI.ON_ACCENT, HORIZONTAL_ALIGNMENT_CENTER, cap)
			x += cap + 12.0
		UI.draw_text(self, "head", Vector2(x, 31), _word, 28, UI.TEXT)

	func _paint_job(cx: float) -> void:
		var r := Rect2(cx - WIDE * 0.5, 0, WIDE, TALL)
		var beat := 0.0 if Motion.still() else 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.001 * TAU * (1.8 if _tight else 0.9))
		var ink := UI.DANGER.lerp(Color(1.0, 0.56, 0.52), beat * 0.6) if _tight else UI.ACCENT.lerp(UI.ACCENT_HI, beat)
		UI.fill(self, r, Color(HudParts.SHADE, 0.93))
		UI.outline(self, r, Color(ink, 0.35))
		UI.draw_ticks(self, r.grow(-1.0), ink, 10.0, 2.0)
		var x := r.position.x + 16.0
		if _icon != "":
			UI.fill(self, Rect2(r.position, Vector2(TALL, TALL)), ink)
			var tall := minf(28.0, 40.0 / Icons.width(_icon, 1.0))
			Icons.draw(self, _icon, r.position + Vector2((TALL - Icons.width(_icon, tall)) * 0.5, TALL * 0.5), tall, UI.ON_ACCENT)
			x += TALL - 2.0
		var end := r.end.x - 16.0
		var chip_w := UI.text_w("cond", _chip, 14) + 14.0 if _chip != "" else 0.0
		var room := end - x - 66.0 - (chip_w + 12.0 if _chip != "" else 0.0)
		var fits := UIData.fit("head", _word, 28, room)
		UI.draw_text(self, "head", Vector2(x, 31), _word, fits, UI.TEXT)
		if _chip != "":
			var at := x + UI.text_w("head", _word, fits) + 12.0
			UI.fill(self, Rect2(at, 11, chip_w, 21), UI.TEXT)
			UI.draw_text(self, "cond", Vector2(at, 26.5), _chip, 14, UI.ON_ACCENT, HORIZONTAL_ALIGNMENT_CENTER, chip_w)
		UI.draw_num(self, "num", Vector2(end - 80.0, 32), "%.1f" % _left, 30, ink, HORIZONTAL_ALIGNMENT_RIGHT, 80)
		var cw := (end - x + 3.0) / CELLS
		var full := clampf(_share, 0.0, 1.0) * CELLS
		for i in CELLS:
			UI.fill(self, Rect2(x + i * cw, 42, cw - 3.0, 9), HudParts.OFF)
			if full > i:
				UI.fill(self, Rect2(x + i * cw, 42, (cw - 3.0) * minf(full - i, 1.0), 9), ink)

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
		UI.draw_text(self, "cond", Vector2(cx - 200, 17), "SPECTATING", 14, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 400)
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

class MateMark extends Control:
	var _key := []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_state(p_name: String, col: Color, has_bomb: bool, show_name: bool) -> void:
		var k := [p_name, col, has_bomb, show_name]
		if k != _key:
			_key = k
			queue_redraw()

	func _draw() -> void:
		UI.ink_begin(self)
		var label: String = _key[0]
		var col: Color = _key[1]
		var has_bomb: bool = _key[2]
		var show_name: bool = _key[3]
		# Dark-outlined downward chevron so friendly teammates read clearly on sunlit limestone.
		draw_colored_polygon(PackedVector2Array([Vector2(0, 6.5), Vector2(-7.5, -5.0), Vector2(7.5, -5.0)]), Color(0.04, 0.045, 0.05, 0.85))
		draw_colored_polygon(PackedVector2Array([Vector2(0, 4.0), Vector2(-5.2, -3.5), Vector2(5.2, -3.5)]), col)
		if has_bomb:
			Icons.draw(self, "ring", Vector2(-8, -1), 16, UI.ACCENT)
		if show_name:
			var nw := minf(UI.text_w("cond", label, 12), 116.0)
			var total := nw + 8.0
			var left := -total * 0.5
			draw_rect(Rect2(left, -24, total, 16), UI.HUD_PLATE)
			UI.draw_text(self, "cond", Vector2(left + 4.0, -11.5), label, 12, col, HORIZONTAL_ALIGNMENT_LEFT, nw + 2.0)
		UI.ink_end()

class Markers extends Control:
	const PAD := Vector2(60, 120)
	var cam: Camera3D
	var map: UIMap
	var faded := false
	var hushed := false # the scoreboard is open: none of them shows through it
	var solid: Array[Rect2] = [] # the panels markers keep clear of, already grown by a marker's own size; Hud fills it
	var _marks: Array[Mark] = []
	var _mates: Array[MateMark] = []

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
		if label != "!": # a site gives way to the sights
			m.modulate.a *= lerpf(0.35, 1.0, smoothstep(50.0, 130.0, at.distance_to(size * 0.5)))
		m.visible = true
		return true

	## Every frame, so the markers stay on their places however fast you turn.
	func track() -> void:
		var n := 0
		var on := cam != null and is_instance_valid(cam) and not hushed
		if on and map != null and MatchManager.mode == "snd" and MatchManager.phase != "round_end":
			var bomb: String = MatchManager.bomb_state
			if bomb != "planted":
				for s: Dictionary in map.sites:
					n += int(_mark(n, (s["center"] as Vector3) + Vector3(0, 2.4, 0), s["id"], UI.ACCENT, 7.0))
			if bomb == "planted" or bomb == "dropped":
				n += int(_mark(n, MatchManager.bomb_position + Vector3(0, 0.9, 0), "!", UI.DANGER if bomb == "planted" else UI.ACCENT, 2.0))
		for i in range(n, _marks.size()):
			_marks[i].visible = false
		var m := 0
		if on and not UI.solo() and MatchManager.phase != "round_end":
			var me := HudParts.local()
			var my_team: String = me.get("team", "")
			var vp_size := get_viewport_rect().size
			var scale_vp := size / Vector2(maxf(vp_size.x, 1.0), maxf(vp_size.y, 1.0))
			for cb: Dictionary in MatchManager.combatants.values():
				if cb["id"] == MatchManager.local_id or cb["id"] == MatchManager.watched_id or not cb["alive"] or cb["team"] != my_team or not is_instance_valid(cb["node"]):
					continue
				var head_pos: Vector3 = (cb["node"] as Node3D).global_position + Vector3(0, MoveSim.height_for(bool(cb["crouching"]), cb["move_state"] == "sliding") + 0.36, 0)
				if cam.is_position_behind(head_pos):
					continue
				var sp := cam.unproject_position(head_pos) * scale_vp
				if sp.x < 16.0 or sp.x > size.x - 16.0 or sp.y < 16.0 or sp.y > size.y - 16.0:
					continue
				var dist := cam.global_position.distance_to(head_pos)
				if m == _mates.size():
					_mates.append(MateMark.new())
					add_child(_mates[m])
				var mm := _mates[m]
				mm.set_state(str(cb["name"]).to_upper(), UI.team_color(my_team), cb["id"] == MatchManager.bomb_carrier_id and MatchManager.bomb_state == "carried", dist < 38.0)
				mm.position = sp
				mm.modulate.a = 0.35 if faded else 0.92
				mm.visible = true
				m += 1
		for i in range(m, _mates.size()):
			_mates[i].visible = false

# ------------------------------------------------------------------ kill feed
class Feed extends Control:
	const ROW_H := 30.0
	const LIFE := 7.0
	var rows: Array = [] # [{e: Dictionary, age}]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(420, 150)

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
			var a := clampf((LIFE - age) * 2.0, 0.0, 1.0)
			var killer := str(e["killer"])
			var victim := str(e["victim"])
			var icons: Array[String] = [weapon_icon(e)]
			icons.append_array(tag_icons(e))
			var kw := UI.text_w("bold", killer, 15)
			var vw := UI.text_w("bold", victim, 15)
			var iw := 0.0
			for i in icons.size():
				iw += Icons.width(icons[i], _tall(icons[i], i)) + 8
			var space := maxf(0.0, size.x - iw - 40.0)
			kw = minf(kw, maxf(space * 0.5, space - vw))
			vw = minf(vw, space - kw)
			var total := kw + iw + vw + 40.0
			var x := size.x - total
			UI.fill(self, Rect2(x, y, total, ROW_H - 3), Color(HudParts.SHADE, 0.84 * a))
			if killer == me or victim == me:
				UI.draw_fade(self, Rect2(x, y, total, ROW_H - 3), Color(UI.ACCENT if killer == me else UI.DANGER, 0.20 * a), true)
			if killer == me or victim == me:
				UI.fill(self, Rect2(size.x - 3, y, 3, ROW_H - 3), Color(UI.ACCENT if killer == me else UI.DANGER, a))
			x += 10.0
			UI.draw_text(self, "bold", Vector2(x, y + 18), killer, 15, Color(UI.team_color(e.get("killer_team", "")), a), HORIZONTAL_ALIGNMENT_LEFT, kw)
			x += kw + 12
			for i in icons.size():
				var col := UI.TEXT if i == 0 else (UI.DANGER if icons[i] == "headshot" else UI.ACCENT)
				x += Icons.draw(self, icons[i], Vector2(x, y + 12.5), _tall(icons[i], i), Color(col, a)) + 8
			x += 4
			UI.draw_text(self, "bold", Vector2(x, y + 18), victim, 15, Color(UI.team_color(e.get("victim_team", "")), a), HORIZONTAL_ALIGNMENT_LEFT, vw)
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

# ------------------------------------------------------------------ tactical bot orders wheel (S&D)
class Orders extends Control:
	const AUTO_CLOSE_SEC := 8.0
	const R_IN := 56.0
	const R_OUT := 168.0
	const DEADZONE := 22.0
	const CURSOR_MAX := 152.0
	const SECTOR_GAP := 0.026
	# Clockwise from 12 o'clock (-PI/2)
	const WHEEL_ORDER_IDS: Array[String] = [
		"mid",      # 0: up
		"go_b",     # 1: up-right
		"follow",   # 2: right
		"full_buy", # 3: down-right (economy)
		"half_buy", # 4: down (economy)
		"eco",      # 5: down-left (economy)
		"hold",     # 6: left
		"go_a",     # 7: up-left
	]

	var open := false:
		set(v):
			if v != open:
				open = v
				if v:
					cursor = Vector2.ZERO
					selected = -1
					_timer = 0.0 if hold_mode else AUTO_CLOSE_SEC
				else:
					cursor = Vector2.ZERO
					selected = -1
					_timer = 0.0
				queue_redraw()
	var hold_mode := false
	var cursor := Vector2.ZERO
	var selected := -1
	var active_label := ""
	var top_y := 270.0:
		set(v):
			if not is_equal_approx(top_y, v):
				top_y = v
				queue_redraw()
	var _active_t := 0.0
	var _timer := 0.0
	var _open_a := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func begin_wheel(p_hold: bool) -> void:
		hold_mode = p_hold
		cursor = Vector2.ZERO
		selected = -1
		open = true
		_timer = 0.0 if p_hold else AUTO_CLOSE_SEC
		queue_redraw()

	func drag(rel: Vector2) -> bool:
		cursor = (cursor + rel * 1.15).limit_length(CURSOR_MAX)
		var next := -1
		if cursor.length() >= DEADZONE:
			var ang := fposmod(atan2(cursor.y, cursor.x) + PI * 0.5 + TAU / 16.0, TAU)
			next = int(floor(ang / (TAU / 8.0))) % WHEEL_ORDER_IDS.size()
		var changed := next != selected
		selected = next
		queue_redraw()
		return changed

	func selected_order_id() -> String:
		return WHEEL_ORDER_IDS[selected] if selected >= 0 and selected < WHEEL_ORDER_IDS.size() else ""

	func set_active(label: String) -> void:
		active_label = label
		_active_t = 6.0
		queue_redraw()

	func clear() -> void:
		open = false
		hold_mode = false
		cursor = Vector2.ZERO
		selected = -1
		active_label = ""
		_active_t = 0.0
		_timer = 0.0
		_open_a = 0.0
		queue_redraw()

	func tick(delta: float) -> void:
		var target := 1.0 if open else 0.0
		if Motion.still():
			if _open_a != target:
				_open_a = target
				queue_redraw()
		elif not is_equal_approx(_open_a, target):
			_open_a = move_toward(_open_a, target, delta * 12.0)
			queue_redraw()
		if open and not hold_mode:
			_timer -= delta
			if _timer <= 0.0:
				open = false
		if _active_t > 0.0:
			_active_t = maxf(0.0, _active_t - delta)
			if _active_t <= 0.0:
				active_label = ""
				queue_redraw()

	static func _order_info(oid: String) -> Dictionary:
		for i in MatchManager.TEAM_ORDERS.size():
			var o: Dictionary = MatchManager.TEAM_ORDERS[i]
			if str(o["id"]) == oid:
				return {"label": str(o["label"]), "num": str(i + 1), "eco": oid in MatchManager.ECO_ORDER_IDS}
		return {"label": oid.to_upper(), "num": "", "eco": false}

	func _wedge(center: Vector2, r0: float, r1: float, a0: float, a1: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		const STEPS := 10
		for k in STEPS + 1:
			var a := lerpf(a0, a1, float(k) / STEPS)
			pts.append(center + Vector2(cos(a), sin(a)) * r1)
		for k in range(STEPS, -1, -1):
			var a := lerpf(a0, a1, float(k) / STEPS)
			pts.append(center + Vector2(cos(a), sin(a)) * r0)
		return pts

	func _draw() -> void:
		if MatchManager.mode != "snd" and not MatchManager.tutorial:
			return
		UI.ink_begin(self)
		var key := UI.action_key("team_orders")
		if key == "":
			key = "MMB"
		# Compact hint badge under minimap
		var base := Vector2(28, top_y)
		var hint := "[%s] ORDERS" % key
		var hw := UI.text_w("cond", hint, 12) + 14.0
		UI.draw_fade(self, Rect2(base.x, base.y, hw, 22), Color(HudParts.SHADE, 0.65), false)
		UI.draw_text_sh(self, "cond", base + Vector2(6, 15.5), hint, 12, UI.MUTED)
		if active_label != "":
			var text := "ORDER  %s" % active_label
			var tw := UI.text_w("cond", text, 12) + 16.0
			UI.draw_fade(self, Rect2(base.x, base.y + 26, tw, 22), Color(HudParts.SHADE, 0.82), false)
			UI.fill(self, Rect2(base.x, base.y + 26, 3, 22), UI.ACCENT)
			UI.draw_text_sh(self, "cond", base + Vector2(10, 41.5), text, 12, UI.ACCENT_HI)

		if open or _open_a > 0.01:
			var c := size * 0.5
			var sc := lerpf(0.90, 1.0, _open_a)
			var alpha := _open_a
			var r_in := R_IN * sc
			var r_out := R_OUT * sc
			draw_circle(c, r_out + 18.0 * sc, Color(0.01, 0.015, 0.022, 0.42 * alpha))
			var eco_col := Color(0.28, 0.86, 0.62)
			var hub_accent := UI.LINE_HI
			var hub_label := "CANCEL"
			for i in WHEEL_ORDER_IDS.size():
				var oid := WHEEL_ORDER_IDS[i]
				var info := _order_info(oid)
				var is_eco := bool(info["eco"])
				var hot := i == selected
				var a0 := -PI * 0.5 + (float(i) - 0.5) * (TAU / 8.0) + SECTOR_GAP
				var a1 := -PI * 0.5 + (float(i) + 0.5) * (TAU / 8.0) - SECTOR_GAP
				var amid := (a0 + a1) * 0.5
				var accent := eco_col if is_eco else UI.ACCENT
				var bg := Color(accent.r * 0.28 + 0.04, accent.g * 0.28 + 0.04, accent.b * 0.28 + 0.05, 0.90 * alpha) if hot else Color(0.03, 0.036, 0.048, (0.80 if not is_eco else 0.74) * alpha)
				draw_colored_polygon(_wedge(c, r_in, r_out, a0, a1), bg)
				draw_arc(c, r_out, a0, a1, 16, Color(accent if hot else UI.LINE, (0.98 if hot else 0.55) * alpha), 3.0 if hot else 1.0, true)
				draw_arc(c, r_in, a0, a1, 12, Color(accent if hot else UI.LINE, (0.70 if hot else 0.35) * alpha), 1.5 if hot else 1.0, true)
				var mid_p := c + Vector2(cos(amid), sin(amid)) * ((r_in + r_out) * 0.52)
				var lbl := str(info["label"])
				var lw := UI.text_w("cond", lbl, 13)
				var text_col := Color(Color(1, 1, 1) if hot else (Color(0.80, 0.94, 0.88) if is_eco else UI.TEXT), alpha)
				UI.draw_text_sh(self, "cond", mid_p + Vector2(-lw * 0.5, 4.0), lbl, 13, text_col)
				var num := str(info["num"])
				var nw := UI.text_w("num", num, 11)
				UI.draw_text(self, "num", mid_p + Vector2(-nw * 0.5, -10.0), num, 11, Color(accent, (0.95 if hot else 0.65) * alpha))
				if hot:
					hub_accent = accent
					hub_label = lbl
			draw_circle(c, r_in - 2.0, Color(0.025, 0.03, 0.04, 0.94 * alpha))
			draw_arc(c, r_in - 2.0, 0.0, TAU, 40, Color(hub_accent, 0.92 * alpha), 2.0 if selected >= 0 else 1.2, true)
			var hl_w := UI.text_w("cond", hub_label, 14)
			UI.draw_text(self, "cond", c + Vector2(-hl_w * 0.5, 2.0), hub_label, 14, Color(Color.WHITE if selected >= 0 else UI.MUTED, alpha))
			var sub := "RELEASE" if hold_mode else "CLICK"
			var sw := UI.text_w("cond", sub, 10)
			UI.draw_text(self, "cond", c + Vector2(-sw * 0.5, 17.0), sub, 10, Color(hub_accent if selected >= 0 else UI.MUTED, 0.85 * alpha))
			if cursor.length() >= 8.0:
				var dir := cursor.normalized()
				var tip := c + dir * (r_in - 3.0)
				var side := Vector2(-dir.y, dir.x)
				draw_colored_polygon(PackedVector2Array([tip + dir * 8.0, tip - dir * 2.0 + side * 5.0, tip - dir * 2.0 - side * 5.0]), Color(hub_accent, alpha))
		UI.ink_end()

# ------------------------------------------------------------------ teammate economy (S&D buy phase)
class TeamCash extends Control:
	const HEAD := 25.0
	const ROW := 23.0
	const STRIP := 48.0
	var strip := false # side by side in one row, for the shop
	var _rows: Array[Dictionary] = []

	func _init(p_strip: bool = false) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip = p_strip

	func tall() -> float:
		return 0.0 if _rows.is_empty() else (STRIP if strip else HEAD + _rows.size() * ROW + 5.0)

	func sync() -> void:
		var was := _rows
		var me := HudParts.local()
		var team := str(me.get("team", ""))
		_rows = []
		if MatchManager.mode == "snd" and team in ["attack", "defense"]:
			for c: Dictionary in MatchManager.combatants.values():
				if str(c.get("team", "")) == team:
					_rows.append({"id": str(c["id"]), "name": str(c["name"]), "money": int(c.get("money", 0)),
						"weapon": str(c.get("primary_weapon", "")) if str(c.get("primary_weapon", "")) != "" else str(c.get("secondary_weapon", ""))})
			_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				if a["id"] == MatchManager.local_id: return true
				if b["id"] == MatchManager.local_id: return false
				return int(a["money"]) > int(b["money"]))
		if _rows != was:
			queue_redraw()

	func _draw() -> void:
		if _rows.is_empty():
			return
		UI.ink_begin(self)
		if strip:
			_paint_strip()
		else:
			_paint_list()
		UI.ink_end()

	## Name, gun, cash: three columns that stand under each other whatever the name.
	func _paint_list() -> void:
		UI.fill(self, Rect2(0, 0, size.x, tall()), Color(HudParts.SHADE, 0.80))
		UI.fill(self, Rect2(0, 0, size.x, UI.hair), UI.LINE_HI)
		UI.draw_text(self, "cond", Vector2(10, 17), "TEAM ECONOMY", 13, UI.MUTED)
		for i in _rows.size():
			var mine: bool = _rows[i]["id"] == MatchManager.local_id
			var y := HEAD + i * ROW
			if mine:
				UI.fill(self, Rect2(0, y, size.x, ROW), Color(UI.ACCENT, 0.12))
				UI.fill(self, Rect2(0, y, 3, ROW), UI.ACCENT)
			UI.draw_text(self, "bold", Vector2(10, y + 16.5), UI.cut("bold", _rows[i]["name"], 14, size.x - 132.0), 14, UI.ACCENT if mine else UI.TEXT)
			_gun(_rows[i]["weapon"], Vector2(size.x - 72.0, y + ROW * 0.5), 38.0)
			UI.draw_num(self, "num", Vector2(size.x - 70.0, y + 17.0), UI.money(_rows[i]["money"]), 16, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, 60.0)

	func _paint_strip() -> void:
		var w := (size.x + 4.0) / _rows.size()
		for i in _rows.size():
			var mine: bool = _rows[i]["id"] == MatchManager.local_id
			var r := Rect2(i * w, 0, w - 4.0, STRIP)
			UI.fill(self, r, Color(HudParts.SHADE, 0.72))
			UI.fill(self, Rect2(r.position, Vector2(r.size.x, 2 if mine else UI.hair)), UI.ACCENT if mine else UI.LINE_HI)
			UI.draw_text(self, "bold", Vector2(r.position.x + 9, 18), UI.cut("bold", _rows[i]["name"], 14, r.size.x - 18.0), 14, UI.ACCENT if mine else UI.TEXT)
			UI.draw_num(self, "num", Vector2(r.position.x + 9, 40), UI.money(_rows[i]["money"]), 19, UI.ACCENT)
			_gun(_rows[i]["weapon"], Vector2(r.end.x - 9.0, 33), 44.0)

	func _gun(id: String, right: Vector2, wide: float) -> void:
		if Icons.on_sheet(id):
			var h := minf(14.0, wide / Icons.width(id, 1.0))
			Icons.draw(self, id, right - Vector2(Icons.width(id, h), 0), h, UI.MUTED)
