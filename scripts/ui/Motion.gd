class_name Motion
extends RefCounted
## How the interface moves: short, weighty, never in the way. Moves ride on offset_transform, so a control keeps its
## place in its container. With "reduce motion" on, every one of them is a plain fade of a tenth of a second.

const IN := 0.2
const OUT := 0.12
const GLYPHS := "ABCDEFGHKLMNPRSTVXYZ0123456789/+-"

static func still() -> bool:
	return UIPrefs.reduce_motion

## One tween per control and purpose: a new one takes over from the old.
static func tween(c: Node, purpose: String) -> Tween:
	stop(c, purpose)
	var tw := c.create_tween()
	c.set_meta(_key(purpose), tw)
	return tw

## Ends a running move where it is.
static func stop(c: Node, purpose: String) -> void:
	if c.has_meta(_key(purpose)): # asking for one that is not there is an error, default or not
		var old: Tween = c.get_meta(_key(purpose))
		if old != null and old.is_valid():
			old.kill()

## True while a move for `purpose` is still running on `c`.
static func running(c: Node, purpose: String) -> bool:
	if c.has_meta(_key(purpose)):
		var old: Tween = c.get_meta(_key(purpose))
		return old != null and old.is_valid() and old.is_running()
	return false

static func _key(purpose: String) -> StringName:
	return StringName("tw_" + purpose.replace(":", "_"))

## A property eased to a value. The house curve: gone at once, settled gently.
static func to(c: Node, property: String, value: Variant, sec: float = IN, delay: float = 0.0) -> Tween:
	var tw := tween(c, property)
	tw.tween_property(c, property, value, minf(sec, 0.1) if still() else sec).set_delay(0.0 if still() else delay).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	return tw

## Comes on screen: fades in while it slides home, and its glass builds from its lines.
static func enter(c: Control, delay: float = 0.0, from: Vector2 = Vector2(0, 14)) -> void:
	c.visible = true
	c.modulate.a = 0.0
	to(c, "modulate:a", 1.0, 0.14, delay)
	if still():
		c.offset_transform_position = Vector2.ZERO
		return
	c.offset_transform_enabled = true
	c.offset_transform_position = from
	to(c, "offset_transform_position", Vector2.ZERO, IN, delay)
	if c is Glass:
		(c as Glass).assemble(delay)
	elif c is Tile:
		(c as Tile).assemble(delay)

## Every visible child in turn, a step apart.
static func cascade(parent: Node, delay: float = 0.0, step: float = 0.025, from: Vector2 = Vector2(0, 14)) -> void:
	for ch in parent.get_children():
		if ch is Control and (ch as Control).visible:
			enter(ch, delay, from)
			delay += step

static func leave(c: Control, by: Vector2 = Vector2.ZERO) -> void:
	if not c.visible:
		return
	if by != Vector2.ZERO and not still():
		c.offset_transform_enabled = true
		to(c, "offset_transform_position", by, OUT)
	to(c, "modulate:a", 0.0, OUT).tween_callback(func() -> void: c.visible = false)

## Lands: starts larger (or smaller) and settles.
static func pop(c: Control, by: float = 1.12, sec: float = 0.18) -> void:
	if still():
		return
	c.offset_transform_enabled = true
	c.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	c.offset_transform_scale = Vector2.ONE * by
	to(c, "offset_transform_scale", Vector2.ONE, sec)

## Text that resolves out of noise within 150 ms.
static func decode(l: Label, text: String, delay: float = 0.0, sec: float = 0.15) -> void:
	if still() or text == "":
		l.text = text
		return
	l.text = ""
	tween(l, "text").tween_method(func(t: float) -> void: l.text = scramble(text, t), 0.0, 1.0, sec).set_delay(delay)

static func scramble(text: String, t: float) -> String:
	var n := int(ceilf(text.length() * t))
	if t >= 1.0 or n >= text.length():
		return text
	var out := text.left(n)
	for i in range(n, mini(text.length(), n + 4)):
		out += " " if text[i] == " " else GLYPHS[randi() % GLYPHS.length()]
	return out

## A number that runs to its new value.
static func count(l: Label, from: float, till: float, write: Callable, sec: float = 0.35, delay: float = 0.0) -> void:
	if still() or is_equal_approx(from, till):
		l.text = write.call(till)
		return
	l.text = write.call(from)
	tween(l, "text").tween_method(func(v: float) -> void: l.text = write.call(v), from, till, sec).set_delay(delay).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
