extends Node3D
## View layer: displays ships and figures from GameEngine (domain).
## Animates movement per turn (same pattern as season transition). Placeholder for full command/animation support.

func _ready() -> void:
	if GameState:
		GameState.turn_advanced.connect(_on_turn_advanced)


func _on_turn_advanced(_tick_count: int, _season: int) -> void:
	# Placeholder: later animate ships and figures to their new positions (tween like season transition)
	pass
