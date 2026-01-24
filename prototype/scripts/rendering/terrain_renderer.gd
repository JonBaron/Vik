class_name TerrainRenderer
extends Node3D
## Generates 3D terrain mesh from WorldGrid

@export var world_grid: WorldGrid

# Terrain mesh
var terrain_mesh_instance: MeshInstance3D
var water_mesh_instance: MeshInstance3D

# Materials
var terrain_material: StandardMaterial3D
var water_material: ShaderMaterial

# Foliage containers
var foliage_container: Node3D

# Constants
const VERTICES_PER_TILE: int = 2  # Simplified for performance
const WATER_LEVEL: float = 0.0


func _ready() -> void:
	_setup_materials()
	_setup_containers()


func _setup_materials() -> void:
	# Basic terrain material
	terrain_material = StandardMaterial3D.new()
	terrain_material.vertex_color_use_as_albedo = true
	terrain_material.roughness = 0.9
	
	# Water material (basic for now, can be replaced with shader)
	var water_mat = StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.2, 0.4, 0.6, 0.8)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.roughness = 0.1
	water_mat.metallic = 0.3
	water_material = null  # Will use StandardMaterial3D for now


func _setup_containers() -> void:
	foliage_container = Node3D.new()
	foliage_container.name = "Foliage"
	add_child(foliage_container)


func generate_terrain() -> void:
	if not world_grid:
		push_error("TerrainRenderer: No WorldGrid assigned")
		return
	
	print("TerrainRenderer: Generating terrain mesh...")
	
	# Remove old meshes
	if terrain_mesh_instance:
		terrain_mesh_instance.queue_free()
	if water_mesh_instance:
		water_mesh_instance.queue_free()
	
	# Clear foliage
	for child in foliage_container.get_children():
		child.queue_free()
	
	# Generate new meshes
	terrain_mesh_instance = _create_terrain_mesh()
	add_child(terrain_mesh_instance)
	
	water_mesh_instance = _create_water_mesh()
	add_child(water_mesh_instance)
	
	# Place foliage
	_place_foliage()
	
	print("TerrainRenderer: Terrain mesh generated")


func _create_terrain_mesh() -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "TerrainMesh"
	
	var surface_tool = SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var grid_size = world_grid.GRID_SIZE
	var tile_size = world_grid.TILE_SIZE
	
	# Generate vertices for each tile
	for x in range(grid_size):
		for y in range(grid_size):
			var terrain_type = world_grid.get_terrain_at(Vector2i(x, y))
			
			# Skip water tiles for terrain mesh
			if terrain_type in ["deep_sea", "coast", "river"]:
				continue
			
			# Get heights at corners
			var h00 = world_grid.get_height_at(Vector2i(x, y))
			var h10 = world_grid.get_height_at(Vector2i(x + 1, y)) if x + 1 < grid_size else h00
			var h01 = world_grid.get_height_at(Vector2i(x, y + 1)) if y + 1 < grid_size else h00
			var h11 = world_grid.get_height_at(Vector2i(x + 1, y + 1)) if x + 1 < grid_size and y + 1 < grid_size else h00
			
			# Smooth transition with neighbors
			h00 = _smooth_height(x, y, h00)
			h10 = _smooth_height(x + 1, y, h10)
			h01 = _smooth_height(x, y + 1, h01)
			h11 = _smooth_height(x + 1, y + 1, h11)
			
			# World positions
			var p00 = Vector3(x * tile_size, h00, y * tile_size)
			var p10 = Vector3((x + 1) * tile_size, h10, y * tile_size)
			var p01 = Vector3(x * tile_size, h01, (y + 1) * tile_size)
			var p11 = Vector3((x + 1) * tile_size, h11, (y + 1) * tile_size)
			
			# Color based on terrain type
			var color = _get_terrain_color(terrain_type)
			
			# Add two triangles for quad
			_add_triangle(surface_tool, p00, p10, p11, color)
			_add_triangle(surface_tool, p00, p11, p01, color)
	
	surface_tool.generate_normals()
	mesh_instance.mesh = surface_tool.commit()
	mesh_instance.material_override = terrain_material
	
	# Add collision
	mesh_instance.create_trimesh_collision()
	
	return mesh_instance


func _smooth_height(x: int, y: int, base_height: float) -> float:
	if not world_grid:
		return base_height
	
	var grid_size = world_grid.GRID_SIZE
	var total = base_height
	var count = 1
	
	# Average with neighbors
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var nx = x + dx
			var ny = y + dy
			if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
				total += world_grid.get_height_at(Vector2i(nx, ny))
				count += 1
	
	return lerp(base_height, total / count, 0.3)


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
			return Color(0.1, 0.2, 0.4)
		"coast":
			return Color(0.2, 0.4, 0.6)
		"beach":
			return Color(0.9, 0.85, 0.7)
		"fjord_shore":
			return Color(0.5, 0.55, 0.5)
		"hard_wood_forest":
			return Color(0.2, 0.45, 0.2)
		"soft_wood_forest":
			return Color(0.15, 0.35, 0.2)
		"mixed_forest":
			return Color(0.2, 0.4, 0.2)
		"bog":
			return Color(0.35, 0.3, 0.2)
		"meadow":
			return Color(0.4, 0.6, 0.3)
		"farmland":
			return Color(0.5, 0.4, 0.25)
		"hills":
			return Color(0.55, 0.5, 0.4)
		"mountain":
			return Color(0.6, 0.6, 0.6)
		"river":
			return Color(0.3, 0.5, 0.7)
		"river_bank":
			return Color(0.45, 0.5, 0.35)
		"clearing":
			return Color(0.5, 0.6, 0.35)
		_:
			return Color(0.5, 0.5, 0.5)


func _create_water_mesh() -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "WaterMesh"
	
	var grid_size = world_grid.GRID_SIZE
	var tile_size = world_grid.TILE_SIZE
	var world_size = grid_size * tile_size
	
	# Create a simple plane for water
	var plane_mesh = PlaneMesh.new()
	plane_mesh.size = Vector2(world_size, world_size)
	plane_mesh.subdivide_width = 4
	plane_mesh.subdivide_depth = 4
	
	mesh_instance.mesh = plane_mesh
	mesh_instance.position = Vector3(world_size / 2, WATER_LEVEL, world_size / 2)
	
	# Water material
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.35, 0.5, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.05
	mat.metallic = 0.2
	mesh_instance.material_override = mat
	
	return mesh_instance


func _place_foliage() -> void:
	# Place placeholder objects for trees based on terrain type
	var grid_size = world_grid.GRID_SIZE
	var tile_size = world_grid.TILE_SIZE
	
	for x in range(grid_size):
		for y in range(grid_size):
			var terrain_type = world_grid.get_terrain_at(Vector2i(x, y))
			var terrain_data = GameData.get_terrain(terrain_type)
			
			var foliage_list = terrain_data.get("foliage", [])
			var density = terrain_data.get("foliage_density", 0.0)
			
			if foliage_list.is_empty() or density <= 0:
				continue
			
			# Random chance to place foliage
			if randf() > density:
				continue
			
			# Place a simple placeholder (box or sphere)
			var foliage_type = foliage_list[randi() % foliage_list.size()]
			var pos = Vector3(
				(x + randf()) * tile_size,
				world_grid.get_height_at(Vector2i(x, y)),
				(y + randf()) * tile_size
			)
			
			var foliage_obj = _create_placeholder_foliage(foliage_type, pos)
			if foliage_obj:
				foliage_container.add_child(foliage_obj)


func _create_placeholder_foliage(foliage_type: String, pos: Vector3) -> Node3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.position = pos
	
	var mat = StandardMaterial3D.new()
	
	match foliage_type:
		"oak_tree", "ash_tree", "birch_tree":
			# Deciduous tree - sphere on cylinder
			var capsule = CapsuleMesh.new()
			capsule.radius = 2.0
			capsule.height = 8.0
			mesh_instance.mesh = capsule
			mesh_instance.position.y += 4.0
			mat.albedo_color = Color(0.2, 0.5, 0.2)
		"pine_tree", "spruce_tree":
			# Conifer - cone
			var cylinder = CylinderMesh.new()
			cylinder.top_radius = 0.2
			cylinder.bottom_radius = 3.0
			cylinder.height = 10.0
			mesh_instance.mesh = cylinder
			mesh_instance.position.y += 5.0
			mat.albedo_color = Color(0.15, 0.4, 0.2)
		"rocks", "boulders":
			# Rock - irregular box
			var box = BoxMesh.new()
			box.size = Vector3(1.5 + randf() * 2, 1.0 + randf(), 1.5 + randf() * 2)
			mesh_instance.mesh = box
			mesh_instance.position.y += 0.5
			mat.albedo_color = Color(0.5, 0.5, 0.5)
		"reeds", "grass_tufts":
			# Small vegetation - thin cylinder
			var cylinder = CylinderMesh.new()
			cylinder.top_radius = 0.1
			cylinder.bottom_radius = 0.2
			cylinder.height = 1.0
			mesh_instance.mesh = cylinder
			mesh_instance.position.y += 0.5
			mat.albedo_color = Color(0.4, 0.5, 0.3)
		"dead_tree":
			# Dead tree - thin cylinder
			var cylinder = CylinderMesh.new()
			cylinder.top_radius = 0.3
			cylinder.bottom_radius = 0.5
			cylinder.height = 5.0
			mesh_instance.mesh = cylinder
			mesh_instance.position.y += 2.5
			mat.albedo_color = Color(0.4, 0.35, 0.3)
		_:
			return null
	
	mesh_instance.material_override = mat
	return mesh_instance
