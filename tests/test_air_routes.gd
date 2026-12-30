extends "res://tests/kit.gd"
## The air routes of Ribeira (CONTRACT-map.md, "M2 air routes"), flown hop by hop with the movement model, keys only.
## Every hop is tried with a spread of timings, the way hands differ: a hop counts as there for a player when at
## least one timing in five lands on it (MIN_SHARE), not when one perfect frame does.
##
## A hop: stand at `from`, sprint towards `aim`, jump `lead` metres before the edge (at `edge` metres from `from`),
## press again `delay` later and hold the boost for `hold`. In the air the pilot does what a player does by eye: pushes on
## while the way falls short of the spot, pulls back when it would carry past. With `kick` the way goes along a wall: run it until
## the body is `kick` metres along the line from -> aim, jump off it, boost again for `hold2`, and steer for `then`.

const MIN_SHARE := 0.2
const HOPS: Array[Dictionary] = [
	{"name": "A1 Largo, up to the first balcony", "from": Vector3(-39, 3.2, 2.5), "aim": Vector3(-45.5, 6.4, 2.5), "edge": 2.5, "lo": Vector3(-46, 6.4, 1.0), "hi": Vector3(-45.1, 6.4, 4.0)},
	{"name": "A1 balcony to balcony", "from": Vector3(-45.5, 6.4, 3.4), "aim": Vector3(-45.5, 6.4, -4.5), "edge": 2.4, "lo": Vector3(-46, 6.4, -6.0), "hi": Vector3(-45.1, 6.4, -3.0)},
	{"name": "A1 balcony, band, high window, perch", "from": Vector3(-45.5, 6.4, -3.4), "aim": Vector3(-45.5, 6.4, -13.0), "edge": 2.6, "lo": Vector3(-46, 6.4, -14.0), "hi": Vector3(-43.6, 6.4, -11.7)},
	{"name": "A2 Rua de Tras band to the mezzanine balcony", "from": Vector3(5.5, 3.2, -27.3), "aim": Vector3(-9.0, 5.4, -27.5), "edge": 2.5, "kick": 14.5, "then": Vector3(-15.1, 6.4, -26.6), "lo": Vector3(-15.7, 6.4, -28.0), "hi": Vector3(-14.5, 6.4, -25.2)},
	{"name": "B1 Rua de Tras band, breach, gallery", "from": Vector3(3.5, 3.2, -27.3), "aim": Vector3(17.5, 5.4, -27.5), "edge": 2.5, "kick": 14.0, "then": Vector3(23.4, 6.4, -25.0), "lo": Vector3(20.5, 6.4, -27.3), "hi": Vector3(24.3, 6.4, -21.0)},
	{"name": "B2 Praca up to the lean-to roof", "from": Vector3(8.5, 3.2, -2.1), "aim": Vector3(14.5, 6.4, -2.1), "edge": 2.4, "lo": Vector3(13.0, 6.4, -8.5), "hi": Vector3(22.0, 6.4, -1.0)},
	{"name": "B2 ticket office roof down into the station", "from": Vector3(29.5, 6.4, -14.2), "aim": Vector3(35.0, 3.2, -14.2), "edge": 2.4, "lo": Vector3(32.0, 3.2, -18.0), "hi": Vector3(42.0, 4.0, -10.0)},
	{"name": "Middle: cafe roof to the west ledge", "from": Vector3(-13.8, 6.4, -7.9), "aim": Vector3(-11.0, 6.4, -15.6), "edge": 2.7, "lo": Vector3(-13.0, 6.4, -16.0), "hi": Vector3(-9.2, 6.4, -14.8)},
	{"name": "Middle: west ledge to the middle ledge", "from": Vector3(-12.4, 6.4, -15.6), "aim": Vector3(0.0, 6.4, -15.6), "edge": 3.1, "lo": Vector3(-1.5, 6.4, -16.0), "hi": Vector3(1.5, 6.4, -14.8)},
	{"name": "Middle: middle ledge to the east ledge", "from": Vector3(-1.2, 6.4, -15.6), "aim": Vector3(10.6, 6.4, -15.6), "edge": 2.6, "lo": Vector3(9.2, 6.4, -16.0), "hi": Vector3(13.0, 6.4, -14.8)},
	{"name": "Middle: east ledge to the lean-to roof", "from": Vector3(9.7, 6.4, -15.4), "aim": Vector3(14.6, 6.4, -7.9), "edge": 1.0, "lo": Vector3(13.0, 6.4, -8.5), "hi": Vector3(22.0, 6.4, -1.0)},
]

func test_every_air_route_can_be_flown() -> void:
	var m := MapData.load_map("ribeira")
	for h: Dictionary in HOPS:
		var ways := 0
		var tries := 0
		var plain := 0
		var best := INF
		var best_at := Vector3.ZERO
		for lead: float in [0.0, 0.3, 0.6]:
			for delay: float in [0.1, 0.2, 0.3, 0.4]:
				for hold: float in [0.0, 0.15, 0.3, 0.5, 0.7]:
					if hold == 0.0 and delay > 0.15:
						continue
					for hold2: float in ([0.0, 0.25, 0.5] if h.has("kick") else [0.0]):
						tries += 1
						var end := _fly(m, h, lead, delay, hold, hold2)
						var miss := _miss(h, end)
						if miss == 0.0:
							ways += 1
							plain += 1 if hold + hold2 == 0.0 else 0
						elif miss < best:
							best = miss
							best_at = end
		note("%s: %d of %d timings land%s" % [h["name"], ways, tries, " (also without the exo)" if plain > 0 else ""])
		ok(ways >= tries * MIN_SHARE, "%s: only %d of %d timings land; the nearest miss came down at %s" % [h["name"], ways, tries, str(best_at)])

func _miss(h: Dictionary, at: Vector3) -> float:
	if not at.is_finite():
		return 1000.0
	var lo: Vector3 = h["lo"]
	var hi: Vector3 = h["hi"]
	var r := 0.4 # a body may stand with its middle this far past the edge
	var d := Vector3(maxf(0.0, maxf(lo.x - r - at.x, at.x - hi.x - r)), maxf(0.0, maxf(lo.y - at.y, at.y - hi.y)), maxf(0.0, maxf(lo.z - r - at.z, at.z - hi.z - r)))
	return 0.0 if d.length() < 0.06 else d.length()

## Where the body first comes to rest on something after the jump.
func _fly(m: MapData, h: Dictionary, lead: float, delay: float, hold: float, hold2: float) -> Vector3:
	var b := MoveBody.new()
	b.reset(h["from"])
	var from: Vector3 = h["from"]
	var line := Vector2(h["aim"].x - from.x, h["aim"].z - from.z).normalized()
	var target: Vector3 = h["aim"]
	var inp := MoveInput.new()
	var jumped := false
	var kicked := not h.has("kick")
	var air := 0.0
	for i in 420:
		var along := Vector2(b.px - from.x, b.pz - from.z).dot(line)
		var press := false
		var key := false
		if not jumped:
			press = b.on_ground() and along >= float(h["edge"]) - lead
			jumped = press
			key = press
			air = 0.0
		elif not kicked and b.wallrunning() and along >= float(h["kick"]) - lead:
			press = true
			key = true
			kicked = true
			target = h["then"]
			air = 0.0
		else:
			air += DT
			key = air >= delay and air < delay + (hold2 if kicked and h.has("kick") else hold)
			press = key and not inp.jump
		var to := Vector2(target.x - b.px, target.z - b.pz)
		var flat := to.length()
		if flat > 0.3:
			inp.yaw = atan2(-to.x, -to.y)
		inp.forward = 1.0
		if jumped and kicked:
			# seconds until the feet are back at the height of the spot, and how far the speed carries in that time
			var drop := maxf(0.0, b.py - target.y)
			var left := (b.vy + sqrt(maxf(0.0, b.vy * b.vy + 50.0 * drop))) / 25.0
			if flat < 0.3 or (not b.wallrunning() and b.speed_xz() * left > flat + 0.3) or (b.wallrunning() and flat < 1.2):
				inp.forward = -1.0
		inp.sprint = true
		inp.jump = key
		inp.jump_pressed = press
		MoveSim.step(b, inp, m, 1.0, false)
		if jumped and air > 0.1 and b.on_ground() and b.mantle_time <= 0.0:
			return b.pos()
	return Vector3.INF
