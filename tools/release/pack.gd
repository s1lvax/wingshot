extends SceneTree
## Writes asset packs from a list: one "path of the pack" line, then its files as "res://path<TAB>file on disk".
##   godot --headless --path <any project> --script tools/release/pack.gd -- LIST
## Or the licences of the engine and all it is made of, which have to come with every copy of it:
##   godot --headless --path <any project> --script tools/release/pack.gd -- --licences FILE

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args[0] == "--licences":
		_licences(FileAccess.open(args[1], FileAccess.WRITE))
		quit()
		return
	var packer: PCKPacker = null
	var fine := true
	for line in FileAccess.get_file_as_string(args[0]).split("\n", false):
		var part := line.split("\t")
		if part.size() == 1:
			if packer != null:
				fine = packer.flush() == OK and fine
			packer = PCKPacker.new()
			fine = packer.pck_start(line) == OK and fine
		else:
			fine = packer.add_file(part[0], part[1]) == OK and fine
	fine = packer.flush() == OK and fine
	print("packs written" if fine else "packs failed")
	quit(0 if fine else 1)

func _licences(out: FileAccess) -> void:
	out.store_string("WINGSHOT is made with the Godot Engine.\n\n" + Engine.get_license_text() + "\n\nPARTS OF THE ENGINE\n")
	for part: Dictionary in Engine.get_copyright_info():
		for f: Dictionary in part["parts"]:
			out.store_string("\n%s\n%s\nLicence: %s\n" % [part["name"], "\n".join(Array(f["copyright"]).map(func(c: String) -> String: return "(c) " + c)), f["license"]])
	var texts := Engine.get_license_info()
	for name: String in texts:
		out.store_string("\n\n---- %s ----\n\n%s\n" % [name, texts[name]])
