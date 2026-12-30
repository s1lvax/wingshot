class_name Podium
extends Control
## The end of a match: your side on the terrace over the river (LineupStage), proud or beaten, or the best three where
## everybody plays alone, with their names over them, each on the banner its owner has on. Under them what the match did for
## you.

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
		_list.append({"id": r["id"], "name": r["name"], "kills": r["kills"], "banner": str(c.get("mythic", {}).get("banner", "")), "tier": Badges.tier_of_kills(int(r["best_streak"])), "side": side,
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
	var _up := PackedFloat32Array() # how far each has moved up into the second row
	var _beside := false # they all stand beside each other by now, in one row,
	var _row := 0.0      # and how far they are with that
	var _delta := 0.0
	var _banners: Array[MythicArt] = []
	const EMBLEM := 46.0 # the room a banner takes beside a name, for its emblem
	const TOP := 188.0 # no name goes under the band
	const LONGEST := [210.0, 150.0] # the letters of the best's name and of the others': five have to fit beside each other
	const NEAR := 60.0 # so little aside a name is still over its owner
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _ready() -> void:
		UI.only_when_shown(self)
	func play_in() -> void:
		visible = true
		modulate.a = 1.0
		for b in _banners:
			b.queue_free()
		_banners.clear()
		for p: Dictionary in podium._list:
			var b := MythicArt.new("banner", p["banner"])
			b.show_behind_parent = true
			b.modulate.a = 0.0
			b.zoom = 0.85
			add_child(b)
			_banners.append(b)
		_beside = false
		_t = 1.0
		if not Motion.still():
			_t = 0.0
			Motion.tween(self, "t").tween_property(self, "_t", 1.0, 0.7).set_delay(0.5)
	func _process(delta: float) -> void:
		_delta = delta
		queue_redraw()
	## How far each of these moves for none to be over another: in one row, the best in the middle and the others outwards as they
	## stand, or with the ones named in `upper` in a second row over it, wherever they would cover somebody.
	static func spread(cards: Array[Rect2], upper: Array = []) -> PackedVector2Array:
		var by := PackedVector2Array()
		by.resize(cards.size())
		var rows := [[], []]
		for i in cards.size():
			rows[int(i in upper)].append(i)
		for row: Array in rows:
			var left := INF
			var right := -INF
			for i: int in row:
				if i > 0 and cards[i].get_center().x < cards[0].get_center().x:
					by[i].x = minf(left - 4.0 - cards[i].end.x, 0.0)
				elif i > 0:
					by[i].x = maxf(right + 4.0 - cards[i].position.x, 0.0)
				left = minf(left, cards[i].position.x + by[i].x)
				right = maxf(right, cards[i].end.x + by[i].x)
		var top := INF
		for j: int in rows[0]:
			top = minf(top, cards[j].position.y)
		for i: int in rows[1]:
			if rows[0].any(func(j: int) -> bool: return absf(cards[i].get_center().x + by[i].x - cards[j].get_center().x - by[j].x) < (cards[i].size.x + cards[j].size.x) * 0.5 + 4.0):
				by[i].y = minf(top - 4.0 - cards[i].end.y, 0.0)
		return by
	## On the way from two rows (0) to one (1): first aside, then down, so that none crosses another.
	static func between(two: Vector2, one: Vector2, way: float) -> Vector2:
		return Vector2(lerpf(two.x, one.x, smoothstep(0.0, 0.5, way)), lerpf(two.y, one.y, smoothstep(0.5, 1.0, way)))
	func _draw() -> void:
		if podium.view.stage == null:
			return
		var at: Array[Vector3] = (podium.view.stage as LineupStage).heads()
		var cards: Array[Rect2] = []
		var fit := PackedFloat32Array() # how much smaller each name is written
		for i in mini(at.size(), podium._list.size()):
			var s := 36 if i == 0 else 25
			var long := UI.text_w("head", str(podium._list[i]["name"]).to_upper(), s)
			fit.append(minf(LONGEST[mini(i, 1)] / maxf(long, 1.0), 1.0))
			var w := maxf(long * fit[i] + 22.0, 92.0) + (EMBLEM if podium._list[i]["banner"] != "" else 0.0)
			var c := podium.view.spot(at[i])
			cards.append(Rect2(c.x - w * 0.5, maxf(c.y - s - 26, TOP), w, s + 38))
		var one := spread(cards)
		var two := spread(cards, [1, 2])
		_up.resize(cards.size())
		# In two rows while the camera is still at their side, as long as there is room under the band; then in one for good
		var far := 0.0
		var top := INF
		for i in cards.size():
			far = maxf(far, absf(one[i].x))
			top = minf(top, cards[i].position.y + two[i].y)
		_beside = _beside or far < NEAR or top < TOP + 10.0 # (they rise a little more until they are there)
		_row = move_toward(_row, 1.0, _delta / 0.6) if _beside and _t > 0.0 and not Motion.still() else float(_beside)
		UI.ink_begin(self)
		for i in cards.size():
			var p: Dictionary = podium._list[i]
			var k := clampf(_t * 2.4 - i * 0.3, 0.0, 1.0)
			var s := 36 if i == 0 else 25
			var ink := UI.ACCENT if p["id"] == MatchManager.local_id else UI.TEXT
			var name := str(p["name"]).to_upper()
			var banner := _banners[i] if i < _banners.size() and _banners[i].visible else null
			var room := EMBLEM if banner != null else 0.0
			var w := cards[i].size.x - room
			_up[i] = lerpf(_up[i], two[i].y, 1.0 if k <= 0.0 or Motion.still() else 1.0 - exp(-10.0 * _delta))
			var by := between(Vector2(two[i].x, _up[i]), one[i], _row)
			if k <= 0.0:
				continue
			var card := Rect2(cards[i].position + by, Vector2(w + room, s + 36))
			if by.y < -8.0:
				UI.fill(self, Rect2(cards[i].get_center().x, card.end.y, UI.hair, -by.y - 4), Color(UI.TEXT, 0.4 * k))
			var c := card.position + Vector2(room + w * 0.5, s + 26) # the middle of the name
			if banner == null:
				UI.draw_strip(self, card.grow_individual(8, 0, 8, -2), k)
			else:
				banner.position = card.position
				banner.size = card.size
				banner.at = room * 0.56 / card.size.x
				banner.modulate.a = k
				UI.draw_fade(self, Rect2(card.position.x + room - 8, card.position.y, 20, card.size.y), Color(UI.INK, 0.66 * k), true)
				UI.fill(self, Rect2(card.position.x + room + 12, card.position.y, w - 12, card.size.y), Color(UI.INK, 0.66 * k))
				UI.outline(self, card, Color(MythicCatalog.about("banner", banner.id)["color"], 0.9 * k), 1.0)
			UI.fill(self, Rect2(c.x - w * 0.5 * k, c.y + 8, w * k, 2), Color(ink if p["id"] == MatchManager.local_id else UI.team_color(p["side"]) if not UI.solo() else UI.TEXT, k))
			var high := int(s * fit[i])
			UI.draw_text_sh(self, "head", Vector2(c.x - 200, c.y - 20 - (s - high) * 0.35), Motion.scramble(name, k), high, Color(ink, k), HORIZONTAL_ALIGNMENT_CENTER, 400)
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
