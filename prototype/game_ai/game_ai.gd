extends Node
## Autoload: plugs the AI into the engine. Must be listed after GameState.


func _ready() -> void:
	GameState.register_turn_participant(AiTurnParticipant.new())
