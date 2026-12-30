class_name KillFrame
extends Control
## The frame round a killcam, your own and the final one: two dark bars that meet while the picture changes and part
## again. They say who shot, with what, from how far, whom, and what it earned. The time runs along the lower one, with a
## mark where the shot lands. Nothing is drawn between them. A killer who has a banner on has it in the lower one, its emblem
## before their name, and its colour along the edges.

const TOP := 78.0
const FOOT := 122.0
const SHUT := 0.14 # seconds for the bars to meet
const OPEN := 0.26 # and to come to rest
const BAR := Color(0.016, 0.018, 0.021)
const EMBLEM := 112.0 # from the edge of the screen to the middle of a banner's emblem

## 0 = off the screen, 1 = round the picture, 2 = closed.
var bars := 0.0:
	set(v):
		bars = v
		visible = v > 0.001
		_lay_banner()
		queue_redraw()
var final := false
var _kill: Dictionary = {} # with the keys of kill_logged
var _age := 0.0  # since the frame came up
var _t := 0.0    # where the playback is
var _len := 1.0
var _hit := 0.0  # when in it the shot lands
var _banner := MythicArt.new()

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_banner.show_behind_parent = true
	add_child(_banner)
	resized.connect(_lay_banner)

## A new kill to frame. `length` and `hit_at` in seconds of its playback; 0 = there is no playback to show.
func frame(kill: Dictionary, p_final: bool, length: float = 0.0, hit_at: float = 0.0) -> void:
	_kill = kill
	final = p_final
	_len = maxf(length, 0.01)
	_hit = hit_at
	_t = 0.0
	_age = 0.0
	_banner.show_art("banner", str(MatchManager.combatants.get(str(kill.get("killer_id", "")), {}).get("mythic", {}).get("banner", "")))
	_lay_banner()

## The banner lies in the lower bar and goes where that goes.
func _lay_banner() -> void:
	_banner.position = Vector2(0, _foot())
	_banner.size = Vector2(size.x, FOOT)
	_banner.at = EMBLEM / maxf(size.x, 1.0)

func follow(t: float, delta: float) -> void:
	_t = t
	_age += delta
	queue_redraw()

## True in the frame in which the shot lands: the picture gives a jolt.
func lands(t: float) -> bool:
	return _t < _hit and t >= _hit

func shut() -> void:
	if Motion.still():
		return
	Motion.tween(self, "bars").tween_property(self, "bars", 2.0, SHUT).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

## From closed (a cut has just happened behind the bars) to round the picture, or off the screen.
func part(to: float) -> void:
	if Motion.still():
		Motion.stop(self, "bars")
		bars = to
		return
	bars = 2.0
	Motion.tween(self, "bars").tween_property(self, "bars", to, OPEN).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)

## Pulls the bars off the screen from wherever they are, without closing them first.
func dismiss() -> void:
	Motion.stop(self, "bars")
	if Motion.still() or bars <= 0.001:
		bars = 0.0
		return
	Motion.tween(self, "bars").tween_property(self, "bars", 0.0, OPEN).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)

func _draw() -> void:
	UI.ink_begin(self)
	_paint()
	UI.ink_end()
	_paint_medals() # (after the batch, over the bar: a light that crosses a badge lies on it)

## Where the lower bar begins.
func _foot() -> float:
	return size.y - lerpf(FOOT, size.y * 0.5, maxf(bars - 1.0, 0.0)) + FOOT * (1.0 - minf(bars, 1.0))

func _paint() -> void:
	var w := size.x
	var out := 1.0 - minf(bars, 1.0) # the share still off the screen
	var meet := maxf(bars - 1.0, 0.0)
	var top := lerpf(TOP, size.y * 0.5, meet)
	var ty := -TOP * out
	var fy := _foot()
	var since := _t - _hit # over 0: the shot has landed
	var flare := clampf(1.0 - since / 0.35, 0.0, 1.0) if since >= 0.0 else 0.0
	UI.fill(self, Rect2(0, ty, w, top), BAR)
	var trim := UI.TEXT
	if _banner.visible:
		trim = MythicCatalog.about("banner", _banner.id)["color"]
		UI.fill(self, Rect2(0, fy + FOOT, w, size.y - fy - FOOT), BAR)
		# dark under the words, clear round the emblem and towards the medals
		UI.draw_fade(self, Rect2(EMBLEM + 60, fy, 180, FOOT), Color(BAR, 0.86), true)
		UI.fill(self, Rect2(EMBLEM + 240, fy, w * 0.36, FOOT), Color(BAR, 0.86))
		UI.draw_fade(self, Rect2(EMBLEM + 240 + w * 0.36, fy, w * 0.64 - EMBLEM - 240, FOOT), Color(BAR, 0.86), false)
	else:
		UI.fill(self, Rect2(0, fy, w, size.y - fy), BAR)
	for y: float in [ty + top - 1.0, fy]:
		UI.fill(self, Rect2(0, y, w, UI.hair if not _banner.visible else 2.0), Color(trim, (0.30 if not _banner.visible else 0.85) + 0.7 * flare))
		if meet > 0.0:
			UI.fill(self, Rect2(0, y, w, 2), Color(UI.ACCENT, meet))
	if _kill.is_empty():
		return
	var edge := 64.0
	var say := clampf(_age / 0.22, 0.0, 1.0)
	# above: what this is, and who fell
	var x := edge
	UI.fill(self, Rect2(x, ty + 33, 12, 12), UI.DANGER if fposmod(_age, 1.0) < 0.6 else Color(UI.DANGER, 0.25))
	x += 26
	var title := "FINAL KILL" if final else "KILLCAM"
	UI.draw_text(self, "stencil", Vector2(x, ty + 55), Motion.scramble(title, say), 44, UI.ACCENT if final else UI.TEXT)
	x += UI.text_w("stencil", title, 44) + 22
	if _len > 0.1:
		UI.draw_text(self, "data", Vector2(x, ty + 53), "%+05.2f" % since, 13, Color(UI.TEXT, 0.45))
	x = w - edge
	if final:
		var fell := str(_kill.get("victim", "")).to_upper()
		x -= UI.text_w("head", fell, 28)
		UI.draw_text(self, "head", Vector2(x, ty + 50), fell, 28, _side(_foe(), 1.0 if since < 0.0 else 0.6))
		x -= 34
		Icons.draw(self, "skull", Vector2(x, ty + 40), 24, UI.DANGER if since >= 0.0 else Color(UI.TEXT, 0.35))
	else:
		x -= UI.text_w("cond", "SKIP", 15)
		UI.draw_text(self, "cond", Vector2(x, ty + 46), "SKIP", 15, UI.MUTED)
		var cap := UI.text_w("cond", "ANY KEY", 14) + 16
		x -= cap + 10
		UI.fill(self, Rect2(x, ty + 28, cap, 24), Color(1, 1, 1, 0.09))
		UI.outline(self, Rect2(x, ty + 28, cap, 24), UI.LINE_HI)
		UI.draw_text(self, "cond", Vector2(x, ty + 45), "ANY KEY", 14, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, cap)
	# below: the time, the killer, the weapon
	if _len > 0.1:
		UI.fill(self, Rect2(0, fy - 1, w * clampf(_t / _len, 0.0, 1.0), 3), UI.ACCENT)
		Icons.draw(self, "diamond", Vector2(w * _hit / _len - 7, fy + 0.5), 14, UI.TEXT if since < 0.0 else UI.ACCENT)
	var name := str(_kill.get("killer", "")).to_upper()
	x = edge if not _banner.visible else EMBLEM + 78.0
	UI.draw_text(self, "stencil", Vector2(x, fy + 85), Motion.scramble(name, say), 68, _side(str(_kill.get("killer_team", ""))))
	x += UI.text_w("stencil", name, 68) + 34
	for i in 3:
		Icons.put(self, "slant", Rect2(x, fy + 36, 11 - i * 2, 52), Color(UI.ACCENT, 1.0 - i * 0.3))
		x += 15 - i * 2
	x += 28
	var gun := str(_kill.get("weapon_id", ""))
	if Icons.on_sheet(gun):
		var tall := minf(52.0, 200.0 / Icons.width(gun, 1.0))
		x += Icons.draw(self, gun, Vector2(x, fy + 62), tall, UI.TEXT) + 26
	UI.draw_text(self, "head", Vector2(x, fy + 62), UI.weapon_name(gun), 30, UI.TEXT)
	var far := "%d M" % roundi(float(_kill.get("distance", 0.0)))
	UI.draw_text(self, "num", Vector2(x, fy + 90), far, 24, UI.MUTED)
	x += UI.text_w("num", far, 24) + 14
	for tag in HudParts.Feed.tag_icons(_kill):
		x += Icons.draw(self, tag, Vector2(x, fy + 82), 18, UI.ACCENT) + 8

## What it earned lands on the edge of the bar, one after the other, as it does in the match.
func _paint_medals() -> void:
	var medals: Array = _kill.get("medals", [])
	var each := 122.0
	var x := size.x - 56.0 - each * medals.size()
	for i in medals.size():
		var age := _t - _hit - 0.12 - i * 0.14 if _len > 0.1 else 9.0 # (a still picture has them in place)
		if age > 0.0:
			var a := clampf(age / HudParts.Center.LAND, 0.0, 1.0)
			var c := Vector2(x + each * 0.5, _foot() + 40.0)
			HudParts.Center.flare(self, c, 46.0, age, 1.0, Badges.medal_color(medals[i]))
			Badges.draw_medal(self, medals[i], c + Vector2(0, HudParts.Center.drop_y(age)), 46.0 * HudParts.Center.fall(age), a)
			HudParts.Center.glint(self, "medal_" + str(medals[i]), c, 46.0, age, 1.0)
			UI.draw_text(self, "cond", Vector2(x, _foot() + 111), Badges.medal_name(medals[i]).to_upper(), 14, Color(UI.TEXT, a), HORIZONTAL_ALIGNMENT_CENTER, each)
		x += each

func _foe() -> String:
	return str(MatchManager.combatants.get(str(_kill.get("victim_id", "")), {}).get("team", ""))

static func _side(team: String, a: float = 1.0) -> Color:
	return Color(UI.team_color(team) if team in ["attack", "defense"] and not UI.solo() else UI.TEXT, a)
