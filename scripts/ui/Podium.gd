class_name Podium
extends Control
## The end of a match: your side on the terrace over the river (LineupStage), proud or beaten, or the best three where
## everybody plays alone, with their names over them. Under them what the match did for you.

const EDGE := 64.0

var view := Backstage.new()
var _list: Array = []
var _tags := Tags.new()
var _rank := RankGain.new()
var _did := Did.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
	_tags.podium = self
	add_child(_tags)
	UI.full(_tags)
	for c: Control in [_rank, _did]:
		add_child(c)
	_rank.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_rank.offset_left = EDGE
	_rank.offset_right = EDGE + 580
	_did.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_did.offset_left = -EDGE - 580
	_did.offset_right = -EDGE
	for c: Control in [_rank, _did]:
		c.offset_top = -240
		c.offset_bottom = -124

## `ranked` = the scoreboard's rows, best first.
func line_up(ranked: Array, won: bool, points_before: int) -> void:
	var mine: String = MatchManager.local_combatant()["team"]
	var rows := ranked.slice(0, 3) if UI.solo() else ranked.filter(func(r: Dictionary) -> bool: return r["team"] == mine)
	_list.clear()
	for r: Dictionary in rows.slice(0, 5):
		var c: Dictionary = MatchManager.combatants.get(r["id"], {})
		var side := "attack" if UI.solo() else str(r["team"])
		_list.append({"id": r["id"], "name": r["name"], "kills": r["kills"], "tier": Badges.tier_of_kills(int(r["best_streak"])), "side": side,
			"skin": c["skin"] if str(c.get("skin", "")) != "" else ("radar" if side == "defense" else "veto"), "weapon_id": str(c.get("weapon", "")), "finish": str(c.get("finishes", {}).get(c.get("weapon", ""), ""))})
	var stage := LineupStage.new()
	stage.show_players(_list, won or UI.solo()) # (the best three have nothing to hang their heads for)
	view.put(stage)
	stage.ready_to_show.connect(_arrived)
	_tags.visible = false
	_rank.set_up(points_before)
	_did.ranked = ranked
	Motion.enter(_rank, 0.35, Vector2(-40, 0))
	Motion.enter(_did, 0.40, Vector2(40, 0))

## The match has been written into your record: now the points run.
func count() -> void:
	_rank.count()

func _arrived() -> void:
	_tags.play_in()
	await get_tree().create_timer(0.6).timeout # the picture has faded in: the town behind it is not drawn any more
	if view.is_visible_in_tree() and view.stage != null:
		get_viewport().disable_3d = true

## The flat things make room for the scoreboard and come back; the picture stays.
func aside(on: bool) -> void:
	view.resting = on
	for c: Control in [_tags, _rank, _did]:
		if on:
			Motion.leave(c, Vector2(0, 20))
		else:
			Motion.enter(c, 0.0, Vector2(0, 20))

func clear() -> void:
	if view.stage == null:
		return
	view.put(null)
	get_viewport().disable_3d = false

# ------------------------------------------------------------------ the names
class Tags extends Control:
	var podium: Podium
	var _t := 1.0
	var _up := PackedFloat32Array() # how far each has moved up, out of a better player's name
	var _delta := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _ready() -> void:
		UI.only_when_shown(self)
	func play_in() -> void:
		visible = true
		modulate.a = 1.0
		_t = 1.0
		if not Motion.still():
			_t = 0.0
			Motion.tween(self, "t").tween_property(self, "_t", 1.0, 0.7).set_delay(0.5)
	func _process(delta: float) -> void:
		_delta = delta
		queue_redraw()
	func _draw() -> void:
		if podium.view.stage == null:
			return
		var at: Array[Vector3] = (podium.view.stage as LineupStage).heads()
		var taken: Array[Rect2] = []
		_up.resize(at.size())
		UI.ink_begin(self)
		for i in mini(at.size(), podium._list.size()):
			var p: Dictionary = podium._list[i]
			var k := clampf(_t * 2.4 - i * 0.3, 0.0, 1.0)
			var c := podium.view.spot(at[i])
			var s := 36 if i == 0 else 25
			var ink := UI.ACCENT if p["id"] == MatchManager.local_id else UI.TEXT
			var name := str(p["name"]).to_upper()
			var w := maxf(UI.text_w("head", name, s) + 22.0, 92.0)
			var here := Rect2(c.x - w * 0.5, c.y - s - 26, w, s + 38)
			var free := here
			while taken.any(free.intersects):
				free.position.y -= 4.0
			taken.append(free)
			_up[i] = lerpf(_up[i], free.position.y - here.position.y, 1.0 if k <= 0.0 or Motion.still() else 1.0 - exp(-10.0 * _delta))
			if k <= 0.0:
				continue
			if _up[i] < -8.0:
				UI.fill(self, Rect2(c.x, c.y + _up[i] + 10, UI.hair, -_up[i] - 4), Color(UI.TEXT, 0.4 * k))
			c.y += _up[i]
			UI.draw_strip(self, Rect2(c.x - w * 0.5 - 8, c.y - s - 26, w + 16, s + 34), k)
			UI.fill(self, Rect2(c.x - w * 0.5 * k, c.y + 8, w * k, 2), Color(ink if p["id"] == MatchManager.local_id else UI.team_color(p["side"]) if not UI.solo() else UI.TEXT, k))
			UI.draw_text_sh(self, "head", Vector2(c.x - 200, c.y - 20), Motion.scramble(name, k), s, Color(ink, k), HORIZONTAL_ALIGNMENT_CENTER, 400)
			UI.draw_num(self, "num", Vector2(c.x - 50, c.y + 1), str(int(p["kills"])), 20, Color(UI.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER, 100)
			Icons.draw(self, "skull", Vector2(c.x - 38, c.y - 6), 15, Color(UI.TEXT, 0.7 * k))
			if int(p["tier"]) >= 0:
				Badges.draw_tier(self, p["tier"], Vector2(c.x + 32, c.y - 6), 12, k)
		UI.ink_end()

# ------------------------------------------------------------------ your rank, and what this match added to it
class RankGain extends Control:
	var _from := 0
	var _till := 0
	var _flash := 0.0:
		set(v):
			_flash = v
			queue_redraw()
	var _at := 0.0:
		set(v):
			if int(Rank.at(int(v))["level"]) > int(Rank.at(int(_at))["level"]) and v > _at and _at > 0.0:
				_flash = 1.0
				Motion.to(self, "_flash", 0.0, 0.6)
			_at = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var g := Glass.make(0, 0.80, 18.0)
		g.show_behind_parent = true
		add_child(g)
		UI.full(g)
	func set_up(before: int) -> void:
		_from = before
		_till = before
		_at = before
	func count() -> void:
		_till = Rank.points(UI.profile())
		if Motion.still():
			_at = _till
		else:
			Motion.tween(self, "at").tween_property(self, "_at", float(_till), 1.3).set_delay(0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	func _draw() -> void:
		var r := Rank.at(int(_at))
		var w := size.x
		if _flash > 0.0:
			Icons.put(self, "glow", Rect2(-90, -92, 300, 300), Color(UI.ACCENT, _flash))
			draw_rect(Rect2(1, 1, w - 2, size.y - 2), Color(UI.ACCENT, 0.25 * _flash))
		Badges.draw_tier(self, r["tier"], Vector2(60, 58), 42.0 * (1.0 + 0.25 * _flash))
		UI.draw_text(self, "head", Vector2(120, 44), "%s %d" % [r["name"], r["level"]], 34, UI.TEXT)
		if int(_at) > _from:
			UI.draw_num(self, "num", Vector2(0, 44), "+%d" % (int(_at) - _from), 36, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 24)
		var n := 40
		var cell := (w - 144.0) / n
		var on := float(r["into"]) / float(r["need"]) * n
		for i in n:
			draw_rect(Rect2(120 + i * cell, 60, cell - 3.0, 12), UI.ACCENT if on >= i + 0.5 else Color(1, 1, 1, 0.13))
		UI.draw_text(self, "cond", Vector2(120, 98), "%d / %d" % [r["into"], r["need"]], 16, UI.MUTED)
		UI.draw_text(self, "cond", Vector2(0, 98), "LEVEL %d" % (int(r["level"]) + 1), 16, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, w - 24)

# ------------------------------------------------------------------ your match in three numbers, and its medals
class Did extends Control:
	const NUMBERS := 286.0
	const MEDAL := 74.0
	var ranked: Array = []:
		set(v): # as wide as what there is to show
			ranked = v
			offset_left = offset_right - NUMBERS - MEDAL * Badges.top(MatchManager.local_id, 4).size()
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var g := Glass.make(0, 0.80, 18.0)
		g.show_behind_parent = true
		add_child(g)
		UI.full(g)
	func _draw() -> void:
		var me: Dictionary = {}
		var place := 0
		for i in ranked.size():
			if ranked[i]["id"] == MatchManager.local_id:
				me = ranked[i]
				place = i + 1
		if me.is_empty():
			return
		var x := 14.0
		for c: Array in [["PLACE", str(place)], ["KILLS", str(int(me["kills"]))], ["DEATHS", str(int(me["deaths"]))]]:
			UI.draw_num(self, "digit", Vector2(x, 72), c[1], 68, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 88)
			UI.draw_text(self, "cond", Vector2(x, 98), c[0], 15, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 88)
			x += 88.0
		x = NUMBERS - 12.0
		for m: Array in Badges.top(MatchManager.local_id, 4):
			Badges.draw_medal(self, m[0], Vector2(x + MEDAL * 0.5, 48), 28)
			UI.draw_num(self, "num", Vector2(x, 102), str(m[1]), 22, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, MEDAL)
			x += MEDAL
