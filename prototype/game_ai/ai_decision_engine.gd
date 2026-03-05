extends RefCounted
class_name AiDecisionEngine
## Per-turn decision making for AI players. Determines langhus slots, event choices, etc.
## Simplified first iteration: mainly handles event resolution.

const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")

## Crops buffer: if crops < pop * this, AI assigns more workers to food production.
const CROPS_BUFFER_MULTIPLIER := 2
const CROP_SLOTS: Array[String] = ["SlotFarmer", "SlotFarmer2", "SlotFarmer3"]

var _resolver: AiEventResolver


func _init() -> void:
	_resolver = AiEventResolver.new()


## If crops are low, activate an extra farmer slot (swap out a non-crop slot if at capacity).
func _adjust_slots_for_food(player_id: String) -> void:
	var crops: int = GameState.get_player_resource(player_id, ResourceConstants.Id.CROPS)
	var pop: int = GameState.get_player_langhus_population(player_id)
	if pop <= 0:
		return
	if crops >= pop * CROPS_BUFFER_MULTIPLIER:
		return
	var slots: Dictionary = GameState.get_player(player_id).get("active_langhus_slots", {})
	var farmer_count: int = 0
	for sid in CROP_SLOTS:
		if slots.get(sid, false):
			farmer_count += 1
	if farmer_count >= CROP_SLOTS.size():
		return
	var slot_to_activate: String = ""
	for sid in CROP_SLOTS:
		if not slots.get(sid, false):
			slot_to_activate = sid
			break
	if slot_to_activate.is_empty():
		return
	var at_capacity: bool = slots.size() >= pop
	if at_capacity:
		var non_crop: Array[String] = []
		for sid in slots:
			if ResourceConstants.SLOT_TO_RESOURCE_ID.get(sid, "") != ResourceConstants.Id.CROPS:
				non_crop.append(sid)
		if non_crop.is_empty():
			return
		var swap_out: String = non_crop[randi() % non_crop.size()]
		GameState.perform_action(player_id, "langhus_slot_toggle", {"slot_id": swap_out, "active": false})
	GameState.perform_action(player_id, "langhus_slot_toggle", {"slot_id": slot_to_activate, "active": true})
	ObserverLog.log("  [AI] '%s' prioriterer mat – aktiverer %s (crops=%d, folk=%d)" % [
		GameState._player_display_name(player_id), slot_to_activate, crops, pop])


## Process decisions for one AI player this turn. Resolves events where this AI is the target (ship arrived at AI base).
func process_ai_decisions(player_id: String) -> void:
	if player_id.is_empty():
		return
	# Find units with events targeting this AI player (ship arrived at this AI's base)
	for ai in GameState.ai_players:
		for unit in ai.get("units", []):
			var ev = unit.get("event")
			if not ev or not (ev is Dictionary) or unit.get("event_resolved", false):
				continue
			var target_id: String = ev.get("target_player_id", "")
			if target_id != player_id:
				continue
			var ev_type: String = ev.get("type", "?")
			var ship_name: String = GameState._unit_name(unit)
			var home_idx: int = unit.get("home_player_index", -1)
			var chieftain: String = GameState._ai_player_name(home_idx)
			var choice = _resolver.resolve_event(unit, target_id)
			var host_name: String = GameState._player_display_name(target_id)
			ObserverLog.log("  [AI] '%s' sitt skip '%s' besøkte '%s' · hendelse='%s' → '%s'" % [chieftain, ship_name, host_name, ev_type, choice])
			GameState.perform_action(player_id, "resolve_event", {"unit": unit, "choice": choice})
			return  # One event per AI per turn


## Process decisions for all AI players.
func process_all_ai_decisions() -> void:
	for p in GameSession.players:
		var pid: String = p.get("id", "")
		if pid.is_empty() or p.get("is_human", true):
			continue
		_adjust_slots_for_food(pid)
		process_ai_decisions(pid)
