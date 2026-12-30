class_name Glyphs
extends RefCounted
## The small pictures of perks, parts and the account, drawn from vector paths as those of Icons are. White on clear.

const DEFS := {
	# perks
	"sleight": [24, 24, '<path d="M11 2h9l2 15-9 4z"/><path %s d="M2 6h6M1 11h7M3 16h6"/>'],
	"ghoststep": [24, 24, '<path d="M8 1c3 0 4.500 3 4.200 6.500-.2 2.200-.9 3.200-1 4.500H6.300C6.200 10.500 4.900 9.300 4.600 7 4.200 3.600 5.300 1 8 1zM6.500 14h4.600c0 2.600-.7 4-2.300 4s-2.300-1.400-2.300-4z"/><path opacity=".45" d="M17 6c2.600 0 3.900 2.600 3.600 5.600-.2 1.900-.8 2.800-.9 3.900h-4.200c-.1-1.300-1.200-2.300-1.500-4.300C13.700 8.300 14.700 6 17 6zM15.700 17.200h3.900c0 2.300-.6 3.500-2 3.500s-1.900-1.200-1.900-3.500z"/>'],
	"overclock": [24, 24, '<path d="M14 1 4 14h6l-2 9L20 9h-7z"/>'],
	"scavenger": [24, 24, '<path d="M9 2h6v7h7v6h-7v7H9v-7H2V9h7z"/>'],
	"deadeye": [24, 24, '<circle %s cx="12" cy="12" r="7.500"/><circle cx="12" cy="12" r="2"/><path %s d="M12 1v6M12 17v6M1 12h6M17 12h6"/>'],
	"tracker": [24, 24, '<circle cx="12" cy="12" r="3"/><circle %s cx="12" cy="12" r="6.500" opacity=".8"/><circle %s cx="12" cy="12" r="10.500" opacity=".4"/>'],
	# parts, until their own pictures are there
	"fast_mag": [24, 24, '<path d="M6 3h12l.6 4H5.400zM6.300 8.500h2.200l.8 9.500h5.400l.8-9.500h2.200L17 20.500H7z"/>'],
	"ext_mag": [24, 24, '<path fill-rule="evenodd" d="M7 1h10v22H7zM9 6v1.500h6V6zM9 10v1.500h6V10zM9 14v1.500h6V14zM9 18v1.500h6V18z"/>'],
	"laser": [24, 24, '<path d="M1 7h12v10H1zM13 10h3v4h-3z"/><path opacity=".6" d="M17 11.400h7v1.200h-7z"/>'],
	"none": [24, 24, '<circle %s cx="12" cy="12" r="8.500" opacity=".7"/><path %s d="M6 18 18 6" opacity=".7"/>'],
	# the account, prestige, a crate, the knife that folds
	"user": [24, 24, '<circle cx="12" cy="7.500" r="5"/><path d="M2.500 22c0-5 4-8 9.500-8s9.500 3 9.500 8z"/>'],
	"star": [24, 24, '<path d="M12 1.500l3.100 6.800 7.400.8-5.500 5 1.600 7.300L12 17.700l-6.600 3.700L7 14.100l-5.500-5 7.400-.8z"/>'],
	"crate": [32, 24, '<path fill-rule="evenodd" d="M2 7 6 2h20l4 5v14H2zM7.200 3.800 5 6.500h22l-2.200-2.700zM4 9v2.500h24V9zM13 13v4h6v-4z"/>'],
	"butterfly": [100, 14, '<path d="M0 1.500h50l3 3H2zM0 12.500h50l3-3H2z"/><circle cx="55" cy="4" r="2.200"/><circle cx="55" cy="10" r="2.200"/><path d="M58 2h22c9 0 15 2 20 5.500-6 3.500-14 4.500-22 4.500H58z"/>'],
}

static var _cache: Dictionary = {}

static func of(name: String) -> Texture2D:
	if not _cache.has(name):
		var d: Array = DEFS[name]
		var img := Image.new()
		img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d" fill="#fff">%s</svg>' % [d[0], d[1], d[0], d[1], str(d[2]).replace("%s", Icons.O)], Icons.RASTER)
		img.generate_mipmaps()
		_cache[name] = ImageTexture.create_from_image(img)
	return _cache[name]

## `h` tall, its middle at `c`.
static func draw(ci: CanvasItem, name: String, c: Vector2, h: float, color: Color) -> void:
	var t := of(name)
	var s := Vector2(t.get_size()) * (h / t.get_height())
	ci.draw_texture_rect(t, Rect2(c - s * 0.5, s), false, color)

## A part of a weapon: its picture, or its glyph while there is none.
static func draw_part(ci: CanvasItem, id: String, box: Rect2, lit: float) -> void:
	var pic := UI.icon("res://assets/ui/weapons/attach_%s.png" % id)
	if pic != null:
		PageLoadout.draw_fit(ci, pic, box, Color(lit, lit, lit))
	else:
		draw(ci, id if DEFS.has(id) else "none", box.get_center(), box.size.y * 0.72, Color(UI.TEXT, minf(lit, 1.0) * (0.45 if id == "none" else 0.9)))

## A perk: its sculpted picture, or its glyph while there is none.
static func draw_perk(ci: CanvasItem, id: String, box: Rect2, lit: float = 1.0) -> void:
	var pic := UI.icon("res://assets/ui/perks/perk_%s.png" % id)
	if pic != null:
		PageLoadout.draw_fit(ci, pic, box, Color(lit, lit, lit))
	else:
		draw(ci, id if DEFS.has(id) else "none", box.get_center(), box.size.y * 0.72, Color(UI.TEXT, minf(lit, 1.0) * 0.9))

## A supply pack: its picture, or a crate in its colour.
static func draw_pack(ci: CanvasItem, tier: String, box: Rect2, lit: float = 1.0) -> void:
	var pic := UI.icon("res://assets/ui/packs/pack_%s.png" % tier)
	if pic != null:
		PageLoadout.draw_fit(ci, pic, box, Color(lit, lit, lit))
	else:
		draw(ci, "crate", box.get_center(), box.size.y * 0.7, Color((UIData.pack_tiers()[tier]["accent"] as Color) * lit, 1.0))
