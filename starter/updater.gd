class_name Updater
extends Node
## Keeps the game folder up to date and starts the game.
##
## One signed text (the list, `manifest.txt`) says which files a version is made of, each by its hash. The first line is
## the signature, the rest is JSON. Files come down packed, are checked against the list, and only then put in place.
##
##   WINGSHOT.exe, WINGSHOT.pck      this program
##   data/WINGSHOT.exe, .pck         the game: the engine and all scripts, scenes and maps
##   data/packs/<name>-<hash>.pck    models, textures, sound: a changed pack has a new name, so versions lie side by side
##   data/manifest.txt               the list of the version in place (.new: being put in place, .old: the one before it)
##   data/state.json                 whether this version has ever shown its menu here, and which versions failed to
##   data/new, data/old              files on their way in, and the replaced ones until the new version has proved itself
##   WINGSHOT.exe.pck                the replaced WINGSHOT.pck. The engine looks for this name when the other file is not
##                                   there, so this program starts at any moment of the exchange
##
## Nothing is ever written over a file in use, and every step can be done twice: cut off anywhere, the next start either
## finishes the step or carries on with the old version.

signal said(label: String, value: String)
signal moved(done: int, total: int)
signal trouble(label: String, value: String)
signal finished(code: int)

const LIST := "data/manifest.txt"
const STATE := "data/state.json"
const OWN := "WINGSHOT.pck"
const FORMAT := 1
const LIST_LIMIT := 4.0        # seconds for the check at the start: without internet nobody waits longer than this
const TRIES := 2               # starts a new version gets before the old one comes back
const WORKS := 7               # exit code of a starter that passed its own test. Not 0: a program whose script is broken ends with 0 too
const SPARE := 50_000_000      # bytes to leave free on the disk

var root := OS.get_executable_path().get_base_dir()
var windows := OS.get_name() == "Windows"
var address := ""
var start_limit := 300.0       # seconds a new version gets to show its menu
var stall_limit := 15.0        # seconds without a byte before a download is tried again
var key := CryptoKey.new()
var now: Dictionary = {}       # the list of the version in place
var state := {"proven": true, "tries": 0, "bad": [], "undo": false}
var skip := false              # the player would rather play than wait
var _told := false             # what went wrong is on the screen
var _lock := [PacketPeerUDP.new(), PacketPeerUDP.new()]
var _roots: TLSOptions         # roots.crt, once the certificates of the system were not enough

## Every folder has four pairs of ports of its own on this computer: one is taken while its starter runs, so two of them
## never work on the same files, the others by running games (Boot.gd has the same sum): no update under their feet.
## The two of a pair lie far apart. If some other program has one of them, the second is still free: only when both are
## taken it is one of ours. All lie below the ports that systems hand out by themselves.
func _take(slot: int, pair: Array) -> bool:
	var h := 0
	for c in root.to_lower().to_utf8_buffer():
		h = (h * 31 + c) % 1500
	var got := false
	for i in 2:
		if pair[i].bind(20000 + h * 4 + slot + 6000 * i, "127.0.0.1") == OK:
			got = true
		elif i == 0:
			OS.delay_msec(50)      # one of ours may be about to take the second
	return got

func setup() -> bool:
	var cfg := ConfigFile.new()
	cfg.load("res://update.cfg")
	address = cfg.get_value("update", "address", "")
	start_limit = cfg.get_value("update", "start_limit", start_limit)
	stall_limit = cfg.get_value("update", "stall_limit", stall_limit)
	return key.load_from_string(FileAccess.get_file_as_string("res://key.pub"), true) == OK

func run() -> void:
	_told = false
	if not _lock.any(func(p: PacketPeerUDP) -> bool: return p.is_bound()) and not _take(0, _lock):
		_log("another starter is at work")
		finished.emit(0)
		return
	var wanted := "--update" in OS.get_cmdline_user_args()   # the player pressed UPDATE in the game
	if wanted:
		for i in 100:      # the game that sent us here is still closing
			if not _game_running():
				break
			await _wait(0.1)
	_read_state()
	var alone := not _game_running()
	if alone:
		if state["undo"]:
			_undo()
		elif _there(LIST + ".new"):
			_switch()          # a switch that was cut off: all its files are here and checked, so it is finished now
		elif not state["proven"]:
			if int(state["tries"]) >= TRIES:
				_give_up()
		else:
			_forget_old()
	now = _read(_text(LIST))
	if now.is_empty():
		_log("no list in the folder")
	said.emit("VERSION", str(now.get("version", "")))
	if alone:
		await _update(wanted)
		skip = false
		if _damaged(false).size() > 0:
			await _repair()
	if now.is_empty():
		# A new folder holds only the starter. Nothing to play yet, so what went wrong stays on the screen
		if not _told:
			await _tell("DOWNLOAD", "FAILED")
		return
	await _play()

# ---- the list ----

## The list, or {} when the signature does not fit.
func _read(text: String) -> Dictionary:
	var cut := text.find("\n")
	if cut < 1:
		return {}
	var body := text.substr(cut + 1).to_utf8_buffer()
	var sum := HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	sum.update(body)
	if not Crypto.new().verify(HashingContext.HASH_SHA256, sum.finish(), Marshalls.base64_to_raw(text.left(cut)), key):
		_log("a list with a wrong signature")
		return {}
	var d: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not d is Dictionary or d.get("game") != "WINGSHOT" or int(d.get("format", 0)) != FORMAT:
		return {}
	for f: Dictionary in _files(d):
		if ".." in f["as"] or ":" in f["as"] or f["as"].begins_with("/") or "\\" in f["as"]:
			return {}
	return d

func _files(list: Dictionary) -> Array:
	return list.get("files", {}).get("windows" if windows else "linux", [])

## Packs carry their hash in their name. The others keep one name through all versions and have to change places.
func _fixed(f: Dictionary) -> bool:
	return not str(f["as"]).begins_with("data/packs/")

static func newer(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in maxi(x.size(), y.size()):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return p > q
	return false

# ---- bringing a new version in ----

func _update(wanted: bool) -> void:
	var got := await _request(address + "/latest/download/manifest.txt", "", LIST_LIMIT * (5.0 if wanted or now.is_empty() else 1.0), 4_000_000)
	if got["error"] != "":
		_log("no list from the server: " + got["error"])
		return
	var text: String = got["body"].get_string_from_utf8()
	var list := _read(text)
	if list.is_empty() or not newer(list["version"], str(now.get("version", "0"))):
		return
	if list["version"] in state["bad"] and not wanted:
		_log("%s did not start here before" % list["version"])
		return
	_log("%s is out, this is %s" % [list["version"], now.get("version", "")])
	DirAccess.make_dir_recursive_absolute(_at("data/new"))
	DirAccess.make_dir_recursive_absolute(_at("data/packs"))
	if not _writable("") or not _writable("data"):
		await _tell("FOLDER", "READ-ONLY")
		return
	said.emit("VERSION", list["version"])
	var need := _files(list).filter(func(f: Dictionary) -> bool: return not _have(f))
	if not await _bring(need):
		return
	if not _write(LIST + ".new", text):
		await _tell("NO SPACE", _mb(SPARE))
		return
	if not _switch():
		await _tell("UPDATE", "FAILED")

## Downloads and checks files. False (after telling why) when it did not work out: nothing has changed then.
func _bring(need: Array) -> bool:
	var total := 0
	var room := SPARE
	var packed := 0
	for f: Dictionary in need:
		total += int(f["blob_size"])
		room += int(f["size"])
		packed = maxi(packed, int(f["blob_size"]))
	DirAccess.make_dir_recursive_absolute(_at("data/new"))
	var disk := DirAccess.open(_at("data"))
	if disk == null or disk.get_space_left() < room + packed:
		await _tell("NO SPACE", _mb(room + packed))
		return false
	var done := 0
	for f: Dictionary in need:
		var why := ""
		for n in 3:
			why = await _fetch(f, done, total)
			if why == "" or why == "NO SPACE" or skip:
				break
			_log("%s: %s" % [f["as"], why])
			await _wait(0.5 + n)
		if skip:
			return false
		if why != "":
			await _tell(why, _mb(room + packed) if why == "NO SPACE" else "FAILED")
			return false
		done += int(f["blob_size"])
		moved.emit(done, total)
	return true

func _fetch(f: Dictionary, done: int, total: int) -> String:
	var part := "data/new/%s.part" % f["sha"]
	var url := "%s/download/%s/%s" % [address, f["tag"], f["blob"]]
	var got := await _request(url, _at(part), 0.0, int(f["blob_size"]), done, total)
	if got["error"] != "":
		return got["error"]
	if FileAccess.get_sha256(_at(part)) != f["blob_sha"]:
		return "DOWNLOAD"
	var raw := FileAccess.get_file_as_bytes(_at(part)).decompress(int(f["size"]), FileAccess.COMPRESSION_ZSTD)
	var out := "data/new/%s.raw" % f["sha"]
	var file := FileAccess.open(_at(out), FileAccess.WRITE)
	if file == null or not file.store_buffer(raw):
		return "NO SPACE"
	file.close()
	if FileAccess.get_sha256(_at(out)) != f["sha"]:
		return "NO SPACE" if raw.size() == int(f["size"]) else "DOWNLOAD"
	_drop(part)
	return "" if _move(out, "data/new/" + str(f["sha"]) if _fixed(f) else str(f["as"])) else "NO SPACE"

func _have(f: Dictionary) -> bool:
	if not _fixed(f):
		return _size(f["as"]) == int(f["size"])
	for g: Dictionary in _files(now):
		if g["as"] == f["as"] and g["sha"] == f["sha"]:
			return true
	return _size("data/new/" + str(f["sha"])) == int(f["size"])

# ---- changing places ----

## Puts the files of manifest.txt.new in place and keeps the replaced ones in data/old.
func _switch() -> bool:
	var list := _read(_text(LIST + ".new"))
	DirAccess.make_dir_recursive_absolute(_at("data/old"))
	var own := false
	for f: Dictionary in _files(list):
		var fresh := "data/new/" + str(f["sha"])
		if not _fixed(f) or not _there(fresh):
			continue
		var old := _aside(f["as"])
		if _there(f["as"]) and not _there(old) and not _move(f["as"], old):
			return _undo()
		if not _move(fresh, f["as"]):
			return _undo()
		own = own or f["as"] == OWN
	if own and not list.is_empty() and not _starter_works():
		_log("the new starter does not run")
		state["bad"].append(list["version"])
		return _undo()
	if list.is_empty():
		return _undo()
	if _there(LIST) and not _there(LIST + ".old") and not _move(LIST, LIST + ".old"):
		return _undo()
	state["proven"] = false
	state["tries"] = 0
	if not _save_state() or not _move(LIST + ".new", LIST):
		return _undo()
	now = list
	_log("%s is in place" % now["version"])
	return true

## Back to the version before. Always false, so that a failed switch can end with it.
func _undo() -> bool:
	state["undo"] = true
	_save_state()
	_drop(LIST + ".new")
	var whole := true
	for f in _files_in("data/old"):
		whole = _move("data/old/" + f, f.replace("~", "/")) and whole
	if _there(_aside(OWN)):
		whole = _move(_aside(OWN), OWN) and whole
	if whole and _there(LIST + ".old"):
		whole = _move(LIST + ".old", LIST)
	state["undo"] = not whole      # a file in use: the next start carries on here
	state["proven"] = true
	state["tries"] = 0
	_save_state()
	now = _read(_text(LIST))
	_log("back to %s" % now.get("version", "?"))
	return false

## The version in place does not start: remember it and go back to the last one that did.
func _give_up() -> void:
	var version := str(_read(_text(LIST)).get("version", ""))
	if not _there(LIST + ".old"):
		return
	_log("%s does not start" % version)
	if not version in state["bad"]:
		state["bad"].append(version)
	_undo()

## Where a replaced file waits.
func _aside(place: String) -> String:
	return OS.get_executable_path().get_file() + ".pck" if place == OWN else "data/old/" + place.replace("/", "~")

## Runs the new starter once, unseen. One whose script is broken never ends by itself, and one whose pack this engine
## cannot read would hide behind the old one: so it is opened here first.
func _starter_works() -> bool:
	if not ProjectSettings.load_resource_pack(_at(OWN), false):
		return false
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--", "--self-test"])
	for i in 200:
		if pid <= 0 or not OS.is_process_running(pid):
			break
		OS.delay_msec(100)
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
		return false
	return pid > 0 and OS.get_process_exit_code(pid) == WORKS

## Everything the version in place does not need. Only once it has shown its menu: until then the way back stays open.
func _clean() -> void:
	_forget_old()
	for f in _files_in("data/new"):
		_drop("data/new/" + f)
	var keep := _files(now).map(func(f: Dictionary) -> String: return f["as"])
	for f in _files_in("data/packs"):
		if not "data/packs/" + f in keep:
			_drop("data/packs/" + f)

func _forget_old() -> void:
	for f in _files_in("data/old"):
		_drop("data/old/" + f)
	_drop(_aside(OWN))
	_drop(LIST + ".old")

# ---- mending ----

## Files of the version in place that are missing or have the wrong size; with `closely` also those with wrong content.
func _damaged(closely: bool) -> Array:
	return _files(now).filter(func(f: Dictionary) -> bool:
		return _size(f["as"]) != int(f["size"]) or (closely and FileAccess.get_sha256(_at(f["as"])) != f["sha"]))

## Fetches damaged files again. True when there were any and they are whole now.
func _repair() -> bool:
	var bad := _damaged(true)
	if bad.is_empty() or not _writable("data"):
		return false
	_log("%d damaged files" % bad.size())
	if not await _bring(bad):
		return false
	for f: Dictionary in bad:
		if _fixed(f) and not _move("data/new/" + str(f["sha"]), f["as"]):
			return false
	return _damaged(true).is_empty()

# ---- starting the game ----

func _play() -> void:
	var mended := false
	while true:
		var ended := await _start_game()
		if ended == "up" or (ended == "closed" and state["proven"] and _damaged(true).is_empty()):
			finished.emit(0)
			return
		if not state["proven"]:
			if int(state["tries"]) < TRIES and ended != "hung":
				continue
			if _there(LIST + ".old"):
				_give_up()
				said.emit("VERSION", str(now.get("version", "")))
				continue
		if not mended:
			mended = true
			if await _repair():
				continue
		_log("the game does not start")
		trouble.emit("START", "FAILED")
		return

## "up": the menu is there. "closed": it ended without a word and without an error, which a player can cause, but so can
## a broken script. "failed", "hung": it ended with an error, or never got there.
func _start_game() -> String:
	var exe := _at("data/WINGSHOT.exe" if windows else "data/WINGSHOT.x86_64")
	if not FileAccess.file_exists(exe):
		return "failed"
	if not windows and FileAccess.get_unix_permissions(exe) & 0b001_000_000 == 0:
		FileAccess.set_unix_permissions(exe, 0b111_101_101)   # some unpackers lose it
	var note := OS.get_user_data_dir().path_join("started-%d" % OS.get_process_id())   # Boot.gd writes it
	DirAccess.remove_absolute(note)
	if not state["proven"]:
		state["tries"] = int(state["tries"]) + 1
		_save_state()
	var args := PackedStringArray(["--headless"] if DisplayServer.get_name() == "headless" else [])
	args.append_array(["--", "--started", note])
	for a in OS.get_cmdline_user_args():
		if a != "--update":
			args.append(a)
	var pid := OS.create_process(exe, args)
	_log("started %s (%d)" % [now.get("version", "?"), pid])
	var left := start_limit
	while pid > 0:
		await _wait(0.1)
		left -= 0.1
		var alive := OS.is_process_running(pid)      # asked first: the last word of one that has ended is there by now
		var word := FileAccess.get_file_as_string(note) if FileAccess.file_exists(note) else ""
		if word == "up":
			_log("%s runs" % now.get("version", "?"))
			DirAccess.remove_absolute(note)
			if not state["proven"]:
				state["proven"] = true
				state["tries"] = 0
				_save_state()
				_clean()
			return "up"
		if not alive:
			DirAccess.remove_absolute(note)
			var code := OS.get_process_exit_code(pid)
			_log("it ended with %d %s" % [code, word])
			return "closed" if code == 0 and word == "" else "failed"
		if left <= 0.0:
			if state["proven"]:
				return "up"    # slow, but it has worked before: leave it be
			_log("no menu after %d s" % int(start_limit))
			OS.kill(pid)
			for i in 50:
				if not OS.is_process_running(pid):
					break
				await _wait(0.1)
			return "hung"
	return "failed"

func _game_running() -> bool:
	for slot in range(1, 4):
		if not _take(slot, [PacketPeerUDP.new(), PacketPeerUDP.new()]):
			return true
	return false

# ---- small things ----

## One request. {error, body}: error is "" when it worked, "NO SPACE" when the disk is full, else "DOWNLOAD".
func _request(url: String, to_file: String, limit: float, most: int, done := 0, total := 0) -> Dictionary:
	if not url.begins_with("https://") and not url.begins_with("http://127.0.0.1:"):
		return {"error": "DOWNLOAD", "body": PackedByteArray()}
	var http := HTTPRequest.new()
	http.download_chunk_size = 1 << 20   # one a frame. Not in a thread: that one cannot be stopped while a server is silent
	http.download_file = to_file
	http.timeout = limit
	http.body_size_limit = most
	if _roots != null:
		http.set_tls_options(_roots)
	add_child(http)
	var end := []
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		end.assign([result, code, body]))
	var quiet := 0.0
	var seen := 0
	if http.request(url) != OK:
		end.assign([HTTPRequest.RESULT_CANT_CONNECT, 0, PackedByteArray()])
	while end.is_empty():
		await _wait(0.05)
		var n := http.get_downloaded_bytes()
		quiet = quiet + 0.05 if n == seen else 0.0
		seen = n
		if total > 0:
			moved.emit(done + n, total)
		if quiet > stall_limit or skip:
			http.cancel_request()
			end.assign([HTTPRequest.RESULT_TIMEOUT, 0, PackedByteArray()])
	http.queue_free()
	if end[0] == HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR and _roots == null:
		# Windows gets a root certificate only when one of its own programs asks for it, so a healthy computer may not
		# know the one of our server. From here on with the list that we bring along
		var roots := X509Certificate.new()
		roots.load_from_string(FileAccess.get_file_as_string("res://roots.crt"))
		_roots = TLSOptions.client(roots)
		return await _request(url, to_file, limit, most, done, total)
	var error := "DOWNLOAD"
	if end[0] == HTTPRequest.RESULT_SUCCESS and end[1] == 200:
		error = ""
	elif end[0] in [HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR, HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN]:
		error = "NO SPACE"
	return {"error": error, "body": end[2]}

func _tell(label: String, value: String) -> void:
	_log("%s %s" % [label, value])
	_told = true
	trouble.emit(label, value)
	if now.is_empty():
		return
	skip = DisplayServer.get_name() == "headless"
	for i in 50:                  # five seconds to read it, or PLAY
		if skip:
			break
		await _wait(0.1)
	skip = false
	said.emit("VERSION", str(now.get("version", "")))

func _read_state() -> void:
	for place: String in [STATE + ".tmp", STATE]:      # the first when it was cut off while the two changed places
		var d: Variant = JSON.parse_string(_text(place)) if _there(place) else null
		if d is Dictionary:
			state.merge(d, true)

func _save_state() -> bool:
	return _write(STATE, JSON.stringify(state))

## Written beside the file first: a full disk or a power cut leaves the old one whole.
func _write(path: String, text: String) -> bool:
	var f := FileAccess.open(_at(path) + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	var good := f.store_string(text)
	f.flush()
	good = good and f.get_error() == OK
	f.close()
	return good and _text(path + ".tmp") == text and _move(path + ".tmp", path)

## Virus scanners hold a new file for a moment: try for two seconds.
func _move(from: String, to: String) -> bool:
	for i in 20:
		if DirAccess.rename_absolute(_at(from), _at(to)) == OK:
			return true
		OS.delay_msec(100)
	_log("cannot move %s to %s" % [from, to])
	return false

func _drop(path: String) -> void:
	if _there(path):
		DirAccess.remove_absolute(_at(path))

func _writable(dir: String) -> bool:
	var probe := _at(dir.path_join(".write") if dir != "" else ".write")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	return DirAccess.remove_absolute(probe) == OK

func _at(path: String) -> String:
	return root.path_join(path)

func _there(path: String) -> bool:
	return FileAccess.file_exists(_at(path))

func _files_in(dir: String) -> PackedStringArray:
	return DirAccess.get_files_at(_at(dir)) if DirAccess.dir_exists_absolute(_at(dir)) else PackedStringArray()

func _text(path: String) -> String:
	return FileAccess.get_file_as_string(_at(path)) if _there(path) else ""

func _size(path: String) -> int:
	return FileAccess.get_size(_at(path)) if _there(path) else -1

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

static func _mb(bytes: int) -> String:
	return "%d MB" % ceili(bytes / 1e6)

func _log(text: String) -> void:
	print("starter: ", text)
