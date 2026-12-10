extends Node
## Base for tests. A test file extends this script, implements _run_tests() and calls check() for
## every assertion:
##
##   extends "res://tests/test_suite.gd"
##   func _run_tests() -> void:
##       check(1 + 1 == 2, "addition")
##
## Tests run inside tests/test_runner.tscn so the project autoloads (GameState, GameSession, ...)
## exist, as in the game:
##   godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_x.gd
##   tools/ci/run_godot_tests.sh       (every test, each in its own process)
## Output: one "TEST <file> FAIL <message>" line per failed check, then "TEST <file> ok <checks>"
## or "TEST <file> FAILED <n>/<checks>".

var failures: Array[String] = []
var checks: int = 0


## Override in the test file. May await (e.g. get_tree().process_frame) for tests that need
## running scenes.
func _run_tests() -> void:
	pass


## Runs the test and prints the result. Returns true when every check passed.
func run() -> bool:
	await _run_tests()
	var file := (get_script() as Script).resource_path.get_file()
	for f in failures:
		print("TEST %s FAIL %s" % [file, f])
	if failures.is_empty():
		print("TEST %s ok %d" % [file, checks])
	else:
		print("TEST %s FAILED %d/%d" % [file, failures.size(), checks])
	return failures.is_empty()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures.append(what)


func check_eq(actual: Variant, expected: Variant, what: String) -> void:
	check(actual == expected, "%s: expected %s, got %s" % [what, str(expected), str(actual)])
