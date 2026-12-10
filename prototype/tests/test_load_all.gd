extends "res://tests/test_suite.gd"
## Parse/load smoke test: every script, scene, shader and resource in the project loads, and every
## script compiles. Files and folders starting with "_" or "." are skipped (local scratch files).
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_load_all.gd

const EXTENSIONS: Array = ["gd", "tscn", "tres", "gdshader"]


func _run_tests() -> void:
	var files: Array[String] = []
	_collect("res://", files)
	check(files.size() > 50, "found only %d files" % files.size())
	for f in files:
		var r := ResourceLoader.load(f, "", ResourceLoader.CACHE_MODE_REUSE)
		check(r != null, "failed to load %s" % f)
		if r is GDScript:
			var gs := r as GDScript
			check(gs.can_instantiate() or gs.is_abstract(), "script does not compile: %s" % f)


func _collect(dir: String, out: Array[String]) -> void:
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with(".") and not d.begins_with("_"):
			_collect(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() in EXTENSIONS and not f.begins_with("_"):
			out.append(dir.path_join(f))
