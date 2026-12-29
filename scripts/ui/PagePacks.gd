class_name PagePacks
extends Control
## Supply packs: the three kinds, how many there are and the way to the next one at the left; the case itself at the
## right. It shakes, lights up as far as the best thing in it goes, opens, and three cards come out and turn over.

const LEFT := 420.0
const CARD := Vector2(244, 350)
const CARD_GAP := 26.0
const CARD_TOP := 46.0
const CHARGE := 1.5 # seconds: the case shakes and lights up
const LID := 0.6    # it opens
const RISE := 0.55  # a card comes out
const TURN := 0.42  # and turns over
const TRIMS := {"field": Color("#a9c48d"), "tactical": Color("#79d0ea"), "apex": Color("#f0a640")}
const PAINTS := {"field": Color("#57664a"), "tactical": Color("#173c6e"), "apex": Color("#54152f")}

var tier := "field"
var tiles: Dictionary = {} # tier -> PackTile
var cards: Array[Reward] = []
var equips: Array[Tile] = []
var theatre := Theatre.new()
var phase := "idle" # idle, show, done

var _items: Array = []
var _best := 0 # the rarity of the best item
var _clock := 0.0
var _heard := {} # what has sounded in this show
var _next := Next.new()
var _prestige := Tile.new("Prestige", true)
var _sure := 0.0 # seconds left to press Prestige again
var _name := PageLoadout.Title.new()
var _odds := Odds.new()
var _rays := Rays.new()
var _go := Tile.new("Open", true)
var _drag := false

static func waiting() -> int:
	var n := 0
	for t: String in UIData.pack_tiers():
		n += UIData.pack_count(t)
	return n

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left := UI.vbox(8)
	add_child(left)
	left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	left.offset_right = LEFT
	for t: String in UIData.pack_tiers():
		var b := PackTile.new(t)
		b.focus_entered.connect(show_tier.bind(t))
		b.pressed.connect(func() -> void:
			show_tier(t)
			if _go.visible and not _go.disabled:
				_go.grab_focus())
		left.add_child(b)
		tiles[t] = b
	_next.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_next)
	_prestige.custom_minimum_size.y = 72
	_prestige.add_theme_font_size_override("font_size", 34)
	_prestige.pressed.connect(_on_prestige)
	left.add_child(_prestige)
	var right := Control.new()
	right.mouse_filter = Control.MOUSE_FILTER_STOP
	right.gui_input.connect(_on_input)
	add_child(right)
	UI.full(right)
	right.offset_left = LEFT + 20
	for c: Control in [_name, theatre, _rays, _odds]:
		right.add_child(c)
	for c: Control in [_name, theatre, _rays]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		c.offset_bottom = -96
	_name.offset_top = 14
	_odds.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_odds.offset_top = -154
	_odds.offset_bottom = -100
	for i in 3:
		var c := Reward.new()
		c.size = CARD
		right.add_child(c)
		cards.append(c)
		var e := Tile.new("Equip")
		e.size = Vector2(CARD.x, 52)
		e.pressed.connect(equip.bind(i))
		right.add_child(e)
		equips.append(e)
	right.resized.connect(func() -> void: _lay(right.size))
	_go.add_theme_font_override("font", UI.font("stencil"))
	_go.add_theme_font_size_override("font_size", 42)
	_go.pressed.connect(_on_go)
	right.add_child(_go)
	_go.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_go.offset_top = -78
	_reset()
	UI.only_when_shown(self)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree() and phase != "idle":
			_reset())

func _lay(room: Vector2) -> void:
	var wide := CARD.x * 3 + CARD_GAP * 2
	for i in 3:
		cards[i].home = Vector2((room.x - wide) * 0.5 + i * (CARD.x + CARD_GAP), CARD_TOP)
		equips[i].position = cards[i].home + Vector2(0, CARD.y + 12)
	_apply()

func open() -> void:
	_reset()
	var first := "field"
	for t: String in tiles:
		if UIData.pack_count(t) > 0:
			first = t
	tier = ""
	show_tier(first)
	refresh()
	var i := 0
	for t: String in tiles:
		Motion.enter(tiles[t], 0.03 + 0.03 * i, Vector2(-26, 0))
		i += 1
	Motion.enter(_next, 0.12, Vector2(-26, 0))
	Motion.enter(_go, 0.12, Vector2(0, 18))
	_next.play_in(0.12)
	(tiles[first] as Control).grab_focus.call_deferred()
	_sure = 0.0
	_prestige.text = "PRESTIGE"

func refresh() -> void:
	for t: String in tiles:
		(tiles[t] as PackTile).count = UIData.pack_count(t)
		(tiles[t] as PackTile).chosen = t == tier
	_prestige.visible = UIData.can_prestige()
	_next.queue_redraw()
	var n := UIData.pack_count(tier)
	_go.disabled = phase != "show" and n <= 0 and phase != "done"
	_go.text = "SKIP" if phase == "show" else (("OPEN ANOTHER" if n > 0 else "DONE") if phase == "done" else ("OPEN" if n > 0 else "NO PACKS"))
	theatre.dim = phase == "idle" and n <= 0

func show_tier(t: String) -> void:
	if phase == "show" or (t == tier and phase == "idle"):
		return
	if phase == "done":
		_reset()
	tier = t
	theatre.put(t)
	_name.show_text(str(UIData.pack_tiers()[t]["name"]).to_upper().trim_suffix(" PACK"))
	_odds.weights = UIData.pack_tiers()[t].get("weights", {})
	refresh()

func _reset() -> void:
	phase = "idle"
	_clock = 0.0
	_items = []
	for i in 3:
		cards[i].visible = false
		equips[i].visible = false
	_name.visible = true
	_odds.visible = true
	theatre.lid = 0.0
	theatre.charge = 0.0
	theatre.low = 0.0
	_rays.power = 0.0

# ---------- opening ----------

func _on_go() -> void:
	match phase:
		"show": skip()
		"done" when UIData.pack_count(tier) <= 0:
			_reset()
			refresh()
			(tiles[tier] as Control).grab_focus()
		_:
			var got := UIData.open_pack(tier)
			if got.get("ok", false):
				play(got)
			else:
				_go.refuse()

## Shows what was in a pack: {tier, items: [{kind, id, name, rarity, weapon_id, color, duplicate, xp_refund}]}.
func play(got: Dictionary) -> void:
	_reset()
	if str(got.get("tier", tier)) != tier and tiles.has(str(got.get("tier", ""))):
		tier = str(got["tier"])
		theatre.put(tier)
	_items = (got["items"] as Array).slice(0, 3)
	_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _rank(a) < _rank(b)) # the best one last
	_best = _rank(_items[-1]) if not _items.is_empty() else 0
	for i in 3:
		cards[i].visible = i < _items.size()
		if i < _items.size():
			cards[i].item = _items[i]
	_heard = {}
	phase = "show"
	_name.visible = false
	_odds.visible = false
	refresh()
	_go.grab_focus()
	if Motion.still(): # no shaking and no flashes: only what was in it
		skip()
	else:
		_apply()

static func _rank(item: Dictionary) -> int:
	return maxi(UIData.RARITIES.find(str(item.get("rarity", "common"))), 0)

## When the card turns over.
func _turn_at(i: int) -> float:
	return CHARGE + 0.95 + i * 0.5 + (0.25 if i == _items.size() - 1 and _best >= 2 else 0.0) # a breath before the best

func length() -> float:
	return _turn_at(maxi(_items.size() - 1, 0)) + TURN + 0.15

func skip() -> void:
	_clock = length()
	_apply()
	_finish()

func _process(delta: float) -> void:
	if _sure > 0.0:
		_sure -= delta
		if _sure <= 0.0:
			_prestige.text = "PRESTIGE"
	if phase == "show":
		advance(delta)
	if is_visible_in_tree() and theatre != null:
		var pads := Input.get_connected_joypads()
		if not pads.is_empty():
			var stick := Vector2(Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_X), Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_Y))
			if stick.length() > GameConfig.controller_deadzone:
				theatre.turn(stick * 420.0 * delta)
	_rays.at = theatre.mouth()

func advance(delta: float) -> void:
	_clock += delta
	_apply()
	if _clock >= length():
		_finish()

func _finish() -> void:
	phase = "done"
	for i in _items.size():
		var skin := skin_of(_items[i])
		equips[i].visible = skin != ""
		equips[i].chosen = skin != "" and UIData.skin(str(_items[i].get("weapon_id", ""))) == skin
		equips[i].text = "EQUIPPED" if equips[i].chosen else "EQUIP"
	refresh()

## Everything on the stage as it stands at a moment of the show.
func _apply() -> void:
	if phase == "idle":
		return
	var t := _clock
	var k := clampf(t / CHARGE, 0.0, 1.0)
	var step := mini(int(k * (_best + 1)), _best) # the light climbs from grey to the colour of the best thing in it
	var ink := UIData.rarity_color(UIData.RARITIES[step])
	var gone := t - CHARGE
	theatre.glow = ink
	theatre.charge = k if gone < 0.0 else exp(-gone * 4.0)
	theatre.lid = _back_out(clampf(gone / LID, 0.0, 1.0))
	theatre.low = smoothstep(0.0, 1.0, clampf((gone + 0.35) / 0.9, 0.0, 1.0))
	theatre.inside = clampf(gone * 5.0, 0.0, 1.0)
	_rays.ink = ink
	_rays.power = k * k * 0.35 if gone < 0.0 else 0.45 + 0.75 * exp(-gone * 2.2)
	if phase == "show":
		_hear("charge", ["pack_charge", "coil_charge"], t >= 0.0, -8.0)
		for s in range(1, _best + 1):
			_hear("step%d" % s, ["pack_step", "kill_chain_%d" % (s + 1)], step >= s, -14.0)
		if gone >= 0.0 and not _heard.has("open"):
			theatre.burst()
		_hear("open", ["pack_open", "brecha_pump"], gone >= 0.0, -5.0)
	for i in _items.size():
		var out := _quart_out(clampf((gone - 0.12 - i * 0.09) / RISE, 0.0, 1.0))
		var f := clampf((t - _turn_at(i)) / TURN, 0.0, 1.0)
		var c := cards[i]
		c.turn = f
		c.modulate.a = clampf(out * 3.0, 0.0, 1.0)
		var from := theatre.mouth() - CARD * 0.5
		c.position = from.lerp(c.home, out)
		c.scale = Vector2(maxf(absf(cos(PI * f)), 0.02), 1.0) * lerpf(0.25, 1.0, out) * (1.0 + 0.07 * sin(PI * f))
		c.rotation = (1.0 - out) * (i - 1) * 0.5
		if phase == "show":
			_hear("card%d" % i, ["pack_card_" + str(_items[i].get("rarity", "common")), "kill_chain_%d" % (_rank(_items[i]) + 2)], f > 0.35, -7.0)

func _hear(what: String, keys: Array, now: bool, db: float) -> void:
	if now and not _heard.has(what):
		_heard[what] = true
		UIData.sound(keys, db)

static func _quart_out(x: float) -> float:
	return 1.0 - pow(1.0 - x, 4.0)

static func _back_out(x: float) -> float:
	return 1.0 + 2.2 * pow(x - 1.0, 3.0) + 1.2 * pow(x - 1.0, 2.0)

## The skin an item is, "" for anything else.
static func skin_of(item: Dictionary) -> String:
	var id := str(item.get("id", ""))
	id = id.get_slice(":", 1) if ":" in id else id
	return id if UIData.skins().has(id) and str(item.get("weapon_id", "")) != "" else ""

func equip(i: int) -> void:
	UIData.wear(str(_items[i]["weapon_id"]), skin_of(_items[i]))
	UIData.sound(["ui_operator_select"], -8.0)
	_finish()

func _on_prestige() -> void:
	if _sure <= 0.0:
		_sure = 3.0
		_prestige.text = "CONFIRM"
		return
	_sure = 0.0
	_prestige.text = "PRESTIGE"
	UIData.prestige_up()
	UIData.sound(["prestige", "clutch"], -4.0)
	_next.play_in(0.12)
	tier = ""
	show_tier("apex")
	(tiles["apex"] as Control).grab_focus()

func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag = event.pressed
		if event.pressed and phase == "show":
			skip()
	elif event is InputEventMouseMotion and _drag:
		theatre.turn(event.relative)

# ------------------------------------------------------------------ a kind of pack, and how many
class PackTile extends Tile:
	var tier := ""
	var count := 0:
		set(v):
			if v > count and is_visible_in_tree():
				hit()
			count = v
			queue_redraw()
	func _init(p_tier: String) -> void:
		super()
		tier = p_tier
		custom_minimum_size.y = 134
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _draw() -> void:
		var on := has_focus() or chosen
		var a := 1.0 if count > 0 else 0.45
		var h := size.y
		Glyphs.draw_pack(self, tier, Rect2(14, 10, 172, h - 20), (1.15 if on else 0.95) * (1.0 if count > 0 else 0.5))
		UIData.draw_fit(self, "head", Vector2(190, h * 0.5 + 10), str(UIData.pack_tiers()[tier]["name"]).to_upper().trim_suffix(" PACK"), 30, Color(UI.TEXT, a if on else a * 0.85), 122)
		UI.draw_num(self, "digit", Vector2(0, h * 0.5 + 20), str(count), 56, Color(UI.TEXT, 1.0 if count > 0 else 0.3), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 24)
		if chosen:
			draw_rect(Rect2(0, 0, 4, h), UI.ACCENT)

# ------------------------------------------------------------------ the way to the next one, and to the top
class Next extends PageCareer.Sheet:
	func _draw() -> void:
		var l := UIData.level()
		var w := size.x
		UI.draw_text(self, "cond", Vector2(20, 32), "NEXT PACK", 15, UI.MUTED)
		var n := UIData.next_pack(l)
		if n.is_empty():
			UI.draw_text(self, "head", Vector2(0, 34), "MAX LEVEL", 22, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
		else:
			Glyphs.draw_pack(self, n["tier"], Rect2(18, 46, 84, 60), 1.05)
			UI.draw_text(self, "head", Vector2(116, 74), str(UIData.pack_tiers()[n["tier"]]["name"]).to_upper().trim_suffix(" PACK"), 27, UI.TEXT)
			UI.draw_text(self, "num", Vector2(0, 74), "LVL %d" % n["level"], 24, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
			draw_rect(Rect2(116, 88, w - 136, 8), Color(1, 1, 1, 0.13))
			draw_rect(Rect2(116, 88, (w - 136) * float(n["share"]) * t, 8), UI.ACCENT)
		var y := 126.0
		if size.y < y + 72.0:
			return
		var top := UIData.max_level()
		draw_rect(Rect2(1, y, w - 2, UI.hair), UI.LINE)
		y += (size.y - y - 72.0) * 0.5
		Glyphs.draw(self, "star", Vector2(40, y + 44), 34, UI.ACCENT if int(l["prestige"]) > 0 else Color(UI.TEXT, 0.35))
		UI.draw_text(self, "head", Vector2(76, y + 42), "PRESTIGE %d" % int(l["prestige"]) if int(l["prestige"]) > 0 else "PRESTIGE", 25, UI.TEXT)
		UI.draw_text(self, "num", Vector2(0, y + 42), "%d / %d" % [int(l["level"]), top], 22, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
		draw_rect(Rect2(76, y + 55, w - 96, 5), Color(1, 1, 1, 0.13))
		draw_rect(Rect2(76, y + 55, (w - 96) * clampf((int(l["level"]) - 1 + UIData.level_share(l)) / float(top - 1), 0.0, 1.0) * t, 5), UI.TEXT)

# ------------------------------------------------------------------ what the chances are
class Odds extends Control:
	var weights: Dictionary = {}:
		set(v):
			weights = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var sum := 0.0
		for v: Variant in weights.values():
			sum += float(v)
		if sum <= 0.0:
			return
		var each := size.x / UIData.RARITIES.size()
		for i in UIData.RARITIES.size():
			var r: String = UIData.RARITIES[i]
			var ink := UIData.rarity_color(r)
			var share := float(weights.get(r, 0)) / sum
			var x := i * each
			UI.draw_text(self, "cond", Vector2(x, 22), r.to_upper(), 15, ink)
			var pct := share * 100.0
			UI.draw_text(self, "num", Vector2(x, 23), "%d%%" % roundi(pct) if pct >= 10.0 or is_equal_approx(pct, roundf(pct)) else "%.1f%%" % pct, 21, UI.TEXT if share > 0.0 else UI.DIM, HORIZONTAL_ALIGNMENT_RIGHT, each - 20)
			draw_rect(Rect2(x, 32, each - 20, 5), Color(1, 1, 1, 0.12))
			draw_rect(Rect2(x, 32, (each - 20) * share, 5), ink)

# ------------------------------------------------------------------ light out of the case
class Rays extends Control:
	var at := Vector2.ZERO
	var ink := Color.WHITE
	var power := 0.0:
		set(v):
			power = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = m
	func _process(_delta: float) -> void:
		if power > 0.0 and not Motion.still():
			queue_redraw()
	func _draw() -> void:
		if power <= 0.01:
			return
		var r := 520.0
		Icons.put(self, "glow", Rect2(at - Vector2(r, r * 0.62), Vector2(r, r * 0.62) * 2.0), Color(ink, minf(0.55 * power, 0.8)))
		Icons.put(self, "glow", Rect2(at - Vector2(220, 90), Vector2(440, 180)), Color(ink.lightened(0.5), minf(0.7 * power, 0.9)))
		var turn := Time.get_ticks_msec() * 0.00012
		for i in 11: # upwards only: it comes out of a box
			var a := -PI + PI * fposmod(i / 11.0 + turn, 1.0)
			var wide := 0.05 + 0.035 * sin(i * 2.4)
			var far := r * (0.95 + 0.35 * sin(i * 1.7))
			var side := minf(sin(-a), 1.0) # none along the floor
			draw_polygon(PackedVector2Array([at, at + Vector2.from_angle(a - wide) * far, at + Vector2.from_angle(a + wide) * far]),
				PackedColorArray([Color(ink, minf(0.34 * power * side, 0.6)), Color(ink, 0.0), Color(ink, 0.0)]))

# ------------------------------------------------------------------ one thing from the pack
class Reward extends Control:
	var home := Vector2.ZERO
	var item: Dictionary = {}:
		set(v):
			item = v
			_pic.weapon = str(v.get("weapon_id", ""))
			var s := PagePacks.skin_of(v)
			_pic.skin = s if s != "" else "carbon"
			queue_redraw()
	var turn := 0.0: # 0 = its back, 1 = its face
		set(v):
			if (v > 0.5) != (turn > 0.5):
				_pic.visible = v > 0.5
			turn = v
			queue_redraw()
	var _pic := SkinPic.new()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pivot_offset_ratio = Vector2(0.5, 0.5)
		_pic.visible = false
		add_child(_pic)
		_pic.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		_pic.offset_left = 12
		_pic.offset_right = -12
		_pic.offset_top = 44
		_pic.offset_bottom = 200
	func _sheet(col: Color, grow: float = 0.0) -> PackedVector2Array:
		var s := size
		const CUT := 22.0
		var pts := PackedVector2Array([Vector2(-grow, -grow), Vector2(s.x + grow, -grow), Vector2(s.x + grow, s.y - CUT), Vector2(s.x - CUT, s.y + grow), Vector2(-grow, s.y + grow)])
		if col.a > 0.0:
			draw_colored_polygon(pts, col)
		pts.append(pts[0])
		return pts
	func _draw() -> void:
		var w := size.x
		var h := size.y
		if turn <= 0.5: # the back
			var edge := _sheet(Color(0.055, 0.062, 0.072, 0.98))
			PageLoadout.draw_fit(self, UI.icon("res://assets/ui/eagle.png"), Rect2(w * 0.18, h * 0.26, w * 0.64, h * 0.4), Color(1, 1, 1, 0.55))
			draw_polyline(edge, UI.LINE_HI, 1.5)
			UI.draw_ticks(self, Rect2(10, 10, w - 20, h - 20), Color(UI.TEXT, 0.35), 14.0, 1.5)
			return
		var rarity := str(item.get("rarity", "common"))
		var ink := UIData.rarity_color(rarity)
		var strong := PagePacks._rank(item) / 3.0
		Icons.put(self, "glow", Rect2(-w * 0.35, -h * 0.25, w * 1.7, h * 1.5), Color(ink, 0.16 + 0.30 * strong))
		var edge := _sheet(Color(0.036, 0.041, 0.049, 0.98))
		draw_rect(Rect2(1, 1, w - 2, h * 0.58), Color(ink, 0.10 + 0.08 * strong))
		UI.draw_fade_up(self, Rect2(1, h * 0.22, w - 2, h * 0.36), Color(0.036, 0.041, 0.049, 0.9))
		Icons.put(self, "glow", Rect2(w * 0.5 - 130, 122 - 80, 260, 160), Color(ink, 0.30 + 0.25 * strong))
		draw_rect(Rect2(0, 0, w, 5), ink)
		UI.draw_text(self, "cond", Vector2(16, 30), rarity.to_upper(), 16, ink)
		var skin := PagePacks.skin_of(item)
		var name := str(item.get("name", skin)).to_upper()
		UIData.draw_fit(self, "stencil", Vector2(16, 246), name, 46, UI.TEXT, w - 32)
		UIData.draw_fit(self, "cond", Vector2(17, 270), UI.weapon_name(str(item["weapon_id"])) if str(item.get("weapon_id", "")) != "" else str(item.get("kind", "")).to_upper(), 17, UI.MUTED, w - 34)
		if item.get("duplicate", false):
			UI.draw_text(self, "cond", Vector2(17, 321), "DUPLICATE", 16, UI.MUTED)
			UI.draw_text(self, "num", Vector2(0, 324), "+%d XP" % int(item.get("xp_refund", 0)), 26, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, w - 28)
		else:
			draw_rect(Rect2(16, 301, 52, 28), ink)
			UI.draw_text(self, "head", Vector2(16, 322), "NEW", 20, UI.ON_ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 52)
		draw_polyline(edge, Color(ink, 0.8), 1.5)

# ------------------------------------------------------------------ the case, on the interface's own stage
class Theatre extends Stage3D:
	const MODEL := "res://assets/models/ui/supply_case.glb"
	const OPEN := 108.0 # degrees
	var lid := 0.0
	var charge := 0.0
	var inside := 0.0 # the light in it, once it is open
	var glow := Color.WHITE
	var low := 0.0 # 0 = in the middle of the stage, 1 = down, with room for the cards over it
	var dim := false:
		set(v):
			dim = v
			modulate = Color(0.42, 0.42, 0.45) if v else Color.WHITE
	var _tier := ""
	var _lid: Node3D
	var _well: MeshInstance3D
	var _seam: MeshInstance3D
	var _light := StandardMaterial3D.new()
	var _lamp := OmniLight3D.new()
	var _sparks := CPUParticles3D.new()
	var _paint: ShaderMaterial
	var _drop := 0.0 # it has just been put down: how high it still is

	func _ready() -> void:
		super()
		_light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_well = _box_of(Vector3(0.45, 0.002, 0.255), _light)
		_well.position.y = 0.150
		_seam = _box_of(Vector3(0.505, 0.0035, 0.312), _light)
		_seam.position.y = 0.1672
		_lamp.position = Vector3(0, 0.30, 0)
		_lamp.omni_range = 1.4
		_sparks.emitting = false
		_sparks.one_shot = true
		_sparks.explosiveness = 0.92
		_sparks.amount = 70
		_sparks.lifetime = 1.3
		_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_sparks.emission_box_extents = Vector3(0.2, 0.01, 0.1)
		_sparks.position.y = 0.17
		_sparks.direction = Vector3.UP
		_sparks.spread = 38.0
		_sparks.initial_velocity_min = 0.6
		_sparks.initial_velocity_max = 1.9
		_sparks.gravity = Vector3(0, -1.7, 0)
		_sparks.scale_amount_min = 0.4
		var bit := QuadMesh.new()
		bit.size = Vector2(0.007, 0.007)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		bit.material = m
		_sparks.mesh = bit
		for n: Node3D in [_well, _seam, _lamp, _sparks]:
			_pivot.add_child(n)

	func _box_of(s: Vector3, m: Material) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = s
		mi.mesh = b
		mi.material_override = m
		return mi

	func put(tier: String) -> void:
		if tier == _tier:
			return
		_tier = tier
		if _model != null:
			_model.queue_free()
		var own := MODEL.replace(".glb", "_%s.glb" % tier)
		var path := own if ResourceLoader.exists(own) else MODEL
		_paint = null
		if ResourceLoader.exists(path):
			_model = (load(path) as PackedScene).instantiate()
			_lid = _model.find_child("lid", true, false)
			if path == MODEL:
				_repaint(tier)
		else:
			_model = _crate(tier)
		_pivot.add_child(_model)
		_box = AABB(Vector3(-0.282, 0, -0.173), Vector3(0.564, 0.245, 0.383))
		_id = tier
		_rim.light_color = PagePacks.TRIMS.get(tier, UI.ACCENT)
		_idle = 9.0
		_yaw = 0.0
		_tilt = 0.0
		_drop = 0.0
		if not Motion.still():
			_drop = 1.0
			Motion.tween(self, "drop").tween_property(self, "_drop", 0.0, 0.42).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_frame()

	func _repaint(tier: String) -> void:
		_paint = ShaderMaterial.new()
		_paint.shader = load("res://scripts/ui/case.gdshader")
		_paint.set_shader_parameter("panel", PagePacks.PAINTS.get(tier, UI.TILE))
		_paint.set_shader_parameter("trim", PagePacks.TRIMS.get(tier, UI.ACCENT))
		for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
			var was := mi.get_active_material(0) as BaseMaterial3D
			if was != null:
				_paint.set_shader_parameter("albedo", was.albedo_texture)
				_paint.set_shader_parameter("bumps", was.normal_texture)
				if was.emission_texture != null:
					_paint.set_shader_parameter("lamps", was.emission_texture)
			mi.material_override = _paint
		if tier != "field" and _lid != null: # the word on its front is painted on: another plate over it
			var dark := StandardMaterial3D.new()
			dark.albedo_color = (PagePacks.PAINTS.get(tier, UI.TILE) as Color).darkened(0.35)
			dark.metallic = 0.4
			dark.roughness = 0.5
			var plate := _box_of(Vector3(0.176, 0.034, 0.003), dark)
			plate.position = Vector3(0, 0.018, 0.3172)
			_lid.add_child(plate)
			_word(_lid, tier, Vector3(0, 0.018, 0.3190))

	func _word(on: Node3D, tier: String, at: Vector3) -> void:
		var l := Label3D.new()
		l.text = str(UIData.pack_tiers()[tier]["name"]).to_upper().trim_suffix(" PACK")
		l.font = UI.font("stencil")
		l.font_size = 96
		l.pixel_size = 0.00028
		l.modulate = Color("#e9e4d6")
		l.outline_size = 0
		l.position = at
		on.add_child(l)

	## The case out of plain boxes, until its model is there. Same size, same hinge.
	func _crate(tier: String) -> Node3D:
		var paint := func(c: Color, metal: float, rough: float) -> StandardMaterial3D:
			var m := StandardMaterial3D.new()
			m.albedo_color = c
			m.metallic = metal
			m.roughness = rough
			return m
		var hull: Material = paint.call((PagePacks.PAINTS.get(tier, UI.TILE) as Color).darkened(0.35), 0.35, 0.55)
		var dark: Material = paint.call(Color("#20252e"), 0.5, 0.45)
		var steel: Material = paint.call(Color("#8f9ba6"), 0.85, 0.3)
		var trim: StandardMaterial3D = paint.call(PagePacks.TRIMS.get(tier, UI.ACCENT), 0.4, 0.4)
		trim.emission_enabled = true
		trim.emission = trim.albedo_color
		trim.emission_energy_multiplier = 0.5
		var root := Node3D.new()
		_lid = Node3D.new()
		_lid.name = "lid"
		_lid.position = Vector3(0, 0.168, -0.161)
		root.add_child(_lid)
		var add := func(to: Node3D, s: Vector3, at: Vector3, m: Material) -> void:
			var b := _box_of(s, m)
			b.position = at
			to.add_child(b)
		add.call(root, Vector3(0.500, 0.140, 0.300), Vector3(0, 0.076, 0), hull) # the body, a dark well on top
		add.call(root, Vector3(0.470, 0.012, 0.272), Vector3(0, 0.142, 0), dark)
		for x: float in [-1.0, 1.0]:
			add.call(root, Vector3(0.020, 0.024, 0.300), Vector3(x * 0.240, 0.156, 0), hull)
			for z: float in [-1.0, 1.0]:
				add.call(root, Vector3(0.060, 0.164, 0.060), Vector3(x * 0.231, 0.084, z * 0.130), dark)
				add.call(root, Vector3(0.066, 0.034, 0.066), Vector3(x * 0.231, 0.019, z * 0.130), steel)
				add.call(_lid, Vector3(0.066, 0.036, 0.066), Vector3(x * 0.230, 0.018, 0.161 + z * 0.132), steel)
			add.call(root, Vector3(0.050, 0.070, 0.016), Vector3(x * 0.135, 0.118, 0.156), steel)
			add.call(root, Vector3(0.024, 0.024, 0.020), Vector3(x * 0.135, 0.118, 0.158), trim)
			add.call(_lid, Vector3(0.060, 0.058, 0.318), Vector3(x * 0.230, 0.026, 0.161), dark)
			add.call(_lid, Vector3(0.028, 0.012, 0.306), Vector3(x * 0.137, 0.050, 0.161), dark)
			add.call(_lid, Vector3(0.010, 0.004, 0.260), Vector3(x * 0.137, 0.057, 0.161), trim)
		for z: float in [-1.0, 1.0]:
			add.call(root, Vector3(0.500, 0.024, 0.020), Vector3(0, 0.156, z * 0.140), hull)
		add.call(root, Vector3(0.180, 0.074, 0.010), Vector3(0, 0.094, 0.152), dark)
		add.call(root, Vector3(0.120, 0.020, 0.022), Vector3(0, 0.084, 0.178), dark)
		add.call(root, Vector3(0.104, 0.006, 0.006), Vector3(0, 0.137, 0.156), trim)
		add.call(_lid, Vector3(0.508, 0.046, 0.310), Vector3(0, 0.021, 0.161), hull)
		add.call(_lid, Vector3(0.290, 0.006, 0.190), Vector3(0, 0.046, 0.161), dark)
		var eagle := Sprite3D.new()
		eagle.texture = UI.icon("res://assets/ui/eagle.png")
		eagle.pixel_size = 0.17 / maxf(eagle.texture.get_width(), 1.0)
		eagle.rotation_degrees.x = -90
		eagle.position = Vector3(0, 0.0505, 0.161)
		eagle.modulate = Color("#e9e4d6")
		_lid.add_child(eagle)
		_word(_lid, tier, Vector3(0, 0.020, 0.3172))
		return root

	func burst() -> void:
		if not Motion.still():
			_sparks.color = glow.lightened(0.3)
			_sparks.restart()

	func _frame() -> void:
		var away := 1.98
		_cam.position = Vector3(0, 0.12 + sin(0.42) * away, cos(0.42) * away)
		_cam.look_at(Vector3(0, 0.12, 0))
		_ground.position.y = 0.0
		_ground.scale = Vector3(0.75, 1, 0.75)
		_ground_mat.set_shader_parameter("radius", 1.0)
		_ground.visible = true

	## Where the case opens, on this control.
	func mouth() -> Vector2:
		return _cam.unproject_position(_pivot.global_transform * Vector3(0, 0.17, 0)) / UI.scale if _cam != null and _cam.is_inside_tree() else size * 0.5

	func _process(delta: float) -> void:
		if _model == null:
			return
		_clock += delta
		_idle += delta
		_yaw_v *= exp(-5.0 * delta)
		if _idle > 0.05:
			_yaw += _yaw_v
		if _idle > 2.5:
			_yaw = lerpf(wrapf(_yaw, -PI, PI), 0.0, 1.0 - exp(-1.2 * delta))
			_tilt = lerpf(_tilt, 0.0, 1.0 - exp(-1.2 * delta))
		var moves := 0.0 if Motion.still() else 1.0
		var shake := charge * charge * moves * (1.0 if lid <= 0.0 else 0.25)
		var sway := sin(_clock * 0.4) * 0.10 * moves * (1.0 - low)
		_pivot.basis = Basis(Vector3.RIGHT, _tilt * 0.6 + sin(_clock * 47.0) * 0.012 * shake) * Basis(Vector3.UP, 0.40 * (1.0 - low) + sway + _yaw + sin(_clock * 39.0) * 0.016 * shake)
		_pivot.position = Vector3(sin(_clock * 53.0) * 0.004 * shake, _drop * 0.14 + absf(sin(_clock * 31.0)) * 0.006 * shake, 0)
		_cam.v_offset = lerpf(0.02, 0.235, low)
		if _lid != null:
			_lid.rotation.x = -deg_to_rad(OPEN) * lid - absf(sin(_clock * 33.0)) * 0.035 * shake
		var hot := maxf(charge, inside)
		_light.albedo_color = Color(glow.lerp(Color.WHITE, 0.30 * hot) * (0.2 + 0.8 * hot), 1.0)
		_seam.visible = charge > 0.02 and lid < 0.5
		_well.visible = lid > 0.0
		_lamp.light_color = glow
		_lamp.light_energy = charge * 0.7 + inside * 1.6
		if _paint != null:
			_paint.set_shader_parameter("glow", glow if charge > 0.02 or inside > 0.0 else PagePacks.TRIMS.get(_tier, UI.ACCENT))
			_paint.set_shader_parameter("power", maxf(charge, inside * 0.6))
