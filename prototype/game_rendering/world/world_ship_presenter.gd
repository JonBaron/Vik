class_name WorldShipPresenter
extends RefCounted
## Spawns world ships, syncs movement tweens and sail/oar state, and draws ships up on land while they are
## in port at their destination or docked at home (ShipBeaching).


const Resources = preload("res://game_engine/economy/resources.gd")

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
	_sync_family_crew(unit, ship)
	ShipAppearance.apply_hull_age(ship, unit.age_years(GameState.tick_count))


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
	_last_age_tick = -1
	if world_root:
		movement.clear_all_tweens_under_world(world_root)
		for child in world_root.get_children():
			if child.is_in_group("world_ships") or child.is_in_group("world_wrecks"):
				child.queue_free()


func spawn_initial_ai_ships() -> void:
	var count: int = GameSession.players.size()
	if count == 0:
		return
	var num_with_ships: int = maxi(1, count / 2)
	var indices: Array[int] = []
	for i in count:
		indices.append(i)
	indices.shuffle()
	for i in range(mini(num_with_ships, indices.size())):
		var home_idx: int = indices[i]
		var rom: int = BuildingConstants.MIN_SHIP_ROM
		GameState.request_ship_spawn.emit(home_idx, rom, {})


func on_request_ship_spawn(home_idx: int, rom: int, color_overrides: Dictionary) -> void:
	if not world_grid:
		print("  -> No ship spawned (no world grid).")
		return
	if not GameState.can_crew_ship(home_idx, rom):
		return
	var occupied: Array = GameState.get_occupied_tile_positions()
	var water_tiles := world_grid.get_water_tiles_near_settlement(home_idx, 1.0, 4.0, occupied)
	if water_tiles.is_empty():
		print("  -> No ship spawned (no water tiles near AI settlement %d)." % home_idx)
		return
	var tile_pos: Vector2i = water_tiles[randi() % water_tiles.size()]
	var look := _new_look(home_idx, color_overrides)
	var custom_name: String = str(color_overrides.get("ship_name", "")).strip_edges()
	var ship_name: String
	if not custom_name.is_empty():
		ship_name = custom_name
		ShipNameGenerator.use_name(custom_name)
	else:
		ship_name = ShipNameGenerator.get_unique_name()
	var ship := _build_ship_node(rom, look, ship_name, tile_pos)
	var capacity: int = maxi(1, rom * 10)
	var trade: Dictionary = GameState.pick_ai_ship_trade_target(home_idx, capacity)
	var cargo_rid: String = trade.get("cargo_rid", "")
	var target_idx: int = int(trade.get("target_idx", home_idx))
	var unit := GameState.register_ship(ship.name, rom, tile_pos, ship.rotation.y, home_idx, target_idx, look)
	if unit == null:
		ship.queue_free()
		return
	_bind_node(unit, ship)
	var chieftain: String = GameState.get_ai_player_name(home_idx)
	var target_name: String = GameState.get_ai_player_name(target_idx)
	var cargo_str: String = ""
	if not cargo_rid.is_empty():
		var rt = Resources.get_by_id(cargo_rid)
		cargo_str = " med %s" % [rt.name if rt else cargo_rid]
	ObserverLog.log("  -> Skip '%s' (seil, %s) spawnet ved (%d,%d) · høvding '%s' → mål '%s'%s" % [ship.name,
		ShipWoodTextureGenerator.type_name(look.wood_type).to_lower(), tile_pos.x, tile_pos.y, chieftain, target_name, cargo_str])


func on_request_outside_ship_spawn(target_idx: int, rom: int) -> void:
	if not world_grid:
		return
	var occupied: Array = GameState.get_occupied_tile_positions()
	var spawn_tile: Vector2i = world_grid.get_random_edge_deep_sea_tile(occupied)
	if spawn_tile.x < 0:
		ObserverLog.log("  [Fremmed] Ingen ledig kant-flise — fremmed skip avlyst")
		return
	var look := _new_look(-1, {})
	var ship := _build_ship_node(rom, look, ShipNameGenerator.get_unique_name(), spawn_tile)
	_bind_node(GameState.register_outside_ship(ship.name, rom, spawn_tile, ship.rotation.y, target_idx, look), ship)
	var pl = GameSession.players[target_idx] if target_idx < GameSession.players.size() else null
	var target_name: String = pl.display_name if pl else "?"
	ObserverLog.log("  -> Fremmed skip '%s' spawnet ved kanten (%d,%d) → mål '%s'" % [ship.name, spawn_tile.x, spawn_tile.y, target_name])


## Rebuild the scene nodes of a loaded fleet: same look, place and heading; ships in port or at home are
## drawn up on land again.
func restore_ships() -> void:
	for unit in GameState.ships:
		if get_node_for_unit(unit):
			continue
		ShipNameGenerator.use_name(unit.name)
		var tile: Vector2i = unit.tile_pos
		var ship := _build_ship_node(unit.rom, unit.look, unit.name, tile, unit.heading_y)
		_bind_node(unit, ship)
	update_ships_arrival_visibility()


## Look for a new ship: wood near the owner's preferred finish; colors from the naust overrides or else
## the owner's color (home_idx -1 = outside visitor, random colors), with random stripes on the top strake.
func _new_look(home_idx: int, overrides: Dictionary) -> ShipLook:
	var owner: Player = GameState.get_player(GameState.get_player_id_at_index(home_idx))
	var look := ShipLook.create_random(owner.preferred_wood_type if owner else -1)
	look.stem_ornament_seed = _stem_ornament_seed()
	var n: int = ShipMaterials.TOP_STRAKE_COLORS.size()
	if overrides.has("top_strake") or overrides.has("stem_ornament") or overrides.has("flag"):
		look.top_strake_color = int(overrides.get("top_strake", -1))
		look.stem_ornament_color = int(overrides.get("stem_ornament", -1))
		look.flag_color = int(overrides.get("flag", overrides.get("stem_ornament", randi() % n)))
		look.sail_color_1 = int(overrides.get("sail_1", -1))
		look.sail_color_2 = int(overrides.get("sail_2", -1))
		if look.top_strake_color >= 0:
			look.top_strake_stripes = ShipLook.random_stripes(look.top_strake_color)
		return look
	var session_pl: Player = GameSession.players[home_idx] if home_idx >= 0 and home_idx < GameSession.players.size() else null
	var color: int = session_pl.color_index % n if session_pl else randi() % n
	look.top_strake_color = color
	look.stem_ornament_color = color
	look.flag_color = color if session_pl else randi() % n
	look.top_strake_stripes = ShipLook.random_stripes(color)
	return look


## Ship node in the world from its look, on the water at tile_pos.
func _build_ship_node(rom: int, look: ShipLook, ship_name: String, tile_pos: Vector2i, heading_y: float = 0.0) -> Node3D:
	var n: int = ShipMaterials.TOP_STRAKE_COLORS.size()
	var flag_color: Color = ShipMaterials.TOP_STRAKE_COLORS[maxi(0, look.flag_color) % n]
	var ship := ShipGenerator.create_ship_from_rom(rom, false, true, false, 7, flag_color, false,
		look.stem_ornament_seed, look.wood_seed, look.wood_type)
	ship.name = ship_name
	ship.set_meta("rib_count", rom * 2)
	ship.set_meta("color_overrides", ShipAppearance.look_overrides(look))
	ship.set_script(preload("res://game_rendering/ship/ship_motion.gd") as GDScript)
	position_ship_at_tile(ship, tile_pos)
	ship.rotation.y = heading_y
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
	ship.set_meta("propulsion_sail", true)
	var box_size := Vector3(dims.length, dims.beam * 1.5, dims.beam * 1.5)
	WorldClickableUtils.add_clickable_area(ship, box_size)
	var ship_hint := WorldClickableUtils.create_clickable_hint_label()
	ship_hint.position = Vector3(0, dims.beam * 1.2, 0)
	ship_hint.visible = false
	ship.add_child(ship_hint)
	return ship


func on_unit_moved(unit: ShipUnit, old_tile_pos: Vector2i, new_tile_pos: Vector2i) -> void:
	var node := get_node_for_unit(unit)
	if not node:
		return
	_sync_family_crew(unit, node)
	var from_pos = tile_to_world_position(old_tile_pos)
	var to_pos = tile_to_world_position(new_tile_pos)
	node.remove_meta(BEACH_FAILED_META)
	node.remove_meta(BEACH_PENDING_META)
	movement.animate_ship_movement(node as Node3D, from_pos, to_pos)


## AI-only games: every ship gets its own random bow/stern ornament. -1 = standard shape by ship size.
func _stem_ornament_seed() -> int:
	return -1 if GameSession.has_human_player() else randi() & 0x7fffffff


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
	return world_grid.get_water_tiles_in_radius(langhus_tile, 1.0, 5.0, [])


func update_ships_arrival_visibility() -> void:
	for unit in GameState.ships:
		var node := get_node_for_unit(unit)
		if node:
			_sync_family_crew(unit, node)
		if not node or ShipBeaching.is_beached(node):
			continue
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
		_sync_family_crew(unit, ship)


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


## Replace generated placeholders with actual household members; outside visitors retain anonymous crew.
func _sync_family_crew(unit: ShipUnit, ship: Node3D) -> void:
	if unit.is_outside or unit.home_player_index < 0:
		return
	var owner := GameState.get_player(GameState.get_player_id_at_index(unit.home_player_index))
	ShipCrewPlacer.apply_family_roster(ship, owner, unit.crew_ids, GameState.tick_count)
