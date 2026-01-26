class_name TerrainRenderer
extends Node3D
## Generates 3D terrain mesh from WorldGrid

@export var world_grid_path: NodePath = NodePath("../WorldGrid")

var world_grid: WorldGrid

# Terrain mesh
var terrain_mesh_instance: MeshInstance3D
var water_mesh_instance: MeshInstance3D

# Foliage container
var foliage_container: Node3D

# Constants
const WATER_LEVEL: float = 0.0


func _ready() -> void:
	# Get world_grid reference
	if not world_grid_path.is_empty():
		var node = get_node_or_null(world_grid_path)
		if node is WorldGrid:
			world_grid = node
	
	_setup_containers()
	print("TerrainRenderer: Ready")


func _setup_containers() -> void:
	foliage_container = Node3D.new()
	foliage_container.name = "Foliage"
	add_child(foliage_container)


## Clear all terrain meshes and foliage
func clear_terrain() -> void:
	print("TerrainRenderer: Clearing terrain...")
	
	if terrain_mesh_instance:
		terrain_mesh_instance.queue_free()
		terrain_mesh_instance = null
	
	if water_mesh_instance:
		water_mesh_instance.queue_free()
		water_mesh_instance = null
	
	# Clear foliage
	for child in foliage_container.get_children():
		child.queue_free()


func generate_terrain() -> void:
	if not world_grid:
		# Try to get it again
		var node = get_node_or_null(world_grid_path)
		if node is WorldGrid:
			world_grid = node
		else:
			push_error("TerrainRenderer: No WorldGrid found!")
			return
	
	var start_time = Time.get_ticks_msec()
	print("TerrainRenderer: Generating terrain mesh...")
	
	# Remove old meshes
	if terrain_mesh_instance:
		terrain_mesh_instance.queue_free()
		terrain_mesh_instance = null
	if water_mesh_instance:
		water_mesh_instance.queue_free()
		water_mesh_instance = null
	
	# Clear foliage
	for child in foliage_container.get_children():
		child.queue_free()
	
	# Wait a frame for cleanup
	await get_tree().process_frame
	
	# Generate terrain mesh
	var t1 = Time.get_ticks_msec()
	terrain_mesh_instance = _create_terrain_mesh()
	add_child(terrain_mesh_instance)
	print("  Terrain mesh: %.2fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	
	# Generate water mesh
	var t2 = Time.get_ticks_msec()
	water_mesh_instance = _create_water_mesh()
	add_child(water_mesh_instance)
	print("  Water mesh: %.2fs" % ((Time.get_ticks_msec() - t2) / 1000.0))
	
	# Place foliage (limited for performance)
	var t3 = Time.get_ticks_msec()
	_place_foliage()
	print("  Foliage: %.2fs" % ((Time.get_ticks_msec() - t3) / 1000.0))
	
	var total_time = (Time.get_ticks_msec() - start_time) / 1000.0
	print("TerrainRenderer: Complete in %.2fs with %d foliage objects" % [total_time, foliage_container.get_child_count()])


func _create_terrain_mesh() -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "TerrainMesh"
	
	var surface_tool = SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var grid_size = world_grid.GRID_SIZE
	var tile_size = world_grid.TILE_SIZE
	
	# Subdivisions per tile - 4x4 for 100m tiles gives 25m resolution
	# 32x32 tiles * 4x4 subs = 128x128 effective grid
	const SUBDIVISIONS: int = 4
	var sub_size = tile_size / float(SUBDIVISIONS)
	
	print("TerrainRenderer: Building mesh for %dx%d tiles with %dx%d subdivisions..." % [
		grid_size, grid_size, SUBDIVISIONS, SUBDIVISIONS])
	
	# Generate vertices for each tile with subdivisions
	for x in range(grid_size):
		for y in range(grid_size):
			var terrain_type = world_grid.get_terrain_at(Vector2i(x, y))
			
			# Skip deep water tiles for terrain mesh
			if terrain_type in ["deep_sea"]:
				continue
			
			# Color based on terrain type
			# Use alpha channel to encode terrain info for shader:
			# Alpha = 1.0 for bog/wetland tiles, 0.0 for others
			var color = _get_terrain_color(terrain_type)
			var is_bog_tile = terrain_type in ["wetland", "bog", "marsh", "myr"]
			color.a = 1.0 if is_bog_tile else 0.0
			
			# Create subdivided mesh within this tile
			for sx in range(SUBDIVISIONS):
				for sy in range(SUBDIVISIONS):
					# Calculate world coordinates for this sub-tile
					var wx0 = x * tile_size + sx * sub_size
					var wy0 = y * tile_size + sy * sub_size
					var wx1 = wx0 + sub_size
					var wy1 = wy0 + sub_size
					
					# Get interpolated heights at each corner
					var h00 = _get_interpolated_height(wx0, wy0, grid_size, tile_size)
					var h10 = _get_interpolated_height(wx1, wy0, grid_size, tile_size)
					var h01 = _get_interpolated_height(wx0, wy1, grid_size, tile_size)
					var h11 = _get_interpolated_height(wx1, wy1, grid_size, tile_size)
					
					# World positions
					var p00 = Vector3(wx0, h00, wy0)
					var p10 = Vector3(wx1, h10, wy0)
					var p01 = Vector3(wx0, h01, wy1)
					var p11 = Vector3(wx1, h11, wy1)
					
					# Add two triangles for this sub-quad
					_add_triangle(surface_tool, p00, p10, p11, color)
					_add_triangle(surface_tool, p00, p11, p01, color)
	
	surface_tool.generate_normals()
	
	var mesh = surface_tool.commit()
	mesh_instance.mesh = mesh
	
	# Try to load terrain shader for enhanced visuals
	var shader = load("res://shaders/terrain.gdshader")
	if shader:
		var shader_mat = ShaderMaterial.new()
		shader_mat.shader = shader
		
		# Set shader parameters for Norwegian terrain
		shader_mat.set_shader_parameter("beach_color", Color(0.76, 0.70, 0.50))
		shader_mat.set_shader_parameter("bog_color", Color(0.50, 0.42, 0.28))  # Brown bog/myr
		shader_mat.set_shader_parameter("grass_color", Color(0.28, 0.42, 0.20))
		shader_mat.set_shader_parameter("forest_color", Color(0.15, 0.30, 0.12))
		shader_mat.set_shader_parameter("rock_color", Color(0.38, 0.36, 0.33))
		shader_mat.set_shader_parameter("snow_color", Color(0.95, 0.97, 1.0))
		
		shader_mat.set_shader_parameter("beach_height", 5.0)   # Sand up to 5m
		shader_mat.set_shader_parameter("bog_height", 18.0)    # Bog zone 5-18m (flat areas)
		shader_mat.set_shader_parameter("grass_height", 25.0)  # Grass up to 25m
		shader_mat.set_shader_parameter("forest_height", 80.0) # Forest up to 80m
		shader_mat.set_shader_parameter("rock_height", 200.0)  # Rock up to 200m, snow above
		
		shader_mat.set_shader_parameter("detail_scale", 0.08)
		shader_mat.set_shader_parameter("detail_strength", 0.25)
		shader_mat.set_shader_parameter("slope_rock_threshold", 0.65)
		shader_mat.set_shader_parameter("bog_flatness_threshold", 0.12)  # Bog only on flat terrain
		
		mesh_instance.material_override = shader_mat
		print("TerrainRenderer: Using terrain shader with height-based texturing")
	else:
		# Fallback to standard material with vertex colors
		var mat = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.85
		mesh_instance.material_override = mat
		print("TerrainRenderer: Using fallback vertex color material")
	
	# Add collision for raycasting
	mesh_instance.create_trimesh_collision()
	
	return mesh_instance


func _get_smooth_height(x: int, y: int) -> float:
	var grid_size = world_grid.GRID_SIZE
	
	# Clamp to valid range
	x = clamp(x, 0, grid_size - 1)
	y = clamp(y, 0, grid_size - 1)
	
	var base_height = world_grid.get_height_at(Vector2i(x, y))
	var terrain_type = world_grid.get_terrain_at(Vector2i(x, y))
	
	# Don't smooth mountains as aggressively - they should stay tall
	if terrain_type == "mountain":
		# Only smooth slightly with similar terrain
		var mtn_total = base_height
		var mtn_count = 1
		
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var nx = x + dx
				var ny = y + dy
				if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
					var neighbor_terrain = world_grid.get_terrain_at(Vector2i(nx, ny))
					var neighbor_height = world_grid.get_height_at(Vector2i(nx, ny))
					# Only average with other elevated terrain
					if neighbor_terrain in ["mountain", "soft_wood_forest"]:
						mtn_total += neighbor_height
						mtn_count += 1
					else:
						# Use this tile's height instead to prevent pulling down
						mtn_total += base_height * 0.8
						mtn_count += 1
		
		return lerp(base_height, mtn_total / mtn_count, 0.2)  # Less smoothing for mountains
	
	# For edges of the map, extend the terrain outward
	if x == 0 or x == grid_size - 1 or y == 0 or y == grid_size - 1:
		return base_height  # No smoothing at edges
	
	# Average with neighbors for smoother terrain
	var smooth_total = base_height
	var smooth_count = 1
	
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var nx = x + dx
			var ny = y + dy
			if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
				smooth_total += world_grid.get_height_at(Vector2i(nx, ny))
				smooth_count += 1
	
	return lerp(base_height, smooth_total / smooth_count, 0.4)


func _get_interpolated_height(world_x: float, world_z: float, grid_size: int, tile_size: float) -> float:
	# Convert world coordinates to tile coordinates
	var tile_x = world_x / tile_size
	var tile_y = world_z / tile_size
	
	# Get integer tile indices
	var ix = int(tile_x)
	var iy = int(tile_y)
	
	# Clamp to valid range
	ix = clamp(ix, 0, grid_size - 1)
	iy = clamp(iy, 0, grid_size - 1)
	
	# Get fractional parts for interpolation
	var fx = tile_x - float(ix)
	var fy = tile_y - float(iy)
	
	# Get heights at the four corners of this tile
	var h00 = _get_smooth_height(ix, iy)
	var h10 = _get_smooth_height(min(ix + 1, grid_size - 1), iy)
	var h01 = _get_smooth_height(ix, min(iy + 1, grid_size - 1))
	var h11 = _get_smooth_height(min(ix + 1, grid_size - 1), min(iy + 1, grid_size - 1))
	
	# Bilinear interpolation
	var h0 = lerp(h00, h10, fx)
	var h1 = lerp(h01, h11, fx)
	return lerp(h0, h1, fy)


func _add_triangle(st: SurfaceTool, p1: Vector3, p2: Vector3, p3: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(p1)
	st.set_color(color)
	st.add_vertex(p2)
	st.set_color(color)
	st.add_vertex(p3)


func _get_terrain_color(terrain_type: String) -> Color:
	# Colors based on Vestland aerial photo reference
	match terrain_type:
		"deep_sea":
			return Color(0.12, 0.22, 0.28)  # Mørk blågrønn fjord
		"coast":
			return Color(0.15, 0.26, 0.30)  # Litt lysere fjord
		"beach":
			return Color(0.52, 0.50, 0.44)  # Gråbrun stein/sand
		"fjord_shore":
			return Color(0.38, 0.42, 0.36)  # Grønngrå strandsone
		"hard_wood_forest":
			return Color(0.22, 0.34, 0.22)  # Løvskog - litt lysere grønn
		"soft_wood_forest":
			return Color(0.18, 0.28, 0.20)  # Barskog - mørk blågrønn
		"mixed_forest":
			return Color(0.20, 0.32, 0.22)  # Blandingsskog
		"bog":
			return Color(0.38, 0.40, 0.32)  # Myr - gulgrønn/brun
		"meadow":
			return Color(0.42, 0.52, 0.32)  # Eng - frisk grønn
		"farmland":
			return Color(0.48, 0.54, 0.36)  # Jorde - lysegrønn/gulgrønn
		"mountain":
			return Color(0.48, 0.48, 0.46)  # Fjell - grå
		"river":
			return Color(0.18, 0.28, 0.32)  # Elv - mørk blå
		"river_bank":
			return Color(0.35, 0.40, 0.32)  # Elvebredde
		"clearing":
			return Color(0.45, 0.50, 0.35)  # Lysning - lys grønn
		_:
			return Color(0.40, 0.42, 0.38)  # Nøytral grønngrå


func _create_water_mesh() -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "WaterMesh"
	
	var grid_size = world_grid.GRID_SIZE
	var tile_size = world_grid.TILE_SIZE
	var world_size = grid_size * tile_size
	
	# Create a higher-detail plane for water (more subdivisions = smoother waves)
	var plane_mesh = PlaneMesh.new()
	plane_mesh.size = Vector2(world_size, world_size)
	plane_mesh.subdivide_width = 200
	plane_mesh.subdivide_depth = 200
	
	mesh_instance.mesh = plane_mesh
	mesh_instance.position = Vector3(world_size / 2, WATER_LEVEL - 0.3, world_size / 2)
	
	# Try to load water shader for animated waves
	var shader = load("res://shaders/water.gdshader")
	if shader:
		var shader_mat = ShaderMaterial.new()
		shader_mat.shader = shader
		
		# Nordic fjord water - deep, cold, slightly transparent
		shader_mat.set_shader_parameter("deep_color", Color(0.02, 0.08, 0.15, 0.88))
		shader_mat.set_shader_parameter("mid_color", Color(0.05, 0.18, 0.28, 0.82))
		shader_mat.set_shader_parameter("shallow_color", Color(0.08, 0.28, 0.38, 0.75))
		shader_mat.set_shader_parameter("foam_color", Color(0.85, 0.92, 0.98, 0.95))
		
		# Wave parameters - calm Nordic sea
		shader_mat.set_shader_parameter("wave_speed", 0.3)
		shader_mat.set_shader_parameter("wave_height", 0.2)
		shader_mat.set_shader_parameter("wave_frequency", 0.012)
		
		# Small ripples
		shader_mat.set_shader_parameter("ripple_speed", 1.0)
		shader_mat.set_shader_parameter("ripple_scale", 0.06)
		shader_mat.set_shader_parameter("ripple_frequency", 0.08)
		
		# Foam
		shader_mat.set_shader_parameter("foam_amount", 0.1)
		shader_mat.set_shader_parameter("foam_sharpness", 6.0)
		
		# Material
		shader_mat.set_shader_parameter("metallic", 0.2)
		shader_mat.set_shader_parameter("roughness", 0.15)
		
		# Sun direction (matching DirectionalLight3D) - subtle, no harsh flashes
		shader_mat.set_shader_parameter("sun_direction", Vector3(0.5, 0.707, 0.5))
		shader_mat.set_shader_parameter("sun_intensity", 0.2)
		
		mesh_instance.material_override = shader_mat
		print("TerrainRenderer: Using advanced water shader with foam")
	else:
		# Fallback to standard material
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.08, 0.18, 0.28, 1.0)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		mat.roughness = 0.05
		mat.metallic = 0.6
		mat.rim_enabled = true
		mat.rim = 0.3
		mesh_instance.material_override = mat
		print("TerrainRenderer: Using fallback water material")
	
	return mesh_instance


func _place_foliage() -> void:
	# Place trees and objects for each tile
	# Each tile is 32x32m (~0.1 hektar) - reference: vestlandsk kystlandskap
	var grid_size = world_grid.GRID_SIZE
	var tile_size = world_grid.TILE_SIZE
	var placed = 0
	
	for x in range(grid_size):
		for y in range(grid_size):
			
			var terrain_type = world_grid.get_terrain_at(Vector2i(x, y))
			var terrain_data = GameData.get_terrain(terrain_type)
			
			var foliage_list = terrain_data.get("foliage", [])
			var density = terrain_data.get("foliage_density", 0.0)
			
			if foliage_list.is_empty() or density <= 0:
				continue
			
			# Determine number of trees for this tile based on terrain
			# 32x32m tile = ~0.1 hektar. Scale down from 100m reference
			var trees_per_tile: int = 0
			if terrain_type in ["hard_wood_forest", "soft_wood_forest", "mixed_forest"]:
				# Forest tiles get 10-20 trees per 32x32m
				trees_per_tile = randi_range(10, 20)
			elif terrain_type in ["meadow", "clearing"]:
				# Open areas get scattered trees
				trees_per_tile = randi_range(1, 4)
			elif terrain_type == "farmland":
				# Farmland has very few trees
				trees_per_tile = randi_range(0, 2)
			elif terrain_type == "bog":
				# Sparse stunted trees in bogs
				trees_per_tile = randi_range(2, 6)
			elif terrain_type == "mountain":
				# Some trees at lower mountain elevations
				trees_per_tile = randi_range(0, 3)
			else:
				# Default: use density
				if randf() < density:
					trees_per_tile = randi_range(1, 3)
			
			# Filter foliage list to only include trees for forest tiles
			var tree_types: Array = ["oak_tree", "ash_tree", "birch_tree", "pine_tree", "spruce_tree"]
			var filtered_list: Array = []
			
			if terrain_type in ["hard_wood_forest", "soft_wood_forest", "mixed_forest"]:
				# For forests, only place actual trees
				for f in foliage_list:
					var f_str = str(f)
					if tree_types.has(f_str):
						filtered_list.append(f_str)
				if filtered_list.is_empty():
					# Fallback based on forest type - use defaults
					match terrain_type:
						"soft_wood_forest":
							filtered_list = ["pine_tree", "spruce_tree"]
						"hard_wood_forest":
							filtered_list = ["oak_tree", "ash_tree"]
						"mixed_forest":
							filtered_list = ["pine_tree", "oak_tree", "birch_tree"]
						_:
							filtered_list = ["pine_tree"]
			else:
				filtered_list = foliage_list
			
			# Place multiple trees spread across the tile
			for _i in range(trees_per_tile):
				var foliage_type = filtered_list[randi() % filtered_list.size()]
				
				# Random position within tile with margin from edges
				var margin = tile_size * 0.05  # 5% margin for 100m tiles
				var local_x = randf_range(margin, tile_size - margin)
				var local_z = randf_range(margin, tile_size - margin)
				
				var world_x = x * tile_size + local_x
				var world_z = y * tile_size + local_z
				
				# Get interpolated height at this position
				var height = _get_interpolated_height(world_x, world_z, grid_size, tile_size)
				
				var pos = Vector3(world_x, height, world_z)
				
				# Random size variation (0.7 to 1.3 scale for more natural look)
				var size_scale = randf_range(0.7, 1.3)
				
				var foliage_obj = _create_placeholder_foliage(foliage_type, pos, size_scale)
				if foliage_obj:
					foliage_container.add_child(foliage_obj)
					placed += 1
	
	# Debug: count forest tiles
	var forest_counts = {"soft_wood_forest": 0, "hard_wood_forest": 0, "mixed_forest": 0}
	for fx in range(grid_size):
		for fy in range(grid_size):
			var t = world_grid.get_terrain_at(Vector2i(fx, fy))
			if t in forest_counts:
				forest_counts[t] += 1
	print("TerrainRenderer: Forest tiles - barskog: %d, eikeskog: %d, blanding: %d" % [forest_counts["soft_wood_forest"], forest_counts["hard_wood_forest"], forest_counts["mixed_forest"]])
	print("TerrainRenderer: Placed %d foliage objects" % placed)


func _create_placeholder_foliage(foliage_type: String, pos: Vector3, size_scale: float = 1.0) -> Node3D:
	# Apply random rotation for variety
	var rotation_y = randf() * TAU
	
	match foliage_type:
		"oak_tree", "ash_tree", "birch_tree":
			# Deciduous tree - single mesh
			var mesh_instance = MeshInstance3D.new()
			mesh_instance.position = pos
			mesh_instance.rotation.y = rotation_y
			
			var capsule = CapsuleMesh.new()
			capsule.radius = 2.5 * size_scale
			capsule.height = 10.0 * size_scale
			mesh_instance.mesh = capsule
			mesh_instance.position.y += 5.0 * size_scale
			
			var mat = StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			var color_var = randf_range(-0.05, 0.05)
			mat.albedo_color = Color(0.18 + color_var, 0.32 + color_var, 0.18 + color_var)  # Løvtre
			mesh_instance.material_override = mat
			return mesh_instance
		
		"pine_tree", "spruce_tree":
			# Norwegian pine tree with trunk and needle crown
			return _create_pine_tree(pos, size_scale, rotation_y)
		
		"rocks", "boulders":
			# Rock - scaled
			var mesh_instance = MeshInstance3D.new()
			mesh_instance.position = pos
			mesh_instance.rotation.y = rotation_y
			
			var box = BoxMesh.new()
			var base_size = Vector3(2.0 + randf() * 2, 1.5 + randf(), 2.0 + randf() * 2)
			box.size = base_size * size_scale
			mesh_instance.mesh = box
			mesh_instance.position.y += 0.75 * size_scale
			
			var mat = StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(0.45, 0.44, 0.42)  # Grå stein
			mesh_instance.material_override = mat
			return mesh_instance
		
		"reeds", "grass_tufts", "flowers", "undergrowth":
			# Small vegetation - skip for now
			return null
		
		"dead_tree", "stumps":
			# Dead tree - scaled
			var mesh_instance = MeshInstance3D.new()
			mesh_instance.position = pos
			mesh_instance.rotation.y = rotation_y
			
			var cylinder = CylinderMesh.new()
			cylinder.top_radius = 0.4 * size_scale
			cylinder.bottom_radius = 0.6 * size_scale
			cylinder.height = 4.0 * size_scale
			mesh_instance.mesh = cylinder
			mesh_instance.position.y += 2.0 * size_scale
			
			var mat = StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(0.36, 0.32, 0.26)  # Brun busk
			mesh_instance.material_override = mat
			return mesh_instance
		
		_:
			# Unknown foliage type - skip
			return null


func _create_pine_tree(pos: Vector3, size_scale: float, rotation_y: float) -> Node3D:
	# Simplified pine tree - single mesh for better performance
	# Still visually distinct: cone crown on cylinder trunk
	
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.position = pos
	mesh_instance.rotation.y = rotation_y
	
	var trunk_height = 6.0 * size_scale
	var crown_height = 8.0 * size_scale
	
	# Use cone for the whole tree (crown-focused look)
	var cone = CylinderMesh.new()
	cone.top_radius = 0.2 * size_scale
	cone.bottom_radius = 3.0 * size_scale
	cone.height = crown_height
	mesh_instance.mesh = cone
	# Add tree height offset to terrain height (pos.y already contains terrain height)
	mesh_instance.position.y = pos.y + trunk_height + crown_height * 0.5
	
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var color_var = randf_range(-0.03, 0.03)
	mat.albedo_color = Color(0.12 + color_var, 0.24 + color_var, 0.14 + color_var)  # Bartre
	mesh_instance.material_override = mat
	
	return mesh_instance
