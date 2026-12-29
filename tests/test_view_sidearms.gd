extends "res://tests/match_kit.gd"
## What the two newer sidearms do with parts of their own: the Fagulha's rails and light while it charges, its battery
## changed for another, the Estalo's pair of shells thrown out one by one.

const STEP := 1.0 / 60.0

var rig: ViewmodelRig

func _begin(id: String) -> void:
	rig = ViewmodelRig.new()
	tree.root.add_child(rig)
	rig.debug_freeze = true
	rig.debug_rounds = 5
	rig.equip_weapon(id, true)
	_run(1.0)

func _run(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		rig.update_viewmodel(STEP, 0.0, 0.0, true, 0.0, false, false)

## how much further the rails stand apart than at rest
func _apart() -> float:
	var out := 0.0
	for p: String in ["rail_l", "rail_r"]:
		out += absf((rig._parts[p] as Node3D).position.x - (rig._rest[p] as Transform3D).origin.x)
	return out

func test_the_rails_show_the_charge() -> void:
	_begin("fagulha")
	var fins: BaseMaterial3D = rig._lit["fins"]
	eq([_apart(), fins.emission_energy_multiplier], [0.0, 1.0], "at rest")
	rig.charge = 0.5
	_run(0.1)
	var half := _apart()
	rig.charge = 1.0
	_run(0.1)
	ok(half > 0.008 and _apart() > half + 0.004, "they creep apart with the charge (%.4f, %.4f m)" % [half, _apart()])
	ok(fins.emission_energy_multiplier > 3.5, "and the fins with them (%.1f)" % fins.emission_energy_multiplier)
	rig.charge = 0.0                                     # let go without a shot
	_run(0.2)
	eq([_apart(), fins.emission_energy_multiplier], [0.0, 1.0], "all of it falls back")
	rig.charge = 1.0
	_run(0.1)
	rig.charge = 0.0
	rig.trigger_shot(1.0)
	eq(rig._clip, ViewClip.of("fagulha", "shot_rail"), "a charged shot has a move of its own")
	_run(0.3)
	ok(_apart() > 0.02, "the rails stay apart to cool (%.4f m)" % _apart())
	_run(0.4)
	eq([rig._act, _apart()], ["", 0.0], "and are home before the next one")
	rig.trigger_shot(0.0)
	eq(rig._clip, ViewClip.of("fagulha", "shot"), "a tap is a plain shot")
	rig.free()

func test_the_battery_is_another_one() -> void:
	_begin("fagulha")
	var old: BaseMaterial3D = rig._lit["core"]
	rig.trigger_reload(2.1)
	_run(0.6)
	var gone := rig._fx._brass[0]["node"] as MeshInstance3D
	ok(gone.get_active_material(0) == old and old.emission_energy_multiplier < 0.4, "the spent one falls out dark (%.2f)" % old.emission_energy_multiplier)
	ok(rig._lit["core"] != old and not (rig._parts["core"] as Node3D).visible, "the next one has its own light, and is not there yet")
	_run(1.6)
	ok((rig._parts["core"] as Node3D).visible and rig._lit["core"].emission_energy_multiplier == 1.0, "it is in, and shines")
	rig.free()

func test_two_shells_out_and_two_in() -> void:
	_begin("estalo")
	rig.debug_rounds = 0
	rig.trigger_reload(1.55)
	_run(0.4)
	var corners := func(n: Node) -> int: return ((n as MeshInstance3D).mesh as ArrayMesh).surface_get_array_index_len(0)
	var pair: int = corners.call(rig._parts["shells"])
	var out: Array = rig._fx._brass
	eq(out.size(), 2, "two of them fly")
	eq(corners.call(out[0]["node"]) + corners.call(out[1]["node"]), pair, "half of the pair each")
	ok((out[0]["node"] as Node3D).position.distance_to((out[1]["node"] as Node3D).position) > 0.03, "each its own way")
	ok(not (rig._parts["shells"] as Node3D).visible, "the barrels are empty")
	_run(0.4)
	ok((rig._parts["shells"] as Node3D).visible, "a fresh pair is in the hand")
	rig.free()
