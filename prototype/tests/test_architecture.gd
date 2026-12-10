extends "res://tests/test_suite.gd"
## Layering rules (see AGENTS.md):
##   game_engine/ - game rules and state; must not use rendering, AI, UI or dev tools
##   game_ai/     - decisions through the engine API; must not use rendering, UI or dev tools
## A script breaks a rule when its code (comments and strings excluded) names a class_name
## declared in a forbidden folder or loads a res:// path inside it.
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_architecture.gd

const RULES: Dictionary = {
	"res://game_engine": ["res://game_rendering", "res://game_ai", "res://dev_tools", "res://start_screen"],
	"res://game_ai": ["res://game_rendering", "res://dev_tools", "res://start_screen"],
}


func _run_tests() -> void:
	for layer: String in RULES:
		var forbidden: Array = RULES[layer]
		var names := {}
		for dir: String in forbidden:
			for path in _scripts(dir):
				var cls := _class_name(path)
				if not cls.is_empty():
					names[cls] = dir
		var scripts := _scripts(layer)
		check(not scripts.is_empty(), "%s has no scripts" % layer)
		for path in scripts:
			var code := _code_only(FileAccess.get_file_as_string(path))
			for dir: String in forbidden:
				check(not code.contains(dir + "/"), "%s loads from %s" % [path, dir])
			for cls: String in names:
				var re := RegEx.create_from_string("\\b%s\\b" % cls)
				check(re.search(code) == null, "%s uses %s from %s" % [path, cls, names[cls]])


func _scripts(dir: String) -> Array[String]:
	var out: Array[String] = []
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir.path_join(d)))
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	return out


func _class_name(path: String) -> String:
	var re := RegEx.create_from_string("(?m)^class_name\\s+(\\w+)")
	var m := re.search(FileAccess.get_file_as_string(path))
	return m.get_string(1) if m else ""


## Source with comments and string contents removed, so documentation may mention other layers.
## Strings that hold a res:// path are kept, since that is how scripts load other files.
func _code_only(src: String) -> String:
	var out := PackedStringArray()
	for line in src.split("\n"):
		var kept := ""
		var quote := ""
		var literal := ""
		var i := 0
		while i < line.length():
			var c := line[i]
			if quote.is_empty():
				if c == "#":
					break
				if c == "\"" or c == "'":
					quote = c
					literal = ""
				else:
					kept += c
			elif c == "\\":
				i += 1
			elif c == quote:
				kept += "\"%s\"" % literal if literal.begins_with("res://") else "\"\""
				quote = ""
			else:
				literal += c
			i += 1
		out.append(kept)
	return "\n".join(out)
