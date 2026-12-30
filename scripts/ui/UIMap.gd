class_name UIMap
extends RefCounted
## What the interface needs to know about a map, read straight from its JSON: the named places (callouts),
## the bomb sites and a top-down plan for the radar. Cached per map id.

const PX_PER_M := 4.0

var id: String = ""
var title: String = ""
var sector: String = ""
var description: String = ""
var bounds_min: Vector2 = Vector2(-50, -60) # x, z
var bounds_max: Vector2 = Vector2(50, 60)
var places: Array[Dictionary] = [] # {name, min: Vector3, max: Vector3, vol}
var sites: Array[Dictionary] = [] # {id, name, center: Vector3}
var plan: ImageTexture # walls light on transparent, PX_PER_M pixels a metre

static var _cache: Dictionary = {}
static var _audio_manifest: Dictionary = {}

static func of(map_id: String) -> UIMap:
	if not _cache.has(map_id):
		_cache[map_id] = _load(map_id)
	return _cache[map_id]

static func _v3(d: Dictionary) -> Vector3:
	return Vector3(d.get("x", 0.0), d.get("y", 0.0), d.get("z", 0.0))

static func _load(map_id: String) -> UIMap:
	var m := UIMap.new()
	m.id = map_id
	m.title = map_id.to_upper()
	var f := FileAccess.open("res://assets/maps/%s.json" % map_id, FileAccess.READ)
	if f == null:
		return m
	var data: Variant = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary):
		return m
	m.title = str(data.get("name", m.title)).replace("NEXUS // ", "")
	m.sector = str(data.get("sector", ""))
	m.description = str(data.get("description", ""))
	var b: Dictionary = data.get("bounds", {})
	if b.has("min"):
		var mn := _v3(b["min"])
		var mx := _v3(b["max"])
		m.bounds_min = Vector2(mn.x, mn.z)
		m.bounds_max = Vector2(mx.x, mx.z)
	for p: Dictionary in data.get("places", []):
		var mn := _v3(p["min"])
		var mx := _v3(p["max"])
		var s := mx - mn
		m.places.append({"name": str(p.get("name", "")), "min": mn, "max": mx, "vol": s.x * maxf(s.y, 1.0) * s.z})
	# Smallest first: a room inside a street wins.
	m.places.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x["vol"] < y["vol"])
	for s: Dictionary in data.get("bombSites", []):
		m.sites.append({"id": str(s.get("id", "?")), "name": str(s.get("name", "")), "center": _v3(s.get("center", {}))})
	m._bake_plan(data)
	return m

func _bake_plan(data: Dictionary) -> void:
	var size := (bounds_max - bounds_min) * PX_PER_M
	var w := clampi(int(size.x), 16, 2048)
	var h := clampi(int(size.y), 16, 2048)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var passes := [["floor", Color(1, 1, 1, 0.10)], ["platform", Color(1, 1, 1, 0.16)], ["solid", Color(1, 1, 1, 0.62)]]
	for pass_def: Array in passes:
		for box: Dictionary in data.get("boxes", []):
			var kind: String = str(box.get("kind", "wall"))
			var group := kind if kind in ["floor", "platform"] else "solid"
			if group != pass_def[0]:
				continue
			var mn := _v3(box["min"])
			var mx := _v3(box["max"])
			if group == "solid" and mx.y - mn.y < 0.9:
				continue # kerbs and steps are not cover
			var r := Rect2i(int((mn.x - bounds_min.x) * PX_PER_M), int((mn.z - bounds_min.y) * PX_PER_M), maxi(1, int((mx.x - mn.x) * PX_PER_M)), maxi(1, int((mx.z - mn.z) * PX_PER_M)))
			img.fill_rect(r.intersection(Rect2i(0, 0, w, h)), pass_def[1])
	for bd: Dictionary in data.get("buildings", []):
		var mn := _v3(bd["min"])
		var mx := _v3(bd["max"])
		var r := Rect2i(int((mn.x - bounds_min.x) * PX_PER_M), int((mn.z - bounds_min.y) * PX_PER_M), int((mx.x - mn.x) * PX_PER_M), int((mx.z - mn.z) * PX_PER_M)).intersection(Rect2i(0, 0, w, h))
		# outline only: interiors are playable
		for e: Rect2i in [Rect2i(r.position, Vector2i(r.size.x, 2)), Rect2i(r.position.x, r.end.y - 2, r.size.x, 2), Rect2i(r.position, Vector2i(2, r.size.y)), Rect2i(r.end.x - 2, r.position.y, 2, r.size.y)]:
			img.fill_rect(e, Color(1, 1, 1, 0.5))
	plan = ImageTexture.create_from_image(img)

## The name of the place at a world position, or "" between places.
func callout_at(pos: Vector3) -> String:
	for p in places:
		var mn: Vector3 = p["min"]
		var mx: Vector3 = p["max"]
		if pos.x >= mn.x and pos.x <= mx.x and pos.z >= mn.z and pos.z <= mx.z and pos.y >= mn.y - 0.6 and pos.y <= mx.y + 0.6:
			return p["name"]
	return ""

func to_plan(pos: Vector3) -> Vector2:
	return (Vector2(pos.x, pos.z) - bounds_min) * PX_PER_M

# ---------- the audio pack's manifest: operator profiles and what each announcer line says ----------

static func manifest() -> Dictionary:
	if _audio_manifest.is_empty():
		var f := FileAccess.open("res://assets/audio/manifest.json", FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_audio_manifest = d
		if _audio_manifest.is_empty():
			_audio_manifest = {"operators": {}, "events": {}}
	return _audio_manifest

static func operator_profile(op_id: String) -> Dictionary:
	return manifest().get("operators", {}).get(op_id, {"callsign": op_id.to_upper(), "name": "", "age": 0, "from": "", "bio": {"en": ""}})

static func operator_callsign(op_id: String) -> String:
	if op_id == "":
		return ""
	return str(operator_profile(op_id).get("callsign", op_id.to_upper())).to_upper()

## The words of an announcer event, only when there is exactly one take (so the words always match the voice).
static func announcer_text(event: String) -> String:
	var lines: Array = manifest().get("events", {}).get("announcer/en/" + event, {}).get("lines", [])
	return str(lines[0].get("text", "")) if lines.size() == 1 else ""
