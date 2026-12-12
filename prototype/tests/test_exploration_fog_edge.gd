extends "res://tests/test_suite.gd"
## #174: fog-of-war covers undiscovered tiles inside the playable map only. The shader include keeps
## the map edge apart from tile knowledge and lets the eternal ocean through beyond it.

const INCLUDE := "res://game_rendering/shaders/exploration_fog.gdshaderinc"
const SHADERS: Array[String] = [
	"res://game_rendering/shaders/terrain.gdshader",
	"res://game_rendering/shaders/water.gdshader",
]


func _run_tests() -> void:
	var inc := _read(INCLUDE)
	check(inc.contains("vec2 exploration_open_sea("), "include separates the map edge from tile knowledge")
	check(inc.contains("vec2 exploration_map_amounts("), "include has one entry point for terrain and water")
	var known := _function_body(inc, "float exploration_known(")
	check(not known.is_empty(), "exploration_known is defined")
	check(not known.contains("return 0.0"), "outside the map is no longer treated as unexplored")
	check(known.contains("clamp("), "outside the map continues the nearest edge tile")
	var open := _function_body(inc, "vec2 exploration_open_sea(")
	check(open.contains("max(d, 0.0)"), "nothing opens up inside the map: undiscovered land stays screened")
	check(open.contains("exploration_edge_distance"), "the open sea follows the map edge")
	check(open.contains("EXPLORATION_MEMORY_EDGE_FADE"), "memory dimming fades out before the map edge")
	for path in SHADERS:
		var src := _read(path)
		check(src.contains("exploration_map_amounts(world_pos.xz, cloud)"), "%s limits the fog to the map" % path.get_file())
		check(not src.contains("exploration_amounts(exploration_known("), "%s has no map-wide knowledge lookup" % path.get_file())
		check((load(path) as Shader) != null, "%s compiles" % path.get_file())
	var billboard := _read("res://game_rendering/shaders/billboard_tree.gdshader")
	check(billboard.contains("exploration_known(foliage_origin)"), "trees keep the tile knowledge lookup")


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f else ""


func _function_body(src: String, signature: String) -> String:
	var start := src.find(signature)
	if start < 0:
		return ""
	var end := src.find("\n}\n", start)
	return src.substr(start, end - start) if end > 0 else src.substr(start)
