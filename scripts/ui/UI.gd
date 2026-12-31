class_name UI
extends RefCounted
## WINGSHOT interface kit: one palette, one set of fonts, one Theme and the small builders every screen uses.
## Decree 09 uses cool neutrals, amber for action, and team colours for tactical information.

const INK := Color("#0a0b0d")
const TEXT := Color("#f2efe7")
const MUTED := Color("#b6c0c6")
const DIM := Color("#93a1ac")
const LINE := Color("#d3dfee26")
const LINE_HI := Color("#d3dfee45")
const ACCENT := Color("#ffae2e")
const ACCENT_HI := Color("#ffc562")
const ON_ACCENT := Color("#14100a")
const ATK := Color("#38b6c9")
const DEF := Color("#e8873a")
const DANGER := Color("#ec4a55")
const TILE := Color("#8aa3bd")
const PLATE := Color("#1d252c")
const GAIN := Color("#69d9d4")
const LOSS := Color("#ff8b70")
const EDGE := 64.0
const TOP := 94.0
const FOOT := 64.0
const HUD_PLATE := Color(0.035, 0.039, 0.045, 0.82) # small muted text on it stays readable over white sky

const BASE_H := 900.0
const BASE_W_MIN := 1600.0 # every screen is laid out for this much: a narrower window gets it smaller, with more height
const EASE := 0.16 # seconds: every transition in the interface

const OPERATORS := {"attack": ["veto", "vertigo"], "defense": ["radar", "tundra"]}
const MAPS := [
	{"id": "ribeira", "name": "Ribeira", "modes": ["snd", "ffa"]},
	{"id": "freight", "name": "Drydock", "modes": ["ffa"]},
	{"id": "sandgate", "name": "Kasbah", "modes": ["ffa"]},
	{"id": "aftermath", "name": "Aftermath", "modes": ["snd", "ffa"]},
]
const MOLLY_ACTION := "grenade_frag" # the molly's throw key: the action keeps its old name in project.godot

static var scale: float = 1.0
static var hair := 1.0 # the thinnest line: a whole number of the screen's pixels, so that none falls between two
static var theme: Theme
static var _fonts: Dictionary = {}
static var _files: Dictionary = {}
static var _tex: Dictionary = {}

# ---------- fonts ----------

static func _file(path: String) -> FontFile:
	if not _files.has(path):
		_files[path] = load(path)
	return _files[path]

static func _variation(path: String, axes: Dictionary, spacing: int = 0) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = _file(path)
	var ts := TextServerManager.get_primary_interface()
	var coords := {}
	for k: String in axes:
		coords[ts.name_to_tag(k)] = axes[k]
	fv.variation_opentype = coords
	fv.spacing_glyph = spacing
	return fv

## body: running text. cond: condensed caps for labels. num: numbers (the stencil's sister without the cuts, so they
## read at a glance), digit: its cut for 60 up. brand: the wordmark. stencil: the same narrow stencil for anything large (40 up). head: its cut for 18 to 36.
## data: the small live numbers that are texture, not reading.
static func font(kind: String) -> Font:
	if _fonts.is_empty():
		var archivo := "res://assets/ui/fonts/archivo-latin-var.woff2"
		var stencil := "res://assets/ui/fonts/bigshoulders-stencil-var.ttf"
		_fonts["body"] = _variation(archivo, {"wdth": 90, "wght": 480})
		_fonts["bold"] = _variation(archivo, {"wdth": 86, "wght": 680})
		_fonts["cond"] = _variation(archivo, {"wdth": 76, "wght": 680}, 1)
		var digits := "res://assets/ui/fonts/bigshoulders-var.ttf"
		_fonts["num"] = _variation(digits, {"wght": 780, "opsz": 24}, 1)
		_fonts["digit"] = _variation(digits, {"wght": 780, "opsz": 72}, 1)
		_fonts["brand"] = _variation(stencil, {"wght": 800, "opsz": 72}, 1)
		_fonts["stencil"] = _variation(stencil, {"wght": 780, "opsz": 72}, 1)
		_fonts["head"] = _variation(digits, {"wght": 770, "opsz": 24}, 1)
		_fonts["stencil_sm"] = _fonts["head"]
		_fonts["data"] = _file("res://assets/ui/fonts/b612mono-regular.ttf")
	return _fonts[kind]

## Text stays sharp under the root's scale transform.
## No text smaller than this many real pixels, whatever the screen.
const MIN_TEXT_PX := 10.0
static func fs(size: int) -> int:
	return maxi(size, ceili(MIN_TEXT_PX / scale))

static func set_scale(s: float) -> void:
	scale = s
	hair = maxf(1.0, roundf(s)) / s
	font("body")
	for f: FontFile in _files.values():
		f.oversampling = s
	for m: ShaderMaterial in _surfaces.values():
		m.set_shader_parameter("ui_scale", s)

## The shared material of a surface (assets/ui/<name>.gdshader): glass, slab, shade ...
static var _surfaces: Dictionary = {}
static func surface(name: String) -> ShaderMaterial:
	if not _surfaces.has(name):
		var m := ShaderMaterial.new()
		m.shader = load("res://assets/ui/%s.gdshader" % name)
		m.set_shader_parameter("ui_scale", scale)
		m.set_shader_parameter("moving", 0.0 if UIPrefs.static_cosmetics else 1.0)
		_surfaces[name] = m
	return _surfaces[name]

## A colour for a per-item shader value: given as a Color the engine would turn it linear.
static func raw(c: Color) -> Vector4:
	return Vector4(c.r, c.g, c.b, c.a)

static func tell_surfaces(parameter: String, value: Variant) -> void:
	for m: ShaderMaterial in _surfaces.values():
		m.set_shader_parameter(parameter, value)

static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		var p := "res://assets/ui/tex/%s.png" % name
		_tex[name] = load(p) if ResourceLoader.exists(p) else null
	return _tex[name]

static func icon(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	if not _tex.has(path):
		_tex[path] = load(path)
	return _tex[path]

# ---------- text helpers ----------

## Bot levels the game knows, easiest first. "elite" appears by itself when the bots have it.
static func bot_levels() -> Array:
	var out: Array = []
	for k: String in ["easy", "medium", "hard", "elite"]:
		if BotBrain.SKILL.has(k):
			out.append([k, k.capitalize()])
	return out

## A weapon's or grenade's side-on picture (assets/icons/weapon-<id>.png); null when there is none.
static func weapon_pic(id: String, fin: String = "") -> Texture2D:
	for w: String in [id, WeaponDB.model_of(id)]: # a weapon that still borrows its model borrows the picture too
		var stem := "res://assets/icons/weapon-%s" % ("karambit" if w == "knife" else w)
		for p: String in [stem + "-" + fin + ".png", stem + ".png"]:
			if ResourceLoader.exists(p):
				return icon(p)
	return null

## What the arsenal is made of, in the order it is shown: [category, title].
const CATEGORIES := [["sniper", "Rifles"], ["precision", "Precision"], ["sidearm", "Sidearms"], ["melee", "Blades"], ["utility", "Utility"]]
const THROWABLES := ["molly", "flash", "smoke"] # in the order of their keys: 4, 5, 6

## A weapon's category from the weapon table (sniper, precision, sidearm, melee), "utility" for the throwables.
static func category(id: String) -> String:
	if id in THROWABLES:
		return "utility"
	var w: Dictionary = WeaponDB.WEAPONS.get(id, {})
	return str(w.get("category", "melee" if w.get("slot", "") == "melee" else ("sidearm" if id == WeaponDB.STARTER_WEAPON else "sniper")))

## The ids of a category, in the table's order.
static func arsenal(cat: String) -> Array:
	return THROWABLES if cat == "utility" else WeaponDB.WEAPONS.keys().filter(func(id: String) -> bool: return category(id) == cat)

## The name of anything you can carry or be handed: a weapon, a throwable, the kit, a streak.
static func weapon_name(id: String) -> String:
	return str(WeaponDB.WEAPONS[id]["name"] if WeaponDB.WEAPONS.has(id) else id.trim_prefix("streak_").replace("_", " ")).to_upper()

static func price(id: String) -> int:
	return int(WeaponDB.WEAPONS[id]["cost"]) if WeaponDB.WEAPONS.has(id) else int(WeaponDB.ECONOMY.get(id + "_cost", 0))

## What a player carries in slots 1, 2 and 3; "" = an empty slot.
static func slots(c: Dictionary) -> Array:
	return [str(c.get("primary_weapon", "")), str(c.get("secondary_weapon", "")), LoadoutDB.blade(str(c.get("melee", "knife")))]

## The game out of focus behind a menu.
static func backdrop(dark: float = 0.56) -> ColorRect:
	var r := ColorRect.new()
	r.material = surface("backdrop")
	surface("backdrop").set_shader_parameter("dark", dark)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## The weapon with the most kills behind it; the default rifle until there are any.
static func most_used() -> String:
	var kills: Dictionary = profile().get("kills_by_weapon", {})
	var best := "peregrine"
	for id: String in kills:
		if int(kills[id]) > int(kills.get(best, 0)) and WeaponDB.WEAPONS.has(id):
			best = id
	return best

static func map_pic(id: String) -> Texture2D:
	return icon("res://assets/ui/maps/%s.jpg" % id)

## The finish the player carries on a weapon. The Shrike's lives in its own older setting.
static func finish(id: String) -> String:
	var f: String = GameConfig.shrike_finish if id == "shrike" else str(GameConfig.finishes.get(id, "carbon"))
	return f if f in WeaponDB.FINISHES else "carbon"

static func set_finish(id: String, f: String) -> void:
	UIData.take_off(id)
	if id == "shrike":
		GameConfig.shrike_finish = f
	else:
		GameConfig.finishes[id] = f
	GameConfig.save_settings()

## Free Play: wander the map, endless money, buy anywhere. True while such a match runs.
static func freeplay() -> bool:
	return MatchManager.mode == "freeplay"

## Free for All: a loadout for every life (not One in the Chamber).
static func ffa_loadout() -> bool:
	return MatchManager.mode == "ffa"

## Whether the match plays a mode yet.
static func has_mode(id: String) -> bool:
	return id in MatchManager.MODES

static func has_freeplay() -> bool:
	return has_mode("freeplay")

static func oitc() -> bool:
	return MatchManager.mode == "oitc"

## Every player for themselves: free for all and one in the chamber.
static func solo() -> bool:
	return MatchManager.is_ffa()

## The grenade in the player's hand ("flash", "smoke", "molly"), "" when a weapon is.
static func throwable(s: Dictionary) -> String:
	return str(s.get("throwable", ""))

## The local profile: mastery and career numbers.
static func profile() -> Dictionary:
	return MatchManager.profile

## Kills that unlock each finish, in order.
const FINISH_COLORS := {"carbon": Color("#2c2f33"), "gilt": Color("#c9a24a"), "ember": Color("#b5492c")}
static func mastery_steps(weapon_id: String) -> Array:
	var steps: Variant = WeaponDB.MASTERY.get(weapon_id, WeaponDB.MASTERY.get("default", [["gilt", 100], ["ember", 250]]))
	return steps if steps is Array else [["gilt", 100], ["ember", 250]]

static func mastery_kills(weapon_id: String) -> float:
	var m: Variant = profile().get("mastery", {})
	return float(m.get(weapon_id, 0.0)) if m is Dictionary else 0.0

## Kills a finish asks for while it is still locked, 0 once it is open.
static func finish_need(weapon_id: String, fin: String) -> int:
	if finish_unlocked(weapon_id, fin):
		return 0
	for st: Array in mastery_steps(weapon_id):
		if st[0] == fin:
			return int(st[1])
	return 0

static func finish_unlocked(weapon_id: String, finish: String) -> bool:
	if profile().get("unlock_all", false) or not profile().has("mastery"):
		return true # no profile yet: nothing is taken away
	for st: Array in mastery_steps(weapon_id):
		if st[0] == finish:
			return mastery_kills(weapon_id) >= float(st[1])
	return true

const RETICLES := [["mildot", "Mil-dot"], ["cross", "Fine cross"], ["chevron", "Chevron"], ["post", "German post"]]

static func mode_name(m: String) -> String:
	return {"snd": "Search & Destroy", "ffa": "Free for All", "freeplay": "Freeplay", "oitc": "One in the Chamber"}.get(m, m)

## The last round before the sides swap.
static func half_round() -> int:
	return maxi(1, int(MatchManager.config.get("rounds_to_win", MatchManager.ROUNDS_TO_WIN)) - 1)

static func money(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-$" if v < 0 else "$") + s + out

static func clock(sec: float) -> String:
	var t := maxi(0, ceili(sec))
	return "%d:%02d" % [t / 60, t % 60]

static func team_color(team: String) -> Color:
	return ATK if team == "attack" else (DEF if team == "defense" else TEXT)

static func team_name(team: String) -> String:
	return "STRIKERS" if team == "attack" else ("SENTINELS" if team == "defense" else "FREE FOR ALL")

static var keys: Dictionary = {} # action -> the name of its key, read once; UIPrefs empties it when a key changes

static func action_key(action: String) -> String:
	if not keys.has(action):
		keys[action] = _key_name(action)
	return keys[action]

static func _key_name(action: String) -> String:
	if not InputMap.has_action(action):
		return "?"
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var code: int = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
			return OS.get_keycode_string(code).to_upper()
		if ev is InputEventMouseButton:
			return {1: "LMB", 2: "RMB", 3: "MMB", 4: "WHEEL UP", 5: "WHEEL DOWN"}.get(ev.button_index, "MOUSE %d" % ev.button_index)
	return "UNBOUND"

# ---------- builders ----------

## styles: title, h1, h2, cap (small caps label), body, small, num, big
static func label(text: String, style: String = "body", color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	var spec: Array = {
		"brand": ["brand", 84], "title": ["stencil", 84], "h1": ["stencil", 54], "h2": ["head", 30], "h3": ["head", 24],
		"cap": ["cond", 14], "body": ["body", 16], "small": ["body", 14], "bold": ["bold", 16], "data": ["data", 11],
		"num": ["num", 22], "big": ["num", 44], "huge": ["num", 72],
	}[style]
	l.add_theme_font_override("font", font(spec[0]))
	l.add_theme_font_size_override("font_size", fs(spec[1]))
	if style == "cap" and color == TEXT:
		color = MUTED
	l.add_theme_color_override("font_color", color)
	if style in ["cap", "h3", "h2", "h1", "title", "brand"]:
		l.uppercase = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## A button of glass, or the amber one ("primary": the one main action of a screen).
static func button(text: String, kind: String = "") -> Button:
	return Tile.new(text, kind == "primary")

## A key cap: [ TAB ]
static func kbd(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = &"Kbd"
	var l := label(text, "cap", TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

## "[KEY] what it does" pairs in a row.
static func key_hints(pairs: Array) -> HBoxContainer:
	var row := hbox(8)
	for i in range(0, pairs.size(), 2):
		row.add_child(kbd(pairs[i]))
		var l := label(pairs[i + 1], "cap")
		row.add_child(l)
		if i + 2 < pairs.size():
			row.add_child(spacer(8))
	return row

## Section name and rule
static func header(text: String, color: Color = MUTED) -> HBoxContainer:
	var row := hbox(10)
	row.add_child(label(text, "cap", color))
	var r := ColorRect.new()
	r.color = LINE
	r.custom_minimum_size = Vector2(0, hair)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(r)
	return row

static func hbox(sep: int = 8) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b

static func vbox(sep: int = 8) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b

static func spacer(px: float = 0.0, expand: bool = false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(px, px)
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

## A panel's _process runs only while the panel is on screen. Call it from _ready.
static func only_when_shown(c: Control) -> void:
	c.visibility_changed.connect(func() -> void: c.set_process(c.is_visible_in_tree()))
	c.set_process(c.is_visible_in_tree())

static func fit_scale(at: Vector2) -> float:
	return clampf(minf(at.y / BASE_H, at.x / BASE_W_MIN), 0.5, 4.0)

## Insets in logical units. Used for the menu, pause, shop and loading surface.
static func inset(c: Control, left: float, top: float, right: float, bottom: float) -> void:
	full(c)
	c.offset_left = left
	c.offset_top = top
	c.offset_right = -right
	c.offset_bottom = -bottom

static func eyebrow(title: String, tint: Color = ACCENT) -> HBoxContainer:
	var line := hbox(13)
	var mark := ColorRect.new()
	mark.color = tint
	mark.custom_minimum_size = Vector2(27, 4)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(mark)
	line.add_child(label(title, "cap", tint))
	return line

## A square selection rail, shared by the kit, pause menu and settings.
static func rail(ci: CanvasItem, bounds: Vector2, selected: bool, focused: bool, color: Color = ACCENT) -> void:
	if selected or focused:
		draw_fade(ci, Rect2(Vector2.ZERO, bounds), Color(color, 0.16 if selected else 0.08), false)
		fill(ci, Rect2(0, 0, 4 if selected else 2, bounds.y), color)
	fill(ci, Rect2(0, bounds.y - hair, bounds.x, hair), Color(color, 0.26) if selected else LINE)

static func full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c

# ---------- drawing helpers (for controls that paint themselves) ----------

static func draw_ticks(ci: CanvasItem, r: Rect2, color: Color, len: float = 8.0, w: float = 1.5) -> void:
	var a := r.position
	var b := r.end
	for p: Array in [[a, 1, 1], [Vector2(b.x, a.y), -1, 1], [b, -1, -1], [Vector2(a.x, b.y), 1, -1]]:
		var o: Vector2 = p[0]
		line(ci, o, o + Vector2(len * p[1], 0), color, w)
		line(ci, o, o + Vector2(0, len * p[2]), color, w)

# ---- drawing that batches. A HUD part calls ink_begin(self) at the top of _draw and ink_end() at the bottom:
# its flat shapes go out first as they come, then its icons, then its text grouped by font and size (a letter
# belongs on top of its diamond), so each
# group is one draw call instead of one per change of kind.
static var _ink: CanvasItem
static var _ink_text: Dictionary = {} # font and size -> its lines of text
static var _ink_pics: Array = []

static var draw_cost: Dictionary = {} # part -> microseconds since last cleared; only while a measuring tool asks
static var draw_timed := false
static var _ink_t0 := 0

static func ink_begin(ci: CanvasItem) -> void:
	if draw_timed:
		_ink_t0 = Time.get_ticks_usec()
	_ink = ci
	_ink_text.clear()
	_ink_pics.clear()

static func ink_on(ci: CanvasItem) -> bool:
	return _ink == ci

static func ink_pic(tex: Texture2D, r: Rect2, region: Rect2, color: Color) -> void:
	_ink_pics.append([tex, r, region, color])

static func ink_end() -> void:
	var ci := _ink
	_ink = null
	if ci == null:
		return
	for p: Array in _ink_pics:
		ci.draw_texture_rect_region(p[0], p[1], p[2], p[3])
	for group: Array in _ink_text.values():
		for t: Array in group:
			ci.draw_string(t[0], t[1], t[2], t[3], t[4], t[5], t[6])
	if draw_timed:
		var part := str(ci.get_script().get_global_name()) if ci.get_script().get_global_name() != &"" else str(ci.name)
		draw_cost[part] = int(draw_cost.get(part, 0)) + Time.get_ticks_usec() - _ink_t0

static func _string(ci: CanvasItem, kind: String, pos: Vector2, text: String, size: int, color: Color, align: int, width: float) -> void:
	if _ink == ci:
		var k := kind.hash() + size
		var t := [font(kind), pos, text, align, width, fs(size), color]
		if _ink_text.has(k):
			_ink_text[k].append(t)
		else:
			_ink_text[k] = [t]
	else:
		ci.draw_string(font(kind), pos, text, align, width, fs(size), color)

static func draw_text(ci: CanvasItem, kind: String, pos: Vector2, text: String, size: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	_string(ci, kind, pos, text, size, color, align, width)

## A number in even cells, so a counting one does not shiver. `align` as for draw_text, inside `width`.
static func draw_num(ci: CanvasItem, kind: String, pos: Vector2, text: String, size: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = 0.0) -> void:
	var cell := text_w(kind, "0", size)
	var wide := num_w(kind, text, size)
	var x := pos.x + (width - wide if align == HORIZONTAL_ALIGNMENT_RIGHT else ((width - wide) * 0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 0.0))
	for ch in text:
		var own := text_w(kind, ch, size)
		var w := cell if ch.is_valid_int() else own
		_string(ci, kind, Vector2(x + (w - own) * 0.5, pos.y), ch, size, color, HORIZONTAL_ALIGNMENT_LEFT, -1.0)
		x += w

static func num_w(kind: String, text: String, size: int) -> float:
	var w := 0.0
	for ch in text:
		w += text_w(kind, "0" if ch.is_valid_int() else ch, size)
	return w

static func text_w(kind: String, text: String, size: int) -> float:
	return font(kind).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs(size)).x

## The plain field you type in: a pale inset, no frame until it has the focus.
static func dress_field(edit: LineEdit, size: int, pad: int) -> void:
	edit.add_theme_font_override("font", font("body"))
	edit.add_theme_font_size_override("font_size", size)
	edit.add_theme_color_override("font_color", TEXT)
	edit.add_theme_color_override("font_placeholder_color", MUTED)
	for st: String in ["normal", "focus", "read_only"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.09 if st == "focus" else 0.05)
		sb.border_color = Color(ACCENT, 0.8) if st == "focus" else Color(1, 1, 1, 0.12)
		sb.set_border_width_all(1)
		sb.content_margin_left = pad
		sb.content_margin_right = pad
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		edit.add_theme_stylebox_override(st, sb)

## A text cut to a width, with three dots where it goes on. For lists, where every line has to stay the same size.
static func cut(kind: String, text: String, size: int, width: float) -> String:
	if text_w(kind, text, size) <= width:
		return text
	while text != "" and text_w(kind, text + "...", size) > width:
		text = text.left(-1).strip_edges(false)
	return text + "..."

## Shadowed text for anything that sits directly on the 3D picture.
static func draw_text_sh(ci: CanvasItem, kind: String, pos: Vector2, text: String, size: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	_string(ci, kind, pos + Vector2(0, 1.2), text, size, Color(0, 0, 0, 0.7 * color.a), align, width)
	_string(ci, kind, pos, text, size, color, align, width)

## A dark strip that fades out at both ends, for text and marks that sit straight on the 3D picture.
static func draw_strip(ci: CanvasItem, r: Rect2, a: float = 1.0) -> void:
	Icons.put(ci, "strip", r, Color(HUD_PLATE, HUD_PLATE.a * a))

## A patch that is solid at one side and gone at the other: solid at the right, or at the left; or at the bottom.
static func draw_fade(ci: CanvasItem, r: Rect2, col: Color, to_right: bool) -> void:
	Icons.put(ci, "fade", r, col, not to_right)

static func draw_fade_up(ci: CanvasItem, r: Rect2, col: Color) -> void:
	Icons.put(ci, "rise", r, col)

## A flat box. Inside ink_begin and ink_end it comes from the icon sheet, so shapes and icons are one draw call and
## stay in the order they were painted.
static func fill(ci: CanvasItem, r: Rect2, color: Color) -> void:
	if _ink == ci:
		Icons.put(ci, "px", r, color)
	else:
		ci.draw_rect(r, color)

## A hairline frame made of four flat rectangles (an unfilled draw_rect is a polygon and never batches).
static func outline(ci: CanvasItem, r: Rect2, color: Color, w: float = hair) -> void:
	fill(ci, Rect2(r.position.x, r.position.y, r.size.x, w), color)
	fill(ci, Rect2(r.position.x, r.end.y - w, r.size.x, w), color)
	fill(ci, Rect2(r.position.x, r.position.y + w, w, r.size.y - w * 2.0), color)
	fill(ci, Rect2(r.end.x - w, r.position.y + w, w, r.size.y - w * 2.0), color)

## A line; level and upright ones are drawn as flat rectangles so they batch with the plates.
static func line(ci: CanvasItem, a: Vector2, b: Vector2, color: Color, w: float = hair, aa: bool = false) -> void:
	if is_equal_approx(a.y, b.y):
		fill(ci, Rect2(minf(a.x, b.x), a.y - w * 0.5, absf(b.x - a.x), w), color)
	elif is_equal_approx(a.x, b.x):
		fill(ci, Rect2(a.x - w * 0.5, minf(a.y, b.y), w, absf(b.y - a.y)), color)
	else:
		ci.draw_line(a, b, color, w, aa)

# ---------- theme ----------

static func make_theme() -> Theme:
	if theme != null:
		return theme
	var t := Theme.new()
	t.default_font = font("body")
	t.default_font_size = 15

	var cap := StyleBoxFlat.new() # a key
	cap.bg_color = Color(1, 1, 1, 0.08)
	cap.border_color = LINE_HI
	cap.set_border_width_all(1)
	cap.content_margin_left = 6; cap.content_margin_right = 6
	cap.content_margin_top = 1; cap.content_margin_bottom = 1
	t.set_type_variation("Kbd", "PanelContainer")
	t.set_stylebox("panel", "Kbd", cap)

	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", DIM)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", Color(ACCENT, 0.4))

	# Scroll bars: a hairline
	for sb_name: String in ["VScrollBar", "HScrollBar"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Color(1, 1, 1, 0.04)
		track.content_margin_left = 2; track.content_margin_right = 2
		track.content_margin_top = 2; track.content_margin_bottom = 2
		var grab := StyleBoxFlat.new()
		grab.bg_color = LINE_HI
		t.set_stylebox("scroll", sb_name, track)
		t.set_stylebox("grabber", sb_name, grab)
		t.set_stylebox("grabber_highlight", sb_name, grab)
		t.set_stylebox("grabber_pressed", sb_name, grab)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	t.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())

	t.set_color("font_color", "Label", TEXT)
	t.set_constant("line_spacing", "Label", 2)
	theme = t
	return t

## A rifle against the other rifles, from the weapon table: [label, value, share of the best, is the best].
static func rifle_stats(id: String) -> Array:
	var w := WeaponDB.get_spec(id)
	var rows: Array = []
	var pool := arsenal("sniper") + arsenal("precision") # a rifle against the rifles, anything else against every gun
	if not id in pool:
		pool += arsenal("sidearm") + arsenal("melee")
	# key, label, lower is better, how to write it
	for d: Array in [["ads_time", "Scope", true, "%.2fs"], ["cycle_time", "Cycle", true, "%.2fs"], ["reload_time", "Reload", true, "%.1fs"], ["mag_size", "Mag", false, "%d"],
			["damage_body", "Body", false, "%d"], ["move_speed_mult", "Move", false, "%d%%"], ["ads_fov", "Zoom", true, "%.1fx"], ["wall_penetration", "Wallbang", false, "%.1f m"]]:
		if not w.has(d[0]):
			continue
		var val := float(w[d[0]])
		var best := val
		for other: String in pool:
			var o := float(WeaponDB.get_spec(other).get(d[0], val))
			best = minf(best, o) if d[2] else maxf(best, o)
		var share := (best / val if d[2] else val / best) if val > 0.0 and best > 0.0 else 0.0
		var shown := val
		match d[0]:
			"move_speed_mult": shown = val * 100.0
			"ads_fov": shown = 75.0 / val
		var txt := "None" if d[0] == "wall_penetration" and val <= 0.0 else (str(d[3]) % (int(round(shown)) if "%d" in str(d[3]) else shown))
		rows.append([d[1], txt, share, val > 0.0 and is_equal_approx(val, best)])
	if w.has("falloff"): # the body damage above holds this far
		rows.insert(5, ["Range", "%d m" % int(w["falloff"]["body"][0]), w["falloff"]["body"][0] / 50.0, false])
	if w.has("charged"): # the same for a shot that was held
		var held := float(w["charged"]["damage_body"])
		rows.insert(5, ["Charged", str(int(held)), held * rows[4][2] / float(w["damage_body"]), false])
	return rows
