class_name TileFoliageRandom
extends RefCounted
## Rendering randomness is independent of the global simulation RNG and traversal order.
static func for_tile(world_seed: int, tile: Vector2i) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed, tile.x, tile.y, "foliage_v1"])
	return rng
