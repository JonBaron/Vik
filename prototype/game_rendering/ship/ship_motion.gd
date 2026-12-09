extends Node3D
class_name ShipMotion
## Makes the ship follow the water surface (buoyancy). Uses the WaveModel shared with the ocean shader
## so the ship rides the same waves. The ship settles on the plane through the water height at bow, stern
## and both sides, so it pitches and rolls with swells longer than the hull and averages out shorter chop.
## The ocean shader flattens the water onto this same plane around the hull (WorldWaterWakeSync).

# Ship size (affects how much we smooth the motion)
var rib_count: int = 5

# Smoothing for rotation (lower = snappier, higher = more stable)
var rotation_smoothing: float = 3.0

# Vertical (Y) buoyancy smoothing – heavy ships don't follow every ripple
var y_smoothing: float = 4.0

## Fraction of length/beam from the centre where the hull is sampled.
const SAMPLE_LENGTH_FRAC: float = 0.4
const SAMPLE_BEAM_FRAC: float = 0.5

var _waves: WaveModel = null
var _half_length: float = 5.0
var _half_beam: float = 1.5
var _smoothed_y: float = 0.0
var _smoothed_pitch: float = 0.0
var _smoothed_roll: float = 0.0
var _y_initialized: bool = false


func _ready() -> void:
	if has_meta("rib_count"):
		rib_count = get_meta("rib_count")
	var extent := hull_extent(self)
	_half_length = extent.x * 0.5
	_half_beam = extent.y * 0.5
	_apply_color_overrides()
	_start_audio_loops()
	var parent = get_parent()
	if parent:
		var terrain := parent.get_node_or_null("TerrainRenderer") as TerrainRenderer
		if terrain:
			_waves = terrain.get_wave_model()


func _process(delta: float) -> void:
	if not _waves:
		return
	var heading := rotation.y
	var fwd := Vector2(cos(heading), -sin(heading))
	var side := Vector2(sin(heading), cos(heading))  # starboard (+Z local)
	var c := Vector2(global_position.x, global_position.z)
	var dl := _half_length * SAMPLE_LENGTH_FRAC
	var db := _half_beam * SAMPLE_BEAM_FRAC
	var t := WaveModel._now()
	var h_bow := _height(c + fwd * dl, t)
	var h_stern := _height(c - fwd * dl, t)
	var h_stb := _height(c + side * db, t)
	var h_port := _height(c - side * db, t)
	var water_y := (h_bow + h_stern + h_stb + h_port + _height(c, t)) / 5.0
	if not _y_initialized:
		_smoothed_y = water_y
		_y_initialized = true
	var size_factor := clampf(float(rib_count - 2) / 28.0, 0.0, 1.0)
	# Heavy ships don't track every ripple – smooth the Y response based on size
	var effective_y_smooth := lerpf(y_smoothing, y_smoothing * 0.5, size_factor)
	_smoothed_y = lerpf(_smoothed_y, water_y, 1.0 - exp(-effective_y_smooth * delta))
	position.y = _smoothed_y
	# Euler order YXZ: rotation.z raises the bow (+X), positive rotation.x lowers starboard (+Z)
	var target_pitch := atan2(h_bow - h_stern, 2.0 * dl)
	var target_roll := -atan2(h_stb - h_port, 2.0 * db)
	var k := 1.0 - exp(-rotation_smoothing * delta)
	_smoothed_pitch = lerpf(_smoothed_pitch, target_pitch, k)
	_smoothed_roll = lerpf(_smoothed_roll, target_roll, k)
	rotation.z = _smoothed_pitch
	rotation.x = _smoothed_roll


## Stop riding the waves (ship on land / being hauled); on release, resume from the current pose.
func set_grounded(grounded: bool) -> void:
	set_process(not grounded)
	if not grounded:
		_smoothed_y = position.y
		_smoothed_pitch = rotation.z
		_smoothed_roll = rotation.x
		_y_initialized = true


## Hull (length, beam) in meters, from the meta set by ShipGenerator or else from "rib_count".
static func hull_extent(ship: Node) -> Vector2:
	if ship.has_meta("hull_extent"):
		return ship.get_meta("hull_extent")
	var dims := ShipDesignParams.calculate_dimensions(int(ship.get_meta("rib_count", 10)))
	return Vector2(dims.length, dims.beam)


func _height(p: Vector2, time_sec: float) -> float:
	return _waves.height_at(p.x, p.y, time_sec)


## Set ship size for motion (affects tilt response).
func set_ship_size(ribs: int) -> void:
	rib_count = ribs


## Start audio loops once the ship is in the scene tree (autoplay doesn't work before that).
func _start_audio_loops() -> void:
	for child_name in ["OceanAudio"]:
		var player = get_node_or_null(child_name) as AudioStreamPlayer3D
		if player and not player.playing:
			player.play()


## Apply hull, sail, flag colors from the ship's ShipLook (stored as meta "color_overrides" at spawn).
func _apply_color_overrides() -> void:
	if not has_meta("color_overrides"):
		return
	var overrides = get_meta("color_overrides")
	if not overrides is Dictionary:
		return
	remove_meta("color_overrides")
	ShipAppearance.apply_color_overrides(self, overrides)
