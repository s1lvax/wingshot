class_name Badges
extends RefCounted
## Medals and kill milestones: their names and their badges. The badges are pictures; the ones drawn here in code from
## three shapes of a bird of prey (feather, claw, eye) stand in for a missing file. Ids are the match's (medal_earned,
## milestone_reached).

const STEEL := Color("#9fb0b8")
const DIR := "res://assets/ui/badges/" # medal_<id>.png and tier_<kills>.png, sculpted metal and enamel, 512 px
## Rarest first: this order decides which three pop up when a kill earns more, and how Career lists them.
const MEDALS := {
	"clutch": ["Clutch", UI.ACCENT], "triple": ["Triple", UI.ACCENT], "wallrun_kill": ["Wall Run", STEEL],
	"through_smoke": ["Through Smoke", STEEL], "wallbang": ["Wallbang", UI.ACCENT], "noscope": ["No Scope", UI.TEXT],
	"airborne": ["Airborne", STEEL], "double": ["Double", UI.TEXT], "first_blood": ["First Blood", UI.DANGER],
	"quickscope": ["Quickscope", UI.ACCENT], "longshot": ["Longshot", UI.ACCENT], "headshot": ["Headshot", UI.DANGER],
	"one_shot": ["One Shot", UI.TEXT],
}
## Kills in one life, name, colour. The last is for every kill after the thirtieth. (The first six are the career's ranks too.)
const TIERS := [
	[5, "Fledgling", Color("#8c8672")], [10, "Talon", Color("#b08a5a")], [15, "Raptor", STEEL],
	[20, "Stoop", Color("#e3dccb")], [25, "Apex", UI.ACCENT], [30, "Wingshot", Color("#ff7a3d")], [31, "Unstoppable", Color("#ff4d2e")],
]

## Medals earned this match: combatant id -> {medal id: count}. The HUD fills it, the scoreboard reads it.
static var tally: Dictionary = {}

static func add(player_id: String, medal_id: String) -> void:
	if not tally.has(player_id):
		tally[player_id] = {}
	tally[player_id][medal_id] = int(tally[player_id].get(medal_id, 0)) + 1

static func count(player_id: String) -> int:
	var n := 0
	for v: int in tally.get(player_id, {}).values():
		n += v
	return n

## A player's most earned medals this match: [[medal id, count], ...], most first.
static func top(player_id: String, most: int = 3) -> Array:
	var out: Array = []
	var mine: Dictionary = tally.get(player_id, {})
	for id: String in mine:
		out.append([id, int(mine[id])])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1] or (a[1] == b[1] and rank(a[0]) < rank(b[0])))
	return out.slice(0, most)

## The milestone a kill count has reached, -1 below the first.
static func tier_of_kills(kills: int) -> int:
	var t := -1
	for i in TIERS.size():
		if kills >= int(TIERS[i][0]):
			t = i
	return t

## 0 = the rarest medal.
static func rank(id: String) -> int:
	return MEDALS.keys().find(id)

static func medal_name(id: String) -> String:
	return str(MEDALS[id][0]) if MEDALS.has(id) else id.capitalize()

static func medal_color(id: String) -> Color:
	return MEDALS[id][1] if MEDALS.has(id) else UI.ACCENT

## The match names a tier by its kills (5 to 30, more than that is the last one). -1 = not a tier.
static func tier_index(kills: int) -> int:
	if kills > 30:
		return TIERS.size() - 1
	for i in TIERS.size():
		if kills == int(TIERS[i][0]):
			return i
	return -1

static func _feather(ci: CanvasItem, base: Vector2, tip: Vector2, col: Color, wide: float = 0.28) -> void:
	var d := tip - base
	var n := d.orthogonal() * wide
	ci.draw_colored_polygon(PackedVector2Array([base, base + d * 0.3 + n, base + d * 0.75 + n * 0.8, tip, base + d * 0.75 - n * 0.8, base + d * 0.3 - n]), col)
	ci.draw_line(base - d * 0.18, base + d * 0.8, Color(0, 0, 0, col.a * 0.55), maxf(1.0, d.length() * 0.05))

static func _claw(ci: CanvasItem, root: Vector2, tip: Vector2, col: Color) -> void:
	ci.draw_colored_polygon(claw_points(root, tip), col)

static func claw_points(root: Vector2, tip: Vector2) -> PackedVector2Array:
	var d := tip - root
	var n := d.orthogonal()
	return PackedVector2Array([root - n * 0.12, root + n * 0.22, root + d * 0.5 + n * 0.36, tip, root + d * 0.55 + n * 0.12])

static func _eye(ci: CanvasItem, c: Vector2, r: float, col: Color, open: bool = true) -> void:
	var w := maxf(1.5, r * 0.2)
	if open:
		ci.draw_arc(c, r, 0, TAU, 24, col, w, true)
		ci.draw_circle(c, r * 0.42, col)
	else:
		ci.draw_arc(c, r, 0.25, PI - 0.25, 12, col, w, true)
	# the brow of a hawk: a hard slanted line over the eye
	ci.draw_line(c + Vector2(-r * 1.5, -r * 1.45), c + Vector2(r * 1.5, -r * 0.95), col, w * 1.3, true)

## The plate every badge sits on: a pointed shield.
static func _plate(ci: CanvasItem, c: Vector2, s: float, col: Color, a: float) -> void:
	var pts := PackedVector2Array()
	for p: Vector2 in [Vector2(0, -1), Vector2(0.86, -0.56), Vector2(0.86, 0.3), Vector2(0, 1), Vector2(-0.86, 0.3), Vector2(-0.86, -0.56)]:
		pts.append(c + p * s)
	ci.draw_colored_polygon(pts, Color(0.07, 0.068, 0.055, 0.92 * a))
	pts.append(pts[0])
	ci.draw_polyline(pts, Color(col, a), maxf(1.5, s * 0.07), true)

## A badge as a picture: small ones from the icon sheet, large ones from their own file. False when there is none.
static func _picture(ci: CanvasItem, file: String, c: Vector2, s: float, a: float) -> bool:
	var r := Rect2(c - Vector2(s, s) * 1.12, Vector2(s, s) * 2.24)
	if r.size.y * UI.scale <= 170.0 and Icons.on_sheet(file):
		Icons.put(ci, file, r, Color(1, 1, 1, a))
		return true
	var tex := UI.icon(DIR + file + ".png")
	if tex != null:
		ci.draw_texture_rect(tex, r, false, Color(1, 1, 1, a))
	return tex != null

## A medal, s = half its height.
static func draw_medal(ci: CanvasItem, id: String, c: Vector2, s: float, a: float = 1.0) -> void:
	if _picture(ci, "medal_" + id, c, s, a):
		return
	var base: Color = MEDALS[id][1] if MEDALS.has(id) else UI.TEXT
	var col := Color(base, a)
	_plate(ci, c, s, base, a)
	var u := s * 0.5 # glyph unit
	match id:
		"one_shot":
			_feather(ci, c + Vector2(0, u), c + Vector2(0, -u * 1.1), col)
		"double":
			for x: float in [-0.45, 0.45]:
				_feather(ci, c + Vector2(x * u * 0.5, u), c + Vector2(x * u * 1.5, -u), col, 0.22)
		"triple":
			for x: float in [-0.8, 0.0, 0.8]:
				_feather(ci, c + Vector2(x * u * 0.4, u), c + Vector2(x * u * 1.5, -u * (1.1 - absf(x) * 0.25)), col, 0.2)
		"headshot":
			_eye(ci, c + Vector2(0, u * 0.25), u * 0.62, col)
		"noscope":
			_eye(ci, c + Vector2(0, u * 0.1), u * 0.62, col, false)
		"through_smoke":
			_eye(ci, c + Vector2(0, -u * 0.05), u * 0.5, col)
			for y: float in [0.75, 1.1]:
				var wave := PackedVector2Array()
				for i in 9:
					wave.append(c + Vector2((i / 8.0 - 0.5) * u * 2.2, y * u + sin(i * 1.6) * u * 0.1))
				ci.draw_polyline(wave, col, maxf(1.2, u * 0.11), true)
		"quickscope":
			# a hooked beak, and the two lines of something fast
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.9, -u * 0.7), c + Vector2(u * 0.5, -u * 0.6), c + Vector2(u, u * 0.1), c + Vector2(u * 0.55, u * 0.95), c + Vector2(u * 0.45, u * 0.1), c + Vector2(-u * 0.9, u * 0.05)]), col)
			for y: float in [0.45, 0.85]:
				ci.draw_line(c + Vector2(-u * 1.1, y * u), c + Vector2(-u * 0.1, y * u), col, maxf(1.2, u * 0.12))
		"longshot":
			_feather(ci, c + Vector2(-u * 0.2, u * 0.2), c + Vector2(u * 1.15, -u * 0.95), col, 0.2)
			for i in 3:
				var p := c + Vector2(-u * (0.45 + i * 0.3), u * (0.4 + i * 0.25))
				ci.draw_line(p + Vector2(-u * 0.16, -u * 0.2), p + Vector2(u * 0.16, u * 0.2), col, maxf(1.2, u * 0.12))
		"wallbang":
			ci.draw_rect(Rect2(c + Vector2(-u * 0.16, -u * 1.1), Vector2(u * 0.32, u * 2.2)), Color(col, a * 0.5))
			_claw(ci, c + Vector2(-u * 1.1, -u * 0.5), c + Vector2(u * 1.1, u * 0.45), col)
		"airborne":
			for side: float in [-1.0, 1.0]:
				for i in 3:
					_feather(ci, c + Vector2(side * u * 0.1, u * 0.6), c + Vector2(side * u * (1.2 - i * 0.35), -u * (0.3 + i * 0.4)), col, 0.17)
		"wallrun_kill":
			ci.draw_rect(Rect2(c + Vector2(-u * 1.05, -u * 1.1), Vector2(u * 0.3, u * 2.2)), Color(col, a * 0.5))
			for i in 3:
				_feather(ci, c + Vector2(-u * 0.6, u * 0.7), c + Vector2(u * (1.1 - i * 0.4), -u * (0.2 + i * 0.4)), col, 0.17)
		"first_blood":
			_claw(ci, c + Vector2(-u * 0.5, -u * 1.0), c + Vector2(u * 0.2, u * 0.35), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(u * 0.35, u * 0.4), c + Vector2(u * 0.65, u * 0.9), c + Vector2(u * 0.35, u * 1.2), c + Vector2(u * 0.05, u * 0.9)]), col)
		"clutch":
			for x: float in [-1.0, 0.0, 1.0]:
				_claw(ci, c + Vector2(x * u * 0.75, -u * 0.95), c + Vector2(x * u * 0.15, u * 1.05), col)
		_:
			_feather(ci, c + Vector2(0, u), c + Vector2(0, -u), col)

## A milestone in a table row, small. Returns the width.
static func draw_tier_row(ci: CanvasItem, i: int, pos: Vector2, a: float = 1.0) -> float:
	draw_tier(ci, i, pos + Vector2(16, 0), 15.0, a)
	return 32.0

## A milestone: spread wings, one more feather a side with each tier.
static func draw_tier(ci: CanvasItem, i: int, c: Vector2, s: float, a: float = 1.0) -> void:
	i = clampi(i, 0, TIERS.size() - 1)
	if _picture(ci, "tier_%d" % TIERS[i][0], c, s, a):
		return
	var base: Color = TIERS[i][2]
	var col := Color(base, a)
	var n := i + 1
	for side: float in [-1.0, 1.0]:
		for k in n:
			var f := k / float(maxi(1, n - 1)) if n > 1 else 0.5
			var ang := lerpf(-0.15, -1.25, f) # from nearly flat to nearly upright
			var length := s * lerpf(1.55, 0.95, f)
			_feather(ci, c + Vector2(side * s * 0.28, s * 0.25), c + Vector2(side * cos(ang), sin(ang)) * length + Vector2(side * s * 0.28, s * 0.25), col, 0.15)
	_plate(ci, c, s * 0.62, base, a)
	_claw(ci, c + Vector2(-s * 0.18, -s * 0.34), c + Vector2(s * 0.1, s * 0.36), col)
