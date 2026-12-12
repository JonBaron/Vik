class_name SettlementsSaveSection
extends RefCounted
## family_states and settlement_honor for every seat.


static func write_into(data: Dictionary) -> void:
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
			"longhouse_level": owner.longhouse_level,
			"built_workplaces": owner.built_workplaces.keys(),
			"ai_investment_goal": owner.ai_investment_goal,
			"ship_project": owner.ship_project.duplicate(true),
			"rejected_sites": rejected,
			"founding_rejections": owner.founding_rejections.duplicate(),
			"silver": maxi(0, owner.get_resource(ResourceConstants.Id.SILVER)),
		}
	data["family_states"] = family_states
	data["settlement_honor"] = settlement_honor


static func read_from(data: Dictionary) -> void:
	var family_states: Dictionary = data.get("family_states", {})
	var saved_honor: Dictionary = data.get("settlement_honor", {})
	for pid in GameState.players.ids():
		var owner: Player = GameState.players.get_player(pid)
		if family_states.has(pid):
			var saved: Dictionary = family_states[pid]
			owner.langhus_population = int(saved.get("population", owner.langhus_population))
			owner.active_langhus_slots = saved.get("slots", {}).duplicate()
			owner.families_from_array(saved.get("families", []), int(saved.get("serial", 0)))
			owner.departed_people_from_array(saved.get("departed", []))
			if saved.has("founded"):
				owner.settlement_founded = bool(saved.founded)
				owner.founded_tick = int(saved.get("founded_tick", 0 if owner.settlement_founded else -1))
			if saved.has("longhouse_level"):
				owner.longhouse_level = maxi(0, int(saved.longhouse_level))
			elif owner.settlement_founded:
				owner.longhouse_level = 1
			else:
				owner.longhouse_level = 0
			if owner.settlement_founded:
				owner.longhouse_level = maxi(owner.longhouse_level, maxi(1, owner.langhus_population))
			owner.built_workplaces.clear()
			if saved.has("built_workplaces"):
				for slot_id in saved.get("built_workplaces", []):
					owner.built_workplaces[str(slot_id)] = true
			elif owner.settlement_founded:
				Workplace.migrate_legacy(owner, SettlementEconomy.farmer_slots(owner.langhus_population))
			owner.ai_investment_goal = str(saved.get("ai_investment_goal", ""))
			var raw_project: Variant = saved.get("ship_project", {})
			var restored := ShipProject.restore(raw_project)
			if restored.is_empty() and raw_project is Dictionary and not (raw_project as Dictionary).is_empty():
				var dumped: Dictionary = (raw_project as Dictionary).get("reserved", {})
				for rid in dumped:
					var amount := int(dumped[rid])
					if amount > 0:
						owner.add_resource(str(rid), amount)
			owner.ship_project = restored
			owner.rejected_sites.clear()
			for row in saved.get("rejected_sites", []):
				if row is Array and row.size() >= 2:
					owner.rejected_sites.append(Vector2i(int(row[0]), int(row[1])))
			owner.founding_rejections = saved.get("founding_rejections", {}).duplicate()
		owner.migrate_legacy_slots()
		owner.resources["honor"] = maxi(0, int(saved_honor.get(pid, 0)))
		if family_states.has(pid) and (family_states[pid] as Dictionary).has("silver"):
			owner.resources[ResourceConstants.Id.SILVER] = maxi(0, int((family_states[pid] as Dictionary).get("silver", 0)))
		else:
			owner.resources[ResourceConstants.Id.SILVER] = 0
		for family in owner.get_families():
			family.ensure_people(owner.id, GameState.clock.tick_count)
			family.refresh_members(GameState.clock.tick_count)
