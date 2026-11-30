extends SceneTree
## Compose a runnable pack using the checkout's code and locally supplied imported art.
var packer := PCKPacker.new()
var failure := ""
var added := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 4:
		push_error("Expected donor pack, source project, asset manifest, output pack.")
		quit(2)
		return
	if not ProjectSettings.load_resource_pack(args[0]):
		push_error("Godot could not read the donor EXE/PCK.")
		quit(2)
		return
	var asset_paths := FileAccess.get_file_as_string(args[2]).split("\n", false)
	for line in asset_paths:
		var relative := line.strip_edges()
		# OBJ material libraries are baked into the imported mesh. The old
		# prototype-only skeleton track is intentionally excluded from exports.
		if relative.ends_with(".mtl") or relative == "legacy_import/CH01_SKELETON_TRACKS.json":
			continue
		var path := "res://" + relative
		if not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".import"):
			push_error("Incompatible local build. Missing " + relative)
			quit(2)
			return
	var err := packer.pck_start(args[3])
	if err == OK:
		add_donor_tree("res://")
		add_source_tree(args[1], "")
		err = packer.flush()
	if not failure.is_empty() or err != OK:
		push_error("Pack assembly failed: %s (%s)" % [failure, error_string(err)])
		quit(1)
		return
	print("Packed ", added, " resources and source files.")
	quit(0)

func add_file(relative: String, source: String) -> void:
	if not failure.is_empty():
		return
	var err := packer.add_file(relative, source)
	if err != OK:
		failure = source + ": " + error_string(err)
	else:
		added += 1

func add_donor_tree(dir: String) -> void:
	for name in DirAccess.get_files_at(dir):
		var path := dir.path_join(name)
		var rel := path.trim_prefix("res://")
		if rel.begins_with(".godot/imported/") or rel in [".godot/uid_cache.bin", ".godot/global_script_class_cache.cfg"] or name.get_extension() in ["import","res","dds","ogg","ogv","json","png"]:
			add_file(rel, path)
	for name in DirAccess.get_directories_at(dir):
		var subdir := dir.path_join(name)
		if subdir != "res://.godot/exported":
			add_donor_tree(subdir)

func add_source_tree(base: String, relative: String) -> void:
	var dir := base.path_join(relative)
	for name in DirAccess.get_files_at(dir):
		if name == "project.godot" or name.get_extension() in ["gd","tscn","gdshader"]:
			add_file(relative.path_join(name), dir.path_join(name))
	for name in DirAccess.get_directories_at(dir):
		if not name.begins_with(".") and name != "work":
			add_source_tree(base, relative.path_join(name))
