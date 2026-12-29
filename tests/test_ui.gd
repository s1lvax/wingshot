extends "res://tests/kit.gd"
## The interface against the game's own lists, without opening any of its screens.

func test_every_key_can_be_changed() -> void:
	var offered: Array = UIPrefs.BINDABLE.map(func(b: Array) -> String: return b[0])
	for action: String in offered:
		ok(InputMap.has_action(action), "the Keys page offers '%s', which the game does not know" % action)
	for action: String in InputMap.get_actions():
		ok(action.begins_with("ui_") or action.begins_with("spatial_editor") or action == "pause" or action in offered, "'%s' cannot be changed on the Keys page" % action)

func test_every_weapon_has_a_card() -> void:
	var titles: Array = UI.CATEGORIES.map(func(c: Array) -> String: return c[0])
	for id: String in WeaponDB.WEAPONS:
		ok(UI.category(id) in titles, "%s has no place in the shop: %s" % [id, UI.category(id)])
		ok(UI.weapon_pic(id) != null, "%s has no picture" % id)
		ok(not UI.rifle_stats(id).is_empty(), "%s has no numbers" % id)
	eq(UI.THROWABLES.size(), WeaponDB.GRENADE_CAPS.size(), "throwables shown")

func test_pictures_and_drawings_are_up_to_date() -> void:
	const HOW := ": run tools/ui/weapons_changed.sh"
	for f: String in DirAccess.get_files_at("res://assets/icons"):
		if f.begins_with("weapon-") and f.ends_with(".png.import"):
			var how := ConfigFile.new()
			how.load("res://assets/icons/" + f)
			ok(how.get_value("params", "mipmaps/generate"), f.trim_suffix(".import") + " will look grainy when it is small" + HOW)
	for id: String in WeaponDB.WEAPONS:
		var drawing := "res://assets/ui/wire/%s.res" % id
		if WeaponDB.model_of(id) != id:
			continue
		if not ok(ResourceLoader.exists(drawing), id + " has no line drawing" + HOW):
			continue
		var gun := WeaponDB.get_world_model(id, "carbon")
		var off := Stage3D._aabb(gun).size.distance_to((load(drawing) as Mesh).get_aabb().size)
		note("%s: drawing and model differ by %.1f mm" % [id, off * 1000.0])
		ok(off < 0.02, id + " has changed since its line drawing was made" + HOW)
		gun.free()

func test_a_second_match_loads_too() -> void: # everything is in memory by then
	var held: Array = WeaponDB.WEAPONS.keys().map(func(id: String) -> Resource: return load(WeaponDB.get_model_path(id)))
	for who in ["veto", "radar"]:
		held.append(load("res://assets/models/characters/%s.glb" % who))
	var screen := LoadingScreen.new()
	tree.root.add_child(screen)
	var ready := [false]
	(func() -> void:
		await screen.run("snd", "ribeira")
		ready[0] = true).call()
	var until := Time.get_ticks_msec() + 4000
	while not ready[0] and Time.get_ticks_msec() < until:
		await tree.process_frame
	ok(ready[0], "the loading picture never ends with all %d models in memory" % held.size())
	screen.queue_free()
