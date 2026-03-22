class_name WorldSettlementMarkers
extends RefCounted
## Longhouses, naust, and smoke at settlement tiles.


var longhouse_scene: PackedScene = preload("res://game_rendering/world/assets/buildings/longhouse/scene.gltf") as PackedScene
var smoke_scene: PackedScene = preload("res://game_rendering/smoke/Smoke_Scene.tscn")

var langhus_marker: Node3D = null
var naust_marker: Node3D = null


func rebuild(world_root: Node3D, world_grid: WorldGrid, terrain_renderer: TerrainRenderer) -> void:
	langhus_marker = null
	naust_marker = null
	var old = world_root.get_node_or_null("LanghusMarker")
	if old:
		old.queue_free()
	var old_naust = world_root.get_node_or_null("NaustMarker")
	if old_naust:
		old_naust.queue_free()
	var old_smoke = world_root.get_node_or_null("LanghusSmoke")
	if old_smoke:
		old_smoke.queue_free()
	for child in world_root.get_children():
		if child is Node3D and (child.name.begins_with("LanghusMarkerAI_") or child.name.begins_with("LanghusSmokeAI_")):
			child.queue_free()

	if not world_grid:
		return

	var tile_size = world_grid.TILE_SIZE
	var human_index: int = 0
	for i in range(GameSession.players.size()):
		var p = GameSession.players[i]
		if p and p.is_human:
			human_index = i
			break

	for i in range(GameSession.players.size()):
		var tile: Vector2i = world_grid.get_settlement_tile(i)
		if tile.x < 0 or tile.y < 0:
			continue
		var center_x = (tile.x + 0.5) * tile_size
		var center_z = (tile.y + 0.5) * tile_size
		var height = terrain_renderer.get_terrain_surface_height_at(center_x, center_z)
		var node = longhouse_scene.instantiate() as Node3D
		var is_human: bool = (i == human_index)
		node.name = "LanghusMarker" if is_human else "LanghusMarkerAI_%d" % i
		node.set_meta("player_index", i)
		node.position = Vector3(center_x, height, center_z)
		node.scale = Vector3.ONE * (tile_size / 30.0)
		world_root.add_child(node)
		WorldClickableUtils.add_clickable_area(node, Vector3(25, 15, 20))
		if is_human:
			langhus_marker = node
			var hint = WorldClickableUtils.create_clickable_hint_label()
			hint.position = Vector3(0, 18, 0)
			node.add_child(hint)
			naust_marker = _create_naust_marker(center_x, height, center_z, tile_size)
			world_root.add_child(naust_marker)
		var smoke = smoke_scene.instantiate() as Node3D
		smoke.name = "LanghusSmoke" if is_human else "LanghusSmokeAI_%d" % i
		smoke.position = Vector3(center_x, height + 13.0, center_z)
		world_root.add_child(smoke)


func _create_naust_marker(center_x: float, height: float, center_z: float, tile_size: float) -> Node3D:
	var node = Node3D.new()
	node.name = "NaustMarker"
	node.position = Vector3(center_x + 18.0, height + 2.0, center_z)
	node.scale = Vector3.ONE * (tile_size / 30.0)
	var mesh_inst = MeshInstance3D.new()
	mesh_inst.name = "NaustBox"
	var box = BoxMesh.new()
	box.size = Vector3(8, 6, 10)
	mesh_inst.mesh = box
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.05, 0.05)
	mesh_inst.material_override = mat
	node.add_child(mesh_inst)
	WorldClickableUtils.add_clickable_area(node, Vector3(8, 6, 10))
	return node
