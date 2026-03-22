class_name WorldWaterWakeSync
extends RefCounted
## Pushes ship positions into the ocean shader for hull foam / wake.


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


func update(delta: float, scene_tree: SceneTree) -> void:
	if not _water_material or scene_tree == null:
		return
	var ships := scene_tree.get_nodes_in_group("world_ships")
	var count := mini(ships.size(), 8)
	var data := PackedVector4Array()
	data.resize(8)
	var speeds: Array[float] = []
	speeds.resize(8)
	for i in 8:
		data[i] = Vector4(0.0, 0.0, 1.0, 0.0)
		speeds[i] = 0.0
	var inv_delta := 1.0 / maxf(delta, 0.001)
	for i in count:
		var ship := ships[i] as Node3D
		if not is_instance_valid(ship):
			count -= 1
			continue
		var ry: float = ship.rotation.y
		data[i] = Vector4(ship.position.x, ship.position.z, cos(ry), -sin(ry))
		var sid := ship.get_instance_id()
		var cur_pos := Vector2(ship.position.x, ship.position.z)
		if _prev_ship_positions.has(sid):
			speeds[i] = cur_pos.distance_to(_prev_ship_positions[sid]) * inv_delta
		_prev_ship_positions[sid] = cur_pos
	_water_material.set_shader_parameter("ship_count", count)
	_water_material.set_shader_parameter("ship_data", data)
	_water_material.set_shader_parameter("ship_speeds", speeds)
