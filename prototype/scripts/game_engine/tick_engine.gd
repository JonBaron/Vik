class_name TickEngine
extends Node
## Processes game ticks at configurable intervals (GameEngine).

signal tick_processed(tick_number: int)

@export var tick_interval: float = 1.0  # Seconds per tick
@export var auto_start: bool = false  # Turn-based: no automatic ticks; advance via "En turn" / ENTER

var timer: Timer
var is_running: bool = false


func _ready() -> void:
	_setup_timer()
	if auto_start:
		start()


func _setup_timer() -> void:
	timer = Timer.new()
	timer.name = "TickTimer"
	timer.wait_time = tick_interval
	timer.one_shot = false
	timer.timeout.connect(_on_timer_timeout)
	add_child(timer)


func _on_timer_timeout() -> void:
	if GameState.is_paused:
		return

	GameState.process_tick()
	tick_processed.emit(GameState.tick_count)


func start() -> void:
	timer.start()
	is_running = true


func stop() -> void:
	timer.stop()
	is_running = false


func set_speed(multiplier: float) -> void:
	multiplier = clamp(multiplier, 0.1, 10.0)
	timer.wait_time = tick_interval / multiplier
	GameState.tick_speed = multiplier

	if is_running:
		timer.start()  # Restart with new interval


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_pause"):
		GameState.toggle_pause()

	# Number keys for speed
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_1:
				set_speed(0.5)
			KEY_2:
				set_speed(1.0)
			KEY_3:
				set_speed(2.0)
			KEY_4:
				set_speed(5.0)
			KEY_5:
				set_speed(10.0)
