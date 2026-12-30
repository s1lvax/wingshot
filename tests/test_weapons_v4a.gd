extends "res://tests/kit.gd"
## The R700 Scout, the WA-200 and the 1894 Ranger as they were rebuilt: the imported files themselves, then what the moves do
## with their parts, played on the rig a 240th of a second at a time. (How they are made: tools/blender/weapons_v4a.md)

const FINISHES := ["carbon", "gilt", "ember"]
const PARTS := {
	"merlin": ["trigger", "safety", "bolt", "mag", "barrel"],
	"kestrel": ["trigger", "safety", "bolt", "mag", "barrel"],
	"acor": ["trigger", "bolt", "hammer", "carrier", "gate", "lever", "optic"],
}
## Where the match, the hands, the sights and the attachments expect things. Not to move, whatever the model looks like.
const ANCHORS := {
	"merlin": {"grip": Vector3(0, -0.033, 0), "support": Vector3(0, 0.023, -0.32), "muzzle": Vector3(0, 0.059, -0.658), "eject": Vector3(0.024, 0.06, -0.126),
		"eye": Vector3(0, 0.12, 0.079), "trigger": Vector3(0, 0.00705, -0.084), "mag": Vector3(0, 0.021, -0.16819)},
	"kestrel": {"grip": Vector3(0, -0.033, 0), "support": Vector3(0, 0.026, -0.211), "muzzle": Vector3(0, 0.061, -0.501), "eject": Vector3(0.028, 0.066, 0.167),
		"eye": Vector3(0, 0.137, 0.147), "trigger": Vector3(0, 0.00905, -0.074), "mag": Vector3(0, 0.011, 0.17632)},
	"acor": {"grip": Vector3(0, -0.033, 0), "support": Vector3(0, -0.00627, -0.33414), "muzzle": Vector3(0, 0.02121, -0.646), "eject": Vector3(0.02079, 0.02195, -0.1537),
		"eye": Vector3(0, 0.07244, 0.05495), "trigger": Vector3(0, -0.04412, -0.07032), "mag": Vector3(0.02005, 0.00041, -0.15964)},
}
const PIVOTS := {
	"merlin": {"bolt": Vector3(0, 0.059, -0.043), "mag": Vector3(0, 0.005, -0.166), "safety": Vector3(0, 0.03, -0.038), "trigger": Vector3(0, 0.019, -0.068)},
	"kestrel": {"bolt": Vector3(0, 0.07, 0.009), "mag": Vector3(0, -0.005, 0.168), "safety": Vector3(0, 0.037, -0.009), "trigger": Vector3(0, 0.021, -0.058)},
	"acor": {"bolt": Vector3(0, 0.02195, -0.14925), "gate": Vector3(0.02079, 0.00784, -0.15816), "lever": Vector3(0, -0.03374, -0.13588),
		"optic": Vector3(0, 0.03903, -0.14554), "trigger": Vector3(0, -0.02929, -0.06757)},
}
## Where the laser unit lies on its side on the left wall, clear of the left hand (AttachVisuals).
const SOCKETS := {"merlin": Vector3(-0.0271, 0.066, -0.445), "kestrel": Vector3(-0.0286, 0.028, -0.33), "acor": Vector3(-0.0212, 0.025, -0.402)}
const PANES := {"merlin": ["eyepiece_glass", "objective_glass"], "kestrel": ["eyepiece_glass", "objective_glass", "inspection_glass"], "acor": []}
## How long every move was written, and when things happen in it: what the match and the other players' bodies keep step with.
const TIMES := {
	"merlin": {
		"shot": [0.55, {"hand_off": 0.01, "bolt_up": 0.18, "bolt_back": 0.245, "bolt_home": 0.336, "bolt_down": 0.38, "hand_back": 0.515}],
		"shot_dry": [0.55, {"hand_off": 0.01, "bolt_up": 0.18, "bolt_back": 0.245, "hand_back": 0.5}],
		"reload": [1.78, {"hand_off": 0.04, "mag_grab": 0.25, "mag_out": 0.4, "mag_new": 0.7, "mag_in": 1.1, "slap": 1.24, "hand_back": 1.58}],
		"reload_dry": [1.83, {"hand_off": 0.02, "mag_out": 0.19, "mag_new": 0.42, "mag_in": 0.9, "bolt_home": 1.225, "bolt_down": 1.285, "hand_back": 1.54}],
		"draw": [0.5, {"hand_back": 0.27}], "away": [0.08, {}], "inspect": [3.35, {}], "idle_a": [1.25, {}], "idle_b": [1.5, {}]},
	"kestrel": {
		"shot": [0.35, {"bolt_back": 0.044, "bolt_home": 0.11}],
		"shot_dry": [0.35, {"bolt_back": 0.044}],
		"reload": [2.4, {"hand_off": 0.05, "mag_grab": 0.36, "mag_out": 0.55, "mag_new": 0.92, "mag_in": 1.42, "slap": 1.62, "hand_back": 2.0}],
		"reload_dry": [2.4, {"hand_off": 0.03, "mag_out": 0.2, "mag_new": 0.48, "mag_in": 1.06, "slap": 1.25, "bolt_home": 1.735, "hand_back": 2.05}],
		"draw": [0.45, {"hand_back": 0.22}], "away": [0.08, {}], "inspect": [3.35, {}], "idle_a": [1.3, {}], "idle_b": [1.9, {}]},
	"acor": {
		"shot": [0.57, {"hand_off": 0.08, "lever_open": 0.225, "case": 0.215, "lever_home": 0.37, "hand_back": 0.51}],
		"shot_dry": [0.57, {"hand_off": 0.08, "lever_open": 0.225, "case": 0.215, "hand_back": 0.46}],
		"reload_start": [0.42, {"hand_off": 0.05}], "reload_shell": [0.4, {"round_in": 0.215}], "reload_end": [0.32, {"hand_back": 0.215}],
		"reload_end_dry": [0.32, {"lever_home": 0.205, "hand_back": 0.305}],
		"draw": [0.48, {"lever_home": 0.322, "hand_back": 0.455}], "away": [0.08, {}], "inspect": [3.4, {}], "idle_a": [1.2, {}], "idle_b": [2.0, {}]},
}

# ---- the files --------------------------------------------------------------------------------------------------------

func test_every_file_keeps_the_datums() -> void:
	for id: String in PARTS:
		var ref: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/weapons/" + id + "_carbon.json"))
		for finish: String in FINISHES:
			for suffix: String in ["", "_lod", "_far"]:
				var path := "res://assets/models/weapons/%s_%s%s.glb" % [id, finish, suffix]
				var scene := (load(path) as PackedScene).instantiate() as Node3D
				for key: String in WeaponView.ANCHORS:
					_at(scene, "anchor_" + key, ANCHORS[id][key], path)
				var socket := scene.find_child("anchor_laser", true, false) as Node3D
				ok(socket != null and socket.transform.is_equal_approx(Transform3D(Basis(Vector3.BACK, -PI / 2), SOCKETS[id])), path + ": the laser's socket")
				if id == "acor":
					_at(scene, "anchor_floorplate", Vector3(0, -0.023, -0.184), path)      # (the magazine shoe goes ahead of the lever, not on its loop)
				for key: String in PARTS[id]:
					var p: Array = ref.parts["part_" + key].pivot
					_at(scene, "part_" + key, PIVOTS[id].get(key, Vector3(p[0], p[1], p[2])), path)
					ok(WeaponView.part(scene, key) is MeshInstance3D, path + " has geometry for part_" + key)
				scene.free()

func _at(scene: Node3D, key: String, want: Vector3, path: String) -> void:
	var node := scene.find_child(key, true, false) as Node3D
	if ok(node != null, path + " has " + key):
		var at := WeaponView.local_xform(scene, node)
		ok(at.origin.distance_to(want) < 1e-5, "%s: %s is at %s, not %s" % [path, key, at.origin, want])
		ok(at.basis.is_equal_approx(Basis.IDENTITY), path + " axes " + key)

func test_triangles_are_within_budget_and_face_outwards() -> void:
	for id: String in PARTS:
		var whole := AABB()
		for suffix: String in ["", "_lod", "_far"]:
			var counts := []
			for finish: String in FINISHES:
				var scene := (load("res://assets/models/weapons/%s_%s%s.glb" % [id, finish, suffix]) as PackedScene).instantiate() as Node3D
				var tris := 0
				var turned := 0
				for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
					for s in mi.mesh.get_surface_count():
						var a := mi.mesh.surface_get_arrays(s)
						var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
						tris += ix.size() / 3
						if finish == "carbon":               # (one shape under three coats)
							turned += _inside_out(a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], ix)
				counts.append(tris)
				eq(turned, 0, "%s%s: triangles that face inwards" % [id, suffix])
				if finish == "carbon":
					var box := WeaponView.bounds(scene, scene)
					if suffix == "":
						whole = box
					else:
						ok(box.position.distance_to(whole.position) < 0.010 and box.end.distance_to(whole.end) < 0.010, "%s%s keeps the outline: %s, close up %s" % [id, suffix, box, whole])
				scene.free()
			var span: Array = {"": [50000, 95000], "_lod": [12000, 14000], "_far": [1200, 1750]}[suffix]
			between(counts[0], span[0], span[1], "%s%s triangles" % [id, suffix])
			ok(counts[0] == counts[1] and counts[1] == counts[2], "%s%s: the same in every finish %s" % [id, suffix, counts])
			note("%s%s %d triangles" % [id, suffix, counts[0]])

func _inside_out(v: PackedVector3Array, n: PackedVector3Array, ix: PackedInt32Array) -> int:
	var bad := 0                                             # (slivers under a hundredth of a square millimetre are left out: packing the vertices bends them)
	for i in range(0, ix.size(), 3):
		var a := v[ix[i]]
		var face := (v[ix[i + 2]] - a).cross(v[ix[i + 1]] - a)      # (the engine winds them clockwise)
		if face.length_squared() > 4e-16 and face.dot(n[ix[i]] + n[ix[i + 1]] + n[ix[i + 2]]) < 0.0:
			bad += 1
	return bad

func test_maps_glow_and_glass() -> void:
	for id: String in PARTS:
		for finish: String in FINISHES:
			for suffix: String in ["", "_lod", "_far"]:
				var scene := (load("res://assets/models/weapons/%s_%s%s.glb" % [id, finish, suffix]) as PackedScene).instantiate() as Node3D
				var what := "%s_%s%s" % [id, finish, suffix]
				var m := (scene.find_child("body", true, false) as MeshInstance3D).get_active_material(0) as BaseMaterial3D
				var size: int = {"": 2048, "_lod": 1024, "_far": 256}[suffix]
				for map: Texture2D in [m.albedo_texture, m.normal_texture, m.roughness_texture, m.emission_texture]:
					if ok(map != null, what + " has its four maps"):
						eq(map.get_width(), size, what + " " + map.resource_path.get_file())
				ok(m.normal_enabled and m.ao_enabled and m.emission_enabled and m.metallic_texture == m.roughness_texture, what + " uses them")
				scene.free()
		var gun := (load(WeaponDB.get_model_path(id, "carbon")) as PackedScene).instantiate() as Node3D
		var body := gun.find_child("body", true, false) as MeshInstance3D
		var source := body.get_active_material(0) as BaseMaterial3D
		var clear := {}
		for pane: String in PANES[id]:
			var glass := gun.find_child(pane, true, false) as MeshInstance3D
			if ok(glass != null, id + " has " + pane):
				clear[glass] = glass.get_active_material(0)
				ok(clear[glass] != source and (clear[glass] as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED, pane + " is to be seen through")
		for skin: String in SkinCatalog.SKINS:
			if not SkinCatalog.is_pack_skin(skin):
				continue
			SkinCatalog.apply_skin(gun, skin)
			var paint := body.get_active_material(0) as ShaderMaterial
			if ok(paint != null, "%s painted in %s" % [id, skin]):
				eq(paint.get_shader_parameter("glow_map"), source.emission_texture, id + " keeps its lights under " + skin)
			for glass: MeshInstance3D in clear:
				eq(glass.get_active_material(0), clear[glass], "%s %s stays clear under %s" % [id, glass.name, skin])
		if id == "kestrel":
			eq(gun.find_child("inspection_glass", true, false).get_parent(), WeaponView.part(gun, "mag"), "the window goes with the magazine")
		SkinCatalog.apply_skin(gun, "carbon")
		eq(body.get_active_material(0), source, id + " is itself again")
		gun.free()

func test_the_open_sight_is_clear() -> void:
	var model := (load(WeaponDB.get_model_path("acor", "carbon")) as PackedScene).instantiate() as Node3D
	var mesh := WeaponView.collision_mesh(model)
	var eye := WeaponView.anchor(model, "eye").position
	for by: Vector3 in [Vector3.ZERO, Vector3(0.004, 0, 0), Vector3(-0.004, 0, 0), Vector3(0, 0.004, 0), Vector3(0, -0.003, 0)]:
		ok(WeaponView.seg_hit(mesh, eye + by, eye + by + Vector3.FORWARD).is_empty(), "nothing in the way of the eye %s off its line" % by)
	model.free()

# ---- the parts at work ------------------------------------------------------------------------------------------------

const STEP := 1.0 / 240.0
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
func _film(looks: Array, seconds: float) -> Array:
	var out := []
	for i in roundi(seconds / STEP):
		rig._still = 99.0                                    # (no idle habits in between)
		rig.update_viewmodel(STEP, 0.0, 0.0, true, 0.0, false, false)
		out.append([(i + 1) * STEP] + looks.map(func(l: Variant) -> Variant: return _off(l) if l is String else _turn(l[0], l[1])))
	return out

## What a film shows at a time.
static func _then(film: Array, t: float) -> Array:
	return film[clampi(roundi(t / STEP) - 1, 0, film.size() - 1)]

## `left`: how many rounds the magazine holds once a shot is out, or while anything else is played.
func _play(id: String, move: String, left: int = 5) -> void:
	rig.debug_rounds = left
	if move == "shot":
		rig.trigger_shot()
	elif move == "draw":
		rig._take_out(ViewClip.seconds(id, move))
	else:
		rig._start_action(move, ViewClip.seconds(id, move))

func test_lengths_and_beats_are_as_the_match_knows_them() -> void:
	for id: String in TIMES:
		var clips: Dictionary = ViewClip.tune(id)["CLIPS"]
		eq(clips.keys(), TIMES[id].keys(), id + " has the moves it had")
		for move: String in TIMES[id]:
			eq(clips[move]["dur"], TIMES[id][move][0], "%s %s lasts" % [id, move])
			eq(clips[move].get("beats", {}), TIMES[id][move][1], "%s %s beats" % [id, move])

func test_the_shot_drives_the_barrel_and_the_gas_block() -> void:
	for id: String in ["merlin", "kestrel"]:
		var stroke: float = {"merlin": 0.010, "kestrel": 0.022}[id]
		for rounds: int in [5, 0]:
			_begin(id)
			var what := "%s %s" % [id, "shot_dry" if rounds == 0 else "shot"]
			ok(_off("barrel").length() < 1e-5, what + ": it begins at its pivot")
			_play(id, "shot", rounds)
			eq(rig._clip, ViewClip.of(id, "shot", rounds == 0), what + " is the move played")
			var film := _film(["barrel", "bolt"], ViewClip.seconds(id, "shot") + 0.05)
			var most := 0.0
			var least := 0.0
			for f: Array in film:
				most = maxf(most, f[1].z)
				least = minf(least, f[1].z)
				ok(Vector2(f[1].x, f[1].y).length() < 1e-5, what + ": straight along the bore")
				ok(f[0] < 0.21 or f[1].length() < 1e-5, what + ": home, and it stays there")
			between(most, stroke - 0.0004, stroke + 0.0001, what + ": how far back, and never through what is behind it")
			ok(_then(film, 0.025)[1].z > stroke * 0.95, what + ": at once (%.4f m)" % _then(film, 0.025)[1].z)
			between(least, -0.0015, -0.0002, what + ": a small settle past its stop")
			if id == "kestrel":
				ok(_then(film, 0.0125)[1].z > _then(film, 0.0125)[2].z + 0.005, what + ": the block goes first, the bolt after it")
				ok(rounds == 0 or _then(film, 0.0917)[1].z < 0.001 and _then(film, 0.0917)[2].z > 0.010, what + ": and it is home first")
			else:
				ok(_then(film, 0.118)[1].z < 0.0 and _then(film, 0.118)[2].length() < 1e-5, what + ": the barrel is home before the bolt is touched")
			cam.free()

## A bolt with lugs is lifted before it slides and turned down only when it is home.
func test_the_scouts_bolt_keeps_to_its_track() -> void:
	for rounds: int in [5, 0]:
		for move: String in ["shot", "reload", "inspect", "idle_a"]:
			if rounds == 0 and move in ["inspect", "idle_a"]:
				continue
			_begin("merlin", 0 if rounds == 0 and move == "reload" else 5)
			if move == "reload":
				rig.trigger_reload(ViewClip.seconds("merlin", move))
			else:
				_play("merlin", move, rounds)
			var back := 0.0
			for f: Array in _film(["bolt", ["bolt", Vector3.BACK]], ViewClip.seconds("merlin", move) + 0.05):
				if f[1].z > 0.0035:
					ok(f[2] < -50.0, "%s, %d left: %.1f mm back with its handle at %.0f degrees, %.3f s" % [move, rounds, f[1].z * 1000.0, f[2], f[0]])
				back = maxf(back, f[1].z)
			if move == "inspect":
				between(back, 0.0695, 0.0705, "inspected: drawn to its stop")
			cam.free()

## The breech runs back over the hammer: past 14 mm it must not stand cocked, past 27 mm it must be right down.
func test_the_rangers_breech_rides_its_hammer_down() -> void:
	const LOOKS := ["bolt", ["hammer", Vector3.RIGHT], ["carrier", Vector3.RIGHT]]
	for rounds: int in [5, 0]:
		for move: String in ["shot", "draw", "inspect", "idle_a"]:
			if rounds == 0 and move != "shot":
				continue
			_begin("acor")
			_play("acor", move, rounds)
			var film := _film(LOOKS, ViewClip.seconds("acor", move) + 0.15)
			var up := 0.0
			for f: Array in film:
				var under := clampf((f[1].z - 0.014) / 0.013, 0.0, 1.0) * 28.0
				ok(f[1].z < 0.014 or f[2] > under - 1.0, "%s: the breech is %.1f mm over a hammer at %.1f degrees, %.3f s" % [move, f[1].z * 1000.0, f[2], f[0]])
				ok(f[3] < 0.5 or f[1].z > 0.020, "%s: the carrier up into the breech, %.3f s" % [move, f[0]])
				up = maxf(up, f[3])
			if move == "shot":
				between(_then(film, 0.050)[2], -36.1, -35.9, "it has fallen")
			if move != "idle_a":
				between(up, 10.9, 11.1, move + " lifts the carrier")
			if rounds == 0:
				between(film[-1][1].z, 0.0829, 0.0831, "shot dry it stands open")
				between(film[-1][2], 27.9, 28.1, "with the hammer under it")
				rig.debug_rounds = 1
				rig.reload_stage("end", ViewClip.seconds("acor", "reload_end"))
				film = _film(LOOKS, 0.6)
			ok(film[-1][1].length() < 1e-5 and absf(film[-1][2]) < 0.01 and absf(film[-1][3]) < 0.01, move + ": shut, cocked, the carrier down")
			cam.free()

## The laser rests on the outside of the fore-end, not on what a ray finds through a vent: metal behind about half its base or more, none through it.
func test_the_laser_rests_on_the_wall() -> void:
	for id: String in SOCKETS:
		_begin(id)
		AttachVisuals.mount(rig, ["laser"])
		var unit := rig._model.find_child("Attachment_laser", true, false) as Node3D
		eq(str(unit.get_parent().name), "anchor_laser", id + ": in its socket")
		var x := WeaponView.local_xform(rig._model, unit)
		ok((x.basis * Vector3.DOWN).is_equal_approx(Vector3.LEFT) and (x.basis * Vector3.FORWARD).is_equal_approx(Vector3.FORWARD), id + ": on its side, along the bore")
		var seat := 0
		var looks := 0
		for ahead in range(-34, 42, 5):
			for up in range(-14, 15, 4):
				var at := x.origin + Vector3(0.0, up, -ahead) * 0.001
				var hit := WeaponView.seg_hit(rig._mesh, Vector3(-0.16, at.y, at.z), Vector3(0.0, at.y, at.z))
				looks += 1
				if not hit.is_empty():
					var out: float = (x.origin.x - hit["position"].x) * 1000.0
					ok(out < 2.0, "%s: metal %.1f mm through its base, %d mm ahead, %d up" % [id, out, ahead, up])
					seat += int(out > -2.0)
		ok(seat > looks * 0.45, "%s: %d of %d looks find the wall right behind it" % [id, seat, looks])
		notes.append("%s: the wall behind %d%% of the laser" % [id, seat * 100 / looks])
		cam.free()

func test_the_inspects_show_the_works() -> void:
	_begin("kestrel")
	_play("kestrel", "inspect")
	var film := _film(["barrel", "bolt"], ViewClip.seconds("kestrel", "inspect") + 0.05)
	between(_then(film, 0.79)[1].z, 0.020, 0.022, "the gas block is drawn back on its spring")
	ok(_then(film, 0.83)[1].z < 0.001, "and flies home")
	between(_then(film, 2.2)[2].z, 0.0595, 0.0606, "the bolt is drawn to its stop")
	ok(film[-1][1].length() < 1e-5 and film[-1][2].length() < 1e-5, "all of it home")
	cam.free()
	_begin("acor")
	_play("acor", "inspect")
	film = _film([["gate", Vector3.BACK]], 1.0)
	between(_then(film, 0.7)[1], -32.1, -31.9, "the gate gives under the thumb")
	between(film[-1][1], -0.01, 0.01, "and springs shut")
	cam.free()

## Drawn again with its magazine empty, a rifle still stands open.
func test_a_draw_leaves_an_open_bolt_open() -> void:
	for id: String in ["merlin", "kestrel"]:
		_begin(id, 0)
		var open := _off("bolt").z
		ok(open > 0.055, id + " run dry stands open (%.3f m)" % open)
		_play(id, "draw", 0)
		var knocked := 0.0
		for f: Array in _film(["bolt", "barrel", ["safety", Vector3.RIGHT]], ViewClip.seconds(id, "draw") + 0.2):
			ok(absf(f[1].z - open) < 1e-5, "%s: its bolt is where it was, %.3f s" % [id, f[0]])
			knocked = maxf(knocked, f[2].z)
			ok(f[0] < 0.45 or absf(f[3]) < 0.01 and f[2].length() < 1e-5, id + ": the rest has settled")
		ok(knocked > 0.003, "%s: the catch goes through the metal (%.4f m)" % [id, knocked])
		cam.free()

## On everybody else's body a slow frame is a step of 0.05 s. One that ends just before a hand sets off from the grip to a part must
## not carry it past the whole way there: the hand would still be by the grip while its part is at work.
func test_slow_frames_leave_no_hand_behind() -> void:
	var world := Node3D.new()
	tree.root.add_child(world)
	var off := {}                                        # body -> how far its palm was from the part it has hold of, every time
	var first := {}                                      # body -> its first step, for a later one to end a millisecond before the hand sets off
	for who: Array in [["merlin", "L"], ["acor", "R"]]:
		for rounds: int in [5, 0]:
			var av := Avatar.create(world, who[0], "veto", "attack")
			av.state.weapon_id = who[0]
			av.state.rounds = rounds
			off[av] = []
			av._skeleton.skeleton_updated.connect(func() -> void: _from_its_part(av, off[av]))
			var keys: Array = ViewClip.of(who[0], "shot", rounds == 0)[who[1]]
			var i := 0
			while keys[i + 1][1] == keys[i][1]:
				i += 1
			first[av] = fmod(keys[i][0] + 0.049, 0.05)
	for step in 25:
		for av: Avatar in off:
			Avatar.movie_dt = first[av] if step == 10 else 0.05
			if step == 10:
				av.fire()
			av.apply(av.state)
		await tree.process_frame
	Avatar.movie_dt = -1.0
	for av: Avatar in off:
		var what := "%s, %d left" % [av.state.weapon_id, av.state.rounds]
		ok(not off[av].is_empty() and off[av].max() < 0.03, "%s: the hand is where its part is, metres off: %s" % [what, off[av]])
	world.queue_free()

func _from_its_part(av: Avatar, into: Array) -> void:
	for s in 2:
		var h := av._arms.moves.hand("L" if s == 0 else "R")
		if h.is_empty() or h[0] != h[4] or av._arms._hold(h[0])["on"] not in ["bolt", "lever"]:
			continue
		var hold: Dictionary = av._arms._hold(h[0])
		var place: Vector3 = av._arms.gun.node.transform * (av._arms.gun.gone(hold["on"]) * (hold["at"] as Vector3))
		var bone := AvatarPose.HA_L if s == 0 else AvatarPose.HA_R
		var palm := av._pose.gp[bone] + av._pose.gb[bone] * av._arms._palm[s] / av._pose.unit
		into.append(palm.distance_to(place) * av._pose.unit)
