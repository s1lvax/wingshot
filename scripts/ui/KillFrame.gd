class_name KillFrame
extends Control
## The frame round a killcam, your own and the final one: two dark bars that meet while the picture changes and part
## again. They say who shot, with what, from how far, whom, and what it earned. The time runs along the lower one, with a
## mark where the shot lands. Nothing is drawn between them. A killer who has a banner on has it in the lower one, its emblem
## before their name, and its colour along the edges.

const TOP := 64.0
const FOOT := 100.0
const SHUT := 0.14 # seconds for the bars to meet
const OPEN := 0.26 # and to come to rest
const BAR := UI.INK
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

## True during the frame in which the shot lands.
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
	_paint_medals()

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
	var flare := clampf(1.0 - since / 0.25, 0.0, 1.0) if since >= 0.0 and not Motion.still() else 0.0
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
	var edge := UI.EDGE
	var title := "FINAL KILL" if final else "KILLCAM"
	var ink := UI.ACCENT if final else UI.TEXT
	UI.fill(self, Rect2(edge, ty + 18, 3, 28), ink)
	UI.draw_text(self, "stencil", Vector2(edge + 16, ty + 44), title, 34, ink)
	if final:
		var fell := str(_kill.get("victim", "")).to_upper()
		var wide := minf(428.0, UI.text_w("head", fell, 26))
		UIData.draw_fit(self, "head", Vector2(w - edge - wide, ty + 41), fell, 26, _side(_foe(), 1.0 if since < 0.0 else 0.65), wide, HORIZONTAL_ALIGNMENT_RIGHT)
		Icons.draw(self, "skull", Vector2(w - edge - wide - 32, ty + 32), 20, UI.DANGER if since >= 0.0 else UI.MUTED)
	else:
		UI.draw_text(self, "cond", Vector2(edge, ty + 38), "PRESS ANY KEY TO SKIP", 16, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, w - 2 * edge)
	if _len > 0.1:
		UI.fill(self, Rect2(0, fy - 1, w * clampf(_t / _len, 0.0, 1.0), 3), UI.ACCENT)
		UI.fill(self, Rect2(w * _hit / _len - 1, fy - 5, 2, 11), UI.TEXT)
	var x := EMBLEM + 78.0 if _banner.visible else edge
	var name := str(_kill.get("killer", "")).to_upper()
	var team := _side(str(_kill.get("killer_team", "")))
	UI.draw_text(self, "cond", Vector2(x, fy + 29), "KILLED BY" if not final else "FINAL KILL BY", 14, UI.MUTED)
	UIData.draw_fit(self, "head", Vector2(x, fy + 75), name, 44, team, 360)
	x += 388.0
	UI.fill(self, Rect2(x, fy + 20, UI.hair, 60), UI.LINE_HI)
	x += 26.0
	var gun := str(_kill.get("weapon_id", ""))
	if Icons.on_sheet(gun):
		var tall := minf(44.0, 150.0 / Icons.width(gun, 1.0))
		x += Icons.draw(self, gun, Vector2(x, fy + 50), tall, UI.TEXT) + 22
	var weapon := UI.weapon_name(gun) if gun != "" else str(_kill.get("weapon", "")).to_upper()
	UIData.draw_fit(self, "head", Vector2(x, fy + 46), weapon, 26, UI.TEXT, 230)
	var far := "%d M" % roundi(float(_kill.get("distance", 0.0)))
	UI.draw_text(self, "num", Vector2(x, fy + 74), far, 22, UI.MUTED)
	x += UI.text_w("num", far, 22) + 14
	for tag in HudParts.Feed.tag_icons(_kill):
		x += Icons.draw(self, tag, Vector2(x, fy + 66), 17, UI.ACCENT) + 8

func _paint_medals() -> void:
	var medals: Array = _kill.get("medals", [])
	if medals.is_empty():
		return
	var each := minf(116.0, 460.0 / medals.size())
	var x := size.x - UI.EDGE - each * medals.size()
	for i in medals.size():
		var age := _t - _hit - i * 0.09 if _len > 0.1 else 9.0
		if age >= 0.0:
			var a := 1.0 if Motion.still() else clampf(age / 0.16, 0.0, 1.0)
			var c := Vector2(x + each * 0.5, _foot() + 40.0)
			Badges.draw_medal(self, medals[i], c, minf(29.0, each * 0.40), a)
			UIData.draw_fit(self, "cond", Vector2(x + 2, _foot() + 87), Badges.medal_name(medals[i]).to_upper(), 14, Color(UI.TEXT, a), each - 4, HORIZONTAL_ALIGNMENT_CENTER)
		x += each

func _foe() -> String:
	return str(MatchManager.combatants.get(str(_kill.get("victim_id", "")), {}).get("team", ""))

static func _side(team: String, a: float = 1.0) -> Color:
	return Color(UI.team_color(team) if team in ["attack", "defense"] and not UI.solo() else UI.TEXT, a)
