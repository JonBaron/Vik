extends Node
## GameEngine domain model (autoload "GameSession"): holds tile world, players, and game session state.
## View layer reads from here; NewGame and SaveSystem read/write this state.

const Player = preload("res://game_engine/player/player.gd")
const PlayerConstants = preload("res://game_engine/player/player_constants.gd")
const PlayerNameGenerator = preload("res://game_engine/player/player_name_generator.gd")

# Tile world (WorldGrid) - created when World scene loads, added as child
var tile_world: Node = null

# Players: 1 human + optional AI. Array of Player objects.
# color_index 0-11 maps to ShipMaterials.TOP_STRAKE_COLORS (used for ship flag, bordgang, etc.)
var players: Array = []

# Set by start screen when user clicks New Game. Default from WorldGrid; set once in start_new_game.
var pending_new_game_grid_size: int = WorldGrid.DEFAULT_GRID_SIZE
## Settlements in the next new game; 0 = from the grid size (grid / 10 - 1). Reset when a game starts.
var pending_player_count: int = 0
# Screen flow: set by start screen before switching to loading, read by World in _ready().
# "new_game" | "ai_only_game" | "load_game" | ""
var pending_action: String = ""
# Path to save file to load (set by load game panel, read by World)
var pending_save_file: String = ""
# When loading: start in AI observation mode (all players AI, no human control)
var pending_load_ai_observation: bool = false

var _name_generator: PlayerNameGenerator = PlayerNameGenerator.new()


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
## Player count = (grid_size / 10) - 1 (e.g. 40 → 3). human_index=0 means first player is human.
func start_new_game(tile_world_node: Node) -> void:
	_start_session(tile_world_node, 0)


## Start a game with only AI players (observer/simulation mode). human_index=-1 means no human.
## world_seed 0 = random world.
func create_ai_only_session(tile_world_node: Node, world_seed: int = 0) -> void:
	_start_session(tile_world_node, -1, world_seed)


## Set up session for a pre-built world (e.g. from heightmap image). Settlements must already be placed.
## human_index=0 means first settlement is human. Used by heightmap_image_test dev tool.
func setup_for_custom_world(tile_world_node: Node, human_index: int = 0) -> void:
	if not tile_world_node.has_method("get_terrain_at") or not tile_world_node.has_method("get_height_at"):
		push_error("GameSession: expects a tile world node (get_terrain_at, get_height_at)")
		return
	set_tile_world(tile_world_node)
	var positions: Array = tile_world_node.settlement_tiles if tile_world_node is WorldGrid else []
	_set_players_for_positions(positions, human_index < 0)
	if tile_world_node is WorldGrid:
		tile_world_node.set_settlements(positions, human_index)
	if tile_world_node.has_signal("terrain_generated"):
		tile_world_node.terrain_generated.emit()
	GameState.reset_for_new_game()


## Shared session start: generate world (settlements placed inside), set players. human_index = which settlement is human (-1 = all AI).
func _start_session(tile_world_node: Node, human_index: int, world_seed: int = 0) -> void:
	if not tile_world_node.has_method("set_grid_size") or not tile_world_node.has_method("generate_world"):
		push_error("GameSession: expects a tile world node (set_grid_size, generate_world)")
		return
	set_tile_world(tile_world_node)
	var player_count := pending_player_count if pending_player_count > 0 else maxi(1, (pending_new_game_grid_size / 10) - 1)
	pending_player_count = 0
	print("GameSession: new game grid size = ", pending_new_game_grid_size, ", players = ", player_count)
	tile_world_node.set_grid_size(pending_new_game_grid_size)
	tile_world_node.generate_world(world_seed, {}, player_count)
	var positions: Array = tile_world_node.settlement_tiles if tile_world_node is WorldGrid else []
	_set_players_for_positions(positions, human_index < 0)
	tile_world_node.set_settlements(positions, human_index)
	if tile_world_node.has_signal("terrain_generated"):
		tile_world_node.terrain_generated.emit()
	GameState.reset_for_new_game()


## Set up players array from settlement positions. all_ai=true makes all players AI (observer mode).
## Each player gets a color_index 0-11 (ShipMaterials.TOP_STRAKE_COLORS) for ship flag, bordgang, etc.
func _set_players_for_positions(positions: Array[Vector2i], all_ai: bool = false) -> void:
	players.clear()
	_name_generator.shuffle()
	var color_indices: Array[int] = []
	for i in 12:
		color_indices.append(i)
	color_indices.shuffle()
	var color_idx: int = 0
	if all_ai:
		for i in positions.size():
			var p := Player.new(PlayerConstants.Id.ai(i), false, _name_generator.get_next(), color_indices[color_idx % 12])
			p.init_ship_colors_random()
			players.append(p)
			color_idx += 1
		return
	if positions.size() <= 1:
		var p := Player.new(PlayerConstants.Id.HUMAN, true, "Spiller", color_indices[0])
		p.init_ship_colors_random()
		players.append(p)
		return
	var human := Player.new(PlayerConstants.Id.HUMAN, true, "Spiller", color_indices[0])
	human.init_ship_colors_random()
	players.append(human)
	color_idx = 1
	for i in range(positions.size() - 1):
		var p := Player.new(PlayerConstants.Id.ai(i), false, _name_generator.get_next(), color_indices[color_idx % 12])
		p.init_ship_colors_random()
		players.append(p)
		color_idx += 1


## True if the session has at least one human player.
func has_human_player() -> bool:
	for p in players:
		if p.is_human:
			return true
	return false


## Add an AI player to the session. Call before start_new_game or before first turn.
func add_player(player_id: String, is_human: bool = false) -> void:
	for p in players:
		if p.id == player_id:
			return
	players.append(Player.new(player_id, is_human, player_id, randi() % 12))
