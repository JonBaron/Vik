class_name FamilyTurn
extends RefCounted
## Demography for every player, without the renderer. A family still at sea is kept as it boarded.

static func advance(players: PlayerRegistry, ships: Array[ShipUnit], tick: int, game_log, run_year: bool = true) -> void:
	var all_players: Array = []
	for pid in players.ids():
		all_players.append(players.get_player(pid))
	if not run_year:
		for player in all_players:
			for family in player.get_families():
				family.ensure_people(player.id, tick)
		return
	var settled: Array = []
	for player in all_players:
		if player.settlement_founded:
			settled.append(player)
	for event in FamilyDemographics.advance(settled, tick, {}, FamilyCrew.away_all_year_ids(ships, tick)):
		ObserverLog.log_player(str(event.home_id), "  [Familie] %s" % JSON.stringify(event))
		if game_log:
			game_log.log_move(str(event.home_id), "family_" + str(event.type), event)
