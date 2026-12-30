class_name MoveInput
extends RefCounted
## What one player asks for on one simulation step. Humans fill it from keys and mouse, bots from their brain,
## and a client sends the same thing to the host.

var seq: int = 0
var dt: float = 1.0 / 60.0
var forward: float = 0.0
var right: float = 0.0
var yaw: float = 0.0
var pitch: float = 0.0
var jump: bool = false
var jump_pressed: bool = false
var crouch: bool = false
var crouch_pressed: bool = false
var sprint: bool = false
var fire: bool = false
var fire_pressed: bool = false
var ads: bool = false
var reload: bool = false
var interact: bool = false
## "" or "primary" / "secondary" / "melee" / "last" (whatever was in the hand before)
var select_slot: String = ""
## "" or "frag" / "flash" / "smoke"
var throw_grenade: String = ""
## "" or "kite" / "stoop" / "emp"
var use_streak: String = ""
var drop_bomb: bool = false
## Host tick (with fraction) the shooter was looking at when this was made: targets are judged where they were then.
var view_tick: float = -1.0

func to_array() -> Array:
	var bits := (1 if jump else 0) | (2 if jump_pressed else 0) | (4 if crouch else 0) | (8 if crouch_pressed else 0) \
		| (16 if sprint else 0) | (32 if fire else 0) | (64 if fire_pressed else 0) | (128 if ads else 0) \
		| (256 if reload else 0) | (512 if interact else 0) | (1024 if drop_bomb else 0)
	return [seq, forward, right, yaw, pitch, bits, select_slot, throw_grenade, use_streak, view_tick]

static func from_array(a: Array) -> MoveInput:
	var i := MoveInput.new()
	if a.size() < 10:
		return i
	i.seq = int(a[0])
	i.forward = clampf(_num(a[1]), -1.0, 1.0)
	i.right = clampf(_num(a[2]), -1.0, 1.0)
	i.yaw = _num(a[3])
	i.pitch = clampf(_num(a[4]), -1.48, 1.48)
	var bits := int(a[5])
	i.jump = bits & 1 != 0
	i.jump_pressed = bits & 2 != 0
	i.crouch = bits & 4 != 0
	i.crouch_pressed = bits & 8 != 0
	i.sprint = bits & 16 != 0
	i.fire = bits & 32 != 0
	i.fire_pressed = bits & 64 != 0
	i.ads = bits & 128 != 0
	i.reload = bits & 256 != 0
	i.interact = bits & 512 != 0
	i.drop_bomb = bits & 1024 != 0
	i.select_slot = str(a[6])
	i.throw_grenade = str(a[7])
	i.use_streak = str(a[8])
	i.view_tick = _num(a[9])
	return i

## Anything off the wire that is not a finite number is zero.
static func _num(v: Variant) -> float:
	if v is float or v is int:
		var f := float(v)
		return f if is_finite(f) else 0.0
	return 0.0

## The same keys held, nothing newly pressed: what the host plays when a client's next input is late.
func held_copy() -> MoveInput:
	var i := MoveInput.from_array(to_array())
	i.jump_pressed = false
	i.crouch_pressed = false
	i.fire_pressed = false
	i.select_slot = ""
	i.throw_grenade = ""
	i.use_streak = ""
	i.drop_bomb = false
	return i
