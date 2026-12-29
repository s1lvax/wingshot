class_name Spring3
extends RefCounted

# A damped spring on a Vector3: the building block of every bit of weapon motion. `freq` in Hz, `damp` 1 = no
# overshoot, lower = bouncier. kick() adds velocity (recoil, landing), so motions layer without tweens.

var value := Vector3.ZERO
var velocity := Vector3.ZERO
var freq := 4.0
var damp := 0.6

func _init(frequency: float = 4.0, damping: float = 0.6) -> void:
	freq = frequency
	damp = damping

func kick(impulse: Vector3) -> void:
	velocity += impulse

# a blow that carries it this far before it turns back
func punch(peak: Vector3) -> void:
	var r := sqrt(maxf(0.0001, 1.0 - damp * damp))
	velocity += peak * TAU * freq * exp(damp / r * atan(r / damp))

func step(target: Vector3, dt: float) -> Vector3:
	var w := TAU * freq
	var left := dt
	while left > 0.0:
		var h := minf(left, 1.0 / 240.0)
		velocity += ((target - value) * w * w - velocity * 2.0 * damp * w) * h
		value += velocity * h
		left -= h
	return value

func snap(to: Vector3) -> void:
	value = to
	velocity = Vector3.ZERO
