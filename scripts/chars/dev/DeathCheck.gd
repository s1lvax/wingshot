extends Node
## Do the dead lie down? Plays a real bot match and follows every body from its death on, reading the pose the
## graphics card gets (not the one the scripts think they set). A body whose head is still up 1.5 s later is a fault.
##   scripts/chars/tools/offscreen.sh godot --path . res://scripts/chars/dev/death_check.tscn -- --host --mode ffa --autoplay [--sec 60] [--out dir]
## In a headless run there is no graphics card: the final scripted pose is read instead.

var sec := 60.0
var out := ""
var t := 0.0
var cam: Camera3D
var watch := {}          # instance id of the avatar -> {since, shots, ...}
var counts := {"deaths": 0, "standing": 0, "ok": 0, "at_rest": 0}
var pictures := 6
var busy := false

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--sec" in args:
		sec = float(args[args.find("--sec") + 1])
	if "--out" in args:
		out = args[args.find("--out") + 1]
		DirAccess.make_dir_recursive_absolute(out)
	MatchManager.config["buy_time"] = 2.0
	add_child((load("res://scenes/Main.tscn") as PackedScene).instantiate())
	cam = Camera3D.new()
	cam.far = 400.0
	add_child(cam)
	process_priority = 1000

## Where a bone is drawn, in the world.
static func drawn(av: Avatar, bone: String) -> Vector3:
	var sk := av._skeleton
	if DisplayServer.get_name() == "headless" or av._mesh.get_skin_reference() == null:
		return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin
	var ref := av._mesh.get_skin_reference()
	var skin := ref.get_skin()
	for i in skin.get_bind_count():
		if skin.get_bind_name(i) == bone or (skin.get_bind_name(i) == &"" and skin.get_bind_bone(i) == sk.find_bone(bone)):
			return av._mesh.global_transform * (RenderingServer.skeleton_bone_get_transform(ref.get_skeleton(), i) * skin.get_bind_pose(i).affine_inverse()).origin
	return Vector3.INF

func _process(delta: float) -> void:
	t += delta
	var mm := MatchManager
	if mm.map == null:
		return
	for av: Avatar in get_tree().get_nodes_in_group(&"avatars"):
		var key := av.get_instance_id()
		if not av.is_dead():
			watch.erase(key)
			continue
		if not watch.has(key):
			watch[key] = {"since": t, "state": "%s %s, level %d, every %s, hold %s" % [av.combatant_id, av._state_name, av._level, av._pose.keep_pose, av._pose.hold_pose], "told": false, "weapon": av.state.weapon_id, "low": false}
			counts["deaths"] += 1
		var w: Dictionary = watch[key]
		var age: float = t - float(w["since"])
		if age < 1.5:
			continue
		var head := drawn(av, "Head")
		var hips := drawn(av, "Hips")
		var ground := head.y
		if mm.map.raycast(head + Vector3(0, 0.3, 0), Vector3.DOWN, 12.0):
			ground = head.y + 0.3 - mm.map.hit_dist
		if head.y - ground > 0.75 and not w["told"]:
			w["told"] = true
			counts["standing"] += 1
			var sk := av._skeleton
			print("DEATH STANDING %.1fs after: %s | drawn head %.2f hips %.2f over the ground, scripted head %.2f | ragdoll active %s asleep %s age %.2f head point %.2f | pose active %s, tree active %s, visible %s, playback %s, at %s" % [
				age, w["state"], head.y - ground, hips.y - ground, (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head")).origin).y - ground,
				av._ragdoll.active, av._ragdoll.asleep, av._ragdoll.age, av._ragdoll.point(AvatarRagdoll.P.HEAD).y - ground if av._ragdoll.active else -1.0,
				av._pose.active, av._tree.active, av.is_visible_in_tree(), mm.playback["active"], head])
			_picture(av, head)
		elif not w["told"]:
			if not w["low"]:
				w["low"] = true
				counts["ok"] += 1
			if av._ragdoll.asleep and not w.has("rest"):
				w["rest"] = true
				counts["at_rest"] += 1
	if t > sec:
		print("DEATH totals %s" % counts)
		print("DEATH_DONE")
		get_tree().quit()

func _picture(av: Avatar, at: Vector3) -> void:
	if out == "" or busy or pictures <= 0 or DisplayServer.get_name() == "headless":
		return
	busy = true
	pictures -= 1
	var prev := get_viewport().get_camera_3d()
	cam.global_position = at + Vector3(2.4, 0.4, 2.4)
	cam.look_at(at - Vector3(0, 0.5, 0))
	for k in 2:
		cam.make_current()
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/standing_%d_%s.png" % [out, pictures, av.combatant_id])
	if is_instance_valid(prev):
		prev.make_current()
	busy = false
