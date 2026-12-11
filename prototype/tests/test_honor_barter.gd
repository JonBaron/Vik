extends "res://tests/test_suite.gd"

func _run_tests() -> void:
	var unit := ShipUnit.new(1, "Fisk", 1)
	unit.task = ShipUnit.TASK_FISH
	check_eq(unit.complete_voyage_honor(), 0, "empty voyage earns nothing")
	unit.voyage_honor_paid = false
	unit.fished_turns = 1
	unit.add_cargo("fish", 2)
	check_eq(unit.complete_voyage_honor(), 1, "landed fish earns one honor")
	check_eq(unit.complete_voyage_honor(), 0, "no double reward")
	var restored := ShipUnit.from_dict(unit.to_dict())
	check_eq(restored.complete_voyage_honor(), 0, "paid marker survives save")
	unit.voyage_honor_paid = false
	unit.voyage_discovered = true
	check_eq(unit.complete_voyage_honor(), 2, "discovery outranks fishing")
	unit.voyage_honor_paid = false
	unit.voyage_traded = true
	check_eq(unit.complete_voyage_honor(), 3, "trade outranks discovery")
	check_eq(unit.add_cargo("honor", 5), 0, "prestige cannot be loaded")
	check(not ResourceValues.is_tradeable("honor"), "honor is not goods")
	check(not ResourceValues.is_tradeable("fish"), "food not traded")
	check(ResourceValues.is_tradeable("iron"), "iron is goods")
	var values := {"honor": 100.0}
	check(AiSlotPlanner.pick_slot_for_idle({}, ["SlotFarmer"], {}, values) != "SlotJarl", "AI cannot produce honor")
	var pid: String = GameState.players.ids()[0]
	var p: Player = GameState.get_player(pid)
	var saved: Dictionary = p.resources.duplicate()
	p.resources = {"iron": 8, "honor": 7}
	var visitor := ShipUnit.new(2, "Handel", 1)
	visitor.add_cargo("wool", 6)
	visitor.event = {"type": "Trade", "target_player_id": pid, "data": {"cargo_resource": "wool", "cargo_amount": 4, "want_resource": "iron", "want_amount": 2}}
	Events.apply_event_choice(visitor, "yes", pid)
	check_eq(p.get_resource("wool"), 4, "receives actual cargo")
	check_eq(p.get_resource("iron"), 6, "gives actual goods")
	check_eq(int(visitor.cargo.get("wool", 0)), 2, "remaining cargo preserved")
	check_eq(int(visitor.cargo.get("iron", 0)), 2, "ship receives goods")
	check(visitor.voyage_traded, "trade recorded")
	Events.apply_event_choice(visitor, "yes", pid)
	check_eq(p.get_resource("wool"), 4, "duplicate event does not transfer")
	visitor.event_resolved = false
	visitor.event.data.cargo_amount = 99
	Events.apply_event_choice(visitor, "yes", pid)
	check_eq(p.get_resource("wool"), 4, "invalid offer creates no goods")
	check_eq(p.get_resource("honor"), 7, "barter does not spend honor")
	p.resources = saved
