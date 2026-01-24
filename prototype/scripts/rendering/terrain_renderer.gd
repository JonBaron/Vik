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


func generate_terrain() -> void:
	if not world_grid:
		# Try to get it again
		var node = get_node_or_null(world_grid_path)
		if node is WorldGrid:
			world_grid = node
		else:
			push_error("TerrainRenderer: No WorldGrid found!")
			return
	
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
	
	# Generate new meshes
	terrain_mesh_instance = _create_terrain_mesh()
	add_child(terrain_mesh_instance)
	
	water_mesh_instance = _create_water_mesh()
	add_child(water_mesh_instance)
	
	# Place foliage (limited for performance)
	_place_foliage()
	
	print("TerrainRenderer: Terrain mesh generated with %d foliage objects" % foliage_container.get_child_count())


func _create_terrain_mesh() -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "TerrainMesh"
	
	var surface_tool = SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var grid_size = world_grid.GRID_SIZE
	var tile_size = world_grid.TILE_SIZE
	
	# Subdivisions per tile - with 32x32 grid at 40m tiles, we need 4x4 subdivisions
	# to get similar detail as the old 128x128 grid at 10m tiles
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
			var color = _get_terrain_color(terrain_type)
			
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
	
	# Create material
	var mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	mesh_instance.material_override = mat
	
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
	
	# Don't smooth mountains and hills as aggressively - they should stay tall
	if terrain_type in ["mountain", "hills"]:
		# Only smooth slightly with similar terrain
		var total = base_height
		var count = 1
		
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
					if neighbor_terrain in ["mountain", "hills", "soft_wood_forest"]:
						total += neighbor_height
						count += 1
					else:
						# Use this tile's height instead to prevent pulling down
						total += base_height * 0.8
						count += 1
		
		return lerp(base_height, total / count, 0.2)  # Less smoothing for mountains
	
	# For edges of the map, extend the terrain outward
	if x == 0 or x == grid_size - 1 or y == 0 or y == grid_size - 1:
		return base_height  # No smoothing at edges
	
	# Average with neighbors for smoother terrain
	var total = base_height
	var count = 1
	
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var nx = x + dx
			var ny = y + dy
			if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
				total += world_grid.get_height_at(Vector2i(nx, ny))
				count += 1
	
	return lerp(base_height, total / count, 0.4)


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
	match terrain_type:
		"deep_sea":
			return Color(0.1, 0.2, 0.5)
		"coast":
			return Color(0.2, 0.35, 0.5)
		"beach":
			return Color(0.85, 0.8, 0.65)
		"fjord_shore":
			return Color(0.45, 0.5, 0.45)
		"hard_wood_forest":
			return Color(0.18, 0.4, 0.18)
		"soft_wood_forest":
			return Color(0.12, 0.32, 0.18)
		"mixed_forest":
			return Color(0.16, 0.38, 0.2)
		"bog":
			return Color(0.32, 0.28, 0.2)
		"meadow":
			return Color(0.45, 0.6, 0.3)
		"farmland":
			return Color(0.5, 0.42, 0.28)
		"hills":
			return Color(0.52, 0.48, 0.4)
		"mountain":
			return Color(0.55, 0.55, 0.55)
		"river":
			return Color(0.25, 0.45, 0.6)
		"river_bank":
			return Color(0.4, 0.48, 0.35)
		"clearing":
			return Color(0.5, 0.58, 0.38)
		_:
			return Color(0.5, 0.5, 0.5)


func _create_water_mesh() -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "WaterMesh"
	
	var grid_size = world_grid.GRID_SIZE
	var tile_size = world_grid.TILE_SIZE
	var world_size = grid_size * tile_size
	
	# Create a higher-detail plane for water
	var plane_mesh = PlaneMesh.new()
	plane_mesh.size = Vector2(world_size, world_size)
	plane_mesh.subdivide_width = 64
	plane_mesh.subdivide_depth = 64
	
	mesh_instance.mesh = plane_mesh
	mesh_instance.position = Vector3(world_size / 2, WATER_LEVEL - 0.3, world_size / 2)
	
	# Nordic sea water material - deep and opaque
	var mat = StandardMaterial3D.new()
	
	# Dark Nordic sea color - much less transparent
	mat.albedo_color = Color(0.08, 0.18, 0.28, 0.97)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	
	# Reflective water surface
	mat.roughness = 0.05
	mat.metallic = 0.6
	mat.metallic_specular = 0.8
	
	# Subtle rim/fresnel effect for realism
	mat.rim_enabled = true
	mat.rim = 0.3
	mat.rim_tint = 0.5
	
	# Clearcoat for wet sheen
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.4
	mat.clearcoat_roughness = 0.1
	
	# Render both sides
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	
	mesh_instance.material_override = mat
	
	return mesh_instance


func _place_foliage() -> void:
	# Place trees and objects for each tile
	var grid_size = world_grid.GRID_SIZE
	var tile_size = world_grid.TILE_SIZE
	var placed = 0
	var max_foliage = 15000  # Increased limit for more trees
	
	for x in range(grid_size):
		for y in range(grid_size):
			if placed >= max_foliage:
				break
			
			var terrain_type = world_grid.get_terrain_at(Vector2i(x, y))
			var terrain_data = GameData.get_terrain(terrain_type)
			
			var foliage_list = terrain_data.get("foliage", [])
			var density = terrain_data.get("foliage_density", 0.0)
			
			if foliage_list.is_empty() or density <= 0:
				continue
			
			# Determine number of trees for this tile based on terrain
			var trees_per_tile: int = 0
			if terrain_type in ["hard_wood_forest", "soft_wood_forest", "mixed_forest"]:
				# Forest tiles get 10-30 trees
				trees_per_tile = randi_range(10, 30)
			elif terrain_type in ["meadow", "clearing", "farmland"]:
				# Open areas get 1-3 trees
				trees_per_tile = randi_range(0, 3)
			elif terrain_type in ["hills", "bog"]:
				# Sparse vegetation
				trees_per_tile = randi_range(2, 8)
			else:
				# Default: use density
				if randf() < density:
					trees_per_tile = 1
			
			# Place multiple trees spread across the tile
			for _i in range(trees_per_tile):
				if placed >= max_foliage:
					break
				
				var foliage_type = foliage_list[randi() % foliage_list.size()]
				
				# Random position within tile with margin from edges
				var margin = tile_size * 0.1
				var local_x = randf_range(margin, tile_size - margin)
				var local_z = randf_range(margin, tile_size - margin)
				
				var world_x = x * tile_size + local_x
				var world_z = y * tile_size + local_z
				
				# Get interpolated height at this position
				var height = _get_interpolated_height(world_x, world_z, grid_size, tile_size)
				
				var pos = Vector3(world_x, height, world_z)
				
				# Random size variation (0.6 to 1.4 scale)
				var size_scale = randf_range(0.6, 1.4)
				
				var foliage_obj = _create_placeholder_foliage(foliage_type, pos, size_scale)
				if foliage_obj:
					foliage_container.add_child(foliage_obj)
					placed += 1
	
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
			mat.albedo_color = Color(0.2 + color_var, 0.45 + color_var, 0.2 + color_var)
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
			mat.albedo_color = Color(0.5, 0.48, 0.45)
			mesh_instance.material_override = mat
			return mesh_instance
		
		"reeds", "grass_tufts", "flowers":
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
			mat.albedo_color = Color(0.4, 0.35, 0.28)
			mesh_instance.material_override = mat
			return mesh_instance
		
		_:
			return null
	
	return null


func _create_pine_tree(pos: Vector3, size_scale: float, rotation_y: float) -> Node3D:
	# Create a Norwegian pine tree with:
	# - Gray/brown bark at the bottom of trunk
	# - Orange/rusty bark higher up
	# - Green needle crown on top
	
	var tree_root = Node3D.new()
	tree_root.position = pos
	tree_root.rotation.y = rotation_y
	
	var trunk_height = 8.0 * size_scale
	var crown_height = 6.0 * size_scale
	var trunk_radius = 0.4 * size_scale
	
	# Lower trunk - gray bark
	var lower_trunk = MeshInstance3D.new()
	var lower_cyl = CylinderMesh.new()
	lower_cyl.top_radius = trunk_radius * 0.9
	lower_cyl.bottom_radius = trunk_radius
	lower_cyl.height = trunk_height * 0.4
	lower_trunk.mesh = lower_cyl
	lower_trunk.position.y = trunk_height * 0.2
	
	var lower_mat = StandardMaterial3D.new()
	lower_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lower_mat.albedo_color = Color(0.35, 0.32, 0.28)  # Gray-brown bark
	lower_trunk.material_override = lower_mat
	tree_root.add_child(lower_trunk)
	
	# Upper trunk - orange/rusty bark
	var upper_trunk = MeshInstance3D.new()
	var upper_cyl = CylinderMesh.new()
	upper_cyl.top_radius = trunk_radius * 0.6
	upper_cyl.bottom_radius = trunk_radius * 0.9
	upper_cyl.height = trunk_height * 0.6
	upper_trunk.mesh = upper_cyl
	upper_trunk.position.y = trunk_height * 0.4 + trunk_height * 0.3
	
	var upper_mat = StandardMaterial3D.new()
	upper_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	upper_mat.albedo_color = Color(0.6, 0.35, 0.2)  # Orange-rusty bark
	upper_trunk.material_override = upper_mat
	tree_root.add_child(upper_trunk)
	
	# Crown - green needle layers (cone shape)
	var crown = MeshInstance3D.new()
	var crown_cone = CylinderMesh.new()
	crown_cone.top_radius = 0.2 * size_scale
	crown_cone.bottom_radius = 2.5 * size_scale
	crown_cone.height = crown_height
	crown.mesh = crown_cone
	crown.position.y = trunk_height + crown_height * 0.4
	
	var crown_mat = StandardMaterial3D.new()
	crown_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Slight color variation for realism
	var color_var = randf_range(-0.03, 0.03)
	crown_mat.albedo_color = Color(0.1 + color_var, 0.28 + color_var, 0.12 + color_var)  # Dark green needles
	crown.material_override = crown_mat
	tree_root.add_child(crown)
	
	return tree_root
