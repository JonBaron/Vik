extends RefCounted
class_name StartingAreaTiles
## Fixed 5x5 tile template for game start. Used by tile world in GameEngine.

const SIZE: int = 5

# 5x5 terrain type IDs: [row 0..4][col 0..4]. Center (2,2) is the main clearing.
# Vestland start: clearing in middle, meadow/fjord_shore/beach around, one coast for water access.
static func get_tiles_5x5() -> Array:
	return [
		["meadow", "meadow", "fjord_shore", "meadow", "meadow"],
		["meadow", "clearing", "clearing", "clearing", "meadow"],
		["fjord_shore", "clearing", "clearing", "clearing", "coast"],
		["meadow", "clearing", "clearing", "clearing", "meadow"],
		["meadow", "meadow", "fjord_shore", "meadow", "meadow"],
	]
