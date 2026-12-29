extends "res://tests/match_kit.gd"
## A host and a player with another version never get as far as a match: the player hears which version the host has.

const PORT := 47931

func _guest(says: String) -> Node:
	var g: Node = load("res://scripts/net/NetManager.gd").new()
	g.name = "Guest"
	var holder := Node.new()
	holder.name = "GuestSide"
	tree.root.add_child(holder)
	tree.set_multiplayer(SceneMultiplayer.new(), holder.get_path())
	g.version = says
	holder.add_child(g)
	return g

func _done(g: Node) -> void:
	g.close_network()
	tree.set_multiplayer(null, g.get_parent().get_path())
	g.get_parent().free()

func test_another_version_is_turned_away() -> void:
	var nm: Node = tree.root.get_node("NetManager")
	mm = tree.root.get_node("MatchManager")
	ok(nm.version == ProjectSettings.get_setting("application/config/version"), "the version comes from the project settings")
	ok(nm.host_game(PORT, true), "hosting on %d" % PORT)
	var g := _guest("9.9.9")
	var heard: Array = []
	g.version_mismatch.connect(func(v: String) -> void: heard.append(v))
	g.connection_lost.connect(func(_r: String) -> void: heard.append("lost"))
	g.join_game("127.0.0.1", PORT)
	var until := Time.get_ticks_msec() + 4000
	while heard.is_empty() and Time.get_ticks_msec() < until:
		await tree.process_frame
	for i in 20:
		await tree.process_frame
	ok(heard == [nm.version], "the player hears the host's version once and nothing else: %s" % [heard])
	ok(g.last_address == "127.0.0.1" and g.last_port == PORT, "it remembers where it wanted to go")
	ok(not g.is_connected_client, "it has left")
	ok(nm.connected_peers.is_empty(), "the host never counted it as a player: %s" % [nm.connected_peers])
	_done(g)
	nm.close_network()

func test_versions_compare() -> void:
	var boot: Node = tree.root.get_node("Boot")
	ok(boot.newer("0.2.0", "0.1.9") and boot.newer("0.10.0", "0.9.0") and boot.newer("1.0", "0.9.9"), "newer")
	ok(not boot.newer("0.1.0", "0.1.0") and not boot.newer("0.1", "0.1.0") and not boot.newer("0.1.0", "0.2"), "not newer")
	ok(not boot.can_update("99.0.0"), "from source there is no starter, so no update button")
