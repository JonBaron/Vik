extends RefCounted
class_name AiShipBuilder
## AI ship building: local fleet progression; no global size competition.

const BuildingConstants = preload("res://game_engine/buildings/building_constants.gd")


static func build_for_all_ai_players() -> void:
	for idx in range(GameSession.players.size()):
		var sp: Player = GameSession.players[idx]
		if sp and sp.is_human:
			continue
		try_build(idx)


## First ship is small; later ships depend on local fleet, economy and elapsed years.
## Deducts resources and emits GameState.request_ship_spawn(player_idx, rom) if affordable.
static func try_build(player_idx: int) -> void:
	if player_idx < 0 or player_idx >= GameSession.players.size():
		return
	var session_p: Player = GameSession.players[player_idx]
	var player_id: String = session_p.id
	var p: Player = GameState.get_player(player_id)
	var res: Dictionary = p.resources if p else {}
	var max_affordable: int = BuildingConstants.max_affordable_rom(res, true)
	if p == null:
		return
	var owned_roms: Array = []
	for unit in GameState.get_player_ships(player_idx):
		owned_roms.append(unit.rom)
	var elapsed_years := int(GameState.tick_count / TurnClock.TICKS_PER_YEAR)
	var player_name: String = GameState.get_ai_player_name(player_idx)
	if max_affordable == 0:
		var min_cost: Dictionary = BuildingConstants.get_ship_cost(2, true)
		var missing: Array[String] = []
		for rid in min_cost:
			var have: int = res.get(rid, 0)
			var need: int = min_cost[rid]
			if have < need:
				missing.append("%s: %d/%d" % [rid, have, need])
		ObserverLog.log("  [VenterPåRessurser] '%s' – ikke råd til skip ennå (mangler: %s)" % [player_name, ", ".join(missing)])
		return
	var rom := BuildingConstants.choose_ai_ship_rom(max_affordable, elapsed_years, owned_roms, p.langhus_population)
	if rom == 0:
		return
	# The current spawn path is synchronous and renderer-owned. Avoid paying when no water tile exists.
	if GameState.world_grid == null or GameState.world_grid.get_water_tiles_near_settlement(player_idx, 1.0, 4.0, GameState.get_occupied_tile_positions()).is_empty():
		return
	if not GameState.can_crew_ship(player_idx, rom):
		return
	var cost := BuildingConstants.get_ship_cost(rom, true)
	for rid in cost:
		GameState.remove_player_resource(player_id, rid, cost[rid])
	var parts: Array[String] = []
	for rid in cost:
		parts.append("%d %s" % [cost[rid], rid])
	ObserverLog.log("  [Bygg] '%s' bygger %s (rom %d) – %s" % [
		player_name, BuildingConstants.get_ship_type_name(rom), rom,
		", ".join(parts)])
	GameState.request_ship_spawn.emit(player_idx, rom, {})
