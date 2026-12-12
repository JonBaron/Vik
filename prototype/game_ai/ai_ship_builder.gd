extends RefCounted
class_name AiShipBuilder
## AI ship building: local fleet progression; no global size competition.

const BuildingConstants = preload("res://game_engine/buildings/building_constants.gd")


static func build_for_all_ai_players() -> void:
	if not VoyageRules.can_set_out(GameState.season):
		return
	for idx in range(GameSession.players.size()):
		var sp: Player = GameSession.players[idx]
		if sp and sp.is_human:
			continue
		try_build(idx)


## First ship is small; later ships depend on local fleet, economy and elapsed years.
## Builds the ship with GameState.spawn_ship and deducts resources if affordable and it was launched.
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
		ObserverLog.log_player(player_id, "  [VenterPåRessurser] '%s' – ikke råd til skip ennå (mangler: %s)" % [player_name, ", ".join(missing)])
		return
	var crew_households := FamilyCrew.crew_households(p, GameState.tick_count)
	var rom := BuildingConstants.choose_ai_ship_rom(max_affordable, elapsed_years, owned_roms, crew_households)
	if rom == 0:
		ObserverLog.log_player(player_id, "  [VenterPåMannskap] '%s' – %d kan ro, for lite til et skip til" % [player_name, crew_households])
		return
	if not GameState.can_crew_ship(player_idx, rom):
		return
	var cost := BuildingConstants.get_ship_cost(rom, true)
	var parts: Array[String] = []
	for rid in cost:
		parts.append("%d %s" % [cost[rid], rid])
	ObserverLog.log_player(player_id, "  [Bygg] '%s' bygger %s (rom %d) – %s" % [
		player_name, BuildingConstants.get_ship_type_name(rom), rom,
		", ".join(parts)])
	if not GameState.perform_action(player_id, "build_ship", {"rom": rom, "with_sail": true}):
		return
