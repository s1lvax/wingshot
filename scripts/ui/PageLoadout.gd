class_name PageLoadout
extends Control
## The five classes, the same in every mode: what each carries, what is on its guns and what its owner knows. The class
## in use is the one on the table. A card in focus is tried on: the weapon on the stage, its numbers against the bare
## one. A press puts it in the class.

signal finish_changed(finish: String)

const LEFT := 476.0
const GAP := 8.0
const BAR := 56.0      # the classes, along the top
const NUMBERS := 300.0 # the panel with the weapon's numbers
const SLOTS := [["primary", "Primary", 4, 72.0], ["secondary", "Secondary", 3, 64.0], ["melee", "Melee", 2, 64.0]] # slot, title, columns, height
const PERKS := [["perk1", "mobility", "Mobility"], ["perk2", "combat", "Combat"]] # key in a class, slot of the perk, title

var cards: Dictionary = {} # weapon id -> KitCard
var classes: Array[ClassTile] = []
var parts: Array[PartCard] = []
var perks: Array[PerkRow] = []
var skins: Array[SkinCard] = []
var stage: Stage3D
var numbers := Numbers.new()

var _shown := "" # the weapon on the stage
var _slot := "primary" # and the slot it belongs to
var _want := "" # the card in focus; it is shown once the mouse has slowed down
var _trying: Tile # the part, perk or skin in focus
var _title := Title.new()
var _notes := Notes.new()
var _scope := ScopeView.new()
var _reticles: Array[ReticleCard] = []
var _reticle_box: Control
var _parts_row := UI.hbox(20)
var _parts_tab := Tile.SubTab.new("Parts")
var _skins_tab := Tile.SubTab.new("Skins")
var _skin_grid := GridContainer.new()
var _skin_line := SkinLine.new()
var _drag := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := UI.hbox(int(GAP))
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = BAR
	for i in UIData.classes().size():
		var t := ClassTile.new(i)
		t.focus_entered.connect(_try.bind(null))
		t.pressed.connect(use_class.bind(i))
		bar.add_child(t)
		classes.append(t)
	_build_kit()
	var right := UI.vbox(12)
	add_child(right)
	UI.full(right)
	right.offset_left = LEFT + 20
	right.offset_top = BAR + 12
	var tabs := UI.hbox(8)
	right.add_child(tabs)
	tabs.add_child(_parts_tab)
	tabs.add_child(_skins_tab)
	_parts_tab.pressed.connect(_show_skins.bind(false))
	_skins_tab.pressed.connect(_show_skins.bind(true))
	_skin_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(_skin_line)
	var top := UI.hbox(20)
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(top)
	var room := Control.new()
	room.mouse_filter = Control.MOUSE_FILTER_STOP
	room.gui_input.connect(_on_stage_input)
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(room)
	stage = Stage3D.new()
	stage.fill = 0.79
	_notes.stage = stage
	_notes.price_only = true
	_scope.visible = false
	for c: Control in [_title, stage, _notes, _scope]:
		room.add_child(c)
		UI.full(c)
	_title.offset_top = 14
	_title.offset_right = -150 # beside it the price
	_notes.offset_top = 4
	_notes.offset_right = -24 # its lines reach a little over its own edge
	var box := Glass.make(16, 0.80, 18.0)
	box.custom_minimum_size.x = NUMBERS
	top.add_child(box)
	box.add_child(numbers)
	_build_parts(right)
	_build_skins(right)
	_show_skins(false)
	UI.only_when_shown(self)

## Weapons by slot, then what the player knows.
func _build_kit() -> void:
	var col := UI.vbox(10)
	add_child(col)
	col.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	col.offset_right = LEFT
	col.offset_top = BAR + 12
	for s: Array in SLOTS:
		var grid := _group(col, s[1], s[2])
		for id: String in UIData.arsenal(s[0]):
			var c := KitCard.new(id)
			c.custom_minimum_size = Vector2((LEFT - GAP * (s[2] - 1)) / s[2], s[3])
			if s[0] == "melee": # what the second one asks for needs the room
				c.custom_minimum_size.x += 60.0 if id == "butterfly" else -60.0
			c.focus_entered.connect(func() -> void:
				_trying = null
				_want = id)
			c.focus_exited.connect(func() -> void: _want = _shown)
			c.pressed.connect(carry.bind(id))
			grid.add_child(c)
			cards[id] = c
	for s: Array in PERKS:
		var grid := _group(col, s[2], 1)
		grid.add_theme_constant_override("v_separation", 4)
		for id: String in UIData.perks():
			if UIData.perks()[id]["slot"] == s[1]:
				var r := PerkRow.new(id, s[0])
				r.focus_entered.connect(_try.bind(r))
				r.pressed.connect(learn.bind(r))
				grid.add_child(r)
				perks.append(r)

func _group(col: Control, title: String, columns: int) -> GridContainer:
	var group := UI.vbox(6)
	col.add_child(group)
	group.add_child(UI.header(title))
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", int(GAP))
	grid.add_theme_constant_override("v_separation", int(GAP))
	group.add_child(grid)
	return grid

## Magazine, laser, scope picture: a row of cards under a heading each.
func _build_parts(right: Control) -> void:
	right.add_child(_parts_row)
	for g: Array in [["mag", "Magazine", 100.0], ["laser", "Laser", 100.0], ["", "Reticle", 88.0]]:
		var group := UI.vbox(8)
		group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		group.size_flags_stretch_ratio = 3.0 if g[0] == "mag" else (2.0 if g[0] == "laser" else 4.0)
		_parts_row.add_child(group)
		group.add_child(UI.header(g[1]))
		var row := UI.hbox(int(GAP))
		group.add_child(row)
		if g[0] == "":
			_reticle_box = group
			for r: Array in UI.RETICLES:
				var b := ReticleCard.new(r[0], r[1])
				b.custom_minimum_size = Vector2(g[2], 108)
				b.focus_entered.connect(_look_through.bind(r[0]))
				b.focus_exited.connect(_look_away)
				b.pressed.connect(_pick_reticle.bind(b))
				row.add_child(b)
				_reticles.append(b)
			continue
		for id: String in [""] + UIData.attachments().keys().filter(func(a: String) -> bool: return UIData.attachments()[a]["slot"] == g[0]):
			var p := PartCard.new(id, g[0])
			p.custom_minimum_size = Vector2(g[2], 108)
			p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			p.focus_entered.connect(_try.bind(p))
			p.pressed.connect(fit_part.bind(p))
			row.add_child(p)
			parts.append(p)

func _build_skins(right: Control) -> void:
	_skin_grid.columns = 4
	_skin_grid.add_theme_constant_override("h_separation", 10)
	_skin_grid.add_theme_constant_override("v_separation", 10)
	right.add_child(_skin_grid)
	for id: String in UIData.skins():
		var c := SkinCard.new(id)
		c.focus_entered.connect(func() -> void:
			_trying = c
			_dress(id))
		c.focus_exited.connect(func() -> void: _dress(UIData.skin(_shown)))
		c.pressed.connect(wear.bind(c))
		_skin_grid.add_child(c)
		skins.append(c)

func _show_skins(on: bool) -> void:
	_parts_tab.chosen = not on
	_skins_tab.chosen = on
	_skin_line.visible = on
	_skin_grid.visible = on
	_parts_row.visible = not on and _slot != "melee"
	numbers.get_parent().visible = not on
	_notes.visible = not on
	_title.visible = not on
	_trying = null
	if _shown != "":
		_count()

func open() -> void:
	var first: String = UIData.class_now()["primary"]
	_shown = ""
	_trying = null
	refresh()
	_show(first)
	var i := 0
	for t: Control in classes:
		Motion.enter(t, 0.02 + 0.02 * i, Vector2(0, -14))
		i += 1
	i = 0
	for t: Control in cards.values() + perks:
		Motion.enter(t, 0.03 + 0.014 * i, Vector2(-22, 0))
		i += 1
	_show_skins(false)
	(cards[first] as KitCard).grab_focus.call_deferred()

func _unhandled_key_input(event: InputEvent) -> void:
	var n: int = (event as InputEventKey).physical_keycode - KEY_1
	if is_visible_in_tree() and event.pressed and not event.echo and n >= 0 and n < classes.size():
		classes[n].hit()
		use_class(n)
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventJoypadButton and event.pressed):
		return
	var jb: int = (event as InputEventJoypadButton).button_index
	if jb == JOY_BUTTON_Y:
		_show_skins(not _skin_grid.visible)
		get_viewport().set_input_as_handled()
	elif jb == JOY_BUTTON_X:
		var n: Node = self
		while n != null and not (n is MainMenu):
			n = n.get_parent()
		if n is MainMenu:
			(n as MainMenu).open_view("operators")
			get_viewport().set_input_as_handled()

# ---------- trying on ----------

## Sliding over a card on the way to somewhere else does not change the weapon: the mouse has to slow down on it.
func _process(delta: float) -> void:
	if _want != _shown and _want != "" and Input.get_last_mouse_velocity().length() < 700.0:
		_show(_want)
	if is_visible_in_tree() and stage != null:
		var pads := Input.get_connected_joypads()
		if not pads.is_empty():
			var stick := Vector2(Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_X), Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_Y))
			if stick.length() > GameConfig.controller_deadzone:
				stage.turn(stick * 420.0 * delta)

## A part or a perk in focus, or neither: they belong to the class, so what it carries comes back on the stage.
func _try(what: Tile) -> void:
	_trying = what
	_want = UIData.class_now()[_slot]
	if _want == _shown:
		_count()

func _show(id: String) -> void:
	_want = id
	if id == _shown:
		return
	_shown = id
	_slot = UIData.slot_of(id)
	_title.show_weapon(id)
	_notes.show_weapon(id)
	_look_away()
	_dress(UIData.skin(id))
	refresh()

## The skin on the stage. A pack skin goes over the carbon model.
func _dress(skin: String) -> void:
	var there := _shown != "butterfly" or ResourceLoader.exists("res://assets/models/weapons/butterfly_carbon.glb")
	stage.show_weapon(_shown if there else "knife", skin if skin in WeaponDB.FINISHES else "carbon")
	if UIData.script_of("skins") != null and stage._model != null:
		UIData.script_of("skins").call("apply_skin", stage._model, skin)
	_skin_line.show_skin(_shown, skin)

## Everything as the class and the profile have it.
func refresh() -> void:
	var c := UIData.class_now()
	for t in classes:
		t.chosen = t.index == UIData.active_class()
	for id: String in cards:
		(cards[id] as KitCard).chosen = id == c[UIData.slot_of(id)]
		(cards[id] as KitCard).locked = not UIData.weapon_open(id)
		(cards[id] as KitCard).dress()
	for r in perks:
		r.chosen = r.id == c.get(r.key, "")
	if _shown == "":
		return
	var gun := _slot != "melee"
	_notes.tag = [] if UIData.weapon_open(_shown) else ["LOCKED", UI.ACCENT, "" if not gun else "LVL %d" % UIData.weapon_unlock_level(_shown), UI.TEXT]
	_parts_row.visible = gun and _parts_tab.chosen
	_parts_tab.text = "PARTS" if gun else "STATS"
	_reticle_box.visible = gun and _scoped(_shown)
	var on := _parts()
	for p in parts:
		p.weapon = _shown
		p.locked = not UIData.attachment_open(_shown, p.id)
		p.chosen = str(on.get(p.slot, "")) == p.id
	for r in _reticles:
		r.chosen = r.kind == UIPrefs.reticle(_shown)
	for s in skins:
		s.weapon = _shown
		s.locked = not UIData.skin_open(_shown, s.id)
		s.chosen = UIData.skin(_shown) == s.id
	_count()

## What the weapon on the stage has on it: the slot's parts, those its kills have opened.
func _parts() -> Dictionary:
	var out: Dictionary = UIData.parts(UIData.class_now(), _slot).duplicate()
	for k: String in out:
		if not UIData.attachment_open(_shown, str(out[k])):
			out[k] = ""
	return out

## The numbers, with whatever is being tried on.
func _count() -> void:
	var on := _parts() if _slot != "melee" else {}
	var known := UIData.class_perks(UIData.class_now())
	if _trying is PartCard and _slot != "melee":
		on[_trying.slot] = _trying.id
	elif _trying is PerkRow:
		known[0 if _trying.key == "perk1" else 1] = _trying.id
	numbers.show_weapon(_shown, UIData.stats(_shown, on, known))
	if WeaponDB.WEAPONS.has(_shown):
		_notes._spec = UIData.spec(_shown, on, known)

static func _scoped(id: String) -> bool:
	return not id in UI.THROWABLES and str(WeaponDB.get_spec(id).get("scope", "")) in ["light", "heavy"]

## The numbers of anything in the kit: [label, value, share of the best, is the best].
static func _rows(id: String) -> Array:
	if not id in UI.THROWABLES:
		return UI.rifle_stats(id)
	var out := [["Price", UI.money(int(WeaponDB.ECONOMY[id + "_cost"])), WeaponDB.ECONOMY[id + "_cost"] / 300.0, false], ["Carry", str(WeaponDB.GRENADE_CAPS[id]), 1.0, false]]
	if id == "smoke":
		out.append(["Lasts", "%ds" % int(WeaponDB.SMOKE_TIME_SEC), 1.0, false])
	elif id == "molly":
		out.append(["Lasts", "%ds" % int(WeaponDB.MOLLY["burn_time"]), float(WeaponDB.MOLLY["burn_time"]) / WeaponDB.SMOKE_TIME_SEC, false])
	return out

# ---------- putting on ----------

func use_class(i: int) -> void:
	if i == UIData.active_class():
		return
	UIData.set_active_class(i)
	_trying = null
	refresh()
	_show(UIData.class_now()[_slot])

## The weapon goes in the class; a part that its own kills have not opened yet comes off.
func carry(id: String) -> void:
	_show(id)
	if not UIData.weapon_open(id):
		return
	var on := _parts()
	UIData.class_now()[_slot] = id
	if _slot != "melee":
		UIData.parts(UIData.class_now(), _slot).assign(on)
	_changed()

func fit_part(p: PartCard) -> void:
	_show(UIData.class_now()[_slot])
	if _slot == "melee" or not UIData.attachment_open(_shown, p.id):
		return
	UIData.parts(UIData.class_now(), _slot)[p.slot] = p.id
	_changed()

func learn(r: PerkRow) -> void:
	UIData.class_now()[r.key] = r.id
	_changed()

func _changed() -> void:
	UIData.tell_class()
	refresh()
	classes[UIData.active_class()].queue_redraw()

func wear(c: SkinCard) -> void:
	if c.locked:
		return
	UIData.wear(_shown, c.id)
	refresh()
	_dress(c.id)
	if c.id in WeaponDB.FINISHES:
		finish_changed.emit(c.id)

func _pick_reticle(b: ReticleCard) -> void:
	UIPrefs.set_reticle(_shown, b.kind)
	for r in _reticles:
		r.chosen = r == b

func _look_through(kind: String) -> void:
	_scope.reticle = kind
	if not _scope.visible:
		Motion.enter(_scope, 0.0, Vector2.ZERO)
	for c: Control in [stage, _notes, _title]:
		Motion.to(c, "modulate:a", 0.10, 0.12)

func _look_away() -> void:
	Motion.leave(_scope)
	for c: Control in [stage, _notes, _title]:
		Motion.to(c, "modulate:a", 1.0, 0.16)

func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag = event.pressed
	elif event is InputEventMouseMotion and _drag:
		stage.turn(event.relative)

# ---------- the pieces ----------

## Kills towards a weapon's finishes: a line that fills, with a notch where each finish opens.
static func draw_mastery(ci: CanvasItem, r: Rect2, weapon_id: String, ink: Color = UI.TEXT) -> void:
	var steps := UI.mastery_steps(weapon_id)
	var top := float(steps[-1][1])
	ci.draw_rect(r, Color(1, 1, 1, 0.12))
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(UI.mastery_kills(weapon_id) / top, 0.0, 1.0), r.size.y)), ink)
	for st: Array in steps.slice(0, -1):
		ci.draw_rect(Rect2(r.position.x + r.size.x * float(st[1]) / top - 1.0, r.position.y - 3, 2, r.size.y + 3), Color(UI.INK, 0.9))

## Draws a picture inside a box, whole and centred.
static func draw_fit(ci: CanvasItem, pic: Texture2D, box: Rect2, col: Color = Color.WHITE) -> void:
	if pic == null:
		return
	var ps := pic.get_size()
	var k := minf(box.size.x / ps.x, box.size.y / ps.y)
	ci.draw_texture_rect(pic, Rect2(box.get_center() - ps * k * 0.5, ps * k), false, col)

static func draw_lock(card: Control, label: String) -> void:
	var w := UI.text_w("cond", label, 14) + 32
	var x := card.size.x - w - 5
	card.draw_rect(Rect2(x, 4, w, 23), Color(UI.INK, 0.92))
	Icons.draw(card, "lock", Vector2(x + 6, 15), 12, UI.ACCENT)
	UI.draw_text(card, "cond", Vector2(x + 24, 21), label, 14, UI.TEXT)

## One of the five: its number, its name and its gun.
class ClassTile extends Tile:
	var index := 0
	func _init(i: int) -> void:
		super()
		index = i
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _draw() -> void:
		var c: Dictionary = UIData.classes()[index]
		var on := chosen or has_focus()
		var w := size.x
		var h := size.y
		PageLoadout.draw_fit(self, UIData.pic(c["primary"], UIData.skin(c["primary"])), Rect2(w - 112, 10, 84, h - 20), Color(1, 1, 1, 0.95 if chosen else (0.7 if on else 0.4)))
		var raw_name := str(c["name"]).strip_edges()
		var label := "LOADOUT %d" % (index + 1) if (raw_name == "" or raw_name.to_lower() == "loadout %d" % (index + 1)) else raw_name.to_upper()
		if label == "LOADOUT %d" % (index + 1):
			UI.draw_num(self, "digit", Vector2(16, h * 0.5 + 15), str(index + 1), 40, UI.ACCENT if chosen else Color(UI.TEXT, 0.32), HORIZONTAL_ALIGNMENT_CENTER, 22)
			UIData.draw_fit(self, "head", Vector2(52, h * 0.5 + 9), "LOADOUT", 24, UI.TEXT if on else Color(UI.TEXT, 0.72), w - 52 - 118)
		else:
			UI.draw_num(self, "digit", Vector2(16, h * 0.5 + 15), str(index + 1), 40, UI.ACCENT if chosen else Color(UI.TEXT, 0.32), HORIZONTAL_ALIGNMENT_CENTER, 22)
			UIData.draw_fit(self, "head", Vector2(52, h * 0.5 + 9), label, 26, UI.TEXT if on else Color(UI.TEXT, 0.72), w - 52 - 118)
		if chosen:
			draw_rect(Rect2(0, 0, 4, h), UI.ACCENT)

## A weapon of the kit: three marks at the top for the parts its kills have opened.
class KitCard extends Tile:
	var id := ""
	var _pic := SkinPic.new()
	func _init(p_id: String) -> void:
		super()
		id = p_id
		_pic.weapon = p_id
		_pic.show_behind_parent = true
		add_child(_pic)
		UI.full(_pic)
		_pic.offset_left = 12
		_pic.offset_right = -12
		_pic.offset_top = 8
		_pic.offset_bottom = -28
	func dress() -> void:
		_pic.skin = UIData.skin(id)
	func _draw() -> void:
		var on := chosen or has_focus()
		var w := size.x
		var h := size.y
		_pic.lit = 0.42 if locked else (1.25 if has_focus() else (1.05 if chosen else 0.78))
		UIData.draw_fit(self, "head", Vector2(12, h - 10), UIData.gun_name(id), 18, UI.TEXT if on else Color(UI.TEXT, 0.72), w - 20)
		if locked and id == "butterfly":
			UIData.draw_fit(self, "cond", Vector2(102, h - 10), UIData.butterfly_goal(), 14, UI.TEXT, w - 114, HORIZONTAL_ALIGNMENT_RIGHT)
			Icons.draw(self, "lock", Vector2(w - 26, 17), 14, UI.ACCENT)
		elif locked:
			PageLoadout.draw_lock(self, "LVL %d" % UIData.weapon_unlock_level(id))
		elif w < 200.0:
			for i in UIData.weapon_level(id):
				Icons.put(self, "slant", Rect2(w - 16 - i * 7.0, 7, 6, 11), UI.ACCENT)
		if chosen:
			draw_rect(Rect2(0, 0, 4, h), UI.ACCENT)

## A magazine, a laser, or none.
class PartCard extends Tile:
	var id := "" # "" = none
	var slot := ""
	var weapon := ""
	func _init(p_id: String, p_slot: String) -> void:
		super()
		id = p_id
		slot = p_slot
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _draw() -> void:
		var on := chosen or has_focus()
		var w := size.x
		var h := size.y
		var lit := 0.4 if locked else (1.2 if has_focus() else (1.05 if chosen else 0.75))
		Glyphs.draw_part(self, id if id != "" else "none", Rect2(18, 22 if locked else 7, w - 36, h - (50 if locked else 37)), lit)
		UIData.draw_fit(self, "head", Vector2(4, h - 11), UIData.part_name(id), 18, UI.TEXT if on else Color(UI.TEXT, 0.68 if locked else 0.8), w - 8, HORIZONTAL_ALIGNMENT_CENTER)
		if not locked:
			if chosen:
				draw_chosen(18)
			return
		var need := int(UIData.attachments()[id]["unlock_kills"])
		var got := UIData.kills(weapon) if weapon != "" else 0
		Icons.draw(self, "lock", Vector2(w - 24, 17), 14, Color(UI.TEXT, 0.85))
		UI.draw_text(self, "num", Vector2(9, 22), "%d/%d" % [got, need], 14, UI.TEXT)
		draw_rect(Rect2(1, h - 4, w - 14, 3), Color(1, 1, 1, 0.12))
		draw_rect(Rect2(1, h - 4, (w - 14) * clampf(got / float(need), 0.0, 1.0), 3), Color(UI.TEXT, 0.7))

## A perk and what it does, on one line.
class PerkRow extends Tile:
	var id := ""
	var key := "" # where a class keeps it: perk1, perk2
	func _init(p_id: String, p_key: String) -> void:
		super()
		id = p_id
		key = p_key
		custom_minimum_size = Vector2(PageLoadout.LEFT, 32)
	func _draw() -> void:
		var on := chosen or has_focus()
		var y := size.y * 0.5
		var p: Dictionary = UIData.perks()[id]
		Glyphs.draw(self, id if Glyphs.DEFS.has(id) else "star", Vector2(27, y), 19, UI.ACCENT if chosen else Color(UI.TEXT, 0.9 if on else 0.55))
		UI.draw_text(self, "head", Vector2(48, y + 7), str(p["name"]).to_upper(), 20, UI.TEXT if on else Color(UI.TEXT, 0.72))
		UIData.draw_fit(self, "body", Vector2(158, y + 5), str(p["desc"]), 14, UI.TEXT if on else UI.MUTED, size.x - 158 - 38)
		if chosen:
			draw_rect(Rect2(0, 0, 4, size.y), UI.ACCENT)
			Icons.draw(self, "check", Vector2(size.x - 30, y), 14, UI.ACCENT)

## Goals come from the weapon's own catalog entry. Pack drops are a second way to open one.
static func draw_goal(ci: CanvasItem, r: Rect2, goal: Dictionary, ink: Color) -> void:
	if goal["need"] <= 0:
		return
	var share := clampf(float(goal["have"]) / goal["need"], 0.0, 1.0)
	ci.draw_rect(r, Color(UI.TEXT, 0.18))
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x * share, r.size.y)), ink)

class SkinCard extends Tile:
	var id := ""
	var weapon := "":
		set(v):
			weapon = v
			_pic.weapon = v
			goal = UIData.skin_objective(v, id)
			objective = UIData.skin_objective_text(v, id)
			queue_redraw()
	var goal: Dictionary = {}
	var objective := ""
	var _pic := SkinPic.new()
	func _init(p_id: String) -> void:
		super()
		id = p_id
		custom_minimum_size.y = 112
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pic.skin = p_id
		add_child(_pic)
		_pic.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_pic.offset_left = -116
		_pic.offset_right = -12
		_pic.offset_top = 8
		_pic.offset_bottom = 50
	func _draw() -> void:
		if weapon == "":
			return
		var ink := UIData.rarity_color(UIData.rarity_of(id))
		var w := size.x
		var h := size.y
		_pic.lit = 1.2 if has_focus() else 0.92
		draw_rect(Rect2(0, 10, 4, 33), ink)
		UIData.draw_fit(self, "head", Vector2(14, 35), UIData.skin_name(id), 23, UI.TEXT, w - 132)
		UIData.draw_fit(self, "cond", Vector2(14, 68), objective if objective != "" else "STANDARD ISSUE", 15, UI.TEXT, w - 28)
		PageLoadout.draw_goal(self, Rect2(14, 78, w - 28, 4), goal, ink)
		if locked:
			if UIData.skins()[id]["source"] == "pack":
				UI.draw_text(self, "cond", Vector2(14, h - 9), "OR PACK", 13, UI.MUTED)
			Icons.draw(self, "lock", Vector2(w - 32, h - 16), 13, UI.MUTED)
		else:
			UI.draw_text(self, "cond", Vector2(14, h - 9), "EQUIPPED" if chosen else "UNLOCKED", 13, UI.ACCENT if chosen else UI.MUTED)
			if chosen:
				Icons.draw(self, "check", Vector2(w - 32, h - 16), 14, UI.ACCENT)

class SkinLine extends Control:
	var _weapon := ""
	var _skin := ""
	var objective := ""
	var goal: Dictionary = {}
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func show_skin(weapon: String, skin: String) -> void:
		_weapon = weapon
		_skin = skin
		goal = UIData.skin_objective(weapon, skin)
		objective = UIData.skin_objective_text(weapon, skin)
		if UIData.skins()[skin]["source"] == "pack" and not UIData.skin_open(weapon, skin):
			objective += "   OR PACK"
		queue_redraw()
	func _draw() -> void:
		if _skin == "":
			return
		var rarity := UIData.rarity_of(_skin)
		var ink := UIData.rarity_color(rarity)
		var title := "%s   /   %s" % [UIData.gun_name(_weapon), UIData.skin_name(_skin)]
		UIData.draw_fit(self, "head", Vector2(20, 28), title, 23, UI.TEXT, 230)
		UI.draw_text(self, "cond", Vector2(266, 26), rarity.to_upper(), 15, ink)
		if objective != "":
			UI.draw_text(self, "cond", Vector2(0, 19), objective, 16, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, size.x)
			PageLoadout.draw_goal(self, Rect2(size.x - 320, 29, 320, 4), goal, ink)

## The weapon's level and its numbers. White is the weapon as it is; what the parts and the perks give is green and what
## they take is red, and a notch stands where the bare one ends.
class Numbers extends Control:
	var weapon := ""
	var rows: Array = []
	var _was: Dictionary = {}
	var _t := 1.0:
		set(v):
			_t = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func show_weapon(id: String, p_rows: Array) -> void:
		if id == weapon and p_rows == rows:
			return
		_was.clear()
		for r: Dictionary in rows:
			_was[r["label"]] = r["share"]
		weapon = id
		rows = p_rows
		_t = 0.0
		Motion.tween(self, "bars").tween_property(self, "_t", 1.0, 0.1 if Motion.still() else 0.3).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	func _draw() -> void:
		if weapon == "":
			return
		var top := _level() if UIData.slot_of(weapon) != "melee" else _butterfly()
		draw_rect(Rect2(-14, top, size.x + 28, UI.hair), UI.LINE)
		var step := minf((size.y - top - 6.0) / rows.size(), 34.0)
		var y := top + 6.0 + (size.y - top - 6.0 - step * rows.size()) * 0.5 + step * 0.5
		var bx := 66.0
		var bw := size.x - bx - 106.0
		for r: Dictionary in rows:
			var now: float = clampf(r["share"], 0.0, 1.0)
			var bare: float = clampf(r["bare"], 0.0, 1.0)
			var at := lerpf(clampf(_was.get(r["label"], 0.0), 0.0, 1.0), now, _t)
			var ink := UI.TEXT if r["better"] == 0 else (UIData.GOOD if r["better"] > 0 else UI.DANGER)
			UI.draw_text(self, "cond", Vector2(0, y + 5), str(r["label"]).to_upper(), 15, UI.MUTED)
			draw_rect(Rect2(bx, y - 3, bw, 6), Color(1, 1, 1, 0.10))
			draw_rect(Rect2(bx, y - 3, bw * minf(at, bare), 6), UI.TEXT)
			if at > bare:
				draw_rect(Rect2(bx + bw * bare, y - 3, bw * (at - bare), 6), UIData.GOOD)
			elif at < bare:
				draw_rect(Rect2(bx + bw * at, y - 3, bw * (bare - at), 6), Color(UI.DANGER, 0.85))
			if r["better"] != 0:
				draw_rect(Rect2(bx + bw * bare - 1, y - 7, 2, 14), Color(UI.TEXT, 0.6))
			UI.draw_num(self, "num", Vector2(size.x - 100, y + 7), r["value"], 20, ink, HORIZONTAL_ALIGNMENT_RIGHT, 48)
			UI.draw_num(self, "num", Vector2(size.x - 50, y + 6), r["gain"], 15, ink, HORIZONTAL_ALIGNMENT_RIGHT, 50)
			y += step
	func _head(title: String, value: String, ink: Color = UI.TEXT) -> void:
		UI.draw_text(self, "head", Vector2(0, 20), title, 24, ink)
		UI.draw_text(self, "num", Vector2(0, 20), value, 20, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, size.x)
	## The kills, and a notch for each part they open.
	func _level() -> float:
		var got := UIData.kills(weapon)
		_head("LEVEL %d" % UIData.weapon_level(weapon), "%d KILLS" % got)
		UIData.draw_notches(self, Rect2(0, 34, size.x, 8), weapon, 1.0)
		return 92.0
	## A blade has no level: the way to the one that folds.
	func _butterfly() -> float:
		if UIData.butterfly_open():
			_head("%d KILLS" % UIData.kills(weapon), "")
			return 34.0
		_head("BUTTERFLY", "")
		var y := 44.0
		for r: Array in [["CAREER LEVEL", int(UIData.level()["level"]), UIData.butterfly_level()], ["FLYING KILLS", UIData.flying_kills(), UIData.butterfly_kills()]]:
			UI.draw_text(self, "cond", Vector2(0, y), r[0], 14, UI.MUTED)
			UI.draw_text(self, "num", Vector2(0, y), "%d / %d" % [r[1], r[2]], 16, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, size.x)
			draw_rect(Rect2(0, y + 6, size.x, 5), Color(1, 1, 1, 0.12))
			draw_rect(Rect2(0, y + 6, size.x * clampf(r[1] / float(r[2]), 0.0, 1.0), 5), UI.TEXT)
			y += 32.0
		return y - 4.0

class FinishCard extends Tile:
	var finish := ""
	var weapon := "":
		set(v):
			weapon = v
			if v == "" or v in UI.THROWABLES:
				return
			chosen = UI.finish(v) == finish
			locked = UI.finish_need(v, finish) > 0
	func _init(p_finish: String) -> void:
		super()
		finish = p_finish
		custom_minimum_size.y = 102
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _draw() -> void:
		if weapon == "" or weapon in UI.THROWABLES:
			return
		var lit := 0.42 if locked else (1.25 if has_focus() else (1.05 if chosen else 0.8))
		PageLoadout.draw_fit(self, UI.weapon_pic(weapon, finish), Rect2(12, 8, size.x - 24, size.y - 44), Color(lit, lit, lit))
		UI.draw_text(self, "head", Vector2(14, size.y - 13), finish.to_upper(), 20, Color(UI.TEXT, 0.55 if locked else 1.0))
		if locked:
			var need := UI.finish_need(weapon, finish)
			var got := UI.mastery_kills(weapon)
			Icons.draw(self, "lock", Vector2(size.x - 28, 19), 15, Color(UI.TEXT, 0.8))
			UI.draw_text(self, "num", Vector2(0, size.y - 14), "%d / %d" % [int(got), need], 14, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 14)
			draw_rect(Rect2(1, size.y - 4, size.x - 14, 3), Color(1, 1, 1, 0.12))
			draw_rect(Rect2(1, size.y - 4, (size.x - 14) * clampf(got / need, 0.0, 1.0), 3), Color(UI.TEXT, 0.7))
		elif chosen:
			draw_chosen(22)

class ReticleCard extends Tile:
	var kind := ""
	var title := ""
	func _init(p_kind: String, p_title: String) -> void:
		super()
		kind = p_kind
		title = p_title.to_upper().get_slice(" ", p_title.get_slice_count(" ") - 1) # FINE CROSS, GERMAN POST: the last word says it
		custom_minimum_size.y = 102
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
	func _draw() -> void:
		var r := minf((size.y - 38.0) * 0.5, (size.x - 12.0) * 0.43)
		PageLoadout.draw_glass(self, Vector2(size.x * 0.5, r + 10.0), r, kind, 1.0 if (chosen or has_focus()) else 0.7)
		UIData.draw_fit(self, "cond", Vector2(2, size.y - 10), title, 14, UI.TEXT if (chosen or has_focus()) else UI.MUTED, size.x - 4, HORIZONTAL_ALIGNMENT_CENTER)
		if chosen:
			draw_chosen(18)

## The town through a round glass with one of the four scope pictures on it.
static func draw_glass(ci: CanvasItem, c: Vector2, r: float, kind: String, lit: float = 1.0) -> void:
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 72:
		var d := Vector2.from_angle(TAU * i / 72.0)
		pts.append(c + d * r)
		uvs.append(Vector2(0.5, 0.52) + d * Vector2(0.11, 0.19))
	ci.draw_colored_polygon(pts, Color(0.86, 0.9, 0.93) * lit, uvs, UI.icon("res://assets/ui/maps/ribeira.jpg"))
	draw_reticle(ci, c, r, kind)
	ci.draw_arc(c, r * 1.06, 0, TAU, 96, Color(0.02, 0.02, 0.018), r * 0.12, true)
	ci.draw_arc(c, r * 1.12, 0, TAU, 96, Color(UI.TEXT, 0.35), 1.0, true)

static func draw_reticle(ci: CanvasItem, c: Vector2, r: float, kind: String) -> void:
	var ink := Color(0.03, 0.03, 0.03)
	var fine := maxf(1.0, r * 0.006)
	var heavy := maxf(2.0, r * 0.03)
	match kind:
		"mildot":
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
				ci.draw_line(c + d * r, c + d * r * 0.36, ink, heavy)
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN, Vector2.UP]:
				ci.draw_line(c, c + d * r * (1.0 if d == Vector2.UP else 0.36), ink, fine)
				for i in range(1, 5):
					ci.draw_circle(c + d * r * 0.075 * i, maxf(0.9, r * 0.009), ink)
		"cross":
			ci.draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), ink, fine)
			ci.draw_line(c + Vector2(0, -r), c + Vector2(0, r), ink, fine)
			for i in range(1, 6):
				var w := r * (0.07 - i * 0.008)
				ci.draw_line(c + Vector2(-w, r * 0.09 * i), c + Vector2(w, r * 0.09 * i), ink, fine)
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT]:
				for i in range(1, 5):
					ci.draw_line(c + d * r * 0.1 * i + Vector2(0, -r * 0.015), c + d * r * 0.1 * i + Vector2(0, r * 0.015), ink, fine)
		"chevron":
			var a := r * 0.06
			ci.draw_polyline(PackedVector2Array([c + Vector2(-a, a * 1.3), c, c + Vector2(a, a * 1.3)]), ink, fine * 2.0)
			for i in range(1, 4):
				var w := r * (0.07 - i * 0.012)
				ci.draw_line(c + Vector2(-w, r * 0.13 * i + a), c + Vector2(w, r * 0.13 * i + a), ink, fine * 1.5)
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT]:
				ci.draw_line(c + d * r, c + d * r * 0.55, ink, heavy)
				ci.draw_line(c + d * r * 0.55, c + d * r * 0.16, ink, fine)
		"post":
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT]:
				ci.draw_line(c + d * r, c + d * r * 0.22, ink, heavy * 1.3)
			var hw := heavy * 0.65
			ci.draw_colored_polygon(PackedVector2Array([c, c + Vector2(hw, hw * 1.6), c + Vector2(hw, r), c + Vector2(-hw, r), c + Vector2(-hw, hw * 1.6)]), ink)

## The scope picture at full size, with the bearing marks of the glass round it.
class ScopeView extends Control:
	var reticle := "mildot":
		set(v):
			reticle = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size * 0.5
		var r := size.y * 0.43
		PageLoadout.draw_glass(self, c, r, reticle)
		for i in 72:
			var d := Vector2.from_angle(TAU * i / 72.0)
			var major := i % 9 == 0
			draw_line(c + d * r * 1.14, c + d * r * (1.19 if major else 1.16), Color(UI.ACCENT if major else UI.TEXT, 0.9 if major else 0.35), 1.0, true)

## The weapon's name, as large as the room allows, and one line under it. The weapon floats in front of it.
class Title extends Control:
	var _name := ""
	var _t := 1.0:
		set(v):
			_t = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		material = UI.surface("type")
	func show_weapon(id: String) -> void:
		show_text(UI.weapon_name(id))
	func show_text(words: String) -> void:
		_name = words
		if Motion.still():
			_t = 1.0
			queue_redraw()
			return
		_t = 0.0
		var tw := Motion.tween(self, "name").set_parallel()
		tw.tween_property(self, "_t", 1.0, 0.15)
		tw.tween_method(func(v: float) -> void: set_instance_shader_parameter(&"glitch", v), 1.0, 0.0, 0.28)
	func _draw() -> void:
		var s := 208
		s = mini(s, int(s * size.x / maxf(UI.text_w("stencil", _name, s), 1.0)))
		UI.draw_text(self, "stencil", Vector2(-4, 158), Motion.scramble(_name, _t), s, Color(UI.TEXT, 0.93))

## Lines from the weapon's parts to what they are, its length, and which way it is turned.
class Notes extends Control:
	var stage: Stage3D
	var tag: Array = [] # [words, colour, small words, colour] in the corner instead of the price and the kills
	var price_only := false
	var _spec: Dictionary = {}
	var _id := ""
	var _t := 1.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _ready() -> void:
		UI.only_when_shown(self)
	func show_weapon(id: String) -> void:
		_id = id
		_spec = WeaponDB.WEAPONS.get(id, {})
		_t = 1.0
		if not Motion.still():
			_t = 0.0
			Motion.tween(self, "t").tween_property(self, "_t", 1.0, 0.2).set_delay(0.06)
	func _process(_delta: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var at := stage.anchors()
		var ink := Color(UI.TEXT, 0.55)
		if at.has("front") and at.has("back"):
			var y := size.y - 10.0
			var a := minf(at["front"].x, at["back"].x)
			var b := lerpf(a, maxf(at["front"].x, at["back"].x), _t)
			var mid := (a + b) * 0.5
			draw_rect(Rect2(a, y, maxf(mid - a - 40.0, 0.0), UI.hair), ink)
			draw_rect(Rect2(mid + 40.0, y, maxf(b - mid - 40.0, 0.0), UI.hair), ink)
			for x: float in [a, b]:
				draw_rect(Rect2(x, y - 5, UI.hair, 11), ink)
			UI.draw_text(self, "data", Vector2(mid - 40, y + 4), "%d MM" % int(stage.length_mm * _t), 11, Color(UI.TEXT, 0.75), HORIZONTAL_ALIGNMENT_CENTER, 80)
		if not price_only: # (there the length reaches to the edge)
			UI.draw_text(self, "data", Vector2(0, size.y - 4), "%05.1f  %+05.1f" % [stage.bearing(), stage.pitch()], 11, Color(UI.TEXT, 0.35), HORIZONTAL_ALIGNMENT_RIGHT, size.x)
		var w := size.x
		var cost := UI.price(_id)
		var say := tag
		if tag.is_empty():
			say = [UI.money(cost) if cost > 0 else "FREE", UI.ACCENT, "%d KILLS" % int(UI.mastery_kills(_id)) if not _spec.is_empty() and not price_only else "", UI.MUTED]
		UI.draw_text(self, "num", Vector2(0, 34), say[0], 40, say[1], HORIZONTAL_ALIGNMENT_RIGHT, w)
		UI.draw_text(self, "cond", Vector2(0, 56), say[2], 15, say[3], HORIZONTAL_ALIGNMENT_RIGHT, w)
		if _spec.is_empty():
			return
		if at.has("scope") and str(_spec.get("scope", "")) != "":
			_note(at["scope"], Vector2(w * 0.88, 104), "ZOOM", "%.1fX" % (75.0 / float(_spec["ads_fov"])))
		if at.has("muzzle") and float(_spec["muzzle_speed"]) > 0.0:
			_note(at["muzzle"], Vector2(w * 0.88, 318), "MUZZLE", "%d M/S" % int(_spec["muzzle_speed"]))
		if at.has("mag") and int(_spec["reserve_max"]) > 0:
			_note(at["mag"], Vector2(w * 0.52, 334), "MAG", "%d + %d" % [int(_spec["mag_size"]), int(_spec["reserve_max"])])
		if at.has("bolt"):
			_note(at["bolt"], Vector2(w * 0.20, 334), "BOLT", "%.2f S" % float(_spec["cycle_time"]))
	func _note(from: Vector2, to: Vector2, cap: String, value: String) -> void:
		var up := to.y < from.y
		var wide := 96.0
		var foot := to + Vector2(0, 8) # the line under the words
		var bend := Vector2(clampf(from.x, foot.x, foot.x + wide), foot.y)
		if from.x > foot.x + wide * 0.5:
			bend.x = foot.x + wide
		else:
			bend.x = foot.x
		var ink := Color(UI.TEXT, 0.6 * _t)
		draw_circle(from, 3.0, Color(UI.ACCENT, _t))
		draw_arc(from, 7.0, 0, TAU, 20, Color(UI.ACCENT, 0.7 * _t), 1.0, true)
		draw_line(from + (bend - from).normalized() * 8.0, from.lerp(bend, _t), ink, 1.0, true)
		draw_rect(Rect2(foot.x, foot.y, wide * _t, UI.hair), ink)
		var y := foot.y - 8.0 if up else foot.y + 22.0
		UI.draw_text(self, "num", Vector2(foot.x, y), Motion.scramble(value, _t), 23, Color(UI.TEXT, _t))
		UI.draw_text(self, "cond", Vector2(foot.x, y - 20.0 if up else y + 16.0), cap, 12, Color(UI.MUTED, _t))

## The numbers as bars. A new weapon's bars run from the old one's: what it gains in amber, what it gives up in red,
## and a notch stays where the old one stood.
class Stats extends Control:
	var _rows: Array = []
	var _was: Dictionary = {}
	var _t := 1.0:
		set(v):
			_t = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	## `against` = the rows to measure them by; the ones shown before if there are none.
	func show_rows(rows: Array, against: Array = _rows) -> void:
		_was.clear()
		for r: Array in against:
			_was[r[0]] = clampf(r[2], 0.0, 1.0)
		_rows = rows
		_t = 0.0
		Motion.tween(self, "bars").tween_property(self, "_t", 1.0, 0.1 if Motion.still() else 0.4).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	func _draw() -> void:
		var step := minf(size.y / maxf(_rows.size(), 1), 36.0)
		var bx := 92.0
		var bw := size.x - bx - 74.0
		var y := (size.y - step * _rows.size()) * 0.5 + step * 0.5
		for r: Array in _rows:
			var now := clampf(r[2], 0.0, 1.0)
			var was: float = _was.get(r[0], 0.0)
			var at := lerpf(was, now, _t)
			UI.draw_text(self, "cond", Vector2(0, y + 6), str(r[0]).to_upper(), 15, UI.MUTED)
			draw_rect(Rect2(bx, y - 3, bw, 6), Color(1, 1, 1, 0.09))
			draw_rect(Rect2(bx, y - 3, bw * minf(at, was) if was > 0.0 else bw * at, 6), UI.TEXT)
			if was > 0.0 and at > was:
				draw_rect(Rect2(bx + bw * was, y - 3, bw * (at - was), 6), UI.ACCENT)
			elif was > at:
				draw_rect(Rect2(bx + bw * at, y - 3, bw * (was - at), 6), Color(UI.DANGER, 0.75))
			if was > 0.0:
				draw_rect(Rect2(bx + bw * was - 1, y - 7, 2, 14), Color(UI.TEXT, 0.55))
			for i in range(1, 10):
				draw_rect(Rect2(bx + bw * i / 10.0, y - 3, UI.hair, 6), Color(0.03, 0.034, 0.04, 0.85))
			UI.draw_text(self, "num", Vector2(0, y + 7), str(r[1]).to_upper(), 21, UI.ACCENT if r[3] else UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, size.x)
			y += step
