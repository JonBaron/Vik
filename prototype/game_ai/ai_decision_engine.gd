extends RefCounted
class_name AiDecisionEngine
## Per-turn decision making for AI players. Determines langhus slots, event choices, etc.
## Simplified first iteration: mainly handles event resolution.

const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")

var _resolver: AiEventResolver


func _init() -> void:
	_resolver = AiEventResolver.new()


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
		process_ai_decisions(pid)
