class_name WorldExplorationFog
extends Node3D
## Overhead fog cover for the orbital map; no engine state changes.
var _mesh: MeshInstance3D
var _grid: WorldGrid
var _perspective: ExplorationPerspective

func setup(grid: WorldGrid, perspective: ExplorationPerspective) -> void:
	_grid = grid
	_perspective = perspective
	_mesh = MeshInstance3D.new()
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh.material_override = mat
	add_child(_mesh)

func refresh() -> void:
	if not is_instance_valid(_grid) or not is_instance_valid(_mesh):
		return
	visible = _perspective.knowledge() != null
	if not visible:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tile: float = _grid.TILE_SIZE
	# An overhead opaque cover; remembered terrain uses a translucent cover.
	# The plane is intentionally high enough to cover buildings and terrain.
	for x in _grid.grid_size:
		for y in _grid.grid_size:
			var state := _perspective.tile_state(Vector2i(x, y))
			if state == 2:
				continue
			var h: float = 220.0
			var a := Vector3(x * tile, h, y * tile)
			var b := a + Vector3(tile, 0, 0)
			var c := a + Vector3(tile, 0, tile)
			var d := a + Vector3(0, 0, tile)
			var color := Color(0.025, 0.03, 0.04, 1.0 if state == 0 else 0.42)
			for v in [a, b, c, a, c, d]:
				st.set_color(color)
				st.add_vertex(v)
	_mesh.mesh = st.commit() if st.get_vertex_count() > 0 else null
