extends RefCounted
class_name AiShipBuilder
## AI ship building: fishing rowboats first, then honor-gated sailships; scrap when that frees a build (#119).

const BuildingConstants = preload("res://game_engine/buildings/building_constants.gd")


static func build_for_all_ai_players() -> void:
	if not VoyageRules.can_set_out(GameState.season):
		return
	for idx in range(GameSession.players.size()):
		var sp: Player = GameSession.players[idx]
		if sp and sp.is_human:
			continue
		try_build(idx)


## Prefer a rowboat when food is short; otherwise grow one step with honor. May scrap a docked
## paid hull once if that unlocks an affordable fishing boat without losing the last fisher.
static func try_build(player_idx: int) -> void:
	if player_idx < 0 or player_idx >= GameSession.players.size():
		return
	var session_p: Player = GameSession.players[player_idx]
	var player_id: String = session_p.id
	var p: Player = GameState.get_player(player_id)
	if p == null or not p.settlement_founded:
		return
	var player_name: String = GameState.get_ai_player_name(player_idx)
	if not p.ship_project.is_empty():
		ObserverLog.log_player(player_id, "  [Bygg] '%s' – naustet er opptatt (rom %d)" % [
			player_name, int(p.ship_project.get("rom", 0))])
		return
	var prefer_rowboat := _food_short(p)
	_maybe_scrap_for_rowboat(player_idx, player_id, p, player_name, prefer_rowboat)
	if not prefer_rowboat:
		_maybe_scrap_excess_rowboat(player_idx, player_id, p, player_name)
	var res: Dictionary = p.resources
	var max_affordable: int = BuildingConstants.max_affordable_rom(res, true)
	var owned_roms: Array = []
	for unit in GameState.get_player_ships(player_idx):
		owned_roms.append(unit.rom)
	var honor := int(res.get(ResourceConstants.Id.HONOR, 0))
	var crew_households := FamilyCrew.crew_households(p, GameState.tick_count)
	# Plan against the honor/crew ceiling, not current stock — otherwise the AI keeps
	# spending on another affordable 2–3 rom boat instead of saving for the next size.
	var planned := BuildingConstants.choose_ai_ship_rom(BuildingConstants.MAX_SHIP_ROM, honor, owned_roms,
		crew_households, prefer_rowboat)
	if planned == 0:
		ObserverLog.log_player(player_id, "  [VenterPåMannskap] '%s' – %d kan ro, for lite til et skip til" % [player_name, crew_households])
		return
	if max_affordable < planned:
		var min_cost: Dictionary = BuildingConstants.get_ship_cost(planned, true)
		var missing: Array[String] = []
		for rid in min_cost:
			var have: int = res.get(rid, 0)
			var need: int = min_cost[rid]
			if have < need:
				missing.append("%s: %d/%d" % [rid, have, need])
		ObserverLog.log_player(player_id, "  [VenterPåRessurser] '%s' – sparer til rom %d (mangler: %s)" % [
			player_name, planned, ", ".join(missing)])
		return
	var rom := planned
	if honor < BuildingConstants.ship_honor_threshold(rom):
		ObserverLog.log_player(player_id, "  [VenterPåÆre] '%s' – ære %d, trenger %d for rom %d" % [
			player_name, honor, BuildingConstants.ship_honor_threshold(rom), rom])
		return
	if not GameState.can_crew_ship(player_idx, rom):
		return
	var cost := BuildingConstants.get_ship_cost(rom, true)
	var parts: Array[String] = []
	for rid in cost:
		parts.append("%d %s" % [cost[rid], rid])
	var why := "fiskebåt" if ShipUnit.is_rowboat_rom(rom) else "seilskip"
	if prefer_rowboat and ShipUnit.is_rowboat_rom(rom):
		why = "matknapphet → fiskebåt"
	ObserverLog.log_player(player_id, "  [Bygg] '%s' bygger %s (rom %d, %s) – %s" % [
		player_name, BuildingConstants.get_ship_type_name(rom), rom, why,
		", ".join(parts)])
	GameState.perform_action(player_id, "build_ship", {"rom": rom, "with_sail": true})


static func _food_short(p: Player) -> bool:
	var food := SettlementEconomy.food_in(p.resources)
	var need := maxi(p.langhus_population, 0) * SettlementEconomy.FOOD_PER_FAMILY_PER_YEAR
	return food < need


## Scrap the smallest docked paid sailship when food is short, materials block a rowboat, and fishing
## capacity is thin (fewer than two rowboats). Keeps larger hulls when possible.
static func _maybe_scrap_for_rowboat(player_idx: int, player_id: String, p: Player, player_name: String,
		prefer_rowboat: bool) -> void:
	if not prefer_rowboat:
		return
	var res: Dictionary = p.resources
	if BuildingConstants.max_affordable_rom(res, true) >= BuildingConstants.MIN_SHIP_ROM:
		return
	var rowboat_cost := BuildingConstants.get_ship_cost(BuildingConstants.MIN_SHIP_ROM, true)
	var fishers := 0
	var candidate: ShipUnit = null
	for unit in GameState.get_player_ships(player_idx):
		if unit.docked and not unit.is_gift and unit.rom >= 3:
			if candidate == null or unit.rom < candidate.rom:
				candidate = unit
		if ShipUnit.is_rowboat_rom(unit.rom):
			fishers += 1
	if candidate == null or fishers >= 2:
		return
	var refund := candidate.scrap_refund()
	var ok := true
	for rid in rowboat_cost:
		var have := int(res.get(rid, 0)) + int(refund.get(rid, 0))
		if have < int(rowboat_cost[rid]):
			ok = false
			break
	if not ok:
		return
	ObserverLog.log_player(player_id, "  [Opphugg] '%s' hugger '%s' (rom %d) for materialer til fiskebåt" % [
		player_name, candidate.name, candidate.rom])
	GameState.perform_action(player_id, "scrap_ship", {"ship_id": candidate.id})


## When food is secure, scrap one spare docked paid rowboat so crew/materials can fund the next sailship.
## Keeps at least two fishing hulls (starter færing counts).
static func _maybe_scrap_excess_rowboat(player_idx: int, player_id: String, p: Player, player_name: String) -> void:
	var owned_roms: Array = []
	var fishers: Array[ShipUnit] = []
	for unit in GameState.get_player_ships(player_idx):
		owned_roms.append(unit.rom)
		if ShipUnit.is_rowboat_rom(unit.rom):
			fishers.append(unit)
	if fishers.size() < 3:
		return
	var honor := int(p.resources.get(ResourceConstants.Id.HONOR, 0))
	var crew_households := FamilyCrew.crew_households(p, GameState.tick_count)
	var planned := BuildingConstants.choose_ai_ship_rom(BuildingConstants.MAX_SHIP_ROM, honor, owned_roms,
		crew_households, false)
	if planned >= 3:
		return
	var candidate: ShipUnit = null
	for unit in fishers:
		if unit.docked and not unit.is_gift and unit.rom >= BuildingConstants.MIN_SHIP_ROM:
			if candidate == null or unit.rom < candidate.rom:
				candidate = unit
	if candidate == null:
		return
	ObserverLog.log_player(player_id, "  [Opphugg] '%s' hugger ekstra fiskebåt '%s' (rom %d) for plass til seilskip" % [
		player_name, candidate.name, candidate.rom])
	GameState.perform_action(player_id, "scrap_ship", {"ship_id": candidate.id})
