class_name BiomeMap
extends RefCounted
## Biome layers derived purely from (world seed, tile x, tile y) - never stored or saved.
## Same seed always gives the same layout, so the landscape can be re-rendered from the seed alone.
## Each layer is an independent noise field (own salt), so bedrock, grass and moss patches don't line up.

enum Biome { GREY_GRANITE, RED_GRANITE }
enum GroundCover { GREEN_GRASS, DRY_GRASS }
enum RockCover { GREEN_MOSS, YELLOW_MOSS }

enum Layer { RED_GRANITE, DRY_GRASS, YELLOW_MOSS }

## Per layer: [salt, frequency in 1/tiles, noise level where it starts, level where it is full].
## The low..high span gives a soft edge between the two sides of a layer.
const LAYERS: Dictionary = {
	Layer.RED_GRANITE: [0x5EED_B10E, 0.06, 0.08, 0.28],
	Layer.DRY_GRASS: [0x0D2_6A55, 0.09, 0.05, 0.30],
	Layer.YELLOW_MOSS: [0x3055_7E11, 0.08, 0.00, 0.25],
}

static var _noise_cache: Dictionary = {}


## Continuous weight 0..1 of a layer at a (fractional) tile coordinate; used for smooth rendering.
static func weight(layer: int, world_seed: int, tile_x: float, tile_y: float) -> float:
	var cfg: Array = LAYERS[layer]
	var n := _noise_for(layer, world_seed).get_noise_2d(tile_x, tile_y)
	return smoothstep(cfg[2], cfg[3], n)


static func red_granite_weight(world_seed: int, tile_x: float, tile_y: float) -> float:
	return weight(Layer.RED_GRANITE, world_seed, tile_x, tile_y)


static func dry_grass_weight(world_seed: int, tile_x: float, tile_y: float) -> float:
	return weight(Layer.DRY_GRASS, world_seed, tile_x, tile_y)


static func yellow_moss_weight(world_seed: int, tile_x: float, tile_y: float) -> float:
	return weight(Layer.YELLOW_MOSS, world_seed, tile_x, tile_y)


## Discrete values per tile (sampled at the tile centre) for game logic.
static func biome_at(world_seed: int, tile: Vector2i) -> int:
	return Biome.RED_GRANITE if _tile_weight(Layer.RED_GRANITE, world_seed, tile) >= 0.5 else Biome.GREY_GRANITE


static func ground_cover_at(world_seed: int, tile: Vector2i) -> int:
	return GroundCover.DRY_GRASS if _tile_weight(Layer.DRY_GRASS, world_seed, tile) >= 0.5 else GroundCover.GREEN_GRASS


static func rock_cover_at(world_seed: int, tile: Vector2i) -> int:
	return RockCover.YELLOW_MOSS if _tile_weight(Layer.YELLOW_MOSS, world_seed, tile) >= 0.5 else RockCover.GREEN_MOSS


static func _tile_weight(layer: int, world_seed: int, tile: Vector2i) -> float:
	return weight(layer, world_seed, tile.x + 0.5, tile.y + 0.5)


static func _noise_for(layer: int, world_seed: int) -> FastNoiseLite:
	var key := Vector2i(layer, world_seed)
	if _noise_cache.has(key):
		return _noise_cache[key]
	var cfg: Array = LAYERS[layer]
	var noise := FastNoiseLite.new()
	noise.seed = world_seed ^ int(cfg[0])
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = cfg[1]
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	if _noise_cache.size() > 16:
		_noise_cache.clear()
	_noise_cache[key] = noise
	return noise
