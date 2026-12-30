class_name BuyMenu
extends Control
## The shop, over the game gone out of focus: the loadout's table of weapons with a price on every card, and the one in
## focus large and in the round, measured against the gun you carry. One press buys, by number key or click: the card
## kicks, the thing flies to its place in the strip along the bottom, and the money runs down.

signal buy_requested(item_id: String)
signal close_requested
signal finish_changed(finish: String)

const EDGE := 64.0
const LEFT := 476.0
const HEAD := 132.0 # where the cards start
const FOOT := 104.0 # and end, from the bottom
const STAGE_H := 424.0
const GAP := 8
const CARRY := {"molly": "mollies", "flash": "flashes", "smoke": "smokes"} # how many: WeaponDB.GRENADE_CAPS

var is_open := false
var cards: Dictionary = {} # id -> Card
var stage: Stage3D

var _groups: Array = [] # [category, box, grid]
var _ffa_box: Control
var _ffa_cards: Array[FfaClassCard] = []
var _ffa_shown := 0
var _head := Head.new()
var _strip := Strip.new()
var _hints: Control
var _ffa_hints: Control
var _right: Control
var _title: PageLoadout.Title
var _notes: PageLoadout.Notes
var _emblem: TextureRect # large, for what has no model
var _low: Control
var _finish_box: Control
var _finishes: Array[PageLoadout.FinishCard] = []
var _stats: PageLoadout.Stats
var _go: Go
var _no: Glass
var _why: Label
var _why_icon: TextureRect
var _eco_bar: Control
var _eco_btns: Dictionary = {}
var _full_util_btn: Button
var _sell_mode := false
var _ghost: TextureRect # the thing on its way to its slot
var _shown := ""
var _want := ""
var _key := []
var _drag := false

func _ready() -> void:
	UI.full(self)
	var back := UI.backdrop()
	add_child(back)
	UI.full(back)
	add_child(_head)
	_head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_head.offset_left = EDGE
	_head.offset_right = -EDGE
	_head.offset_top = 26
	_head.offset_bottom = 116
	_build_list()
	_build_right()
	_eco_bar = UI.hbox(6)
	_eco_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_eco_bar)
	_eco_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_eco_bar.offset_left = EDGE + LEFT + 28
	_eco_bar.offset_top = 114
	_eco_bar.offset_right = EDGE + LEFT + 28 + 258
	_eco_bar.offset_bottom = 136
	for pair: Array in [["eco", "ECO"], ["half_buy", "HALF"], ["full_buy", "FULL"]]:
		var eb := Button.new()
		eb.text = pair[1]
		eb.custom_minimum_size = Vector2(78, 22)
		eb.focus_mode = Control.FOCUS_NONE
		eb.add_theme_font_override("font", UI.font("cond"))
		eb.add_theme_font_size_override("font_size", 12)
		eb.pressed.connect(func() -> void:
			MatchManager.issue_team_order(MatchManager.local_id, pair[0])
			refresh())
		_eco_bar.add_child(eb)
		_eco_btns[pair[0]] = eb
	_eco_bar.visible = false
	_full_util_btn = Button.new()
	_full_util_btn.text = "FULL UTIL"
	_full_util_btn.custom_minimum_size = Vector2(158, 22)
	_full_util_btn.focus_mode = Control.FOCUS_NONE
	_full_util_btn.add_theme_font_override("font", UI.font("cond"))
	_full_util_btn.add_theme_font_size_override("font_size", 12)
	_full_util_btn.pressed.connect(func() -> void: buy_requested.emit("full_util"))
	add_child(_full_util_btn)
	_full_util_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_full_util_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_full_util_btn.offset_right = -EDGE
	_full_util_btn.offset_left = -EDGE - 158
	_full_util_btn.offset_top = 114
	_full_util_btn.offset_bottom = 136
	_full_util_btn.visible = false
	add_child(_strip)
	_strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_strip.offset_left = EDGE
	_strip.offset_right = -EDGE
	_strip.offset_top = -84
	_strip.offset_bottom = -20
	_hints = UI.key_hints(["1-4", "Buy", UI.action_key("buy_menu"), "Close"])
	add_child(_hints)
	_hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hints.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hints.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hints.offset_right = -EDGE
	_hints.offset_bottom = -40
	_ffa_hints = UI.key_hints(["1-5", "Loadout", UI.action_key("buy_menu"), "Close"])
	add_child(_ffa_hints)
	_ffa_hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_ffa_hints.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_ffa_hints.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_ffa_hints.offset_right = -EDGE
	_ffa_hints.offset_bottom = -40
	_ffa_hints.visible = false
	_ghost = _picture()
	_ghost.visible = false
	add_child(_ghost)
	MatchManager.state_changed.connect(refresh)
	MatchManager.buy_result.connect(_on_result)
	visible = false
	UI.only_when_shown(self)

static func _picture() -> TextureRect:
	var t := TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

## Every category with something to choose in it, from the weapon table, then the gear, then (Free Play) the streaks.
func _build_list() -> void:
	var list := UI.vbox(14)
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(list)
	list.position = Vector2(EDGE, HEAD)
	list.custom_minimum_size.x = LEFT
	var key := 1
	var pair := UI.hbox(14) # the blades, and beside them the streaks: on a line of their own every card would be too low
	pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for cat: Array in UI.CATEGORIES + [["streaks", "Streaks"]]:
		var ids: Array = WeaponDB.STREAKS.map(func(s: Dictionary) -> String: return "streak_" + str(s["id"])) if cat[0] == "streaks" else UI.arsenal(cat[0])
		if cat[0] == "utility":
			ids = ids + ["defuse_kit"]
		var box := UI.vbox(6)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if cat[0] == "melee":
			list.add_child(pair)
		(pair if cat[0] in ["melee", "streaks"] else list).add_child(box)
		box.add_child(UI.header("Gear" if cat[0] == "utility" else cat[1]))
		var grid := GridContainer.new()
		grid.columns = 2 if ids.size() == 4 and cat[0] != "utility" else ids.size()
		grid.add_theme_constant_override("h_separation", GAP)
		grid.add_theme_constant_override("v_separation", GAP)
		box.add_child(grid)
		_groups.append([cat[0], pair if cat[0] == "melee" else box, grid])
		for id: String in ids:
			var c := Card.new(id)
			if cat[0] == "sniper" or id == "defuse_kit": # the others with a click: 4, 5 and 6 are the throw keys in a round
				c.key = key
				key += 1
			c.focus_entered.connect(func() -> void: _want = id)
			c.focus_exited.connect(func() -> void: _want = _shown)
			c.pressed.connect(_buy.bind(id))
			c.gui_input.connect(_on_card_input.bind(id))
			grid.add_child(c)
			cards[id] = c
	_ffa_box = UI.vbox(8)
	_ffa_box.add_child(UI.header("Loadouts"))
	for i in UIData.classes().size():
		var fc := FfaClassCard.new(i)
		fc.focus_entered.connect(func() -> void: _show_ffa_class(i))
		fc.pressed.connect(_pick_ffa_class.bind(i))
		_ffa_box.add_child(fc)
		_ffa_cards.append(fc)
	_ffa_box.visible = false
	list.add_child(_ffa_box)

func _build_right() -> void:
	_right = Control.new()
	_right.mouse_filter = Control.MOUSE_FILTER_STOP
	_right.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_drag = event.pressed
		elif event is InputEventMouseMotion and _drag:
			stage.turn(event.relative))
	add_child(_right)
	UI.full(_right)
	_right.offset_left = EDGE + LEFT + 28
	_right.offset_top = HEAD - 4
	_right.offset_right = -EDGE
	_right.offset_bottom = -FOOT
	_title = PageLoadout.Title.new()
	stage = Stage3D.new()
	_emblem = _picture()
	_notes = PageLoadout.Notes.new()
	_notes.stage = stage
	_notes.tag = ["", UI.TEXT, "", UI.TEXT] # the price is on the card and on the button
	for c: Control in [_title, _emblem, stage, _notes]:
		_right.add_child(c)
		c.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		c.offset_top = 14.0 if c == _title else 10.0
		c.offset_bottom = STAGE_H
	_title.offset_right = -154 # leave the zoom callout clear
	_emblem.offset_top = 110
	_emblem.offset_bottom = STAGE_H - 40
	_low = UI.hbox(24)
	_low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right.add_child(_low)
	_low.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_low.offset_top = STAGE_H + 14
	var picks := UI.vbox(12)
	picks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_low.add_child(picks)
	_finish_box = UI.vbox(6)
	picks.add_child(_finish_box)
	_finish_box.add_child(UI.header("Finish"))
	var row := UI.hbox(GAP)
	_finish_box.add_child(row)
	for f: String in WeaponDB.FINISHES:
		var b := PageLoadout.FinishCard.new(f)
		b.focus_entered.connect(func() -> void: _stand(_shown, f))
		b.focus_exited.connect(func() -> void: _stand(_shown, UIData.skin(_shown)))
		b.pressed.connect(_pick_finish.bind(b))
		row.add_child(b)
		_finishes.append(b)
	picks.add_child(UI.spacer(0, true))
	_go = Go.new()
	_go.pressed.connect(func() -> void:
		if _sell_mode:
			buy_requested.emit("sell:" + _shown)
		else:
			_buy(_shown))
	picks.add_child(_go)
	_no = Glass.make(16, 0.8, 14.0)
	_no.custom_minimum_size.y = 66
	picks.add_child(_no)
	var why := UI.hbox(12)
	_no.add_child(why)
	_why_icon = Icons.rect("lock", 20, UI.TEXT)
	why.add_child(_why_icon)
	_why = UI.label("", "h2")
	why.add_child(_why)
	var box := Glass.make(18, 0.80, 18.0)
	box.custom_minimum_size.x = 380
	_low.add_child(box)
	_stats = PageLoadout.Stats.new()
	box.add_child(_stats)

# ---------- in and out ----------

func open() -> void:
	is_open = true
	_key = []
	_shown = ""
	Motion.stop(self, "modulate:a")
	modulate.a = 0.0
	visible = true
	Motion.to(self, "modulate:a", 1.0, 0.14)
	_hints.visible = not UI.ffa_loadout()
	_ffa_hints.visible = UI.ffa_loadout()
	_fit()
	refresh()
	if UI.ffa_loadout():
		var idx := clampi(UIData.active_class(), 0, _ffa_cards.size() - 1)
		_show_ffa_class(idx)
		Motion.enter(_head, 0.0, Vector2(0, -18))
		for i in _ffa_cards.size():
			Motion.enter(_ffa_cards[i], 0.02 * i, Vector2(-26, 0))
		Motion.enter(_low, 0.08, Vector2(0, 20))
		Motion.enter(_strip, 0.10, Vector2(0, 20))
		_ffa_cards[idx].grab_focus.call_deferred()
		return
	# on what you carry, or the best rifle you can pay for
	var me := HudParts.local()
	var pick := str(me.get("primary_weapon", ""))
	if not cards.has(pick):
		pick = ""
		for id: String in cards:
			if UI.category(id) == "sniper" and WeaponDB.WEAPONS.has(id) and (pick == "" or _blocked(id, me) == ""):
				pick = id
	_show(pick)
	Motion.enter(_head, 0.0, Vector2(0, -18))
	var i := 0
	for id: String in cards:
		if cards[id].is_visible_in_tree():
			Motion.enter(cards[id], 0.012 * i, Vector2(-26, 0))
			i += 1
	Motion.enter(_low, 0.08, Vector2(0, 20))
	Motion.enter(_strip, 0.10, Vector2(0, 20))
	(cards[pick] as Card).grab_focus.call_deferred()

## Drawn a few times behind the loading picture: the first press of the key then opens it as fast as every other one.
func warm() -> void:
	visible = true
	_show("peregrine")
	for i in 4:
		await get_tree().process_frame
	visible = is_open

func close(at_once: bool = false) -> void:
	is_open = false
	_ghost.visible = false
	if at_once:
		visible = false
	else:
		Motion.leave(self)

## The cards share the height of the screen; few of them stay compact.
func _fit() -> void:
	if UI.ffa_loadout():
		for g: Array in _groups:
			(g[1] as Control).visible = false
		_ffa_box.visible = true
		var card_h := clampf((size.y - HEAD - FOOT - 32.0 - 8.0 * maxi(0, _ffa_cards.size() - 1)) / maxf(_ffa_cards.size(), 1), 82.0, 128.0)
		for fc in _ffa_cards:
			fc.custom_minimum_size = Vector2(LEFT, card_h)
		return
	_ffa_box.visible = false
	var lines := 0
	var shown := 0
	for g: Array in _groups:
		(g[1] as Control).visible = g[0] != "streaks" or UI.freeplay()
		if g[0] != "streaks": # (no line of their own)
			shown += 1
			lines += ceili(_there(g[2]) / float(g[2].columns))
	var tall := clampf((size.y - HEAD - FOOT - 26.0 * shown - 14.0 * (shown - 1) - GAP * (lines - shown)) / maxf(lines, 1), 78.0, 196.0)
	for id: String in cards:
		(cards[id] as Card).custom_minimum_size.y = tall

static func _there(grid: Control) -> int:
	return grid.get_children().filter(func(c: Control) -> bool: return c.visible).size()

# ---------- what it shows ----------

## An empty reason means the item can be bought.
func _blocked(id: String, me: Dictionary) -> String:
	if me.is_empty():
		return "UNAVAILABLE"
	if not UI.freeplay() and WeaponDB.WEAPONS.has(id) and not UIData.weapon_open(id):
		return "LVL %d" % UIData.weapon_unlock_level(id)
	if UI.ffa_loadout():
		if not (UI.category(id) in ["sniper", "precision", "sidearm"]):
			return "UNAVAILABLE"
		return "CLOSED" if not (MatchManager.phase in ["buy", "live"]) else ""
	if _have(id, me) >= _most(id) and not (UI.freeplay() and WeaponDB.WEAPONS.has(id) and UI.category(id) != "melee"): # (a gun taken again is full again)
		return "EQUIPPED" if _most(id) == 1 else "FULL"
	if MatchManager.phase != "buy" and not UI.freeplay():
		return "CLOSED"
	if not me.get("alive", true):
		return "NEXT ROUND"
	var short := UI.price(id) - int(me.get("money", 0))
	return "%s SHORT" % UI.money(short) if short > 0 and not UI.freeplay() else ""

static func _have(id: String, me: Dictionary) -> int:
	if CARRY.has(id):
		return int(me.get(CARRY[id], 0))
	if id == "defuse_kit":
		return int(me.get("has_defuse_kit", false))
	if id.begins_with("streak_"):
		return int((me.get("streaks", []) as Array).has(id.trim_prefix("streak_")))
	return int(id in UI.slots(me))

static func _most(id: String) -> int:
	return int(WeaponDB.GRENADE_CAPS.get(id, 1))

func refresh() -> void:
	if not is_open or not MatchManager.active:
		return
	var me := HudParts.local()
	var key := [me.get("money", 0), me.get("team", ""), UI.slots(me), me.get("has_defuse_kit", false), me.get("alive", true), me.get("mollies", 0), me.get("flashes", 0), me.get("smokes", 0), MatchManager.phase, (me.get("streaks", []) as Array).size(), UIData.active_class(), me.get("round_buys", []).duplicate(), str(MatchManager.team_eco_orders.get(me.get("team", ""), {}).get("order", ""))]
	var profile := UI.profile()
	key.append_array([profile.get("xp", 0), profile.get("prestige", 0), profile.get("unlock_all", false)])
	if key == _key:
		return
	_head.put(int(me.get("money", 0)), _key.is_empty())
	_key = key
	_head.pays = _pays(me)
	var show_eco := MatchManager.mode == "snd" and MatchManager.phase == "buy"
	_eco_bar.visible = show_eco
	if show_eco:
		var cur_eco := str(MatchManager.team_eco_orders.get(me.get("team", ""), {}).get("order", ""))
		for oid: String in _eco_btns:
			var eb: Button = _eco_btns[oid]
			var on := oid == cur_eco
			eb.add_theme_color_override("font_color", UI.ON_ACCENT if on else UI.TEXT)
			var sb := StyleBoxFlat.new()
			sb.bg_color = UI.ACCENT if on else Color(0.08, 0.09, 0.11, 0.85)
			sb.border_color = UI.ACCENT if on else UI.LINE_HI
			sb.set_border_width_all(1)
			eb.add_theme_stylebox_override("normal", sb)
			eb.add_theme_stylebox_override("hover", sb)
			eb.add_theme_stylebox_override("pressed", sb)
	var show_util := (MatchManager.mode == "snd" and MatchManager.phase == "buy") or UI.freeplay()
	_full_util_btn.visible = show_util
	if show_util:
		var plan := MatchManager.full_util_plan(me)
		var cost := MatchManager.full_util_cost(me)
		var money := int(me.get("money", 0))
		var can_afford_any := UI.freeplay()
		if not can_afford_any:
			var eco: Dictionary = WeaponDB.ECONOMY
			for sub: String in plan:
				var scost := int(eco["defuse_kit_cost"] if sub == "defuse_kit" else eco[sub + "_cost"])
				if money >= scost:
					can_afford_any = true
					break
		var full_already := not UI.freeplay() and plan.is_empty()
		_full_util_btn.disabled = full_already
		_full_util_btn.text = "FULL UTIL" if UI.freeplay() else ("UTIL FULL" if full_already else "FULL UTIL  %s" % UI.money(cost))
		_full_util_btn.add_theme_color_override("font_color", UI.MUTED if full_already else (UI.TEXT if can_afford_any else UI.DANGER))
		var usb := StyleBoxFlat.new()
		usb.bg_color = Color(0.06, 0.07, 0.09, 0.72) if full_already else Color(0.08, 0.09, 0.11, 0.88)
		usb.border_color = UI.LINE if full_already else (UI.ACCENT if can_afford_any else UI.DANGER)
		usb.set_border_width_all(1)
		_full_util_btn.add_theme_stylebox_override("normal", usb)
		_full_util_btn.add_theme_stylebox_override("hover", usb)
		_full_util_btn.add_theme_stylebox_override("pressed", usb)
		_full_util_btn.add_theme_stylebox_override("disabled", usb)
	if UI.ffa_loadout():
		for fc in _ffa_cards:
			fc.chosen = fc.index == UIData.active_class()
			fc.queue_redraw()
		_strip.put(me)
		_verdict()
		return
	var kit: Card = cards["defuse_kit"]
	kit.visible = me.get("team", "") == "defense"
	(kit.get_parent() as GridContainer).columns = 4 if kit.visible else 3
	for id: String in cards:
		var c: Card = cards[id]
		c.have = _have(id, me)
		c.most = _most(id)
		c.why = _blocked(id, me)
		c.locked = c.why.begins_with("LVL ")
		c.chosen = c.most == 1 and c.have == 1
		c.dress()
	if not _ghost.visible:
		_strip.put(me)
	_verdict()

## What this round pays: [won or lost or planted, how much].
static func _pays(me: Dictionary) -> Array:
	var attack: bool = me.get("team", "attack") == "attack"
	var out := [["WIN", WeaponDB.ECONOMY["win_elimination"]], ["LOSE", WeaponDB.get_loss_bonus((MatchManager.loss_streak_attack if attack else MatchManager.loss_streak_defense) + 1)]]
	if attack:
		out.append(["PLANT", WeaponDB.ECONOMY["plant_team_bonus"]])
	return out

func _show(id: String) -> void:
	_want = id
	if id == _shown:
		return
	_shown = id
	var gun := WeaponDB.WEAPONS.has(id)
	var model := gun or id in UI.THROWABLES
	stage.visible = model
	_emblem.visible = not model
	if model:
		_stand(id, UIData.skin(id) if gun else "carbon")
	else:
		_emblem.texture = Icons.get_icon(id.replace("streak_", "streak-"))
		_emblem.modulate = Color(UI.TEXT, 0.92)
		Motion.pop(_emblem, 1.15)
	_title.show_weapon(id)
	_notes.show_weapon(id)
	_finish_box.modulate.a = 1.0 if gun else 0.0
	for f in _finishes:
		if gun:
			f.weapon = id
		f.focus_mode = Control.FOCUS_ALL if gun else Control.FOCUS_NONE
	# against the gun in your hands, a blade against the other one
	var slots := UI.slots(HudParts.local())
	var mine: String = slots[2] if UI.category(id) == "melee" else slots.filter(func(s: String) -> bool: return s != "")[0]
	_stats.show_rows(_rows(id), _rows(mine) if gun and mine != id else [])
	_verdict()

static func _rows(id: String) -> Array:
	if id == "defuse_kit":
		var kit: float = MatchManager.DEFUSE_TIME_KIT
		var bare: float = MatchManager.DEFUSE_TIME_NORMAL
		return [["Defuse", "%.1fs" % kit, kit / bare, true], ["Without", "%.1fs" % bare, 1.0, false]]
	if id.begins_with("streak_"):
		var s := WeaponDB.get_streak(id.trim_prefix("streak_"))
		return [["Score", str(int(s["score"])), float(s["score"]) / float(WeaponDB.STREAKS[-1]["score"]), false], ["Lasts", "%ds" % int(s["duration"]), float(s["duration"]) / maxf(10.0, float(WeaponDB.STREAKS[-1]["duration"])), false]]
	return PageLoadout._rows(id).filter(func(r: Array) -> bool: return r[0] in ["Cycle", "Body", "Move"] if UI.category(id) == "melee" else r[0] != "Price") # (no more to a blade)

## The one amber button of the screen, or why there is none.
func _verdict() -> void:
	if _shown == "":
		return
	if UI.ffa_loadout():
		_sell_mode = false
		_go.visible = true
		_no.visible = false
		_go.price = ""
		_go.label = "ACTIVE" if _ffa_shown == UIData.active_class() else "EQUIP"
		_go.queue_redraw()
		return
	var me := HudParts.local()
	var why := _blocked(_shown, me)
	var price := UI.price(_shown)
	_sell_mode = MatchManager.mode == "snd" and MatchManager.phase == "buy" and MatchManager.can_sell(me, _shown) and why in ["EQUIPPED", "FULL"]
	if _sell_mode:
		_go.visible = true
		_no.visible = false
		_go.price = "+" + UI.money(price)
		_go.label = "SELL"
		_go.queue_redraw()
		return
	_go.visible = why == ""
	_no.visible = why != ""
	_go.price = "" if UI.freeplay() or UI.ffa_loadout() or price == 0 else UI.money(price)
	_go.label = ("KEEP" if _have(_shown, me) > 0 else "EQUIP") if UI.ffa_loadout() else ("TAKE" if UI.freeplay() else ("EQUIP" if price == 0 else "BUY"))
	_go.queue_redraw()
	var got := why in ["EQUIPPED", "FULL"]
	_why.text = why
	_why.add_theme_color_override("font_color", UI.TEXT if got else UI.DANGER)
	_why_icon.texture = Icons.get_icon("check" if got else "lock")
	_why_icon.modulate = UI.ACCENT if got else UI.DANGER

## A weapon on the stage in a skin: the one it wears, or a finish that is only looked at.
func _stand(id: String, skin: String) -> void:
	stage.show_weapon(id, skin if skin in WeaponDB.FINISHES else "carbon")
	if UIData.script_of("skins") != null and stage._model != null:
		UIData.script_of("skins").call("apply_skin", stage._model, skin, 1.0)

func _pick_finish(b: PageLoadout.FinishCard) -> void:
	if b.locked:
		return
	UI.set_finish(_shown, b.finish)
	for f in _finishes:
		f.weapon = _shown
	(cards[_shown] as Card).dress()
	_strip.put(HudParts.local())
	finish_changed.emit(b.finish)

# ---------- buying ----------

func _show_ffa_class(idx: int) -> void:
	var list := UIData.classes()
	if idx < 0 or idx >= list.size():
		return
	_ffa_shown = idx
	var c: Dictionary = list[idx]
	var gun: String = str(c["primary"])
	_shown = gun
	_want = gun
	stage.visible = true
	_emblem.visible = false
	_stand(gun, UIData.skin(gun))
	_title.show_weapon(gun)
	_notes.show_weapon(gun)
	_finish_box.modulate.a = 0.0
	for f in _finishes:
		f.focus_mode = Control.FOCUS_NONE
	var on_parts := UIData.parts(c, "primary")
	var known := UIData.class_perks(c)
	var rows := UIData.stats(gun, on_parts, known).map(func(r: Dictionary) -> Array:
		return [r["label"], r["value"], r["share"], int(r["better"]) > 0])
	_stats.show_rows(rows, [])
	_verdict()

func _pick_ffa_class(idx: int) -> void:
	if idx < 0 or idx >= _ffa_cards.size():
		return
	UIData.set_active_class(idx)
	UIData.tell_class()
	_show_ffa_class(idx)
	AudioManager.play_2d("buy_ok", -6.0)
	_strip.put(HudParts.local())
	_strip.flash(str(UIData.class_now()["primary"]))
	refresh()
	if MatchManager.phase == "live":
		close_requested.emit()

func _buy(id: String) -> void:
	if UI.ffa_loadout():
		_pick_ffa_class(_ffa_shown)
		return
	if _blocked(id, HudParts.local()) != "":
		_refuse(id)
		return
	if UI.ffa_loadout() and _have(id, HudParts.local()) > 0:
		AudioManager.play_2d("buy_ok", -6.0)
		if MatchManager.phase == "live":
			close_requested.emit()
		return
	buy_requested.emit(id)

func _refuse(id: String) -> void:
	AudioManager.play_2d("buy_fail", -8.0)
	if cards.has(id):
		(cards[id] as Card).refuse()
	if _blocked(id, HudParts.local()).ends_with("SHORT"):
		_head.short = 1.0

func _on_card_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		if MatchManager.mode == "snd" and MatchManager.phase == "buy" and MatchManager.can_sell(HudParts.local(), id):
			buy_requested.emit("sell:" + id)
			get_viewport().set_input_as_handled()

## What the match says to an order.
func _on_result(ok: bool, id: String, _msg: String) -> void:
	if not is_open:
		return
	if id.begins_with("sell:") or id == "full_util":
		if ok:
			AudioManager.play_2d("buy_ok", -6.0)
			_strip.put(HudParts.local())
			refresh()
		else:
			AudioManager.play_2d("buy_fail", -8.0)
		return
	if not cards.has(id):
		return
	if not ok:
		_refuse(id)
		return
	AudioManager.play_2d("buy_ok", -6.0)
	if UI.ffa_loadout():
		_strip.put(HudParts.local())
		_strip.flash(id)
		refresh()
		if MatchManager.phase == "live":
			close_requested.emit()
		return
	var c: Card = cards[id]
	c.hit()
	if Motion.still():
		_land(id)
		return
	Motion.tween(c, "kick").tween_property(c, "kick", 0.0, 0.32).from(1.0).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	if _strip.place(id).size == Vector2.ZERO:
		return
	var here := get_global_transform().affine_inverse()
	var from: Rect2 = here * c.get_global_rect()
	var to: Rect2 = here * (_strip.get_global_transform() * _strip.place(id))
	_ghost.texture = c.pic()
	_ghost.modulate = Color(1.7, 1.6, 1.4)
	_ghost.position = from.position
	_ghost.size = from.size
	_ghost.visible = true
	var tw := Motion.tween(_ghost, "fly").set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_ghost, "position", to.position, 0.24)
	tw.tween_property(_ghost, "size", to.size, 0.24)
	tw.chain().tween_callback(_land.bind(id))

func _land(id: String) -> void:
	_ghost.visible = false
	_strip.put(HudParts.local())
	_strip.flash(id)

func _process(delta: float) -> void:
	refresh()
	_head.tick(delta)
	_strip.tick(delta)
	# sliding over a card on the way to another does not show it: the mouse has to slow down on it
	if not UI.ffa_loadout() and _want != _shown and _want != "" and is_open and Input.get_last_mouse_velocity().length() < 900.0:
		_show(_want)
	if is_open and stage != null and stage.visible:
		var pads := Input.get_connected_joypads()
		if not pads.is_empty():
			var stick := Vector2(Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_X), Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_Y))
			if stick.length() > GameConfig.controller_deadzone:
				stage.turn(stick * 420.0 * delta)

func _input(event: InputEvent) -> void:
	if not is_open:
		return
	var can_close := MatchManager.phase != "buy" or UI.freeplay() or UI.ffa_loadout()
	if can_close and (event.is_action_pressed("buy_menu") or event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B)):
		close_requested.emit()
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var n: int = event.keycode - KEY_0
	if n < 1 or n > 9:
		n = event.keycode - KEY_KP_0
	if UI.ffa_loadout():
		if n >= 1 and n <= _ffa_cards.size():
			_ffa_cards[n - 1].grab_focus()
			_pick_ffa_class(n - 1)
			get_viewport().set_input_as_handled()
		return
	for id: String in cards:
		if n > 0 and cards[id].key == n and cards[id].is_visible_in_tree():
			_show(id)
			(cards[id] as Card).grab_focus()
			_buy(id)
			get_viewport().set_input_as_handled()
			return

# ------------------------------------------------------------------ one loadout in Free for All
class FfaClassCard extends Tile:
	var index := 0
	func _init(i: int) -> void:
		super()
		index = i
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _draw() -> void:
		var list := UIData.classes()
		if index >= list.size():
			return
		var c: Dictionary = list[index]
		var on := chosen or has_focus()
		var w := size.x
		var h := size.y
		var pri := str(c["primary"])
		var sec := str(c["secondary"])
		var mel := LoadoutDB.blade(str(c.get("melee", "knife")))
		PageLoadout.draw_fit(self, UIData.pic(pri, UIData.skin(pri)), Rect2(w - 166, 10, 148, h - 20), Color(1, 1, 1, 0.96 if chosen else (0.78 if on else 0.52)))
		draw_rect(Rect2(12, 12, 22, 22), Color(0.03, 0.034, 0.04, 0.8))
		UI.outline(self, Rect2(12, 12, 22, 22), UI.ACCENT if on else UI.LINE_HI)
		UI.draw_text(self, "cond", Vector2(12, 28), str(index + 1), 15, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 22)
		UI.draw_text(self, "head", Vector2(44, 30), "LOADOUT %d" % (index + 1), 24, UI.TEXT if on else Color(UI.TEXT, 0.78))
		var weapons_line := "%s  ·  %s  ·  %s" % [UIData.gun_name(pri), UIData.gun_name(sec), UIData.gun_name(mel)]
		UIData.draw_fit(self, "cond", Vector2(14, h * 0.5 + 8), weapons_line, 14, Color(UI.TEXT, 0.9 if on else 0.65), w - 184)
		var perks := UIData.class_perks(c).filter(func(p: String) -> bool: return p != "").map(func(p: String) -> String: return str(UIData.perks().get(p, {}).get("name", p)).to_upper())
		var pri_parts: Dictionary = UIData.parts(c, "primary")
		var parts_list: Array = []
		for p: Variant in pri_parts.values():
			if str(p) != "":
				parts_list.append(UIData.part_name(str(p)))
		var meta := "  ·  ".join(perks + parts_list)
		UIData.draw_fit(self, "cond", Vector2(14, h - 14), meta if meta != "" else "STANDARD KIT", 13, UI.ACCENT if chosen else UI.MUTED, w - 184)
		if chosen:
			draw_rect(Rect2(0, 0, 4, h), UI.ACCENT)
			draw_chosen(22)

# ------------------------------------------------------------------ one thing for sale
class Card extends Tile:
	var id := ""
	var key := 0
	var why := ""
	var have := 0
	var most := 1
	var kick := 0.0: # just bought: the picture jumps
		set(v):
			kick = v
			queue_redraw()
	var _pic: SkinPic # a weapon, in the skin it wears

	func _init(p_id: String) -> void:
		super()
		id = p_id
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if WeaponDB.WEAPONS.has(id):
			_pic = SkinPic.new()
			_pic.weapon = id
			_pic.show_behind_parent = true
			add_child(_pic)

	func dress() -> void:
		if _pic != null:
			_pic.skin = UIData.skin(id)
		queue_redraw()

	func pic() -> Texture2D:
		var p := UI.weapon_pic(id, UI.finish(id) if WeaponDB.WEAPONS.has(id) else "")
		return p if p != null else Icons.get_icon(id.replace("streak_", "streak-"))

	func _draw() -> void:
		var small := size.x < 170.0
		var narrow := size.x < 120.0 # (four or more in a line)
		var lit := 1.3 if has_focus() else (1.1 if chosen else 0.86)
		if why != "" and not chosen and why != "FULL":
			lit *= 0.45
		lit += kick * 0.8
		var box := Rect2(12, 12, size.x - 24, size.y - (46 if small else 52))
		if size.y < 90.0: # a low card gives its margins to the picture
			box = Rect2(12, 7, size.x - 24, size.y - (36 if small else 42))
		if id in UI.THROWABLES and size.y < 130.0 and not narrow: # tall things on a low card: between the name and the price
			box = Rect2(12, 7, size.x - 24, size.y - 26)
		box = box.grow(kick * 9.0)
		box.position.x += kick * 26.0
		if not WeaponDB.WEAPONS.has(id) and not id in UI.THROWABLES:
			box = box.grow(-minf(box.size.y * 0.12, 12.0))
		if _pic != null:
			_pic.position = box.position
			_pic.size = box.size
			_pic.lit = lit
		else:
			PageLoadout.draw_fit(self, pic(), box, Color(lit, lit, lit))
		if key > 0:
			draw_rect(Rect2(12, 12, 22, 22), Color(0.03, 0.034, 0.04, 0.8))
			UI.outline(self, Rect2(12, 12, 22, 22), UI.ACCENT if has_focus() else UI.LINE_HI)
			UI.draw_text(self, "cond", Vector2(12, 28), str(key), 15, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 22)
		var y := size.y - 14.0
		UI.draw_text(self, "head", Vector2(14, y), "KIT" if id == "defuse_kit" else UIData.gun_name(id), 16 if narrow else (18 if small else 25), UI.TEXT if (chosen or has_focus() or why == "") else Color(UI.TEXT, 0.6))
		if most > 1: # how many you hold
			for i in most:
				var r := Rect2(size.x - 14 - (most - i) * 13.0, 14, 9, 9)
				if i < have:
					draw_rect(r, UI.TEXT)
				else:
					UI.outline(self, r, UI.LINE_HI)
		if locked:
			PageLoadout.draw_lock(self, why)
		elif chosen:
			draw_rect(Rect2(0, 0, 4, size.y), UI.ACCENT)
			draw_chosen(24)
			if MatchManager.mode == "snd" and MatchManager.phase == "buy" and MatchManager.can_sell(HudParts.local(), id):
				UI.draw_text(self, "cond", Vector2(0, size.y - 12), "RMB SELL", 10 if narrow else 11, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 14)
		elif UI.price(id) > 0 and not UI.freeplay() and not UI.ffa_loadout():
			var at := Vector2(0, y - (18.0 if small and WeaponDB.WEAPONS.has(id) else 0.0)) # (a gun's name leaves it no room on a small card)
			UI.draw_text(self, "num", at, UI.money(UI.price(id)), 15 if narrow else (17 if small else 25), UI.DANGER if why.ends_with("SHORT") else (UI.DIM if why != "" else UI.ACCENT), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 14)
			if MatchManager.mode == "snd" and MatchManager.phase == "buy" and MatchManager.can_sell(HudParts.local(), id):
				UI.draw_text(self, "cond", Vector2(14, 24 if key > 0 else 18), "RMB SELL", 10, UI.ACCENT)

# ------------------------------------------------------------------ the amber button
class Go extends Tile:
	var price := ""
	var label := "BUY"
	func _init() -> void:
		super("", true)
		custom_minimum_size.y = 66
	func _draw() -> void:
		var y := size.y * 0.5 + 13.0
		UI.draw_text(self, "head", Vector2(24, y), label, 36, UI.ON_ACCENT)
		UI.draw_text(self, "num", Vector2(0, y), price, 36, UI.ON_ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 44)

# ------------------------------------------------------------------ the clock, what the round pays, the money
class Head extends Control:
	var pays: Array = []
	var short := 0.0 # just refused for want of money: it shows red
	var _money := 0.0 # as written, on its way to _to
	var _to := 0
	var _spent := 0
	var _age := 9.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func put(v: int, at_once: bool) -> void:
		if at_once or Motion.still():
			_money = v
			_age = 9.0
		elif v < _to:
			_spent = _to - v
			_age = 0.0
		_to = v

	func tick(delta: float) -> void:
		_age += delta
		short = maxf(0.0, short - delta * 2.5)
		_money = lerpf(_money, _to, 1.0 - exp(-14.0 * delta)) if absf(_money - _to) > 4.0 else float(_to)
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var line := 86.0
		UI.draw_text(self, "stencil", Vector2(-3, 66), "LOADOUT" if UI.ffa_loadout() else "BUY", 84, UI.TEXT)
		draw_rect(Rect2(0, line, w, UI.hair), UI.LINE_HI)
		if UI.ffa_loadout():
			if MatchManager.phase == "buy":
				var ft: float = MatchManager.phase_timer
				var fhot := ft <= 5.0
				UI.draw_num(self, "digit", Vector2(UI.text_w("stencil", "LOADOUT", 84) + 26, 66), UI.clock(ft), 84, UI.DANGER if fhot else Color(UI.TEXT, 0.5))
				var fshare := clampf(ft / maxf(1.0, float(MatchManager.config.get("ffa_prep_time", 15.0))), 0.0, 1.0)
				draw_rect(Rect2(0, line - 1, w * fshare, 3), UI.DANGER if fhot else UI.ACCENT)
				UI.draw_text(self, "digit", Vector2(0, 66), "STARTING", 64, UI.DANGER if fhot else UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, w)
			else:
				UI.draw_text(self, "digit", Vector2(0, 66), "FREE FOR ALL", 64, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, w)
			return
		if UI.freeplay():
			UI.draw_text(self, "digit", Vector2(0, 66), "FREE", 84, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, w)
			return
		var t: float = MatchManager.phase_timer if MatchManager.phase == "buy" else 0.0
		var hot := t <= 5.0
		UI.draw_num(self, "digit", Vector2(UI.text_w("stencil", "BUY", 84) + 26, 66), UI.clock(t), 84, UI.DANGER if hot else Color(UI.TEXT, 0.5))
		var share := clampf(t / float(MatchManager.config["buy_time"]), 0.0, 1.0)
		draw_rect(Rect2(0, line - 1, w * share, 3), UI.DANGER if hot else UI.ACCENT)
		var txt := UI.money(roundi(_money))
		var kick := 1.0 - clampf(_age / 0.3, 0.0, 1.0)
		UI.draw_num(self, "digit", Vector2(0, 66), txt, 84, UI.ACCENT.lerp(UI.DANGER, short).lerp(Color.WHITE, kick * 0.7), HORIZONTAL_ALIGNMENT_RIGHT, w)
		var x := w - maxf(UI.num_w("digit", txt, 84), UI.num_w("digit", "$0,000", 84)) - 48.0
		if _age < 0.9: # what has just gone out, falling away under it
			var a := clampf((0.9 - _age) / 0.35, 0.0, 1.0)
			UI.draw_num(self, "num", Vector2(0, line + 32.0 + _age * 10.0), "-" + UI.money(_spent), 30, Color(UI.DANGER, a), HORIZONTAL_ALIGNMENT_RIGHT, w)
		for i in range(pays.size() - 1, -1, -1):
			UI.draw_text(self, "num", Vector2(x - 120, 46), "+" + UI.money(int(pays[i][1])), 26, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 120)
			UI.draw_text(self, "cond", Vector2(x - 120, 65), pays[i][0], 14, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 120)
			x -= 116.0

# ------------------------------------------------------------------ what you carry: slots 1, 2 and 3, then the gear
class Strip extends Control:
	const W := 226.0
	const G := 82.0
	var _slots: Array = ["", "", ""]
	var _gear: Dictionary = {} # id -> [how many, of how many]
	var _lit: Dictionary = {}  # id -> 1 to 0: just landed
	var _pics: Array[SkinPic] = [SkinPic.new(), SkinPic.new(), SkinPic.new()]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		for p in _pics:
			p.lit = 1.05
			add_child(p)

	func put(me: Dictionary) -> void:
		_slots = UI.slots(me)
		for i in 3:
			_pics[i].visible = _slots[i] != ""
			if _pics[i].visible:
				_pics[i].weapon = _slots[i]
				_pics[i].skin = UIData.skin(_slots[i])
		_gear.clear()
		if not UI.ffa_loadout():
			for id: String in UI.THROWABLES:
				_gear[id] = [int(me.get(BuyMenu.CARRY[id], 0)), int(WeaponDB.GRENADE_CAPS[id])]
			if me.get("team", "") == "defense":
				_gear["defuse_kit"] = [int(me.get("has_defuse_kit", false)), 1]
		queue_redraw()

	func flash(id: String) -> void:
		_lit[id] = 1.0

	func tick(delta: float) -> void:
		for id: String in _lit.keys():
			_lit[id] -= delta * 3.0
			if _lit[id] <= 0.0:
				_lit.erase(id)
			queue_redraw()

	## Where a thing goes; nowhere for a streak.
	func place(id: String) -> Rect2:
		if WeaponDB.WEAPONS.has(id):
			var i := {"sidearm": 1, "melee": 2}.get(UI.category(id), 0) as int
			return Rect2(i * (W + 8.0), 0, W, size.y)
		var k := _gear.keys().find(id)
		return Rect2(3.0 * (W + 8.0) + 12.0 + k * (G + 6.0), 0, G, size.y) if k >= 0 else Rect2()

	func _draw() -> void:
		for i in 3:
			var id: String = _slots[i]
			var r := Rect2(i * (W + 8.0), 0, W, size.y)
			_cell(r, id, id != "")
			if id != "":
				_pics[i].position = Vector2(r.position.x + 94, 6)
				_pics[i].size = Vector2(W - 104, size.y - 12)
				UIData.draw_fit(self, "head", Vector2(r.position.x + 12, size.y - 11), UIData.gun_name(id), 20, UI.TEXT, 78)
			UI.draw_text(self, "cond", Vector2(r.position.x + 12, 21), str(i + 1), 15, UI.ACCENT if id != "" else UI.DIM)
		for id: String in _gear:
			var r := place(id)
			var n: int = _gear[id][0]
			_cell(r, id, n > 0)
			var ink := UI.TEXT if n > 0 else Color(UI.TEXT, 0.25)
			Icons.draw(self, id, Vector2(r.position.x + 12, size.y * 0.5), 34, ink)
			for k in int(_gear[id][1]):
				var p := Rect2(r.end.x - 22, size.y - 20 - k * 14.0, 9, 9)
				if k < n:
					draw_rect(p, UI.TEXT)
				else:
					UI.outline(self, p, UI.LINE_HI)

	func _cell(r: Rect2, id: String, full: bool) -> void:
		draw_rect(r, Color(0.022, 0.025, 0.030, 0.72 if full else 0.4))
		draw_rect(Rect2(r.position, Vector2(r.size.x, UI.hair)), UI.LINE_HI if full else UI.LINE)
		var k: float = _lit.get(id, 0.0)
		if k > 0.0:
			draw_rect(r, Color(UI.ACCENT, 0.55 * k))
			draw_rect(Rect2(r.position, Vector2(r.size.x, 3)), Color(UI.ACCENT, k))
