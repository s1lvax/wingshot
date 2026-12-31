class_name PagePacks
extends Control
## Supply packs: the four kinds, how many there are and the way to the next one at the left; the case itself at the
## right. It shakes, lights up as far as the best thing in it goes, opens, and three cards come out and turn over. A
## Prestige Vault takes its time, and so does anything Mythic: the light goes through all the colours of the tier, holds its
## breath before that card and breaks when it turns.

const LEFT := 380.0
const GALLERIES := {"case": "Supply cases", "skin": "Mythic skins", "trail": "Trails", "kill": "Kill FX", "reticle": "Reticles", "banner": "Banners"}
const CARD := Vector2(244, 350)
const CARD_GAP := 26.0
const CARD_TOP := 34.0
const CHARGE := 1.5 # seconds: the case shakes and lights up
const LID := 0.6    # it opens
const RISE := 0.55  # a card comes out
const TURN := 0.42  # and turns over
const GRAND := 2.3  # what CHARGE is with something Mythic in it, and for every Prestige Vault
const HOLD := 0.75  # and the wait before a Mythic card turns
const TRIMS := {"field": Color("#a9c48d"), "tactical": Color("#79d0ea"), "apex": Color("#f0a640"), "vault": Color("#ff2e63")}
const PAINTS := {"field": Color("#57664a"), "tactical": Color("#173c6e"), "apex": Color("#54152f"), "vault": Color("#171022")}
const PRISM: Array[Color] = [Color("#ff2e63"), Color("#943dff"), Color("#ffb842")] # crimson, violet, gold: the light of the tier

var tier := "field"
var tiles: Dictionary = {} # tier -> PackTile
var cards: Array[Reward] = []
var equips: Array[Tile] = []
var theatre := Theatre.new()
var phase := "idle" # idle, show, done

var _items: Array = []
var _best := 0 # the rarity of the best item
var _clock := 0.0
var _charge := CHARGE # seconds of it in this show
var _turns := PackedFloat32Array() # when each card turns over
var _heard := {} # what has sounded in this show
var _jumped := false # skipping to its end
var _next := Next.new()
var _tabs := {}
var _cases := Control.new()
var _gallery := Control.new()
var _choices := UI.vbox(6)
var _art := MythicArt.new()
var _scope := PageLoadout.ScopeView.new()
var _sample := SkinPic.new()
var _label := UI.label("", "h1")
var _apply_art := Tile.new("Equip", true)
var _all := Tile.new("Equip all")
var _weapon: Stepper
var _kind := "case"
var _selected := ""
var _name := UI.label("", "h1")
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
	var head := UI.hbox(26)
	add_child(head)
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_top = 34
	head.offset_bottom = 110
	head.add_child(UI.label("Vault", "h1"))
	head.add_child(UI.spacer(0, true))
	for kind: String in GALLERIES:
		var tab := Tile.SubTab.new(GALLERIES[kind])
		tab.size_flags_vertical = Control.SIZE_SHRINK_CENTER # its line stays under its word, however tall the row is
		tab.pressed.connect(select.bind(kind))
		head.add_child(tab)
		_tabs[kind] = tab
	for section: Control in [_cases, _gallery]:
		add_child(section)
		UI.inset(section, 0, 144, 0, 38)
	_build_gallery()
	var left := UI.vbox(4)
	_cases.add_child(left)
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
	var right := Control.new()
	right.mouse_filter = Control.MOUSE_FILTER_STOP
	right.gui_input.connect(_on_input)
	_cases.add_child(right)
	UI.full(right)
	right.offset_left = LEFT + 72
	for c: Control in [_name, theatre, _rays, _odds]:
		right.add_child(c)
	for c: Control in [theatre, _rays]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		c.offset_bottom = -96
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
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
	_go.add_theme_font_size_override("font_size", 28)
	_go.pressed.connect(_on_go)
	right.add_child(_go)
	_go.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_go.offset_left = -192
	_go.offset_right = 192
	_go.offset_top = -62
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
	select("case")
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

func refresh() -> void:
	for t: String in tiles:
		(tiles[t] as PackTile).count = UIData.pack_count(t)
		(tiles[t] as PackTile).chosen = t == tier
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
	_name.text = UIData.pack_tiers()[t]["name"]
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
	theatre.hush = 0.0
	theatre.low = 0.0
	Motion.stop(theatre, "inside")
	theatre.inside = 0.0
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
	_charge = GRAND if tier == "vault" or mythic(_best) else CHARGE
	_turns.clear()
	var at := _charge + 0.95
	for i in _items.size():
		at += HOLD if mythic(_rank(_items[i])) else (0.25 if i == _items.size() - 1 and _best >= 2 else 0.0) # a breath before the best
		_turns.append(at)
		at += 0.5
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
	if UIPrefs.static_cosmetics: # no shaking and no flashes: only what was in it
		skip()
	else:
		_apply()

static func _rank(item: Dictionary) -> int:
	return maxi(UIData.RARITIES.find(str(item.get("rarity", "common"))), 0)

## What stands on the tile and the case: the last word of its name.
static func short(t: String) -> String:
	var name := str(UIData.pack_tiers()[t]["name"]).to_upper().trim_suffix(" PACK")
	return name.get_slice(" ", name.get_slice_count(" ") - 1)

static func mythic(rank: int) -> bool:
	return rank == UIData.RARITIES.size() - 1

## The light of the tier at `x`, round and round.
static func prism(x: float) -> Color:
	x = fposmod(x, 1.0) * PRISM.size()
	return PRISM[int(x)].lerp(PRISM[(int(x) + 1) % PRISM.size()], smoothstep(0.0, 1.0, fposmod(x, 1.0)))

func length() -> float:
	return (_turns[-1] if not _turns.is_empty() else _charge) + TURN + 0.15

func skip() -> void:
	_clock = length()
	_jumped = true
	_apply()
	_jumped = false
	_finish()

func _process(delta: float) -> void:
	if not _cases.visible:
		return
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
		equips[i].visible = can_wear(_items[i])
		equips[i].chosen = equips[i].visible and is_on(_items[i])
		equips[i].text = "EQUIPPED" if equips[i].chosen else "EQUIP"
		equips[i].glass.opacity = 0.96 # (they lie over the light in the case)
		equips[i].glass.queue_redraw()
	if theatre.prism > 0.5: # the show is over: its light sinks, and what was in it is easy to read
		Motion.to(theatre, "inside", 0.6, 1.2)
	refresh()

## Everything on the stage as it stands at a moment of the show.
func _apply() -> void:
	if phase == "idle":
		return
	var t := _clock
	var k := clampf(t / _charge, 0.0, 1.0)
	var step := mini(int(k * (_best + 1)), _best) # the light climbs from grey to the colour of the best thing in it
	var grand := mythic(step)
	var ink := prism(t * 0.45) if grand else UIData.rarity_color(UIData.RARITIES[step])
	var gone := t - _charge
	var great := _charge > CHARGE
	var hush := smoothstep(0.915, 0.955, k) if great and gone < 0.0 else 0.0 # it holds its breath, then it breaks open
	# Before a Mythic card turns the light sinks, gathers itself and breaks out behind it
	var held := 0.0
	var broke := 0.0
	for i in _items.size():
		if mythic(_rank(_items[i])):
			var to := t - _turns[i] - TURN * 0.35
			held = maxf(held, smoothstep(-HOLD, -0.05, to) if to < 0.0 else 0.0)
			if to >= -HOLD and to < 1.6:
				_rays.star = cards[i].home + CARD * 0.5
			if to >= 0.0 and to < 1.6:
				broke = exp(-to * 3.2)
	theatre.glow = ink
	theatre.prism = maxf(1.0 if tier == "vault" else 0.0, (1.0 if gone >= 0.0 else smoothstep(0.0, 0.7, k * (_best + 1) - _best)) if grand else 0.0)
	theatre.hush = hush
	theatre.charge = k if gone < 0.0 else maxf(exp(-gone * 4.0), held * 0.8)
	theatre.lid = _back_out(clampf(gone / LID, 0.0, 1.0))
	theatre.low = smoothstep(0.0, 1.0, clampf((gone + 0.35) / 0.9, 0.0, 1.0))
	theatre.inside = clampf(gone * 5.0, 0.0, 1.0) * (1.0 - 0.45 * held) + broke * 0.8
	_rays.ink = ink
	_rays.prism = grand or tier == "vault"
	_rays.burst = broke
	_rays.pull = k * theatre.prism if gone < 0.0 else held # (in an Apex Pack not before the light has got that far)
	_rays.wave = gone if great else -1.0
	_rays.power = k * k * (0.35 if not great else 0.8 * (1.0 - 0.9 * hush)) if gone < 0.0 else (0.45 + 0.75 * exp(-gone * 2.2)) * (1.0 - 0.5 * held) + broke * 0.6
	if phase == "show":
		_hear("charge", ["pack_charge_vault" if great else "pack_charge", "coil_charge"], t >= 0.0, -8.0)
		for s in range(1, _best + 1):
			_hear("step%d" % s, ["pack_step", "kill_chain_%d" % mini(s + 1, 5)], step >= s, -14.0)
		if gone >= 0.0 and not _heard.has("open"):
			theatre.burst()
		_hear("open", ["pack_open_vault" if great else "pack_open", "brecha_pump"], gone >= 0.0, -5.0)
	for i in _items.size():
		var out := _quart_out(clampf((gone - 0.12 - i * 0.09) / RISE, 0.0, 1.0))
		var f := clampf((t - _turns[i]) / TURN, 0.0, 1.0)
		var c := cards[i]
		c.turn = f
		c.warm = smoothstep(-HOLD, 0.0, t - _turns[i]) if mythic(_rank(_items[i])) else 0.0
		c.modulate.a = clampf(out * 3.0, 0.0, 1.0)
		var from := theatre.mouth() - CARD * 0.5
		c.position = from.lerp(c.home, out)
		c.scale = Vector2(maxf(absf(cos(PI * f)), 0.02), 1.0) * lerpf(0.25, 1.0, out) * (1.0 + 0.07 * sin(PI * f))
		c.rotation = (1.0 - out) * (i - 1) * 0.5
		if phase == "show":
			_hear("card%d" % i, ["pack_card_" + str(_items[i].get("rarity", "common")), "kill_chain_%d" % mini(_rank(_items[i]) + 2, 5)], f > 0.35, -7.0 if not mythic(_rank(_items[i])) else -3.0)

func _hear(what: String, keys: Array, now: bool, db: float) -> void:
	if now and not _heard.has(what):
		_heard[what] = true
		if not _jumped or what in ["open", "card%d" % (_items.size() - 1)]: # skipped: the lid and the best card, not the whole show in one frame
			UIData.sound(keys, db)

static func _quart_out(x: float) -> float:
	return 1.0 - pow(1.0 - x, 4.0)

static func _back_out(x: float) -> float:
	return 1.0 + 2.2 * pow(x - 1.0, 3.0) + 1.2 * pow(x - 1.0, 2.0)

## The skin an item is, "" for anything else.
static func skin_of(item: Dictionary) -> String:
	var id := str(item.get("id", ""))
	id = id.get_slice(":", 1) if ":" in id else id
	return id if str(item.get("kind", "skin")) == "skin" and UIData.skins().has(id) and (UIData.universal(id) or str(item.get("weapon_id", "")) != "") else ""

static func can_wear(item: Dictionary) -> bool:
	return skin_of(item) != "" or not MythicCatalog.about(str(item.get("kind", "")), str(item.get("id", ""))).is_empty()

## Whether it is on already: a skin on its weapon, one for all weapons on every one of them, a reticle on every scope.
static func is_on(item: Dictionary) -> bool:
	var id := str(item["id"])
	match str(item.get("kind", "skin")):
		"skin":
			if not UIData.universal(skin_of(item)):
				return UIData.skin(str(item["weapon_id"])) == skin_of(item)
			return WeaponDB.WEAPONS.keys().all(func(w: String) -> bool: return UIData.skin(w) == skin_of(item))
		"reticle": return scopes().all(func(w: String) -> bool: return UIPrefs.reticle(w) == id)
	return UIData.mythic_on(str(item["kind"])) == id

static func scopes() -> Array:
	return WeaponDB.WEAPONS.keys().filter(PageLoadout._scoped)

func equip(i: int) -> void:
	var it: Dictionary = _items[i]
	match str(it.get("kind", "skin")):
		"skin" when UIData.universal(skin_of(it)): UIData.wear_all(skin_of(it))
		"skin": UIData.wear(str(it["weapon_id"]), skin_of(it))
		"reticle": UIPrefs.set_reticles(scopes(), str(it["id"]))
		_: UIData.wear_mythic(str(it["kind"]), str(it["id"]))
	UIData.sound(["ui_operator_select"], -8.0)
	_finish()

func _build_gallery() -> void:
	_gallery.hide()
	_gallery.add_child(_choices)
	_choices.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_choices.offset_right = LEFT
	var room := Control.new()
	_gallery.add_child(room)
	UI.inset(room, LEFT + 72, 0, 0, 0)
	room.add_child(_label)
	for control: Control in [_sample, _art, _scope]:
		room.add_child(control)
		UI.inset(control, 36, 92, 36, 104)
	var actions := UI.hbox(12)
	room.add_child(actions)
	actions.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	actions.offset_top = -56
	_weapon = Stepper.make("Weapon", WeaponDB.WEAPONS.keys().map(func(id: String) -> Array: return [id, UI.weapon_name(id)]), "peregrine")
	_weapon.picked.connect(func(id: String) -> void:
		_sample.weapon = id
		_highlight(_selected))
	_weapon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(_weapon)
	var space := UI.spacer(0, true)
	actions.add_child(space)
	space.name = "Spacer"
	for btn: Tile in [_all, _apply_art]:
		actions.add_child(btn)
		btn.custom_minimum_size.x = 226
		btn.pressed.connect(_equip_art.bind(btn == _all))

func select(kind: String) -> void:
	if phase == "show":
		skip()
	if _kind != kind and phase == "done":
		_reset()
		refresh()
	_kind = kind
	for key: String in _tabs:
		_tabs[key].chosen = key == kind
	_cases.visible = kind == "case"
	_gallery.visible = not _cases.visible
	if _cases.visible:
		return
	for old in _choices.get_children():
		_choices.remove_child(old)
		old.queue_free()
	_sample.weapon = UIData.class_now()["primary"]
	_weapon.set_value(_sample.weapon)
	var ids := UIData.skins().keys().filter(UIData.universal) if kind == "skin" else (MythicCatalog.TABLES[kind] as Dictionary).keys()
	for id: String in ids:
		var pick := NavItem.new(MythicCatalog.about(kind, id)["name"], true, LEFT)
		pick.name = id
		pick.custom_minimum_size.y = 90
		pick.focus_entered.connect(_highlight.bind(id))
		pick.pressed.connect(_highlight.bind(id))
		pick.value = "" if UIData.mythic_open(kind, id) else "LOCKED"
		_choices.add_child(pick)
	_highlight(ids[0])

func _highlight(id: String) -> void:
	_selected = id
	var skin := _kind == "skin"
	for choice: NavItem in _choices.get_children():
		choice.chosen = choice.name == id
	_label.text = MythicCatalog.about(_kind, id)["name"]
	_art.show_art(_kind, id)
	_scope.visible = _kind == "reticle"
	_sample.visible = skin
	_weapon.visible = skin
	_weapon.get_parent().get_node("Spacer").visible = not skin
	_all.visible = skin
	if skin:
		_sample.skin = id
	elif _scope.visible:
		_scope.reticle = id
	var locked := not UIData.mythic_open(_kind, id)
	var active := is_on({"kind": _kind, "id": id, "weapon_id": _sample.weapon})
	_all.disabled = locked or active
	_all.text = "ALL EQUIPPED" if active else "EQUIP ALL %d" % WeaponDB.WEAPONS.size()
	_apply_art.disabled = locked or (skin and UIData.skin(_sample.weapon) == id)
	if locked:
		_apply_art.text = "LOCKED"
	elif skin:
		_apply_art.text = "EQUIPPED" if _apply_art.disabled else "EQUIP"
	elif _scope.visible:
		_apply_art.text = "RESET ALL SCOPES" if active else "EQUIP ALL SCOPES"
	else:
		_apply_art.text = "REMOVE" if active else "EQUIP"

func _equip_art(all_weapons: bool) -> void:
	if not UIData.mythic_open(_kind, _selected):
		return
	match _kind:
		"skin":
			if all_weapons:
				UIData.wear_all(_selected)
			else:
				UIData.wear(_sample.weapon, _selected)
		"reticle":
			var active := scopes().all(func(id: String) -> bool: return UIPrefs.reticle(id) == _selected)
			UIPrefs.set_reticles(scopes(), "mildot" if active else _selected)
		_:
			UIData.wear_mythic(_kind, "" if UIData.mythic_on(_kind) == _selected else _selected)
	_highlight(_selected)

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
		custom_minimum_size.y = 104
		glass.hide()
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _draw() -> void:
		var on := has_focus() or chosen
		UI.rail(self, size, chosen, has_focus())
		var a := 1.0 if count > 0 else 0.55
		var h := size.y
		var name := str(UIData.pack_tiers()[tier]["name"]).to_upper().trim_suffix(" PACK")
		var short := PagePacks.short(tier) # (PRESTIGE stands small over VAULT)
		var ink := Color(UI.TEXT, a if on else a * 0.85)
		var y := h * 0.5 + 10
		Glyphs.draw_pack(self, tier, Rect2(14, 8, 124, h - 16), (1.15 if on else 0.95) * (1.0 if count > 0 else 0.5))
		if short != name:
			y += 8
			UI.draw_text(self, "cond", Vector2(154, y - 29), name.trim_suffix(" " + short), 14, Color(UIData.rarity_color("mythic"), a))
		UIData.draw_fit(self, "head", Vector2(154, y), short, 28, ink, 132)
		UI.draw_num(self, "digit", Vector2(0, h * 0.5 + 16), str(count), 42, Color(UI.TEXT, 1.0 if count > 0 else 0.3), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 24)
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
		Glyphs.draw_pack(self, "vault", Rect2(18, y + 10, 84, 60), 1.05)
		UI.draw_text(self, "head", Vector2(116, y + 42), "PRESTIGE %d" % int(l["prestige"]) if int(l["prestige"]) > 0 else "PRESTIGE", 25, UI.TEXT)
		UI.draw_text(self, "num", Vector2(0, y + 42), "%d / %d" % [int(l["level"]), top], 22, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
		draw_rect(Rect2(116, y + 55, w - 136, 5), Color(1, 1, 1, 0.13))
		draw_rect(Rect2(116, y + 55, (w - 136) * clampf((int(l["level"]) - 1 + UIData.level_share(l)) / float(top - 1), 0.0, 1.0) * t, 5), UI.TEXT)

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
			UI.draw_text(self, "num", Vector2(x, 23), "%d%%" % roundi(pct) if is_equal_approx(pct, roundf(pct)) else "%.1f%%" % pct, 21, UI.TEXT if share > 0.0 else UI.DIM, HORIZONTAL_ALIGNMENT_RIGHT, each - 20)
			draw_rect(Rect2(x, 32, each - 20, 5), Color(1, 1, 1, 0.12))
			draw_rect(Rect2(x, 32, (each - 20) * share, 5), ink)

# ------------------------------------------------------------------ light out of the case
class Rays extends Control:
	var at := Vector2.ZERO
	var ink := Color.WHITE
	var prism := false # each ray has a colour of its own out of those of the tier
	var star := Vector2.ZERO # where a Mythic card has just turned over,
	var burst := 0.0 # and how much is left of the light that broke out behind it
	var pull := 0.0 # how hard light is drawn in from all around: by the case that charges, by the card that is about to turn
	var wave := -1.0 # seconds since the case burst open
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
	func _ray(from: Vector2, a: float, wide: float, far: float, col: Color) -> void:
		draw_polygon(PackedVector2Array([from, from + Vector2.from_angle(a - wide) * far, from + Vector2.from_angle(a + wide) * far]),
			PackedColorArray([col, Color(col, 0.0), Color(col, 0.0)]))
	func _draw() -> void:
		if power <= 0.01:
			return
		var r := 520.0
		Icons.put(self, "glow", Rect2(at - Vector2(r, r * 0.62), Vector2(r, r * 0.62) * 2.0), Color(ink, minf(0.55 * power, 0.8)))
		Icons.put(self, "glow", Rect2(at - Vector2(220, 90), Vector2(440, 180)), Color(ink.lightened(0.5), minf(0.7 * power, 0.9)))
		var turn := Time.get_ticks_msec() * 0.00012 if not Motion.still() else 0.3
		for i in 11 if not prism else 17: # upwards only: it comes out of a box
			var share := fposmod(i / (11.0 if not prism else 17.0) + turn, 1.0)
			var a := -PI + PI * share
			var side := minf(sin(-a), 1.0) # none along the floor
			_ray(at, a, 0.05 + 0.035 * sin(i * 2.4), r * (0.95 + 0.35 * sin(i * 1.7)), Color(PagePacks.prism(share * 1.5 + turn * 2.0) if prism else ink, minf(0.34 * power * side, 0.6)))
		if pull > 0.01 and not Motion.still():
			var to := at + Vector2(0, -20) if wave < 0.0 else star
			var beat := Time.get_ticks_msec() * 0.001
			for i in 56:
				var h := fposmod(i * 0.618034, 1.0)
				var gone := fposmod(beat * (0.55 + 0.75 * h) * (0.6 + 0.9 * pull) + h * 7.0, 1.0) # from far away, faster and faster
				var far := (150.0 + 480.0 * fposmod(i * 0.381966, 1.0)) * (1.0 - gone * gone)
				var dir := Vector2.from_angle(i * 2.39996 + gone * 0.5)
				var col := Color(PagePacks.prism(h + beat * 0.1), 0.9 * pull * smoothstep(0.0, 0.35, gone) * smoothstep(20.0, 90.0, far))
				draw_polyline_colors(PackedVector2Array([to + dir.rotated(-0.10) * (far + 26.0 + 90.0 * gone), to + dir * far]), PackedColorArray([Color(col, 0.0), col]), 1.2 + 2.0 * gone, true)
			for i in 2:
				var x := fposmod(beat * (0.7 + 0.9 * pull) + i * 0.5, 1.0)
				draw_arc(to, 330.0 * (1.0 - x) * (1.0 - x) + 24.0, 0.0, TAU, 72, Color(PagePacks.prism(x + beat * 0.1), 0.5 * pull * smoothstep(0.0, 0.5, x)), 1.0 + 3.0 * x, true)
		if wave >= 0.0 and wave < 0.7: # it goes out over the floor and past the edges
			var x := 1.0 - (1.0 - wave / 0.7) ** 3
			for ring: Array in [[1.0, 14.0, 0.5], [0.86, 5.0, 0.9]]:
				draw_set_transform(at, 0.0, Vector2(1.0, 0.52))
				draw_arc(Vector2.ZERO, 60.0 + 820.0 * x * float(ring[0]), 0.0, TAU, 96, Color(PagePacks.prism(0.4 + x * 0.6).lightened(0.25), float(ring[2]) * (1.0 - x)), float(ring[1]) * (1.2 - x), true)
			draw_set_transform(Vector2.ZERO)
			Icons.put(self, "glow", Rect2(at - Vector2(620, 420), Vector2(1240, 840)), Color(1.0, 0.86, 0.94, maxf(0.0, 1.0 - wave / 0.22)))
		if burst > 0.01:
			for ring: Array in [[900.0, 0.55, 0.0], [430.0, 0.95, 0.35]]:
				var wide: float = ring[0] * (1.25 - 0.25 * burst)
				Icons.put(self, "glow", Rect2(star - Vector2(wide, wide) * 0.5, Vector2(wide, wide)), Color(PagePacks.PRISM[1].lerp(Color.WHITE, ring[2]), ring[1] * burst))
			for i in 26:
				var a := TAU * i / 26.0 + sin(i * 5.1) * 0.10
				_ray(star, a, 0.016 + 0.020 * absf(sin(i * 3.3)), (260.0 + 330.0 * absf(sin(i * 1.9))) * (1.35 - 0.6 * burst), Color(PagePacks.prism(i / 26.0 * 2.0), 0.85 * burst))

# ------------------------------------------------------------------ one thing from the pack
class Reward extends Control:
	var home := Vector2.ZERO
	var item: Dictionary = {}:
		set(v):
			item = v
			var skin := PagePacks.skin_of(v)
			_pic.weapon = "" if skin == "" else (str(UIData.class_now()["primary"]) if UIData.universal(skin) else str(v["weapon_id"]))
			_pic.skin = skin if skin != "" else "carbon"
			_art.show_art(str(v.get("kind", "")), str(v.get("id", "")))
			_show_side()
	var turn := 0.0: # 0 = its back, 1 = its face
		set(v):
			turn = v
			_show_side()
	var warm := 0.0: # a Mythic one that is about to turn: light comes round its edge
		set(v):
			if v != warm:
				warm = v
				_show_side()
	var _pic := SkinPic.new()
	var _art := MythicArt.new()
	var _edge := MythicArt.new("edge")
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pivot_offset_ratio = Vector2(0.5, 0.5)
		for c: Control in [_art, _pic, _edge]:
			add_child(c)
		_pic.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		_pic.offset_left = 12
		_pic.offset_right = -12
		_pic.offset_top = 44
		_pic.offset_bottom = 200
		_art.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		_art.offset_left = 1
		_art.offset_right = -1
		_art.offset_top = 42
		_art.offset_bottom = 200
		UI.full(_edge)
		for side: Array in [["left", -1.0], ["top", -1.0], ["right", 1.0], ["bottom", 1.0]]:
			_edge.set("offset_" + side[0], MythicArt.GROW * side[1])
		_show_side()
	func _show_side() -> void:
		var face := turn > 0.5
		var grand := PagePacks.mythic(PagePacks._rank(item))
		_pic.visible = face and _pic.weapon != ""
		_art.visible = face and _art.kind in ["trail", "kill", "banner"]
		_edge.visible = grand and (face or warm > 0.0)
		_edge.modulate.a = 1.0 if face else warm
		queue_redraw()
	func _sheet(col: Color, grow: float = 0.0) -> PackedVector2Array:
		var s := size
		const CUT := 12.0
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
		var strong := minf(PagePacks._rank(item) / 3.0, 1.0)
		Icons.put(self, "glow", Rect2(-w * 0.35, -h * 0.25, w * 1.7, h * 1.5), Color(ink, 0.16 + 0.30 * strong))
		var edge := _sheet(Color("#11191ffa"))
		var grand := PagePacks.mythic(PagePacks._rank(item))
		draw_rect(Rect2(1, 1, w - 2, h * 0.58), Color(ink, 0.10 + 0.08 * strong) if not grand else Color(PagePacks.PRISM[1], 0.10))
		UI.draw_fade_up(self, Rect2(1, h * 0.22, w - 2, h * 0.36), Color(0.036, 0.041, 0.049, 0.9))
		Icons.put(self, "glow", Rect2(w * 0.5 - 130, 122 - 80, 260, 160), Color(ink if not grand else PagePacks.PRISM[1], 0.30 + 0.25 * strong))
		draw_rect(Rect2(0, 0, w, 5), ink)
		UI.draw_text(self, "cond", Vector2(16, 30), rarity.to_upper(), 16, ink)
		var kind := str(item.get("kind", "skin"))
		var what := str(MythicCatalog.KINDS.get(kind, kind)).to_upper()
		if UIData.universal(PagePacks.skin_of(item)):
			what = "ALL %d WEAPONS" % WeaponDB.WEAPONS.size()
		elif str(item.get("weapon_id", "")) != "":
			what = UI.weapon_name(str(item["weapon_id"]))
		if kind == "reticle":
			PageLoadout.draw_glass(self, Vector2(w * 0.5, 122), 64.0, str(item["id"]))
		UIData.draw_fit(self, "stencil", Vector2(16, 246), str(item.get("name", item.get("id", ""))).to_upper(), 46, UI.TEXT, w - 32)
		UIData.draw_fit(self, "cond", Vector2(17, 270), what, 17, UI.MUTED, w - 34)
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
	const BEAM := 1.15 # metres
	var lid := 0.0
	var charge := 0.0
	var hush := 0.0 # 1 = all its light is held in, just before it opens
	var inside := 0.0 # the light in it, once it is open
	var glow := Color.WHITE
	var prism := 0.0 # 1 = the light of a Prestige Vault, or of something Mythic in any other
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
	var _sky := ShaderMaterial.new() # what is in it instead of light, when that is Mythic
	var _lamp := OmniLight3D.new()
	var _sparks := CPUParticles3D.new()
	var _beam := SupplyCase.beam(0.19, 0.64, BEAM)
	var _disc := MeshInstance3D.new() # light that goes round it on the floor
	var _spun := 0.0
	var _paint: ShaderMaterial
	var _drop := 0.0 # it has just been put down: how high it still is

	func _ready() -> void:
		super()
		_light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_sky.shader = preload("res://shaders/case_well.gdshader")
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
		bit.size = Vector2(0.013, 0.013)
		var round := GradientTexture2D.new()
		round.fill = GradientTexture2D.FILL_RADIAL
		round.fill_from = Vector2(0.5, 0.5)
		round.fill_to = Vector2(0.5, 0.0)
		round.width = 32
		round.height = 32
		round.gradient = Gradient.new()
		round.gradient.offsets = PackedFloat32Array([0.0, 0.22, 0.5, 1.0])
		round.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.18), Color(1, 1, 1, 0.0)])
		var m := StandardMaterial3D.new()
		m.albedo_texture = round
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		bit.material = m
		_sparks.mesh = bit
		for n: Node3D in [_well, _seam, _lamp, _sparks, _beam]:
			_pivot.add_child(n)
		var floor := PlaneMesh.new()
		floor.size = Vector2(1.9, 1.9)
		_disc.mesh = floor
		_disc.position.y = 0.004
		var swirl := ShaderMaterial.new()
		swirl.shader = preload("res://shaders/case_disc.gdshader")
		_disc.material_override = swirl
		_vp.add_child(_disc)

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
		_rim.light_color = PagePacks.TRIMS.get(tier, UI.ACCENT) if tier != "vault" else PagePacks.PRISM[1]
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
		_paint.set_shader_parameter("abyss", 1.0 if tier == "vault" else 0.0)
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
		l.text = PagePacks.short(tier)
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
			var many := Gradient.new()
			many.colors = PackedColorArray(PagePacks.PRISM + PagePacks.PRISM.slice(0, 1))
			many.offsets = PackedFloat32Array([0.0, 0.33, 0.66, 1.0])
			_sparks.color_initial_ramp = many if prism > 0.0 else null
			_sparks.color = glow.lightened(0.3) if prism <= 0.0 else Color(1.6, 1.6, 1.6)
			_sparks.amount = 70 if prism <= 0.0 else 220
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
		var caught := charge * prism * moves
		_cam.fov = 24.0 - 2.4 * caught * caught * (1.0 - low) # it draws the eye in too
		_spun += delta * (0.8 + 9.0 * caught * caught)
		_disc.visible = caught > 0.01
		_disc.material_override.set_shader_parameter("power", caught)
		_disc.material_override.set_shader_parameter("turned", _spun)
		_disc.material_override.set_shader_parameter("swallowed", hush)
		if _lid != null:
			_lid.rotation.x = -deg_to_rad(OPEN) * lid - absf(sin(_clock * 33.0)) * 0.035 * shake
		var lit := charge * (1.0 - 0.8 * hush)
		var hot := maxf(lit, inside)
		_light.albedo_color = Color(glow.lerp(Color.WHITE, 0.30 * hot) * (0.2 + 0.8 * hot), 1.0)
		_seam.visible = charge > 0.02 and lid < 0.5
		_well.visible = lid > 0.0
		_well.material_override = _sky if prism > 0.5 else _light
		_sky.set_shader_parameter("tint", glow)
		_sky.set_shader_parameter("power", minf(inside, 1.0) * (1.0 + 0.8 * maxf(inside - 1.0, 0.0)))
		_sky.set_shader_parameter("motion_scale", moves)
		_lamp.light_color = glow
		_lamp.light_energy = lit * 0.7 + inside * 1.6
		var rise := smoothstep(0.0, 1.0, minf(inside, 1.0)) * prism
		_beam.visible = rise > 0.01
		_beam.scale = Vector3(1.0, maxf(rise, 0.01), 0.62)
		_beam.position.y = 0.17 + BEAM * 0.5 * rise
		var light: ShaderMaterial = _beam.material_override
		light.set_shader_parameter("tint", Color(glow, rise * (0.55 + 0.45 * maxf(charge, inside - 1.0))))
		light.set_shader_parameter("prism", 1.0)
		light.set_shader_parameter("motion_scale", moves)
		if _paint != null:
			var rest: Color = PagePacks.prism(_clock * 0.06 * moves) if _tier == "vault" else PagePacks.TRIMS.get(_tier, UI.ACCENT)
			_paint.set_shader_parameter("glow", glow if charge > 0.02 or inside > 0.0 else rest)
			_paint.set_shader_parameter("power", maxf(lit, inside * 0.6))
			_paint.set_shader_parameter("motion_scale", moves)
