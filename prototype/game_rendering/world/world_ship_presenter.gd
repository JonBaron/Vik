class_name WorldShipPresenter
extends RefCounted
## Builds nodes for ships the engine spawned (GameState.ship_spawned), syncs movement tweens and sail/oar
## state, and draws ships up on land while they are in port at their destination or docked at home (ShipBeaching).

var world_root: Node3D
var world_grid: WorldGrid
var terrain_renderer: TerrainRenderer
var movement: ShipWorldMovement
var wake: WorldWaterWakeSync
## Crews of ships lying on land at home stand by their longhouse (set by World).
var village_people: WorldVillagePeople
## ShipUnit.id -> Node3D
var _ship_nodes: Dictionary = {}
var _last_age_tick: int = -1
## ShipUnit.id -> ShipBuild for ships still being built; they get a node in the world once complete.
var _builds: Dictionary = {}
## ShipUnit.id -> Array of steps (one crew figure each) still to show on a ship in the world.
var _roster_jobs: Dictionary = {}

## Work per frame on ship builds and crew changes; a single step may take longer (one figure ~10 ms).
const PENDING_BUDGET_USEC := 4000
const ROSTER_PLANNED_META := "roster_planned"

const SHIP_UNIT_ID_META := "ship_unit_id"
const BEACH_PENDING_META := "beach_pending"
## No beach spot found here; the ship waits on the water until it moves on.
const BEACH_FAILED_META := "beach_failed"


## Logic unit for a ship node, or null.
static func get_unit_for_node(ship: Node) -> ShipUnit:
	if not ship or not ship.has_meta(SHIP_UNIT_ID_META):
		return null
	return GameState.get_ship(ship.get_meta(SHIP_UNIT_ID_META))


func get_node_for_unit(unit: ShipUnit) -> Node3D:
	var node = _ship_nodes.get(unit.id)
	return node if is_instance_valid(node) else null


func _bind_node(unit: ShipUnit, ship: Node3D) -> void:
	ship.set_meta(SHIP_UNIT_ID_META, unit.id)
	_ship_nodes[unit.id] = ship
	_sync_aboard(unit, ship)
	ShipAppearance.apply_hull_age(ship, unit.age_years(GameState.tick_count))


func is_building(unit: ShipUnit) -> bool:
	return _builds.has(unit.id)


## Advances ship builds and crew changes within the budget (at least one step). True while work is left.
func process_pending(budget_usec: int = PENDING_BUDGET_USEC) -> bool:
	var start := Time.get_ticks_usec()
	while _step_pending(false) and Time.get_ticks_usec() - start < budget_usec:
		pass
	return not _builds.is_empty() or not _roster_jobs.is_empty()


## Finishes all pending builds and crew changes now (loading, tests).
func flush() -> void:
	while _step_pending(true):
		pass


## One step of the first job that can go on without waiting; false when nothing could be done.
func _step_pending(wait: bool) -> bool:
	for id in _builds.keys():
		var build: ShipBuild = _builds[id]
		if not wait and not build.is_ready():
			continue
		if build.step():
			_complete_build(id, build)
		return true
	for id in _roster_jobs.keys():
		var steps: Array = _roster_jobs[id]
		var step: Callable = steps.pop_front()
		if steps.is_empty():
			_roster_jobs.erase(id)
		step.call()
		return true
	return false


## A built ship first gets its real crew (still off-screen), then enters the world where its unit is now.
func _complete_build(id: int, build: ShipBuild) -> void:
	var unit := GameState.get_ship(id)
	if unit == null:
		_builds.erase(id)
		build.cancel()
		return
	if not build.ship.has_meta(ROSTER_PLANNED_META):
		build.ship.set_meta(ROSTER_PLANNED_META, true)
		var roster := _roster_steps(unit, build.ship)
		if not roster.is_empty():
			build.add_steps(roster)
			return
	_builds.erase(id)
	build.ship.remove_meta(ROSTER_PLANNED_META)
	_place_ship(unit, build.ship)
	_sync_arrival(unit, build.ship)


func _init() -> void:
	movement = ShipWorldMovement.new()
	movement.launching.connect(_on_ship_launching)
	wake = WorldWaterWakeSync.new()


func setup(p_world_root: Node3D, p_grid: WorldGrid, p_terrain: TerrainRenderer) -> void:
	world_root = p_world_root
	world_grid = p_grid
	terrain_renderer = p_terrain
	movement.setup(p_world_root)


func capture_water_material() -> void:
	wake.setup_from_terrain(terrain_renderer)


func process_wake(delta: float) -> void:
	if world_root:
		wake.update(delta, world_root.get_tree())
		var current_tick := GameState.tick_count
		if current_tick != _last_age_tick:
			_last_age_tick = current_tick
			for unit in GameState.ships:
				var node := get_node_for_unit(unit)
				if node:
					ShipAppearance.apply_hull_age(node, unit.age_years(GameState.tick_count))


func clear_ships() -> void:
	GameState.clear_ships()
	_ship_nodes.clear()
	for build: ShipBuild in _builds.values():
		build.cancel()
	_builds.clear()
	_roster_jobs.clear()
	_last_age_tick = -1
	if world_root:
		movement.clear_all_tweens_under_world(world_root)
		for child in world_root.get_children():
			if child.is_in_group("world_ships") or child.is_in_group("world_wrecks"):
				child.queue_free()


## The ship is built over the next frames (ShipBuild) and appears where its unit is by then.
func on_ship_spawned(unit: ShipUnit) -> void:
	if world_root and not get_node_for_unit(unit) and not _builds.has(unit.id):
		var build := _new_build(unit)
		build.start_async()
		_builds[unit.id] = build


## Rebuild the scene nodes of a loaded fleet: same look, place and heading; ships in port or at home are
## drawn up on land again.
func restore_ships() -> void:
	for unit in GameState.ships:
		if get_node_for_unit(unit) or _builds.has(unit.id):
			continue
		ShipNameGenerator.use_name(unit.name)
		_builds[unit.id] = _new_build(unit)
	flush()
	update_ships_arrival_visibility()


func _new_build(unit: ShipUnit) -> ShipBuild:
	var look := unit.look
	var n: int = ShipMaterials.TOP_STRAKE_COLORS.size()
	var flag_color: Color = ShipMaterials.TOP_STRAKE_COLORS[maxi(0, look.flag_color) % n]
	return ShipGenerator.build_from_rom(unit.rom, flag_color, look.stem_ornament_seed, look.wood_seed, look.wood_type,
		unit.has_rig)


## Ship node from a finished build, in the world on the water at the unit's tile and heading.
func _place_ship(unit: ShipUnit, ship: Node3D) -> void:
	var rom := unit.rom
	ship.name = unit.name
	ship.set_meta("rib_count", rom * 2)
	ship.set_meta("color_overrides", ShipAppearance.look_overrides(unit.look))
	ship.set_script(preload("res://game_rendering/ship/ship_motion.gd") as GDScript)
	position_ship_at_tile(ship, unit.tile_pos)
	ship.rotation.y = unit.heading_y
	world_root.add_child(ship)
	ship.add_to_group("world_ships")
	WaterRenderer.tag_ship_for_reflection(ship)
	var dims := ShipGenerator.get_ship_dimensions_from_rom(rom)
	ship.set_meta("rom", rom)
	ship.set_meta("length", dims.length)
	ship.set_meta("beam", dims.beam)
	ship.set_meta("lasterom", dims.lasterom)
	ship.set_meta("oar_pairs", dims.oar_pairs)
	ship.set_meta("total_crew", dims.total_crew)
	ship.set_meta("ship_type", ShipGenerator.get_ship_type_name(dims.length))
	ship.set_meta("propulsion_sail", unit.has_rig)
	var box_size := Vector3(dims.length, dims.beam * 1.5, dims.beam * 1.5)
	WorldClickableUtils.add_clickable_area(ship, box_size)
	_bind_node(unit, ship)


func on_unit_moved(unit: ShipUnit, old_tile_pos: Vector2i, new_tile_pos: Vector2i) -> void:
	var node := get_node_for_unit(unit)
	if not node:
		return
	_sync_aboard(unit, node)
	var from_pos = tile_to_world_position(old_tile_pos)
	var to_pos = tile_to_world_position(new_tile_pos)
	var via: Array[Vector3] = []
	var route := unit.last_route
	if route.size() > 2 and route[0] == old_tile_pos and route[-1] == new_tile_pos:
		for i in range(1, route.size() - 1):
			via.append(tile_to_world_position(route[i]))
	node.remove_meta(BEACH_FAILED_META)
	node.remove_meta(BEACH_PENDING_META)
	movement.animate_ship_movement(node as Node3D, from_pos, to_pos, via)


func tile_to_world_position(tile_pos: Vector2i) -> Vector3:
	var tile_size = world_grid.TILE_SIZE
	var center_x = (tile_pos.x + 0.5) * tile_size
	var center_z = (tile_pos.y + 0.5) * tile_size
	var y := 0.0
	if terrain_renderer:
		y = terrain_renderer.get_water_height_at(center_x, center_z)
	return Vector3(center_x, y, center_z)


func position_ship_at_tile(ship_node: Node3D, tile_pos: Vector2i) -> void:
	ship_node.position = tile_to_world_position(tile_pos)


func get_goal_water_tiles() -> Array:
	if not world_grid or not world_grid.has_method("get_human_settlement_tile") or not world_grid.has_method("get_water_tiles_in_radius"):
		return []
	var langhus_tile: Vector2i = world_grid.get_human_settlement_tile()
	return world_grid.get_water_tiles_in_radius(langhus_tile, 1.0, float(ExplorationKnowledge.HOME_RADIUS), [])


func update_ships_arrival_visibility() -> void:
	for unit in GameState.ships:
		var node := get_node_for_unit(unit)
		if node:
			_sync_arrival(unit, node)


## Refresh deck cargo without requiring a tile move (e.g. fishing in place, #136).
func sync_all_cargo() -> void:
	for unit in GameState.ships:
		var node := get_node_for_unit(unit)
		if node:
			ShipCargoPlacer.show_cargo(node, unit.cargo_holds())


func _sync_arrival(unit: ShipUnit, node: Node3D) -> void:
	_sync_aboard(unit, node)
	if ShipBeaching.is_beached(node):
		return
	if _wants_beach(unit):
		_request_beach(node, unit)
	else:
		_set_ship_oars_sail_visible(node, false)


func on_ship_docked(unit: ShipUnit) -> void:
	var node := get_node_for_unit(unit)
	if node:
		node.remove_meta(BEACH_FAILED_META)
		_request_beach(node, unit)


## In port at the destination (event pending, or resolved and still loading) or docked at home.
static func _wants_beach(unit: ShipUnit) -> bool:
	return unit.docked or unit.has_pending_event() or (unit.has_event() and unit.returning and unit.port_turns > 0)


## Draw the ship up on land once its current sailing tween has finished.
func _request_beach(node: Node3D, unit: ShipUnit) -> void:
	if ShipBeaching.is_beached(node) or node.has_meta(BEACH_PENDING_META):
		return
	if node.has_meta(BEACH_FAILED_META):
		_set_ship_oars_sail_visible(node, true)
		return
	node.set_meta(BEACH_PENDING_META, true)
	movement.run_after_current(node, _beach.bind(node, unit.id))


func _beach(node: Node3D, unit_id: int) -> void:
	if not is_instance_valid(node) or not node.has_meta(BEACH_PENDING_META):
		return
	node.remove_meta(BEACH_PENDING_META)
	var unit := GameState.get_ship(unit_id)
	if not unit or not _wants_beach(unit) or ShipBeaching.is_beached(node):
		return
	var settlement_idx: int = unit.home_player_index if unit.docked else world_grid.get_settlement_player_at_tile(unit.tile_pos, 5.0)
	var settlement_tile: Vector2i = world_grid.get_settlement_tile(settlement_idx) if settlement_idx >= 0 else Vector2i(-1, -1)
	var toward: Vector3 = tile_to_world_position(settlement_tile) if settlement_tile.x >= 0 else node.position
	var pose := ShipBeaching.find_spot(terrain_renderer, node, node.position, toward, ShipBeaching.taken_spots(world_root, node))
	if pose.is_empty():
		node.set_meta(BEACH_FAILED_META, true)
		_set_ship_oars_sail_visible(node, true)
		return
	var zone := ShipBeaching.clear_zone(node, pose)
	terrain_renderer.clear_foliage_zone(zone.a, zone.b, zone.r)
	movement.animate_beach(node, pose, _on_beached.bind(node, unit_id))


func _on_beached(node: Node3D, unit_id: int) -> void:
	var unit := GameState.get_ship(unit_id)
	if village_people and is_instance_valid(node) and unit and unit.is_outside and unit.docked and ShipBeaching.is_beached(node):
		village_people.bring_crew_home(node, unit.home_player_index)


func _on_ship_launching(ship: Node3D) -> void:
	if village_people:
		village_people.send_crew_aboard(ship)
	var unit := get_unit_for_node(ship)
	if unit:
		_sync_aboard(unit, ship)


func ship_event_choose_exit(ship: Node) -> void:
	var unit := get_unit_for_node(ship)
	if not unit:
		return
	var ship_node := ship as Node3D
	if not ship_node or not world_grid:
		return
	# Drawn up on the beach: it stays ashore until it sails, then pushes off toward home
	if ShipBeaching.is_beached(ship_node) or ship_node.has_meta(BEACH_PENDING_META):
		return
	var home_idx: int = unit.home_player_index
	var home_tile: Vector2i = world_grid.get_settlement_tile(home_idx) if home_idx >= 0 else Vector2i(-1, -1)
	var target_pos := tile_to_world_position(home_tile) if home_tile.x >= 0 else tile_to_world_position(unit.tile_pos)
	var from_pos := tile_to_world_position(unit.tile_pos)
	var direction := Vector3(target_pos.x - from_pos.x, 0.0, target_pos.z - from_pos.z)
	if direction.length_squared() < 0.01:
		_set_ship_oars_sail_visible(ship_node, false)
		return
	var target_rotation_y := atan2(-direction.z, direction.x)
	movement.animate_turn_to_heading(ship_node, target_rotation_y, movement.finished_callback_for_ship(ship_node))
	_set_ship_oars_sail_visible(ship_node, false)


func on_ship_removed(unit: ShipUnit) -> void:
	var node := get_node_for_unit(unit)
	_ship_nodes.erase(unit.id)
	_roster_jobs.erase(unit.id)
	if _builds.has(unit.id):
		(_builds[unit.id] as ShipBuild).cancel()
		_builds.erase(unit.id)
	if node:
		if village_people:
			village_people.forget_ship(node)
		movement.kill_tween_for_ship(node)
		if unit.has_meta("shipwreck_snapshot"):
			ShipwreckAnimation.play(node)
		else:
			node.queue_free()


func _set_ship_oars_sail_visible(ship: Node3D, at_goal: bool) -> void:
	if not ship or not is_instance_valid(ship):
		return
	if at_goal:
		ShipSailingController.set_idle(ship)
	else:
		ShipSailingController.update_sailing_state(ship, ship.rotation.y)


## Replace generated placeholders with actual household members (one figure per frame, see
## process_pending); outside visitors retain anonymous crew. Cargo shows as one barrel per hold in use.
func _sync_aboard(unit: ShipUnit, ship: Node3D) -> void:
	ShipCargoPlacer.show_cargo(ship, unit.cargo_holds())
	var roster := _roster_steps(unit, ship)
	if not roster.is_empty():
		_roster_jobs[unit.id] = roster


func _roster_steps(unit: ShipUnit, ship: Node3D) -> Array[Callable]:
	if unit.is_outside or unit.home_player_index < 0:
		return []
	var owner := GameState.get_player(GameState.get_player_id_at_index(unit.home_player_index))
	return ShipCrewPlacer.roster_steps(ship, owner, unit.crew_ids, GameState.tick_count)
