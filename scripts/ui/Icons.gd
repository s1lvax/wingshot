class_name Icons
extends RefCounted
## Small flat pictures drawn from vector paths: weapon silhouettes for the kill feed, how-it-happened tags,
## grenades, the bomb, the skull. White on clear, tinted where they are drawn. Rasterised once, sharp at 4K.

const O := 'fill="none" stroke="#fff" stroke-width="1.8"'
const DEFS := {
	# side-on silhouettes, muzzle to the right; [width, height, body]
	"shrike": [34, 20, '<path d="M1 19 4 8h4V4h24v4H17v2c0 3-2 4-5 4h-2L8 19z"/><rect x="9" y="3" width="7" height="8" rx="1.5" opacity=".55"/>'],
	"merlin": [64, 20, '<path d="M0 8l12-1v6L0 15zM12 7h22v5H12zM34 8.5h30v2H34zM14 12h4l-2 6h-4zM24 12h4v4h-4z"/><path d="M16 3h14v3H16zM18 6h2v1h-2zM26 6h2v1h-2z"/>'],
	"kestrel": [60, 20, '<path d="M0 7h3v8H0zM3 9h9v2H3zM12 6h20v6H12zM32 7h14v4H32zM46 8.5h14v2H46zM14 12h4l-2 6h-4zM23 12h6l1 7h-6z"/><path d="M15 2h12v3H15zM17 5h2v1h-2zM23 5h2v1h-2z"/>'],
	"harrier": [72, 20, '<path d="M0 7l14-1v7L0 16zM14 6h24v6H14zM38 7.5h28v3H38zM66 6h6v6h-6zM16 12h4l-2 6h-4zM26 12h5v4h-5zM46 10.5l-5 8.5h1.6l4.6-7.5 4.6 7.5H53l-5-8.5z"/><path d="M15 1h20v4H15zM18 5h2v1h-2zM30 5h2v1h-2z"/>'],
	"peregrine": [80, 20, '<path fill-rule="evenodd" d="M0 6h16v9H0zM4 9v3h7V9z"/><path d="M16 6h26v7H16zM42 7h32v4H42zM74 5h6v8h-6zM18 13h4l-2 6h-4zM28 13h7v5h-7zM52 11l-6 8h1.7l5.3-6.6 5.3 6.6H60l-6-8z"/><path d="M15 0h26v5H15zM19 5h2v1h-2zM35 5h2v1h-2z"/>'],
	"knife": [40, 20, '<path d="M0 8h11v4H0zM11 6h1.5v8H11zM12.5 11V7L34 6l5 3-5 2z"/>'],
	"bomb": [26, 20, '<path fill-rule="evenodd" d="M1 5h24v12H1zM4 8v6h10V8zM17 9v4h5V9z"/><path d="M6 2h2v3H6zM12 2h2v3h-2z"/>'],
	# how it happened
	"wallbang": [20, 20, '<rect x="8" y="1" width="4" height="18"/><path %s d="M1 10h17M14 6l4 4-4 4"/>'],
	"wallrun": [20, 20, '<rect x="1" y="1" width="3" height="18"/><path %s d="M7 11l5-5 5 5M7 17l5-5 5 5"/>'],
	"airborne": [20, 20, '<path %s d="M3 10l7-7 7 7M3 17l7-7 7 7"/>'],
	"noscope": [20, 20, '<circle %s cx="10" cy="10" r="7"/><path %s d="M3 17 17 3"/>'],
	"quickscope": [20, 20, '<circle %s cx="10" cy="10" r="8"/><path d="M12 3 6 11h4l-2 6 6-8h-4z"/>'],
	"headshot": [20, 20, '<path fill-rule="evenodd" d="M10 2a7 7 0 0 0-7 7c0 2.6 1.3 4.6 3 5.7V18h8v-3.3c1.7-1.1 3-3.1 3-5.7a7 7 0 0 0-7-7zM7.2 8a1.8 1.8 0 1 0 0 3.6 1.8 1.8 0 0 0 0-3.6zm5.6 0a1.8 1.8 0 1 0 0 3.6 1.8 1.8 0 0 0 0-3.6z"/>'],
	"skull": [24, 24, '<path fill-rule="evenodd" d="M12 2C7 2 3.5 5.6 3.5 10.2c0 2.9 1.4 5 3.5 6.2V19a1 1 0 0 0 1 1h1.3v-1.6h1.5V20h2.4v-1.6h1.5V20H16a1 1 0 0 0 1-1v-2.6c2.1-1.2 3.5-3.3 3.5-6.2C20.5 5.6 17 2 12 2zM8.6 8.8a2.2 2.2 0 1 0 0 4.4a2.2 2.2 0 1 0 0-4.4zM15.4 8.8a2.2 2.2 0 1 0 0 4.4a2.2 2.2 0 1 0 0-4.4zM12 13.6l-1.2 2.2h2.4z"/>'],
	# equipment
	"defuse_kit": [32, 32, '<path d="M9 5l7 9 7-9 3 2-8 11 3 4a6 6 0 1 1-3 2l-2-3-2 3a6 6 0 1 1-3-2l3-4L6 7zM9.5 24a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5zm13 0a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5z"/>'],
	"molly": [32, 32, '<path d="M13 12h6v3l3 4v11H10V19l3-4zM16 1c2.4 2 3.4 3.6 3.4 5.2a3.4 3.4 0 0 1-6.8 0c0-1 .5-1.9 1.3-2.6.2 1 .7 1.5 1.2 1.5C15.6 4.2 15.4 2.6 16 1zM13 9.5h6V11h-6z"/>'],
	"flash": [32, 32, '<path d="M12 2h8v3h3v3h-2v2h1v19H10V10h1V8H9V5h3zm1 12v3h6v-3zm0 6v3h6v-3z" fill-rule="evenodd"/>'],
	"smoke": [32, 32, '<path d="M12 2h8v3h3v3h-2v1h2v21H9V9h2V8H9V5h3zM9 15v4h14v-4z" fill-rule="evenodd"/>'],
	# streaks: a kite on its line, a falcon falling, an eye behind its brow
	"streak-kite": [32, 32, '<path d="M15 1v10.200H6.200zM17 1l8.800 10.200H17zM6.200 13.200H15V23zM17 13.200h8.800L17 23zM15 24.500h2v3h-2zM10.500 26l4.500 2.200-4.500 2.300zM21.500 26 17 28.200l4.500 2.300z"/>'],
	"streak-stoop": [32, 32, '<path d="M1 3c5 1 9 3.500 12 8l2 4v15.500C11 26 9.500 21.500 9 17 7 12.500 4.500 8 1 3zM31 3c-5 1-9 3.500-12 8l-2 4v15.500c4-4.500 5.500-9 6-13.500 2-4.500 4.500-9 8-14zM16 3l2.600 4L16 11.500 13.400 7z"/>'],
	"streak-eyrie": [32, 32, '<path fill-rule="evenodd" d="M1 17.500C5 11.500 10 8.800 16 8.800s11 2.700 15 8.700c-4 6-9 8.700-15 8.700S5 23.500 1 17.500zM16 11.500a6 6 0 1 0 0 12 6 6 0 0 0 0-12z"/><circle cx="16" cy="17.500" r="3.200"/><path d="M2 8.500 13 5.500 16 7l3-1.500 11 3-.6-3.300L19 2.300l-3 1.900-3-1.900L2.600 5.200z"/>'],
	"streak-emp": [32, 32, '<path fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" d="M23.5 6.8A12 12 0 1 1 8.5 6.8M19.8 10.6A6.8 6.8 0 1 1 12.2 10.6"/><path d="M18.2 3 11.6 15.8h4.5L13.5 28.5l7.9-14h-4.6z"/>'],
	"armor": [20, 20, '<path d="M10 1l7 3v6c0 4.5-3 7.6-7 9-4-1.4-7-4.5-7-9V4z"/>'],
	"arrow": [20, 20, '<path d="M10 2l7 12H3z"/>'],
	"check": [20, 20, '<path %s d="M3 10.5l4.5 4.5L17 5"/>'],
	"feather": [14, 20, '<path d="M2 20l1.4-4.2C.4 11 2 4 13 0c.8 6-1.600 13-7.600 16.200L3.800 20z"/>'],
	"dot": [20, 20, '<circle cx="10" cy="10" r="10"/>'],
	"ring": [20, 20, '<circle fill="none" stroke="#fff" stroke-width="1.6" cx="10" cy="10" r="9"/>'],
	"diamond": [20, 20, '<path d="M10 0l10 10-10 10L0 10z"/>'],
	"diamond_o": [20, 20, '<path fill="none" stroke="#fff" stroke-width="1.4" d="M10 1l9 9-9 9-9-9z"/>'],
	"lock": [20, 20, '<path fill-rule="evenodd" d="M6 8V6a4 4 0 0 1 8 0v2h2v10H4V8zm2 0h4V6a2 2 0 0 0-4 0z"/>'],
}
const RASTER := 6.0 # times the design size: a 20 px icon stays sharp drawn at 100 px

static var _cache: Dictionary = {}

static func has(name: String) -> bool:
	return DEFS.has(name) or on_sheet(name)

static func get_icon(name: String) -> Texture2D:
	if _cache.has(name):
		return _cache[name]
	if not DEFS.has(name):
		return null
	var d: Array = DEFS[name]
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d" fill="#fff">%s</svg>' % [d[0], d[1], d[0], d[1], str(d[2]).replace("%s", O)]
	var img := Image.new()
	if img.load_svg_from_string(svg, RASTER) != OK:
		return null
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[name] = tex
	return tex

## Everything a HUD part paints that is not text lies on one sheet and goes to the screen in one batch: the icons,
## the badges, the weapons as they really look from the side, and the plain shapes panels are made of.
static var _sheet: Texture2D
static var _regions: Dictionary = {}

const PAD := 8
const ROW_W := 2048

static func _build_sheet() -> void:
	var imgs := _shapes()
	for name: String in DEFS:
		var tex := get_icon(name)
		if tex != null:
			imgs[name] = _plain(tex)
	for id: String in WeaponDB.WEAPONS:
		var pic := UI.weapon_pic(id)
		if pic != null:
			imgs[id] = _outline_of(_plain(pic))
	for f: String in ResourceLoader.list_directory(Badges.DIR):
		if f.ends_with(".png"):
			imgs[f.get_basename()] = _plain(UI.icon(Badges.DIR + f), 160) # (UI keeps it: no file is read in the middle of a fight)
	var x := PAD
	var y := PAD
	var row_h := 0
	for name: String in imgs:
		var img: Image = imgs[name]
		if x + img.get_width() + PAD > ROW_W:
			x = PAD
			y += row_h + PAD
			row_h = 0
		_regions[name] = Rect2(x, y, img.get_width(), img.get_height())
		x += img.get_width() + PAD
		row_h = maxi(row_h, img.get_height())
	var sheet := Image.create(ROW_W, y + row_h + PAD, false, Image.FORMAT_RGBA8)
	for name: String in imgs:
		var img: Image = imgs[name]
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i((_regions[name] as Rect2).position))
	sheet.generate_mipmaps()
	_sheet = ImageTexture.create_from_image(sheet)
	_regions["px"] = (_regions["px"] as Rect2).grow(-3) # the middle of it: no soft edge

static func _plain(tex: Texture2D, tall: int = 0) -> Image:
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	if tall > 0 and img.get_height() != tall:
		img.resize(maxi(1, img.get_width() * tall / img.get_height()), tall, Image.INTERPOLATE_LANCZOS)
	return img

## A weapon's picture as a white drawing: its outline filled, its inner light kept.
static func _outline_of(img: Image) -> Image:
	img = img.get_region(img.get_used_rect())
	img.resize(384, maxi(1, 384 * img.get_height() / img.get_width()), Image.INTERPOLATE_LANCZOS)
	var data := img.get_data()
	for i in range(0, data.size(), 4):
		var light := (data[i] * 3 + data[i + 1] * 6 + data[i + 2]) / 10
		data[i + 3] = data[i + 3] * mini(255, 118 + light * 2) / 255
		data[i] = 255
		data[i + 1] = 255
		data[i + 2] = 255
	return Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, data)

## px: solid. fade: nothing to solid, left to right. rise: the same, top to bottom. strip: solid, soft at both ends.
## wedge: the half of a box over its diagonal, for slanted ends. slant: a leaning bar. glow: a soft round light.
static func _shapes() -> Dictionary:
	var out := {}
	var draw := func(name: String, w: int, h: int, alpha: Callable) -> void:
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		for py in h:
			for px in w:
				img.set_pixel(px, py, Color(1, 1, 1, clampf(alpha.call(px + 0.5, py + 0.5), 0.0, 1.0)))
		out[name] = img
	draw.call("px", 8, 8, func(_x: float, _y: float) -> float: return 1.0)
	draw.call("fade", 128, 4, func(x: float, _y: float) -> float: return smoothstep(0.0, 0.92, x / 128.0))
	draw.call("rise", 4, 128, func(_x: float, y: float) -> float: return smoothstep(0.0, 0.92, y / 128.0))
	draw.call("strip", 256, 4, func(x: float, _y: float) -> float: return smoothstep(0.0, 0.22, minf(x, 256.0 - x) / 256.0))
	draw.call("wedge", 64, 64, func(x: float, y: float) -> float: return x - y + 0.5)
	draw.call("slant", 32, 64, func(x: float, y: float) -> float: return minf(x - (64.0 - y) * 0.16, 32.0 - y * 0.16 - x) + 0.5)
	draw.call("glow", 64, 64, func(x: float, y: float) -> float: return pow(maxf(0.0, 1.0 - Vector2(x - 32.0, y - 32.0).length() / 32.0), 2.0))
	return out

static func on_sheet(name: String) -> bool:
	if _sheet == null:
		_build_sheet()
	return _regions.has(name)

## One of the sheet's pictures stretched over a box, mirrored if asked.
static func put(ci: CanvasItem, name: String, r: Rect2, color: Color, flip_h: bool = false, flip_v: bool = false) -> void:
	if _sheet == null:
		_build_sheet()
	var reg: Rect2 = _regions[name]
	if flip_h:
		reg.size.x = -reg.size.x
	if flip_v:
		reg.size.y = -reg.size.y
	if UI.ink_on(ci):
		UI.ink_pic(_sheet, r, reg, color)
	else:
		ci.draw_texture_rect_region(_sheet, r, reg, color)

## Draws an icon `h` pixels tall with its left edge at pos.x, vertically centred on pos.y. Returns its width.
static func draw(ci: CanvasItem, name: String, pos: Vector2, h: float, color: Color = Color.WHITE) -> float:
	if not on_sheet(name):
		return 0.0
	var reg: Rect2 = _regions[name]
	var w: float = h * reg.size.x / reg.size.y
	var r := Rect2(pos.x, pos.y - h * 0.5, w, h)
	if UI.ink_on(ci):
		UI.ink_pic(_sheet, r, _regions[name], color)
	else:
		ci.draw_texture_rect_region(_sheet, r, _regions[name], color)
	return w

static func width(name: String, h: float) -> float:
	if not on_sheet(name):
		return 0.0
	var reg: Rect2 = _regions[name]
	return h * reg.size.x / reg.size.y

static func rect(name: String, h: float, color: Color = Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = get_icon(name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(width(name, h), h)
	t.modulate = color
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return t
