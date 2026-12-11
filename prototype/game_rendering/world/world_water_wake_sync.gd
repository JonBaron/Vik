class_name WorldWaterWakeSync
extends RefCounted
## Pushes ship positions into the ocean shader for hull foam / wake, and each hull's waterline plane
## so the shader can lay the water onto it around the hull instead of cutting through the planking.

const MAX_SHIPS: int = 8

var _water_material: ShaderMaterial = null
var _prev_ship_positions: Dictionary = {}


func has_water_material() -> bool:
	return _water_material != null


func setup_from_terrain(terrain_renderer: TerrainRenderer) -> void:
	_water_material = null
	if terrain_renderer and terrain_renderer.water_renderer and terrain_renderer.water_renderer.ocean_expanse_mesh_instance:
		var mi := terrain_renderer.water_renderer.ocean_expanse_mesh_instance as MeshInstance3D
		if mi and mi.material_override is ShaderMaterial:
			_water_material = mi.material_override as ShaderMaterial


func set_water_material(mat: ShaderMaterial) -> void:
	_water_material = mat


func update(delta: float, scene_tree: SceneTree) -> void:
	if not _water_material or scene_tree == null:
		return
	var data := PackedVector4Array()
	var planes := PackedVector4Array()
	var extents := PackedVector2Array()
	var speeds: Array[float] = []
	data.resize(MAX_SHIPS)
	planes.resize(MAX_SHIPS)
	extents.resize(MAX_SHIPS)
	speeds.resize(MAX_SHIPS)
	for i in MAX_SHIPS:
		data[i] = Vector4(0.0, 0.0, 1.0, 0.0)
		planes[i] = Vector4(0.0, 1.0, 0.0, 0.0)
		speeds[i] = 0.0
	var inv_delta := 1.0 / maxf(delta, 0.001)
	var count := 0
	for node in scene_tree.get_nodes_in_group("world_ships"):
		var ship := node as Node3D
		if count >= MAX_SHIPS or not is_instance_valid(ship) or not ship.is_inside_tree() or not ship.is_visible_in_tree() or ShipBeaching.is_beached(ship):
			continue
		var ry: float = ship.rotation.y
		var pos := ship.global_position
		data[count] = Vector4(pos.x, pos.z, cos(ry), -sin(ry))
		var up := ship.global_basis.y.normalized()
		planes[count] = Vector4(up.x, up.y, up.z, pos.y)
		extents[count] = ShipMotion.hull_extent(ship)
		var sid := ship.get_instance_id()
		var cur_pos := Vector2(pos.x, pos.z)
		if _prev_ship_positions.has(sid):
			speeds[count] = cur_pos.distance_to(_prev_ship_positions[sid]) * inv_delta
		_prev_ship_positions[sid] = cur_pos
		count += 1
	_water_material.set_shader_parameter("ship_count", count)
	_water_material.set_shader_parameter("ship_data", data)
	_water_material.set_shader_parameter("ship_plane", planes)
	_water_material.set_shader_parameter("ship_extent", extents)
	_water_material.set_shader_parameter("ship_speeds", speeds)
