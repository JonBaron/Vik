class_name TerrainRenderer
extends Node3D
## Landscape node: builds terrain, water and foliage from WorldGrid and applies season visuals.
## Height and wave lookups live in TerrainHeightField and WaveModel, which can be used without this node.

@export var world_grid_path: NodePath = NodePath("../WorldGrid")
## When true, only terrain and water meshes are generated (no trees, rocks, crops).
@export var skip_foliage: bool = false
## When false, water mesh is not shown (e.g. for terrain-only dev view). Mesh is still created so it can be toggled on.
@export var show_water: bool = true

var world_grid: WorldGrid

var terrain_mesh_instance: MeshInstance3D
# Seabed expanse: corner quads under water, outside the tile world
var seabed_expanse_mesh_instance: MeshInstance3D

# Water rendering (ocean, waves, reflections)
var water_renderer: WaterRenderer

# Foliage container; details (trees, scatter) and season material lists live in TerrainDetails
var foliage_container: Node3D
var terrain_details: Node  # TerrainDetails - loaded dynamically to avoid parse-order issues

## Height lookup for the current world; rebuilt on each generate_terrain().
var height_field: TerrainHeightField
## Finished mesh surface (smooth + noise). Building placement reads this, not a raycast.
var surface: TerrainMeshBuilder
var season := TerrainSeason.new()

# Raycast onto terrain mesh (e.g. for foliage placement and surface queries)
const FOLIAGE_RAY_ORIGIN_HEIGHT: float = 200.0
const FOLIAGE_RAY_END_HEIGHT: float = -50.0
## Collision layer of the terrain mesh (TerrainMeshBuilder); clickables use layer 2.
const TERRAIN_COLLISION_LAYER: int = 1


func _ready() -> void:
	if not world_grid_path.is_empty():
		var node = get_node_or_null(world_grid_path)
		if node is WorldGrid:
			world_grid = node
	_setup_containers()
	print("TerrainRenderer: Ready")


func _setup_containers() -> void:
	water_renderer = WaterRenderer.new()
	water_renderer.name = "WaterRenderer"
	water_renderer.show_water = show_water
	add_child(water_renderer)

	foliage_container = Node3D.new()
	foliage_container.name = "Foliage"
	add_child(foliage_container)
	var TerrainDetailsScript: GDScript = load("res://game_rendering/terrain/terrain_details.gd") as GDScript
	if TerrainDetailsScript:
		terrain_details = TerrainDetailsScript.new()
		terrain_details.name = "TerrainDetails"
		add_child(terrain_details)
	else:
		push_error("TerrainRenderer: Could not load TerrainDetails script")


## Clear all terrain meshes and foliage
func clear_terrain() -> void:
	print("TerrainRenderer: Clearing terrain...")
	surface = null
	if terrain_mesh_instance:
		terrain_mesh_instance.queue_free()
		terrain_mesh_instance = null
	if seabed_expanse_mesh_instance:
		seabed_expanse_mesh_instance.queue_free()
		seabed_expanse_mesh_instance = null
	if water_renderer:
		water_renderer.clear_water()
	if terrain_details:
		terrain_details.clear_foliage_tracking()
	for child in foliage_container.get_children():
		child.queue_free()


func generate_terrain(progress_callback: Callable = Callable()) -> void:
	if not world_grid:
		var node = get_node_or_null(world_grid_path)
		if node is WorldGrid:
			world_grid = node
		else:
			push_error("TerrainRenderer: No WorldGrid found!")
			return

	var start_time = Time.get_ticks_msec()
	# Progress range 40-90: clear(40), terrain mesh(42-50), water(52), foliage(55-88), done(90)
	if progress_callback.is_valid():
		progress_callback.call(40, "Rydder terreng...")
	print("TerrainRenderer: Generating terrain mesh...")
	clear_terrain()
	await get_tree().process_frame

	if progress_callback.is_valid():
		progress_callback.call(42, "Bygger terrengmesh...")
	var t1 = Time.get_ticks_msec()
	height_field = TerrainHeightField.new(world_grid)
	var builder := TerrainMeshBuilder.new(world_grid, height_field)
	terrain_mesh_instance = builder.build_terrain()
	surface = builder
	add_child(terrain_mesh_instance)
	seabed_expanse_mesh_instance = builder.build_seabed_expanse()
	add_child(seabed_expanse_mesh_instance)
	move_child(seabed_expanse_mesh_instance, 0)
	await get_tree().process_frame  # Let physics register terrain collision before foliage raycasts
	print("  Terrain mesh: %.2fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	if progress_callback.is_valid():
		progress_callback.call(50, "Bygger vann...")

	var t2 = Time.get_ticks_msec()
	if water_renderer:
		water_renderer.show_water = show_water
		water_renderer.generate_water(world_grid)
	print("  Water mesh: %.2fs" % ((Time.get_ticks_msec() - t2) / 1000.0))
	if skip_foliage:
		if progress_callback.is_valid():
			progress_callback.call(90, "Landskap ferdig")
		print("TerrainRenderer: Complete in %.2fs (no foliage)" % ((Time.get_ticks_msec() - start_time) / 1000.0))
		return

	if progress_callback.is_valid():
		progress_callback.call(55, "Plasserer trær og vegetasjon...")
	# TerrainDetails reports 0..1, mapped to 55-88%
	var foliage_progress := func(fol_progress: float) -> void:
		if progress_callback.is_valid():
			progress_callback.call(55.0 + fol_progress * 33.0, "Plasserer trær og vegetasjon...")

	var t3 = Time.get_ticks_msec()
	if terrain_details:
		await terrain_details.place_foliage(self, world_grid, foliage_container, foliage_progress)
	var total_foliage := foliage_container.get_child_count()
	if terrain_details and terrain_details._chunk_mode:
		total_foliage = 0
		for chunk in foliage_container.get_children():
			total_foliage += chunk.get_child_count()
	print("  Foliage: %.2fs with %d objects" % [(Time.get_ticks_msec() - t3) / 1000.0, total_foliage])
	if progress_callback.is_valid():
		progress_callback.call(90, "Landskap ferdig")
	print("TerrainRenderer: Complete in %.2fs with %d foliage objects" % [(Time.get_ticks_msec() - start_time) / 1000.0, foliage_container.get_child_count()])


## Apply season visuals; animate over TerrainSeason.TRANSITION_DURATION if animate is true (e.g. on advance_turn).
## phase: 0-7 (tidlig vinter, sen vinter, tidlig vår, sen vår, tidlig sommer, sen sommer, tidlig høst, sen høst).
## When called right after terrain generation, use animate = false for instant apply.
func apply_season(phase: int, animate: bool = true) -> void:
	phase = clampi(phase, 0, 7)
	if not terrain_mesh_instance or not terrain_details:
		return
	var terrain_mat := terrain_mesh_instance.material_override as ShaderMaterial
	if not terrain_mat or not terrain_mat.shader:
		return
	if water_renderer:
		water_renderer.apply_season(phase, animate)
	season.apply(self, terrain_mat, terrain_details, phase, animate)


## Show or hide water mesh (e.g. for terrain-only dev view). No need to regenerate.
func set_water_visible(visible: bool) -> void:
	show_water = visible
	if water_renderer:
		water_renderer.set_water_visible(visible)


## Set tile grid overlay on terrain and water. Use for UI toggle or after regenerate.
func set_grid_visible(visible: bool) -> void:
	var terrain_mat := _terrain_shader_material()
	if terrain_mat:
		terrain_mat.set_shader_parameter("show_grid", visible)
	if water_renderer:
		water_renderer.set_grid_visible(visible)


## Toggle tile grid overlay on terrain and water. Called by World on T key.
func toggle_grid() -> void:
	var terrain_mat := _terrain_shader_material()
	var current: bool = terrain_mat.get_shader_parameter("show_grid") if terrain_mat else false
	set_grid_visible(not current)


func _terrain_shader_material() -> ShaderMaterial:
	if not terrain_mesh_instance:
		return null
	var mat := terrain_mesh_instance.material_override as ShaderMaterial
	return mat if mat and mat.shader else null


# --- Surface queries ---


## Wave model shared with the ocean shader. Stable instance; hold it instead of this node for buoyancy queries.
func get_wave_model() -> WaveModel:
	return water_renderer.waves if water_renderer else null


## World-space water surface height at (world_x, world_z). Used by ships for buoyancy.
func get_water_height_at(world_x: float, world_z: float) -> float:
	return water_renderer.waves.height_at(world_x, world_z)


## Wave slope (dx, dz) at (world_x, world_z) for ship pitch/roll.
func get_water_gradient_at(world_x: float, world_z: float) -> Vector2:
	return water_renderer.waves.gradient_at(world_x, world_z)


func get_water_level() -> float:
	return WaveModel.WATER_LEVEL


## Keep the ground along `a`–`b` (world XZ, radius in m) free of trees and scatter, e.g. a beach where ships lie.
func clear_foliage_zone(a: Vector2, b: Vector2, radius: float) -> void:
	if terrain_details:
		terrain_details.add_clear_zone(a, b, radius, foliage_container)


## Rebuild the land and water meshes from the heightmap after a farm is founded. The mesh keeps
## the natural slope, including surface noise. Leaves foliage in place; call clear_settlement_foliage next.
func remesh_from_heightmap() -> void:
	if not world_grid:
		var node = get_node_or_null(world_grid_path)
		if node is WorldGrid:
			world_grid = node
		else:
			push_error("TerrainRenderer: No WorldGrid found for remesh")
			return
	if terrain_mesh_instance:
		terrain_mesh_instance.queue_free()
		terrain_mesh_instance = null
	if seabed_expanse_mesh_instance:
		seabed_expanse_mesh_instance.queue_free()
		seabed_expanse_mesh_instance = null
	height_field = TerrainHeightField.new(world_grid)
	var builder := TerrainMeshBuilder.new(world_grid, height_field)
	terrain_mesh_instance = builder.build_terrain()
	surface = builder
	add_child(terrain_mesh_instance)
	seabed_expanse_mesh_instance = builder.build_seabed_expanse()
	add_child(seabed_expanse_mesh_instance)
	move_child(seabed_expanse_mesh_instance, 0)
	if water_renderer:
		water_renderer.clear_water()
		water_renderer.show_water = show_water
		water_renderer.generate_water(world_grid)
	# Let physics register the new collision before buildings and people query the surface.
	# Two physics frames: one to create shapes, one before raycasts used for placement (#171).
	await get_tree().physics_frame
	await get_tree().physics_frame


## Remove terrain trees/scatter/rocks from a founded 3×3 yard. WorkArea props under Farmstead_* stay.
func clear_settlement_foliage(center: Vector2i) -> void:
	if terrain_details and foliage_container and world_grid:
		terrain_details.clear_settlement_yard(center, world_grid, foliage_container)


## Terrain surface height at (world_x, world_z). The finished mesh (smooth + noise), sampled once
## from the vertex grid. Not a per-frame raycast. Falls back to the height field before the mesh exists.
func get_terrain_surface_height_at(world_x: float, world_z: float) -> float:
	if surface:
		return surface.surface_height_at(world_x, world_z)
	if not height_field:
		height_field = TerrainHeightField.new(world_grid)
	return height_field.height_at(world_x, world_z)


## Terrain surface at (world_x, world_z) via raycast: { "position": Vector3, "normal": Vector3 } or empty if no hit.
## Used by TerrainDetails for slope/placement. Only the terrain's collision layer counts: ship and building
## click boxes would otherwise raise the ground where they stand.
func get_terrain_surface_at(world_x: float, world_z: float) -> Dictionary:
	var space_state = get_world_3d().direct_space_state
	var from = Vector3(world_x, FOLIAGE_RAY_ORIGIN_HEIGHT, world_z)
	var to = Vector3(world_x, FOLIAGE_RAY_END_HEIGHT, world_z)
	var result = space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, TERRAIN_COLLISION_LAYER))
	if not result or not result.has("position"):
		return {}
	if not result.has("normal"):
		return { "position": result.position, "normal": Vector3.UP }
	return { "position": result.position, "normal": result.normal }
