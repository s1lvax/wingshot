extends "res://tests/kit.gd"
## Verify the imported scenes themselves, before WeaponView can supply missing anchors; then what the moves do with their
## parts, played on the rig a 240th of a second at a time.
const PARTS := {
	"peregrine": ["bolt", "mag", "safety", "trigger", "barrel"],
	"harrier": ["bolt", "mag", "safety", "trigger", "barrel", "thermal"],
	"fagulha": ["rail_l", "rail_r", "fins", "shroud", "cell", "core", "trigger"],
	"virote": ["limb_l", "limb_r", "cam_l", "cam_r", "string_l", "string_r", "carriage", "bolt_arrow", "trigger", "drum"],
}
const LENSES := {                                    # of a scope, and what each moves with
	"peregrine": {"eyepiece_glass": "", "objective_glass": ""},
	"harrier": {"eyepiece_glass": "", "objective_glass": "part_thermal"},
}
const LASER := Basis(Vector3.BACK, -PI / 2.0)         # what hangs in the side socket: its foot to the right, its beam still ahead

func test_imported_rigs_match_the_hero_datums() -> void:
	for id: String in PARTS:
		var file := "res://assets/models/weapons/" + id + "_carbon.json"
		var ref: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
		for finish: String in ["carbon", "gilt", "ember"]:
			for suffix: String in ["", "_lod", "_far"]:
				var path := "res://assets/models/weapons/%s_%s%s.glb" % [id, finish, suffix]
				var scene := (load(path) as PackedScene).instantiate() as Node3D
				for key: String in WeaponView.ANCHORS:
					_check_at(scene, "anchor_" + key, ref.anchors[key], path)
				for key: String in PARTS[id]:
					var part := "part_" + key
					_check_at(scene, part, ref.parts[part].pivot, path)
					ok(WeaponView.part(scene, key) is MeshInstance3D, path + " has geometry for " + part)
				if id in LENSES:
					_check_at(scene, "anchor_laser", ref.anchors.laser, path, LASER)
				var lenses: Dictionary = LENSES.get(id, {})
				for lens: String in lenses:
					var pane := scene.find_child(lens, true, false) as MeshInstance3D
					if ok(pane != null, path + " has " + lens):
						ok((pane.get_active_material(0) as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED, path + " glass: " + lens)
						eq(pane.get_parent(), scene if lenses[lens] == "" else scene.find_child(lenses[lens], true, false), path + " mounting of " + lens)
				if id == "virote":
					for side: String in ["l", "r"]:
						var cam := WeaponView.part(scene, "cam_" + side)
						var cord := WeaponView.part(scene, "string_" + side)
						eq(cam.get_parent(), WeaponView.part(scene, "limb_" + side), path + " cam follows its limb")
						eq(cord.get_parent(), scene, path + " string stretches in weapon space")
				scene.free()

func _check_at(scene: Node3D, key: String, p: Array, path: String, axes := Basis.IDENTITY) -> void:
	var node := scene.find_child(key, true, false) as Node3D
	if ok(node != null, path + " has " + key):
		var at := WeaponView.local_xform(scene, node)
		ok(at.origin.distance_to(Vector3(p[0], p[1], p[2])) < .000001, path + " pivot " + key)
		ok(at.basis.is_equal_approx(axes), path + " axes " + key)

func test_pack_skins_keep_maps_glow_and_glass() -> void:
	for id: String in PARTS:
		var scene := (load(WeaponDB.get_model_path(id, "carbon")) as PackedScene).instantiate() as Node3D
		var body := scene.find_child("body", true, false) as MeshInstance3D
		var source := body.get_active_material(0) as BaseMaterial3D
		ok(source.albedo_texture != null and source.normal_enabled and source.ao_enabled, id + " PBR textures")
		ok(source.emission_enabled and source.emission_texture != null, id + " status lights")
		for skin: String in SkinCatalog.SKINS:
			if not SkinCatalog.is_pack_skin(skin):
				continue
			SkinCatalog.apply_skin(scene, skin)
			var paint := body.get_active_material(0) as ShaderMaterial
			if ok(paint != null, id + " painted in " + skin):
				eq(paint.get_shader_parameter("glow_map"), source.emission_texture, id + " keeps its own telemetry")
			if id == "fagulha":
				for p: String in SkinCatalog.GLOWING:
					var light := scene.find_child(p, true, false) as MeshInstance3D
					eq(light.get_active_material(0), source, p + " can still pulse")
			if id == "peregrine":
				var glass := scene.find_child("inspection_glass", true, false) as MeshInstance3D
				eq(glass.get_parent(), WeaponView.part(scene, "mag"), "inspection window follows the magazine")
				ok(glass.get_surface_override_material(0) == null, "window remains clear")
			for lens: String in LENSES.get(id, {}):
				ok((scene.find_child(lens, true, false) as MeshInstance3D).get_surface_override_material(0) == null, "%s: no paint on the %s" % [skin, lens])
		SkinCatalog.apply_skin(scene, "carbon")
		eq(body.get_active_material(0), source, id + " returns to the carbon finish")
		scene.free()

func test_compact_sight_clearance() -> void:
	var id := "fagulha"
	var model := (load(WeaponDB.get_model_path(id, "carbon")) as PackedScene).instantiate() as Node3D
	var eye := WeaponView.anchor(model, "eye").position
	var view := WeaponDB.get_view(id)
	var back := WeaponView.bounds(model, model).end.z
	ok((eye.z - back) * float(view["size"]) - float(view["ads_back"]) > .05, "stock stays clear of the eye at full aim")
	var mesh := WeaponView.collision_mesh(model)
	ok(WeaponView.seg_hit(mesh, eye, eye + Vector3.FORWARD).is_empty(), "open reflex channel")
	model.free()

# ---- the parts at work ----------------------------------------------------------------------------------------------

const STEP := 1.0 / 240.0
const RAILS := ["rail_l", "rail_r"]
var rig: ViewmodelRig
var cam: Camera3D
var home := {}                                       # part -> where the file has it

func _begin(id: String, rounds: int = 5) -> void:
	cam = Camera3D.new()
	tree.root.add_child(cam)
	rig = ViewmodelRig.new()
	cam.add_child(rig)
	rig.debug_freeze = true
	rig.debug_rounds = rounds
	rig.game_sprinting = 0
	rig.equip_weapon(id, true)
	var ref: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/weapons/" + id + "_carbon.json"))
	home = {}
	for p: String in PARTS[id]:
		var at: Array = ref.parts["part_" + p].pivot
		home[p] = Vector3(at[0], at[1], at[2])
	_film([], 1.0)

func _off(part: String) -> Vector3:
	return (rig._parts[part] as Node3D).transform.origin - home[part]

## Degrees a part has turned about one of its axes since it was modelled, -180..180.
func _turn(part: String, axis: Vector3) -> float:
	var arm := Vector3(axis.y, axis.z, axis.x)
	return rad_to_deg(arm.signed_angle_to((rig._parts[part] as Node3D).transform.basis * arm, axis))

## Plays on for so long and keeps, for every step, the time and what each of `looks` says then: a part (metres off its
## place), or [part, axis] (degrees).
func _film(looks: Array, seconds: float, ads: float = 0.0) -> Array:
	var out := []
	for i in roundi(seconds / STEP):
		rig._still = 99.0                                    # (no idle habits in between)
		rig.update_viewmodel(STEP, ads, 0.0, true, 0.0, false, false)
		out.append([(i + 1) * STEP] + looks.map(func(l: Variant) -> Variant: return _off(l) if l is String else _turn(l[0], l[1])))
	return out

## What a film shows at a time.
static func _then(film: Array, t: float) -> Array:
	return film[clampi(roundi(t / STEP) - 1, 0, film.size() - 1)]

func test_the_barrels_are_driven_back_and_let_home() -> void:
	for id: String in ["peregrine", "harrier"]:
		var stroke: float = {"peregrine": 0.016, "harrier": 0.024}[id]
		for rounds: int in [5, 0]:
			_begin(id, rounds)
			var what := "%s %s" % [id, "shot_dry" if rounds == 0 else "shot"]
			ok(_off("barrel").length() < 1e-5, what + ": the barrel begins at its pivot")
			rig.trigger_shot()
			eq(rig._clip, ViewClip.of(id, "shot", rounds == 0), what + " is the move played")
			var film := _film(["barrel"], ViewClip.seconds(id, "shot") + 0.05)
			var most := 0.0
			var least := 0.0
			for f: Array in film:
				most = maxf(most, f[1].z)
				least = minf(least, f[1].z)
				ok(Vector2(f[1].x, f[1].y).length() < 1e-5, what + ": straight along the bore")
			between(most, stroke - 0.0003, stroke + 0.0003, what + ": how far back")
			ok(_then(film, 0.030)[1].z > stroke * 0.97, what + ": at once (%.4f m)" % _then(film, 0.030)[1].z)
			ok(_then(film, 0.060)[1].z > stroke * 0.9, what + ": held by the oil (%.4f m)" % _then(film, 0.060)[1].z)
			ok(_then(film, 0.180)[1].z > stroke * 0.2, what + ": let forward, not dropped (%.4f m)" % _then(film, 0.180)[1].z)
			between(least, -0.002, -0.0002, what + ": a small settle past its stop")
			for f: Array in film:
				ok(f[0] < 0.45 or f[1].length() < 1e-5, what + ": home, and it stays there")
			cam.free()

## Every edge of the handle, wherever a shot and a dry reload have it, clears the rifle and the springs behind it.
func test_the_bolt_handle_has_a_slot_to_itself() -> void:
	var rifle := (load(WeaponDB.get_model_path("harrier", "carbon")) as PackedScene).instantiate() as Node3D
	var bolt := WeaponView.part(rifle, "bolt") as MeshInstance3D
	var edges := {}
	var f := bolt.mesh.get_faces()
	for i in range(0, f.size(), 3):
		if range(3).all(func(k: int) -> bool: return Vector2(f[i + k].x, f[i + k].y).length() > 0.0195 and f[i + k].x > -0.050):      # (neither the bolt itself nor the knob)
			for k in 3:
				var a := f[i + k]
				var b := f[i + (k + 1) % 3]
				edges[[a, b] if a < b else [b, a]] = true
	ok(edges.size() > 100, "the handle is there (%d edges)" % edges.size())
	bolt.free()
	var solid := WeaponView.collision_mesh(rifle)
	rifle.free()
	for rounds: int in [5, 0]:
		_begin("harrier")
		rig.debug_rounds = rounds                            # (what this shot leaves)
		rig.trigger_shot()
		var looked := 0
		var was := (rig._parts["bolt"] as Node3D).transform
		for move: String in ["shot"] if rounds > 0 else ["shot", "reload"]:
			if move == "reload":
				rig.trigger_reload(float(WeaponDB.get_spec("harrier")["reload_time"]))
			var struck := {}
			for i in roundi((ViewClip.seconds("harrier", move) + 0.05) * 60.0):
				_film([], 4.0 * STEP)
				var at := (rig._parts["bolt"] as Node3D).transform
				if at.is_equal_approx(was):
					continue
				was = at
				looked += 1
				for e: Array in edges:
					var hit := WeaponView.seg_hit(solid, at * (e[0] as Vector3), at * (e[1] as Vector3))
					if not hit.is_empty():
						struck[(hit["position"] as Vector3).snappedf(0.005)] = i / 60.0
			ok(struck.is_empty(), "%s, %d rounds: the handle goes through the receiver at %s" % [move, rounds, struck])
		ok(looked > 30, "it was worked (%d)" % looked)
		cam.free()

func test_the_thermal_shuts_over_the_optic() -> void:
	_begin("harrier")
	var hood := [["thermal", Vector3.RIGHT]]
	var film := _film(hood, 0.1)
	between(film[-1][1], 34.9, 35.1, "it stands open at the hip")
	ok(((rig._parts["thermal"] as Node3D).transform.basis * Vector3.FORWARD).y > 0.5, "with its far end up")
	eq(rig._lamp.albedo_color, Color(0, 0, 0), "and its lamp as painted")
	for how: String in ["the hook", "the eye"]:
		rig.thermal_charge = 0.5 if how == "the hook" else 0.0
		film = _film(hood, 0.6, 1.0 if how == "the eye" else 0.0)
		for f: Array in film:
			ok(f[1] > -0.05, how + ": the glass stops it (%.2f)" % f[1])
		ok(_then(film, 0.2)[1] < 3.0, how + ": thrown shut (%.1f after 0.2 s)" % _then(film, 0.2)[1])
		between(film[-1][1], -0.05, 0.1, how + ": shut")
		ok(rig._lamp.albedo_color.r > 1.0, how + ": its bezel burns")
		if how == "the eye":
			rig.trigger_shot()
			for f: Array in _film(hood, 0.5, 1.0):
				ok(absf(f[1]) < 0.1, "a shot does not shake it off the glass (%.2f)" % f[1])
			_film([], 2.0)
		rig.thermal_charge = 0.0
		film = _film(hood, 0.8)
		between(film[-1][1], 34.5, 35.5, how + ": let go, it springs open")
	rig.trigger_inspect()
	film = _film(hood, ViewClip.seconds("harrier", "inspect"))
	between(_then(film, 1.2)[1], 124.0, 126.0, "inspected: thrown right back")
	between(_then(film, 1.7)[1], -0.1, 0.1, "slapped shut")
	between(film[-1][1], 34.9, 35.1, "and open again")
	for f: Array in film:
		ok(f[1] > -0.1, "never through the glass (%.2f)" % f[1])
	rig._take_out(ViewClip.seconds("harrier", "draw"))
	film = _film(hood, ViewClip.seconds("harrier", "draw"))
	ok(film[2][1] < 30.0 and film.any(func(f: Array) -> bool: return f[1] > 38.0), "drawn, it lags behind the rifle and swings up")
	between(film[-1][1], 34.9, 35.1, "and has settled")
	cam.free()

func test_the_rails_open_with_the_charge_and_clap() -> void:
	_begin("fagulha")
	var fins: BaseMaterial3D = rig._lit["fins"]
	var was := [0.0, 1.0]
	for charged: float in [0.3, 0.6, 1.0]:                   # (they tremble on their pins, up to a tenth of the way at full)
		rig.charge = charged
		var at: Array = _film(RAILS, 0.1)[-1]
		ok(at[1].x < 0.0 and absf(at[1].x + at[2].x) < 0.2 * charged * at[2].x, "each to its own side, as far as the other (%s, %s)" % [at[1], at[2]])
		ok(at[2].x - at[1].x > was[0] + 0.003, "further apart at %.2f (%.4f m)" % [charged, at[2].x - at[1].x])
		was = [at[2].x - at[1].x, fins.emission_energy_multiplier]
	between(was[0], 0.018, 0.022, "metres apart at full charge")
	ok(was[1] > 4.0, "the coils white hot (%.1f)" % was[1])
	between(_off("shroud").z, 0.0036, 0.0044, "the shroud easing back")
	rig.trigger_shot(1.0)
	ok(rig._fx._light.position.z < rig._fx._muzzle_xf().origin.z - 0.1, "the flash lights it from in front, not from between its rails")
	rig.charge = 0.0
	var film := _film(RAILS + ["shroud", "fins"], ViewClip.seconds("fagulha", "shot_rail") + 0.05)
	ok(_then(film, 0.035)[3].z > 0.0125, "the shot throws the shroud back off its vents (%.4f m)" % _then(film, 0.035)[3].z)
	between(_then(film, 0.40)[3].z, 0.0138, 0.0142, "where it locks")
	ok(_then(film, 0.40)[4].y > 0.003, "the fins stand up in the air")
	ok(_then(film, 0.40)[2].x - _then(film, 0.40)[1].x > 0.023, "the rails wide")
	ok(rig._fx._steam != null and rig._fx._steam.position.distance_to((rig._model.transform * WeaponView.local_xform(rig._model, rig._parts["shroud"])).origin) < 0.09, "it steamed out of the shroud")
	var clap := film.filter(func(f: Array) -> bool: return f[0] > 0.1 and f[2].x - f[1].x < 0.001)
	between(clap[0][0], 0.44, 0.455, "the rails clap shut")
	var snap := film.filter(func(f: Array) -> bool: return f[0] > 0.1 and f[3].z < 0.001)
	between(snap[0][0], 0.475, 0.49, "and the shroud after them")
	for i in range(1, 5):
		eq((film[-1][i] as Vector3).snappedf(1e-6), Vector3.ZERO, "all of it home")
	cam.free()

func test_the_battery_goes_and_comes_on_the_slant_of_its_well() -> void:
	_begin("fagulha")
	var beats := ViewClip.beats("fagulha", "reload")
	rig.trigger_reload(beats["end"])
	var fins: BaseMaterial3D = rig._lit["fins"]
	var hot := 0.0
	var dark := 9.0
	var film := []
	var seen := []
	for i in roundi((beats["end"] + 0.1) / STEP):
		film.append([(i + 1) * STEP] + (_film(["core", "shroud", ["cell", Vector3.UP]], STEP)[0] as Array).slice(1))
		seen.append((rig._parts["core"] as Node3D).visible)
		if film[-1][0] > beats["core_out"] and film[-1][0] < beats["shut"]:
			dark = minf(dark, fins.emission_energy_multiplier)
		elif film[-1][0] > beats["shut"]:
			hot = maxf(hot, fins.emission_energy_multiplier)
	var well := Vector3(0.94, -0.32, -0.13).normalized()       # out of the heel, to the right and a little down
	for f: Array in film:
		if f[1].length() < 0.036:
			ok(f[1].slide(well).length() < 0.0015, "it keeps to its well (%s at %.3f)" % [f[1], f[0]])
	between(_then(film, beats["open"])[3], 80.0, 95.0, "the door is open before")
	ok(_then(film, beats["core_out"] - 0.01)[1].dot(well) > 0.030, "the spent one is out of the heel")
	ok(not seen[roundi(0.60 / STEP)] and seen[roundi(0.75 / STEP)], "gone, till the hand brings another")
	ok(_then(film, beats["core_in"] - 0.06)[1].dot(well) > 0.020, "it stands before the well")
	ok(_then(film, beats["core_in"])[1].length() < 0.001, "and is driven home in one blow")
	ok(absf(_then(film, beats["shut"])[3]) < 1.0, "the door shut on it")
	between(_then(film, 1.0)[2].z, 0.0138, 0.0142, "the shroud is racked meanwhile")
	ok(dark < 0.1 and hot > 3.0, "the coils go dark, and wake with a surge (%.2f, %.1f)" % [dark, hot])
	eq([(film[-1][1] as Vector3).snappedf(1e-6), (film[-1][2] as Vector3).snappedf(1e-6), snappedf(film[-1][3], 0.01)], [Vector3.ZERO, Vector3.ZERO, 0.0], "all of it home")
	cam.free()

func test_the_drum_turns_pocket_by_pocket() -> void:
	_begin("virote")
	for move: String in ["reload", "draw", "inspect", "reload"]:
		var pockets: int = {"reload": 3, "draw": 1, "inspect": 2}[move]
		var from := _turn("drum", Vector3.BACK)
		if move == "draw":
			rig._take_out(ViewClip.seconds("virote", move))
		else:
			rig._start_action(move, ViewClip.seconds("virote", move))
		var last := from
		var gone := 0.0
		var most := 0.0
		var stood := {}
		for f: Array in _film(["drum", ["drum", Vector3.BACK]], ViewClip.seconds("virote", move) + 0.05):
			var by := wrapf(f[2] - last, -180.0, 180.0)
			ok(absf(by) < 8.0, "%s: it turns, it does not jump (%.1f degrees in a step at %.3f)" % [move, by, f[0]])
			ok(f[1].length() < 1e-5 and ((rig._parts["drum"] as Node3D).transform.basis.z - Vector3.BACK).length() < 1e-4, move + ": about its own axle")
			gone += by
			last = f[2]
			most = maxf(most, gone)
			if absf(by) < 0.02 and absf(gone - snappedf(gone, 45.0)) < 0.5:
				stood[roundi(gone / 45.0)] = true
		between(gone, 45.0 * pockets - 0.05, 45.0 * pockets + 0.05, move + ": degrees turned")
		eq(stood.size(), pockets + 1, move + ": it stands at each pocket on the way")
		between(most - gone, 2.0, 10.0, move + ": it runs a little past the last one")
	rig._start_action("inspect", 0.0)                        # broken off half way round
	_film([], 0.50)
	rig.trigger_shot()
	_film([], 1.0)
	var stands := _turn("drum", Vector3.BACK)
	between(absf(stands - snappedf(stands, 45.0)), 0.0, 0.05, "wherever it is stopped it ends at a pocket")
	cam.free()
