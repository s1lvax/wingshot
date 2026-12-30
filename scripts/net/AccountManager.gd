extends Node
## The account: level, career, classes, skins and settings go with the player to another computer. The game never waits
## for it: without an account or without a line everything is kept on this machine as ever, and what is new goes up when
## it can. The server is tools/accounts/server.py; the contract is in docs/CONTRACT-wave2.md.

signal auth_changed(logged_in: bool, username: String) # only when it did change
signal sync_finished(ok: bool, msg: String)            # one for every register, login, save_cloud and load_cloud

const PATH := "user://wingshot_account.cfg"
const TIMEOUT_SEC := 10.0
## Settings that belong to the machine and not to the player.
const OF_THE_MACHINE: Array[String] = ["graphics_quality", "render_scale", "detail_density", "upscaler", "fsr_sharpness", "fps_limit"]

var server_url: String = "https://api.wingshot.online"
var settle_sec := 3.0 # from the last change to the upload

var _user := ""
var _token := ""
var _status := "Signed out"
var _owner := ""      # whose progress is on this machine now, in lower case ("" = nobody's: played without an account)
var _aside := {}      # owner -> the bundle that made room for somebody else's
var _unsaved := false # something here has not gone up yet
var _seen := 0        # the `updated_at` of the last bundle taken from or given to the server
var _edits := 0       # counts the changes here, to notice one made during an upload
var _turn := 0        # counts sign-ins and sign-outs: an answer from before the last one is for nobody
var _busy := false
var _importing := false
var _wait := Timer.new()

func _ready() -> void:
	if OS.get_environment("WINGSHOT_API_URL") != "":
		server_url = OS.get_environment("WINGSHOT_API_URL")
	_wait.one_shot = true
	_wait.timeout.connect(_sync)
	add_child(_wait)
	if DisplayServer.get_name() != "headless":
		begin()

## Takes up the account this machine is signed in to. In real play only: a server, a test or an automated run has no
## career that counts (Main.gd), and must not touch the owner's.
func begin() -> void:
	_load()
	for i in 2:
		await get_tree().process_frame # Main loads the career, and the interface its preferences
	if MatchManager.profile_path == "":
		_user = ""
		_token = ""
		return
	MatchManager.profile_saved.connect(_changed)
	GameConfig.settings_changed.connect(_changed)
	_sync()

func is_logged_in() -> bool:
	return _token != ""

func current_username() -> String:
	return _user

## "Signed out", "Signing in", "Pending" (a change waits to go up), "Syncing", "Synced", "Offline", "Error: ..."
func get_status() -> String:
	return _status

func register(username: String, password: String) -> void:
	_sign_in("/api/register", username, password)

func login(username: String, password: String) -> void:
	_sign_in("/api/login", username, password)

func logout() -> void:
	if is_logged_in():
		var token := _token
		_leave()
		_ask(HTTPClient.METHOD_POST, "/api/logout", {}, token) # (nobody waits for the answer)

## Sends what is here up, now.
func save_cloud() -> void:
	if is_logged_in():
		_edits += 1
		_unsaved = true
	load_cloud()

## Brings this machine and the account together: the newer of the two, see _settle().
func load_cloud() -> void:
	if is_logged_in():
		_wait.stop()
		_sync()
	else:
		sync_finished.emit(false, "Not signed in")

## Marks local progress dirty and pushes immediately when online (used at match end / exit).
func sync_now() -> void:
	if not is_logged_in() or MatchManager.profile_path == "":
		return
	_edits += 1
	_unsaved = true
	_store()
	if not _busy:
		_wait.stop()
		_sync()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _unsaved:
		_store()

## Lists live official/public dedicated servers from the directory endpoint. Calls cb(Array[Dictionary]).
func fetch_servers(cb: Callable) -> void:
	var got := await _ask(HTTPClient.METHOD_GET, "/api/servers", null, "")
	if not cb.is_valid():
		return
	cb.call(got["servers"] if got.get("ok", false) and got.get("servers") is Array else [])

## Fetches global leaderboard entries sorted by kills, xp, wins, or longest_shot. Calls cb(Array[Dictionary]).
func fetch_leaderboard(sort: String, cb: Callable, limit: int = 25) -> void:
	var key := sort if sort in ["kills", "xp", "wins", "longest_shot"] else "kills"
	var count := clampi(limit, 1, 100)
	var got := await _ask(HTTPClient.METHOD_GET, "/api/leaderboard?sort=%s&limit=%d" % [key, count], null, "")
	if not cb.is_valid():
		return
	cb.call(got["entries"] if got.get("ok", false) and got.get("entries") is Array else [])

## Fetches the community packs and maps catalog hosted on Cloudflare R2. Calls cb(Dictionary).
func fetch_community_manifest(cb: Callable) -> void:
	var got := await _ask(HTTPClient.METHOD_GET, "/api/community/manifest", null, "")
	if not cb.is_valid():
		return
	if got.get("ok", false):
		cb.call({"schema": int(got.get("schema", 1)), "updated_at": str(got.get("updated_at", "")),
			"packs": got.get("packs", []) if got.get("packs") is Array else [],
			"maps": got.get("maps", []) if got.get("maps") is Array else []})
	else:
		cb.call({"schema": 1, "updated_at": "", "packs": [], "maps": []})

## Fetches the signed-in player's friends list and live EU room presence. Calls cb(Array[Dictionary]).
func fetch_friends(cb: Callable) -> void:
	if not is_logged_in():
		if cb.is_valid():
			cb.call([])
		return
	var got := await _ask(HTTPClient.METHOD_GET, "/api/friends", null, _token)
	if not cb.is_valid():
		return
	cb.call(got["friends"] if got.get("ok", false) and got.get("friends") is Array else [])

## Adds a friend by username. Calls cb(ok: bool, msg: String).
func add_friend(username: String, cb: Callable = Callable()) -> void:
	if not is_logged_in():
		if cb.is_valid():
			cb.call(false, "Not signed in")
		return
	var got := await _ask(HTTPClient.METHOD_POST, "/api/friends", {"username": username.strip_edges()}, _token)
	if cb.is_valid():
		cb.call(bool(got.get("ok", false)), str(got.get("username", "")) if got.get("ok", false) else str(got.get("error", "Offline")))

## Removes a friend by username. Calls cb(ok: bool).
func remove_friend(username: String, cb: Callable = Callable()) -> void:
	if not is_logged_in():
		if cb.is_valid():
			cb.call(false)
		return
	var got := await _ask(HTTPClient.METHOD_POST, "/api/friends/remove", {"username": username.strip_edges()}, _token)
	if cb.is_valid():
		cb.call(bool(got.get("ok", false)))

## Sends an anonymous or account-tagged crash/bug report from the desktop client. Fire-and-forget.
func report_crash(error: String, trace: String = "", extra: Dictionary = {}) -> void:
	var summary := error.strip_edges().left(500)
	if summary == "":
		return
	var ver := str(ProjectSettings.get_setting("application/config/version", ""))
	if has_node("/root/NetManager"):
		ver = str(get_node("/root/NetManager").get("version"))
	var payload := {
		"source": "game",
		"version": ver.left(32),
		"platform": OS.get_name().left(64),
		"gpu": RenderingServer.get_video_adapter_name().left(128),
		"username": _user.left(32),
		"error": summary,
		"trace": trace.left(16000),
		"extra": extra,
	}
	_ask(HTTPClient.METHOD_POST, "/api/crash", payload, "")

# ---------------------------------------------------------------------------------------------
# What travels
# ---------------------------------------------------------------------------------------------

## {profile: MatchManager.profile, settings: {GameConfig field: value}, ui_prefs: {operators, crosshair, reticles,
## reduce_motion, keys: {action: ["key", physical keycode] or ["mouse", button]}}}. Keys only where they are not the default.
func export_bundle() -> Dictionary:
	UIPrefs.load_all()
	var settings := {}
	for field: String in _settings():
		settings[field] = GameConfig.get(field)
	if _user != "":
		settings["player_name"] = _user
	var keys := {}
	for action: String in UIPrefs._defaults:
		var now := _at_the_desk(InputMap.action_get_events(action))
		var was := _at_the_desk(UIPrefs._defaults[action])
		if now.is_empty() and not was.is_empty():
			keys[action] = ["none"]
		elif now.size() == 1 and (was.size() != 1 or not UIPrefs._events_same(now[0], was[0])):
			keys[action] = ["mouse", now[0].button_index] if now[0] is InputEventMouseButton else ["key", now[0].physical_keycode]
	return {"profile": MatchManager.profile, "settings": settings, "ui_prefs": {"operators": UIPrefs.operators, "crosshair": UIPrefs.crosshair,
		"reticles": UIPrefs.reticles, "reduce_motion": UIPrefs.reduce_motion, "static_cosmetics": UIPrefs.static_cosmetics, "keys": keys}}.duplicate(true)

## Puts a bundle in place of what is here, and into this machine's own files. Of each part only what the game knows; what
## a profile lacks starts at nothing, so {"profile": {}} is a new career. A part that is missing changes nothing.
func import_bundle(data: Dictionary) -> void:
	_importing = true
	UIPrefs.load_all() # (it writes back the key bindings it has read)
	data = data.duplicate(true)
	if data.get("profile") is Dictionary:
		var fresh: Dictionary = MatchManager.new_profile()
		for k: String in fresh:
			fresh[k] = _like(fresh[k], data["profile"].get(k))
		LoadoutDB.ensure_classes(Progression.ensure(fresh))
		MatchManager.profile = fresh
		MatchManager.save_profile()
	if data.get("settings") is Dictionary:
		for field: String in _settings():
			GameConfig.set(field, _like(GameConfig.get(field), data["settings"].get(field)))
	if _user != "":
		GameConfig.player_name = _user
	var ui: Variant = data.get("ui_prefs")
	if ui is Dictionary:
		for side: String in UIPrefs.operators:
			if ui.get("operators") is Dictionary:
				var mapped := UIPrefs.normalize_operator(side, str(ui["operators"].get(side, "")))
				if mapped != "":
					UIPrefs.operators[side] = mapped
		UIPrefs._push_operators()
		UIPrefs.crosshair = _like(UIPrefs.crosshair, ui.get("crosshair"))
		UIPrefs.reticles = _like(UIPrefs.reticles, ui.get("reticles"))
		if ui.get("keys") is Dictionary:
			for action: String in UIPrefs._defaults:
				var raw_ev: Variant = ui["keys"].get(action)
				var pad := InputMap.action_get_events(action).filter(func(e: InputEvent) -> bool: return e is InputEventJoypadButton or e is InputEventJoypadMotion)
				InputMap.action_erase_events(action)
				if raw_ev is Array and raw_ev.size() == 1 and str(raw_ev[0]) == "none":
					for j: InputEvent in pad:
						InputMap.action_add_event(action, j)
				else:
					var event := _event(raw_ev)
					for ev: InputEvent in ([event] if event != null else _at_the_desk(UIPrefs._defaults[action])) + pad:
						InputMap.action_add_event(action, ev)
			UI.keys.clear()
		UIPrefs.set_reduce_motion(_like(UIPrefs.reduce_motion, ui.get("reduce_motion"))) # (tells everybody, and saves)
		if ui.has("static_cosmetics"):
			UIPrefs.set_static_cosmetics(_like(UIPrefs.static_cosmetics, ui.get("static_cosmetics")))
	GameConfig.save_settings()
	_importing = false

## The fields of GameConfig that go along.
func _settings() -> Array:
	return GameConfig.get_property_list().filter(func(p: Dictionary) -> bool: return p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not p["name"] in OF_THE_MACHINE) \
		.map(func(p: Dictionary) -> String: return p["name"])

## `v` if it can stand where `old` does: the same kind of thing, or a number for a number.
static func _like(old: Variant, v: Variant) -> Variant:
	const NUMBERS := [TYPE_INT, TYPE_FLOAT]
	return type_convert(v, typeof(old)) if typeof(v) == typeof(old) or (typeof(v) in NUMBERS and typeof(old) in NUMBERS) else old

## Of an action's events those of the keyboard and the mouse: the controller's are nobody's choice, and stay.
static func _at_the_desk(events: Array) -> Array:
	return events.filter(func(e: InputEvent) -> bool: return e is InputEventKey or e is InputEventMouseButton)

static func _event(v: Variant) -> InputEvent:
	if not (v is Array and v.size() == 2 and v[1] is int):
		return null
	var ev: InputEvent = InputEventMouseButton.new() if v[0] == "mouse" else InputEventKey.new()
	ev.set("button_index" if v[0] == "mouse" else "physical_keycode", v[1])
	return ev

# ---------------------------------------------------------------------------------------------
# In and out
# ---------------------------------------------------------------------------------------------

func _sign_in(path: String, username: String, password: String) -> void:
	var turn := _new_turn()
	_status = "Signing in"
	var got: Dictionary = await _ask(HTTPClient.METHOD_POST, path, {"username": username, "password": password}, "")
	if turn != _turn:
		return
	if not got["ok"]:
		_status = "Signed out" if not is_logged_in() else "Pending"
		sync_finished.emit(false, got["error"])
		return
	if is_logged_in():
		_leave()
	_user = str(got.get("username"))
	_token = str(got.get("token"))
	_store()
	auth_changed.emit(true, _user)
	_sync()

## Signed out. What was played here without an account comes back. If nothing was, the account's progress stays here to
## play on with, and is still the account's.
func _leave() -> void:
	_new_turn()
	_user = ""
	_token = ""
	_status = "Signed out"
	if _owner != "" and _aside.has(""):
		_change_hands("", _aside[""])
	_store()
	auth_changed.emit(false, "")

func _new_turn() -> int:
	_turn += 1
	_busy = false
	_wait.stop()
	return _turn

## What is here steps aside, unless the server has all of it, and `bundle` takes its place as `who`'s.
func _change_hands(who: String, bundle: Dictionary) -> void:
	if _owner == "" or _unsaved:
		_aside[_owner] = export_bundle()
	_aside.erase(who)
	_owner = who
	_unsaved = false
	_seen = 0
	import_bundle(bundle)

## The career or a setting has changed.
func _changed() -> void:
	if _importing:
		return
	_edits += 1
	if not _unsaved and (_owner != "" or is_logged_in()):
		_unsaved = true
		_store()
	if is_logged_in():
		_status = "Pending"
		_wait.start(settle_sec)

func _sync() -> void:
	if _busy or not is_logged_in():
		return # (the one under way answers for both; what has changed meanwhile goes up after it)
	if MatchManager.profile_path == "":
		sync_finished.emit(false, "Nothing is counted here")
		return
	_busy = true
	_status = "Syncing"
	var turn := _turn
	var got: Dictionary = await _ask(HTTPClient.METHOD_GET, "/api/me")
	if turn != _turn:
		return
	if got["ok"]:
		var srv_user := str(got.get("username", ""))
		if srv_user != "" and srv_user != _user:
			_user = srv_user
			_store()
			auth_changed.emit(true, _user)
		var sent: Dictionary = got["data"] if got.get("data") is Dictionary else {}
		var cloud: Variant = JSON.to_native(sent) if not sent.is_empty() else {}
		if not cloud is Dictionary:
			got = {"ok": false, "code": 200, "error": "Unreadable save"} # (made by a newer game, perhaps: it is left alone)
		elif _settle(cloud, int(got.get("updated_at", 0))):
			var edits := _edits
			got = await _ask(HTTPClient.METHOD_PUT, "/api/save", {"data": JSON.from_native(export_bundle())})
			if turn != _turn:
				return
			if got["ok"]:
				if got.get("mutated", false) and got.get("data") is Dictionary and not (got["data"] as Dictionary).is_empty():
					var srv_cloud: Variant = JSON.to_native(got["data"])
					if srv_cloud is Dictionary:
						import_bundle(srv_cloud)
				_seen = int(got.get("updated_at", 0))
				_unsaved = edits != _edits
	_busy = false
	if got["code"] == 401: # the session has ended
		_leave()
	else:
		_store()
		_status = "Synced" if got["ok"] else ("Offline" if got["code"] == 0 else "Error: " + got["error"])
		if got["ok"] and _unsaved:
			_wait.start(settle_sec)
		elif not got["ok"] and _unsaved:
			_wait.start(15.0)
	sync_finished.emit(got["ok"], "Synced" if got["ok"] else got["error"])

## What is on the server and what is here become one; true if this machine's has to go up for that.
## ponytail: one bundle or the other, whole. Two machines that both played without a line lose what the one with less XP
## did; adding careers up needs a count of its own per machine.
func _settle(cloud: Dictionary, at: int) -> bool:
	var me := _user.to_lower()
	if _owner != me:
		if _aside.has(me):
			_change_hands(me, _aside[me]) # this machine had something of theirs that never went up
			_unsaved = true
		elif _owner == "" and (cloud.is_empty() or (_far(cloud.get("profile")) == NOTHING and _far(MatchManager.profile) != NOTHING)):
			_owner = me # what was played without an account becomes the account's, if that has not begun yet
			_unsaved = true
			import_bundle({"settings": {"player_name": _user}})
		else:
			_change_hands(me, {"profile": {}, "settings": {"player_name": _user}} if cloud.is_empty() else cloud)
			_seen = at
	if cloud.is_empty() or (_unsaved and (at == _seen or _far(MatchManager.profile) >= _far(cloud.get("profile")))):
		return true
	if at != _seen:
		import_bundle(cloud)
		_seen = at
		_unsaved = false
	return false

const NOTHING := [0, 0, 0]

## How far a career has come: [prestige, xp, kills], to compare.
static func _far(p: Variant) -> Array:
	return ["prestige", "xp", "kills"].map(func(k: String) -> int: return _like(0, p.get(k))) if p is Dictionary else NOTHING

# ---------------------------------------------------------------------------------------------
# The line and the file
# ---------------------------------------------------------------------------------------------

## One question to the server: its answer with "code" (0 = none came), "ok", and "error" in a few words.
func _ask(method: HTTPClient.Method, path: String, body: Variant = null, token: String = _token) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT_SEC
	http.max_redirects = 0 # (name, password and token go to this server and no other)
	http.use_threads = true
	add_child(http)
	var head := PackedStringArray(["Content-Type: application/json"])
	if token != "":
		head.append("Authorization: Bearer " + token)
	var out := {}
	if http.request(server_url.trim_suffix("/") + path, head, method, JSON.stringify(body) if body != null else "") == OK:
		var got: Array = await http.request_completed
		var json := JSON.new()
		# Whatever is not our server's way of answering (a hotel's sign-in page, a proxy without the server behind it) is no answer
		if got[0] == HTTPRequest.RESULT_SUCCESS and json.parse(got[3].get_string_from_utf8()) == OK and json.data is Dictionary and json.data.get("ok") is bool:
			out = json.data
			out["code"] = got[1]
	http.queue_free()
	return {"ok": false, "code": 0, "error": "Offline"}.merged(out, true)

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	_owner = str(cfg.get_value("local", "owner", ""))
	_aside = _like({}, cfg.get_value("local", "aside", {}))
	_unsaved = _like(false, cfg.get_value("local", "unsaved", false))
	_seen = _like(0, cfg.get_value("local", "seen", 0))
	var env_url := OS.get_environment("WINGSHOT_API_URL")
	var from := str(cfg.get_value("account", "server_url", ""))
	var migrated := env_url == "" and from.begins_with("https://") and from != server_url
	if env_url in ["", from]: # a token is for the server that gave it
		_user = str(cfg.get_value("account", "username", ""))
		_token = str(cfg.get_value("account", "token", ""))
		if _token != "":
			if not migrated:
				server_url = from
			_status = "Pending"

## Written beside the old one and then put in its place: it may hold the only copy of what was played here before.
func _store() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("account", "username", _user)
	cfg.set_value("account", "token", _token)
	cfg.set_value("account", "server_url", server_url)
	cfg.set_value("local", "owner", _owner)
	cfg.set_value("local", "aside", _aside)
	cfg.set_value("local", "unsaved", _unsaved)
	cfg.set_value("local", "seen", _seen)
	FileAccess.open(PATH + ".new", FileAccess.WRITE)
	FileAccess.set_unix_permissions(PATH + ".new", FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER) # before the token is in it
	if cfg.save(PATH + ".new") == OK:
		DirAccess.rename_absolute(PATH + ".new", PATH)
