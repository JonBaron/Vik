class_name SaveSections
extends RefCounted
## Ordered game_state sections. A new field belongs in one section file only.
## Write order matches the pre-R4 key layout; read order matches apply_loaded_state.


static func serialize_game_state() -> Dictionary:
	var data := {}
	TurnSaveSection.write_into(data)
	LocalPlayerSaveSection.write_placeholders(data)
	FleetSaveSection.write_into(data)
	ExplorationSaveSection.write_into(data)
	SettlementsSaveSection.write_into(data)
	LocalPlayerSaveSection.write_into(data)
	return data


static func apply_game_state(gs: Dictionary) -> void:
	TurnSaveSection.read_from(gs)
	LocalPlayerSaveSection.read_from(gs)
	SettlementsSaveSection.read_from(gs)
	FleetSaveSection.read_from(gs)
	GameState.founding.migrate_old_seeking_holds()
	ExplorationSaveSection.read_from(gs)
