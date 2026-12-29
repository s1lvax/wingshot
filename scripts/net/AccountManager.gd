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

var server_url: String = "https://wingshot-api.cesario.sh"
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

## Lists live official/public dedicated servers from the directory endpoint. Calls cb(Array[Dictionary]).
func fetch_servers(cb: Callable) -> void:
	var got := await _ask(HTTPClient.METHOD_GET, "/api/servers", null, "")
	if not cb.is_valid():
		return
	cb.call(got["servers"] if got.get("ok", false) and got.get("servers") is Array else [])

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
	var keys := {}
	for action: String in UIPrefs._defaults:
		var now := InputMap.action_get_events(action)
		var was: Array = UIPrefs._defaults[action]
		if now.size() == 1 and (was.is_empty() or not now[0].is_match(was[0])):
			keys[action] = ["mouse", now[0].button_index] if now[0] is InputEventMouseButton else ["key", now[0].physical_keycode]
	return {"profile": MatchManager.profile, "settings": settings, "ui_prefs": {"operators": UIPrefs.operators, "crosshair": UIPrefs.crosshair,
		"reticles": UIPrefs.reticles, "reduce_motion": UIPrefs.reduce_motion, "keys": keys}}.duplicate(true)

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
	var ui: Variant = data.get("ui_prefs")
	if ui is Dictionary:
		for side: String in UIPrefs.operators:
			if ui.get("operators") is Dictionary and ui["operators"].get(side) in UI.OPERATORS[side]:
				UIPrefs.operators[side] = ui["operators"][side]
		UIPrefs._push_operators()
		UIPrefs.crosshair = _like(UIPrefs.crosshair, ui.get("crosshair"))
		UIPrefs.reticles = _like(UIPrefs.reticles, ui.get("reticles"))
		if ui.get("keys") is Dictionary:
			for action: String in UIPrefs._defaults:
				var event := _event(ui["keys"].get(action))
				InputMap.action_erase_events(action)
				for ev: InputEvent in ([event] if event != null else UIPrefs._defaults[action]):
					InputMap.action_add_event(action, ev)
			UI.keys.clear()
		UIPrefs.set_reduce_motion(_like(UIPrefs.reduce_motion, ui.get("reduce_motion"))) # (tells everybody, and saves)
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
			if GameConfig.player_name in ["", "Operator"]: # (a callsign nobody has chosen)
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
	var from := str(cfg.get_value("account", "server_url", ""))
	if OS.get_environment("WINGSHOT_API_URL") in ["", from]: # a token is for the server that gave it
		_user = str(cfg.get_value("account", "username", ""))
		_token = str(cfg.get_value("account", "token", ""))
		if _token != "":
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
