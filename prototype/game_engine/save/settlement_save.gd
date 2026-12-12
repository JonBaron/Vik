class_name SettlementSave
extends RefCounted
## Every settlement: families, founding and honor. Loaded after the local-player snapshot and before the fleet.


static func write(data: Dictionary) -> void:
	var family_states := {}
	var settlement_honor := {}
	for pid in GameState.players.ids():
		var owner: Player = GameState.get_player(pid)
		owner.sync_families()
		settlement_honor[pid] = owner.get_resource("honor")
		var rejected: Array = []
		for site in owner.rejected_sites:
			rejected.append([site.x, site.y])
		family_states[pid] = {
			"population": owner.langhus_population,
			"slots": owner.active_langhus_slots.duplicate(),
			"families": owner.families_to_array(),
			"serial": owner.family_serial,
			"departed": owner.departed_people_to_array(),
			"founded": owner.settlement_founded,
			"founded_tick": owner.founded_tick,
			"rejected_sites": rejected,
			"founding_rejections": owner.founding_rejections.duplicate(),
		}
	data["family_states"] = family_states
	data["settlement_honor"] = settlement_honor


static func read(gs: Dictionary) -> void:
	var family_states: Dictionary = gs.get("family_states", {})
	for pid in GameState.players.ids():
		var owner: Player = GameState.get_player(pid)
		if family_states.has(pid):
			var saved: Dictionary = family_states[pid]
			owner.langhus_population = int(saved.get("population", owner.langhus_population))
			owner.active_langhus_slots = saved.get("slots", {}).duplicate()
			owner.families_from_array(saved.get("families", []), int(saved.get("serial", 0)))
			owner.departed_people_from_array(saved.get("departed", []))
			if saved.has("founded"):
				owner.settlement_founded = bool(saved.founded)
				owner.founded_tick = int(saved.get("founded_tick", 0 if owner.settlement_founded else -1))
			owner.rejected_sites.clear()
			for row in saved.get("rejected_sites", []):
				if row is Array and row.size() >= 2:
					owner.rejected_sites.append(Vector2i(int(row[0]), int(row[1])))
			owner.founding_rejections = saved.get("founding_rejections", {}).duplicate()
		owner.migrate_legacy_slots()
		var saved_honor: Dictionary = gs.get("settlement_honor", {})
		owner.resources["honor"] = maxi(0, int(saved_honor.get(pid, 0)))
		for family in owner.get_families():
			family.ensure_people(owner.id, GameState.clock.tick_count)
			family.refresh_members(GameState.clock.tick_count)
