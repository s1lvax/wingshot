extends SceneTree
## Headless test runner:  godot --headless --audio-driver Dummy --path . -s tests/run.gd
## Options after `--`:  --only <part of a file name>   --full (the long random searches and a whole match)

## A script error ends a test function on the spot, without a failed check: it has to count as a failure all the same.
class ScriptErrors extends Logger:
	var seen: Array[String] = []
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			seen.append("script error: %s (%s:%d)" % [rationale if rationale != "" else code, file, line])

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--run"): # a script of its own instead of the tests: net_client.gd, balance.gd
		root.add_child(load("res://tests/" + args[args.find("--run") + 1]).new())
		return
	var only := ""
	if args.has("--only") and args.find("--only") + 1 < args.size():
		only = args[args.find("--only") + 1]
	var full := args.has("--full")
	var files: Array[String] = []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd") and (only == "" or f.contains(only)):
			files.append(f)
	files.sort()
	var errors := ScriptErrors.new()
	OS.add_logger(errors)
	var failed := 0
	var passed := 0
	var t_all := Time.get_ticks_msec()
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			print("FAIL  %s: does not load" % f)
			failed += 1
			continue
		var case: Object = script.new()
		case.set("full", full)
		case.set("tree", self)
		for m: Dictionary in script.get_script_method_list():
			var mname: String = m["name"]
			if not mname.begins_with("test_"):
				continue
			case.set("failures", [] as Array[String])
			case.set("notes", [] as Array[String])
			errors.seen.clear()
			var t0 := Time.get_ticks_msec()
			await case.call(mname)
			var ms := Time.get_ticks_msec() - t0
			var fails: Array = case.get("failures")
			fails.append_array(errors.seen)
			var label := "%s :: %s" % [f.trim_suffix(".gd"), mname.trim_prefix("test_").replace("_", " ")]
			if fails.is_empty():
				passed += 1
				print("ok    %s  (%d ms)" % [label, ms])
			else:
				failed += 1
				print("FAIL  %s  (%d ms)" % [label, ms])
				for i in mini(fails.size(), 6):
					print("        " + str(fails[i]))
				if fails.size() > 6:
					print("        ... and %d more" % (fails.size() - 6))
			for note: String in case.get("notes"):
				print("        # " + note)
		if case is Node:
			case.free()
	print("\n%d passed, %d failed, %.1f s" % [passed, failed, (Time.get_ticks_msec() - t_all) / 1000.0])
	quit(1 if failed > 0 else 0)
