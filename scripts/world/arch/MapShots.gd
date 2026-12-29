class_name MapShots
extends RefCounted
## Eye-height screenshots of named places, for judging the map: `-- --map-shots <dir> [--map <id>] [--bench]`.
## No weapon and no HUD: only what the map looks like from where a player stands.

const EYE := 1.62
# name, feet position, point looked at
const RIBEIRA: Array = [
	["01_cais", Vector3(-8, 0, 53), Vector3(-22, 4.5, 40)],
	["02_rua_do_mercado", Vector3(-37.6, 0, 41), Vector3(-38.4, 2.6, 10)],
	["03_escadaria", Vector3(0.6, 0, 28.5), Vector3(-0.4, 3.4, 6)],
	["04_beco_do_eletrico", Vector3(32.6, 0, 41), Vector3(32.9, 2.4, 15)],
	["05_adega", Vector3(19.6, 0, 11.5), Vector3(20, 0.6, 0)],
	["06_praca", Vector3(6.8, 3.2, 2.5), Vector3(-3, 5.2, -16)],
	["07_ponte_janela", Vector3(0, 6.4, -18.4), Vector3(0.6, 5.0, 8)],
	["08_mercado_dentro", Vector3(-20, 3.2, -31), Vector3(-38, 7.5, -20)],
	["09_estacao_dentro", Vector3(33.5, 3.2, -27), Vector3(43, 7.2, -14)],
	["10_miradouro", Vector3(6, 3.2, -53), Vector3(-6, 5.5, -30)],
	["11_largo_do_mercado", Vector3(-28.6, 3.2, 3.5), Vector3(-33, 6, -12)],
	["12_viela", Vector3(-9.5, 0, 15.9), Vector3(-30, 3.0, 15.6)],
	["13_arcada", Vector3(-32.2, 0, 29), Vector3(-32.4, 1.6, 8)],
	["14_entulho", Vector3(32, 0, 18), Vector3(40, 2.5, 10)],
	["15_rua_de_baixo", Vector3(-28, 0, 34), Vector3(20, 3.5, 33)],
	["16_rua_de_tras", Vector3(18, 3.2, -24.5), Vector3(-12, 5.5, -25)],
	["17_adro_da_estacao", Vector3(24, 3.2, 2), Vector3(38, 6, -8)],
	["18_adega_dentro", Vector3(19.4, -1, 2), Vector3(19.4, 0.4, -14)],
	["19_mercado_bancas", Vector3(-29, 3.2, -24.5), Vector3(-33, 5.0, -13)],
	["20_bilheteira", Vector3(35.6, 3.2, -9.5), Vector3(32, 4.9, -12)],
	["29_brecha_cafe", Vector3(-18.5, 3.2, -6), Vector3(-20, 4.6, -12)],
	["30_lintel", Vector3(-11, 3.2, -22.5), Vector3(-16, 4.6, -24.7)],
	["31_arco_quintal", Vector3(-27.5, 3.2, -42.5), Vector3(-30.3, 4.8, -37)],
	["32_cafe_arco", Vector3(-8.5, 3.2, -4), Vector3(-13, 4.6, -6.1)],
	["33_estacao_brecha", Vector3(15.5, 3.2, -22.6), Vector3(22, 5.4, -25)],
	["34_estacao_norte", Vector3(33, 3.2, -44), Vector3(36.5, 5.0, -37)],
	["35_bilheteira_brecha", Vector3(16.5, 3.2, -9.2), Vector3(22, 4.6, -10.2)],
	["36_bilheteira_janela", Vector3(29.5, 3.2, -0.5), Vector3(28.5, 4.6, -5.7)],
	["37_arco_abobada", Vector3(1.5, 3.2, -9), Vector3(0, 4.6, -16)],
	["38_muro_caido", Vector3(-9, 3.2, -50), Vector3(-16, 5.5, -53)],
	["39_muro_portao", Vector3(15, 3.2, -50), Vector3(22, 6, -54.5)],
	["40_armazem_n", Vector3(19, 0, 24.5), Vector3(22, 2.6, 30)],
	["41_armazem_brecha", Vector3(34.5, 0, 40.5), Vector3(30, 1.6, 37)],
	["42_tasca", Vector3(34.4, 0, 16.4), Vector3(35.7, 1.3, 20.4)],
	["43_padaria", Vector3(-36.5, 0, 17), Vector3(-42, 1.5, 22)],
	["44_ar_largo", Vector3(-38, 3.2, 3), Vector3(-46, 7, -8)],
	["45_ar_tras_w", Vector3(-4, 3.2, -22.5), Vector3(-15.7, 6.8, -27)],
	["46_ar_tras_e", Vector3(10, 3.2, -22.5), Vector3(22, 6.8, -26)],
	["47_ar_ponte", Vector3(-9.8, 3.2, -6.2), Vector3(1.0, 6.6, -16)],
	["21_estacao_linha", Vector3(40.5, 4.0, -11), Vector3(43.5, 4.2, -30)],
	["22_painel_caravelas", Vector3(4.6, 3.2, -11.2), Vector3(5.56, 5.2, -16)],
	["23_relogio", Vector3(36.2, 3.2, 1.5), Vector3(36.25, 7.2, -5.7)],
	["24_avisos", Vector3(40.4, 3.2, -3.6), Vector3(39.8, 4.85, -5.7)],
	["25_placa_camoes", Vector3(-5.3, 3.2, -47.2), Vector3(-4.75, 4.9, -45)],
	["26_estatua", Vector3(-12.9, 3.2, -53.2), Vector3(-11.4, 4.0, -50)],
	["48_aviso_fonte", Vector3(1.7, 3.2, 1.2), Vector3(-0.1, 4.2, -4.5)],
	["49_aviso_zona", Vector3(-39.0, 0, 38.2), Vector3(-34, 2.7, 41.4)],
	["50_placa_beco", Vector3(27.2, 0, 26.2), Vector3(29.4, 2.3, 30)],
]

static func run(main: Node, out_dir: String, with_bench: bool) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var tree := main.get_tree()
	var ui: Node = main.get("ui")
	if ui != null:
		ui.set("visible", false)
		# the menu flies a camera of its own through the town: stop it, ours is the one that counts
		var fly: Node = ui.get("menu_camera")
		if fly != null:
			fly.set_process(false)
	# the game's own frame work flies the menu camera round the town: not while we take pictures
	main.set_process(false)
	var cam := Camera3D.new()
	cam.fov = 78.0
	cam.near = 0.05
	cam.far = 600.0
	main.add_child(cam)
	cam.current = true
	var shots: Array = RIBEIRA.duplicate()
	var args := OS.get_cmdline_user_args()
	# the shop and the kitchen are wherever the plan of the fronts put them
	var map0: MapBuilder = main.get("map_builder")
	var seen_ads: Dictionary = {}
	for sp: Dictionary in (map0.arch.get("spots", []) as Array) if map0 != null else []:
		if str(sp["kind"]) == "ad_ghost" and str(sp["text"]).is_valid_int() and not seen_ads.has(str(sp["text"])):
			seen_ads[str(sp["text"])] = true
			var apos: Vector3 = sp["pos"]
			var afeet: Vector3 = apos + (sp["normal"] as Vector3) * 5.5 + (sp["right"] as Vector3) * 1.5
			afeet.y = map0.arch_floor_below(Vector3(afeet.x, apos.y, afeet.z))
			if not is_finite(afeet.y) or apos.y - afeet.y > 12.0:
				afeet.y = apos.y - 4.0
			shots.append(["28_anuncio_" + str(sp["text"]), afeet, apos])
			print("AD %s at %s" % [sp["text"], apos])
		if str(sp["kind"]) == "story_barricade" or str(sp["kind"]) == "story_kitchen":
			var at: Vector3 = sp["pos"]
			var out: Vector3 = sp["normal"]
			var right: Vector3 = sp["right"]
			var feet: Vector3 = at + out * 3.0 + right * 0.5
			feet.y = map0.arch_floor_below(Vector3(feet.x, at.y, feet.z))
			if not is_finite(feet.y):
				feet.y = at.y - 1.3
			shots.append(["27_" + str(sp["kind"]).trim_prefix("story_"), feet, at])
			print("STORY %s at %s facing %s" % [sp["kind"], at, out])
	if "--only" in args:
		var want: String = args[args.find("--only") + 1]
		if "," in want:
			# a list: just those
			shots = shots.filter(func(x: Array) -> bool: return str(x[0]).substr(0, 2) in want.split(","))
		else:
			shots = shots.filter(func(x: Array) -> bool: return str(x[0]).substr(0, 2) >= want.substr(0, 2))
	if "--map" in args:
		var id: String = args[args.find("--map") + 1]
		var mb: MapBuilder = main.get("map_builder")
		mb.build_map(id)
		shots = []
		var n := 0
		for i in range(0, mb.waypoints.size(), maxi(1, mb.waypoints.size() / 8)):
			var p := mb.waypoints[i]
			shots.append(["%s_%02d" % [id, n], p, Vector3(0, p.y + 2.0, 0) if p.length() > 6.0 else p + Vector3(10, 2, 10)])
			n += 1
	await tree.create_timer(2.0).timeout
	var lines: PackedStringArray = []
	for s: Array in shots:
		var eye: Vector3 = (s[1] as Vector3) + Vector3(0, EYE, 0)
		cam.current = true
		cam.global_position = eye
		cam.look_at(s[2] as Vector3, Vector3.UP)
		# a respawn, a new round or the menu hands the view to another camera: take it back every frame
		var until := Time.get_ticks_msec() + 700
		while Time.get_ticks_msec() < until:
			cam.make_current()
			await tree.process_frame
		if with_bench:
			var t0 := Time.get_ticks_usec()
			var n := 0
			while Time.get_ticks_usec() - t0 < 1500000:
				await tree.process_frame
				n += 1
			var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / float(n)
			lines.append("%s  %.2f ms  %.0f fps  draws %d  prims %d" % [s[0], ms, 1000.0 / ms,
				int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)),
				int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))])
		cam.make_current()
		await RenderingServer.frame_post_draw
		main.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, s[0]])
	if with_bench:
		var f := FileAccess.open(out_dir + "/bench.txt", FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
		print("\n".join(lines))
	tree.quit()
