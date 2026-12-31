class_name PageLoadout
extends Control
## One fixed workbench. Focus previews a build, a press commits through the class and cosmetic APIs.

signal finish_changed(finish: String)

const LEFT := 280.0
const RIGHT := 420.0
const TOP := 39.0
const BOTTOM := 154.0
const COOL := UI.ATK
const SLOTS := [["primary", "Primary", 104.0], ["secondary", "Secondary", 98.0], ["melee", "Melee", 94.0]]
const PERKS := [["perk1", "mobility", "Mobility", COOL], ["perk2", "combat", "Combat", UI.ACCENT]]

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
var _title := UI.label("", "h1")
var _info := UI.label("", "cap")
var _kit_name := UI.label("", "cap", UI.ACCENT)
var _scope := ScopeView.new()
var _reticles: Array[ReticleCard] = []
var _reticle_box: Control
var _guns_tab := Tile.SubTab.new("Weapons")
var _parts_tab := Tile.SubTab.new("Attachments")
var _skins_tab := Tile.SubTab.new("Skins")
var _mythic_tab := Tile.SubTab.new("Effects")
var _optic_tab := Tile.SubTab.new("Reticle")
var _skin_line := SkinLine.new()
var _perk_head := UI.hbox(12) # in place of the tabs over the perks
var _top := Control.new() # the stage and the numbers
var _shelves: Dictionary = {} # slot -> its weapons, under the stage
var _parts_row := UI.vbox(14)
var _skin_grid := GridContainer.new()
var _mythic_row := GridContainer.new()
var _skin_actions := UI.hbox(10)
var _all := AllTile.new()
var _worn := UI.vbox(14) # the trails, kill effects and banners, where the numbers are otherwise
var _show_t := 0.0 # seconds a Reactive Core has been on the stage
var _deck := UI.vbox(10) # the perks, in place of all that
var _drag := false
var _orbit := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_bar()
	_build_rail()
	_build_stage()
	var work := UI.vbox(10)
	add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	work.offset_left = -RIGHT
	work.offset_top = TOP
	work.offset_bottom = -BOTTOM
	_build_head(work)
	_build_guns(work)
	_build_parts(work)
	_build_skins(work)
	_build_mythic(work)
	_build_perks(work)
	_lay()
	UI.only_when_shown(self)

func _build_bar() -> void:
	var bar := UI.hbox(10)
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -116
	bar.offset_bottom = -34
	for i in UIData.classes().size():
		var t := ClassTile.new(i)
		t.focus_entered.connect(_try.bind(null))
		t.pressed.connect(use_class.bind(i))
		bar.add_child(t)
		classes.append(t)

func _build_rail() -> void:
	var rail := UI.vbox(0)
	add_child(rail)
	rail.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	rail.offset_right = LEFT
	rail.offset_top = TOP
	rail.offset_bottom = -BOTTOM
	var head := UI.eyebrow("")
	head.get_child(1).hide()
	head.add_child(_kit_name)
	head.custom_minimum_size.y = 42
	rail.add_child(head)
	for s: Array in SLOTS:
		_rail_card(rail, s[0], GunSlot.new(s[0], s[1]), s[2])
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
	for pair: Array in _tabs():
		var tab: Button = pair[0]
		tab.add_theme_font_size_override("font_size", 20)
		tab.pressed.connect(_open_tab.bind(pair[1]))
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(tab)
	for perk: Array in PERKS:
		var choose := Tile.SubTab.new(perk[2])
		choose.pressed.connect(open_slot.bind(perk[0]))
		_perk_head.add_child(choose)
	head.add_child(_perk_head)

func _build_stage() -> void:
	add_child(_top)
	UI.inset(_top, LEFT + 46, TOP, RIGHT + 46, BOTTOM)
	_top.mouse_filter = Control.MOUSE_FILTER_STOP
	_top.gui_input.connect(_on_stage_input)
	stage = Stage3D.new()
	stage.fill = 0.88 # (it stands turned: the near end reaches further out than its length says)
	_scope.hide()
	for c: Control in [stage, _scope]:
		_top.add_child(c)
		UI.inset(c, 0, 112, 0, 175)
	_top.add_child(_title)
	_title.position = Vector2(0, 32)
	_top.add_child(_info)
	_info.position = Vector2(0, 8)
	_top.add_child(_skin_line)
	_skin_line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_skin_line.offset_bottom = 38
	_top.add_child(numbers)
	numbers.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	numbers.offset_top = -166
	_top.add_child(_worn)
	_worn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_worn.offset_top = -185
	for g: Array in [["trail", 4, 48], ["kill", 3, 48], ["banner", 3, 48]]:
		var grid := GridContainer.new()
		grid.columns = g[1]
		grid.add_theme_constant_override("h_separation", 6)
		_worn.add_child(grid)
		for id: String in MythicCatalog.TABLES[g[0]]:
			var a := ArtCard.new(g[0], id, g[2])
			a.focus_entered.connect(_try.bind(null))
			a.pressed.connect(put_on.bind(a))
			grid.add_child(a)
			arts.append(a)

func _tabs() -> Array:
	return [[_guns_tab, "guns"], [_parts_tab, "parts"], [_skins_tab, "skins"], [_optic_tab, "optic"]]

func _group(parent: Control, title: String, ink: Color = UI.MUTED) -> VBoxContainer:
	var group := UI.vbox(8)
	parent.add_child(group)
	if title != "":
		group.add_child(UI.header(title, ink))
	return group

func _build_guns(work: Control) -> void:
	for slot: String in ["primary", "secondary", "melee"]:
		var shelf := UI.vbox(4)
		_shelves[slot] = shelf
		work.add_child(shelf)
		for id: String in UIData.arsenal(slot):
			var c := KitCard.new(id, 66 if slot == "primary" else 86)
			c.focus_entered.connect(_try.bind(c))
			c.focus_exited.connect(_clear_preview.bind(c))
			c.mouse_exited.connect(_clear_preview.bind(c))
			c.pressed.connect(carry.bind(id))
			shelf.add_child(c)
			cards[id] = c

func _build_parts(work: Control) -> void:
	work.add_child(_parts_row)
	var both := UI.vbox(18)
	_parts_row.add_child(both)
	for g: Array in [["mag", "Magazine"], ["laser", "Laser"]]:
		var ids: Array = [""] + UIData.attachments().keys().filter(func(a: String) -> bool: return UIData.attachments()[a]["slot"] == g[0])
		var group := _group(both, g[1])
		group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		group.size_flags_stretch_ratio = ids.size() - 0.4 # "none" is the narrow one
		var row := UI.vbox(4)
		group.add_child(row)
		for id: String in ids:
			var p := PartCard.new(id, g[0])
			p.size_flags_stretch_ratio = 0.6 if id == "" else 1.0
			p.focus_entered.connect(_try.bind(p))
			p.focus_exited.connect(_clear_preview.bind(p))
			p.mouse_exited.connect(_clear_preview.bind(p))
			p.pressed.connect(fit_part.bind(p))
			row.add_child(p)
			parts.append(p)
	_reticle_box = _group(work, "")
	var glasses := UI.vbox(4)
	_reticle_box.add_child(glasses)
	for r: Array in UI.RETICLES + MythicCatalog.RETICLES.keys().map(func(id: String) -> Array: return [id, MythicCatalog.RETICLES[id]["name"]]):
		var b := ReticleCard.new(r[0], r[1])
		b.focus_entered.connect(_look_through.bind(r[0]))
		b.focus_exited.connect(_look_away)
		b.pressed.connect(_pick_reticle.bind(b))
		glasses.add_child(b)
		_reticles.append(b)

func _build_skins(work: Control) -> void:
	_skin_grid.columns = 2
	_skin_grid.add_theme_constant_override("h_separation", 5)
	_skin_grid.add_theme_constant_override("v_separation", 5)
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
	c.focus_exited.connect(_clear_preview.bind(c))
	c.mouse_exited.connect(_clear_preview.bind(c))
	c.pressed.connect(wear.bind(c))

func _build_mythic(work: Control) -> void:
	_mythic_row.columns = 2
	_mythic_row.add_theme_constant_override("h_separation", 5)
	_mythic_row.add_theme_constant_override("v_separation", 5)
	work.add_child(_mythic_row)
	for id: String in UIData.skins():
		if UIData.universal(id):
			var c := MythicCard.new(id)
			_try_on(c, id)
			_mythic_row.add_child(c)
			mythics.append(c)
	_all.pressed.connect(wear_everywhere)
	work.add_child(_skin_actions)
	_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skin_actions.add_child(_all)
	_skin_actions.add_child(_mythic_tab)
	_mythic_tab.pressed.connect(func() -> void: _open_tab("skins" if _tab == "mythic" else "mythic"))

func _build_perks(work: Control) -> void:
	_deck.size_flags_vertical = Control.SIZE_EXPAND_FILL
	work.add_child(_deck)
	for s: Array in PERKS:
		for id: String in UIData.perks():
			if UIData.perks()[id]["slot"] == s[1]:
				var r := PerkCard.new(id, s[0], s[3])
				r.focus_entered.connect(_try.bind(r))
				r.pressed.connect(learn.bind(r))
				r.focus_exited.connect(_clear_preview.bind(r))
				r.mouse_exited.connect(_clear_preview.bind(r))
				_deck.add_child(r)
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
	var scoped := _shown != "" and _scoped(_shown)
	if (not gun and _tab == "parts") or (not scoped and _tab == "optic"):
		_tab = "guns"
	var perk := _open.begins_with("perk")
	var skin := not perk and _tab in ["skins", "mythic"]
	for pair: Array in _tabs():
		pair[0].chosen = pair[1] == _tab or (pair[1] == "skins" and skin)
		pair[0].visible = not perk and (gun or pair[1] != "parts") and (scoped or pair[1] != "optic")
	_guns_tab.text = "WEAPONS" if gun else "BLADES"
	_perk_head.visible = perk
	for i in PERKS.size():
		_perk_head.get_child(i).chosen = PERKS[i][0] == _open
	for key: String in _shelves:
		_shelves[key].visible = not perk and _tab == "guns" and key == _slot
	_deck.visible = perk
	for r in perks:
		r.visible = r.key == _open
	_parts_row.visible = not perk and _tab == "parts"
	_reticle_box.visible = not perk and _tab == "optic" and scoped
	_skin_grid.visible = skin
	_mythic_row.visible = skin
	_skin_actions.visible = skin
	_skin_line.visible = skin
	_info.visible = not skin
	_mythic_tab.chosen = _tab == "mythic"
	_worn.visible = skin and _tab == "mythic"
	numbers.visible = not _worn.visible

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.pressed or event.echo:
		return
	var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if code == KEY_R:
		if Motion.still():
			stage.turn(Vector2(50, 0))
		else:
			_orbit = 1.0
		get_viewport().set_input_as_handled()
		return
	var n: int = code - KEY_1
	if is_visible_in_tree() and event.pressed and not event.echo and n >= 0 and n < classes.size():
		classes[n].hit()
		use_class(n)
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventJoypadButton and event.pressed):
		return
	var jb: int = (event as InputEventJoypadButton).button_index
	if jb == JOY_BUTTON_Y and _top.visible:
		var tabs: Array = _tabs().filter(func(pair: Array) -> bool: return pair[0].visible).map(func(pair: Array) -> String: return pair[1])
		if tabs.is_empty():
			return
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
		if _orbit > 0:
			stage.turn(Vector2(785.4 * minf(delta, _orbit), 0))
			_orbit -= delta
		if not UIPrefs.static_cosmetics:
			_show_t += delta
			SkinCatalog.feed(stage._model, SkinCatalog.showcase(_show_t))

## A part or a perk in focus, or neither, on the weapon that is on the stage.
func _try(what: Tile) -> void:
	_trying = what
	if _shown == "":
		return
	var id: String = what.id if what is KitCard else _shown
	_preview(id, UIData.skin(id))
	_count()

func _clear_preview(what: Tile) -> void:
	if _trying == what:
		_try(null)

## A weapon on the stage, with its slot open.
func _show(id: String) -> void:
	_trying = null
	_put(id)
	_open = _slot
	_lay()
	refresh()

func _put(id: String) -> void:
	if id == _shown:
		return
	_shown = id
	_slot = UIData.slot_of(id)
	_look_away()
	_dress(UIData.skin(id))

## The skin on the stage. A pack skin goes over the carbon model.
func _dress(skin: String) -> void:
	_preview(_shown, skin)

func _preview(id: String, skin: String) -> void:
	_title.text = UI.weapon_name(id)
	_info.text = "%s     /     %s" % [_slot.to_upper(), UIData.skin_name(skin)] if UIData.weapon_open(id) else "LOCKED     /     " + needs(id)
	if stage._id != id or _skin_line._skin != skin or stage._model == null:
		stage.show_weapon(id, skin if skin in WeaponDB.FINISHES else "carbon")
		if stage._model != null:
			SkinCatalog.apply_skin(stage._model, skin, 1.0)
	_skin_line.show_skin(id, skin)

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
	_kit_name.text = str(c["name"]).to_upper()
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
func _parts(id: String = _shown) -> Dictionary:
	var out: Dictionary = UIData.parts(UIData.class_now(), _slot).duplicate()
	for k: String in out:
		if not UIData.attachment_open(id, str(out[k])):
			out[k] = ""
	return out

## The numbers, with whatever is being tried on.
func _count() -> void:
	var kit := UIData.class_now()
	var id: String = _trying.id if _trying is KitCard else _shown
	var on := _parts(id) if _slot != "melee" else {}
	var known := UIData.class_perks(kit)
	if _trying is PartCard and _slot != "melee":
		on[_trying.slot] = _trying.id
	elif _trying is PerkCard:
		known[0 if _trying.key == "perk1" else 1] = _trying.id
	var reference := {}
	if (_trying != null and not _trying.chosen) or id != kit[_slot]:
		reference = UIData.spec(kit[_slot], UIData.parts(kit, _slot), UIData.class_perks(kit))
	numbers.comparing = not reference.is_empty()
	numbers.show_weapon(id, UIData.stats(id, on, known, reference))
	numbers.spec = UIData.spec(id, on, known)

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
	_lay()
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
	_trying = null
	UIData.tell_class()
	refresh()
	classes[UIData.active_class()].queue_redraw()

func wear(c: Tile) -> void:
	if c.locked or not UIData.skin_open(_shown, c.id):
		return
	if UIData.universal(c.id) and Input.is_key_pressed(KEY_SHIFT):
		UIData.wear_all(c.id)
	else:
		UIData.wear(_shown, c.id)
	refresh()
	_dress(c.id)
	if c.id in WeaponDB.FINISHES:
		finish_changed.emit(c.id)

## The Mythic skin of the weapon on the stage, on all the others as well.
func wear_everywhere() -> void:
	if not _all.locked and UIData.skin_open(_shown, _all.skin):
		UIData.wear_all(_all.skin)
		refresh()

## A trail, a kill effect or a banner goes on, or comes off again.
func put_on(a: ArtCard) -> void:
	if not a.locked:
		UIData.wear_mythic(a.kind, "" if a.chosen else a.id)
		refresh()

func _pick_reticle(b: ReticleCard) -> void:
	if b.locked or not _scoped(_shown):
		return
	UIPrefs.set_reticle(_shown, b.kind)
	for r in _reticles:
		r.chosen = r == b

func _look_through(kind: String) -> void:
	_try(null)
	_scope.reticle = kind
	if not _scope.visible:
		Motion.enter(_scope, 0.0, Vector2.ZERO)
	for c: Control in [stage, _title]:
		Motion.to(c, "modulate:a", 0.10, 0.12)

func _look_away() -> void:
	Motion.leave(_scope)
	for c: Control in [stage, _title]:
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
		glass.hide()
	func _draw() -> void:
		var c: Dictionary = UIData.classes()[index]
		var gun := str(c["primary"])
		var ink := UI.ACCENT if chosen else UI.TEXT
		draw_rect(Rect2(Vector2.ZERO, size), Color(ink, 0.11 if chosen or has_focus() else 0.035))
		draw_rect(Rect2(0, 0, size.x, 3), ink if chosen or has_focus() else UI.LINE)
		UIData.draw_fit(self, "head", Vector2(14, 36), str(c["name"]).to_upper(), 25, ink, size.x - 136)
		var traits := []
		for key: String in ["perk1", "perk2"]:
			traits.append(UIData.perks().get(c.get(key, ""), {}).get("name", "None"))
		UIData.draw_fit(self, "body", Vector2(14, 61), "  ·  ".join(traits), 15, UI.MUTED, size.x - 130)
		PageLoadout.draw_fit(self, UIData.pic(gun, UIData.skin(gun)), Rect2(size.x - 114, 12, 102, size.y - 24))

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
		glass.hide()
		UI.inset(_pic, 159, 14, 12, 14)
	func dress() -> void:
		_pic.weapon = UIData.class_now()[slot]
		_pic.skin = UIData.skin(_pic.weapon)
		queue_redraw()
	func _draw() -> void:
		var y := size.y * 0.5
		UI.rail(self, size, chosen, has_focus())
		UI.draw_text(self, "cond", Vector2(16, y - 10), title, 14, UI.ACCENT if chosen else UI.MUTED)
		UIData.draw_fit(self, "head", Vector2(16, y + 23), UI.weapon_name(_pic.weapon), 26, UI.TEXT, 138)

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
		glass.hide()
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func dress() -> void:
		queue_redraw()
	func _draw() -> void:
		var id := str(UIData.class_now().get(key, ""))
		var y := size.y * 0.5
		UI.rail(self, size, chosen, has_focus(), ink)
		UI.draw_text(self, "cond", Vector2(16, y - 10), title, 14, ink)
		Glyphs.draw_perk(self, id, Rect2(size.x - 79, y - 28, 56, 56), 1.15 if has_focus() else 1.0)
		var p: Dictionary = UIData.perks().get(id, {"name": "None"})
		UI.draw_text(self, "head", Vector2(16, y + 23), str(p["name"]).to_upper(), 26, UI.TEXT)

class KitCard extends Tile:
	var id := ""
	var on_stage := false
	var _pic := SkinPic.new()
	func _init(p_id: String, tall: float) -> void:
		super()
		id = p_id
		glass.hide()
		custom_minimum_size.y = tall
		_pic.weapon = id
		add_child(_pic)
		_pic.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		_pic.offset_left = 16
		_pic.offset_right = 146
		_pic.offset_top = 9
		_pic.offset_bottom = -9
	func dress() -> void:
		_pic.skin = UIData.skin(id)
		queue_redraw()
	func _draw() -> void:
		var y := size.y * 0.5
		_pic.lit = 0.58 if locked else (1.2 if has_focus() else 1.0)
		UI.rail(self, size, chosen, has_focus())
		UIData.draw_fit(self, "head", Vector2(164, y + (1 if locked else 9)), UI.weapon_name(id), 25, UI.MUTED if locked else UI.TEXT, size.x - 216)
		if locked:
			UIData.draw_fit(self, "cond", Vector2(164, y + 21), PageLoadout.needs(id), 14, UI.ACCENT if on_stage else UI.DIM, size.x - 220)
		if chosen or locked:
			Icons.draw(self, "check" if chosen else "lock", Vector2(size.x - 35, y), 18, UI.ACCENT if chosen else UI.DIM)

## A magazine, a laser, or none: what it gives and what it takes, or the kills it asks for.
class PartCard extends Tile:
	var id := "" # "" = none
	var slot := ""
	var weapon := ""
	func _init(p_id: String, p_slot: String) -> void:
		super()
		id = p_id
		slot = p_slot
		custom_minimum_size.y = 82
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
		var effects := str(a.get("desc", "")).split(", ")
		var top := roundf((h - 24.0 - effects.size() * 17.0) * 0.5) + 16.0 # name and effects stand in the middle of the card
		UIData.draw_fit(self, "head", Vector2(84, top), str(a["name"]).to_upper() if id == "laser" else UIData.part_name(id), 21, ink, room - 18)
		var y := top + 21.0
		for effect: String in effects:
			UIData.draw_fit(self, "body", Vector2(84, y), effect, 14, UI.TEXT if chosen or has_focus() else UI.MUTED, room)
			y += 17
		if locked:
			var need := int(a["unlock_kills"])
			var got := UIData.kills(weapon) if weapon != "" else 0
			Icons.draw(self, "lock", Vector2(size.x - 24, top - 6), 13, UI.ACCENT)
			UI.draw_text(self, "cond", Vector2(228, top), "%d / %d KILLS" % [got, need], 13, UI.TEXT)
			draw_rect(Rect2(1, h - 4, size.x - 14, 3), Color(1, 1, 1, 0.12))
			draw_rect(Rect2(1, h - 4, (size.x - 14) * clampf(got / float(need), 0.0, 1.0), 3), UI.TEXT)

class ReticleCard extends Tile:
	var kind := ""
	var title := ""
	func _init(p_kind: String, p_title: String) -> void:
		super()
		kind = p_kind
		title = p_title.to_upper()
		custom_minimum_size.y = 66
		glass.hide()
	func _draw() -> void:
		UI.rail(self, size, chosen, has_focus())
		PageLoadout.draw_glass(self, Vector2(42, 33), 25.0, kind, 0.55 if locked else 1.0)
		UIData.draw_fit(self, "head", Vector2(92, 42), title, 24, UI.MUTED if locked else UI.TEXT, size.x - 145)
		if chosen or locked:
			Icons.draw(self, "check" if chosen else "lock", Vector2(size.x - 38, 33), 19, UI.ACCENT if chosen else UI.DIM)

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
		glass.hide()
		custom_minimum_size.y = 128
	func _draw() -> void:
		var perk: Dictionary = UIData.perks()[id]
		UI.rail(self, size, chosen, has_focus(), ink)
		Glyphs.draw_perk(self, id, Rect2(18, 30, 66, 66), 1.1)
		UI.draw_text(self, "head", Vector2(108, 46), str(perk["name"]).to_upper(), 29, UI.TEXT)
		draw_multiline_string(UI.font("body"), Vector2(108, 76), perk["desc"], HORIZONTAL_ALIGNMENT_LEFT, size.x - 130, 17, 2, UI.MUTED)
		if chosen:
			Icons.draw(self, "check", Vector2(size.x - 38, 37), 18, ink)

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
		custom_minimum_size.y = 54
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		glass.hide()
		_pic.skin = p_id
		_pic.close = true
		add_child(_pic)
		_pic.position = Vector2(10, 10)
		_pic.size = Vector2(34, 34)
	func _draw() -> void:
		var ink := UIData.rarity_color(UIData.rarity_of(id))
		UI.rail(self, size, chosen, has_focus(), ink)
		var title := UIData.skin_name(id)
		var tone := UI.TEXT if not locked else UI.MUTED
		var gap := title.find(" ")
		if gap > 0 and UI.text_w("bold", title, 16) > size.x - 86: # a long name takes two lines, not smaller letters
			UI.draw_text(self, "bold", Vector2(54, 24), title.left(gap), 16, tone)
			UI.draw_text(self, "bold", Vector2(54, 43), title.substr(gap + 1), 16, tone)
		else:
			UIData.draw_fit(self, "bold", Vector2(54, 33), title, 16, tone, size.x - 86)
		if chosen or locked:
			Icons.draw(self, "check" if chosen else "lock", Vector2(size.x - 24, 27), 15, UI.ACCENT if chosen else UI.DIM)

class MythicCard extends SkinCard:
	func _init(p_id: String) -> void:
		super(p_id)
		tooltip_text = "Shift-click to equip on all weapons"

## The skin of the weapon on the stage, for all of them at once.
class AllTile extends Tile:
	var skin := "carbon":
		set(v):
			skin = v
			chosen = UIData.universal(v) and WeaponDB.WEAPONS.keys().all(func(w: String) -> bool: return UIData.skin(w) == v)
			locked = not UIData.universal(v)
	func _init() -> void:
		super()
		custom_minimum_size.y = 50
	func _draw() -> void:
		var ink := UI.ACCENT if chosen else (UI.DIM if locked else UI.TEXT)
		var title := "EQUIPPED" if chosen else "EQUIP"
		UI.draw_text(self, "head", Vector2(0, 33), "%s ALL %d" % [title, WeaponDB.WEAPONS.size()], 21, ink, HORIZONTAL_ALIGNMENT_CENTER, size.x)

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
		var title := "%s   /   %s" % [UIData.skin_name(_skin), rarity.to_upper()]
		UIData.draw_fit(self, "cond", Vector2(0, 22), title, 16, ink, size.x * 0.48)
		if objective != "":
			UIData.draw_fit(self, "cond", Vector2(size.x * 0.5, 22), objective, 15, UI.TEXT, size.x * 0.5, HORIZONTAL_ALIGNMENT_RIGHT)
			PageLoadout.draw_goal(self, Rect2(size.x * 0.5, 31, size.x * 0.5, 3), goal, ink)

class Numbers extends Control:
	var spec := {}
	var comparing := false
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
			queue_redraw()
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
		var col := (size.x - 48) / 3.0
		UI.draw_text(self, "cond", Vector2(0, 17), "VS EQUIPPED" if comparing else "VS BASE", 14, UI.MUTED)
		UI.draw_text(self, "data", Vector2(0, 17), "%d KILLS" % UIData.kills(weapon), 14, UI.DIM, HORIZONTAL_ALIGNMENT_RIGHT, size.x)
		for i in rows.size():
			var r: Dictionary = rows[i]
			var x := (i % 3) * (col + 24)
			var y := 50.0 + (i / 3) * 44.0
			var now := clampf(r["share"], 0, 1)
			var bare := clampf(r["bare"], 0, 1)
			var at := lerpf(_was.get(r["label"], 0.0), now, _t)
			var ink := UI.TEXT if r["better"] == 0 else (UI.GAIN if r["better"] > 0 else UI.LOSS)
			UI.draw_text(self, "cond", Vector2(x, y), str(r["label"]).to_upper(), 14, UI.MUTED)
			var value := str(r["value"]) + ("  " + str(r["gain"]) if r["better"] != 0 else "")
			UIData.draw_fit(self, "data", Vector2(x + 66, y), value, 15, ink, col - 66, HORIZONTAL_ALIGNMENT_RIGHT)
			draw_rect(Rect2(x, y + 8, col, 4), UI.LINE)
			draw_rect(Rect2(x, y + 8, col * at, 4), ink)
			if r["better"] != 0:
				draw_rect(Rect2(x + col * bare - 1, y + 5, 2, 10), UI.TEXT)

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
		PageLoadout.draw_fit(self, UI.weapon_pic(weapon, finish), Rect2(8, 24, size.x - 16, size.y - 56), Color(lit, lit, lit))
		UI.draw_text(self, "head", Vector2(10, size.y - 12), finish.to_upper(), 18, Color(UI.TEXT, 0.55 if locked else 1.0))
		if locked:
			var need := UI.finish_need(weapon, finish)
			var got := UI.mastery_kills(weapon)
			Icons.draw(self, "lock", Vector2(size.x - 22, 14), 13, Color(UI.TEXT, 0.8))
			UI.draw_text(self, "num", Vector2(8, 19), "%d / %d" % [int(got), need], 13, UI.MUTED)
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

## Shop comparison. The notch stays at the carried weapon's value.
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
				draw_rect(Rect2(bx + bw * was, y - 3, bw * (at - was), 6), UI.GAIN)
			elif was > at:
				draw_rect(Rect2(bx + bw * at, y - 3, bw * (was - at), 6), UI.LOSS)
			if was > 0.0:
				draw_rect(Rect2(bx + bw * was - 1, y - 7, 2, 14), Color(UI.TEXT, 0.55))
			for i in range(1, 10):
				draw_rect(Rect2(bx + bw * i / 10.0, y - 3, UI.hair, 6), Color(0.03, 0.034, 0.04, 0.85))
			UI.draw_text(self, "num", Vector2(0, y + 7), str(r[1]).to_upper(), 21, UI.ACCENT if r[3] else UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, size.x)
			y += step
