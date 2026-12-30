extends Node
## The first thing that runs. In the exported game it puts the asset packs in place before any other script loads from
## them, holds a port so that nobody updates the game under its feet, and tells the starter when the menu is there.
## Run from source there are no packs and no starter: only version() does anything then.

signal update_available(latest: String)

const PACKS := "res://packs.json"                   # the pack names; tools/release writes it into the exported game
const UPDATE_MANIFEST_URL := "https://dl.wingshot.online/latest/download/manifest.txt"
const CHECK_INTERVAL_SEC := 90.0

var latest_version: String = ""

var _note := ""                                     # the file in which the starter waits for a word from us
var _ports := [PacketPeerUDP.new(), PacketPeerUDP.new()]
var _check_timer: Timer
var _check_busy: bool = false

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--started")
	if i >= 0 and i + 1 < args.size():
		_note = args[i + 1]
	if not FileAccess.file_exists(PACKS):
		return
	if _note == "" and _starter() != "":
		# Started past the starter: a pinned icon in the taskbar points here. No updates that way, so it goes first
		OS.create_process(_starter(), _starter_args() + args)
		OS.kill(OS.get_process_id())                # there is no tree to quit yet
	var dir := OS.get_executable_path().get_base_dir()
	var h := 0                                      # the ports of this folder: see _take() in starter/updater.gd
	for c in dir.get_base_dir().to_lower().to_utf8_buffer():
		h = (h * 31 + c) % 1500
	for slot in range(1, 4):
		var port := 20000 + h * 4 + slot
		if [_ports[0].bind(port, "127.0.0.1"), _ports[1].bind(port + 6000, "127.0.0.1")].has(OK):
			break
	for pack: String in JSON.parse_string(FileAccess.get_file_as_string(PACKS)):
		if not ProjectSettings.load_resource_pack(dir.path_join("packs/" + pack), false):
			_tell("broken")                         # the starter fetches it again
			OS.kill(OS.get_process_id())

func _ready() -> void:
	if DisplayServer.get_name() != "headless" and not "--autoplay" in OS.get_cmdline_user_args() and OS.get_environment("WINGSHOT_NO_UPDATE_CHECK") != "1":
		_check_timer = Timer.new()
		_check_timer.wait_time = CHECK_INTERVAL_SEC
		_check_timer.one_shot = false
		_check_timer.timeout.connect(check_for_update)
		add_child(_check_timer)
		_check_timer.start()
		get_tree().create_timer(2.0).timeout.connect(check_for_update)

## The version of the game: application/config/version in project.godot, the only place where it is written.
func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0"))

## Checks the live release manifest for a newer version. Fails quietly when offline.
func check_for_update() -> void:
	if _check_busy or update_required():
		return
	_check_busy = true
	var http := HTTPRequest.new()
	http.timeout = 8.0
	http.max_redirects = 2
	http.use_threads = true
	add_child(http)
	var err := http.request(UPDATE_MANIFEST_URL, PackedStringArray(["Cache-Control: no-cache"]))
	if err != OK:
		http.queue_free()
		_check_busy = false
		return
	var got: Array = await http.request_completed
	http.queue_free()
	_check_busy = false
	if int(got[0]) != HTTPRequest.RESULT_SUCCESS or int(got[1]) != 200:
		return
	var body := (got[3] as PackedByteArray).get_string_from_utf8()
	for raw_line: String in body.split("\n"):
		var line := raw_line.strip_edges()
		if line == "":
			continue
		var re := RegEx.new()
		re.compile("^[0-9]+(\\.[0-9]+)+$")
		if re.search(line) != null:
			flag_update(line)
		break

## Records a newer live version and notifies the UI once per version.
func flag_update(ver: String) -> void:
	var clean := ver.strip_edges()
	if clean == "" or not newer(clean, version()):
		return
	if clean != latest_version:
		latest_version = clean
		update_available.emit(clean)

func clear_update() -> void:
	latest_version = ""

func update_required() -> bool:
	return latest_version != "" and newer(latest_version, version())

func has_starter() -> bool:
	return _starter() != ""

## Whether an UPDATE button helps against a host with this version: it is newer than ours, and there is a starter.
func can_update(host_version: String) -> bool:
	return newer(host_version, version()) and _starter() != ""

## Closes the game. If launched through the starter, it installs the new version automatically.
func update_and_restart() -> void:
	if _starter() != "":
		OS.create_process(_starter(), _starter_args() + PackedStringArray(["--update"]))
	get_tree().quit(0)

## Closes the game. The starter brings in the new version, starts it and it joins that host again.
func update_and_rejoin(address: String, port: int) -> void:
	OS.create_process(_starter(), _starter_args() + PackedStringArray(["--update", "--join", address, "--port", str(port)]))
	get_tree().quit()

## Main calls this when the menu (or the server) is ready.
func menu_up() -> void:
	for i in 3:
		await get_tree().process_frame              # the first pictures build the shaders: only then is it really there
	_tell("up")

static func newer(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in maxi(x.size(), y.size()):
		var d := (int(x[i]) if i < x.size() else 0) - (int(y[i]) if i < y.size() else 0)
		if d != 0:
			return d > 0
	return false

func _starter() -> String:
	var exe := OS.get_executable_path()
	var path := exe.get_base_dir().get_base_dir().path_join(exe.get_file())
	return path if FileAccess.file_exists(PACKS) and FileAccess.file_exists(path) else ""

func _starter_args() -> PackedStringArray:
	return PackedStringArray(["--headless", "--"] if DisplayServer.get_name() == "headless" else ["--"])

func _tell(word: String) -> void:
	var f := FileAccess.open(_note, FileAccess.WRITE) if _note != "" else null
	if f != null:
		f.store_string(word)
