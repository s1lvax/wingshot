class_name PageLoadout
extends Control
## The five loadouts, the same in every mode. The rail at the left is what the one in use carries: two guns, a blade and
## two perks. A press on one of them opens it at the right: a weapon on its stage with its numbers, and under it what else
## fits the slot, its parts and its skins; or the six perks. A part or a skin in focus is tried on, a press puts it on. No
## weapon changes because the mouse passes over another. What is Mythic has a tab of its own: the five skins that are there
## for every weapon, and beside the stage the trails, the kill effects and the banners.

signal finish_changed(finish: String)

const BAR := 52.0       # the five, along the top
const LEFT := 368.0     # the rail
const GAP := 10.0
const NUMBERS := 288.0  # the panel with the weapon's numbers
const ARTS := 336.0     # and the one with the trails, kill effects and banners
const COOL := Color("#7fd4e6") # mobility; combat is amber
const SLOTS := [["primary", "Primary", 124.0], ["secondary", "Secondary", 96.0], ["melee", "Melee", 92.0]] # slot, title, the least height in the rail, which they fill in these shares
const PERKS := [["perk1", "mobility", "Mobility", COOL], ["perk2", "combat", "Combat", UI.ACCENT]] # key in a class, slot of the perk, title, colour
const SHELVES := [["primary", "sniper", "Sniper rifles", 90.0], ["primary", "precision", "Precision", 90.0], # slot, category, title, height of a card
	["secondary", "sidearm", "Sidearms", 132.0], ["melee", "melee", "", 168.0]]

var cards: Dictionary = {} # weapon id -> KitCard
var classes: Array[ClassTile] = []
var slots: Dictionary = {} # primary, secondary, melee, perk1, perk2 -> its card in the rail
var parts: Array[PartCard] = []
var perks: Array[PerkCard] = []
var skins: Array[SkinCard] = []
var mythics: Array[MythicCard] = [] # the skins for every weapon
var arts: Array[ArtCard] = [] # trails, kill effects, banners
var stage: Stage3D
var numbers := Numbers.new()

var _shown := "" # the weapon on the stage
var _slot := "primary" # and the slot it belongs to
var _open := "primary" # the card of the rail that is open: a weapon's slot, or a perk's
var _tab := "guns" # what lies under the stage: guns, parts, skins, mythic
var _trying: Tile # the part, perk or skin in focus
var _title := Title.new()
var _notes := Notes.new()
var _scope := ScopeView.new()
var _reticles: Array[ReticleCard] = []
var _reticle_box: Control
var _guns_tab := Tile.SubTab.new("Weapons")
var _parts_tab := Tile.SubTab.new("Attachments")
var _skins_tab := Tile.SubTab.new("Skins")
var _mythic_tab := Tile.SubTab.new("Mythic")
var _crumbs := Crumbs.new()
var _skin_line := SkinLine.new()
var _perk_head := UI.hbox(12) # in place of the tabs over the perks
var _top := UI.hbox(20) # the stage and the numbers
var _shelves: Dictionary = {} # slot -> its weapons, under the stage
var _parts_row := UI.vbox(14)
var _skin_grid := GridContainer.new()
var _mythic_row := UI.hbox(int(GAP))
var _all := AllTile.new()
var _worn := UI.vbox(14) # the trails, kill effects and banners, where the numbers are otherwise
var _show_t := 0.0 # seconds a Reactive Core has been on the stage
var _deck := UI.vbox(26) # the perks, in place of all that
var _drag := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_bar()
	_build_rail()
	var work := UI.vbox(14)
	add_child(work)
	UI.full(work)
	work.offset_left = LEFT + 24
	work.offset_top = BAR + 12
	_build_head(work)
	_build_stage(work)
	_build_guns(work)
	_build_parts(work)
	_build_skins(work)
	_build_mythic(work)
	_build_perks(work)
	_lay()
	UI.only_when_shown(self)

func _build_bar() -> void:
	var bar := UI.hbox(4)
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = BAR
	for i in UIData.classes().size():
		var t := ClassTile.new(i)
		t.focus_entered.connect(_try.bind(null))
		t.pressed.connect(use_class.bind(i))
		bar.add_child(t)
		classes.append(t)

func _build_rail() -> void:
	var rail := UI.vbox(int(GAP))
	add_child(rail)
	rail.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	rail.offset_right = LEFT
	rail.offset_top = BAR + 12
	for s: Array in SLOTS:
		_rail_card(rail, s[0], GunSlot.new(s[0], s[1]), s[2])
	rail.add_child(UI.spacer(4))
	rail.add_child(UI.header("Perks"))
	for s: Array in PERKS:
		_rail_card(rail, s[0], PerkSlot.new(s[0], s[2], s[3]), 80.0)

func _rail_card(rail: Control, slot: String, c: Tile, tall: float) -> void:
	c.custom_minimum_size.y = tall
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.size_flags_stretch_ratio = tall
	c.focus_entered.connect(_try.bind(null))
	c.pressed.connect(open_slot.bind(slot))
	rail.add_child(c)
	slots[slot] = c

func _build_head(work: Control) -> void:
	var head := UI.hbox(8)
	head.custom_minimum_size.y = 42
	work.add_child(head)
	for t: Array in _tabs():
		(t[0] as Button).pressed.connect(_open_tab.bind(t[1]))
		head.add_child(t[0])
	for l: Label in [UI.label("Perks", "h3"), UI.label("/", "h3", UI.DIM), UI.label("Mobility & combat", "h3", UI.MUTED)]:
		_perk_head.add_child(l)
	for c: Control in [_perk_head, _crumbs, _skin_line]:
		head.add_child(c)

func _build_stage(work: Control) -> void:
	_top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	work.add_child(_top)
	var room := Control.new()
	room.mouse_filter = Control.MOUSE_FILTER_STOP
	room.gui_input.connect(_on_stage_input)
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top.add_child(room)
	stage = Stage3D.new()
	_notes.stage = stage
	_notes.callouts = false
	_scope.visible = false
	for c: Control in [_title, stage, _notes, _scope]:
		room.add_child(c)
		UI.full(c)
	_title.offset_top = 46 # under the tabs and the price
	_title.self_modulate.a = 0.16
	var box := Glass.make(16, 0.80, 18.0)
	box.custom_minimum_size.x = NUMBERS
	_top.add_child(box)
	box.add_child(numbers)
	_worn.custom_minimum_size.x = ARTS
	_top.add_child(_worn)
	for g: Array in [["trail", 2, 58.0], ["kill", 3, 84.0], ["banner", 1, 44.0]]: # kind, beside each other, height
		var grid := GridContainer.new()
		grid.columns = g[1]
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		_group(_worn, MythicCatalog.KINDS[g[0]]).add_child(grid)
		for id: String in MythicCatalog.TABLES[g[0]]:
			var a := ArtCard.new(g[0], id, g[2])
			a.focus_entered.connect(_try.bind(null))
			a.pressed.connect(put_on.bind(a))
			grid.add_child(a)
			arts.append(a)

func _tabs() -> Array:
	return [[_guns_tab, "guns"], [_parts_tab, "parts"], [_skins_tab, "skins"], [_mythic_tab, "mythic"]]

## A heading and what goes under it.
func _group(parent: Control, title: String, ink: Color = UI.MUTED) -> VBoxContainer:
	var group := UI.vbox(8)
	parent.add_child(group)
	if title != "":
		group.add_child(UI.header(title, ink))
	return group

func _build_guns(work: Control) -> void:
	for s: Array in SHELVES:
		if not _shelves.has(s[0]):
			_shelves[s[0]] = UI.vbox(14)
			work.add_child(_shelves[s[0]])
		var row := UI.hbox(int(GAP))
		_group(_shelves[s[0]], s[2]).add_child(row)
		for id: String in UIData.arsenal(s[0]):
			if UI.category(id) == s[1]:
				var c := KitCard.new(id, s[3])
				c.focus_entered.connect(_try.bind(null))
				c.pressed.connect(carry.bind(id))
				row.add_child(c)
				cards[id] = c

## Magazine and laser on one row, what the scope shows on the next.
func _build_parts(work: Control) -> void:
	work.add_child(_parts_row)
	var both := UI.hbox(20)
	_parts_row.add_child(both)
	for g: Array in [["mag", "Magazine"], ["laser", "Laser"]]:
		var ids: Array = [""] + UIData.attachments().keys().filter(func(a: String) -> bool: return UIData.attachments()[a]["slot"] == g[0])
		var group := _group(both, g[1])
		group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		group.size_flags_stretch_ratio = ids.size() - 0.4 # "none" is the narrow one
		var row := UI.hbox(int(GAP))
		group.add_child(row)
		for id: String in ids:
			var p := PartCard.new(id, g[0])
			p.size_flags_stretch_ratio = 0.6 if id == "" else 1.0
			p.focus_entered.connect(_try.bind(p))
			p.pressed.connect(fit_part.bind(p))
			row.add_child(p)
			parts.append(p)
	_reticle_box = _group(_parts_row, "Reticle")
	var glasses := UI.hbox(int(GAP))
	_reticle_box.add_child(glasses)
	for r: Array in UI.RETICLES + MythicCatalog.RETICLES.keys().map(func(id: String) -> Array: return [id, MythicCatalog.RETICLES[id]["name"]]):
		var b := ReticleCard.new(r[0], r[1])
		b.focus_entered.connect(_look_through.bind(r[0]))
		b.focus_exited.connect(_look_away)
		b.pressed.connect(_pick_reticle.bind(b))
		glasses.add_child(b)
		_reticles.append(b)

func _build_skins(work: Control) -> void:
	_skin_grid.columns = 4
	_skin_grid.add_theme_constant_override("h_separation", int(GAP))
	_skin_grid.add_theme_constant_override("v_separation", int(GAP))
	work.add_child(_skin_grid)
	for id: String in UIData.skins():
		if not UIData.universal(id):
			var c := SkinCard.new(id)
			_try_on(c, id)
			_skin_grid.add_child(c)
			skins.append(c)

## A card whose skin is seen on the weapon while it is in focus, and put on by a press.
func _try_on(c: Tile, id: String) -> void:
	c.focus_entered.connect(func() -> void:
		_trying = c
		_dress(id))
	c.focus_exited.connect(func() -> void: _dress(UIData.skin(_shown)))
	c.pressed.connect(wear.bind(c))

func _build_mythic(work: Control) -> void:
	work.add_child(_mythic_row)
	for id: String in UIData.skins():
		if UIData.universal(id):
			var c := MythicCard.new(id)
			_try_on(c, id)
			_mythic_row.add_child(c)
			mythics.append(c)
	_all.pressed.connect(wear_everywhere)
	_mythic_row.add_child(_all)

func _build_perks(work: Control) -> void:
	_deck.size_flags_vertical = Control.SIZE_EXPAND_FILL
	work.add_child(_deck)
	for s: Array in PERKS:
		var group := _group(_deck, s[2] + " perks", s[3])
		group.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var row := UI.hbox(14)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		group.add_child(row)
		for id: String in UIData.perks():
			if UIData.perks()[id]["slot"] == s[1]:
				var r := PerkCard.new(id, s[0], s[3])
				r.focus_entered.connect(_try.bind(r))
				r.pressed.connect(learn.bind(r))
				row.add_child(r)
				perks.append(r)

# ---------- moving about ----------

func open() -> void:
	_shown = ""
	_tab = "guns"
	_trying = null
	_show(UIData.class_now()["primary"])
	for i in classes.size():
		Motion.enter(classes[i], 0.02 + 0.02 * i, Vector2(0, -14))
	var i := 0
	for t: Control in slots.values():
		Motion.enter(t, 0.03 + 0.025 * i, Vector2(-22, 0))
		i += 1
	(slots["primary"] as Tile).grab_focus.call_deferred()

## A card of the rail: its weapon on the stage, or the perks. The focus goes on to what is equipped there.
func open_slot(slot: String) -> void:
	_tab = "guns"
	_trying = null
	if UIData.class_now().get(slot, "") in cards:
		_show(UIData.class_now()[slot])
	else:
		_open = slot
		_lay()
		refresh()
	_step_in.call_deferred()

func _open_tab(tab: String) -> void:
	_tab = tab
	_trying = null
	_lay()
	refresh()

## The focus on what is equipped among the cards at the right.
func _step_in() -> void:
	for t: Tile in cards.values() + parts + skins + mythics + perks:
		if t.chosen and t.is_visible_in_tree() and (not t is PerkCard or (t as PerkCard).key == _open):
			t.grab_focus()
			return

## What the open card of the rail and its tab leave on the screen.
func _lay() -> void:
	var gun := _slot != "melee"
	if not gun and _tab == "parts":
		_tab = "guns"
	var on_perks := _open.begins_with("perk")
	var on_mythic := not on_perks and _tab == "mythic"
	var on_skins := not on_perks and (_tab == "skins" or on_mythic)
	for t: Array in _tabs():
		t[0].chosen = t[1] == _tab
		t[0].visible = not on_perks and (gun or t[1] != "parts")
	_guns_tab.text = "WEAPONS" if gun else "BLADES"
	_perk_head.visible = on_perks
	_crumbs.visible = not on_perks and not on_skins
	_skin_line.visible = on_skins
	_top.visible = not on_perks
	for c: Control in [_title, _notes, numbers.get_parent()]:
		c.visible = not on_skins
	_worn.visible = on_mythic
	var under: Control = _deck if on_perks else {"guns": _shelves[_slot], "parts": _parts_row, "skins": _skin_grid, "mythic": _mythic_row}[_tab]
	for tray: Control in _shelves.values() + [_parts_row, _skin_grid, _mythic_row, _deck]:
		if tray != under:
			tray.visible = false
		elif not tray.visible:
			Motion.enter(tray, 0.0, Vector2(0, 10))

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
	if jb == JOY_BUTTON_Y and _top.visible:
		var tabs: Array = ["guns", "parts", "skins", "mythic"] if _slot != "melee" else ["guns", "skins", "mythic"]
		_open_tab(tabs[(tabs.find(_tab) + 1) % tabs.size()])
		_step_in()
		get_viewport().set_input_as_handled()
	elif jb == JOY_BUTTON_X:
		var n: Node = self
		while n != null and not (n is MainMenu):
			n = n.get_parent()
		if n is MainMenu:
			(n as MainMenu).open_view("operators")
			get_viewport().set_input_as_handled()

# ---------- trying on ----------

func _process(delta: float) -> void:
	if is_visible_in_tree() and stage != null:
		var pads := Input.get_connected_joypads()
		if not pads.is_empty():
			var stick := Vector2(Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_X), Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_Y))
			if stick.length() > GameConfig.controller_deadzone:
				stage.turn(stick * 420.0 * delta)
		_show_t += delta
		SkinCatalog.feed(stage._model, SkinCatalog.showcase(_show_t))

## A part or a perk in focus, or neither, on the weapon that is on the stage.
func _try(what: Tile) -> void:
	_trying = what
	if _shown != "":
		_count()

## A weapon on the stage, with its slot open.
func _show(id: String) -> void:
	_put(id)
	_open = _slot
	_lay()
	refresh()

func _put(id: String) -> void:
	if id == _shown:
		return
	_shown = id
	_slot = UIData.slot_of(id)
	_title.show_weapon(id)
	_notes.show_weapon(id)
	_look_away()
	_dress(UIData.skin(id))

## The skin on the stage. A pack skin goes over the carbon model.
func _dress(skin: String) -> void:
	var there := _shown != "butterfly" or ResourceLoader.exists("res://assets/models/weapons/butterfly_carbon.glb")
	stage.show_weapon(_shown if there else "knife", skin if skin in WeaponDB.FINISHES else "carbon")
	if UIData.script_of("skins") != null and stage._model != null:
		UIData.script_of("skins").call("apply_skin", stage._model, skin, 1.0)
	_skin_line.show_skin(_shown, skin)

## Everything as the class and the profile have it.
func refresh() -> void:
	var c := UIData.class_now()
	for t in classes:
		t.chosen = t.index == UIData.active_class()
	for s: String in slots:
		slots[s].chosen = s == _open
		slots[s].dress()
	for id: String in cards:
		var k: KitCard = cards[id]
		k.chosen = id == c[UIData.slot_of(id)]
		k.locked = not UIData.weapon_open(id)
		k.on_stage = id == _shown
		k.dress()
	for r in perks:
		r.chosen = r.id == c.get(r.key, "")
	if _shown == "":
		return
	_notes.tag = [] if UIData.weapon_open(_shown) else ["LOCKED: " + needs(_shown)]
	_crumbs.words = [str(c["name"]).to_upper(), _slot.to_upper(), UI.weapon_name(_shown)]
	_reticle_box.visible = _scoped(_shown)
	var on := _parts()
	for p in parts:
		p.weapon = _shown
		p.locked = not UIData.attachment_open(_shown, p.id)
		p.chosen = str(on.get(p.slot, "")) == p.id
	for r in _reticles:
		r.locked = MythicCatalog.RETICLES.has(r.kind) and not UIData.mythic_open("reticle", r.kind)
		r.chosen = r.kind == UIPrefs.reticle(_shown)
	var skin := UIData.skin(_shown)
	for s: Tile in skins + mythics:
		s.weapon = _shown
		s.locked = not UIData.skin_open(_shown, s.id)
		s.chosen = skin == s.id
	for a in arts:
		a.locked = not UIData.mythic_open(a.kind, a.id)
		a.chosen = UIData.mythic_on(a.kind) == a.id
	_all.skin = skin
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
	elif _trying is PerkCard:
		known[0 if _trying.key == "perk1" else 1] = _trying.id
	numbers.show_weapon(_shown, UIData.stats(_shown, on, known))
	if WeaponDB.WEAPONS.has(_shown):
		_notes._spec = UIData.spec(_shown, on, known)

static func _scoped(id: String) -> bool:
	return not id in UI.THROWABLES and str(WeaponDB.get_spec(id).get("scope", "")) in ["light", "heavy"]

## What opens a weapon that is shut.
static func needs(id: String) -> String:
	return UIData.butterfly_goal() if id == "butterfly" else "LVL %d" % UIData.weapon_unlock_level(id)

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
	_put(UIData.class_now()[_slot])
	refresh()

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
	if _slot == "melee": # it is seen in the hand
		NetManager.tell_look()

## Parts go on the gun of the class, not on one that is only looked at.
func fit_part(p: PartCard) -> void:
	if _slot == "melee" or _shown != UIData.class_now()[_slot] or not UIData.attachment_open(_shown, p.id):
		return
	UIData.parts(UIData.class_now(), _slot)[p.slot] = p.id
	_changed()

func learn(r: PerkCard) -> void:
	UIData.class_now()[r.key] = r.id
	_open = r.key
	_lay()
	_changed()

func _changed() -> void:
	UIData.tell_class()
	refresh()
	classes[UIData.active_class()].queue_redraw()

func wear(c: Tile) -> void:
	if c.locked:
		return
	UIData.wear(_shown, c.id)
	refresh()
	_dress(c.id)
	if c.id in WeaponDB.FINISHES:
		finish_changed.emit(c.id)

## The Mythic skin of the weapon on the stage, on all the others as well.
func wear_everywhere() -> void:
	if not _all.locked:
		UIData.wear_all(_all.skin)
		refresh()

## A trail, a kill effect or a banner goes on, or comes off again.
func put_on(a: ArtCard) -> void:
	if not a.locked:
		UIData.wear_mythic(a.kind, "" if a.chosen else a.id)
		refresh()

func _pick_reticle(b: ReticleCard) -> void:
	if b.locked:
		return
	UIPrefs.set_reticle(_shown, b.kind)
	for r in _reticles:
		r.chosen = r == b

func _look_through(kind: String) -> void:
	_try(null)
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

## The open card of the rail: an amber edge all round, inside the glass's own shape.
static func draw_open(card: Control) -> void:
	var s := card.size - Vector2.ONE
	UI.draw_fade(card, Rect2(0, 0, s.x * 0.7, card.size.y), Color(UI.ACCENT, 0.12), false)
	card.draw_polyline(PackedVector2Array([Vector2(1, 0), Vector2(1, s.y), Vector2(s.x - 12, s.y), Vector2(s.x, s.y - 12), Vector2(s.x, 1), Vector2(1, 1)]), UI.ACCENT, 2.0)

## What is equipped, among the cards it was picked from: a bar down its left side.
static func draw_mark(card: Control, ink: Color) -> void:
	UI.draw_fade(card, Rect2(0, 0, card.size.x * 0.7, card.size.y), Color(ink, 0.12), false)
	card.draw_rect(Rect2(0, 0, 4, card.size.y), ink)

## Words at the right end of a card's last line, behind an icon. Returns how much of the line they take.
static func draw_status(card: Control, icon: String, words: String, ink: Color, icon_ink: Color) -> float:
	var y := card.size.y - 13.0
	var wide := UI.text_w("cond", words, 15)
	UI.draw_text(card, "cond", Vector2(card.size.x - 16 - wide, y), words, 15, ink)
	Icons.draw(card, icon, Vector2(card.size.x - 36 - wide, y - 5), 13, icon_ink)
	return wide + 48.0

## A weapon's level: as many of the three marks lit.
static func draw_pips(ci: CanvasItem, at: Vector2, id: String) -> void:
	for i in 3:
		Icons.put(ci, "slant", Rect2(at.x + i * 9.0, at.y, 8, 12), UI.ACCENT if i < UIData.weapon_level(id) else Color(UI.TEXT, 0.2))

## One of the five: its number and the outline of its gun.
class ClassTile extends Tile:
	var index := 0
	func _init(i: int) -> void:
		super()
		index = i
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		glass.set_instance_shader_parameter(&"cut", 0.0)
	func _draw() -> void:
		var c: Dictionary = UIData.classes()[index]
		var gun := str(c["primary"])
		var n := str(index + 1)
		var own := str(c["name"]).strip_edges().to_upper()
		var words := ["LOADOUT", n] if own in ["", "LOADOUT " + n] else [n, own]
		var ink := UI.TEXT if chosen or has_focus() else Color(UI.TEXT, 0.62)
		var x := 18.0
		if chosen:
			UI.draw_fade_up(self, Rect2(0, 0, size.x, size.y), Color(UI.ACCENT, 0.16))
			draw_rect(Rect2(0, size.y - 3, size.x, 3), UI.ACCENT)
		for w: String in words:
			UIData.draw_fit(self, "head", Vector2(x, size.y * 0.5 + 8), w, 24, UI.ACCENT if chosen and w == n else ink, size.x - 146 - x)
			x += UI.text_w("head", w, 24) + 8
		var tall := minf(24.0, 104.0 / Icons.width(gun, 1.0))
		Icons.draw(self, gun, Vector2(size.x - 16 - Icons.width(gun, tall), size.y * 0.5), tall, Color(UI.TEXT, 0.9 if chosen else 0.35))

## A weapon of the loadout, in the rail: its name, its level and what is on it.
class GunSlot extends Tile:
	var slot := ""
	var title := ""
	var _pic := SkinPic.new()
	func _init(p_slot: String, p_title: String) -> void:
		super()
		slot = p_slot
		title = p_title.to_upper()
		_pic.show_behind_parent = true
		add_child(_pic)
		UI.full(_pic)
		var wide := slot == "primary" # a rifle lies over its name, the rest beside it
		_pic.offset_left = 20 if wide else 176
		_pic.offset_right = -20 if wide else -18
		_pic.offset_top = 29 if wide else 12
		_pic.offset_bottom = -59 if wide else -12
	func dress() -> void:
		_pic.weapon = UIData.class_now()[slot]
		_pic.skin = UIData.skin(_pic.weapon)
		queue_redraw()
	func _draw() -> void:
		if _pic.weapon == "":
			return
		var blade := slot == "melee"
		var h := size.y
		var y := h - 32 if slot == "primary" else h * 0.5 + 12
		_pic.lit = 1.25 if has_focus() else 1.05
		if chosen:
			PageLoadout.draw_open(self)
		UI.draw_text(self, "cond", Vector2(16, 25), title, 14, UI.ACCENT if chosen else UI.MUTED)
		UIData.draw_fit(self, "head", Vector2(16, y), UI.weapon_name(_pic.weapon), 27, UI.TEXT, 146 if slot != "primary" else size.x - 32)
		if not blade:
			PageLoadout.draw_pips(self, Vector2(26 + UI.text_w("cond", title, 14), 14), _pic.weapon)
			var on: Array = UIData.parts(UIData.class_now(), slot).values().filter(func(a: String) -> bool: return a != "").map(UIData.part_name)
			UI.draw_text(self, "cond", Vector2(16, h - 13), "STANDARD" if on.is_empty() else "  ·  ".join(on), 14, UI.MUTED)
			return
		UI.draw_text(self, "cond", Vector2(16, h - 13), "SWAP BLADE", 14, UI.MUTED)
		if not UIData.butterfly_open():
			var x := 28 + UI.text_w("cond", "SWAP BLADE", 14)
			Icons.draw(self, "lock", Vector2(x, h - 18), 12, UI.ACCENT)
			UI.draw_text(self, "cond", Vector2(x + 16, h - 13), "BUTTERFLY", 14, UI.DIM)

## A perk of the loadout, in the rail.
class PerkSlot extends Tile:
	var key := "" # where a class keeps it: perk1, perk2
	var title := ""
	var ink: Color
	func _init(p_key: String, p_title: String, p_ink: Color) -> void:
		super()
		key = p_key
		title = p_title.to_upper()
		ink = p_ink
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func dress() -> void:
		queue_redraw()
	func _draw() -> void:
		var id := str(UIData.class_now().get(key, ""))
		var y := size.y * 0.5
		if chosen:
			PageLoadout.draw_open(self)
		UI.draw_text(self, "cond", Vector2(84, y - 19), title, 14, ink)
		Glyphs.draw_perk(self, id, Rect2(18, y - 26, 52, 52), 1.2 if has_focus() else 1.05)
		var p: Dictionary = UIData.perks().get(id, {"name": "None", "desc": ""})
		UI.draw_text(self, "head", Vector2(84, y + 6), str(p["name"]).to_upper(), 25, UI.TEXT)
		UIData.draw_fit(self, "body", Vector2(84, y + 27), str(p["desc"]), 14, UI.MUTED, size.x - 84 - 14)

## A weapon that fits the slot. A press puts it in the loadout, or shows what it still asks for.
class KitCard extends Tile:
	var id := ""
	var on_stage := false # only looked at: it is shut, and on the stage
	var _pic := SkinPic.new()
	var _px := 22 # its name
	func _init(p_id: String, tall: float) -> void:
		super()
		id = p_id
		custom_minimum_size.y = tall
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_px = 30 if tall > 150.0 else 22
		_pic.weapon = p_id
		_pic.show_behind_parent = true
		add_child(_pic)
		UI.full(_pic)
		_pic.offset_left = 16
		_pic.offset_right = -16
		_pic.offset_top = 8 if tall < 100.0 else 14
		_pic.offset_bottom = -12 - _px
	func dress() -> void:
		_pic.skin = UIData.skin(id)
		queue_redraw()
	func _draw() -> void:
		_pic.lit = 0.58 if locked else (1.25 if has_focus() else (1.05 if chosen else 0.85))
		var taken := 48.0
		if chosen or on_stage:
			PageLoadout.draw_mark(self, UI.ACCENT if chosen else UI.TEXT)
		if chosen:
			taken = PageLoadout.draw_status(self, "check", "EQUIPPED", UI.ACCENT, UI.ACCENT)
		elif locked:
			taken = PageLoadout.draw_status(self, "lock", PageLoadout.needs(id), UI.TEXT, UI.ACCENT)
		elif UIData.slot_of(id) != "melee":
			PageLoadout.draw_pips(self, Vector2(size.x - 43, size.y - 24), id)
		UIData.draw_fit(self, "head", Vector2(16, size.y - 12), UI.weapon_name(id), _px, UI.TEXT if chosen or has_focus() else Color(UI.TEXT, 0.6 if locked else 0.85), size.x - 24 - taken)

## A magazine, a laser, or none: what it gives and what it takes, or the kills it asks for.
class PartCard extends Tile:
	var id := "" # "" = none
	var slot := ""
	var weapon := ""
	func _init(p_id: String, p_slot: String) -> void:
		super()
		id = p_id
		slot = p_slot
		custom_minimum_size.y = 96
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _draw() -> void:
		var h := size.y
		var room := size.x - 84 - 10
		var ink := UI.TEXT if chosen or has_focus() else Color(UI.TEXT, 0.6 if locked else 0.85)
		if chosen:
			PageLoadout.draw_mark(self, UI.ACCENT)
			draw_chosen(18)
		Glyphs.draw_part(self, id if id != "" else "none", Rect2(16, 16, 56, h - 32), 0.58 if locked else (1.2 if has_focus() else (1.05 if chosen else 0.85)))
		if id == "":
			UI.draw_text(self, "head", Vector2(84, h * 0.5 + 8), "NONE", 21, ink)
			return
		var a: Dictionary = UIData.attachments()[id]
		UIData.draw_fit(self, "head", Vector2(84, 29), str(a["name"]).to_upper() if id == "laser" else UIData.part_name(id), 21, ink, room - 18)
		var y := 49.0
		for effect: String in str(a.get("desc", "")).split(", "):
			UIData.draw_fit(self, "body", Vector2(84, y), effect, 14, UI.TEXT if chosen or has_focus() else UI.MUTED, room)
			y += 17
		if locked:
			var need := int(a["unlock_kills"])
			var got := UIData.kills(weapon) if weapon != "" else 0
			Icons.draw(self, "lock", Vector2(size.x - 24, 18), 13, UI.ACCENT)
			UI.draw_text(self, "cond", Vector2(84, h - 11), "%d / %d KILLS" % [got, need], 13, UI.TEXT)
			draw_rect(Rect2(1, h - 4, size.x - 14, 3), Color(1, 1, 1, 0.12))
			draw_rect(Rect2(1, h - 4, (size.x - 14) * clampf(got / float(need), 0.0, 1.0), 3), UI.TEXT)

class ReticleCard extends Tile:
	var kind := ""
	var title := ""
	func _init(p_kind: String, p_title: String) -> void:
		super()
		kind = p_kind
		title = p_title.to_upper()
		custom_minimum_size.y = 110
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
	func _draw() -> void:
		var on := chosen or has_focus()
		if chosen:
			PageLoadout.draw_mark(self, UI.ACCENT)
			draw_chosen(18)
		PageLoadout.draw_glass(self, Vector2(size.x * 0.5, 46), 32.0, kind, 1.0 if on else (0.38 if locked else 0.7))
		UIData.draw_fit(self, "head", Vector2(8, size.y - 11), title, 19, UI.TEXT if on else Color(UI.TEXT, 0.6 if locked else 0.85), size.x - 16, HORIZONTAL_ALIGNMENT_CENTER)
		if locked:
			PageLoadout.draw_lock(self, "MYTHIC")

## A perk to choose, with everything it does.
class PerkCard extends Tile:
	var id := ""
	var key := "" # where a class keeps it: perk1, perk2
	var ink: Color
	func _init(p_id: String, p_key: String, p_ink: Color) -> void:
		super()
		id = p_id
		key = p_key
		ink = p_ink
		glass.accent = p_ink
		custom_minimum_size.y = 200
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _draw() -> void:
		var on := chosen or has_focus()
		var p: Dictionary = UIData.perks()[id]
		if chosen:
			PageLoadout.draw_mark(self, ink)
			draw_colored_polygon(PackedVector2Array([Vector2(size.x - 48, 0), Vector2(size.x, 0), Vector2(size.x, 32), Vector2(size.x - 29, 32)]), ink)
			Icons.draw(self, "check", Vector2(size.x - 27, 16), 19, UI.ON_ACCENT)
			UI.draw_text(self, "cond", Vector2(0, size.y - 13), "EQUIPPED", 15, ink, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 16)
		Glyphs.draw_perk(self, id, Rect2(26, 26, 72, 72), 1.25 if has_focus() else (1.05 if chosen else 0.9))
		UI.draw_text(self, "head", Vector2(26, 140), str(p["name"]).to_upper(), 34, UI.TEXT if on else Color(UI.TEXT, 0.85))
		var y := 168.0
		for effect: String in str(p["desc"]).split(", "):
			UI.draw_text(self, "body", Vector2(26, y), effect, 18, UI.TEXT if on else UI.MUTED)
			y += 25

## Where this is: the loadout, the slot, the weapon.
class Crumbs extends Control:
	var words: Array = []:
		set(v):
			words = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
	func _draw() -> void:
		var x := size.x
		for i in range(words.size() - 1, -1, -1):
			x -= UI.text_w("cond", words[i], 16)
			UI.draw_text(self, "cond", Vector2(x, size.y * 0.5 + 6), words[i], 16, UI.TEXT if i == words.size() - 1 else UI.MUTED)
			if i > 0:
				UI.draw_text(self, "cond", Vector2(x - 14, size.y * 0.5 + 6), "/", 16, UI.DIM)
				x -= 22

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
		custom_minimum_size.y = 102
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pic.skin = p_id
		add_child(_pic)
		_pic.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_pic.offset_left = -128
		_pic.offset_right = -12
		_pic.offset_top = 7
		_pic.offset_bottom = 47
	func _draw() -> void:
		if weapon == "":
			return
		var ink := UIData.rarity_color(UIData.rarity_of(id))
		var w := size.x
		var h := size.y
		_pic.lit = 1.2 if has_focus() else 0.95
		draw_rect(Rect2(0, 9, 4, 32), ink)
		UIData.draw_fit(self, "head", Vector2(16, 33), UIData.skin_name(id), 23, UI.TEXT, w - 150)
		UIData.draw_fit(self, "cond", Vector2(16, 63), objective if objective != "" else "STANDARD ISSUE", 15, UI.TEXT, w - 28)
		PageLoadout.draw_goal(self, Rect2(16, 71, w - 32, 4), goal, ink)
		if chosen:
			UI.draw_text(self, "cond", Vector2(16, h - 9), "EQUIPPED", 14, UI.ACCENT)
			Icons.draw(self, "check", Vector2(w - 34, h - 15), 14, UI.ACCENT)
		elif not locked:
			UI.draw_text(self, "cond", Vector2(16, h - 9), "UNLOCKED", 14, UI.MUTED)
		else:
			Icons.draw(self, "lock", Vector2(w - 32, h - 15), 13, UI.MUTED)
			if UIData.skins()[id]["source"] == "pack":
				UI.draw_text(self, "cond", Vector2(16, h - 9), "OR PACK", 14, UI.MUTED)

## A skin that is there for every weapon: a piece of this one in it, as large as the card, and its name.
class MythicCard extends Tile:
	var id := ""
	var weapon := "":
		set(v):
			weapon = v
			_pic.weapon = v
			queue_redraw()
	var _pic := SkinPic.new()
	func _init(p_id: String) -> void:
		super()
		id = p_id
		custom_minimum_size.y = 104
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		glass.accent = UIData.rarity_color("mythic")
		_pic.skin = p_id
		_pic.show_behind_parent = true
		add_child(_pic)
		UI.full(_pic)
		_pic.offset_left = 10
		_pic.offset_right = -10
		_pic.offset_top = 12
		_pic.offset_bottom = -40
	func _draw() -> void:
		_pic.lit = 0.5 if locked else (1.25 if has_focus() else (1.1 if chosen else 0.92))
		var ink := UIData.rarity_color("mythic")
		if chosen:
			PageLoadout.draw_mark(self, ink)
			draw_chosen(18)
		elif locked:
			Icons.draw(self, "lock", Vector2(size.x - 24, 18), 13, UI.ACCENT)
		draw_rect(Rect2(0, 0, size.x, 2), Color(ink, 1.0 if chosen or has_focus() else 0.55))
		UIData.draw_fit(self, "head", Vector2(12, size.y - 13), UIData.skin_name(id), 21, UI.TEXT if chosen or has_focus() else Color(UI.TEXT, 0.6 if locked else 0.88), size.x - 24)

## The skin of the weapon on the stage, for all of them at once.
class AllTile extends Tile:
	var skin := "carbon":
		set(v):
			skin = v
			chosen = UIData.universal(v) and WeaponDB.WEAPONS.keys().all(func(w: String) -> bool: return UIData.skin(w) == v)
			locked = not UIData.universal(v)
	func _init() -> void:
		super()
		custom_minimum_size = Vector2(128, 104)
	func _draw() -> void:
		var ink := UI.ACCENT if chosen else Color(UI.TEXT, 0.4 if locked else 1.0)
		UI.draw_text(self, "stencil", Vector2(0, 54), "ALL %d" % WeaponDB.WEAPONS.size(), 40, ink, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		UI.draw_text(self, "cond", Vector2(0, 80), "EQUIPPED" if chosen else "EQUIP", 15, ink if chosen or locked else UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER, size.x)

## A trail, a kill effect or a banner: what it looks like, and its name on it.
class ArtCard extends Tile:
	var kind := ""
	var id := ""
	var _art: MythicArt
	func _init(p_kind: String, p_id: String, tall: float) -> void:
		super()
		kind = p_kind
		id = p_id
		custom_minimum_size.y = tall
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		glass.accent = UIData.rarity_color("mythic")
		_art = MythicArt.new(kind, id)
		_art.at = 0.80 # (a banner has its emblem at the right, its name at the left)
		_art.show_behind_parent = true
		add_child(_art)
		UI.full(_art)
		_art.offset_left = 1
		_art.offset_right = -1
		_art.offset_top = 1
		_art.offset_bottom = -1 if kind == "banner" else -14
	func _draw() -> void:
		_art.lit = 0.30 if locked else (1.15 if has_focus() else (1.0 if chosen else 0.72))
		if kind == "banner":
			UI.draw_fade(self, Rect2(1, 1, size.x * 0.62, size.y - 2), Color(UI.INK, 0.8), false)
		if chosen:
			draw_rect(Rect2(0, 0, 4, size.y), UI.ACCENT)
			draw_chosen(16)
		elif locked:
			Icons.draw(self, "lock", Vector2(size.x - 20, 14), 12, UI.ACCENT)
		var y := size.y * 0.5 + 7 if kind == "banner" else size.y - 6
		UIData.draw_fit(self, "head" if kind == "banner" else "cond", Vector2(12 if kind == "banner" else 9, y), str(MythicCatalog.about(kind, id)["name"]).to_upper(),
			19 if kind == "banner" else 15, UI.TEXT if chosen or has_focus() else Color(UI.TEXT, 0.55 if locked else 0.85), size.x * (0.55 if kind == "banner" else 1.0) - 16)

## The skin in focus: its rarity and how far it is.
class SkinLine extends Control:
	var _weapon := ""
	var _skin := ""
	var objective := ""
	var goal: Dictionary = {}
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
	func show_skin(weapon: String, skin: String) -> void:
		_weapon = weapon
		_skin = skin
		goal = UIData.skin_objective(weapon, skin)
		objective = UIData.skin_objective_text(weapon, skin)
		if UIData.universal(skin):
			objective = "ALL %d WEAPONS" % WeaponDB.WEAPONS.size() if UIData.skin_open(weapon, skin) else "PRESTIGE VAULT"
		elif UIData.skins()[skin]["source"] == "pack" and not UIData.skin_open(weapon, skin):
			objective += "   OR PACK"
		queue_redraw()
	func _draw() -> void:
		if _skin == "":
			return
		var rarity := UIData.rarity_of(_skin)
		var ink := UIData.rarity_color(rarity)
		var title := "%s   /   %s" % [UIData.gun_name(_weapon), UIData.skin_name(_skin)]
		var px := UIData.fit("head", title, 23, 230)
		UI.draw_text(self, "head", Vector2(20, 29), title, px, UI.TEXT)
		UI.draw_text(self, "cond", Vector2(36 + UI.text_w("head", title, px), 28), rarity.to_upper(), 15, ink)
		if objective != "":
			UI.draw_text(self, "cond", Vector2(0, 21), objective, 16, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, size.x)
			PageLoadout.draw_goal(self, Rect2(size.x - 320, 31, 320, 4), goal, ink)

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
			chosen = UIData.skin(v) == finish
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

## The town through a round glass with one of the scope pictures on it.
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
		_ when MythicCatalog.RETICLES.has(kind): _draw_mythic_reticle(ci, c, r, kind, fine, heavy)

## The Mythic ones, as scope_overlay.gdshader has them: lines of light, each on a dark one that keeps it apart from a bright sky.
static func _draw_mythic_reticle(ci: CanvasItem, c: Vector2, r: float, kind: String, fine: float, heavy: float) -> void:
	var it: Dictionary = MythicCatalog.RETICLES[kind]
	var ink: Color = it["color"]
	var hot: Color = it["hot"]
	var strokes: Array[Callable] = [] # each draws itself in a colour, so much wider
	var line := func(a: Vector2, b: Vector2, col: Color, w: float = fine) -> void:
		strokes.append(func(dark: bool) -> void: ci.draw_line(c + a * r, c + b * r, Color(0, 0, 0, 0.55) if dark else col, w + (2.0 if dark else 0.0), true))
	var arc := func(far: float, from: float, to: float, col: Color, w: float = fine) -> void:
		strokes.append(func(dark: bool) -> void: ci.draw_arc(c, far * r, deg_to_rad(from), deg_to_rad(to), 48, Color(0, 0, 0, 0.55) if dark else col, w + (2.0 if dark else 0.0), true))
	var dot := func(at: Vector2, big: float, col: Color) -> void:
		strokes.append(func(dark: bool) -> void: ci.draw_circle(c + at * r, maxf(big * r, 1.0) + (1.0 if dark else 0.0), Color(0, 0, 0, 0.55) if dark else col, true, -1.0, true))
	var diamond := func(at: Vector2, big: float, col: Color) -> void:
		for i in 4:
			line.call(at + Vector2.from_angle(i * PI * 0.5) * big, at + Vector2.from_angle((i + 1) * PI * 0.5) * big, col, fine * 1.2)
	if kind != "sovereign_gold":
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
			ci.draw_line(c + d * r, c + d * r * 0.42, Color(0.03, 0.03, 0.03), heavy)
	match kind:
		"void_halo":
			for i in 3:
				arc.call(0.150, i * 120.0 - 80.0, i * 120.0 + 20.0, ink, fine * 1.6)
				arc.call(0.176, i * 120.0 - 60.0, i * 120.0, hot, fine)
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
				line.call(d * 0.42, d * 0.215, ink)
			for i in 3:
				dot.call(Vector2(0, 0.255 + 0.055 * i), 0.0050, hot)
			dot.call(Vector2.ZERO, 0.0062, hot)
		"sovereign_gold":
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN, Vector2.UP]:
				line.call(d * 0.97, d * 0.045, ink)
				line.call(d * 0.97, d * 0.56, ink, heavy * 0.8)
				for i in range(1, 4):
					diamond.call(d * 0.12 * i, 0.0095, hot)
			diamond.call(Vector2.ZERO, 0.036, hot)
			dot.call(Vector2.ZERO, 0.0052, hot)
		"pulse_range":
			for side: float in [0.0, 180.0]:
				arc.call(0.100, side - 42.0, side + 42.0, hot, fine * 1.5)
				arc.call(0.205, side - 26.0, side + 26.0, ink, fine)
				for i in range(-2, 3):
					line.call(Vector2.from_angle(deg_to_rad(side + i * 13.0)) * 0.205, Vector2.from_angle(deg_to_rad(side + i * 13.0)) * (0.225 if i % 2 == 0 else 0.215), ink)
				line.call(Vector2.from_angle(deg_to_rad(side)) * 0.42, Vector2.from_angle(deg_to_rad(side)) * 0.245, ink)
			for i in 4:
				var wide := 0.030 + 0.012 * (3 - i)
				line.call(Vector2(-wide, 0.085 + 0.075 * i), Vector2(wide, 0.085 + 0.075 * i), ink)
			dot.call(Vector2.ZERO, 0.0056, hot)
	for dark: bool in [true, false]:
		for stroke in strokes:
			stroke.call(dark)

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
	var callouts := true # without them only the corner is written: the price, or the words of `tag` on a plate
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
		if not callouts:
			_corner()
			return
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
		UI.draw_text(self, "data", Vector2(0, size.y - 4), "%05.1f  %+05.1f" % [stage.bearing(), stage.pitch()], 11, Color(UI.TEXT, 0.35), HORIZONTAL_ALIGNMENT_RIGHT, size.x)
		var w := size.x
		var cost := UI.price(_id)
		var say := tag
		if tag.is_empty():
			say = [UI.money(cost) if cost > 0 else "FREE", UI.ACCENT, "%d KILLS" % int(UI.mastery_kills(_id)) if not _spec.is_empty() else "", UI.MUTED]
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
	func _corner() -> void:
		if not tag.is_empty():
			var wide := UI.text_w("head", tag[0], 21) + 56
			draw_rect(Rect2(size.x - wide, 0, wide, 38), Color(UI.INK, 0.88))
			Icons.draw(self, "lock", Vector2(size.x - wide + 16, 18), 16, UI.ACCENT)
			UI.draw_text(self, "head", Vector2(size.x - wide + 40, 27), tag[0], 21, UI.TEXT)
		elif UIData.slot_of(_id) != "melee":
			UI.draw_text(self, "num", Vector2(0, 32), UI.money(UI.price(_id)) if UI.price(_id) > 0 else "FREE", 36, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, size.x)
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
