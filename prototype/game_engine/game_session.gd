extends Node
## GameEngine domain model (autoload "GameSession"): holds tile world, players, and game session state.
## View layer reads from here; NewGame and SaveSystem read/write this state.

# Tile world (WorldGrid) - created when World scene loads, added as child
var tile_world: Node = null

# Players: 1 human + optional AI. Each entry: { "id": string, "is_human": bool, ... }
var players: Array = []

# Set by start screen when user clicks New Game (grid size for new world). This iteration: fixed 32.
var pending_new_game_grid_size: int = 64


func get_tile_world() -> Node:
	return tile_world


func set_tile_world(node: Node) -> void:
	tile_world = node
	if GameState:
		GameState.world_grid = tile_world


func clear_tile_world() -> void:
	if GameState and GameState.world_grid == tile_world:
		GameState.world_grid = null
	if tile_world and is_instance_valid(tile_world):
		tile_world.queue_free()
	tile_world = null


## Start a new game: set grid size on tile world, generate world, place one settlement per player, initialize players.
## 4 AI players + 1 human. Call from World when starting new game; tile_world must already exist.
## Expects a node with set_grid_size(), generate_world(), get_meadow_adjacent_to_coast_candidates(), set_settlements() (e.g. WorldGrid).
func start_new_game(tile_world_node: Node) -> void:
	if not tile_world_node.has_method("set_grid_size") or not tile_world_node.has_method("generate_world"):
		push_error("GameSession: start_new_game expects a tile world node (set_grid_size, generate_world)")
		return
	set_tile_world(tile_world_node)
	tile_world_node.set_grid_size(pending_new_game_grid_size)
	tile_world_node.generate_world()
	# Players: 1 human + 4 AI
	players.clear()
	players.append({"id": "human", "is_human": true})
	for i in range(4):
		players.append({"id": "ai_%d" % i, "is_human": false})
	# Place one settlement per player on Meadow tiles adjacent to Coast; min 5 tiles apart. Only valid candidates (no center fallback).
	if tile_world_node.has_method("get_meadow_adjacent_to_coast_candidates") and tile_world_node.has_method("pick_settlement_positions_from_candidates") and tile_world_node.has_method("set_settlements"):
		var candidates: Array[Vector2i] = tile_world_node.get_meadow_adjacent_to_coast_candidates()
		var positions: Array[Vector2i] = tile_world_node.pick_settlement_positions_from_candidates(candidates, 5, 5.0)
		if positions.size() > 0:
			# Number of players = number of valid settlement positions (1 human + rest AI)
			players.clear()
			players.append({"id": "human", "is_human": true})
			for i in range(positions.size() - 1):
				players.append({"id": "ai_%d" % i, "is_human": false})
			tile_world_node.set_settlements(positions, 0)
		else:
			# No valid candidates: fallback to center and single player
			players.clear()
			players.append({"id": "human", "is_human": true})
			var gs = tile_world_node.get("grid_size")
			if gs == null:
				gs = 32
			var center = Vector2i(gs / 2, gs / 2)
			var fallback_positions: Array[Vector2i] = []
			fallback_positions.append(center)
			tile_world_node.set_settlements(fallback_positions, 0)
	# Emit after set_settlements so World places langhus at the chosen settlement tile (same as white markers in tile world map test).
	if tile_world_node.has_signal("terrain_generated"):
		tile_world_node.terrain_generated.emit()
	GameState.reset_for_new_game()


## True if the session has at least one human player.
func has_human_player() -> bool:
	for p in players:
		if p.get("is_human", false):
			return true
	return false


## Add an AI player to the session. Call before start_new_game or before first turn.
func add_player(player_id: String, is_human: bool = false) -> void:
	for p in players:
		if p.get("id", "") == player_id:
			return
	players.append({"id": player_id, "is_human": is_human})


## Start a game with only AI players (no human). For observer/simulation mode.
func create_ai_only_session(tile_world_node: Node, ai_count: int = 2) -> void:
	if not tile_world_node.has_method("set_grid_size") or not tile_world_node.has_method("generate_world"):
		push_error("GameSession: create_ai_only_session expects a tile world node")
		return
	set_tile_world(tile_world_node)
	tile_world_node.set_grid_size(pending_new_game_grid_size)
	tile_world_node.generate_world()
	players.clear()
	for i in ai_count:
		players.append({"id": "ai_%d" % i, "is_human": false})
	if tile_world_node.has_signal("terrain_generated"):
		tile_world_node.terrain_generated.emit()
	GameState.reset_for_new_game()
