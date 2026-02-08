extends Node
## GameEngine domain model (autoload "GameSession"): holds tile world, players, and game session state.
## View layer reads from here; NewGame and SaveSystem read/write this state.

# Tile world (WorldGrid) - created when World scene loads, added as child
var tile_world: Node = null
var _tick_engine: Node = null

# Players: 1 human + optional AI. Each entry: { "id": string, "is_human": bool, ... }
var players: Array = []

# Set by start screen when user clicks New Game (grid size for new world). This iteration: fixed 32.
var pending_new_game_grid_size: int = 32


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


func _ready() -> void:
	# TickEngine lives in GameEngine (this node)
	var tick_script = load("res://scripts/game_engine/tick_engine.gd") as GDScript
	_tick_engine = Node.new()
	_tick_engine.name = "TickEngine"
	_tick_engine.set_script(tick_script)
	add_child(_tick_engine)


## Start a new game: set grid size on tile world, generate world, initialize players.
## Call from World when starting new game; tile_world must already exist (e.g. node in scene).
func start_new_game(tile_world_node: Node) -> void:
	if not tile_world_node is WorldGrid:
		push_error("GameSession: start_new_game expects a WorldGrid (tile world)")
		return
	set_tile_world(tile_world_node)
	tile_world_node.set_grid_size(pending_new_game_grid_size)
	tile_world_node.generate_world()
	# Players: 1 human + placeholder for AI (this iteration: just ensure structure exists)
	players.clear()
	players.append({"id": "human", "is_human": true})
	# AI players can be appended later
