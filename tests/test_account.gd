extends "res://tests/kit.gd"
## The account client (AccountManager) against the real server (tools/accounts/server.py), in a process of its own whose
## user folder is a temporary one: nothing here ever touches the owner's files or the server on the internet.

const FALCON := "secret one"
const PORT := 8793

var am: Node
var mm: Node
var gc: Node
var heard := [] # [signal, args...] in the order they came
var server := 0

func test_the_account_goes_with_the_player() -> void:
	if not "--boxed" in OS.get_cmdline_user_args():
		_in_a_box()
		return
	am = tree.root.get_node("AccountManager")
	mm = tree.root.get_node("MatchManager")
	gc = tree.root.get_node("GameConfig")
	am.auth_changed.connect(func(on: bool, who: String) -> void: heard.append(["auth", on, who]))
	am.sync_finished.connect(func(good: bool, msg: String) -> void: heard.append(["sync", good, msg]))
	am.server_url = "http://127.0.0.1:%d" % PORT
	am.settle_sec = 0.2
	await _serve()
	mm.load_profile("user://wingshot_profile.cfg")
	UIPrefs.load_all() # (the interface does this as it starts)
	await am.begin()
	await _without_an_account()
	await _a_new_account()
	await _two_machines()
	await _out_and_in_again()
	await _others_on_this_machine()
	await _started_again()
	await _the_line_and_the_session()
	_nonsense()
	_the_blades()
	_the_operators()
	OS.kill(server)

func _in_a_box() -> void:
	var box := DirAccess.create_temp("wingshot-account")
	var was := OS.get_environment("XDG_DATA_HOME")
	OS.set_environment("XDG_DATA_HOME", box.get_current_dir())
	var out := []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"),
		"-s", "tests/run.gd", "--", "--only", "test_account.gd", "--boxed"], out, true)
	if was == "":
		OS.unset_environment("XDG_DATA_HOME")
	else:
		OS.set_environment("XDG_DATA_HOME", was)
	for line: String in out[0].split("\n"):
		if line.begins_with("        "):
			failures.append(line.strip_edges())
	ok(code == 0 and "1 passed, 0 failed" in out[0], "the run in its own folder:\n" + str(out[0]).right(1500))

func _serve() -> void:
	OS.set_environment("PORT", str(PORT))
	OS.set_environment("DB_PATH", ProjectSettings.globalize_path("user://accounts.db"))
	server = OS.create_process("python3", [ProjectSettings.globalize_path("res://tools/accounts/server.py")])
	for i in 50:
		if (await am._ask(HTTPClient.METHOD_GET, "/api/health"))["ok"]:
			return
		await tree.create_timer(0.1).timeout
	ok(false, "the server answers")

## Does something and waits for what comes of it: every `heard` from then to the sync_finished.
func _after(what: Callable) -> Array:
	heard.clear()
	what.call()
	var until := Time.get_ticks_msec() + 12000
	while not heard.any(func(h: Array) -> bool: return h[0] == "sync") and Time.get_ticks_msec() < until:
		await tree.process_frame
	return heard.duplicate()

const SYNCED := ["sync", true, "Synced"]

func _up_there() -> Dictionary:
	var got: Dictionary = await am._ask(HTTPClient.METHOD_GET, "/api/me")
	return JSON.to_native(got["data"]) if not got["data"].is_empty() else {}

## Another machine of the same player saves a career this far.
func _elsewhere(xp: int) -> void:
	var b := await _up_there()
	b["profile"]["xp"] = xp
	ok((await am._ask(HTTPClient.METHOD_PUT, "/api/save", {"data": JSON.from_native(b)}))["ok"], "saved from elsewhere")

func _play(xp: int) -> void:
	mm.profile["xp"] = xp
	mm.save_profile()

func _without_an_account() -> void:
	eq([am.is_logged_in(), am.current_username(), am.get_status()], [false, "", "Signed out"], "nobody at first")
	eq(await _after(am.save_cloud), [["sync", false, "Not signed in"]], "nothing to save to")
	var right: String = am.server_url
	am.server_url = "http://127.0.0.1:9" # (nothing listens there)
	eq(await _after(am.login.bind("Falcon", FALCON)), [["sync", false, "Offline"]], "no line: it says so, and no more")
	am.server_url = right
	_play(5000)
	ok(not FileAccess.file_exists(am.PATH), "without an account there is no file")

func _a_new_account() -> void:
	mm.profile["mastery"] = {"merlin": 30.25}
	mm.profile["classes"][1]["melee"] = "butterfly"
	mm.profile["milestones"] = {5: 2, 10: 1} # (whole numbers as keys: plain JSON would lose them)
	gc.mouse_sensitivity = 0.0031
	gc.crosshair_color = Color(0.1, 0.2, 0.3, 0.4)
	gc.finishes = {"acor": "gilt"}
	gc.save_settings()
	UIPrefs.set_operator("attack", UI.OPERATORS["attack"][1])
	var key := InputEventKey.new()
	key.physical_keycode = KEY_T
	UIPrefs.rebind("reload", key)
	eq(await _after(am.register.bind("Falcon", FALCON)), [["auth", true, "Falcon"], SYNCED], "a new account")
	eq([am.is_logged_in(), am.current_username(), am.get_status(), gc.player_name], [true, "Falcon", "Synced", "Falcon"], "signed in, and called so in the match: no other name was chosen")
	eq(await _up_there(), am.export_bundle(), "all of it is on the server, every number and colour as it was")
	eq((await _up_there())["ui_prefs"]["keys"], {"reload": ["key", KEY_T]}, "with the one key that is not where it was")
	ok(not (await _up_there())["settings"].has("graphics_quality"), "what belongs to the machine stays")
	eq(int(FileAccess.get_unix_permissions(am.PATH)), 384, "the file with the token is the owner's alone")
	ok(not FALCON in FileAccess.get_file_as_string(am.PATH), "and the password is nowhere in it")
	heard.clear()
	gc.base_fov = 101.0
	gc.save_settings()
	gc.base_fov = 102.0
	gc.save_settings()
	eq(am.get_status(), "Pending", "a setting has changed")
	eq([await _after(func() -> void: pass), am.get_status(), (await _up_there())["settings"]["base_fov"]], [[SYNCED], "Synced", 102.0], "a moment later it is up there, both changes in one")
	eq((await _after(_play.bind(6000))), [SYNCED], "a match is over")
	eq((await _up_there())["profile"]["xp"], 6000, "and its XP is up there")

func _two_machines() -> void:
	await _elsewhere(9000)
	eq([await _after(am.load_cloud), mm.profile["xp"]], [[SYNCED], 9000], "played on another machine: it comes here")
	var file := ConfigFile.new()
	file.load("user://wingshot_profile.cfg")
	eq([file.get_value("profile", "xp"), file.get_value("profile", "milestones")], [9000, {5: 2, 10: 1}], "and into this machine's own file")
	eq([mm.profile["classes"][1]["melee"], file.get_value("profile", "classes")[1]["melee"]], ["butterfly", "butterfly"], "with the blade of each class")
	await _elsewhere(9500)
	eq([await _after(_play.bind(12000)), (await _up_there())["profile"]["xp"]], [[SYNCED], 12000], "both have played: the one that is further stays")
	await _elsewhere(20000)
	eq([await _after(_play.bind(12500)), mm.profile["xp"], (await _up_there())["profile"]["xp"]], [[SYNCED], 20000, 20000], "the other way round too")

func _out_and_in_again() -> void:
	heard.clear()
	am.logout()
	eq([heard, am.is_logged_in(), am.current_username(), am.get_status()], [[["auth", false, ""]], false, "", "Signed out"], "out, at once")
	eq(mm.profile["xp"], 20000, "the career stays on the machine")
	_play(21000)
	eq(await _after(am.login.bind("Falcon", "secret two")), [["sync", false, "Wrong name or password"]], "a wrong password")
	eq(await _after(am.login.bind("falcon", FALCON)), [["auth", true, "Falcon"], SYNCED], "in again")
	eq((await _up_there())["profile"]["xp"], 21000, "with what was played in between")

func _others_on_this_machine() -> void:
	am.logout()
	eq(await _after(am.register.bind("Raven", "secret three")), [["auth", true, "Raven"], SYNCED], "a friend makes an account here")
	eq([mm.profile["xp"], (await _up_there())["profile"]["xp"], mm.profile["packs"]["field"], gc.player_name], [0, 0, 1, "Raven"], "and starts at nothing, not with Falcon's career or name")
	var line: String = am.server_url
	am.server_url = "http://127.0.0.1:9"
	eq(await _after(_play.bind(700)), [["sync", false, "Offline"]], "they play without a line")
	am.logout()
	am.server_url = line
	await _after(am.login.bind("Falcon", FALCON))
	eq([mm.profile["xp"], gc.player_name], [21000, "Falcon"], "Falcon is back, as they left")
	am.logout()
	await _after(am.login.bind("Raven", "secret three"))
	eq([mm.profile["xp"], (await _up_there())["profile"]["xp"]], [700, 700], "and what Raven played without a line was not lost")
	am.logout()
	# A machine somebody has played on without any account
	am._owner = ""
	am._aside = {}
	am.import_bundle({"profile": {"xp": 777}, "settings": {"base_fov": 80.0}})
	await _after(am.login.bind("Falcon", FALCON))
	eq([mm.profile["xp"], gc.base_fov], [21000, 102.0], "Falcon signs in there: their career and their settings")
	am.logout()
	eq([mm.profile["xp"], gc.base_fov, am._owner], [777, 80.0, ""], "and out: what was there before is there again")

func _started_again() -> void:
	# (Eight sign-ins so far: the server takes ten a minute)
	var made: Dictionary = await am._ask(HTTPClient.METHOD_POST, "/api/register", {"username": "Wren", "password": "secret four"}, "")
	ok((await am._ask(HTTPClient.METHOD_PUT, "/api/save", {"data": JSON.from_native({"profile": {}, "settings": {}})}, made["token"]))["ok"], "an account made elsewhere, with nothing played on it")
	eq(await _after(am.login.bind("Wren", "secret four")), [["auth", true, "Wren"], SYNCED], "Wren signs in where they have played")
	eq([mm.profile["xp"], (await _up_there())["profile"]["xp"]], [777, 777], "the career goes into the account that had none")
	await _elsewhere(1500)
	var next: Node = load("res://scripts/net/AccountManager.gd").new()
	var said := []
	next.auth_changed.connect(func(on: bool, _who: String) -> void: said.append(on))
	next.sync_finished.connect(func(good: bool, msg: String) -> void: said.append([good, msg]))
	tree.root.add_child(next)
	next.begin()
	eq([next.is_logged_in(), next.current_username(), next.server_url], [true, "Wren", am.server_url], "the game starts again: still signed in")
	while said.is_empty():
		await tree.process_frame
	eq([said, mm.profile["xp"]], [[[true, "Synced"]], 1500], "and up to date, without a word about signing in")
	next.free()
	await _after(am.load_cloud)

func _the_line_and_the_session() -> void:
	OS.kill(server)
	await tree.create_timer(0.3).timeout
	eq(await _after(_play.bind(1600)), [["sync", false, "Offline"]], "the server is gone")
	eq([am.is_logged_in(), am.get_status(), am._unsaved], [true, "Offline", true], "the player is not thrown out, and what is new is remembered")
	await _serve()
	eq([await _after(am.save_cloud), (await _up_there())["profile"]["xp"]], [[SYNCED], 1600], "it is back: up it goes")
	await am._ask(HTTPClient.METHOD_POST, "/api/logout", {})
	eq(await _after(_play.bind(1700)), [["auth", false, ""], ["sync", false, "Sign in again"]], "the session was ended")
	eq([mm.profile["xp"], am._owner, am._unsaved], [1700, "wren", true], "nothing is lost by it")
	# Something else answers there: a page instead of our server
	var web := OS.create_process("python3", ["-I", "-m", "http.server", str(PORT + 1), "--bind", "127.0.0.1", "--directory", ProjectSettings.globalize_path("res://tests")])
	await tree.create_timer(0.7).timeout
	var right: String = am.server_url
	am.server_url = "http://127.0.0.1:%d" % (PORT + 1)
	eq(await _after(am.login.bind("Wren", "secret four")), [["sync", false, "Offline"]], "a page is no answer")
	am.server_url = right
	OS.kill(web)

func _nonsense() -> void:
	var before: float = gc.base_fov
	am.import_bundle({"profile": {"xp": "many", "kills": 12.0, "mastery": 3, "classes": "all", "packs": [1], "cheat": true},
		"settings": {"base_fov": "wide", "graphics_quality": "ultra", "nonsense": 1, "language": 4}, "ui_prefs": {"operators": 4, "crosshair": [], "keys": {"jump": [1, 2, 3], "reload": ["mouse", MOUSE_BUTTON_XBUTTON1]}}})
	eq([mm.profile["xp"], mm.profile["kills"], mm.profile["mastery"], mm.profile["classes"].size(), mm.profile.has("cheat")], [0, 12, {}, 5, false], "of a broken bundle only what makes sense")
	eq([gc.base_fov, gc.language], [before, "en"], "settings too")
	var pad: Array = UIPrefs._defaults["reload"].filter(func(e: InputEvent) -> bool: return e is InputEventJoypadButton)
	var now := InputMap.action_get_events("reload")
	eq([now.size(), now[0] is InputEventMouseButton, now[0].button_index], [2, true, MOUSE_BUTTON_XBUTTON1], "a mouse button")
	ok(pad.size() == 1 and now[1].is_match(pad[0]), "and the controller's button is still there")
	ok(InputMap.action_get_events("jump").size() > 0, "and no action is left without a key")
	am.import_bundle({"ui_prefs": {"keys": {}}})
	now = InputMap.action_get_events("reload")
	eq([now.size(), now[0].physical_keycode], [2, UIPrefs._defaults["reload"][0].physical_keycode], "none given: all where they were")
	ok(now[1].is_match(pad[0]), "the controller's button too, and once")

func _the_blades() -> void:
	mm.profile["unlock_all"] = true
	for cls: Dictionary in mm.profile["classes"]:
		cls["melee"] = "butterfly"
	var sent: String = JSON.stringify(JSON.from_native(am.export_bundle())) # (as it goes to the server and comes back)
	am.import_bundle({"profile": {}})
	eq(mm.profile["classes"].map(func(cls: Dictionary) -> String: return cls["melee"]), ["knife", "knife", "knife", "knife", "knife"], "a new career has the Karambit")
	am.import_bundle(JSON.to_native(JSON.parse_string(sent)))
	eq(mm.profile["classes"].map(func(cls: Dictionary) -> String: return cls["melee"]), ["butterfly", "butterfly", "butterfly", "butterfly", "butterfly"], "the blade of every class goes along")

func _the_operators() -> void:
	eq(UI.OPERATORS, {"attack": ["veto", "vertigo"], "defense": ["radar", "tundra"]}, "four flagship operators, two per side")
	eq([UIMap.operator_callsign("veto"), UIMap.operator_callsign("vertigo"), UIMap.operator_callsign("radar"), UIMap.operator_callsign("tundra")],
		["REAPER", "PHANTOM", "PROPHET", "ZERO"], "Orwellian callsigns resolved from manifest")
	eq([UIPrefs.normalize_operator("attack", "diesel"), UIPrefs.normalize_operator("attack", "nitro"),
		UIPrefs.normalize_operator("defense", "eclipse"), UIPrefs.normalize_operator("defense", "auditor"),
		UIPrefs.normalize_operator("defense", "vertigo")],
		["veto", "vertigo", "radar", "tundra", ""], "retired IDs migrate per side and cross-team IDs reject")
