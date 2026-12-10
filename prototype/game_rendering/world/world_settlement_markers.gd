class_name WorldSettlementMarkers
extends RefCounted
## Longhouses, naust, and smoke at settlement tiles. Buildings are procedural (LogBuildingGenerator),
## seeded by world seed + settlement index so every settlement looks a little different.

const NAUST_OFFSET: float = 22.0   # metres from the longhouse centre, towards the lowest ground
const NAUST_MIN_GROUND: float = 0.8  # pulled back towards the house until the ground is this dry

var smoke_scene: PackedScene = preload("res://game_rendering/smoke/Smoke_Scene.tscn")

var langhus_marker: Node3D = null
var naust_marker: Node3D = null


func rebuild(world_root: Node3D, world_grid: WorldGrid, terrain_renderer: TerrainRenderer) -> void:
	langhus_marker = null
	naust_marker = null
	# Detach before freeing so the new nodes get the same names (queue_free is deferred).
	for child in world_root.get_children():
		var n := String(child.name)
		if n in ["LanghusMarker", "NaustMarker", "LanghusSmoke"] or n.begins_with("LanghusMarkerAI_") \
				or n.begins_with("LanghusSmokeAI_"):
			world_root.remove_child(child)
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
		var seed_base: int = world_grid.world_seed + i * 101
		var node := _build_on_ground(LogBuildingGenerator.params_for("langhus", {"seed": seed_base}),
			Vector3(center_x, 0.0, center_z), 0.0, terrain_renderer)
		var is_human: bool = (i == human_index)
		node.name = "LanghusMarker" if is_human else "LanghusMarkerAI_%d" % i
		node.set_meta("player_index", i)
		world_root.add_child(node)
		var fp: Vector2 = node.get_meta("footprint")
		var ridge: float = node.get_meta("ridge_height")
		WorldClickableUtils.add_clickable_area(node, Vector3(fp.x, ridge * 2.0, fp.y))
		if is_human:
			langhus_marker = node
			var hint = WorldClickableUtils.create_clickable_hint_label()
			hint.position = Vector3(0, ridge + 4.0, 0)
			node.add_child(hint)
			naust_marker = _create_naust_marker(Vector3(center_x, 0.0, center_z), seed_base + 7, terrain_renderer)
			world_root.add_child(naust_marker)
		var smoke = smoke_scene.instantiate() as Node3D
		smoke.name = "LanghusSmoke" if is_human else "LanghusSmokeAI_%d" % i
		smoke.position = node.to_global(node.get_meta("smoke_position"))
		world_root.add_child(smoke)


## Naust (boat house) next to the longhouse, its gable door facing the lowest ground (towards the sea).
func _create_naust_marker(house_center: Vector3, building_seed: int, terrain_renderer: TerrainRenderer) -> Node3D:
	var best_dir := Vector3.RIGHT
	var best_h := INF
	for k in range(8):
		var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 8.0)
		var at := house_center + dir * NAUST_OFFSET * 1.6
		var h := terrain_renderer.get_terrain_surface_height_at(at.x, at.z)
		if h < best_h:
			best_h = h
			best_dir = dir
	# Local +X (the door gable) points along best_dir
	var yaw := atan2(-best_dir.z, best_dir.x)
	var dist := NAUST_OFFSET
	while dist > 14.0:
		var at := house_center + best_dir * dist
		if terrain_renderer.get_terrain_surface_height_at(at.x, at.z) > NAUST_MIN_GROUND:
			break
		dist -= 2.0
	var node := _build_on_ground(LogBuildingGenerator.params_for("naust", {"seed": building_seed}),
		house_center + best_dir * dist, yaw, terrain_renderer)
	node.name = "NaustMarker"
	var fp: Vector2 = node.get_meta("footprint")
	WorldClickableUtils.add_clickable_area(node, Vector3(fp.x, float(node.get_meta("ridge_height")) * 2.0, fp.y))
	return node


## Builds a log building at `at` (XZ) with the given yaw. The floor is set at the highest ground
## under its walls (BuildingSite) and the foundation reaches down to the terrain everywhere else.
static func _build_on_ground(params: Dictionary, at: Vector3, yaw: float, terrain_renderer: TerrainRenderer) -> Node3D:
	var basis := Basis(Vector3.UP, yaw)
	var world_ground := func(x: float, z: float) -> float:
		var w: Vector3 = at + basis * Vector3(x, 0.0, z)
		return terrain_renderer.get_terrain_surface_height_at(w.x, w.z)
	var q: Dictionary = LogBuildingGenerator.validate(params).params
	var site := BuildingSite.evaluate(world_ground, q.length, q.width)
	var node := LogBuildingGenerator.build(q, BuildingSite.relative(world_ground, site.origin_y))
	node.set_meta("site", site)
	node.transform = Transform3D(basis, Vector3(at.x, site.origin_y, at.z))
	return node
