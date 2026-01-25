class_name WorldGrid
extends Node
## Logical 50x50 grid for terrain and buildings
## Each tile represents a significant area: a forest, a farm, a building site, etc.

signal terrain_generated()
signal building_added(position: Vector2i, building_id: String)

const GRID_SIZE: int = 32
const TILE_SIZE: float = 32.0  # meters - each tile is 32x32m, total map 1024x1024m (~1km x 1km)

# 2D array of terrain type IDs
var terrain: Array[Array] = []

# Dictionary of buildings: Vector2i -> {id, workers, ...}
var buildings: Dictionary = {}

# Heightmap for 3D rendering (per-tile base height)
var heightmap: Array[Array] = []

# Noise generators
var elevation_noise: FastNoiseLite
var moisture_noise: FastNoiseLite
var forest_noise: FastNoiseLite

# Random seed
var world_seed: int = 0


func _ready() -> void:
	GameState.world_grid = self
	_initialize_grid()


func _initialize_grid() -> void:
	terrain.clear()
	heightmap.clear()
	
	for x in range(GRID_SIZE):
		terrain.append([])
		heightmap.append([])
		for y in range(GRID_SIZE):
			terrain[x].append("meadow")  # Default
			heightmap[x].append(5.0)


func generate_world(seed_value: int = 0) -> void:
	if seed_value == 0:
		seed_value = randi()
	world_seed = seed_value
	seed(world_seed)
	
	_setup_noise()
	_generate_terrain()
	_ensure_southern_ocean()  # Force ocean on southern edge
	_carve_fjords()
	_place_starting_area()
	_validate_map()
	_calculate_heightmap()
	_smooth_heightmap()  # Remove sharp artifacts
	
	terrain_generated.emit()
	print("WorldGrid: Generated world with seed %d" % world_seed)


func _setup_noise() -> void:
	# Elevation noise
	elevation_noise = FastNoiseLite.new()
	elevation_noise.seed = world_seed
	elevation_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	elevation_noise.frequency = 0.02
	elevation_noise.fractal_octaves = 4
	
	# Moisture noise
	moisture_noise = FastNoiseLite.new()
	moisture_noise.seed = world_seed + 1
	moisture_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	moisture_noise.frequency = 0.03
	moisture_noise.fractal_octaves = 3
	
	# Forest density noise
	forest_noise = FastNoiseLite.new()
	forest_noise.seed = world_seed + 2
	forest_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	forest_noise.frequency = 0.05
	forest_noise.fractal_octaves = 2


func _generate_terrain() -> void:
	# Vestland-style terrain: dramatic steep slopes from fjord to mountain
	# Bratt stigning fra sjø til høyfjell
	
	for x in range(GRID_SIZE):
		for y in range(GRID_SIZE):
			var noise_elevation = elevation_noise.get_noise_2d(x, y)
			var moisture = moisture_noise.get_noise_2d(x, y)
			var forest = forest_noise.get_noise_2d(x, y)
			
			# North-south gradient: y=0 is NORTH (high), y=127 is SOUTH (sea)
			# Vestland-style: steep gradient, dramatic terrain
			var ns_gradient = 1.0 - (float(y) / float(GRID_SIZE))  # 1.0 at north, 0.0 at south
			
			# Steep Vestland terrain:
			# - Strong gradient (0.9) for dramatic slope
			# - Less noise influence (0.4) so terrain follows the slope
			# - Offset (-0.15) to push coastline further south
			var elevation = (ns_gradient * 0.9) + (noise_elevation * 0.4) - 0.15
			
			terrain[x][y] = _determine_terrain_type(elevation, moisture, forest)


func _ensure_southern_ocean() -> void:
	# Force ocean/sea on southern edge with decreasing probability northward
	# Y=31 (southernmost): 100% deep sea
	# Y=30: 90% chance, Y=29: 80% chance, etc.
	
	for x in range(GRID_SIZE):
		for y in range(GRID_SIZE):
			# Calculate distance from southern edge (Y = GRID_SIZE - 1 is south)
			var distance_from_south = GRID_SIZE - 1 - y
			
			if distance_from_south == 0:
				# Y=31 (southernmost row): always deep sea
				terrain[x][y] = "deep_sea"
			elif distance_from_south <= 10:
				# Y=30 to Y=21: decreasing chance of sea
				# distance=1 -> 90% chance, distance=2 -> 80%, etc.
				var sea_chance = 1.0 - (distance_from_south * 0.1)
				
				if randf() < sea_chance:
					# Make it sea - deeper at south, shallower at north
					if distance_from_south <= 2:
						terrain[x][y] = "deep_sea"
					elif distance_from_south <= 4:
						terrain[x][y] = "coast"
					else:
						# Might become shallow water or coast
						if randf() < 0.5:
							terrain[x][y] = "coast"


func _determine_terrain_type(elevation: float, moisture: float, forest: float) -> String:
	# Vestland-style terrain zones
	# ~50% of land should be forest, other types are rarer
	# elevation: -0.15 (south/sea) to ~1.3 (north/mountains)
	
	if elevation < -0.1:
		return "deep_sea"
	elif elevation < 0.05:
		return "coast"
	elif elevation < 0.1:
		# Narrow beach/shore zone
		return "beach"
	elif elevation < 0.2:
		# Coastal lowland - mostly forest
		if moisture > 0.5:
			return "bog"
		elif forest > -0.3:  # Almost always forest
			return "mixed_forest"
		else:
			return "meadow"
	elif elevation < 0.35:
		# Lower hillside - oak and mixed forests dominate
		if moisture > 0.4:
			return "bog"
		elif forest > 0.2:
			return "hard_wood_forest"
		elif forest > -0.4:  # Default to mixed forest
			return "mixed_forest"
		else:
			return "farmland"
	elif elevation < 0.55:
		# Mid hillside - mostly forest
		if forest > 0.0:
			return "mixed_forest"
		elif forest > -0.5:
			return "soft_wood_forest"
		elif moisture < -0.3:
			return "meadow"
		else:
			return "clearing"
	elif elevation < 0.75:
		# Upper hillside - pine forests dominate
		if forest > -0.3:  # Almost always pine forest
			return "soft_wood_forest"
		else:
			return "meadow"  # Rare alpine meadow
	elif elevation < 0.95:
		# Highland - mostly pine forest
		if forest > -0.2:
			return "soft_wood_forest"
		elif moisture > 0.3:
			return "bog"
		else:
			return "meadow"
	else:
		# Mountain zone
		return "mountain"


func _carve_fjords() -> void:
	# Carve fjords from south (sea) going north (into land)
	# With 32x32 grid, fewer and shorter fjords
	var num_fjords = randi_range(1, 2)
	
	for i in range(num_fjords):
		# Find a coast tile in the southern half
		var start = _find_south_coast_tile()
		if start == Vector2i(-1, -1):
			continue
		
		# Direction is primarily northward (negative Y) with some variation
		var direction = Vector2i(0, -1)  # North
		
		# Carve fjord - scaled for 32x32 grid
		var length = randi_range(6, 12)  # 6-12 tiles deep into land
		var width = 1  # 1 tile wide (40m)
		
		_carve_fjord_path(start, direction, length, width)


func _find_south_coast_tile() -> Vector2i:
	# Find coast tiles in southern part of map
	var coast_tiles: Array[Vector2i] = []
	var south_start = int(GRID_SIZE * 0.6)  # Start from 60% down
	
	for x in range(2, GRID_SIZE - 2):  # Avoid edges (scaled for 32x32)
		for y in range(south_start, GRID_SIZE - 1):
			if terrain[x][y] == "coast":
				coast_tiles.append(Vector2i(x, y))
	
	if coast_tiles.is_empty():
		# Fallback: find any coast tile
		for x in range(GRID_SIZE):
			for y in range(GRID_SIZE):
				if terrain[x][y] == "coast":
					coast_tiles.append(Vector2i(x, y))
	
	if coast_tiles.is_empty():
		return Vector2i(-1, -1)
	
	return coast_tiles[randi() % coast_tiles.size()]


func _get_inland_direction(pos: Vector2i) -> Vector2i:
	# Primary direction is north (into land from southern sea)
	# But check which direction has most land
	var directions = [Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, -1)]  # N, NE, NW
	var best_dir = directions[0]
	var best_score = 0
	
	for dir in directions:
		var score = 0
		for i in range(1, 10):
			var check = pos + dir * i
			if _is_valid_pos(check) and not _is_water(check):
				score += 1
		if score > best_score:
			best_score = score
			best_dir = dir
	
	return best_dir


func _carve_fjord_path(start: Vector2i, direction: Vector2i, length: int, _width: int) -> void:
	var pos = start
	
	for i in range(length):
		# Add slight meandering (less frequent for smaller grid)
		if randf() < 0.25:
			pos.x += randi() % 3 - 1  # -1, 0, or 1
		
		# Move in primary direction (north)
		pos += direction
		
		# Stop if we hit mountains or edge
		if not _is_valid_pos(pos):
			break
		if terrain[pos.x][pos.y] == "mountain":
			break
		
		# Carve single-tile fjord with shores on sides
		terrain[pos.x][pos.y] = "coast"
		
		# Add fjord_shore on sides
		if _is_valid_pos(Vector2i(pos.x - 1, pos.y)) and terrain[pos.x - 1][pos.y] != "coast":
			if terrain[pos.x - 1][pos.y] not in ["deep_sea", "mountain"]:
				terrain[pos.x - 1][pos.y] = "fjord_shore"
		if _is_valid_pos(Vector2i(pos.x + 1, pos.y)) and terrain[pos.x + 1][pos.y] != "coast":
			if terrain[pos.x + 1][pos.y] not in ["deep_sea", "mountain"]:
				terrain[pos.x + 1][pos.y] = "fjord_shore"


func _place_starting_area() -> void:
	# Find a good starting location near fjord shore in middle of map
	# Prefer areas with good resource access
	var best_pos = Vector2i(-1, -1)
	var best_score = 0
	
	# Scaled for 32x32 grid
	for x in range(4, GRID_SIZE - 4):
		for y in range(int(GRID_SIZE * 0.3), int(GRID_SIZE * 0.7)):  # Middle third vertically
			if terrain[x][y] in ["beach", "fjord_shore", "meadow"]:
				# Score this location based on nearby resources
				var score = _score_starting_location(Vector2i(x, y))
				if score > best_score:
					best_score = score
					best_pos = Vector2i(x, y)
	
	if best_pos != Vector2i(-1, -1):
		# Mark this tile as the starting clearing
		terrain[best_pos.x][best_pos.y] = "clearing"
		print("WorldGrid: Starting area at (%d, %d) with score %d" % [best_pos.x, best_pos.y, best_score])


func _score_starting_location(pos: Vector2i) -> int:
	var score = 0
	var radius = 5  # Scaled for 32x32 grid
	
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			var check = pos + Vector2i(dx, dy)
			if not _is_valid_pos(check):
				continue
			
			var t = terrain[check.x][check.y]
			match t:
				"hard_wood_forest":
					score += 3
				"soft_wood_forest":
					score += 2
				"mixed_forest":
					score += 2
				"bog":
					score += 4  # Important for iron
				"meadow":
					score += 2
				"fjord_shore":
					score += 1
				"coast":
					score += 1  # Access to water
	
	return score


func _has_nearby_resources(pos: Vector2i, radius: int) -> bool:
	var has_forest = false
	var has_bog = false
	var has_meadow = false
	
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			var check = pos + Vector2i(dx, dy)
			if not _is_valid_pos(check):
				continue
			
			var t = terrain[check.x][check.y]
			if t in ["hard_wood_forest", "soft_wood_forest", "mixed_forest"]:
				has_forest = true
			elif t == "bog":
				has_bog = true
			elif t == "meadow":
				has_meadow = true
	
	return has_forest and has_bog and has_meadow


func _create_clearing(center: Vector2i, size: int) -> void:
	for dx in range(-size, size + 1):
		for dy in range(-size, size + 1):
			var pos = center + Vector2i(dx, dy)
			if _is_valid_pos(pos) and not _is_water(pos):
				terrain[pos.x][pos.y] = "clearing"


func _validate_map() -> bool:
	# Count terrain types
	var counts: Dictionary = {}
	for x in range(GRID_SIZE):
		for y in range(GRID_SIZE):
			var t = terrain[x][y]
			counts[t] = counts.get(t, 0) + 1
	
	# Check minimum requirements (scaled for 32x32 = 1024 tiles)
	var valid = true
	var requirements = {
		"hard_wood_forest": 3,
		"soft_wood_forest": 3,
		"bog": 2,
		"meadow": 2,
		"beach": 1,
	}
	
	for terrain_type in requirements:
		if counts.get(terrain_type, 0) < requirements[terrain_type]:
			push_warning("WorldGrid: Not enough %s tiles (%d < %d)" % [
				terrain_type,
				counts.get(terrain_type, 0),
				requirements[terrain_type]
			])
			valid = false
	
	# Print terrain distribution for debugging
	print("WorldGrid: Terrain distribution: %s" % str(counts))
	
	return valid


func _calculate_heightmap() -> void:
	for x in range(GRID_SIZE):
		for y in range(GRID_SIZE):
			var terrain_type = terrain[x][y]
			var height_range = GameData.get_terrain_height_range(terrain_type)
			
			# Use elevation noise for variation within range
			var t = (elevation_noise.get_noise_2d(x * 2, y * 2) + 1.0) / 2.0
			heightmap[x][y] = lerp(height_range.x, height_range.y, t)


func _smooth_heightmap() -> void:
	# Light smoothing to keep dramatic terrain while avoiding extreme spikes
	# Only 1 pass with gentle blending
	var iterations = 1
	
	for _pass in range(iterations):
		# Create a copy to read from while writing to original
		var smoothed: Array[Array] = []
		for x in range(GRID_SIZE):
			smoothed.append([])
			for y in range(GRID_SIZE):
				smoothed[x].append(heightmap[x][y])
		
		for x in range(GRID_SIZE):
			for y in range(GRID_SIZE):
				var current_height = heightmap[x][y]
				var current_terrain = terrain[x][y]
				
				# Don't smooth water - keep it flat
				if current_terrain in ["deep_sea", "coast"]:
					smoothed[x][y] = current_height
					continue
				
				# Don't smooth mountains and hills - keep them dramatic
				if current_terrain in ["mountain", "hills"]:
					smoothed[x][y] = current_height
					continue
				
				# Gather neighbor heights
				var total = current_height
				var count = 1
				var max_neighbor_diff: float = 0.0
				
				for dx in [-1, 0, 1]:
					for dy in [-1, 0, 1]:
						if dx == 0 and dy == 0:
							continue
						var nx = x + dx
						var ny = y + dy
						if nx >= 0 and nx < GRID_SIZE and ny >= 0 and ny < GRID_SIZE:
							var neighbor_height = heightmap[nx][ny]
							var neighbor_terrain = terrain[nx][ny]
							
							# Skip water neighbors for land smoothing
							if neighbor_terrain in ["deep_sea", "coast"]:
								continue
							
							total += neighbor_height
							count += 1
							max_neighbor_diff = max(max_neighbor_diff, abs(current_height - neighbor_height))
				
				# Calculate smoothed height
				var avg_height = total / count
				
				# Very gentle smoothing - only for extreme spikes
				var blend_factor = 0.0  # No smoothing by default
				if max_neighbor_diff > 80:
					blend_factor = 0.15  # Light smoothing only for extreme spikes
				if max_neighbor_diff > 120:
					blend_factor = 0.25  # A bit more for really extreme cases
				
				smoothed[x][y] = lerp(current_height, avg_height, blend_factor)
		
		# Copy smoothed back to heightmap
		for x in range(GRID_SIZE):
			for y in range(GRID_SIZE):
				heightmap[x][y] = smoothed[x][y]
	
	print("WorldGrid: Heightmap smoothed (%d iterations)" % iterations)


func _is_valid_pos(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < GRID_SIZE and pos.y >= 0 and pos.y < GRID_SIZE


func _is_water(pos: Vector2i) -> bool:
	if not _is_valid_pos(pos):
		return false
	return terrain[pos.x][pos.y] in ["deep_sea", "coast", "river"]


# Public API

func get_terrain_at(pos: Vector2i) -> String:
	if not _is_valid_pos(pos):
		return ""
	return terrain[pos.x][pos.y]


func set_terrain_at(pos: Vector2i, terrain_type: String) -> void:
	if _is_valid_pos(pos):
		terrain[pos.x][pos.y] = terrain_type


func get_height_at(pos: Vector2i) -> float:
	if not _is_valid_pos(pos):
		return 0.0
	return heightmap[pos.x][pos.y]


func set_height_at(pos: Vector2i, height: float) -> void:
	if _is_valid_pos(pos):
		heightmap[pos.x][pos.y] = height


func can_build_at(pos: Vector2i, building_id: String) -> bool:
	if not _is_valid_pos(pos):
		return false
	if pos in buildings:
		return false
	
	var terrain_type = terrain[pos.x][pos.y]
	return GameData.can_build_on_terrain(building_id, terrain_type)


func place_building(pos: Vector2i, building_id: String, workers: int = 1) -> bool:
	if not can_build_at(pos, building_id):
		return false
	
	# Check build requirements
	var building_data = GameData.get_building(building_id)
	var requirements = building_data.get("build_requirements", {})
	
	if not GameState.spend_resources(requirements):
		return false
	
	buildings[pos] = {
		"id": building_id,
		"workers": workers,
		"built_tick": GameState.tick_count,
	}
	
	building_added.emit(pos, building_id)
	GameState.building_placed.emit(pos, building_id)
	return true


func remove_building(pos: Vector2i) -> bool:
	if pos not in buildings:
		return false
	
	buildings.erase(pos)
	GameState.building_removed.emit(pos)
	return true


func get_building_at(pos: Vector2i) -> Dictionary:
	return buildings.get(pos, {})
