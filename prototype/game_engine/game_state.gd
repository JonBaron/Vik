extends Node
## Autoload: Global game state management

const Resources = preload("res://game_engine/economy/resources.gd")
const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const Player = preload("res://game_engine/player/player.gd")
const PlayerConstants = preload("res://game_engine/player/player_constants.gd")
const AiShipController = preload("res://game_ai/ai_ship_controller.gd")
const AiDecisionEngine = preload("res://game_ai/ai_decision_engine.gd")
const OutsidePlayerController = preload("res://game_ai/outside_player_controller.gd")
const Events = preload("res://game_engine/event/events.gd")
const GameLog = preload("res://game_engine/event_log/game_log.gd")
const BuildingConstants = preload("res://game_engine/buildings/building_constants.gd")
const PlayerValueModel = preload("res://game_engine/economy/player_value_model.gd")
const ResourceValues = preload("res://game_engine/economy/resource_values.gd")

var game_log: GameLog = null

signal turn_advanced(tick_count: int, season: int)
signal resources_changed(resource_id: String, amount: int)
signal request_ship_spawn(home_player_index: int, rom: int, color_overrides: Dictionary)
## Emitted when an outside (homeless) ship should spawn at the map edge heading for a settlement.
signal request_outside_ship_spawn(target_idx: int, rom: int)
signal unit_moved(unit: Dictionary, old_tile_pos: Vector2i, new_tile_pos: Vector2i)
signal langhus_slots_changed
## Emitted when crops were insufficient; event dict has type "GameOverNoFood", title, body. Show event modal.
signal event_no_food(event_dict: Dictionary)
## Emitted when langhus_population reaches 0 (e.g. all died of hunger). reason: e.g. "Alle er døde av sult"
signal game_over(reason: String)

# Game time: each tick is half a season (2 ticks per season, 8 ticks per year)
const TICKS_PER_SEASON: int = 2
const TICKS_PER_YEAR: int = 8
const SEASON_NAMES: Array[String] = ["Vinter", "Vår", "Sommer", "Høst"]

var tick_count: int = 0
var season: int = 1  # 0=winter, 1=spring, 2=summer, 3=autumn; game starts in spring


func get_year() -> int:
	return tick_count / TICKS_PER_YEAR + 1


func get_season_display_name() -> String:
	return SeasonPhase.get_phase_description(get_phase())


## Year divided into 8 phases for visual fading: 0=tidlig vinter, 1=sen vinter, 2=tidlig vår, 3=sen vår, etc.
func get_phase() -> int:
	return tick_count % TICKS_PER_YEAR


# Players: Dictionary keyed by player_id. Values are Player objects.
var _players: Dictionary = {}

# Legacy accessors (delegate to human player for backward compat)
var resources: Dictionary = {}
var active_langhus_slots: Dictionary = {}

# Langhus: resources produced per active slot per turn (single source of truth for UI and production)
const LANGHUS_RESOURCES_PER_SLOT_PER_TURN := 3
# Langhus: population (workers). Human starts with 3 so two can work crops. Cannot activate more slots than population.
var langhus_population: int = 3

# World reference (set by WorldGrid)
var world_grid = null

# AI players: one per spawned ship; each has id and units list. Unit: { "node": Node3D, "tile_pos": Vector2i }
var ai_players: Array = []
# Callback for when a ship reaches map edge (set by World): Callable(unit: Dictionary). Called from process_ai_turn.
var on_ship_exit: Callable = Callable()

# Flow: set by start screen before switching to loading, read by World in _ready()
# "new_game" | "load_game" | ""
var pending_action: String = ""
# Path to save file to load (set by load game panel, read by World)
var pending_save_file: String = ""
# When loading: start in AI observation mode (all players AI, no human control)
var pending_load_ai_observation: bool = false

const HUMAN_ID := PlayerConstants.Id.HUMAN


func _ready() -> void:
	_init_players()
	# Game log for all player actions (JSON, like chess notation)
	game_log = GameLog.new()
	game_log.open_session()


func _get_all_resource_ids() -> Array:
	var ids: Array = []
	for rt in Resources.get_all():
		ids.append(rt.id)
	ids.append("stone")  # Building resource, not in Resources registry
	return ids


func _init_players() -> void:
	_players.clear()
	var human := Player.new(HUMAN_ID, true, "Spiller", 0)
	human.init_resources(_get_all_resource_ids())
	human.init_ship_colors_random()
	human.resources["stone"] = 20
	human.resources[ResourceConstants.Id.CROPS] = 10
	human.langhus_population = 3
	human.set_slot_active(PlayerConstants.LanghusSlot.FARMER, true)
	human.set_slot_active(PlayerConstants.LanghusSlot.FARMER2, true)
	human.set_slot_active(PlayerConstants.LanghusSlot.LUMBER, true)
	_players[HUMAN_ID] = human
	resources = human.resources
	active_langhus_slots = human.active_langhus_slots
	langhus_population = human.langhus_population


func get_player(player_id: String) -> Player:
	return _players.get(player_id, null)
vann

func get_current_human_player_id() -> String:
	for pid in _players:
		var p: Player = _players[pid]
		if p and p.is_human:
			return pid
	return HUMAN_ID


## Player who triggers turn advance (human if present, else first player). For AI-only mode.
func get_turn_trigger_player_id() -> String:
	var human = get_current_human_player_id()
	if _players.has(human):
		return human
	var keys = _players.keys()
	return keys[0] if keys.size() > 0 else "system"


func get_player_langhus_population(player_id: String) -> int:
	var p := get_player(player_id)
	return p.langhus_population if p else 0


func set_player_langhus_population(player_id: String, value: int) -> void:
	var p := get_player(player_id)
	if p:
		p.langhus_population = value
		if player_id == get_current_human_player_id():
			langhus_population = value


func reset_for_new_game() -> void:
	_ensure_players_from_session()
	# Human player: 3 pop + SlotFarmer + SlotFarmer2 + SlotLumber (two on crops for enough food)
	# AI players: 6 pop + 5 slots covering all ship-building materials
	var Slot = PlayerConstants.LanghusSlot
	for pid in _players.keys():
		var p: Player = _players[pid]
		p.active_langhus_slots.clear()
		if p.is_human:
			p.set_slot_active(Slot.FARMER, true)
			p.set_slot_active(Slot.FARMER2, true)
			p.set_slot_active(Slot.LUMBER, true)
			p.langhus_population = 3
		else:
			p.set_slot_active(Slot.FARMER, true)
			p.set_slot_active(Slot.FARMER2, true)
			p.set_slot_active(Slot.CARPENTER, true)
			p.set_slot_active(Slot.SMITH, true)
			p.set_slot_active(Slot.WEAVER, true)
			p.set_slot_active(Slot.SHIPBUILDER, true)
			p.langhus_population = 6
	# Keep legacy aliases pointing at human (or first AI) player
	var human := get_player(HUMAN_ID)
	if human:
		resources = human.resources
		active_langhus_slots = human.active_langhus_slots
		langhus_population = human.langhus_population
	elif _players.size() > 0:
		var first_p: Player = _players[_players.keys()[0]]
		resources = first_p.resources
		active_langhus_slots = first_p.active_langhus_slots
		langhus_population = 6
	OutsidePlayerController.reset()
	langhus_slots_changed.emit()
	if game_log:
		game_log.open_session()


func _ensure_players_from_session() -> void:
	if GameSession and GameSession.players.size() > 0:
		# Rebuild _players entirely from session so stale entries (e.g. "human"
		# left over from _init_players when launching in AI-only mode) are removed.
		_players.clear()
		for session_player in GameSession.players:
			var p: Player = session_player as Player
			if not p or p.id.is_empty():
				continue
			var player := Player.new(p.id, p.is_human, p.display_name, p.color_index)
			player.init_resources(_get_all_resource_ids())
			player.sail_color_1 = p.sail_color_1
			player.sail_color_2 = p.sail_color_2
			player.top_strake_color = p.top_strake_color
			player.stem_ornament_color = p.stem_ornament_color
			player.naust_preferred_rom = clampi(p.naust_preferred_rom, 2, 8)
			if p.id == HUMAN_ID:
				player.resources["stone"] = 20
				player.resources[ResourceConstants.Id.CROPS] = 10
			else:
				_randomize_ai_start_resources(player.resources)
			player.langhus_population = p.langhus_population if p.langhus_population > 0 else 3
			_players[p.id] = player
	else:
		_init_players()


## Give AI player varied start resources to create trade incentives.
## crops: 8–12, raw: lumber/wool/bog_iron 0–6 each, refined: 0–3 each.
func _randomize_ai_start_resources(res: Dictionary) -> void:
	res[ResourceConstants.Id.CROPS] = randi_range(8, 12)
	# Raw: lumber, wool, bog_iron (2–4 types with 0–6 each)
	var raw_ids: Array[String] = [ResourceConstants.Id.LUMBER, ResourceConstants.Id.WOOL, ResourceConstants.Id.BOG_IRON]
	raw_ids.shuffle()
	var num_raw: int = randi_range(2, raw_ids.size())
	for i in range(num_raw):
		res[raw_ids[i]] = randi_range(0, 6)
	# Refined: planks, cloth, iron, ship_parts (0–3 each)
	var refined_ids: Array[String] = [ResourceConstants.Id.PLANKS, ResourceConstants.Id.CLOTH, ResourceConstants.Id.IRON, ResourceConstants.Id.SHIP_PARTS]
	for rid in refined_ids:
		res[rid] = randi_range(0, 3)


## Apply loaded save data into human player state. Called by SaveSystem.
func apply_loaded_state(gs: Dictionary) -> void:
	tick_count = gs.get("tick_count", 0)
	season = gs.get("season", 0)
	var human := get_player(HUMAN_ID)
	if human:
		human.resources.clear()
		for k in gs.get("resources", {}):
			human.resources[k] = gs.resources[k]
		human.langhus_population = gs.get("langhus_population", 3)
		langhus_population = human.langhus_population
		human.active_langhus_slots.clear()
		for slot_id in gs.get("active_langhus_slots", []):
			human.set_slot_active(slot_id, true)
		var sc: Dictionary = gs.get("ship_colors", {})
		if not sc.is_empty():
			human.sail_color_1 = sc.get("sail_1", 0)
			human.sail_color_2 = sc.get("sail_2", 0)
			human.top_strake_color = sc.get("top_strake", 0)
			human.stem_ornament_color = sc.get("stem_ornament", 0)


## Single entry point for all player actions. Both game_rendering and game_ai call this.
## Returns true if the action was applied successfully.
func perform_action(player_id: String, action: String, data: Dictionary = {}) -> bool:
	var ok := false
	match action:
		"langhus_slot_toggle":
			var slot_id: String = data.get("slot_id", "")
			var active: bool = data.get("active", true)
			if not slot_id.is_empty():
				ok = set_player_langhus_slot_active(player_id, slot_id, active)
				if ok and game_log:
					game_log.log_move(player_id, action, {"slot_id": slot_id, "active": active})
		"langhus_slot_click":
			var slot_id: String = data.get("slot_id", "")
			if not slot_id.is_empty():
				on_langhus_slot_clicked(slot_id)
				ok = true
				if game_log:
					game_log.log_move(player_id, action, {"slot_id": slot_id})
		"advance_turn":
			advance_turn()
			ok = true
			if game_log:
				game_log.log_move(player_id, action, {})
		"resolve_event":
			var unit = data.get("unit", {})
			var choice: String = data.get("choice", "")
			if not unit.is_empty() and choice != "":
				var ev_type: String = unit.get("event", {}).get("type", "unknown")
				var target_id: String = unit.get("event", {}).get("target_player_id", HUMAN_ID)
				var home_idx_r: int = unit.get("home_player_index", -1)
				var resolver_name: String = _player_display_name(player_id)
				var sender_name_r: String = _ai_player_name(home_idx_r)
				ObserverLog.log("  [Løser] '%s' svarte '%s' på '%s' fra '%s'" % [resolver_name, choice, ev_type, sender_name_r])
				Events.apply_event_choice(unit, choice, target_id)
				# Ship heads home after event is resolved (works for both AI and human paths)
				unit["returning"] = true
				ok = true
				if game_log:
					var unit_id: String = "?"
					if unit.get("node") and is_instance_valid(unit.node):
						unit_id = str(unit.node.name)
					game_log.log_move(player_id, action, {"event_type": ev_type, "choice": choice, "unit_id": unit_id})
	return ok


## Single entry point for langhus slot clicks. Game engine owns all assignment logic; UI only displays state.
## Handles: click active → deactivate. Click empty → activate (or swap if at capacity).
func on_langhus_slot_clicked(slot_id: String) -> void:
	if slot_id not in ResourceConstants.SLOT_TO_RESOURCE_ID:
		return
	var was_active: bool = active_langhus_slots.get(slot_id, false)
	if was_active:
		active_langhus_slots.erase(slot_id)
	else:
		if active_langhus_slots.size() < langhus_population:
			active_langhus_slots[slot_id] = true
		else:
			# At capacity: swap – deactivate random active slot, activate clicked
			var candidates: Array[String] = []
			for sid in active_langhus_slots:
				candidates.append(sid)
			if not candidates.is_empty():
				var swap_out: String = candidates[randi() % candidates.size()]
				active_langhus_slots.erase(swap_out)
				active_langhus_slots[slot_id] = true
	langhus_slots_changed.emit()


## Returns true if the change was applied. For external use (e.g. save/load). Prefer on_langhus_slot_clicked for UI.
func set_langhus_slot_active(slot_id: String, active: bool) -> bool:
	return set_player_langhus_slot_active(get_current_human_player_id(), slot_id, active)


func set_player_langhus_slot_active(player_id: String, slot_id: String, active: bool) -> bool:
	var p := get_player(player_id)
	if not p:
		return false
	var pop: int = get_player_langhus_population(player_id)
	if active:
		if p.active_langhus_slots.size() >= pop and not p.is_slot_active(slot_id):
			return false  # At capacity
		p.set_slot_active(slot_id, true)
	else:
		p.set_slot_active(slot_id, false)
	if player_id == get_current_human_player_id():
		langhus_slots_changed.emit()
	return true


func is_langhus_slot_active(slot_id: String) -> bool:
	return active_langhus_slots.get(slot_id, false)


## Returns true if player has enough inputs for the slot's production chain.
func has_slot_inputs(player_id: String, slot_id: String) -> bool:
	var inputs: Dictionary = ResourceConstants.SLOT_INPUT.get(slot_id, {})
	for input_rid in inputs:
		if get_player_resource(player_id, input_rid) < inputs[input_rid]:
			return false
	return true


## Returns how much of the slot's resource will be produced next turn (0 if slot inactive or missing inputs).
func get_langhus_slot_production_per_turn(slot_id: String) -> int:
	if not is_langhus_slot_active(slot_id):
		return 0
	var pid: String = get_current_human_player_id()
	if pid.is_empty() or not has_slot_inputs(pid, slot_id):
		return 0
	return LANGHUS_RESOURCES_PER_SLOT_PER_TURN


## Returns total production of resource_id next turn (sum of all active slots producing it).
func get_resource_production_per_turn(resource_id: String) -> int:
	var total: int = 0
	for slot_id in ResourceConstants.SLOT_TO_RESOURCE_ID:
		if ResourceConstants.SLOT_TO_RESOURCE_ID[slot_id] == resource_id:
			total += get_langhus_slot_production_per_turn(slot_id)
	return total


func get_langhus_idle_count() -> int:
	return maxi(0, langhus_population - active_langhus_slots.size())


func add_resource(resource_id: String, amount: int) -> void:
	add_player_resource(get_current_human_player_id(), resource_id, amount)


func add_player_resource(player_id: String, resource_id: String, amount: int) -> void:
	var p := get_player(player_id)
	if not p:
		return
	p.add_resource(resource_id, amount)
	if player_id == get_current_human_player_id():
		resources_changed.emit(resource_id, p.get_resource(resource_id))


func remove_resource(resource_id: String, amount: int) -> bool:
	return remove_player_resource(get_current_human_player_id(), resource_id, amount)


func remove_player_resource(player_id: String, resource_id: String, amount: int) -> bool:
	var p := get_player(player_id)
	if not p:
		return false
	var ok := p.remove_resource(resource_id, amount)
	if ok and player_id == get_current_human_player_id():
		resources_changed.emit(resource_id, p.get_resource(resource_id))
	return ok




func get_resource(resource_id: String) -> int:
	return resources.get(resource_id, 0)


func get_player_resource(player_id: String, resource_id: String) -> int:
	var p := get_player(player_id)
	return p.get_resource(resource_id) if p else 0


func has_resources(requirements: Dictionary) -> bool:
	for resource_id in requirements:
		if get_resource(resource_id) < requirements[resource_id]:
			return false
	return true


func spend_resources(requirements: Dictionary) -> bool:
	if not has_resources(requirements):
		return false
	for resource_id in requirements:
		remove_resource(resource_id, requirements[resource_id])
	return true


func advance_turn() -> void:
	tick_count += 1
	season = ((tick_count / TICKS_PER_SEASON) + 1) % 4  # +1 offset so tick 0 = spring
	
	ObserverLog.log("─── Runde %d · %s, år %d ───" % [tick_count, get_season_display_name(), get_year()])
	
	# Ship building: each AI player may build a ship if they can afford one larger than their current largest
	for idx in range(GameSession.players.size()):
		var sp: Player = GameSession.players[idx]
		if sp and sp.is_human:
			continue  # Skip human player
		_try_ai_ship_build(idx)

	# Outside visitor: random chance each turn that a fremmed (homeless) ship spawns at map edge
	OutsidePlayerController.maybe_spawn()

	var occupied = get_occupied_tile_positions()
	var ships_moved = AiShipController.process_ai_turn(world_grid, ai_players, occupied, func(u, o, n): unit_moved.emit(u, o, n), on_ship_exit)
	if ai_players.size() > 0:
		ObserverLog.log("  Skip: %d/%d bevegde seg" % [ships_moved, ai_players.size()])
	else:
		ObserverLog.log("  Skip: ingen i spill")
	
	# Ship-arrived events: detect which settlement each ship is near and trigger an event for that owner.
	for ai in ai_players:
		for unit in ai.units:
			if unit.get("event") or unit.get("event_resolved", false) or unit.get("returning", false):
				continue
			var home_idx: int = unit.get("home_player_index", -1)
			var near_idx: int = -1
			if world_grid and world_grid.has_method("get_settlement_player_at_tile"):
				near_idx = world_grid.get_settlement_player_at_tile(unit.tile_pos, 5.0)
			# Only trigger if the ship is near a settlement it didn't come from
			if near_idx < 0 or near_idx == home_idx:
				continue
			var target_player_id: String = ""
			if near_idx >= 0 and near_idx < GameSession.players.size():
				var np: Player = GameSession.players[near_idx]
				target_player_id = np.id if np else ""
			if target_player_id.is_empty():
				continue
			var ev = Events.generate_ship_arrived_event(unit, target_player_id)
			if not ev.is_empty():
				unit["event"] = ev
				unit["event_resolved"] = false
				var ev_type: String = ev.get("type", "?")
				var np: Player = GameSession.players[near_idx] if near_idx < GameSession.players.size() else null
				var target_name: String = np.display_name if np else target_player_id
				var sender_name: String = _ai_player_name(home_idx)
				ObserverLog.log("  [Hendelse] '%s' sitt skip '%s' ankom '%s' sitt langhus → '%s'" % [sender_name, _unit_name(unit), target_name, ev_type])
				if ev_type == "Trade":
					var data: Dictionary = ev.get("data", {})
					var cargo_res: String = data.get("cargo_resource", "?")
					var cargo_amt: int = int(data.get("cargo_amount", 0))
					var want_res: String = data.get("want_resource", "?")
					var want_amt: int = int(data.get("want_amount", 0))
					var ship_owner_id: String = ai.get("id", "") if ai else ""
					var val_rec: float = PlayerValueModel.get_buy_value(ship_owner_id, want_res) * want_amt if not ship_owner_id.is_empty() else 0.0
					var val_giv: float = PlayerValueModel.get_sell_value(ship_owner_id, cargo_res) * cargo_amt if not ship_owner_id.is_empty() else 0.0
					ObserverLog.log("  [Handel] Skip tilbyr %d %s, vil ha %d %s fra '%s' (skip-eier: mottatt=%.1fæ gitt=%.1fæ)" % [cargo_amt, cargo_res, want_amt, want_res, target_name, val_rec, val_giv])
	
	# Log current ship states
	for ai in ai_players:
		for unit in ai.units:
			var home_idx: int = unit.get("home_player_index", -1)
			var returning: bool = unit.get("returning", false)
			var ev_pending: bool = unit.get("event") != null and not unit.get("event_resolved", false)
			var pos: Vector2i = unit.get("tile_pos", Vector2i(-1, -1))
			var state := "returnerer" if returning else ("har hendelse" if ev_pending else "navigerer")
			ObserverLog.log("  [Skip] '%s' (hjem: '%s') pos=(%d,%d) · %s" % [_unit_name(unit), _ai_player_name(home_idx), pos.x, pos.y, state])
	
	# AI event resolution: AI players resolve their own events (e.g. when ship arrives at AI base)
	AiDecisionEngine.new().process_all_ai_decisions()
	
	# Langhus production + food consumption for ALL players (not just the trigger player).
	var active_player_id: String = get_turn_trigger_player_id()
	var crops_id: String = ResourceConstants.Id.CROPS
	for pid in _players.keys():
		var player: Player = _players[pid]
		var slots: Dictionary = player.active_langhus_slots
		var pop: int = player.langhus_population
		# Production (with input chain: consume inputs, produce only when inputs available)
		for slot_id in slots:
			var resource_id: String = ResourceConstants.SLOT_TO_RESOURCE_ID.get(slot_id, "")
			if resource_id == "":
				continue
			var inputs: Dictionary = ResourceConstants.SLOT_INPUT.get(slot_id, {})
			var can_produce: bool = true
			if not inputs.is_empty():
				for input_rid in inputs:
					var need: int = inputs[input_rid]
					if get_player_resource(pid, input_rid) < need:
						can_produce = false
						break
			if can_produce:
				for input_rid in inputs:
					var need: int = inputs[input_rid]
					remove_player_resource(pid, input_rid, need)
				add_player_resource(pid, resource_id, LANGHUS_RESOURCES_PER_SLOT_PER_TURN)
		# Food consumption
		var food_needed: int = pop
		var crops_available: int = get_player_resource(pid, crops_id)
		var food_consumed: int = mini(food_needed, crops_available)
		if food_consumed > 0:
			remove_player_resource(pid, crops_id, food_consumed)
		if food_consumed < food_needed and pop > 0:
			set_player_langhus_population(pid, pop - 1)
			ObserverLog.log("    [Sult] '%s': ikke nok mat (hadde %d, trengte %d) – 1 døde, folk %d → %d" % [
				_player_display_name(pid), food_consumed, food_needed, pop, pop - 1])
			# Drop slots if over population. Prefer dropping non-crop slots to preserve food production.
			while slots.size() > maxi(0, pop - 1):
				var slot_ids_arr: Array = slots.keys()
				if slot_ids_arr.is_empty():
					break
				var crop_slots: Array[String] = []
				var non_crop_slots: Array[String] = []
				for sid in slot_ids_arr:
					if ResourceConstants.SLOT_TO_RESOURCE_ID.get(sid, "") == crops_id:
						crop_slots.append(sid)
					else:
						non_crop_slots.append(sid)
				var to_drop: String
				if not non_crop_slots.is_empty():
					to_drop = non_crop_slots[randi() % non_crop_slots.size()]
				else:
					to_drop = crop_slots[randi() % crop_slots.size()]
				slots.erase(to_drop)
			# For human player, emit legacy signals
			if pid == active_player_id:
				langhus_slots_changed.emit()
				var no_food_ev: Dictionary = {
					"type": "GameOverNoFood",
					"title": "Mangler mat",
					"body": "Det var ikke nok mat. En i langhuset sultet ihjel.",
					"data": {}
				}
				event_no_food.emit(no_food_ev)
	# Game over only for human player (observer mode has no human to lose)
	if langhus_population <= 0 and GameSession.has_human_player():
		game_over.emit("Alle er døde av sult")

	# Log resource snapshot for every player
	for pid in _players.keys():
		var player: Player = _players[pid]
		var pop: int = player.langhus_population
		var slots_count: int = player.active_langhus_slots.size()
		var res: Dictionary = player.resources
		var non_zero: Array[String] = []
		for rid in res:
			if res[rid] > 0:
				non_zero.append("%s:%d" % [rid, res[rid]])
		var res_str: String = ", ".join(non_zero) if not non_zero.is_empty() else "tomt"
		var display: String = _player_display_name(pid)
		ObserverLog.log("  [Ressurser] '%s' · folk=%d slots=%d · %s" % [display, pop, slots_count, res_str])

	# Log market (subjective values in ære per unit). Ære = relativ verdi, brukes ikke i handel.
	ObserverLog.log("  [Marked] (ære/stk = relativ verdi, endres hver runde)")
	for pid in _players.keys():
		var display: String = _player_display_name(pid)
		var values_str: String = PlayerValueModel.format_market_values(pid)
		ObserverLog.log("  [Marked] '%s': %s" % [display, values_str])

	turn_advanced.emit(tick_count, season)


## home_player_index: index into GameSession.players for the AI settlement this ship belongs to (-1 = unknown).
## Cargo max: 10 × rom per ship.
func register_ai_player_with_unit(unit_node: Node, tile_pos: Vector2i, home_player_index: int = -1, target_player_index: int = -1) -> void:
	var rom: int = unit_node.get_meta("rom", unit_node.get_meta("lasterom", 4)) if is_instance_valid(unit_node) else 4
	var cargo_capacity: int = maxi(1, rom * 10)
	var unit = {
		"node": unit_node,
		"name": unit_node.name,
		"tile_pos": tile_pos,
		"home_player_index": home_player_index,
		"target_player_index": target_player_index,
		"cargo": {},           # Resources carried by the ship
		"cargo_capacity": cargo_capacity,
	}
	_load_ship_cargo(unit, home_player_index)
	var ai_id = "ai_ship_%d" % ai_players.size()
	ai_players.append({"id": ai_id, "units": [unit]})


## Register an outside (homeless) ship that spawned at the map edge.
## home_player_index is always -1; is_outside flag marks it for edge-exit logic.
## Outside ships carry honor (sølv) to buy goods from settlements.
## Cargo max: 10 × rom per ship.
func register_outside_ship(unit_node: Node, tile_pos: Vector2i, target_player_index: int) -> void:
	var rom: int = unit_node.get_meta("rom", unit_node.get_meta("lasterom", 4)) if is_instance_valid(unit_node) else 4
	var cargo_capacity: int = maxi(1, rom * 10)
	var unit := {
		"node": unit_node,
		"name": unit_node.name,
		"tile_pos": tile_pos,
		"home_player_index": -1,
		"target_player_index": target_player_index,
		"cargo": {},
		"cargo_capacity": cargo_capacity,
		"is_outside": true,
	}
	_load_outside_ship_cargo(unit, rom)
	var ai_id := "outside_ship_%d" % ai_players.size()
	ai_players.append({"id": ai_id, "units": [unit]})


## Give outside ship honor (sølv) as cargo — they buy goods from settlements.
func _load_outside_ship_cargo(unit: Dictionary, lasterom: int) -> void:
	var honor_amount: int = randi_range(10, 10 + lasterom * 2)
	unit["cargo"][ResourceConstants.Id.HONOR] = honor_amount
	ObserverLog.log("  [Last] Fremmed skip har %d ære (sølv) for handel" % honor_amount)


## Resources needed for AI's next ship (next must be larger than current max).
func _get_shipbuilding_reserve(player_id: String) -> Dictionary:
	var next_rom: int = maxi(2, _get_global_max_ai_ship_rom() + 1)
	return BuildingConstants.get_ship_cost(next_rom, true)


## Returns the resource_id the ship would load (A's surplus, lowest value). Empty if nothing to trade.
## Used to pick destination: sail to whoever values that resource highest.
func get_cargo_resource_for_trade(player_idx: int, capacity: int) -> String:
	if player_idx < 0 or player_idx >= GameSession.players.size():
		return ""
	var session_p: Player = GameSession.players[player_idx]
	var player_id: String = session_p.id if session_p else ""
	if player_id.is_empty():
		return ""
	var reserve: Dictionary = _get_shipbuilding_reserve(player_id)
	var tradeable: Array = ResourceValues.get_tradeable_resources()
	var best_rid: String = ""
	var best_value: float = INF
	for rid in tradeable:
		if rid == ResourceConstants.Id.CROPS or rid == ResourceConstants.Id.HONOR:
			continue
		var have: int = get_player_resource(player_id, rid)
		var reserved: int = reserve.get(rid, 0)
		var excess: int = maxi(0, have - reserved)
		if excess < 1:
			continue
		var v: float = PlayerValueModel.get_sell_value(player_id, rid)
		if v < best_value:
			best_value = v
			best_rid = rid
	return best_rid


## Pick trade destination for an AI ship: { "cargo_rid": String, "target_idx": int }.
## cargo_rid may be empty if nothing to trade; target_idx falls back to home_idx when no other players.
func pick_ai_ship_trade_target(home_idx: int, capacity: int) -> Dictionary:
	var cargo_rid: String = get_cargo_resource_for_trade(home_idx, capacity)
	var all_indices: Array[int] = []
	for i in GameSession.players.size():
		if i != home_idx:
			all_indices.append(i)
	var target_idx: int = home_idx
	if all_indices.is_empty():
		pass
	elif cargo_rid.is_empty():
		target_idx = all_indices[randi() % all_indices.size()]
	else:
		var best_value: float = -INF
		for i in all_indices:
			var pl = GameSession.players[i]
			var pid: String = pl.id if pl else ""
			if pid.is_empty():
				continue
			var v: float = PlayerValueModel.get_buy_value(pid, cargo_rid)
			if v > best_value:
				best_value = v
				target_idx = i
	return {"cargo_rid": cargo_rid, "target_idx": target_idx}


## AI settlement indices with no ship currently at sea (home_player_index on units).
func get_ai_player_indices_without_active_ships() -> Array[int]:
	var active_home_indices: Array[int] = []
	for ai in ai_players:
		for unit in ai.units:
			var idx: int = unit.get("home_player_index", -1)
			if idx >= 0 and idx not in active_home_indices:
				active_home_indices.append(idx)
	var result: Array[int] = []
	for i in range(GameSession.players.size()):
		var pl = GameSession.players[i]
		if pl and pl.is_human:
			continue
		if i not in active_home_indices:
			result.append(i)
	return result


## Load the ship's cargo from the home player's most sellable resource (lowest subjective value).
## Only loads EXCESS — reserves resources needed for next ship. Never sends planks/iron/ship_parts/cloth they need.
func _load_ship_cargo(unit: Dictionary, player_idx: int) -> void:
	if player_idx < 0 or player_idx >= GameSession.players.size():
		return
	var session_p: Player = GameSession.players[player_idx]
	var player_id: String = session_p.id if session_p else ""
	if player_id.is_empty():
		return
	var capacity: int = unit.get("cargo_capacity", 1)
	var reserve: Dictionary = _get_shipbuilding_reserve(player_id)
	var tradeable: Array = ResourceValues.get_tradeable_resources()
	var best_rid: String = ""
	var best_value: float = INF
	for rid in tradeable:
		if rid == ResourceConstants.Id.CROPS or rid == ResourceConstants.Id.HONOR:
			continue
		var have: int = get_player_resource(player_id, rid)
		var reserved: int = reserve.get(rid, 0)
		var excess: int = maxi(0, have - reserved)
		if excess < 1:
			continue
		var v: float = PlayerValueModel.get_sell_value(player_id, rid)
		if v < best_value:
			best_value = v
			best_rid = rid
	if best_rid.is_empty():
		ObserverLog.log("  [Last] '%s' sitt skip avgår uten last (kun overskudd sendes)" % _ai_player_name(player_idx))
		return
	var have: int = get_player_resource(player_id, best_rid)
	var reserved: int = reserve.get(best_rid, 0)
	var excess: int = maxi(0, have - reserved)
	if excess < 1:
		ObserverLog.log("  [Last] '%s' sitt skip avgår uten last (reservert for skip)" % _ai_player_name(player_idx))
		return
	# Load half of excess, capped at capacity
	var load_amount: int = mini(mini(maxi(1, excess / 2), capacity), excess)
	remove_player_resource(player_id, best_rid, load_amount)
	unit["cargo"][best_rid] = load_amount
	ObserverLog.log("  [Last] '%s' sitt skip laster %d %s (overskudd, rom %d)" % [_ai_player_name(player_idx), load_amount, best_rid, capacity])


func clear_ai_players() -> void:
	ai_players.clear()


## Returns total cargo count (sum of all resource amounts). Used to enforce 10×rom cap.
static func get_unit_cargo_total(unit: Dictionary) -> int:
	var total := 0
	for rid in unit.get("cargo", {}):
		total += unit.cargo[rid]
	return total


## Add resource to ship cargo. Clamps to cargo_capacity (10×rom). Returns amount actually added.
static func add_unit_cargo(unit: Dictionary, resource_id: String, amount: int) -> int:
	var cargo: Dictionary = unit.get("cargo", {})
	unit["cargo"] = cargo
	var cap: int = unit.get("cargo_capacity", 10)
	var current: int = get_unit_cargo_total(unit)
	var space: int = maxi(0, cap - current)
	var add: int = mini(amount, space)
	if add <= 0:
		return 0
	cargo[resource_id] = cargo.get(resource_id, 0) + add
	return add


## Get ship display name from unit dict, falling back to the node's name property.
func _unit_name(unit: Dictionary) -> String:
	var n: String = unit.get("name", "")
	if not n.is_empty():
		return n
	var node = unit.get("node")
	if node and is_instance_valid(node):
		return node.name
	return "?"


## Display name for any player_id — looks up Norse name from GameSession, falls back to player_id.
func _player_display_name(player_id: String) -> String:
	for p in GameSession.players:
		var pl: Player = p as Player
		if pl and pl.id == player_id:
			return pl.display_name
	return player_id


## Returns true if the player has at least the given cost in each resource.
func has_player_resources(player_id: String, cost: Dictionary) -> bool:
	for rid in cost:
		if get_player_resource(player_id, rid) < cost[rid]:
			return false
	return true


## Returns the largest rom (ship size) among ALL AI players' ships. 0 if none.
## Used so the next ship built by any AI must be larger than the current global max.
func _get_global_max_ai_ship_rom() -> int:
	var max_rom := 0
	for ai in ai_players:
		for unit in ai.units:
			if unit.get("home_player_index", -1) < 0:
				continue  # Skip outside ships
			var node = unit.get("node")
			if node and is_instance_valid(node):
				var r: int = node.get_meta("rom", 0)
				max_rom = maxi(max_rom, r)
	return max_rom


## Attempt to build a ship for the AI player at player_idx.
## Next ship (by any AI) must be LARGER than current global max across all AI fleets.
## Deducts resources and emits request_ship_spawn(player_idx, rom) if affordable.
func _try_ai_ship_build(player_idx: int) -> void:
	if player_idx < 0 or player_idx >= GameSession.players.size():
		return
	var session_p: Player = GameSession.players[player_idx]
	var player_id: String = session_p.id
	var p := get_player(player_id)
	var res: Dictionary = p.resources if p else {}
	var max_affordable: int = BuildingConstants.max_affordable_rom(res, true)
	var min_rom: int = _get_global_max_ai_ship_rom()
	if max_affordable == 0:
		var min_cost: Dictionary = BuildingConstants.get_ship_cost(2, true)
		var missing: Array[String] = []
		for rid in min_cost:
			var have: int = res.get(rid, 0)
			var need: int = min_cost[rid]
			if have < need:
				missing.append("%s: %d/%d" % [rid, have, need])
		ObserverLog.log("  [VenterPåRessurser] '%s' – ikke råd til skip ennå (mangler: %s)" % [_ai_player_name(player_idx), ", ".join(missing)])
		return
	if max_affordable <= min_rom:
		ObserverLog.log("  [Skip] '%s' venter på ressurser for større skip (neste må være rom %d+, kan bygge opp til %d)" % [_ai_player_name(player_idx), min_rom + 1, max_affordable])
		return
	var rom: int = max_affordable
	var cost := BuildingConstants.get_ship_cost(rom, true)
	for rid in cost:
		remove_player_resource(player_id, rid, cost[rid])
	var parts: Array[String] = []
	for rid in cost:
		parts.append("%d %s" % [cost[rid], rid])
	ObserverLog.log("  [Bygg] '%s' bygger %s (rom %d) – %s" % [
		_ai_player_name(player_idx), BuildingConstants.get_ship_type_name(rom), rom,
		", ".join(parts)])
	request_ship_spawn.emit(player_idx, rom, {})


## Get the Norse name of an AI player by home_player_index (matches GameSession.players index).
## Returns "Fremmed skip" for outside ships (home_player_index == -1).
func _ai_player_name(home_player_index: int) -> String:
	if home_player_index == -1:
		return "Fremmed skip"
	if home_player_index < 0 or home_player_index >= GameSession.players.size():
		return "ai_%d" % home_player_index
	var pl: Player = GameSession.players[home_player_index]
	return pl.display_name if pl else ("ai_%d" % home_player_index)


## Unit dict for a ship node in ai_players, or empty if not found.
func get_unit_for_ship_node(ship_node: Node) -> Dictionary:
	for ai in ai_players:
		for unit in ai.units:
			if unit.get("node") == ship_node:
				return unit
	return {}


## Remove a unit from ai_players (e.g. when ship reaches map edge and despawns). Finds the ai that contains this unit.
func remove_ai_unit(unit: Dictionary) -> void:
	for i in range(ai_players.size() - 1, -1, -1):
		var ai = ai_players[i]
		var idx = ai.units.find(unit)
		if idx >= 0:
			ai.units.remove_at(idx)
			if ai.units.is_empty():
				ai_players.remove_at(i)
			return


func get_occupied_tile_positions() -> Array:
	var out: Array = []
	for ai in ai_players:
		for unit in ai.units:
			if unit.get("node") and is_instance_valid(unit.node):
				out.append(unit.tile_pos)
	return out


func _get_goal_water_tiles() -> Array:
	if not world_grid or not world_grid.has_method("get_human_settlement_tile") or not world_grid.has_method("get_water_tiles_in_radius"):
		return []
	var center: Vector2i = world_grid.get_human_settlement_tile()
	return world_grid.get_water_tiles_in_radius(center, 1.0, 5.0, [])
