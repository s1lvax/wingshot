extends Node3D
## Screenshot and frame-rate run for the dressing work. Starts the real game, deploys a match with bots, then puts
## a camera at standing eye height in ten places. Run:
##   godot --path . res://scenes/DressShots.tscn --audio-driver Dummy -- --dress-shots <dir> [--only NAME]

const EYE := 1.64
## name, feet position, point looked at
const SHOTS: Array = [
	["01_cais", Vector3(-20.0, 0.0, 46.6), Vector3(14.0, 0.6, 56.0)],
	["02_rua_do_mercado", Vector3(-36.9, 0.0, 43.2), Vector3(-38.2, 2.2, 10.0)],
	["03_escadaria", Vector3(0.6, 0.0, 27.5), Vector3(0.0, 4.0, 6.0)],
	["04_beco_do_eletrico", Vector3(32.2, 0.0, 41.0), Vector3(33.0, 2.0, 12.0)],
	["05_adega", Vector3(19.2, 0.0, 13.2), Vector3(20.0, 0.6, -8.0)],
	["06_praca", Vector3(3.5, 3.2, 4.6), Vector3(-1.0, 4.6, -16.0)],
	["07_ponte_janela", Vector3(0.9, 6.4, -17.6), Vector3(0.9, 1.5, 20.0)],
	["08_mercado", Vector3(-20.5, 3.2, -15.0), Vector3(-37.5, 6.0, -24.5)],
	["09_estacao", Vector3(27.5, 3.2, -19.0), Vector3(43.5, 4.6, -27.0)],
	["10_miradouro", Vector3(12.0, 3.2, -47.5), Vector3(-9.0, 4.6, -58.0)],
	# extra looks at single things, for judging props at play distance
	["x1_fonte", Vector3(5.5, 3.2, 1.5), Vector3(0.0, 4.0, -5.0)],
	["x2_posto", Vector3(-38.0, 0.0, 33.0), Vector3(-38.0, 1.0, 43.0)],
	["x3_rio", Vector3(-2.0, 0.0, 50.5), Vector3(12.0, -0.5, 59.0)],
	["x4_entulho", Vector3(30.4, 0.0, 15.5), Vector3(37.0, 1.2, 9.0)],
	["x5_funicular", Vector3(37.0, 3.2, -22.0), Vector3(43.8, 4.6, -26.5)],
	["x6_cruzamento", Vector3(1.0, 0.0, 36.2), Vector3(-14.0, 1.2, 32.3)],
	["x9_barco", Vector3(19.0, 0.0, 45.6), Vector3(25.0, 0.5, 50.2)],
	["xa_gerador", Vector3(34.6, 3.2, -24.6), Vector3(32.2, 3.8, -26.9)],
	["y1_mare_cais", Vector3(-6.0, 0.0, 51.0), Vector3(6.0, -0.2, 56.5)],
	["y2_mare_adega", Vector3(20.0, -1.0, 1.5), Vector3(19.5, -1.0, -8.0)],
	["y0_adega_seca", Vector3(20.0, -1.0, 1.5), Vector3(19.5, -1.0, -8.0)],
	["y3_seco_viela", Vector3(-12.5, 0.0, 15.8), Vector3(-18.0, 0.0, 15.8)],
	["y4_queimado_viela", Vector3(-12.5, 0.0, 15.8), Vector3(-18.0, 0.0, 15.8)],
	["y5_aves", Vector3(3.6, 0.0, 47.4), Vector3(2.0, 1.8, 45.2)],
	["y6_aves_voo", Vector3(3.6, 0.0, 47.4), Vector3(2.0, 2.4, 45.2)],
	["wa_cozinha", Vector3(-12.2, 0.0, 15.2), Vector3(-12.15, 0.85, 12.9)],
	["wb_estatua", Vector3(-10.6, 3.2, -47.3), Vector3(-11.4, 3.6, -49.4)],
	["wc_avisos", Vector3(40.4, 3.2, -3.4), Vector3(39.8, 3.7, -5.7)],
	["wd_riscos", Vector3(-44.2, 3.2, -10.8), Vector3(-46.0, 4.675, -10.8)],
	["we_cravo", Vector3(-11.2, 3.2, -22.3), Vector3(-11.4, 4.4, -21.0)],
	["wf_galo", Vector3(-18.9, 3.2, -8.3), Vector3(-20.5, 4.4, -8.95)],
	["wg_fado", Vector3(-43.7, 3.2, 4.6), Vector3(-46.0, 4.45, 5.0)],
	["wh_desenho", Vector3(-20.0, 0.0, 16.4), Vector3(-20.0, 1.15, 17.5)],
	["wj_faixa_perto", Vector3(7, 0, 0), Vector3.ZERO],
	["wj_faixa_20m", Vector3(20, 0, 0), Vector3.ZERO],
	["wj_retrato_longe", Vector3(-14.0, 3.2, -6.15), Vector3(-21.7, 4.95, -6.15)],
	["z1_zona_a", Vector3(-23.6, 3.2, -19.8), Vector3(-30.0, 3.2, -24.0)],
	["z1_zona_b", Vector3(35.6, 3.2, -19.0), Vector3(32.6, 3.2, -26.0)],
	["eg_painting", Vector3(-20.07, 3.31, -6.15), Vector3(-21.67, 4.95, -6.15)],
	["eg_banner", Vector3(0, 0, 0), Vector3.ZERO],   # stands 8 m in front of the banner, wherever it hangs
	["wj_retrato", Vector3(-19.2, 3.2, -6.15), Vector3(-21.7, 4.95, -6.15)],
	["wi_mesa", Vector3(-19.4, 3.2, -9.6), Vector3(-21.1, 3.8, -11.1)],
	["x7_acampamento_a", Vector3(-29.0, 3.2, -24.0), Vector3(-30.0, 3.5, -29.5)],
	["x8_acampamento_b", Vector3(32.0, 3.2, -24.5), Vector3(27.5, 3.5, -26.0)],
]

func _ready() -> void:
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	var args := OS.get_cmdline_user_args()
	var out_dir := "/home/ravn/.cache/wingshot-lab/g/dress-tmp/shots"
	var only := ""
	var i := args.find("--dress-shots")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	i = args.find("--only")
	if i >= 0 and i + 1 < args.size():
		only = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	await get_tree().create_timer(1.0).timeout
	main.call("_on_deploy", "snd", "ribeira")
	await get_tree().create_timer(1.0).timeout
	var player: Node3D = main.get("player")
	var fov: float = (player.get("camera") as Camera3D).fov
	player.visible = false
	player.call("set_viewmodel_active", false)
	(main.get("ui").get("hud_root") as CanvasItem).visible = false
	var cam := Camera3D.new()
	cam.fov = fov
	cam.near = 0.05
	cam.far = 600.0
	add_child(cam)
	cam.current = true
	var report := PackedStringArray()
	for s: Array in SHOTS:
		var shot_name: String = s[0]
		var wanted := only == ""
		for part in only.split(",", false):   # --only takes a list: a,b,c
			wanted = wanted or shot_name.contains(part)
		if not wanted:
			continue
		var map_root := main.find_child("Dressing", true, false).get_parent()
		Dressing.set_tide(map_root, shot_name.begins_with("y1") or shot_name.begins_with("y2"), 0.0)
		Dressing.birds_lift(map_root, -1)  # no flock: only tells the dressing the game drives the birds, so the camera does not scare them
		Dressing.reset_round(map_root)
		Dressing.set_scorched(map_root, "viela", shot_name.begins_with("y4"))
		cam.fov = 42.0 if shot_name.begins_with("eg_") else fov   # close-ups: a longer lens, so the subject fills the frame
		cam.global_position = (s[1] as Vector3) + Vector3(0, EYE, 0)
		cam.look_at(s[2] as Vector3, Vector3.UP)
		if shot_name == "eg_banner" and DressStory.banner_at != Vector3.INF:
			cam.global_position = DressStory.banner_at + DressStory.banner_normal * 8.0
			cam.look_at(DressStory.banner_at, Vector3.UP)
		if shot_name.contains("faixa") and DressStory.banner_at != Vector3.INF:
			# the banner finds its own wall: stand in front of it, s[1].x metres back
			var back: Vector3 = DressStory.banner_at + DressStory.banner_normal * (s[1] as Vector3).x
			cam.global_position = Vector3(back.x, DressStory.banner_at.y - 4.2 + EYE, back.z)
			cam.look_at(DressStory.banner_at, Vector3.UP)
		for _f in 40:
			cam.make_current()  # the menu's fly-through camera and the player's both grab the view: take it back every frame
			await get_tree().process_frame
		var t0 := Time.get_ticks_usec()
		var frames := 0
		while Time.get_ticks_usec() - t0 < 1500000:
			cam.make_current()
			await get_tree().process_frame
			frames += 1
		var fps := float(frames) * 1000000.0 / float(Time.get_ticks_usec() - t0)
		if shot_name.begins_with("y1"):
			Dressing.splash(map_root, Vector3(1.5, -0.02, 55.3), 1.5)
			await get_tree().create_timer(0.22).timeout
		if shot_name.begins_with("y6"):
			Dressing.birds_lift(map_root, 0, Vector3(3.6, 0.0, 49.0))
			await get_tree().create_timer(0.3).timeout
		cam.make_current()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, shot_name])
		var draws := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		var line := "%s fps=%.0f draws=%d tris=%d size=%s" % [shot_name, fps, draws, prims, str(get_viewport().get_visible_rect().size)]
		print(line)
		report.append(line)
		var dress := main.find_child("Dressing", true, false)
		if dress != null:
			Dressing.print_stats(dress, cam, shot_name)
	var f := FileAccess.open(out_dir + "/fps.txt", FileAccess.WRITE)
	f.store_string("\n".join(report) + "\n")
	f.close()
	print("DRESS_SHOTS_DONE ", out_dir)
	get_tree().quit(0)
