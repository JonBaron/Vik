extends RefCounted
class_name StartingAreaTiles
## Fixed 5x5 tile template for game start. Used by tile world in GameEngine.

const SIZE: int = 5

# 5x5 terrain type IDs: [row 0..4][col 0..4]. Center (2,2) is the main clearing.
# Vestland start: clearing in middle, meadow/clearing around; sharp transition to coast where water is.
static func get_tiles_5x5() -> Array:
	return [
		[Tiles.SoftWoodForest.Id, Tiles.SoftWoodForest.Id, Tiles.SoftWoodForest.Id, Tiles.Meadow.Id, Tiles.Meadow.Id],
		[Tiles.SoftWoodForest.Id, Tiles.Farmland.Id, Tiles.Farmland.Id, Tiles.Farmland.Id, Tiles.Meadow.Id],
		[Tiles.Farmland.Id, Tiles.Farmland.Id, Tiles.Clearing.Id, Tiles.Clearing.Id, Tiles.Meadow.Id],
		[Tiles.Farmland.Id, Tiles.Farmland.Id, Tiles.Clearing.Id, Tiles.Clearing.Id, Tiles.HardWoodForest.Id],
		[Tiles.Meadow.Id, Tiles.Meadow.Id, Tiles.Meadow.Id, Tiles.HardWoodForest.Id, Tiles.HardWoodForest.Id],
	]
