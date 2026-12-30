class_name MainMenu
extends Control
## The front end. Home: the operator you chose, a short list with one amber slab under the focus, and a card with what
## the focused item holds. Every item opens a page and the list folds into a row of tabs. The keyboard alone is enough:
## arrows and Enter, Q and E from page to page, F deploys, Esc comes back.

signal deploy(mode: String, map_id: String)
signal finish_changed(finish: String)
signal operator_changed(side: String, id: String)

const PAGES := [["play", "Play"], ["loadout", "Loadout"], ["packs", "Packs"], ["career", "Career"], ["settings", "Settings"]]
const UNDER := {"lobby": "play", "multiplayer": "play", "operators": "loadout", "credits": "settings"}
const SECTIONS := {"play": "Match", "multiplayer": "Servers", "loadout": "Classes", "operators": "Operators", "settings": "Options", "credits": "Credits"}
const EDGE := 64.0 # the free border of every screen

var beacon: LanBeacon
var view := Backstage.new() # the command post: one room behind the whole menu

var play := PagePlay.new()
var operators := PageOperators.new()
var loadout := PageLoadout.new()
var packs := PagePacks.new()
var career := PageCareer.new()
var multi := PageMulti.new()
var lobby := LobbyRoom.new()
var settings := SettingsPanel.new()
var account := AccountModal.new()
var update_modal := UpdateModal.new()

var _view := ""
var _back_to := "" # the page Esc leads to instead of home
var _pending_lobby_mode := ""
var _pending_lobby_map := ""
var _barred := false # the account window came by itself: after it the list has the focus
var _career: Dictionary # the one that is on the screen
var _backdrop: TextureRect
var _shade: ColorRect
var _copy: BackBufferCopy
var _flat: Control
var _slab: Slab
var _home: Control
var _brand: Control
var _nav: Dictionary = {}
var _card: HomeCard
var _plate := AccountPill.new(true) # at home, and the small one beside the tabs
var _chip := AccountPill.new(false)
var _tag: OperatorTag
var _frame: Control
var _header_shade := ColorRect.new()
var _tabs: Dictionary = {}
var _area: Control
var _pages: Dictionary = {}
var _hints: HBoxContainer
var _sections: Dictionary = {}
var _soft := 0.0: # 0 = the scene as it is, 1 = far out of focus and dark behind a page
	set(v):
		_soft = v
		var m := _shade.material as ShaderMaterial
		m.set_shader_parameter("soft", v)
		m.set_shader_parameter("all_dark", v * 0.80)

func _ready() -> void:
	UI.full(self)
	_backdrop = TextureRect.new()
	_backdrop.texture = UI.icon("res://assets/ui/keyart.jpg")
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	UI.full(_backdrop)
	add_child(view)
	_shade = ColorRect.new()
	_shade.material = UI.surface("shade")
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	UI.full(_shade)
	_copy = BackBufferCopy.new() # behind a page the glass must see the scene as the shade left it
	_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_copy.visible = false
	add_child(_copy)
	_flat = Control.new()
	_flat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flat)
	UI.full(_flat)
	_flat.position = Vector2.ZERO
	_slab = Slab.new()
	_flat.add_child(_slab)
	beacon = LanBeacon.new()
	add_child(beacon)
	_build_home()
	_build_frame()
	_build_foot()
	account.required = _accounts_required()
	add_child(account)
	add_child(update_modal)
	Boot.update_available.connect(_on_update_available)
	# Repeated tiles keep the glass highlight for focus. Other screens share the original material.
	for tile: Tile in find_children("*", "Tile", true, false):
		if tile.glass != null:
			tile.glass.idle_opacity = 0.32
	account.closed.connect(_account_closed)
	if UIData.account() != null:
		UIData.account().connect("sync_finished", func(_ok: bool, _msg: String) -> void:
			if not account.is_open:
				_look_again())
		UIData.account().connect("auth_changed", _on_auth)
	visibility_changed.connect(func() -> void:
		get_viewport().disable_3d = is_visible_in_tree() # the room is a world of its own: the town is not drawn behind it
		if is_visible_in_tree():
			_bar()
		else:
			view.put(null))
	for i in 2: # drawn once all the same: its first picture takes a second, and here nobody waits for it
		await get_tree().process_frame
	get_viewport().disable_3d = is_visible_in_tree()

# ---------- home ----------

func _build_home() -> void:
	_home = Control.new()
	_home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flat.add_child(_home)
	UI.full(_home)
	_tag = OperatorTag.new()
	_home.add_child(_tag)
	UI.full(_tag)
	_brand = Brand.new()
	_home.add_child(_brand)
	_brand.position = Vector2(EDGE, 42)
	_brand.size = Vector2(486, 126)
	var list := UI.vbox(8)
	_home.add_child(list)
	list.position = Vector2(EDGE, 260)
	for n: Array in PAGES:
		_nav_item(list, n[0], n[1], true, open_view.bind(n[0]))
	list.add_child(UI.spacer(12))
	_nav_item(list, "quit", "Quit", false, func() -> void: get_tree().quit())
	_home.add_child(_plate)
	_plate.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_plate.offset_left = -EDGE - 376
	_plate.offset_right = -EDGE
	_plate.offset_top = 40
	_plate.offset_bottom = 116
	_plate.pressed.connect(open_account)
	_plate.focus_entered.connect(func() -> void:
		Motion.to(_slab, "modulate:a", 0.0, 0.1) # it belongs to the list
		_card.show_for("career"))
	_card = HomeCard.new()
	_card.menu = self
	_home.add_child(_card)
	_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_card.offset_left = -EDGE - 358
	_card.offset_right = -EDGE
	_card.offset_top = -78 - 192
	_card.offset_bottom = -78

func _nav_item(list: Control, id: String, title: String, big: bool, act: Callable) -> void:
	var b := NavItem.new(title, big, 404)
	b.pressed.connect(act)
	b.focus_entered.connect(func() -> void:
		b.value = _holds(id)
		_slab.go(b)
		Motion.to(_slab, "modulate:a", 1.0, 0.08)
		_card.show_for(id))
	list.add_child(b)
	_nav[id] = b

## What a menu item holds right now, in a word or two.
func _holds(id: String) -> String:
	match id:
		"loadout": return str(UIData.class_now()["name"]).to_upper()
		"packs":
			var n := PagePacks.waiting()
			return str(n) if n > 0 else ""
		"career":
			var r := UIData.level()
			return "%s %d" % [str(r["title"]).to_upper(), r["level"]]
		"settings": return GameConfig.graphics_quality.to_upper()
	return ""

## The eagle and the name, and under them a measuring line with where the town lies.
class Brand extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _draw() -> void:
		draw_texture_rect(UI.icon("res://assets/ui/eagle.png"), Rect2(-6, 0, 96, 89.6), false)
		UI.draw_text(self, "brand", Vector2(106, 80), "WINGSHOT", 94, UI.TEXT)
		var y := 108.0
		draw_rect(Rect2(0, y, size.x, UI.hair), UI.LINE_HI)
		for i in 25:
			var x := size.x * i / 24.0
			draw_rect(Rect2(x, y, UI.hair, 7 if i % 6 == 0 else 3), Color(UI.TEXT, 0.5 if i % 6 == 0 else 0.25))
		UI.draw_text(self, "data", Vector2(0, y + 21), "41.1406 N   008.6110 W", 10, Color(UI.TEXT, 0.42))
		UI.draw_text(self, "data", Vector2(0, y + 21), "RIBEIRA", 10, Color(UI.TEXT, 0.42), HORIZONTAL_ALIGNMENT_RIGHT, size.x)

## The account at a glance: who, the level, and how it stands with the cloud. A press opens it.
class AccountPill extends Tile:
	const COMPACT := Vector2(268, 48)
	var wide := false
	var _key := ""
	var _acc := 1.0
	func _init(p_wide: bool) -> void:
		super()
		wide = p_wide
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _ready() -> void:
		super()
		UI.only_when_shown(self)
		visibility_changed.connect(queue_redraw)
	func _process(delta: float) -> void: # the account answers when it likes
		_acc += delta
		if _acc < 0.4:
			return
		_acc = 0.0
		var k := "%s %s %d" % [UIData.player_name(), UIData.sync_state()[0], int(UIData.level()["xp"])]
		if k != _key:
			_key = k
			queue_redraw()
	func _draw() -> void:
		var l := UIData.level()
		var tint: Color = Badges.TIERS[l["tier"]][2]
		var inside := UIData.signed_in()
		var name := UIData.player_name().to_upper()
		var state := UIData.sync_state()
		if wide:
			_large(l, tint, inside, name, state)
		else:
			_small(l, tint, inside, name, state)
	func _large(l: Dictionary, tint: Color, inside: bool, name: String, state: Array) -> void:
		var w := size.x
		Badges.draw_tier(self, l["tier"], Vector2(40, 38), 27)
		var say: String = state[0] if inside else "SIGN IN"
		var ink: Color = state[1] if inside else UI.ACCENT
		var sw := UI.text_w("head", say, 21)
		UI.draw_text(self, "head", Vector2(0, 33), say, 21, ink, HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
		if inside:
			draw_circle(Vector2(w - 32 - sw, 26), 4.5, ink)
		UIData.draw_fit(self, "head", Vector2(78, 34), name, 27, UI.TEXT, w - 78 - sw - 42)
		UI.draw_text(self, "cond", Vector2(79, 55), "LVL %d" % int(l["level"]), 15, tint)
		var x := 79.0 + UI.text_w("cond", "LVL %d" % int(l["level"]), 15) + 12
		if int(l["prestige"]) > 0:
			Glyphs.draw(self, "star", Vector2(x + 6, 49), 13, UI.ACCENT)
			UI.draw_num(self, "num", Vector2(x + 15, 55), str(int(l["prestige"])), 16, UI.ACCENT)
		UI.draw_text(self, "num", Vector2(0, 55), "%d / %d" % [int(l["into"]), int(l["need"])], 15, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
		draw_rect(Rect2(79, 62, w - 99, 3), Color(1, 1, 1, 0.14))
		draw_rect(Rect2(79, 62, (w - 99) * UIData.level_share(l), 3), UI.ACCENT)
	func _small(l: Dictionary, tint: Color, inside: bool, name: String, state: Array) -> void:
		var h := size.y
		var lvl := "LVL %d" % int(l["level"])
		var lw := UI.text_w("cond", lvl, 15) + 18
		var box := Rect2(10, h * 0.5 - 14, lw, 28)
		draw_rect(box, Color(tint, 0.14))
		UI.draw_text(self, "cond", Vector2(box.position.x, h * 0.5 + 5.5), lvl, 15, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, lw)
		var x := box.end.x + 12
		if not inside:
			Glyphs.draw(self, "user", Vector2(x + 9, h * 0.5), 18, UI.ACCENT)
			UI.draw_text(self, "head", Vector2(x + 28, h * 0.5 + 8), "SIGN IN", 23, UI.ACCENT if has_focus() else UI.TEXT)
			return
		UIData.draw_fit(self, "head", Vector2(x, 23), name, 21, UI.TEXT, size.x - x - 12)
		draw_circle(Vector2(x + 5, 35), 3.5, state[1])
		UI.draw_text(self, "cond", Vector2(x + 15, 40), state[0], 13, state[1])

## Callsign beside the operator, clear of the face.
class OperatorTag extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var at := Vector2(size.x * 0.72, size.y * 0.24)
		draw_rect(Rect2(at.x - 16, at.y - 8, 6, 6), UI.ATK)
		UI.draw_text_sh(self, "head", at + Vector2(0, 5), UIMap.operator_callsign(str(UIPrefs.operators["attack"])), 26, UI.TEXT)
		UI.draw_text_sh(self, "cond", at + Vector2(0, 25), UI.team_name("attack"), 14, UI.ATK)

## What the focused menu item holds, at a glance.
class HomeCard extends Control:
	var menu: MainMenu
	var id := ""
	var glass: Glass
	var go: Tile
	var _guns: Array[SkinPic] = [SkinPic.new(), SkinPic.new()] # the class's rifle and sidearm, as they look now
	var _t := 1.0:
		set(v):
			_t = v
			for g in _guns:
				g.modulate.a = clampf(v * 1.6 - 0.4, 0.0, 1.0)
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _ready() -> void:
		glass = Glass.make(0, 0.74, 22.0)
		glass.show_behind_parent = true
		add_child(glass)
		UI.full(glass)
		go = Tile.new("Deploy", true)
		go.focus_mode = Control.FOCUS_NONE
		go.add_theme_font_size_override("font_size", 28)
		add_child(go)
		go.pressed.connect(func() -> void: menu._quick_start())
		go.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		go.offset_left = 14
		go.offset_right = -14
		go.offset_top = -69
		go.offset_bottom = -12
		for i in 2:
			add_child(_guns[i])
			_guns[i].set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
			_guns[i].anchor_left = i
			_guns[i].offset_left = [24, -156][i]
			_guns[i].offset_right = -24
			_guns[i].offset_top = [12, 88][i]
			_guns[i].offset_bottom = [86, 126][i]
			_guns[i].lit = [1.15, 0.95][i]
	func show_for(p_id: String) -> void:
		if p_id == id:
			return
		id = p_id
		go.visible = id == "play"
		if id == "play":
			go.text = "FIND LOBBY" if menu.play.is_online() else "DEPLOY"
		for i in 2:
			_guns[i].visible = id == "loadout"
			_guns[i].weapon = UIData.class_now()[["primary", "secondary"][i]]
			_guns[i].skin = UIData.skin(_guns[i].weapon)
		modulate.a = 0.0 if id == "quit" else 1.0
		if Motion.still():
			_t = 1.0
			return
		glass.assemble()
		_t = 0.0
		Motion.tween(self, "card").tween_property(self, "_t", 1.0, 0.22)
	func _title(big: String, small: String, y: float) -> void:
		UIData.draw_fit(self, "stencil", Vector2(18, y), Motion.scramble(big, _t), 34, UI.TEXT, size.x - 36)
		UIData.draw_fit(self, "cond", Vector2(20, y + 22), small, 15, UI.TEXT, size.x - 40)
	func _draw() -> void:
		var w := size.x
		var a := clampf(_t * 1.6 - 0.4, 0.0, 1.0)
		match id:
			"play":
				var pr := Rect2(2, 2, w - 4, 124)
				if menu.play.is_online():
					var count := UI.MAPS.size()
					var gap := 2.0
					var pw := (pr.size.x - gap * float(count - 1)) / float(count)
					draw_rect(pr, Color(0.018, 0.021, 0.026, a))
					for i in count:
						PagePlay.draw_cover(self, UI.map_pic(UI.MAPS[i]["id"]), Rect2(pr.position.x + float(i) * (pw + gap), pr.position.y, pw, pr.size.y), Color(0.86, 0.86, 0.86, a), Vector2(0.5, 0.45))
					UI.draw_fade_up(self, pr, Color(0.022, 0.025, 0.03, a))
					_title(UI.mode_name(menu.play.mode).to_upper(), "ONLINE LOBBY   ·   VOTE MAP", 88)
				else:
					PagePlay.draw_cover(self, UI.map_pic(menu.play.map_id), pr, Color(0.9, 0.9, 0.9, a))
					UI.draw_fade_up(self, pr, Color(0.022, 0.025, 0.03, a))
					_title(UI.mode_name(menu.play.mode).to_upper(), UIMap.of(menu.play.map_id).title.to_upper() + ("   ·   SOLO" if menu.play.mode != "freeplay" else ""), 88)
			"loadout":
				var c := UIData.class_now()
				_title(str(c["name"]).to_upper(), "%s   %s   %s" % [UIData.gun_name(c["primary"]), UIData.gun_name(c["secondary"]), UIData.gun_name(c["melee"])], 152)
			"packs":
				var x := 14.0
				var each := (w - 28.0) / UIData.pack_tiers().size()
				for tier: String in UIData.pack_tiers():
					var n := UIData.pack_count(tier)
					Glyphs.draw_pack(self, tier, Rect2(x + 6, 18, each - 12, 84), (1.1 if n > 0 else 0.45) * a)
					UI.draw_num(self, "digit", Vector2(x, 141), str(int(n * _t)), 42, Color(UI.TEXT if n > 0 else UI.DIM, a), HORIZONTAL_ALIGNMENT_CENTER, each)
					UI.draw_text(self, "cond", Vector2(x, 167), str(UIData.pack_tiers()[tier]["name"]).to_upper().trim_suffix(" PACK"), 15, Color(UI.MUTED, a), HORIZONTAL_ALIGNMENT_CENTER, each)
					x += each
			"career":
				var rank := UIData.level()
				Badges.draw_tier(self, rank["tier"], Vector2(w * 0.5, 54), 40, a)
				_title("%s %d" % [str(rank["title"]).to_upper(), rank["level"]], "%d / %d" % [int(rank["into"]), int(rank["need"])], 132)
				var bw := w - 40.0
				draw_rect(Rect2(20, 169, bw, 4), Color(1, 1, 1, 0.14))
				draw_rect(Rect2(20, 169, bw * UIData.level_share(rank) * _t, 4), UI.TEXT)
			"settings":
				var y := 35.0
				for row: Array in [["QUALITY", GameConfig.graphics_quality.to_upper()], ["VIEW", "%d" % int(GameConfig.base_fov)],
						["SENSITIVITY", "%.2f" % (GameConfig.mouse_sensitivity * 1000.0)], ["VOLUME", "%d" % int(round(GameConfig.master_volume * 100.0))]]:
					UI.draw_text(self, "cond", Vector2(20, y), row[0], 16, Color(UI.MUTED, a))
					UI.draw_text(self, "head", Vector2(20, y + 3), Motion.scramble(row[1], _t), 28, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 40)
					y += 42

# ---------- the frame round a page ----------

func _build_frame() -> void:
	_frame = Control.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flat.add_child(_frame)
	UI.full(_frame)
	_frame.visible = false
	_header_shade.color = Color(UI.INK, 0.72)
	_header_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flat.add_child(_header_shade)
	_flat.move_child(_header_shade, 0)
	_header_shade.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_header_shade.offset_bottom = 90
	_header_shade.visible = false
	var bar := UI.hbox(4)
	_frame.add_child(bar)
	bar.position = Vector2(EDGE, 34)
	var mark := TextureRect.new()
	mark.texture = UI.icon("res://assets/ui/eagle.png")
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.custom_minimum_size = Vector2(52, 44)
	mark.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(mark)
	bar.add_child(UI.spacer(10))
	bar.add_child(UI.kbd("Q"))
	bar.add_child(UI.spacer(2))
	for n: Array in PAGES:
		var t := Tab.new(n[1])
		t.pressed.connect(open_view.bind(n[0]))
		bar.add_child(t)
		_tabs[n[0]] = t
	bar.add_child(UI.spacer(18))
	bar.add_child(UI.kbd("E"))
	var sections := UI.hbox(8)
	_frame.add_child(sections)
	sections.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	sections.offset_right = -EDGE - AccountPill.COMPACT.x - 36
	sections.offset_left = sections.offset_right - 360
	sections.offset_top = 34
	sections.offset_bottom = 78
	sections.alignment = BoxContainer.ALIGNMENT_END
	for id: String in SECTIONS:
		var tab := Tile.SubTab.new(SECTIONS[id])
		tab.pressed.connect(open_view.bind(id))
		sections.add_child(tab)
		_sections[id] = tab
	_frame.add_child(_chip)
	_chip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_chip.offset_left = -EDGE - AccountPill.COMPACT.x
	_chip.offset_right = -EDGE
	_chip.offset_top = 32
	_chip.offset_bottom = 32 + AccountPill.COMPACT.y
	_chip.pressed.connect(open_account)
	_area = Control.new()
	_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_area)
	UI.full(_area)
	_area.offset_left = EDGE
	_area.offset_right = -EDGE
	_area.offset_top = 104
	_area.offset_bottom = -74
	operators.view = view
	operators.operator_changed.connect(func(side: String, id: String) -> void: operator_changed.emit(side, id))
	loadout.finish_changed.connect(func(f: String) -> void: finish_changed.emit(f))
	play.deploy.connect(_deploy)
	play.find_lobby.connect(_find_lobby)
	multi.beacon = beacon
	multi.chosen = play
	multi.lobby.connect(open_view.bind("lobby"))
	beacon.found_changed.connect(multi.fill)
	lobby.chosen = play
	lobby.loadout.connect(func() -> void:
		open_view("loadout")
		_back_to = "lobby")
	NetManager.joined_host.connect(func() -> void: # in: where the others wait
		play.set_busy(false)
		var want_m := _pending_lobby_mode
		var want_map := _pending_lobby_map
		_pending_lobby_mode = ""
		_pending_lobby_map = ""
		if is_visible_in_tree() and _view in ["multiplayer", "play", ""] and not MatchManager.active:
			open_view("lobby")
			if want_m != "":
				NetManager.call("send_lobby_config", want_m, want_map))
	NetManager.connection_lost.connect(func(_r: String) -> void:
		_pending_lobby_mode = ""
		_pending_lobby_map = "")
	NetManager.version_mismatch.connect(func(v: String) -> void:
		_pending_lobby_mode = ""
		_pending_lobby_map = ""
		Boot.flag_update(v))
	_pages = {"play": play, "operators": operators, "loadout": loadout, "packs": packs, "career": career, "multiplayer": multi, "lobby": lobby, "settings": settings, "credits": Credits.new()}
	for page: Control in _pages.values():
		page.visible = false
		_area.add_child(page)
		UI.full(page)

class Tab extends Button:
	var seat := Control.new() # where the slab lies: a little beyond the word, for its stripes
	var _pad := StyleBoxEmpty.new()
	var on := false:
		set(v): # here and not while drawing: a redraw asked for during a draw is dropped
			on = v
			_pad.content_margin_left = 16 if on else 28 # the chosen word makes room for the slab's stripes
			_pad.content_margin_right = 40 if on else 28
			for st: String in ["font_color", "font_pressed_color", "font_hover_color"]:
				add_theme_color_override(st, UI.ON_ACCENT if on else Color(UI.TEXT, 1.0 if st == "font_hover_color" else 0.72))
	func _init(title: String) -> void:
		on = false
		text = title.to_upper()
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = Vector2(0, 44)
		add_theme_font_override("font", UI.font("head"))
		add_theme_font_size_override("font_size", 25)
		for st: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(st, _pad)
		seat.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(seat)
		UI.full(seat)
		seat.offset_right = 12
		pressed.connect(func() -> void: AudioManager.play_2d("ui_tab", -8.0))

# ---------- the line at the foot ----------

func _build_foot() -> void:
	_hints = UI.hbox(8)
	_flat.add_child(_hints)
	_hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_hints.offset_left = EDGE
	_hints.offset_top = -50
	var foot := Foot.new()
	_flat.add_child(foot)
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	foot.offset_left = -EDGE - 520
	foot.offset_right = -EDGE
	foot.offset_top = -52
	foot.offset_bottom = -30

func _tell(pairs: Array) -> void:
	for ch in _hints.get_children():
		ch.queue_free()
	_hints.add_child(UI.key_hints(pairs))

## The clock and the version: small and dim.
class Foot extends Control:
	var _acc := 1.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _ready() -> void:
		UI.only_when_shown(self)
	func _process(delta: float) -> void:
		_acc += delta
		if _acc >= 1.0:
			_acc = 0.0
			queue_redraw()
	func _draw() -> void:
		UI.draw_text(self, "cond", Vector2(0, 15), "%s     %s" % [Time.get_time_string_from_system().left(5), Boot.version()], 14, Color(UI.TEXT, 0.42), HORIZONTAL_ALIGNMENT_RIGHT, size.x)

# ---------- moving about ----------

## A lobby of this machine alone ends as its page is left: it would start a match by itself, over whatever is open by then.
func _leave_lobby() -> void:
	if _view != "lobby" and _back_to != "lobby" and not NetManager.is_hosting and not NetManager.is_connected_client and MatchManager.lobby_state["status"] == "countdown":
		MatchManager.stop_match()

func open_home() -> void:
	_leave_lobby.call_deferred() # (whoever opens the menu may go on to the lobby at once)
	var from: String = UNDER.get(_view, _view)
	_career = MatchManager.profile
	_view = ""
	_header_shade.visible = false
	_back_to = ""
	Motion.leave(_frame, Vector2(0, -14))
	beacon.listen(false)
	_post().show_home(UIPrefs.operators["attack"], "attack")
	_blur(false)
	Motion.enter(_home, 0.0, Vector2.ZERO)
	Motion.enter(_brand, 0.0, Vector2(-26, 0))
	var i := 0
	for id: String in _nav:
		Motion.enter(_nav[id], 0.03 + 0.02 * i, Vector2(-34, 0))
		i += 1
	Motion.enter(_plate, 0.08, Vector2(26, 0))
	_card.id = ""
	Motion.enter(_card, 0.10, Vector2(26, 0))
	_tag.queue_redraw()
	_plate.queue_redraw()
	_tell(["↑↓", "Move", "ENTER", "Choose", "F", "Deploy"])
	_settle.call_deferred(from if from != "" else "play")
	_bar()

## The list has its places only after a layout pass: then the slab goes under the item.
func _settle(id: String) -> void:
	await get_tree().process_frame
	if _view == "" and is_visible_in_tree():
		var item: NavItem = _nav[id]
		_card.show_for(id)
		_slab.go(item, true)
		if account.is_open or update_modal.is_open: # the keys are its own
			return
		item.grab_focus()
		_slab.land()

func open_view(id: String) -> void:
	if _bar() or id == _view:
		return
	_leave_lobby.call_deferred()
	var from := _view
	var step := Vector2(0, 16)
	if from == "":
		Motion.leave(_home, Vector2(-46, 0))
		Motion.enter(_frame, 0.0, Vector2(0, -16))
	else:
		step = Vector2(28 if _index(id) > _index(from) else -28, 0)
	for k: String in _pages:
		if k != id:
			var other: Control = _pages[k]
			Motion.stop(other, "modulate:a")
			Motion.stop(other, "offset_transform_position")
			other.visible = false
	_career = MatchManager.profile
	_view = id
	_header_shade.visible = id == "operators"
	# A visit to Operators from the lobby's loadout must keep the return trip.
	if id == "lobby":
		_back_to = "multiplayer"
	elif id not in ["loadout", "operators"] or from not in ["loadout", "operators"]:
		_back_to = ""
	for k: String in _sections:
		var tab: Tile.SubTab = _sections[k]
		tab.visible = id != "lobby" and UNDER.get(k, k) == UNDER.get(id, id)
		tab.chosen = k == id
	for k: String in _tabs:
		(_tabs[k] as Tab).on = k == UNDER.get(id, id)
	var page: Control = _pages[id]
	Motion.enter(page, 0.04, step)
	AudioManager.play_2d("ui_open", -10.0)
	beacon.listen(id == "multiplayer")
	_tell({"play": ["ESC", "Back", "F", "Deploy"], "operators": ["ESC", "Back", "ENTER", "Select", "DRAG", "Turn"], "loadout": ["ESC", "Back", "1-5", "Class", "ENTER", "Equip", "DRAG", "Turn"],
		"packs": ["ESC", "Back", "ENTER", "Open"]}.get(id, ["ESC", "Back"]))
	if id == "operators":
		_blur(false)
	else:
		_post().show_home(UIPrefs.operators["attack"], "attack")
		_blur(true)
	if page.has_method("open"):
		page.call("open")
	elif page == settings:
		settings.play_in()
		settings.first_focus().grab_focus.call_deferred()
	_mark.call_deferred(id)

func _mark(id: String) -> void:
	await get_tree().process_frame
	if _view == id:
		Motion.to(_slab, "modulate:a", 1.0, 0.08)
		_slab.go((_tabs[UNDER.get(id, id)] as Tab).seat)

func _index(id: String) -> int:
	for i in PAGES.size():
		if PAGES[i][0] == UNDER.get(id, id):
			return i
	return 0

## The command post, made when it is first asked for and again after another graphics level.
func _post() -> PostStage:
	if view.stage == null or view.stage.low != (GameConfig.graphics_quality == "low"):
		view.put(PostStage.new())
	view.stage.still = true # MenuStage otherwise tracks the cursor. Explicit operator turns still work.
	return view.stage

## Behind a page the room is far out of focus and dark; once it is, it stands still and costs nothing.
func _blur(on: bool) -> void:
	_copy.visible = on
	view.resting = false
	var tw := Motion.to(self, "_soft", 1.0 if on else 0.0, 0.25)
	if on:
		tw.tween_callback(func() -> void: view.resting = true).set_delay(0.6)

func back() -> bool:
	if _view == "":
		return false
	AudioManager.play_2d("ui_back", -10.0)
	if _view in UNDER and _view != "lobby":
		open_view(UNDER[_view])
	elif _back_to != "":
		open_view(_back_to)
	else:
		open_home()
	return true

## Nobody plays without an account. Tests and servers have no screen, and none to sign in with.
func _accounts_required() -> bool:
	return DisplayServer.get_name() != "headless" and UIData.account() != null

## True while an update is required or an account is required and nobody is signed in.
func _bar() -> bool:
	if update_modal.holds():
		if not update_modal.is_open:
			_flat.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
			update_modal.open_for(Boot.latest_version)
		return true
	if not account.holds():
		return false
	if not account.is_open:
		_barred = true
		open_account()
	return true

func _on_update_available(_latest: String) -> void:
	if is_visible_in_tree():
		if "lobby" in [_view, _back_to]:
			open_home()
		_bar()

func _on_auth(inside: bool, _who: String) -> void:
	if inside or not account.required or not is_visible_in_tree():
		return
	if "lobby" in [_view, _back_to]:
		open_home() # a lobby of this machine alone would start its match behind the window
	_bar()

## Over the page that is open; until it closes, the keys are its own.
func open_account() -> void:
	_flat.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	account.open()

func _account_closed() -> void:
	_flat.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_look_again()
	var pill := _plate if _view == "" else _chip
	pill.queue_redraw()
	if _barred and _view == "":
		_settle.call_deferred("play")
	else:
		pill.grab_focus.call_deferred()
	_barred = false

## The account may have brought another career: what is open shows that one.
func _look_again() -> void:
	if is_same(_career, MatchManager.profile) or not is_visible_in_tree():
		return
	_career = MatchManager.profile
	if _view == "":
		_post().show_home(UIPrefs.operators["attack"], "attack")
		var shown := _card.id
		_card.id = ""
		_card.show_for(shown)
	elif _pages[_view].has_method("open"):
		_pages[_view].call("open")

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or update_modal.is_open:
		return
	if event.is_action_pressed("ui_cancel"):
		if back():
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		var jb: int = (event as InputEventJoypadButton).button_index
		if _view != "" and jb in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			open_view(PAGES[posmod(_index(_view) + (1 if jb == JOY_BUTTON_RIGHT_SHOULDER else -1), PAGES.size())][0])
			get_viewport().set_input_as_handled()
		elif jb == JOY_BUTTON_X and _view in ["", "play"]:
			get_viewport().set_input_as_handled()
			_quick_start()
		elif jb == JOY_BUTTON_BACK:
			open_account()
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if _view != "" and key in [KEY_Q, KEY_E]:
			open_view(PAGES[posmod(_index(_view) + (1 if key == KEY_E else -1), PAGES.size())][0])
			get_viewport().set_input_as_handled()
		elif key == KEY_F and _view in ["", "play"]:
			get_viewport().set_input_as_handled()
			_quick_start()

func _find_lobby(want_mode: String, want_map: String) -> void:
	if _bar():
		return
	if NetManager.is_connected_client:
		open_view("lobby")
		return
	if want_mode == "freeplay" or NetManager.is_hosting:
		_deploy()
		return
	if GameConfig.player_name.strip_edges() == "":
		var fallback := UIData.player_name()
		GameConfig.player_name = fallback if fallback != "" else "Operator"
		GameConfig.save_settings()
	var acc := UIData.account()
	if DisplayServer.get_name() == "headless" or acc == null or not acc.has_method("fetch_servers"):
		if MatchManager.get("lobby_state") is Dictionary:
			MatchManager.call("enter_lobby", want_mode, want_map)
		open_view("lobby")
		return
	play.set_busy(true)
	acc.call("fetch_servers", func(servers: Array) -> void:
		play.set_busy(false)
		if _bar(): # signed out while it was looking
			return
		var best: Dictionary = {}
		var best_score := -1
		var best_empty := false
		for s: Variant in servers:
			if not (s is Dictionary):
				continue
			var humans := int(s.get("humans", 0))
			var cap := int(s.get("max_players", 15))
			var ver := str(s.get("version", ""))
			if ver != "" and Boot.newer(ver, Boot.version()):
				Boot.flag_update(ver)
				return
			if humans >= cap or (ver != "" and ver != NetManager.version):
				continue
			var same_mode := str(s.get("mode", "")) == want_mode
			var empty_wait := humans == 0 and str(s.get("status", "")) == "waiting"
			var score := -1
			if same_mode:
				score = 2000 + humans * 10 + (1 if want_map != "" and str(s.get("map", "")) == want_map else 0)
			elif empty_wait:
				score = 1000
			if score > best_score:
				best_score = score
				best = s
				best_empty = empty_wait
		if not best.is_empty():
			if best_empty:
				_pending_lobby_mode = want_mode
				_pending_lobby_map = want_map
			else:
				_pending_lobby_mode = ""
				_pending_lobby_map = ""
			NetManager.join_game(str(best.get("address", "")), int(best.get("port", NetManager.DEFAULT_PORT)))
		else:
			if MatchManager.get("lobby_state") is Dictionary:
				MatchManager.call("enter_lobby", want_mode, want_map)
			open_view("lobby"))

func _quick_start() -> void:
	if play.is_online():
		_find_lobby(play.mode, "")
	else:
		_deploy()

## Free Play's choices ride along in the match settings, for the match code to read.
func _deploy() -> void:
	if _bar():
		return
	if NetManager.is_connected_client: # the host starts the match
		open_view("lobby")
		return
	if play.mode == "freeplay":
		MatchManager.config["freeplay_bots"] = play.bots
		MatchManager.config["freeplay_bot_count"] = play.bot_count if play.bots != "none" else 0
	deploy.emit(play.mode, play.map_id)

# ---------- credits ----------

## What the game is made with, in pairs.
class Credits extends Control:
	const ROWS := [["ANNOUNCER", "MAJOR", ""], ["VOICES", "ENGLISH   PORTUGUÊS", ""], ["ENGINE", "GODOT", "MIT"],
		["TYPE", "BIG SHOULDERS   ARCHIVO   B612 MONO", "OFL"], ["OBJECTS", "POLY HAVEN   AMBIENTCG", "CC0"], ["SOUND", "BIGSOUNDBANK   PDSOUNDS", "CC0"]]
	var _t := 1.0:
		set(v):
			_t = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func open() -> void:
		_t = 0.0
		Motion.tween(self, "t").tween_property(self, "_t", 1.0, 0.1 if Motion.still() else 0.4)
	func _draw() -> void:
		var bird := UI.icon("res://assets/ui/eagle.png")
		var bw := minf(size.x * 0.52, size.y * bird.get_width() / bird.get_height())
		draw_texture_rect(bird, Rect2(size.x - bw, 0, bw, bw * bird.get_height() / bird.get_width()), false, Color(1, 1, 1, 0.09))
		UI.draw_text(self, "brand", Vector2(0, 136), "WINGSHOT", 150, UI.TEXT)
		var y := 196.0
		for i in ROWS.size():
			var k := clampf(_t * 2.2 - i * 0.2, 0.0, 1.0)
			draw_rect(Rect2(0, y, 860.0 * k, UI.hair), UI.LINE_HI)
			UI.draw_text(self, "cond", Vector2(0, y + 50), ROWS[i][0], 17, Color(UI.MUTED, k))
			UI.draw_text(self, "head", Vector2(180, y + 54), Motion.scramble(ROWS[i][1], k), 32, Color(UI.TEXT, k))
			UI.draw_text(self, "cond", Vector2(0, y + 50), ROWS[i][2], 17, Color(UI.MUTED, k), HORIZONTAL_ALIGNMENT_RIGHT, 860)
			y += 78.0
