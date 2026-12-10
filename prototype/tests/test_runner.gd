extends Node
## Runs test files (scripts extending tests/test_suite.gd) with the project autoloads in place.
##   godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_a.gd ...
## Without arguments every tests/test_*.gd runs (also from the editor with F6). Exit code 1 if a
## test fails or cannot be loaded.

const TEST_DIR: String = "res://tests"


func _ready() -> void:
	var paths: Array[String] = []
	for a in OS.get_cmdline_user_args():
		paths.append(a)
	if paths.is_empty():
		paths = all_tests()
	var ok := true
	for path in paths:
		var script := load(path) as GDScript
		if script == null or not script.can_instantiate():
			print("TEST %s FAILED could not load" % path.get_file())
			ok = false
			continue
		var test: Node = script.new()
		if not test.has_method("run"):
			print("TEST %s FAILED does not extend test_suite.gd" % path.get_file())
			ok = false
			test.free()
			continue
		add_child(test)
		var passed: bool = await test.run()
		ok = ok and passed
		test.queue_free()
		await get_tree().process_frame
	print("TESTRUN %s (%d files)" % ["ok" if ok else "FAILED", paths.size()])
	get_tree().quit(0 if ok else 1)


static func all_tests() -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(TEST_DIR):
		if f.begins_with("test_") and f.ends_with(".gd") and f not in ["test_suite.gd", "test_runner.gd"]:
			out.append(TEST_DIR.path_join(f))
	out.sort()
	return out
