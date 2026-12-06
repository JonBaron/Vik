extends RefCounted
class_name AiShipBuilder
## AI ship building: each AI player may build a ship if it can afford one larger than the current global max.

const BuildingConstants = preload("res://game_engine/buildings/building_constants.gd")


static func build_for_all_ai_players() -> void:
	for idx in range(GameSession.players.size()):
		var sp: Player = GameSession.players[idx]
		if sp and sp.is_human:
			continue
		try_build(idx)


## Next ship (by any AI) must be LARGER than current global max across all AI fleets.
## Deducts resources and emits GameState.request_ship_spawn(player_idx, rom) if affordable.
static func try_build(player_idx: int) -> void:
	if player_idx < 0 or player_idx >= GameSession.players.size():
		return
	var session_p: Player = GameSession.players[player_idx]
	var player_id: String = session_p.id
	var p: Player = GameState.get_player(player_id)
	var res: Dictionary = p.resources if p else {}
	var max_affordable: int = BuildingConstants.max_affordable_rom(res, true)
	var min_rom: int = GameState.get_global_max_ai_ship_rom()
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
	if max_affordable <= min_rom:
		ObserverLog.log("  [Skip] '%s' venter på ressurser for større skip (neste må være rom %d+, kan bygge opp til %d)" % [player_name, min_rom + 1, max_affordable])
		return
	var rom: int = max_affordable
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
