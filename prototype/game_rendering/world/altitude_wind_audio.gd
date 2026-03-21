class_name AltitudeWindAudio
extends Node
## Looped wind ambient driven by active Camera3D height above water — not parented to ships.

const WIND_STREAM_PATH: String = "res://game_rendering/ship/assets/audio/wind_loop.wav"

@export var water_surface_y: float = 0.0
## World Y above water at which wind reaches full level (orbital «fly»).
@export var height_for_full_wind: float = 180.0
@export var volume_db_when_full: float = -8.0
@export var volume_db_when_silent: float = -80.0

var _player: AudioStreamPlayer


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.name = "AltitudeWindPlayer"
	add_child(_player)
	var stream: AudioStream = load(WIND_STREAM_PATH) as AudioStream
	if stream == null:
		push_warning("AltitudeWindAudio: could not load %s" % WIND_STREAM_PATH)
		return
	_player.stream = stream
	_player.play()


func _process(_delta: float) -> void:
	if _player == null or _player.stream == null:
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		_player.volume_db = volume_db_when_silent
		return
	var height_above_water: float = cam.global_position.y - water_surface_y
	if height_above_water <= 0.0:
		_player.volume_db = volume_db_when_silent
		return
	var t: float = clampf(height_above_water / height_for_full_wind, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	_player.volume_db = lerpf(volume_db_when_silent, volume_db_when_full, t)
