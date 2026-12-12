class_name WorldSettlementMarkers
extends RefCounted
## Farmsteads (gårdstun) at settlement tiles: one building per tile of the farm's 3x3 tiles, one for
## each workplace (SettlementWorkView.building_plan, SettlementGenerator.layout_tiles), around a yard
## with the longhouse in the middle and the naust toward the sea; seeded by world seed + settlement
## index. Every building has metadata "workplace" and "settlement_index". The longhouse (and the human
## player's naust) are the clickable markers; the other buildings are scenery in a "Farmstead_<i>" node.

const NAUST_OFFSET: float = 22.0   # metres from the longhouse centre, towards the lowest ground
const NAUST_MIN_GROUND: float = 0.8  # pulled back towards the house until the ground is this dry
const SCENERY_GROUP := "farmstead_buildings"

var langhus_marker: Node3D = null
var naust_marker: Node3D = null


func rebuild(world_root: Node3D, world_grid: WorldGrid, terrain_renderer: TerrainRenderer) -> void:
	langhus_marker = null
	naust_marker = null
	# Detach before freeing so the new nodes get the same names (queue_free is deferred).
	for child in world_root.get_children():
		var n := String(child.name)
		if n in ["LanghusMarker", "NaustMarker", "LanghusSmoke"] or n.begins_with("LanghusMarkerAI_") \
				or n.begins_with("LanghusSmokeAI_") or n.begins_with("Farmstead_"):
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

	# The mesh is still the coast from generation. The terrace is in the heightmap, and the yard is
	# laid out on that, so a building is not pushed into the yard by the old slope.
	var field := TerrainHeightField.new(world_grid)
	var ground := func(x: float, z: float) -> float:
		return field.height_at(x, z)
	var water: float = terrain_renderer.get_water_level()
	for i in range(GameSession.players.size()):
		var tile: Vector2i = world_grid.get_settlement_tile(i)
		if tile.x < 0 or tile.y < 0:
			continue
		var center := Vector3((tile.x + 0.5) * tile_size, 0.0, (tile.y + 0.5) * tile_size)
		var mid := Vector2(center.x, center.z)
		var seed_base: int = world_grid.world_seed + i * 101
		var is_human: bool = (i == human_index)
		var sea := world_grid.sea_ring_index(tile)
		if sea < 0:
			sea = SettlementWorkView.sea_tile(ground, mid, tile_size)
		var plan := SettlementWorkView.building_plan(sea)
		var entries := SettlementGenerator.layout_tiles(seed_base, plan, ground, water, mid, tile_size,
			SettlementWorkView.RING_TILES[sea])
		var farm := SettlementGenerator.build_nodes(entries, ground)
		farm.name = "Farmstead_%d" % i
		farm.set_meta("exploration_settlement_index", i)
		world_root.add_child(farm)
		var node: Node3D = null
		var naust: Node3D = null
		for b: Node3D in farm.get_children():
			b.set_meta("settlement_index", i)
			b.set_meta("workplace", plan[int(b.get_meta("layout_id"))].workplace)
			b.add_to_group(SCENERY_GROUP)
			var function: String = b.get_meta("function")
			if function == "langhus" and node == null:
				node = b
			elif function == "naust" and is_human and naust == null:
				naust = b
		if node:
			farm.remove_child(node)
		else:
			node = _build_on_ground(LogBuildingGenerator.params_for("langhus", {"seed": seed_base}), center, 0.0,
				terrain_renderer)
			node.set_meta("workplace", SettlementWorkView.LONGHOUSE_WORKPLACE)
			node.set_meta("settlement_index", i)
		node.name = "LanghusMarker" if is_human else "LanghusMarkerAI_%d" % i
		node.set_meta("player_index", i)
		node.set_meta("exploration_settlement_index", i)
		world_root.add_child(node)
		var fp: Vector2 = node.get_meta("footprint")
		var ridge: float = node.get_meta("ridge_height")
		WorldClickableUtils.add_clickable_area(node, Vector3(fp.x, ridge * 2.0, fp.y))
		if is_human:
			langhus_marker = node
			if naust:
				farm.remove_child(naust)
				naust.name = "NaustMarker"
				WorldClickableUtils.add_clickable_area(naust, Vector3(naust.get_meta("footprint").x,
					float(naust.get_meta("ridge_height")) * 2.0, naust.get_meta("footprint").y))
			else:
				# No room in its tile: place it beside the longhouse and drop scenery buildings in its way.
				naust = _create_naust_marker(node.position, seed_base + 7, terrain_renderer)
				naust.set_meta("settlement_index", i)
				naust.set_meta("workplace", "boatwright")
				naust.add_to_group(SCENERY_GROUP)
				for b: Node3D in farm.get_children():
					if _footprints_overlap(b, naust):
						farm.remove_child(b)
						b.queue_free()
			naust_marker = naust
			naust_marker.set_meta("exploration_settlement_index", i)
			world_root.add_child(naust_marker)
		var smoke := RoofSmoke.create(seed_base, ShipSailingController.downwind_direction())
		smoke.name = "LanghusSmoke" if is_human else "LanghusSmokeAI_%d" % i
		smoke.position = world_root.to_local(node.to_global(node.get_meta("smoke_position")))
		smoke.set_meta("exploration_settlement_index", i)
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
	WorkArea.attach_boatyard(node, building_seed)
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


static func _footprints_overlap(a: Node3D, b: Node3D) -> bool:
	var ra := SettlementGenerator._rect(Vector2(a.position.x, a.position.z), a.rotation.y, a.get_meta("footprint"))
	var rb := SettlementGenerator._rect(Vector2(b.position.x, b.position.z), b.rotation.y, b.get_meta("footprint"))
	return SettlementGenerator._overlap(ra, rb)
