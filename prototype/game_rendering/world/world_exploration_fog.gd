class_name WorldExplorationFog
extends Node3D
## Per-tile fog texture shared by the terrain and water materials. Observer mode disables it.
var _grid: WorldGrid
var _perspective: ExplorationPerspective
var _texture: ImageTexture

func setup(grid: WorldGrid, perspective: ExplorationPerspective) -> void:
	_grid = grid
	_perspective = perspective

func refresh() -> void:
	if not is_instance_valid(_grid):
		return
	var terrain := get_parent().get_node_or_null("TerrainRenderer") as TerrainRenderer
	if terrain == null or terrain.terrain_mesh_instance == null:
		return
	var k := _perspective.knowledge()
	var enabled := k != null
	var n: int = _grid.grid_size
	if enabled:
		var img := Image.create_empty(n, n, false, Image.FORMAT_RGB8)
		for x in n:
			for y in n:
				var pos := Vector2i(x, y)
				var state := 1.0 if k.is_visible(pos) else (0.5 if k.is_discovered(pos) else 0.0)
				img.set_pixel(x, y, Color(state, state, state))
		_texture = ImageTexture.create_from_image(img)
	var materials: Array[ShaderMaterial] = []
	for mesh in [terrain.terrain_mesh_instance, terrain.seabed_expanse_mesh_instance, terrain.water_renderer.ocean_expanse_mesh_instance]:
		if is_instance_valid(mesh) and mesh.material_override is ShaderMaterial:
			materials.append(mesh.material_override)
	for mat in materials:
		mat.set_shader_parameter("exploration_enabled", enabled)
		mat.set_shader_parameter("exploration_extent", float(n) * _grid.TILE_SIZE)
		if enabled:
			mat.set_shader_parameter("exploration_map", _texture)
	# Foliage is partly batched across tiles. Hide it in restricted mode rather than leak
	# unknown trees or crops; a future per-instance foliage shader can restore known foliage.
	if terrain.foliage_container:
		terrain.foliage_container.visible = not enabled
