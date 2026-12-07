extends Control
## Dev tool: test Naust UI in isolation. No game world, terrain, or mesh.
## Sets up minimal GameState/GameSession so naust can display resources and ship preview.
## Lukk → start_screen.

const BuildingConstants = preload("res://game_engine/buildings/building_constants.gd")

var _naust: Control = null


func _ready() -> void:
	_setup_minimal_session()
	_add_naust()
	_create_ui()
	print("NaustTest: Naust UI in isolation. Lukk → start screen. ESC → start screen.")


func _setup_minimal_session() -> void:
	# GameState.players.init_default() runs in _ready() and creates human. Ensure GameSession has the human.
	if GameSession.players.is_empty():
		var human = GameState.get_player(GameState.get_current_human_player_id())
		if human:
			GameSession.players.append(human)
	# Give human enough resources to test ship building UI (e.g. karve = rom 4)
	var cost_karve: Dictionary = BuildingConstants.get_ship_cost(4, true)
	for rid in cost_karve:
		GameState.add_player_resource(GameState.get_current_human_player_id(), rid, cost_karve[rid])


func _add_naust() -> void:
	var naust_scene = load("res://game_rendering/ui/naust/naust.tscn") as PackedScene
	if not naust_scene:
		push_error("NaustTest: Could not load naust.tscn")
		return
	_naust = naust_scene.instantiate() as Control
	if _naust:
		_naust.set_anchors_preset(Control.PRESET_FULL_RECT)
		_naust.offset_left = 0
		_naust.offset_top = 0
		_naust.offset_right = 0
		_naust.offset_bottom = 0
		add_child(_naust)


func _create_ui() -> void:
	var canvas = CanvasLayer.new()
	canvas.name = "UI"
	add_child(canvas)

	var close_btn = Button.new()
	close_btn.text = "Lukk"
	close_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	close_btn.offset_left = -90
	close_btn.offset_top = 10
	close_btn.offset_right = -10
	close_btn.offset_bottom = 50
	close_btn.pressed.connect(_go_to_start_screen)
	canvas.add_child(close_btn)


func _go_to_start_screen() -> void:
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_F5:
			_go_to_start_screen()
