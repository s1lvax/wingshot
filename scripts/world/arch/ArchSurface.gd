class_name ArchSurface
extends RefCounted
## The layers every surface is made of (one texture set each) and what twenty years of nobody did to each:
## which layer shows where the top one has gone, how much has gone, how damp it is.

const TEX := "res://assets/textures/world/%s_%s.jpg"
# tile: metres one copy covers. tint: 0 natural, 1 paint, 2 glazed pigment. Others: see world_surface.gdshader.
const LAYERS := {
	"plaster": {"tile": 2.6, "tint": 1, "macro": 1.0, "anti": 1, "dirt": 1.0, "wsize": 2.4},
	"stone": {"tile": 2.2, "tint": 0, "macro": 0.6, "dirt": 0.8},
	"granite": {"tile": 2.4, "tint": 0, "macro": 0.6, "dirt": 0.8},
	"granite_slab": {"tile": 1.8, "tint": 0, "macro": 0.7, "anti": 1, "dirt": 0.8, "crack": 1.0},
	"cobble": {"tile": 2.0, "tint": 0, "macro": 0.8, "dirt": 0.5, "crack": 0.35},
	"asphalt": {"tile": 2.6, "tint": 0, "macro": 0.9, "anti": 1, "dirt": 0.5, "crack": 1.0},
	"sand": {"tile": 3.2, "tint": 0, "macro": 0.8, "anti": 1, "dirt": 0.3},
	"wood": {"tile": 1.5, "tint": 1, "macro": 0.5, "dirt": 0.8, "wsize": 0.5, "wgrain": 5.0},
	"wood_painted": {"tile": 1.8, "tint": 1, "macro": 0.4, "dirt": 0.8, "wsize": 0.35, "wgrain": 6.0},
	"cloth": {"tile": 0.6, "tint": 1, "macro": 0.5, "dirt": 0.4},
	"brick": {"tile": 3.0, "tint": 0, "macro": 0.6, "dirt": 0.8},
	"concrete": {"tile": 3.0, "tint": 1, "macro": 0.9, "anti": 1, "dirt": 0.9, "wsize": 1.6},
	"metal": {"tile": 1.2, "tint": 1, "metal": 0.3, "macro": 0.4, "anti": 1, "dirt": 0.6, "wsize": 0.7, "wgrain": 2.5},
	"metal_tread": {"tile": 0.6, "tint": 1, "metal": 0.5, "macro": 0.5, "dirt": 0.5, "wsize": 0.6},
	"rooftile": {"tile": 2.5, "tint": 0, "macro": 0.8, "dirt": 0.0},
	"terracotta": {"tile": 2.08, "tint": 0, "macro": 0.7, "dirt": 0.5, "crack": 0.5, "wtiles": 8.0},
	"calcada": {"tile": 3.2, "tint": 0, "macro": 0.7, "dirt": 0.4, "crack": 0.3},
	"calcada_dark": {"tile": 3.2, "tint": 0, "macro": 0.5, "dirt": 0.3, "crack": 0.3},
	"calcada_wave": {"tile": 3.2, "tint": 0, "macro": 0.7, "dirt": 0.4, "crack": 0.3},
	"calcada_fan": {"tile": 3.2, "tint": 0, "macro": 0.7, "dirt": 0.4, "crack": 0.3},
	"azulejo_star": {"tile": 1.12, "tint": 2, "macro": 0.45, "dirt": 0.8, "wtiles": 8.0, "glaze": 0.5},
	"azulejo_flower": {"tile": 1.12, "tint": 2, "macro": 0.45, "dirt": 0.8, "wtiles": 8.0, "glaze": 0.5},
	"azulejo_diamond": {"tile": 1.12, "tint": 2, "macro": 0.45, "dirt": 0.8, "wtiles": 8.0, "glaze": 0.5},
	"azulejo_facet": {"tile": 1.12, "tint": 2, "macro": 0.45, "dirt": 0.8, "wtiles": 8.0, "glaze": 0.5},
	"azulejo_petal": {"tile": 1.12, "tint": 2, "macro": 0.45, "dirt": 0.8, "wtiles": 8.0, "glaze": 0.5},
	"azulejo_point": {"tile": 1.12, "tint": 2, "macro": 0.45, "dirt": 0.8, "wtiles": 8.0, "glaze": 0.5},
	"azulejo_knot": {"tile": 1.12, "tint": 2, "macro": 0.45, "dirt": 0.8, "wtiles": 8.0, "glaze": 0.5},
	"azulejo_run": {"tile": 2.24, "tint": 2, "macro": 0.3, "dirt": 0.35, "wtiles": 16.0, "glaze": 1.0},
	# the wall-run lanes: the same small tile with its ground glazed pale blue, so the lane reads at a glance
	"azulejo_band": {"tex": "azulejo_point", "tile": 1.12, "tint": 3, "macro": 0.3, "dirt": 0.5, "wtiles": 8.0, "glaze": 0.6},
	# one-of-a-kind pictures, each fitted to its piece of wall (tile = its width in metres): see ArchStories.gd
	"story_caravelas": {"tile": 3.92, "tint": 2, "macro": 0.15, "dirt": 0.35, "wtiles": 28.0, "glaze": 0.5},
	"story_relogio": {"tile": 1.12, "tint": 2, "macro": 0.3, "dirt": 0.6, "wtiles": 8.0, "glaze": 0.5},
	"story_placa": {"tile": 0.9, "tint": 0, "macro": 0.2, "dirt": 0.5},
	"story_avisos": {"tile": 1.8, "tint": 0, "macro": 0.2, "dirt": 0.3},
	"story_estatua": {"tile": 0.8, "tint": 0, "macro": 0.2, "dirt": 0.4, "metal": 0.5},
	"tilefloor": {"tile": 1.6, "tint": 0, "macro": 0.7, "dirt": 0.9, "crack": 0.5, "wtiles": 8.0},
	"hazard": {"tile": 2.0, "tint": 0, "macro": 0.5, "dirt": 0.5, "crack": 0.7, "wsize": 0.5},
	"louvre": {"tile": 0.96, "tint": 1, "macro": 0.3, "dirt": 0.6, "wsize": 0.45, "wgrain": 2.0},
	"door": {"tile": 1.0, "tint": 1, "macro": 0.3, "dirt": 0.5, "wsize": 0.3, "wgrain": 5.0},
	"rust": {"tile": 1.6, "tint": 0, "metal": 0.1, "macro": 0.6, "anti": 1, "dirt": 0.4},
	"rubble": {"tile": 2.2, "tint": 0, "macro": 0.7, "anti": 1, "dirt": 0.3},
	"grass": {"tile": 2.4, "tint": 0, "macro": 0.9, "anti": 1, "dirt": 0.0},
	"earth": {"tile": 2.6, "tint": 0, "macro": 0.8, "anti": 1, "dirt": 0.0},
	"planks_old": {"tile": 1.6, "tint": 0, "macro": 0.5, "dirt": 0.6},
	"shutter": {"tile": 1.5, "tint": 0, "metal": 0.15, "macro": 0.4, "dirt": 0.5},
	"corrugated": {"tile": 1.2, "tint": 1, "metal": 0.35, "macro": 0.5, "dirt": 0.5, "wsize": 0.9, "wgrain": 3.0},
	"cracked": {"tile": 3.4, "tint": 1, "macro": 0.9, "dirt": 0.8, "crack": 0.6, "wsize": 1.6},
}
# Seen from arm's length: [grain (detail_<name>.png, tools/gen_world_detail.py), metres it covers, its strength,
# factor on the picture's roughness, shine (SPECULAR), factor on the picture's relief, how thick the layer breaks off].
# Chalk is dull, glaze is sharp, steel is between: the pictures alone keep all of them near the middle.
const FINISH := {
	"plaster": ["plaster", 0.62, 0.95, 1.03, 0.28, 1.35, 1.0],
	"stone": ["stone", 0.55, 0.5, 0.93, 0.4, 1.15, 1.0],
	"granite": ["stone", 0.5, 0.45, 0.86, 0.45, 1.1, 1.0],
	"granite_slab": ["stone", 0.5, 0.55, 0.8, 0.45, 1.7, 1.0],
	"cobble": ["stone", 0.45, 0.6, 0.86, 0.45, 1.4, 1.0],
	"asphalt": ["stone", 0.4, 0.85, 1.08, 0.4, 1.4, 1.0],
	"sand": ["stone", 0.6, 0.4, 1.0, 0.25, 1.1, 1.0],
	"wood": ["plaster", 0.45, 0.4, 1.0, 0.35, 1.5, 0.4],
	"wood_painted": ["plaster", 0.5, 0.4, 1.0, 0.45, 1.2, 0.35],
	"cloth": ["plaster", 0.35, 0.2, 1.35, 0.2, 1.4, 0.3],
	"brick": ["stone", 0.6, 0.6, 1.6, 0.32, 1.7, 1.0],
	"concrete": ["stone", 0.62, 0.6, 1.5, 0.38, 2.2, 0.9],
	"cracked": ["stone", 0.62, 0.6, 1.12, 0.4, 1.4, 0.9],
	"metal": ["metal", 0.6, 0.35, 0.86, 0.5, 2.0, 0.3],
	"metal_tread": ["metal", 0.5, 0.5, 0.78, 0.5, 1.4, 0.3],
	"corrugated": ["metal", 0.6, 0.4, 0.74, 0.5, 1.0, 0.3],
	"shutter": ["metal", 0.6, 0.4, 0.85, 0.5, 1.2, 0.3],
	"rust": ["metal", 0.45, 0.9, 1.05, 0.4, 2.0, 0.3],
	"hazard": ["stone", 0.6, 0.55, 1.15, 0.4, 1.4, 0.25],
	"rooftile": ["stone", 0.5, 0.45, 0.95, 0.4, 1.0, 1.0],
	"terracotta": ["stone", 0.5, 0.35, 0.85, 0.45, 1.5, 1.0],
	"tilefloor": ["ceramic", 0.45, 0.8, 0.66, 0.5, 1.6, 1.0],
	"calcada": ["stone", 0.42, 0.45, 0.88, 0.5, 1.15, 1.0],
	"azulejo": ["ceramic", 0.42, 1.0, 0.75, 0.55, 1.4, 1.0],
	"louvre": ["plaster", 0.5, 0.35, 1.0, 0.45, 1.2, 0.35],
	"door": ["plaster", 0.5, 0.4, 1.0, 0.45, 1.2, 0.35],
	"rubble": ["stone", 0.55, 0.7, 1.0, 0.35, 1.3, 1.0],
	"grass": ["stone", 0.5, 0.2, 1.3, 0.2, 1.0, 1.0],
	"earth": ["stone", 0.55, 0.45, 1.0, 0.25, 1.1, 1.0],
	"planks_old": ["plaster", 0.5, 0.5, 1.0, 0.3, 1.4, 1.0],
	"story_caravelas": ["ceramic", 0.42, 0.7, 0.8, 0.5, 1.0, 1.0],
	"story_relogio": ["ceramic", 0.42, 0.7, 0.8, 0.5, 1.0, 1.0],
}
const NO_FINISH := ["stone", 0.5, 0.0, 1.0, 0.5, 1.0, 1.0]   # the one-off pictures with writing on them
const PAINTABLE := ["plaster", "azulejo", "cloth", "wood", "metal", "concrete"]
const PULLED := ["stone", "sand", "cobble", "asphalt"]

var water_level := -100.0
var arid := false   # a desert map: dust and brown runs, but nothing green on the walls
var detail := 1.0   # the `detail` of every material: see set_detail()
var contact: Dictionary = {}   # tex, min, inv: ArchMesher.contact_volume()
var _shader: Shader = preload("res://shaders/world_surface.gdshader")
var _mats: Dictionary = {}
var _tex: Dictionary = {}
var _skins: Dictionary = {}

static func hash01(s: String, salt: int = 0) -> float:
	return float((s + "#" + str(salt)).hash() & 0xffffff) / 16777216.0

static func rng(seed_text: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_text.hash()
	return r

## Paint after twenty summers: paler, greyer, and never so dark that a player is lost against it.
static func faded(c: Color, fade: float = 0.3) -> Color:
	var h := c.h
	var s := c.s
	# HSL lightness from the colour, the browser version's way
	var hi := maxf(c.r, maxf(c.g, c.b))
	var lo := minf(c.r, minf(c.g, c.b))
	var l := (hi + lo) * 0.5
	var sat := 0.0 if (hi - lo) < 0.0001 else (hi - lo) / maxf(0.0001, 1.0 - absf(2.0 * l - 1.0))
	sat *= 1.0 - fade
	l = l + (0.62 - l) * fade * 0.6
	if l < 0.3:
		l = 0.3 + (l - 0.3) * 0.35
	var ch := (1.0 - absf(2.0 * l - 1.0)) * sat
	var out := Color.from_hsv(h, 1.0, 1.0)
	var m := l - ch * 0.5
	if s <= 0.0001:
		return Color(l, l, l)
	return Color(out.r * ch + m, out.g * ch + m, out.b * ch + m)

func tex(layer: String, part: String) -> Texture2D:
	var p := TEX % [layer, part]
	if not _tex.has(p):
		_tex[p] = load(p) if ResourceLoader.exists(p) else null
	return _tex[p]

## A layer's finish. Kinds of one thing (calcada_fan, azulejo_star) share the finish of the first word.
static func finish(layer: String) -> Array:
	return FINISH.get(layer, FINISH.get(layer.get_slice("_", 0), NO_FINISH))

static func grain(family: String) -> Texture2D:
	return load("res://assets/textures/world/detail_%s.png" % family)

## Grain, broken lips and crack walls on every surface already made and still to be made: 0 off, 1 out to 15 m.
func set_detail(amount: float) -> void:
	detail = amount
	for m: Material in _mats.values():
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("detail", amount)

func material(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	var parts := key.split("|")
	var a: String = parts[0]
	var b: String = parts[1]
	if a == "glass" or a == "void":
		# old window glass (vertex colour: how dusty the pane is) and the dark of a room seen through a hole
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		if a == "glass":
			sm.roughness = 0.3
			sm.metallic = 0.0
			sm.metallic_specular = 0.35
		else:
			sm.roughness = 1.0
			sm.metallic_specular = 0.0
		_mats[key] = sm
		return sm
	var d: Dictionary = LAYERS.get(a, LAYERS["concrete"])
	var m := ShaderMaterial.new()
	m.shader = _shader
	var pic := str(d.get("tex", a))
	m.set_shader_parameter("albedo_a", tex(pic, "albedo"))
	m.set_shader_parameter("normal_a", tex(pic, "normal"))
	m.set_shader_parameter("orm_a", tex(pic, "orm"))
	if b != "":
		m.set_shader_parameter("albedo_b", tex(b, "albedo"))
		m.set_shader_parameter("normal_b", tex(b, "normal"))
		m.set_shader_parameter("orm_b", tex(b, "orm"))
		m.set_shader_parameter("tile_b", float((LAYERS[b] as Dictionary)["tile"]))
		m.set_shader_parameter("has_under", 1.0)
	var fa := finish(a)
	var fb := finish(b) if b != "" else fa
	m.set_shader_parameter("detail", detail)
	m.set_shader_parameter("detail_a", grain(fa[0]))
	m.set_shader_parameter("detail_b", grain(fb[0]))
	m.set_shader_parameter("detail_tile", Vector2(fa[1], fb[1]))
	m.set_shader_parameter("detail_gain", Vector2(fa[2], fb[2]))
	m.set_shader_parameter("rough_gain", Vector2(fa[3], fb[3]))
	m.set_shader_parameter("shine", Vector2(fa[4], fb[4]))
	m.set_shader_parameter("normal_gain", Vector2(fa[5], fb[5]))
	m.set_shader_parameter("relief", fa[6])
	if not contact.is_empty():
		m.set_shader_parameter("contact", contact["tex"])
		m.set_shader_parameter("contact_min", contact["min"])
		m.set_shader_parameter("contact_inv", contact["inv"])
	m.set_shader_parameter("moss_tex", tex("moss", "albedo"))
	m.set_shader_parameter("masks", load("res://assets/textures/world/decay_masks.png"))
	m.set_shader_parameter("tile_a", float(d["tile"]))
	m.set_shader_parameter("tint_mode", int(d["tint"]))
	m.set_shader_parameter("macro", float(d.get("macro", 0.5)))
	m.set_shader_parameter("anti_tile", float(d.get("anti", 0)))
	m.set_shader_parameter("dirt", float(d.get("dirt", 0.5)))
	m.set_shader_parameter("crack", float(d.get("crack", 0.0)))
	m.set_shader_parameter("wear_size", float(d.get("wsize", 1.5)))
	m.set_shader_parameter("wear_grain", float(d.get("wgrain", 1.0)))
	m.set_shader_parameter("wear_tiles", float(d.get("wtiles", 0.0)))
	m.set_shader_parameter("metal", float(d.get("metal", 0.0)))
	m.set_shader_parameter("glaze", float(d.get("glaze", 0.0)))
	m.set_shader_parameter("water_level", water_level)
	_mats[key] = m
	return m

## A layer in the state the years have left it in. `h` (0..1) varies it from one thing to the next.
## opts: wear, damp, under, dry.
func skin(layer: String, tint: Color, h: float, opts: Dictionary = {}) -> ArchSkin:
	var under := ""
	var wear := 0.0
	var damp := 0.4
	match layer:
		"plaster":
			under = "brick" if h < 0.68 else "stone"
			wear = 0.34 + 0.3 * fmod(h * 7.3, 1.0)
			damp = 0.55
		"azulejo_star", "azulejo_flower", "azulejo_diamond", "azulejo_facet", "azulejo_petal", "azulejo_point", "azulejo_knot":
			under = "brick" if fmod(h * 3.3, 1.0) < 0.4 else "concrete"
			wear = 0.42 + 0.26 * fmod(h * 5.1, 1.0)
			damp = 0.3
		"azulejo_run":
			under = "concrete"
			wear = 0.1
			damp = 0.2
		"metal", "metal_tread", "corrugated":
			under = "rust"
			wear = 0.4 + 0.35 * fmod(h * 3.7, 1.0)
			damp = 0.15
		"wood_painted", "louvre", "door":
			under = "planks_old"
			wear = 0.4 + 0.35 * fmod(h * 9.1, 1.0)
			damp = 0.3
		"hazard":
			under = "cracked"
			wear = 0.5
		"tilefloor", "terracotta":
			under = "concrete"
			wear = 0.1 + 0.2 * h
			damp = 0.35
		"wood":
			damp = 0.35
		"cloth":
			damp = 0.25
		"sand":
			damp = 0.0
		"concrete", "cracked":
			damp = 0.55
		"rooftile":
			damp = 0.7
		"stone", "granite", "granite_slab", "brick":
			damp = 0.6
		"cobble", "calcada", "calcada_dark", "calcada_wave", "calcada_fan", "asphalt":
			damp = 0.55
		_:
			damp = 0.3
	under = str(opts.get("under", under))
	wear = float(opts.get("wear", wear))
	damp = 0.0 if arid else float(opts.get("damp", damp))
	var dry := float(opts.get("dry", 0.0))
	var id := "%s|%s|%s|%.2f|%.2f|%.2f|%.2f" % [layer, under, tint.to_html(false), wear, damp, h, dry]
	if _skins.has(id):
		return _skins[id]
	var s := ArchSkin.new()
	s.layer = layer
	s.key = layer + "|" + under
	var lin := tint.srgb_to_linear()
	s.color = Color(lin.r, lin.g, lin.b, wear if under != "" else 0.0)
	s.damp = damp
	s.seed = h
	s.dry = dry
	_skins[id] = s
	return s

## A plain-coloured special finish: "glass" (panes) or "void" (the dark behind a broken window).
func flat(kind: String, c: Color) -> ArchSkin:
	var id := kind + c.to_html(false)
	if _skins.has(id):
		return _skins[id]
	var s := ArchSkin.new()
	s.layer = kind
	s.key = kind + "|"
	s.color = c.srgb_to_linear()
	_skins[id] = s
	return s

## The layer that draws a look on a face: masonry on a wall is paving stones on the ground.
static func layer_for_look(look: String, facing: int) -> String:  # facing: 0 top, 1 side, 2 bottom
	match look:
		"stone": return "stone" if facing == 1 else "granite_slab"
		"cobble": return "granite" if facing == 1 else "cobble"
		"asphalt": return "concrete" if facing == 1 else "asphalt"
		"water": return "concrete"
		"granite": return "granite" if facing == 1 else "granite_slab"
		"calcada": return "granite_slab" if facing == 1 else "calcada"
		"azulejo": return "azulejo_star" if facing == 1 else "granite_slab"
		"brick": return "brick" if facing == 1 else "cracked"
		"concrete": return "cracked" if facing == 0 else "concrete"
		"metal": return "metal_tread" if facing == 0 else "metal"
		"rooftile": return "plaster" if facing == 1 else "rooftile"
		"tilefloor": return "plaster" if facing == 1 else "tilefloor"
		"grass": return "earth" if facing == 1 else "grass"
	return look if LAYERS.has(look) else "concrete"

## The skin of one face of a plain map box, from its look and colour.
func box_skin(look: String, color: Color, wallrun: bool, id: String, facing: int, dry: float = 0.0) -> ArchSkin:
	var h := hash01(id)
	if wallrun:
		if facing == 1:
			return skin("azulejo_band", Color("#1c3f9e"), 0.37, {"wear": 0.22, "under": "concrete"})
		return skin("granite_slab", Color.WHITE, h)
	var layer := layer_for_look(look, facing)
	var mode := int((LAYERS[layer] as Dictionary)["tint"])
	var tint := Color.WHITE
	if mode != 0:
		tint = faded(color, 0.1 if mode == 2 else (0.5 if look == "cloth" else 0.3)) if look in PAINTABLE else Color("#b9b3a6")
	elif look in PULLED:
		var top := maxf(color.r, maxf(color.g, color.b))
		tint = Color.WHITE.lerp(color / maxf(top, 0.05), 0.3)
	return skin(layer, tint, h, {"dry": dry})
