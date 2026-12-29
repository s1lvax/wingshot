extends Node
## Runs the real game and photographs one body of each side from outside: side-on from near, and from 20 m.
##   scripts/chars/tools/offscreen.sh godot --path . res://scripts/chars/dev/match_look.tscn -- --host --mode snd --look <dir>

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[args.find("--look") + 1] if "--look" in args else "/tmp/look"
	DirAccess.make_dir_recursive_absolute(out)
	add_child((load("res://scenes/Main.tscn") as PackedScene).instantiate())
	var cam := Camera3D.new()
	add_child(cam)
	await get_tree().create_timer(4.0).timeout
	var done := {}
	for n in find_children("Avatar", "Node3D", true, false):
		var b := n as Avatar
		if b == null or not b.visible or b.first_person or done.has(b.team):
			continue
		done[b.team] = true
		var fwd := Basis(Vector3.UP, b.state.aim_yaw) * Vector3.FORWARD
		var side := fwd.cross(Vector3.UP)
		var chest := b.global_position + Vector3(0, 0.95, 0)
		for view: Array in [["side", side * 4.2, 28.0], ["20m", (fwd + side * 0.7).normalized() * 20.0, 22.0], ["20m_game_view", (fwd + side * 0.7).normalized() * 20.0, 75.0]]:
			var off: Vector3 = view[1]
			# stand where nothing is in the way
			for flip: float in [1.0, -1.0]:
				var q := PhysicsRayQueryParameters3D.create(chest, chest + Vector3(off.x * flip, 0.4, off.z) , 1)
				if b.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
					off = Vector3(off.x * flip, 0.4, off.z)
					break
			cam.fov = view[2]
			cam.global_position = chest + off
			cam.look_at(chest)
			for k in 2:
				cam.make_current()
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%s_%s.png" % [out, b.team, view[0], b.state.weapon_id])
	print("LOOK_DONE ", out)
	get_tree().quit()
